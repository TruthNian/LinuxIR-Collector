from __future__ import annotations

import hashlib
import io
import os
import stat
import tarfile
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath
from typing import BinaryIO, Iterable, Iterator


class ArchiveSafetyError(RuntimeError):
    pass


_GIB = 1024**3

# Public collector envelope for the extended profile.  These values are kept
# explicit here because the offline analyzer is intentionally usable without a
# collector source checkout.  tests/test_archive_limits_contract.py binds them
# back to collector/core/policy.sh and to the process snapshot structure so a
# collector policy change cannot silently make a valid package unanalyzable.
COLLECTOR_EXTENDED_MAX_PROCESS_COUNT = 131_072
COLLECTOR_EXTENDED_RAW_BUDGET_BYTES = 32 * _GIB
COLLECTOR_EXTENDED_FINALIZE_RESERVE_BYTES = 2 * _GIB
COLLECTOR_EXTENDED_MAX_ARCHIVE_BYTES = 64 * _GIB

# The core process snapshot captures ten /proc files and eleven readlink
# observations per process.  Compaction retains three files loose in the outer
# package and stores the complete tree in one uncompressed tar member.
PROCESS_RAW_CAPTURE_FILES_PER_PROCESS = 21
PROCESS_RAW_RETAINED_FILES_PER_PROCESS = 3


def _next_power_of_two(value: int) -> int:
    if value <= 0:
        raise ValueError("value must be positive")
    return 1 << (value - 1).bit_length()


# A tar contains the process-tree directory and, for each process, one
# directory plus its files.  Round the exact collector requirement upward to a
# power of two: limits remain deterministic and finite while tolerating tar
# implementation metadata without resorting to an effectively unbounded cap.
COLLECTOR_PROCESS_BUNDLE_MEMBER_REQUIREMENT = 1 + COLLECTOR_EXTENDED_MAX_PROCESS_COUNT * (
    1 + PROCESS_RAW_CAPTURE_FILES_PER_PROCESS
)
DEFAULT_MAX_PROCESS_BUNDLE_MEMBERS = _next_power_of_two(
    COLLECTOR_PROCESS_BUNDLE_MEMBER_REQUIREMENT
)

# The outer package retains one process directory plus three loose contract
# files per observed process.  Give non-process evidence an equal member-count
# envelope and round upward.  This covers the public extended core contract but
# still bounds the dictionaries populated while inspecting an untrusted tar.
COLLECTOR_OUTER_PROCESS_MEMBER_REQUIREMENT = 1 + COLLECTOR_EXTENDED_MAX_PROCESS_COUNT * (
    1 + PROCESS_RAW_RETAINED_FILES_PER_PROCESS
)
DEFAULT_MAX_ARCHIVE_MEMBERS = _next_power_of_two(
    2 * COLLECTOR_OUTER_PROCESS_MEMBER_REQUIREMENT
)

# A process bundle can consume nearly the entire raw budget as one member.
# Total logical content receives power-of-two headroom above raw collection plus
# the reserved finalization envelope; the result is 64 GiB for the current
# public extended policy.
DEFAULT_MAX_MEMBER_BYTES = COLLECTOR_EXTENDED_RAW_BUDGET_BYTES
DEFAULT_MAX_TOTAL_BYTES = _next_power_of_two(
    COLLECTOR_EXTENDED_RAW_BUDGET_BYTES + COLLECTOR_EXTENDED_FINALIZE_RESERVE_BYTES
)


@dataclass(frozen=True)
class ArchiveLimits:
    max_members: int = DEFAULT_MAX_ARCHIVE_MEMBERS
    max_member_bytes: int = DEFAULT_MAX_MEMBER_BYTES
    max_total_bytes: int = DEFAULT_MAX_TOTAL_BYTES
    max_path_bytes: int = 4096
    max_compression_ratio: int = 2000
    # New limits are appended to preserve the positional meaning of the five
    # fields exposed by earlier analyzer releases.
    max_archive_bytes: int = COLLECTOR_EXTENDED_MAX_ARCHIVE_BYTES
    max_process_bundle_members: int = DEFAULT_MAX_PROCESS_BUNDLE_MEMBERS


@dataclass
class ArchiveInspection:
    source: str
    root_prefix: str = ""
    member_count: int = 0
    regular_file_count: int = 0
    total_uncompressed_bytes: int = 0
    link_count: int = 0
    link_target_classes: dict[str, int] = field(default_factory=dict)
    issues: list[dict[str, str]] = field(default_factory=list)

    @property
    def safe(self) -> bool:
        return not any(item.get("severity") == "ERROR" for item in self.issues)


def _safe_member_name(name: str, limits: ArchiveLimits) -> str:
    if "\x00" in name:
        raise ArchiveSafetyError("archive member contains NUL")
    if len(name.encode("utf-8", "surrogateescape")) > limits.max_path_bytes:
        raise ArchiveSafetyError("archive member path exceeds configured limit")
    path = PurePosixPath(name)
    if path.is_absolute():
        raise ArchiveSafetyError(f"absolute archive member: {name!r}")
    parts = tuple(part for part in path.parts if part not in ("", "."))
    if not parts:
        return ""
    if any(part == ".." for part in parts):
        raise ArchiveSafetyError(f"parent traversal archive member: {name!r}")
    if parts[0].endswith(":"):
        raise ArchiveSafetyError(f"drive-like archive member: {name!r}")
    return "/".join(parts)


def _classify_link_target(member_name: str, target: str, limits: ArchiveLimits) -> str:
    """Classify link text without resolving or materializing it.

    Linux evidence legitimately contains absolute and parent-relative symlink targets.
    They are safe only because EvidenceSource never exposes links through open_binary,
    copy_member, or extraction. NUL remains structurally invalid.
    """
    if "\x00" in target:
        raise ArchiveSafetyError(f"NUL in link target for {member_name!r}")
    if len(target.encode("utf-8", "surrogateescape")) > limits.max_path_bytes:
        raise ArchiveSafetyError(f"link target exceeds configured limit: {member_name!r}")
    target_path = PurePosixPath(target.replace("\\", "/"))
    if target_path.is_absolute():
        return "ABSOLUTE_LINK_TARGET_IGNORED"
    if any(part == ".." for part in target_path.parts):
        return "PARENT_RELATIVE_LINK_TARGET_IGNORED"
    return "LINK_MEMBER_IGNORED"


class EvidenceSource:
    """Read-only evidence source. Package code is never imported or executed."""

    def __init__(self, path: os.PathLike[str] | str, limits: ArchiveLimits | None = None):
        self.path = Path(path)
        self.limits = limits or ArchiveLimits()
        self.inspection = ArchiveInspection(source=str(self.path))
        self._tar: tarfile.TarFile | None = None
        self._members: dict[str, tarfile.TarInfo] = {}
        self._dir_files: dict[str, Path] = {}
        self._sha256_cache: dict[str, str] = {}
        self._byte_cache: dict[str, bytes] = {}
        self._cached_control_bytes = 0
        if self.path.is_dir():
            self._inspect_directory()
        elif self.path.is_file():
            try:
                self._inspect_tar()
            except BaseException:
                # Construction can fail after tarfile.open() (for example on
                # a traversal member or a byte/member limit).  Close the
                # partially initialized stream because no context manager will
                # be entered when __init__ raises.
                self.close()
                raise
        else:
            raise FileNotFoundError(self.path)

    def close(self) -> None:
        if self._tar is not None:
            self._tar.close()
            self._tar = None

    def __enter__(self) -> "EvidenceSource":
        return self

    def __exit__(self, exc_type, exc, tb) -> None:
        self.close()

    @staticmethod
    def _common_root(names: Iterable[str]) -> str:
        roots = {name.split("/", 1)[0] for name in names if name and "/" in name}
        return next(iter(roots)) if len(roots) == 1 else ""

    def _record_link(self, code: str) -> None:
        self.inspection.link_count += 1
        self.inspection.link_target_classes[code] = self.inspection.link_target_classes.get(code, 0) + 1

    def _inspect_directory(self) -> None:
        root = self.path.resolve()
        for current, dir_names, file_names in os.walk(root, topdown=True, followlinks=False):
            current_path = Path(current)
            retained_dirs: list[str] = []
            for name in dir_names:
                item = current_path / name
                rel = item.relative_to(root).as_posix()
                safe = _safe_member_name(rel, self.limits)
                try:
                    mode = item.lstat().st_mode
                except OSError as exc:
                    self.inspection.issues.append(
                        {"severity": "WARNING", "code": "DIRECTORY_ENTRY_UNREADABLE", "member": safe, "detail": str(exc)}
                    )
                    continue
                self.inspection.member_count += 1
                if self.inspection.member_count > self.limits.max_members:
                    raise ArchiveSafetyError("directory member count exceeds configured limit")
                if stat.S_ISLNK(mode):
                    try:
                        link_code = _classify_link_target(safe, os.readlink(item), self.limits)
                    except OSError as exc:
                        self.inspection.issues.append(
                            {"severity": "WARNING", "code": "LINK_TARGET_UNREADABLE", "member": safe, "detail": str(exc)}
                        )
                    else:
                        self._record_link(link_code)
                    continue
                retained_dirs.append(name)
            dir_names[:] = retained_dirs

            for name in file_names:
                item = current_path / name
                rel = item.relative_to(root).as_posix()
                safe = _safe_member_name(rel, self.limits)
                try:
                    info = item.lstat()
                except OSError as exc:
                    self.inspection.issues.append(
                        {"severity": "WARNING", "code": "DIRECTORY_ENTRY_UNREADABLE", "member": safe, "detail": str(exc)}
                    )
                    continue
                self.inspection.member_count += 1
                if self.inspection.member_count > self.limits.max_members:
                    raise ArchiveSafetyError("directory member count exceeds configured limit")
                if stat.S_ISLNK(info.st_mode):
                    try:
                        link_code = _classify_link_target(safe, os.readlink(item), self.limits)
                    except OSError as exc:
                        self.inspection.issues.append(
                            {"severity": "WARNING", "code": "LINK_TARGET_UNREADABLE", "member": safe, "detail": str(exc)}
                        )
                    else:
                        self._record_link(link_code)
                    continue
                if not stat.S_ISREG(info.st_mode):
                    self.inspection.issues.append(
                        {"severity": "WARNING", "code": "SPECIAL_MEMBER_IGNORED", "member": safe}
                    )
                    continue
                self._account_regular_file(safe, info.st_size)
                self._dir_files[safe] = item
        self.inspection.root_prefix = ""

    def _inspect_tar(self) -> None:
        archive_bytes = self.path.stat().st_size
        if archive_bytes > self.limits.max_archive_bytes:
            raise ArchiveSafetyError("archive bytes exceed configured limit")
        self._tar = tarfile.open(self.path, mode="r:*")
        regular_names: list[str] = []
        for member in self._tar:
            safe = _safe_member_name(member.name, self.limits)
            if not safe:
                continue
            self.inspection.member_count += 1
            if self.inspection.member_count > self.limits.max_members:
                raise ArchiveSafetyError("archive member count exceeds configured limit")
            if member.issym() or member.islnk():
                link_code = _classify_link_target(safe, member.linkname, self.limits)
                self._record_link(link_code)
                continue
            if member.isdir():
                continue
            if not member.isfile():
                raise ArchiveSafetyError(f"unsupported special archive member: {safe!r}")
            self._account_regular_file(safe, member.size)
            handle = self._tar.extractfile(member)
            if handle is None:
                raise ArchiveSafetyError(f"unable to stream archive member: {safe!r}")
            digest = hashlib.sha256()
            cache_this = self._should_cache_control(safe, member.size)
            cached_chunks: list[bytes] = []
            observed = 0
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                observed += len(chunk)
                digest.update(chunk)
                if cache_this:
                    cached_chunks.append(chunk)
            if observed != member.size:
                raise ArchiveSafetyError(f"archive member size changed while streaming: {safe!r}")
            self._sha256_cache[safe] = digest.hexdigest()
            if cache_this:
                payload = b"".join(cached_chunks)
                self._byte_cache[safe] = payload
                self._cached_control_bytes += len(payload)
            self._members[safe] = member
            regular_names.append(safe)
        self.inspection.root_prefix = self._common_root(regular_names)
        compressed = archive_bytes
        if (
            compressed > 0
            and self.inspection.total_uncompressed_bytes > 512 * 1024**2
            and self.inspection.total_uncompressed_bytes // compressed > self.limits.max_compression_ratio
        ):
            raise ArchiveSafetyError("archive compression ratio exceeds configured limit")

    def _should_cache_control(self, name: str, size: int) -> bool:
        if size > 16 * 1024**2 or self._cached_control_bytes + size > 96 * 1024**2:
            return False
        base = name.rsplit("/", 1)[-1]
        if base in {
            "SHA256SUMS", "schema_manifest.json", "evidence_integrity_state.json",
            "action_runs.tsv", "action_events.tsv", "process_observations.tsv",
            "main_executable_observations.tsv", "candidates.tsv", "sample_sources.tsv",
            "content_bindings.tsv", "sample_lifecycle.tsv", "process_executable_handles.tsv",
            "process_executable_bindings.tsv", "executables.tsv", "active_executables.tsv",
            "collection_summary.txt",
        }:
            return True
        return False

    def _account_regular_file(self, name: str, size: int) -> None:
        if size < 0 or size > self.limits.max_member_bytes:
            raise ArchiveSafetyError(f"archive member size exceeds configured limit: {name!r}")
        self.inspection.regular_file_count += 1
        self.inspection.total_uncompressed_bytes += size
        if self.inspection.total_uncompressed_bytes > self.limits.max_total_bytes:
            raise ArchiveSafetyError("archive total uncompressed bytes exceed configured limit")

    def names(self) -> Iterator[str]:
        yield from sorted(self._dir_files or self._members)

    def logical_name(self, relative: str) -> str:
        relative = _safe_member_name(relative, self.limits)
        prefix = self.inspection.root_prefix
        return f"{prefix}/{relative}" if prefix else relative

    def exists(self, relative: str) -> bool:
        name = self.logical_name(relative)
        return name in self._dir_files or name in self._members

    def has_prefix(self, relative: str) -> bool:
        name = self.logical_name(relative).rstrip("/") + "/"
        return any(candidate.startswith(name) for candidate in (self._dir_files or self._members))

    def size(self, relative: str) -> int:
        name = self.logical_name(relative)
        if name in self._dir_files:
            return self._dir_files[name].stat().st_size
        return self._members[name].size

    def open_binary(self, relative: str) -> BinaryIO:
        name = self.logical_name(relative)
        if name in self._byte_cache:
            return io.BytesIO(self._byte_cache[name])
        if name in self._dir_files:
            return self._dir_files[name].open("rb")
        member = self._members.get(name)
        if member is None or self._tar is None:
            raise FileNotFoundError(relative)
        handle = self._tar.extractfile(member)
        if handle is None:
            raise ArchiveSafetyError(f"unable to stream archive member: {name}")
        return handle

    def read_bytes(self, relative: str, limit: int = 64 * 1024**2) -> bytes:
        size = self.size(relative)
        if size > limit:
            raise ArchiveSafetyError(f"member exceeds read limit: {relative}")
        with self.open_binary(relative) as handle:
            data = handle.read(limit + 1)
        if len(data) > limit:
            raise ArchiveSafetyError(f"member exceeded read limit while streaming: {relative}")
        return data

    def read_text(self, relative: str, limit: int = 64 * 1024**2) -> str:
        return self.read_bytes(relative, limit).decode("utf-8", "replace")

    def sha256(self, relative: str) -> str:
        name = self.logical_name(relative)
        if name in self._sha256_cache:
            return self._sha256_cache[name]
        digest = hashlib.sha256()
        with self.open_binary(relative) as handle:
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(chunk)
        value = digest.hexdigest()
        self._sha256_cache[name] = value
        return value

    def copy_member(self, relative: str, destination: Path) -> str:
        digest = hashlib.sha256()
        destination.parent.mkdir(parents=True, exist_ok=True)
        temp = destination.with_name(destination.name + ".part")
        with self.open_binary(relative) as source, temp.open("xb") as target:
            for chunk in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(chunk)
                target.write(chunk)
        temp.replace(destination)
        return digest.hexdigest()


def sha256_path(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def parse_gnu_sha256sums(data: bytes) -> list[tuple[str, str]]:
    records: list[tuple[str, str]] = []
    for raw_line in data.splitlines():
        if not raw_line:
            continue
        escaped = raw_line.startswith(b"\\")
        if escaped:
            raw_line = raw_line[1:]
        if len(raw_line) < 67:
            raise ArchiveSafetyError("malformed SHA256SUMS line")
        digest = raw_line[:64].decode("ascii", "strict").lower()
        if len(digest) != 64 or any(ch not in "0123456789abcdef" for ch in digest):
            raise ArchiveSafetyError("invalid SHA-256 in manifest")
        separator = raw_line[64:66]
        if separator not in (b"  ", b" *"):
            raise ArchiveSafetyError("invalid SHA256SUMS separator")
        name_bytes = raw_line[66:]
        if escaped:
            decoded = bytearray()
            index = 0
            while index < len(name_bytes):
                current = name_bytes[index]
                if current != 0x5C:
                    decoded.append(current)
                    index += 1
                    continue
                index += 1
                if index >= len(name_bytes):
                    raise ArchiveSafetyError("truncated filename escape in SHA256SUMS")
                escaped_byte = name_bytes[index]
                if escaped_byte == ord("n"):
                    decoded.append(0x0A)
                elif escaped_byte == 0x5C:
                    decoded.append(0x5C)
                else:
                    raise ArchiveSafetyError("unknown filename escape in SHA256SUMS")
                index += 1
            name_bytes = bytes(decoded)
        name = name_bytes.decode("utf-8", "surrogateescape")
        while name.startswith("./"):
            name = name[2:]
        safe = _safe_member_name(name, ArchiveLimits())
        if not safe:
            raise ArchiveSafetyError("empty SHA256SUMS member")
        records.append((digest, safe))
    return records
