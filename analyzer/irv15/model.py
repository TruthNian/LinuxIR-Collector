from __future__ import annotations

import csv
import hashlib
import io
import json
import re
import sqlite3
import tarfile
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath
from typing import Iterable

from .archive import ArchiveSafetyError, EvidenceSource, parse_gnu_sha256sums, sha256_path


PROCESS_BOUND_OBJECT_KINDS = {"MAIN_EXE"}
HOST_BOUND_OBJECT_OWNERS = {"FILESYSTEM_CANDIDATE": "HOST_FILESYSTEM"}


def _binding_owner_scope(object_kind: str) -> str:
    """Return the identity namespace used by a v15 content binding.

    The v15.0 wire table retained the column name ``process_id`` even after
    content-addressed preservation was extended to host-filesystem objects.
    Its value is therefore an owner identifier for non-process object kinds.
    Keep that compatibility detail at the analyzer boundary instead of
    pretending every preserved object belongs to a process.
    """
    if object_kind in PROCESS_BOUND_OBJECT_KINDS or object_kind.startswith("MAPPING_"):
        return "PROCESS"
    if object_kind in HOST_BOUND_OBJECT_OWNERS:
        return "HOST"
    return "UNKNOWN"


def _analyze_v15_evidence_quality(
    result: "ValidationResult",
    clock_rows: list[dict[str, str]],
    identity_provider_rows: list[dict[str, str]],
    sample_rows: list[dict[str, str]],
) -> None:
    """Summarize non-blocking evidence-quality limitations introduced in 15.3."""
    offsets: list[int] = []
    skew_offsets: list[str] = []
    for row in clock_rows:
        offset = row.get("offset_seconds", "")
        if re.fullmatch(r"[+-]?\d+", offset):
            offsets.append(int(offset))
        if row.get("trust_state") == "UNTRUSTED_REFERENCE_SKEW":
            skew_offsets.append(offset or "UNKNOWN")
    result.counts["clock_records"] = len(clock_rows)
    result.counts["clock_offset_observations"] = len(offsets)
    result.counts["clock_untrusted_reference_skew"] = len(skew_offsets)
    result.counts["clock_max_abs_offset_seconds"] = max((abs(value) for value in offsets), default=0)
    if skew_offsets:
        rendered_offsets = ",".join(skew_offsets[:8])
        if len(skew_offsets) > 8:
            rendered_offsets += f",+{len(skew_offsets) - 8}_more"
        result.add(
            "WARNING",
            "CLOCK_UNTRUSTED_REFERENCE_SKEW",
            f"records={len(skew_offsets)}; offset_seconds={rendered_offsets}",
        )

    identity_counts = {"strong": 0, "weak": 0, "locator_only": 0, "unknown": 0}
    for row in identity_provider_rows:
        strength = row.get("strength", "")
        observation_state = row.get("observation_state", "")
        if strength == "WEAK" or observation_state == "WEAK_IDENTITY":
            identity_counts["weak"] += 1
        elif strength == "LOCATOR_ONLY" or observation_state == "LOCATOR_ONLY":
            identity_counts["locator_only"] += 1
        elif strength in {"STRONG", "CONTENT_STRONG"} or observation_state == "STRONG_IDENTITY":
            identity_counts["strong"] += 1
        else:
            identity_counts["unknown"] += 1
    result.counts["main_executable_identity_provider_rows"] = len(identity_provider_rows)
    for quality, count in identity_counts.items():
        result.counts[f"main_executable_identity_{quality}"] = count
    if identity_counts["weak"]:
        result.add(
            "WARNING",
            "MAIN_EXE_WEAK_IDENTITY",
            f"observations={identity_counts['weak']}",
        )
    if identity_counts["locator_only"]:
        result.add(
            "WARNING",
            "MAIN_EXE_LOCATOR_ONLY_IDENTITY",
            f"observations={identity_counts['locator_only']}",
        )

    weak_samples = [
        row.get("source_id", "UNKNOWN")
        for row in sample_rows
        if row.get("copy_state") == "WEAK_IDENTITY"
    ]
    result.counts["weak_identity_samples"] = len(weak_samples)
    if weak_samples:
        rendered_sources = ",".join(weak_samples[:8])
        if len(weak_samples) > 8:
            rendered_sources += f",+{len(weak_samples) - 8}_more"
        result.add(
            "WARNING",
            "SAMPLE_WEAK_IDENTITY",
            f"samples={len(weak_samples)}; source_ids={rendered_sources}",
        )


@dataclass
class ValidationResult:
    source: str
    format: str = "unknown"
    schema_version: str = "unknown"
    release_id: str = "unknown"
    archive_sha256: str | None = None
    manifest_present: bool = False
    manifest_valid: bool = False
    seal_state: str = "UNSEALED"
    transport_state: str = "NOT_VERIFIED"
    offline_analysis_state: str = "NOT_RUN"
    disposition: str = "REJECT_OR_MANUAL_SALVAGE"
    acquisition_state: str = "UNKNOWN"
    volatile_state: str = "UNKNOWN"
    sample_state: str = "UNKNOWN"
    host_advisory_state: str = "UNKNOWN"
    counts: dict[str, int] = field(default_factory=dict)
    issues: list[dict[str, str]] = field(default_factory=list)

    def add(self, severity: str, code: str, message: str, domain: str = "analysis") -> None:
        self.issues.append({"severity": severity, "code": code, "message": message, "domain": domain})

    @property
    def has_errors(self) -> bool:
        return any(item["severity"] == "ERROR" for item in self.issues)

    @property
    def unsafe_for_analysis(self) -> bool:
        return any(
            item["severity"] == "ERROR" and item.get("domain") in {"archive", "schema", "seal", "transport"}
            for item in self.issues
        )

    def as_dict(self) -> dict:
        return {
            "source": self.source,
            "format": self.format,
            "schema_version": self.schema_version,
            "release_id": self.release_id,
            "archive_sha256": self.archive_sha256,
            "manifest_present": self.manifest_present,
            "manifest_valid": self.manifest_valid,
            "seal_state": self.seal_state,
            "transport_state": self.transport_state,
            "offline_analysis_state": self.offline_analysis_state,
            "disposition": self.disposition,
            "acquisition_state": self.acquisition_state,
            "volatile_state": self.volatile_state,
            "sample_state": self.sample_state,
            "host_advisory_state": self.host_advisory_state,
            "counts": self.counts,
            "issues": self.issues,
        }


def _dict_rows(source: EvidenceSource, relative: str) -> list[dict[str, str]]:
    if not source.exists(relative):
        return []
    text = source.read_text(relative)
    return list(csv.DictReader(io.StringIO(text), delimiter="\t"))


def _validate_control_rows(
    result: ValidationResult,
    relative: str,
    rows: list[dict[str, str]],
    required_fields: set[str],
) -> None:
    for index, row in enumerate(rows, start=2):
        if None in row:
            result.add("ERROR", "CONTROL_TSV_EXTRA_COLUMNS", f"{relative}:{index}", "seal")
        missing_columns = sorted(required_fields - set(row))
        if missing_columns:
            result.add(
                "ERROR", "CONTROL_TSV_REQUIRED_COLUMNS_MISSING",
                f"{relative}:{','.join(missing_columns)}", "schema",
            )
            return
        for field in required_fields:
            if row.get(field) in (None, ""):
                result.add("ERROR", "CONTROL_TSV_EMPTY_FIELD", f"{relative}:{index}:{field}", "seal")


def _row_count(source: EvidenceSource, relative: str) -> int:
    return len(_dict_rows(source, relative))


def _exact_tsv_header(
    result: ValidationResult,
    source: EvidenceSource,
    relative: str,
    expected: tuple[str, ...],
    code: str,
) -> bool:
    """Validate a wire-table header without trusting DictReader's recovery."""
    if not source.exists(relative):
        result.add("ERROR", f"{code}_MISSING", relative, "schema")
        return False
    try:
        data = source.read_text(relative, limit=1024 * 1024)
    except Exception as exc:
        result.add("ERROR", f"{code}_READ_FAILED", f"{relative}:{exc}", "seal")
        return False
    lines = data.splitlines()
    observed = tuple(lines[0].split("\t")) if lines else tuple()
    if observed != expected:
        result.add("ERROR", f"{code}_HEADER_INVALID", f"{relative}:{observed!r}", "schema")
        return False
    return True


def _uint_field(result: ValidationResult, value: str, location: str, *, allow_zero: bool = True) -> bool:
    if not value or not value.isdigit() or (not allow_zero and value == "0"):
        result.add("ERROR", "INV_PRIORITY_NUMERIC_FIELD", f"{location}:{value!r}")
        return False
    return True


def _safe_transaction_component(value: str) -> bool:
    return bool(value) and re.fullmatch(r"[A-Za-z0-9._-]+", value) is not None


PRIORITY_TX_HEADER = (
    "process_id", "pid", "transaction_id", "start_ticks_pre", "start_ticks_post",
    "identity_state", "sample_result", "network_result",
)
FD_INDEX_HEADER = ("snapshot_id", "fd", "target_path_hex", "target_raw_ref", "target_kind", "socket_inode")
FD_SNAPSHOT_HEADER = (
    "snapshot_id", "phase", "start_epoch", "start_monotonic_ns", "end_epoch",
    "end_monotonic_ns", "observed_fds", "socket_fds", "bounded", "snapshot_state",
    "read_failures",
)
NETWORK_INDEX_HEADER = (
    "fd_snapshot_id", "table_name", "netns_inode", "source_path", "artifact_ref",
    "capture_start_epoch", "capture_start_monotonic_ns", "capture_end_epoch",
    "capture_end_monotonic_ns", "status", "bytes", "limit_bytes", "stderr_ref",
    "raw_budget_state",
)
CLOCK_HEADER = (
    "clock_id", "realtime_epoch", "monotonic_ns", "timezone_raw_ref",
    "reference_epoch", "offset_seconds", "trust_state",
)
MAIN_EXE_IDENTITY_PROVIDER_HEADER = (
    "snapshot_id", "process_id", "pid", "provider", "strength",
    "observation_state", "target_raw_ref",
)
SAMPLE_SOURCE_IDENTITIES_HEADER = (
    "source_id", "pre_provider", "pre_strength", "post_provider",
    "post_strength", "identity_state",
)
PROCESS_RAW_COMPACTION_HEADER = (
    "snapshot_id", "optimization_state", "bundle_format", "bundle_ref",
    "source_loose_file_count", "bundle_member_file_count",
    "retained_loose_file_count", "relocated_loose_file_count",
    "relocation_failure_count", "bundle_bytes", "detail", "diagnostic_ref",
    "recovery_path_hex",
)


def _main_executable_identity_key(row: dict[str, str]) -> tuple[str, str, str, str]:
    return (
        row.get("snapshot_id", ""),
        row.get("process_id", ""),
        row.get("pid", ""),
        row.get("target_raw_ref", ""),
    )


def _validate_main_executable_identity_ownership(
    result: ValidationResult,
    main_executables: list[dict[str, str]],
    provider_rows: list[dict[str, str]],
) -> None:
    """Require every provider row to belong to one executable observation.

    Multiple provider observations for one executable are valid.  What is not
    valid is an executable without any provider, or a provider whose complete
    snapshot/process/pid/target tuple cannot identify exactly one executable.
    """
    observations_by_key: dict[tuple[str, str, str, str], list[dict[str, str]]] = {}
    observation_bases: set[tuple[str, str, str]] = set()
    for row in main_executables:
        key = _main_executable_identity_key(row)
        observations_by_key.setdefault(key, []).append(row)
        observation_bases.add(key[:3])
    providers_by_key: dict[tuple[str, str, str, str], list[dict[str, str]]] = {}
    for row in provider_rows:
        key = _main_executable_identity_key(row)
        providers_by_key.setdefault(key, []).append(row)

    for key, observations in observations_by_key.items():
        providers = providers_by_key.get(key, [])
        if len(observations) > 1:
            result.add(
                "ERROR", "INV_MAIN_EXE_IDENTITY_OBSERVATION_AMBIGUOUS",
                f"key={key!r}; observations={len(observations)}",
            )
        if not providers:
            result.add(
                "ERROR", "INV_MAIN_EXE_IDENTITY_PROVIDER_MISSING",
                f"key={key!r}",
            )

    matched_provider_rows = 0
    for key, providers in providers_by_key.items():
        observations = observations_by_key.get(key, [])
        if len(observations) == 1:
            matched_provider_rows += len(providers)
            continue
        if len(observations) > 1:
            code = "INV_MAIN_EXE_IDENTITY_PROVIDER_AMBIGUOUS"
        elif key[:3] in observation_bases:
            code = "INV_MAIN_EXE_IDENTITY_PROVIDER_TARGET_MISMATCH"
        else:
            code = "INV_MAIN_EXE_IDENTITY_PROVIDER_ORPHAN"
        result.add("ERROR", code, f"key={key!r}; providers={len(providers)}")
    result.counts["main_executable_identity_provider_matched_rows"] = matched_provider_rows


def _validate_sample_source_identity_contract(
    result: ValidationResult,
    samples: list[dict[str, str]],
    identity_rows: list[dict[str, str]],
) -> None:
    samples_by_source: dict[str, list[dict[str, str]]] = {}
    for row in samples:
        samples_by_source.setdefault(row.get("source_id", ""), []).append(row)
    identities_by_source: dict[str, list[dict[str, str]]] = {}
    valid_strengths = {"STRONG", "CONTENT_STRONG", "WEAK", "LOCATOR_ONLY", "UNKNOWN"}
    valid_states = {"STABLE", "WEAK_IDENTITY", "CHANGED_DURING_READ", "UNKNOWN_BOUNDED"}
    for index, row in enumerate(identity_rows, start=2):
        source_id = row.get("source_id", "")
        identities_by_source.setdefault(source_id, []).append(row)
        location = f"03_samples/source_identities.tsv:{index}:{source_id}"
        if source_id not in samples_by_source:
            result.add("ERROR", "INV_SAMPLE_SOURCE_IDENTITY_ORPHAN", location)
        for field_name in ("pre_strength", "post_strength"):
            if row.get(field_name) not in valid_strengths:
                result.add(
                    "ERROR", "INV_SAMPLE_SOURCE_IDENTITY_STRENGTH_INVALID",
                    f"{location}:{field_name}:{row.get(field_name, '')!r}",
                )
        if row.get("identity_state") not in valid_states:
            result.add(
                "ERROR", "INV_SAMPLE_SOURCE_IDENTITY_STATE_INVALID",
                f"{location}:{row.get('identity_state', '')!r}",
            )
    for source_id, rows in identities_by_source.items():
        if len(rows) != 1:
            result.add(
                "ERROR", "INV_SAMPLE_SOURCE_IDENTITY_COUNT",
                f"source_id={source_id}; rows={len(rows)}",
            )
    for row in samples:
        if row.get("completeness") != "FULL" or row.get("copy_state") not in {"STABLE", "WEAK_IDENTITY"}:
            continue
        source_id = row.get("source_id", "")
        identities = identities_by_source.get(source_id, [])
        if len(identities) != 1:
            result.add(
                "ERROR", "INV_FULL_SAMPLE_SOURCE_IDENTITY_COUNT",
                f"source_id={source_id}; rows={len(identities)}",
            )
            continue
        if identities[0].get("identity_state") != row.get("copy_state"):
            result.add(
                "ERROR", "INV_FULL_SAMPLE_SOURCE_IDENTITY_MISMATCH",
                f"source_id={source_id}; sample={row.get('copy_state')}; "
                f"identity={identities[0].get('identity_state')}",
            )
    result.counts["sample_source_identity_rows"] = len(identity_rows)


def _safe_inner_process_member(name: str) -> str | None:
    if "\x00" in name or len(name.encode("utf-8", "surrogateescape")) > 4096:
        return None
    path = PurePosixPath(name)
    if path.is_absolute() or any(part == ".." for part in path.parts):
        return None
    parts = tuple(part for part in path.parts if part not in {"", "."})
    if not parts or parts[0] != "processes":
        return None
    return "/".join(parts)


def _source_ref_exists(
    source: EvidenceSource,
    result: ValidationResult,
    reference: str,
    code: str,
    location: str,
) -> bool:
    try:
        exists = source.exists(reference)
    except (ArchiveSafetyError, ValueError) as exc:
        result.add("ERROR", code, f"{location}:{reference!r}:{exc}", "seal")
        return False
    if not exists:
        result.add("ERROR", code, f"{location}:{reference}", "seal")
        return False
    return True


def _validate_process_raw_bundle(
    source: EvidenceSource,
    result: ValidationResult,
    row: dict[str, str],
    location: str,
) -> None:
    bundle_ref = row.get("bundle_ref", "")
    if not _source_ref_exists(
        source, result, bundle_ref, "INV_PROCESS_RAW_BUNDLE_MISSING", location
    ):
        return
    declared_bytes = row.get("bundle_bytes", "")
    if not declared_bytes.isdigit():
        result.add("ERROR", "INV_PROCESS_RAW_BUNDLE_BYTES_INVALID", location)
    elif source.size(bundle_ref) != int(declared_bytes):
        result.add("ERROR", "INV_PROCESS_RAW_BUNDLE_SIZE_MISMATCH", location, "seal")
    declared_members = row.get("bundle_member_file_count", "")
    if not declared_members.isdigit():
        result.add("ERROR", "INV_PROCESS_RAW_BUNDLE_MEMBER_COUNT_INVALID", location)
        return
    regular_members = 0
    seen_members: set[str] = set()
    try:
        with source.open_binary(bundle_ref) as handle:
            with tarfile.open(fileobj=handle, mode="r|") as bundle:
                for member_index, member in enumerate(bundle, start=1):
                    if member_index > source.limits.max_process_bundle_members:
                        result.add("ERROR", "INV_PROCESS_RAW_BUNDLE_MEMBER_LIMIT", location, "seal")
                        break
                    normalized = _safe_inner_process_member(member.name)
                    if normalized is None:
                        result.add(
                            "ERROR", "INV_PROCESS_RAW_BUNDLE_PATH_INVALID",
                            f"{location}:{member.name!r}", "seal",
                        )
                        continue
                    if normalized in seen_members:
                        result.add(
                            "ERROR", "INV_PROCESS_RAW_BUNDLE_DUPLICATE_MEMBER",
                            f"{location}:{normalized}", "seal",
                        )
                    seen_members.add(normalized)
                    if member.isdir():
                        continue
                    if not member.isfile():
                        result.add(
                            "ERROR", "INV_PROCESS_RAW_BUNDLE_MEMBER_TYPE_INVALID",
                            f"{location}:{member.name!r}", "seal",
                        )
                        continue
                    regular_members += 1
                    if PurePosixPath(normalized).name in {"status.raw", "cmdline.raw", "link_exe.raw"}:
                        loose_ref = f"01_raw/volatile/{normalized}"
                        _source_ref_exists(
                            source,
                            result,
                            loose_ref,
                            "INV_PROCESS_RAW_REQUIRED_LOOSE_REF_MISSING",
                            location,
                        )
    except (tarfile.TarError, OSError, EOFError) as exc:
        result.add("ERROR", "INV_PROCESS_RAW_BUNDLE_READ_FAILED", f"{location}:{exc}", "seal")
        return
    if regular_members != int(declared_members):
        result.add(
            "ERROR", "INV_PROCESS_RAW_BUNDLE_MEMBER_COUNT_MISMATCH",
            f"{location}:actual={regular_members}:declared={declared_members}", "seal",
        )


def _validate_process_raw_compaction_contract(
    source: EvidenceSource,
    result: ValidationResult,
    rows: list[dict[str, str]],
) -> None:
    result.counts["process_raw_compaction_rows"] = len(rows)
    if len(rows) != 1:
        result.add("ERROR", "INV_PROCESS_RAW_COMPACTION_ROW_COUNT", str(len(rows)))
    valid_states = {"COMPLETE", "PARTIAL", "FAILED", "SKIPPED", "BOUNDED_TIME", "BOUNDED_BYTES"}
    numeric_fields = (
        "source_loose_file_count", "bundle_member_file_count", "retained_loose_file_count",
        "relocated_loose_file_count", "relocation_failure_count", "bundle_bytes",
    )
    for index, row in enumerate(rows, start=2):
        location = f"01_raw/volatile/process_raw_compaction.tsv:{index}"
        state = row.get("optimization_state", "")
        if state not in valid_states:
            result.add("ERROR", "INV_PROCESS_RAW_COMPACTION_STATE_INVALID", f"{location}:{state!r}")
        if row.get("bundle_format") != "TAR_UNCOMPRESSED":
            result.add(
                "ERROR", "INV_PROCESS_RAW_COMPACTION_FORMAT_INVALID",
                f"{location}:{row.get('bundle_format', '')!r}",
            )
        for field_name in numeric_fields:
            value = row.get(field_name, "")
            if value != "UNKNOWN" and not value.isdigit():
                result.add(
                    "ERROR", "INV_PROCESS_RAW_COMPACTION_NUMERIC_INVALID",
                    f"{location}:{field_name}:{value!r}",
                )
        bundle_ref = row.get("bundle_ref", "")
        if state == "COMPLETE" and bundle_ref == "NONE":
            result.add("ERROR", "INV_PROCESS_RAW_COMPLETE_WITHOUT_BUNDLE", location)
        if bundle_ref != "NONE" and state in {"COMPLETE", "PARTIAL"}:
            _validate_process_raw_bundle(source, result, row, location)
        elif bundle_ref != "NONE":
            result.add(
                "ERROR", "INV_PROCESS_RAW_UNEXPECTED_BUNDLE_STATE",
                f"{location}:{state}:{bundle_ref}",
            )
        diagnostic_ref = row.get("diagnostic_ref", "")
        if diagnostic_ref not in {"NONE", "MULTIPLE_DIAGNOSTICS_IN_ACTION_DIR"}:
            _source_ref_exists(
                source,
                result,
                diagnostic_ref,
                "INV_PROCESS_RAW_DIAGNOSTIC_REF_MISSING",
                location,
            )
        recovery_hex = row.get("recovery_path_hex", "")
        if recovery_hex not in {"NONE", "UNAVAILABLE"} and (
            len(recovery_hex) % 2 != 0
            or any(character not in "0123456789abcdef" for character in recovery_hex)
        ):
            result.add(
                "ERROR", "INV_PROCESS_RAW_RECOVERY_PATH_HEX_INVALID",
                f"{location}:{recovery_hex!r}",
            )
        if state != "COMPLETE":
            continue
        required_numeric = {field_name: row.get(field_name, "") for field_name in numeric_fields}
        if not all(value.isdigit() for value in required_numeric.values()):
            result.add("ERROR", "INV_PROCESS_RAW_COMPLETE_NUMERIC_INCOMPLETE", location)
            continue
        source_count = int(required_numeric["source_loose_file_count"])
        member_count = int(required_numeric["bundle_member_file_count"])
        retained_count = int(required_numeric["retained_loose_file_count"])
        relocated_count = int(required_numeric["relocated_loose_file_count"])
        failure_count = int(required_numeric["relocation_failure_count"])
        if source_count != member_count:
            result.add("ERROR", "INV_PROCESS_RAW_COMPLETE_SOURCE_MEMBER_MISMATCH", location)
        if source_count != retained_count + relocated_count:
            result.add("ERROR", "INV_PROCESS_RAW_COMPLETE_ACCOUNTING_MISMATCH", location)
        if failure_count != 0:
            result.add("ERROR", "INV_PROCESS_RAW_COMPLETE_WITH_RELOCATION_FAILURE", location)
        if recovery_hex in {"NONE", "UNAVAILABLE"}:
            result.add("ERROR", "INV_PROCESS_RAW_COMPLETE_WITHOUT_RECOVERY_LOCATOR", location)


def _validate_priority_transaction_contract(
    source: EvidenceSource,
    result: ValidationResult,
    schema: dict,
    process_ids: set[str],
) -> None:
    """Validate the table-declared transaction/network evidence contract.

    This is deliberately conditional on the schema declaration so legacy
    archives remain analyzable.  The validator checks relationships between
    control rows and evidence artifacts; it never opens or executes samples.
    """
    tables = schema.get("tables", {})
    # Legacy archives carried an older priority_transactions table. Enforce
    # this contract only when the schema explicitly declares the new table,
    # not merely because a legacy file with the same name exists.
    declared = "priority_transactions" in tables
    if not declared:
        return
    tx_path = "02_host_advisory/priority_transactions.tsv"
    if not _exact_tsv_header(result, source, tx_path, PRIORITY_TX_HEADER, "PRIORITY_TX"):
        return
    tx_rows = _dict_rows(source, tx_path)
    result.counts["priority_transactions"] = len(tx_rows)
    all_process_ids = set(process_ids)
    process_pid_map: dict[str, str] = {}
    for row in _dict_rows(source, "01_raw/volatile/process_observations.tsv"):
        if row.get("boot_id") and row.get("pid") and row.get("start_ticks_pre"):
            process_id = f"{row['boot_id']}_{row['pid']}_{row['start_ticks_pre']}"
            all_process_ids.add(process_id)
            process_pid_map[process_id] = row["pid"]
    tx_keys: set[tuple[str, str]] = set()

    valid_identity = {"STABLE", "CHANGED_DURING_READ", "CHANGED_BEFORE_TRANSACTION"}
    valid_network = {
        "SUCCESS", "DENIED", "PARTIAL", "BOUNDED_TIME", "BOUNDED_BYTES",
        "CHANGED_DURING_READ", "UNKNOWN",
    }
    for index, row in enumerate(tx_rows, start=2):
        process_id = row.get("process_id", "")
        tx = row.get("transaction_id", "")
        location = f"{tx_path}:{index}"
        malformed = False
        if not _safe_transaction_component(process_id):
            result.add("ERROR", "INV_PRIORITY_TX_PROCESS_ID_INVALID", f"{location}:{process_id!r}")
            malformed = True
        elif process_id not in all_process_ids:
            result.add("ERROR", "INV_PRIORITY_TX_UNKNOWN_PROCESS", f"{location}:{process_id}")
        expected_pid = process_pid_map.get(process_id)
        if expected_pid and row.get("pid") != expected_pid:
            result.add("ERROR", "INV_PRIORITY_TX_PID_MISMATCH", f"{location}:{row.get('pid')}:{expected_pid}")
        key = (process_id, tx)
        if key in tx_keys:
            result.add("ERROR", "INV_PRIORITY_TX_DUPLICATE", f"{location}:{process_id}:{tx}")
        tx_keys.add(key)
        if not _uint_field(result, row.get("pid", ""), f"{location}:pid"):
            malformed = True
        if tx not in {"tx1", "tx2"}:
            result.add("ERROR", "INV_PRIORITY_TX_ID_INVALID", f"{location}:{tx!r}")
            malformed = True
        for field_name in ("start_ticks_pre", "start_ticks_post"):
            if not _uint_field(result, row.get(field_name, ""), f"{location}:{field_name}"):
                malformed = True
        if row.get("identity_state") not in valid_identity:
            result.add("ERROR", "INV_PRIORITY_TX_IDENTITY_INVALID", f"{location}:{row.get('identity_state', '')!r}")
            malformed = True
        sample_result = row.get("sample_result", "")
        if not (sample_result.isdigit() or sample_result in {"UNKNOWN", "NONE"}):
            result.add("ERROR", "INV_PRIORITY_TX_SAMPLE_RESULT_INVALID", f"{location}:{sample_result!r}")
            malformed = True
        network_result = row.get("network_result", "")
        if network_result not in valid_network:
            result.add("ERROR", "INV_PRIORITY_TX_NETWORK_RESULT_INVALID", f"{location}:{network_result!r}")
            malformed = True
        if malformed or not _safe_transaction_component(process_id) or tx not in {"tx1", "tx2"}:
            continue

        # A pre-transaction identity change intentionally has no volatile
        # children. Empty directories are not evidence members and cannot be
        # asserted by the offline analyzer.
        if row.get("identity_state") == "CHANGED_BEFORE_TRANSACTION":
            continue
        tx_dir = f"01_raw/volatile/priority_transactions/{process_id}/{tx}"
        if not source.has_prefix(tx_dir):
            result.add("ERROR", "INV_PRIORITY_TX_DIR_MISSING", f"{location}:{tx_dir}", "seal")
            continue
        for required in ("link_ns_net.raw", "fd_pre_index.tsv", "fd_post_index.tsv", "fd_snapshots.tsv", "net_index.tsv"):
            if not source.exists(f"{tx_dir}/{required}"):
                result.add("ERROR", "INV_PRIORITY_TX_ARTIFACT_MISSING", f"{location}:{tx_dir}/{required}", "seal")

        index_ids: dict[str, set[str]] = {"pre": set(), "post": set()}
        for phase in ("pre", "post"):
            path = f"{tx_dir}/fd_{phase}_index.tsv"
            if not _exact_tsv_header(result, source, path, FD_INDEX_HEADER, "FD_INDEX"):
                continue
            fd_rows = _dict_rows(source, path)
            result.counts["priority_fd_rows"] = result.counts.get("priority_fd_rows", 0) + len(fd_rows)
            for fd_index, fd_row in enumerate(fd_rows, start=2):
                fd_location = f"{path}:{fd_index}"
                snap_id = fd_row.get("snapshot_id", "")
                if not snap_id:
                    result.add("ERROR", "INV_FD_INDEX_SNAPSHOT_ID_EMPTY", fd_location)
                else:
                    index_ids[phase].add(snap_id)
                if not _uint_field(result, fd_row.get("fd", ""), f"{fd_location}:fd"):
                    pass
                target_ref = fd_row.get("target_raw_ref", "")
                if target_ref in {"", "NONE"} or not source.exists(target_ref):
                    result.add("ERROR", "INV_FD_TARGET_REF_MISSING", f"{fd_location}:{target_ref}", "seal")
                path_hex = fd_row.get("target_path_hex", "")
                if path_hex != "UNAVAILABLE" and (not path_hex or len(path_hex) % 2 or any(ch not in "0123456789abcdef" for ch in path_hex)):
                    result.add("ERROR", "INV_FD_TARGET_HEX_INVALID", f"{fd_location}:{path_hex!r}")
                if fd_row.get("target_kind") not in {"SOCKET", "NON_SOCKET"}:
                    result.add("ERROR", "INV_FD_TARGET_KIND_INVALID", f"{fd_location}:{fd_row.get('target_kind', '')!r}")
                inode = fd_row.get("socket_inode", "")
                if inode not in {"NONE", "UNKNOWN"} and not inode.isdigit():
                    result.add("ERROR", "INV_FD_SOCKET_INODE_INVALID", f"{fd_location}:{inode!r}")

        snap_path = f"{tx_dir}/fd_snapshots.tsv"
        snap_ids: dict[str, set[str]] = {"pre": set(), "post": set()}
        snap_rows_by_phase: dict[str, list[dict[str, str]]] = {"pre": [], "post": []}
        if _exact_tsv_header(result, source, snap_path, FD_SNAPSHOT_HEADER, "FD_SNAPSHOT"):
            for snap_index, snap_row in enumerate(_dict_rows(source, snap_path), start=2):
                snap_location = f"{snap_path}:{snap_index}"
                phase = snap_row.get("phase", "")
                if phase not in snap_ids:
                    result.add("ERROR", "INV_FD_SNAPSHOT_PHASE_INVALID", f"{snap_location}:{phase!r}")
                    continue
                snap_id = snap_row.get("snapshot_id", "")
                snap_ids[phase].add(snap_id)
                snap_rows_by_phase[phase].append(snap_row)
                for field_name in ("start_epoch", "start_monotonic_ns", "end_epoch", "end_monotonic_ns", "observed_fds", "socket_fds", "read_failures"):
                    _uint_field(result, snap_row.get(field_name, ""), f"{snap_location}:{field_name}")
                if snap_row.get("bounded") not in {"0", "1"}:
                    result.add("ERROR", "INV_FD_SNAPSHOT_BOUNDED_INVALID", f"{snap_location}:{snap_row.get('bounded', '')!r}")
                state = snap_row.get("snapshot_state", "")
                if state not in {"SUCCESS", "EMPTY_VALIDATED", "DENIED", "RACED", "PARTIAL", "BOUNDED_COUNT"}:
                    result.add("ERROR", "INV_FD_SNAPSHOT_STATE_INVALID", f"{snap_location}:{state!r}")
                if snap_row.get("start_monotonic_ns", "0").isdigit() and snap_row.get("end_monotonic_ns", "0").isdigit() and int(snap_row["end_monotonic_ns"]) < int(snap_row["start_monotonic_ns"]):
                    result.add("ERROR", "INV_FD_SNAPSHOT_TIME_REVERSED", snap_location)
                if state == "BOUNDED_COUNT" and snap_row.get("bounded") != "1":
                    result.add("ERROR", "INV_FD_SNAPSHOT_BOUND_STATE_MISMATCH", snap_location)
                if state == "EMPTY_VALIDATED" and snap_row.get("observed_fds") != "0":
                    result.add("ERROR", "INV_FD_SNAPSHOT_EMPTY_COUNT_MISMATCH", snap_location)
                if state == "SUCCESS" and snap_row.get("read_failures") != "0":
                    result.add("ERROR", "INV_FD_SNAPSHOT_SUCCESS_WITH_READ_FAILURE", snap_location)
        if len(snap_rows_by_phase["pre"]) != 1 or len(snap_rows_by_phase["post"]) != 1:
            result.add("ERROR", "INV_FD_SNAPSHOT_PHASE_COUNT", f"{tx_dir}:pre={len(snap_rows_by_phase['pre'])}:post={len(snap_rows_by_phase['post'])}")
        for phase in ("pre", "post"):
            if index_ids[phase] and not index_ids[phase].issubset(snap_ids[phase]):
                result.add("ERROR", "INV_FD_SNAPSHOT_STATE_MISSING", f"{tx_dir}:{phase}")

        net_path = f"{tx_dir}/net_index.tsv"
        net_rows: list[dict[str, str]] = []
        if _exact_tsv_header(result, source, net_path, NETWORK_INDEX_HEADER, "NETWORK_INDEX"):
            net_rows = _dict_rows(source, net_path)
            result.counts["priority_network_rows"] = result.counts.get("priority_network_rows", 0) + len(net_rows)
            valid_tables = {"tcp", "tcp6", "udp", "udp6", "raw", "raw6", "unix", "netlink"}
            valid_status = {"NOT_PRESENT", "FULL", "EMPTY_VALIDATED", "BOUNDED_TIME", "BOUNDED_BYTES", "READ_FAILED", "UNSUPPORTED"}
            observed_tables: set[str] = set()
            for net_index, net_row in enumerate(net_rows, start=2):
                net_location = f"{net_path}:{net_index}"
                if net_row.get("table_name") not in valid_tables:
                    result.add("ERROR", "INV_NETWORK_TABLE_INVALID", f"{net_location}:{net_row.get('table_name', '')!r}")
                table_name = net_row.get("table_name", "")
                if table_name in observed_tables:
                    result.add("ERROR", "INV_NETWORK_TABLE_DUPLICATE", net_location)
                observed_tables.add(table_name)
                if net_row.get("fd_snapshot_id") not in snap_ids["pre"]:
                    result.add("ERROR", "INV_NETWORK_FD_SNAPSHOT_MISMATCH", net_location)
                if net_row.get("netns_inode") not in {"UNKNOWN"} and not net_row.get("netns_inode", "").isdigit():
                    result.add("ERROR", "INV_NETWORK_NETNS_INVALID", f"{net_location}:{net_row.get('netns_inode', '')!r}")
                if net_row.get("source_path") != f"/proc/{row.get('pid')}/net/{net_row.get('table_name', '')}":
                    result.add("ERROR", "INV_NETWORK_SOURCE_PATH_INVALID", net_location)
                if net_row.get("status") not in valid_status:
                    result.add("ERROR", "INV_NETWORK_STATUS_INVALID", f"{net_location}:{net_row.get('status', '')!r}")
                for field_name in ("capture_start_epoch", "capture_start_monotonic_ns", "capture_end_epoch", "capture_end_monotonic_ns", "bytes", "limit_bytes"):
                    _uint_field(result, net_row.get(field_name, ""), f"{net_location}:{field_name}")
                if net_row.get("capture_start_monotonic_ns", "0").isdigit() and net_row.get("capture_end_monotonic_ns", "0").isdigit() and int(net_row["capture_end_monotonic_ns"]) < int(net_row["capture_start_monotonic_ns"]):
                    result.add("ERROR", "INV_NETWORK_TIME_REVERSED", net_location)
                artifact = net_row.get("artifact_ref", "")
                if artifact != "NONE" and not source.exists(artifact):
                    result.add("ERROR", "INV_NETWORK_ARTIFACT_MISSING", f"{net_location}:{artifact}", "seal")
                elif artifact != "NONE" and net_row.get("bytes", "").isdigit() and source.size(artifact) != int(net_row["bytes"]):
                    result.add("ERROR", "INV_NETWORK_ARTIFACT_SIZE_MISMATCH", f"{net_location}:{artifact}", "seal")
                if net_row.get("status") == "FULL" and (artifact == "NONE" or not net_row.get("bytes", "").isdigit() or int(net_row.get("bytes", "0")) <= 0):
                    result.add("ERROR", "INV_NETWORK_FULL_WITHOUT_BYTES", net_location)
                if net_row.get("status") == "EMPTY_VALIDATED" and (artifact == "NONE" or net_row.get("bytes") != "0"):
                    result.add("ERROR", "INV_NETWORK_EMPTY_SEMANTICS_INVALID", net_location)
                if net_row.get("status") == "NOT_PRESENT" and (artifact != "NONE" or net_row.get("bytes") != "0"):
                    result.add("ERROR", "INV_NETWORK_NOT_PRESENT_SEMANTICS_INVALID", net_location)
                stderr = net_row.get("stderr_ref", "")
                if stderr != "NONE" and not source.exists(stderr):
                    result.add("ERROR", "INV_NETWORK_STDERR_MISSING", f"{net_location}:{stderr}", "seal")
                if net_row.get("raw_budget_state") not in {"NOT_CONFIGURED", "UNAVAILABLE", "ENFORCED"}:
                    result.add("ERROR", "INV_NETWORK_RAW_BUDGET_STATE_INVALID", f"{net_location}:{net_row.get('raw_budget_state', '')!r}")
            if observed_tables != valid_tables or len(net_rows) != len(valid_tables):
                result.add("ERROR", "INV_NETWORK_TABLE_SET_INCOMPLETE", f"{location}:{sorted(observed_tables)}")
            observed_status = {net_row.get("status") for net_row in net_rows}
            expected_network = row.get("network_result")
            if expected_network == "SUCCESS" and ({"READ_FAILED", "UNSUPPORTED"} & observed_status):
                result.add("ERROR", "INV_NETWORK_RESULT_UNDERREPORTS_FAILURE", f"{location}:SUCCESS")
            if expected_network == "SUCCESS" and any(net_row.get("raw_budget_state") == "UNAVAILABLE" for net_row in net_rows):
                result.add("ERROR", "INV_NETWORK_RESULT_BUDGET_UNAVAILABLE", location)
            if expected_network == "DENIED" and any(status != "NOT_PRESENT" for status in observed_status):
                result.add("ERROR", "INV_NETWORK_RESULT_DENIED_MISMATCH", location)
            if expected_network == "PARTIAL" and not ({"READ_FAILED", "UNSUPPORTED", "BOUNDED_TIME", "BOUNDED_BYTES"} & observed_status):
                pre_ns = source.read_text(f"{tx_dir}/link_ns_net.raw").strip() if source.exists(f"{tx_dir}/link_ns_net.raw") else ""
                post_ns = source.read_text(f"{tx_dir}/link_ns_net_post.raw").strip() if source.exists(f"{tx_dir}/link_ns_net_post.raw") else ""
                if not pre_ns or not post_ns or pre_ns == post_ns:
                    result.add("ERROR", "INV_NETWORK_RESULT_PARTIAL_MISMATCH", location)
            if expected_network == "CHANGED_DURING_READ":
                pre_ns = source.read_text(f"{tx_dir}/link_ns_net.raw").strip() if source.exists(f"{tx_dir}/link_ns_net.raw") else ""
                post_ns = source.read_text(f"{tx_dir}/link_ns_net_post.raw").strip() if source.exists(f"{tx_dir}/link_ns_net_post.raw") else ""
                if not pre_ns or not post_ns or pre_ns == post_ns:
                    result.add("ERROR", "INV_NETWORK_RESULT_NAMESPACE_MISMATCH", location)
            if expected_network == "BOUNDED_TIME" and "BOUNDED_TIME" not in observed_status:
                result.add("ERROR", "INV_NETWORK_RESULT_BOUND_MISMATCH", f"{location}:TIME")
            if expected_network == "BOUNDED_BYTES" and "BOUNDED_BYTES" not in observed_status:
                result.add("ERROR", "INV_NETWORK_RESULT_BOUND_MISMATCH", f"{location}:BYTES")
            if expected_network == "UNKNOWN":
                result.add("ERROR", "INV_PRIORITY_TX_NETWORK_RESULT_UNKNOWN", location)
        if row.get("identity_state") == "STABLE" and not source.exists(f"{tx_dir}/link_ns_net_post.raw"):
            result.add("ERROR", "INV_PRIORITY_TX_POST_NETNS_MISSING", f"{location}:{tx_dir}", "seal")


def identify_format(source: EvidenceSource) -> str:
    if source.exists("00_case/schema_manifest.json"):
        return "v15"
    if source.exists("00_meta/process_executable_handles.tsv"):
        return "v14"
    return "unknown"


def validate_manifest(source: EvidenceSource, result: ValidationResult) -> None:
    if not source.exists("SHA256SUMS"):
        result.add("ERROR", "MANIFEST_MISSING", "SHA256SUMS is absent", "seal")
        return
    result.manifest_present = True
    try:
        records = parse_gnu_sha256sums(source.read_bytes("SHA256SUMS"))
    except (ArchiveSafetyError, UnicodeError) as exc:
        result.add("ERROR", "MANIFEST_PARSE_FAILED", str(exc), "seal")
        return
    seen: set[str] = set()
    failures = 0
    for expected, name in records:
        if name == "SHA256SUMS":
            result.add("ERROR", "MANIFEST_SELF_REFERENCE", "SHA256SUMS must not hash itself", "seal")
            failures += 1
            continue
        if name in seen:
            result.add("ERROR", "MANIFEST_DUPLICATE_MEMBER", name, "seal")
            failures += 1
            continue
        seen.add(name)
        if not source.exists(name):
            result.add("ERROR", "MANIFEST_MEMBER_MISSING", name, "seal")
            failures += 1
            continue
        actual = source.sha256(name)
        if actual != expected:
            result.add("ERROR", "MANIFEST_HASH_MISMATCH", name, "seal")
            failures += 1
    package_files = {
        name[len(source.inspection.root_prefix) + 1 :] if source.inspection.root_prefix else name
        for name in source.names()
        if not name.endswith("/SHA256SUMS") and name != "SHA256SUMS"
    }
    unlisted = sorted(package_files - seen)
    if unlisted:
        for name in unlisted[:20]:
            result.add("ERROR", "UNMANIFESTED_MEMBER", name, "seal")
        if len(unlisted) > 20:
            result.add("ERROR", "UNMANIFESTED_MEMBER_MORE", str(len(unlisted) - 20), "seal")
        failures += len(unlisted)
    result.counts["manifest_records"] = len(records)
    result.manifest_valid = failures == 0


def validate_v15(source: EvidenceSource, result: ValidationResult) -> None:
    result.format = "v15"
    try:
        schema = json.loads(source.read_text("00_case/schema_manifest.json"))
        result.schema_version = str(schema.get("schema_version", "unknown"))
        result.release_id = str(schema.get("release_id", "unknown"))
    except Exception as exc:
        result.add("ERROR", "SCHEMA_INVALID", str(exc), "schema")
        return
    try:
        major = int(result.schema_version.split(".", 1)[0])
    except ValueError:
        result.add("ERROR", "SCHEMA_VERSION_INVALID", result.schema_version, "schema")
        return
    if major != 15:
        result.add("ERROR", "SCHEMA_MAJOR_UNSUPPORTED", result.schema_version, "schema")

    declared_tables = schema.get("tables", {})
    if not isinstance(declared_tables, dict):
        declared_tables = {}
    clock_path = "00_case/clock.tsv"
    identity_provider_path = "01_raw/volatile/main_executable_identity_providers.tsv"
    sample_identity_path = "03_samples/source_identities.tsv"
    process_raw_compaction_path = "01_raw/volatile/process_raw_compaction.tsv"
    clock_header_valid = False
    if "clock" in declared_tables or source.exists(clock_path):
        clock_header_valid = _exact_tsv_header(
            result, source, clock_path, CLOCK_HEADER, "CLOCK_TABLE"
        )
    identity_provider_header_valid = False
    if "main_executable_identity_providers" in declared_tables or source.exists(identity_provider_path):
        identity_provider_header_valid = _exact_tsv_header(
            result,
            source,
            identity_provider_path,
            MAIN_EXE_IDENTITY_PROVIDER_HEADER,
            "MAIN_EXE_IDENTITY_PROVIDER_TABLE",
        )
    sample_identity_header_valid = False
    if "sample_source_identities" in declared_tables or source.exists(sample_identity_path):
        sample_identity_header_valid = _exact_tsv_header(
            result,
            source,
            sample_identity_path,
            SAMPLE_SOURCE_IDENTITIES_HEADER,
            "SAMPLE_SOURCE_IDENTITIES_TABLE",
        )
    process_raw_compaction_header_valid = False
    if "process_raw_compaction" in declared_tables or source.exists(process_raw_compaction_path):
        process_raw_compaction_header_valid = _exact_tsv_header(
            result,
            source,
            process_raw_compaction_path,
            PROCESS_RAW_COMPACTION_HEADER,
            "PROCESS_RAW_COMPACTION_TABLE",
        )

    processes = _dict_rows(source, "01_raw/volatile/process_observations.tsv")
    main_exes = _dict_rows(source, "01_raw/volatile/main_executable_observations.tsv")
    main_evaluations = _dict_rows(source, "01_raw/volatile/main_executable_evaluations.tsv")
    identity_provider_rows = (
        _dict_rows(source, identity_provider_path) if identity_provider_header_valid else []
    )
    clock_rows = _dict_rows(source, clock_path) if clock_header_valid else []
    sample_identity_rows = (
        _dict_rows(source, sample_identity_path) if sample_identity_header_valid else []
    )
    process_raw_compaction_rows = (
        _dict_rows(source, process_raw_compaction_path)
        if process_raw_compaction_header_valid else []
    )
    candidates = _dict_rows(source, "02_host_advisory/candidates.tsv")
    samples = _dict_rows(source, "03_samples/sample_sources.tsv")
    bindings = _dict_rows(source, "03_samples/content_bindings.tsv")
    requirements = _dict_rows(source, "00_case/preservation_requirements.tsv")
    preservation_results = _dict_rows(source, "00_case/preservation_results.tsv")
    reconciled_results = _dict_rows(source, "00_case/preservation_results_reconciled.tsv")
    actions = _dict_rows(source, "00_case/action_runs.tsv")
    _validate_control_rows(
        result,
        "01_raw/volatile/main_executable_evaluations.tsv",
        main_evaluations,
        {"snapshot_id", "process_id", "pid", "start_ticks", "identity_state", "evaluation_state", "reason", "raw_ref"},
    )
    if identity_provider_header_valid:
        _validate_control_rows(
            result,
            identity_provider_path,
            identity_provider_rows,
            {"snapshot_id", "process_id", "pid", "provider", "strength", "observation_state", "target_raw_ref"},
        )
    if clock_header_valid:
        _validate_control_rows(
            result,
            clock_path,
            clock_rows,
            {"clock_id", "realtime_epoch", "monotonic_ns", "timezone_raw_ref", "reference_epoch", "offset_seconds", "trust_state"},
        )
    if sample_identity_header_valid:
        _validate_control_rows(
            result,
            sample_identity_path,
            sample_identity_rows,
            {"source_id", "pre_provider", "pre_strength", "post_provider", "post_strength", "identity_state"},
        )
    if process_raw_compaction_header_valid:
        _validate_control_rows(
            result,
            process_raw_compaction_path,
            process_raw_compaction_rows,
            set(PROCESS_RAW_COMPACTION_HEADER),
        )
    _validate_control_rows(
        result,
        "01_raw/volatile/process_observations.tsv",
        processes,
        {"snapshot_id", "boot_id", "pid", "start_ticks_pre", "start_ticks_post", "identity_state", "raw_dir_ref"},
    )
    _validate_control_rows(
        result,
        "00_case/preservation_requirements.tsv",
        requirements,
        {"requirement_id", "object_class", "owner_id", "reason", "priority", "requested_level", "locator_ref"},
    )
    _validate_control_rows(
        result,
        "00_case/preservation_results.tsv",
        preservation_results,
        {"requirement_id", "attempt_id", "outcome", "artifact_ref", "sha256", "bytes", "identity_state", "gap_reason"},
    )
    if source.exists("00_case/preservation_results_reconciled.tsv"):
        _validate_control_rows(
            result,
            "00_case/preservation_results_reconciled.tsv",
            reconciled_results,
            {"requirement_id", "terminal_outcome", "selected_attempt", "artifact_ref", "sha256", "bytes", "identity_state", "gap_reason"},
        )
    _validate_control_rows(
        result,
        "01_raw/volatile/main_executable_observations.tsv",
        main_exes,
        {"snapshot_id", "process_id", "pid", "locator_kind", "dev", "inode", "size", "mtime_epoch", "mode_hex", "deleted", "temp_path", "memfd", "identity_state", "target_raw_ref", "target_path_hex"},
    )
    _validate_control_rows(
        result,
        "02_host_advisory/candidates.tsv",
        candidates,
        {"candidate_id", "process_id", "pid", "start_ticks", "tier", "main_deleted", "main_temp", "main_memfd", "map_deleted_exec", "map_memfd_exec", "map_rwx_anon", "ioc_match"},
    )
    _validate_control_rows(
        result,
        "03_samples/sample_sources.tsv",
        samples,
        {"source_id", "process_id", "source_kind", "locator_raw_ref", "sha256", "bytes", "completeness", "copy_state", "binding_id"},
    )
    _validate_control_rows(
        result,
        "03_samples/content_bindings.tsv",
        bindings,
        {"binding_id", "process_id", "object_kind", "sha256", "completeness", "identity_state"},
    )
    _validate_control_rows(
        result,
        "00_case/action_runs.tsv",
        actions,
        {"action_id", "contract_version", "phase", "impact", "status", "detail", "exit_code", "start_epoch", "end_epoch"},
    )
    result.counts.update(
        processes=len(processes),
        main_executables=len(main_exes),
        main_executable_evaluations=len(main_evaluations),
        candidates=len(candidates),
        samples=len(samples),
        content_bindings=len(bindings),
        preservation_requirements=len(requirements),
        preservation_results=len(preservation_results),
        reconciled_preservation_results=len(reconciled_results),
        actions=len(actions),
    )
    _analyze_v15_evidence_quality(result, clock_rows, identity_provider_rows, samples)
    if identity_provider_header_valid:
        _validate_main_executable_identity_ownership(result, main_exes, identity_provider_rows)
    if sample_identity_header_valid:
        _validate_sample_source_identity_contract(result, samples, sample_identity_rows)
    if process_raw_compaction_header_valid:
        _validate_process_raw_compaction_contract(source, result, process_raw_compaction_rows)

    stable = [row for row in processes if row.get("identity_state") == "STABLE"]

    process_ids = {
        f"{row.get('boot_id', '')}_{row.get('pid', '')}_{row.get('start_ticks_pre', '')}"
        for row in processes
        if row.get("identity_state") == "STABLE"
    }
    _validate_priority_transaction_contract(source, result, schema, process_ids)
    evaluations_by_process: dict[str, list[dict[str, str]]] = {}
    for row in main_evaluations:
        evaluations_by_process.setdefault(row.get("process_id", ""), []).append(row)
    for process_id in sorted(process_ids):
        evaluations = evaluations_by_process.get(process_id, [])
        if len(evaluations) != 1:
            result.add("ERROR", "INV_STABLE_PROCESS_MAIN_EXE_EVALUATION_COUNT", f"{process_id}:{len(evaluations)}")
            continue
        evaluation = evaluations[0]
        if evaluation.get("identity_state") != "STABLE":
            result.add("ERROR", "INV_STABLE_PROCESS_EVALUATION_IDENTITY", process_id)
        if evaluation.get("evaluation_state") == "GAP":
            result.add("ERROR", "INV_STABLE_PROCESS_MAIN_EXE_GAP", process_id)
        raw_ref = evaluation.get("raw_ref", "")
        if not raw_ref or not (source.exists(raw_ref) or source.has_prefix(raw_ref)):
            result.add("ERROR", "INV_MAIN_EXE_EVALUATION_RAW_REF_MISSING", raw_ref or process_id, "seal")
    for row in main_exes:
        if row.get("process_id") not in process_ids:
            result.add("ERROR", "INV_MAIN_EXE_UNKNOWN_PROCESS", row.get("process_id", ""))
        raw_ref = row.get("target_raw_ref", "")
        if not raw_ref or not source.exists(raw_ref):
            result.add("ERROR", "INV_MAIN_EXE_RAW_REF_MISSING", raw_ref, "seal")
    for row in processes:
        raw_ref = row.get("raw_dir_ref", "")
        if not raw_ref or not source.has_prefix(raw_ref):
            result.add("ERROR", "INV_PROCESS_RAW_REF_MISSING", raw_ref or row.get("pid", ""), "seal")

    valid_hashes: set[str] = set()
    full_samples = 0
    required_sample_bindings: list[tuple[str, str, tuple[str, str, str, str, str]]] = []
    for row in samples:
        digest = row.get("sha256", "").lower()
        if row.get("completeness") != "FULL":
            continue
        full_samples += 1
        if len(digest) != 64 or any(ch not in "0123456789abcdef" for ch in digest):
            result.add("ERROR", "INV_FULL_SAMPLE_WITHOUT_SHA256", row.get("source_id", ""))
            continue
        relative = f"03_samples/sha256/{digest}.bin"
        if not source.exists(relative):
            result.add("ERROR", "INV_SAMPLE_MEMBER_MISSING", relative, "seal")
            continue
        if source.sha256(relative) != digest:
            result.add("ERROR", "INV_SAMPLE_CONTENT_HASH_MISMATCH", relative, "seal")
            continue
        try:
            declared_bytes = int(row.get("bytes", ""))
        except ValueError:
            result.add("ERROR", "INV_FULL_SAMPLE_BYTES_INVALID", row.get("source_id", ""))
            continue
        if source.size(relative) != declared_bytes:
            result.add("ERROR", "INV_SAMPLE_CONTENT_SIZE_MISMATCH", row.get("source_id", ""), "seal")
            continue
        valid_hashes.add(digest)
        if row.get("copy_state") in {"STABLE", "WEAK_IDENTITY"}:
            binding_id = row.get("binding_id", "")
            if not binding_id:
                result.add("ERROR", "INV_FULL_SAMPLE_WITHOUT_BINDING_ID", row.get("source_id", ""))
            else:
                required_sample_bindings.append(
                    (
                        row.get("source_id", ""),
                        binding_id,
                        (
                            row.get("process_id", ""), row.get("source_kind", ""), digest,
                            "FULL", row.get("copy_state", ""),
                        ),
                    )
                )
        elif row.get("copy_state") in {"CHANGED_DURING_READ", "INTERFERED"}:
            result.add("ERROR", "INV_SAMPLE_SOURCE_BINDING_UNSTABLE", row.get("source_id", ""))
    result.counts["valid_full_samples"] = len(valid_hashes)

    binding_ids: set[str] = set()
    binding_rows: dict[str, list[dict[str, str]]] = {}
    for row in bindings:
        binding_id = row.get("binding_id", "")
        if binding_id in binding_ids:
            result.add("ERROR", "INV_DUPLICATE_BINDING_ID", binding_id)
        binding_ids.add(binding_id)
        binding_rows.setdefault(binding_id, []).append(row)
        digest = row.get("sha256", "").lower()
        if row.get("completeness") == "FULL" and digest not in valid_hashes:
            result.add("ERROR", "INV_BINDING_WITHOUT_CONTENT", binding_id)
        object_kind = row.get("object_kind", "")
        owner_id = row.get("process_id", "")
        owner_scope = _binding_owner_scope(object_kind)
        if owner_scope == "PROCESS":
            if owner_id not in process_ids:
                result.add("ERROR", "INV_BINDING_UNKNOWN_PROCESS", binding_id)
        elif owner_scope == "HOST":
            expected_owner = HOST_BOUND_OBJECT_OWNERS[object_kind]
            if owner_id != expected_owner:
                result.add(
                    "ERROR", "INV_BINDING_HOST_OWNER_INVALID",
                    f"{binding_id}:{owner_id}:{expected_owner}",
                )
        else:
            result.add(
                "WARNING", "INV_BINDING_OWNER_SCOPE_UNKNOWN",
                f"{binding_id}:{object_kind}",
            )
    for source_id, binding_id, expected in required_sample_bindings:
        rows = binding_rows.get(binding_id, [])
        if len(rows) != 1:
            result.add(
                "ERROR", "INV_FULL_SAMPLE_BINDING_COUNT",
                f"source_id={source_id}; binding_id={binding_id}; rows={len(rows)}",
            )
            continue
        row = rows[0]
        observed = (
            row.get("process_id", ""), row.get("object_kind", ""),
            row.get("sha256", "").lower(), row.get("completeness", ""),
            row.get("identity_state", ""),
        )
        if observed != expected:
            result.add(
                "ERROR", "INV_FULL_SAMPLE_BINDING_MISMATCH",
                f"source_id={source_id}; binding_id={binding_id}",
            )

    requirement_rows: dict[str, list[dict[str, str]]] = {}
    for row in requirements:
        requirement_rows.setdefault(row.get("requirement_id", ""), []).append(row)
    for requirement_id, rows in requirement_rows.items():
        if not requirement_id or len(rows) != 1:
            result.add("ERROR", "INV_PRESERVATION_REQUIREMENT_DUPLICATE", f"{requirement_id}:{len(rows)}")

    terminal_outcomes = {
        "COMPLETE", "EMPTY_VALIDATED", "BOUNDED_TIME", "BOUNDED_BYTES", "BOUNDED_COUNT",
        "INCOMPLETE", "DENIED", "UNSUPPORTED", "CHANGED", "INTERFERED",
    }
    results_by_requirement: dict[str, list[dict[str, str]]] = {}
    for row in preservation_results:
        requirement_id = row.get("requirement_id", "")
        results_by_requirement.setdefault(requirement_id, []).append(row)
        if requirement_id not in requirement_rows:
            result.add("ERROR", "INV_PRESERVATION_RESULT_UNKNOWN_REQUIREMENT", requirement_id)
        if row.get("outcome") not in terminal_outcomes:
            result.add("ERROR", "INV_PRESERVATION_RESULT_TERMINAL_STATE", f"{requirement_id}:{row.get('outcome', '')}")

    effective_results = reconciled_results if reconciled_results else preservation_results
    effective_by_requirement: dict[str, list[dict[str, str]]] = {}
    outcome_field = "terminal_outcome" if reconciled_results else "outcome"
    for row in effective_results:
        requirement_id = row.get("requirement_id", "")
        effective_by_requirement.setdefault(requirement_id, []).append(row)
        if reconciled_results and requirement_id not in requirement_rows:
            result.add("ERROR", "INV_RECONCILED_RESULT_UNKNOWN_REQUIREMENT", requirement_id)
    preservation_incomplete = False
    preservation_bounded = False
    for requirement_id in sorted(requirement_rows):
        rows = effective_by_requirement.get(requirement_id, [])
        if len(rows) != 1:
            result.add("ERROR", "INV_PRESERVATION_REQUIREMENT_TERMINAL_COUNT", f"{requirement_id}:{len(rows)}")
            preservation_incomplete = True
            continue
        row = rows[0]
        outcome = row.get(outcome_field, "")
        if outcome == "COMPLETE":
            artifact = row.get("artifact_ref", "")
            digest = row.get("sha256", "").lower()
            if artifact in {"", "NONE"} or not source.exists(artifact):
                result.add("ERROR", "INV_COMPLETE_RESULT_ARTIFACT_MISSING", f"{requirement_id}:{artifact}", "seal")
                preservation_incomplete = True
                continue
            if len(digest) != 64 or any(ch not in "0123456789abcdef" for ch in digest):
                result.add("ERROR", "INV_COMPLETE_RESULT_SHA256_INVALID", requirement_id)
                preservation_incomplete = True
                continue
            try:
                declared_bytes = int(row.get("bytes", ""))
            except ValueError:
                result.add("ERROR", "INV_COMPLETE_RESULT_BYTES_INVALID", requirement_id)
                preservation_incomplete = True
                continue
            if source.sha256(artifact) != digest:
                result.add("ERROR", "INV_COMPLETE_RESULT_HASH_MISMATCH", requirement_id, "seal")
                preservation_incomplete = True
            if source.size(artifact) != declared_bytes:
                result.add("ERROR", "INV_COMPLETE_RESULT_SIZE_MISMATCH", requirement_id, "seal")
                preservation_incomplete = True
        elif outcome in {"BOUNDED_TIME", "BOUNDED_BYTES", "BOUNDED_COUNT"}:
            preservation_bounded = True
        elif outcome == "EMPTY_VALIDATED":
            pass
        else:
            preservation_incomplete = True

    tier_a = [row for row in candidates if row.get("tier") == "A"]
    if tier_a and full_samples == 0:
        result.add("ERROR", "INV_TIER_A_WITHOUT_SAMPLE", str(len(tier_a)))

    allowed_states = {
        "SUCCESS", "EMPTY_VALIDATED", "BOUNDED_TIME", "BOUNDED_COUNT", "BOUNDED_BYTES",
        "PARTIAL", "DENIED", "UNSUPPORTED", "CHANGED_DURING_READ", "INTERFERED", "ERROR", "ABORTED",
    }
    for row in actions:
        status = row.get("status", "")
        if status not in allowed_states:
            result.add("ERROR", "INV_ACTION_TERMINAL_STATE", f"{row.get('action_id', '')}:{status}")

    action_states = {row.get("action_id", ""): row.get("status", "") for row in actions}
    sample_actions = {"priority_process_transactions", "priority_sample_validation"}
    failure_states = {"PARTIAL", "DENIED", "UNSUPPORTED", "CHANGED_DURING_READ", "INTERFERED", "ERROR", "ABORTED"}
    bounded_states = {"BOUNDED_TIME", "BOUNDED_COUNT", "BOUNDED_BYTES"}
    core_rows = [row for row in actions if row.get("impact") in {"blocking", "core-gap"}]
    core_statuses = [row.get("status", "MISSING") for row in core_rows]
    mandatory_actions = {
        "precheck_identity", "precheck_capabilities", "core_network_proc", "core_proc_snapshot",
        "priority_process_transactions", "kernel_baseline", "accounts_baseline", "persistence_baseline",
        "logs_baseline", "home_coverage", "filesystem_roots", "evidence_file_preservation",
        "priority_sample_validation", "preseal_validation",
    }
    missing_mandatory = sorted(mandatory_actions - set(action_states))
    for action_id in missing_mandatory:
        result.add("ERROR", "INV_MANDATORY_ACTION_MISSING", action_id)
    if missing_mandatory or any(status in failure_states or status == "MISSING" for status in core_statuses):
        result.acquisition_state = "INCOMPLETE"
    elif any(status in bounded_states for status in core_statuses):
        result.acquisition_state = "BOUNDED"
    else:
        result.acquisition_state = "COMPLETE"
    volatile_statuses = [action_states.get("core_proc_snapshot", "MISSING"), action_states.get("core_network_proc", "MISSING")]
    if all(status == "SUCCESS" for status in volatile_statuses):
        result.volatile_state = "COMPLETE"
    elif all(status == "SUCCESS" or status in bounded_states for status in volatile_statuses) and any(
        status in bounded_states for status in volatile_statuses
    ):
        result.volatile_state = "BOUNDED"
    else:
        result.volatile_state = "INCOMPLETE"
    sample_statuses = [action_states.get(name, "MISSING") for name in sample_actions]
    sample_rows_incomplete = any(
        row.get("copy_state") in {
            "MISSING", "DENIED", "COPY_ERROR", "INTERFERED", "CHANGED_DURING_READ", "ERROR"
        }
        or row.get("completeness") not in {"FULL", "NONE"}
        for row in samples
    )
    sample_rows_bounded = any(
        row.get("copy_state") in {"BOUNDED_BYTES", "BOUNDED_TIME", "BOUNDED_COUNT"}
        for row in samples
    )
    if preservation_incomplete or sample_rows_incomplete or any(status in failure_states or status == "MISSING" for status in sample_statuses):
        result.sample_state = "INCOMPLETE"
    elif preservation_bounded or sample_rows_bounded or any(status in bounded_states for status in sample_statuses):
        result.sample_state = "BOUNDED"
    elif requirements:
        result.sample_state = "COMPLETE"
    else:
        result.sample_state = "NOT_REQUESTED"

    if source.exists("00_case/action_events.tsv"):
        events = _dict_rows(source, "00_case/action_events.tsv")
        final_by_action = {row.get("action_id", "") for row in events if row.get("event") == "FINISHED"}
        started = {row.get("action_id", "") for row in events if row.get("event") == "STARTED"}
        for action_id in sorted(started - final_by_action):
            result.add("ERROR", "INV_ACTION_ABORTED_UNCLOSED", action_id)

    if source.exists("00_case/evidence_integrity_state.json"):
        try:
            state = json.loads(source.read_text("00_case/evidence_integrity_state.json"))
            result.counts["declared_tier_a"] = int(state.get("sample_summary", {}).get("tier_a", 0))
        except Exception as exc:
            result.add("ERROR", "INTEGRITY_STATE_INVALID", str(exc))
    else:
            result.add("ERROR", "INTEGRITY_STATE_MISSING", "00_case/evidence_integrity_state.json", "seal")
    result.host_advisory_state = "FAILED" if any(
        item["severity"] == "ERROR" and item.get("domain") == "analysis" for item in result.issues
    ) else "VALID"


def validate_v14(source: EvidenceSource, result: ValidationResult) -> None:
    result.format = "v14-compat"
    result.schema_version = "14.x"
    handles = _dict_rows(source, "00_meta/process_executable_handles.tsv")
    executable_objects = _dict_rows(source, "00_meta/objects/executables.tsv")
    bindings = _dict_rows(source, "00_meta/process_executable_bindings.tsv")
    active = _dict_rows(source, "07_integrity/active_executables.tsv")
    stable_hashed = [
        row for row in handles
        if row.get("identity_stable") == "1"
        and len(row.get("sha256", "")) == 64
    ]
    object_keys = {
        (row.get("dev", ""), row.get("inode", ""), row.get("size", ""), row.get("sha256", "").lower())
        for row in stable_hashed
    }
    result.counts.update(
        raw_executable_handles=len(handles),
        stable_hashed_handles=len(stable_hashed),
        recoverable_content_objects=len(object_keys),
        declared_executable_objects=len(executable_objects),
        declared_process_bindings=len(bindings),
        declared_active_executables=len(active),
    )
    if stable_hashed and not executable_objects:
        result.add(
            "ERROR",
            "V14_SILENT_EXECUTABLE_DERIVATION_FAILURE",
            f"{len(stable_hashed)} stable hashed handles and {len(object_keys)} recoverable objects, but declared object table is empty",
        )
    if stable_hashed and not bindings:
        result.add(
            "ERROR",
            "V14_SILENT_BINDING_DERIVATION_FAILURE",
            "stable hashed executable handles exist but process binding table is empty",
        )
    if handles and not active:
        result.add(
            "WARNING",
            "V14_ACTIVE_EXECUTABLE_SUMMARY_EMPTY",
            "raw executable handles exist but active executable summary is empty",
        )
    result.acquisition_state = "UNKNOWN"
    result.volatile_state = "UNKNOWN"
    result.sample_state = "UNKNOWN"
    result.host_advisory_state = "FAILED" if result.has_errors else "PARTIAL"


def verify_source(path: Path, receipt: Path | None = None) -> ValidationResult:
    result = ValidationResult(source=str(path))
    if path.is_file():
        result.archive_sha256 = sha256_path(path)
    with EvidenceSource(path) as source:
        result.issues.extend(source.inspection.issues)
        result.counts["archive_members"] = source.inspection.member_count
        result.counts["archive_regular_files"] = source.inspection.regular_file_count
        result.counts["archive_links_ignored"] = source.inspection.link_count
        for code, count in sorted(source.inspection.link_target_classes.items()):
            result.counts[f"archive_link_{code.lower()}"] = count
        fmt = identify_format(source)
        if fmt == "v15":
            validate_v15(source, result)
        elif fmt == "v14":
            validate_v14(source, result)
        else:
            result.add("ERROR", "UNKNOWN_EVIDENCE_FORMAT", "no supported schema marker found", "schema")
        validate_manifest(source, result)

    if receipt is not None:
        try:
            data = json.loads(receipt.read_text(encoding="utf-8"))
            expected = str(data.get("archive_sha256", "")).lower()
            if result.archive_sha256 and expected == result.archive_sha256:
                result.transport_state = "VERIFIED"
            else:
                result.transport_state = "INVALID"
                result.add("ERROR", "RECEIPT_HASH_MISMATCH", str(receipt), "transport")
        except Exception as exc:
            result.transport_state = "INVALID"
            result.add("ERROR", "RECEIPT_INVALID", str(exc), "transport")

    if path.is_dir():
        result.seal_state = "UNSEALED" if result.manifest_valid and not result.unsafe_for_analysis else "INVALID"
    else:
        result.seal_state = "SEALED" if result.manifest_valid and not result.unsafe_for_analysis else "INVALID"
    analysis_errors = any(item["severity"] == "ERROR" and item.get("domain") == "analysis" for item in result.issues)
    if result.unsafe_for_analysis or result.transport_state == "INVALID":
        result.disposition = "REJECT_OR_MANUAL_SALVAGE"
        result.offline_analysis_state = "FAILED"
    elif path.is_dir():
        result.disposition = "DIRECTORY_ONLY_UNSEALED"
        result.offline_analysis_state = "PARTIAL" if analysis_errors else "VALID"
    elif analysis_errors or result.acquisition_state in {"INCOMPLETE", "ABORTED"} or result.sample_state == "INCOMPLETE" or result.host_advisory_state == "FAILED":
        result.disposition = "ANALYZE_WITH_GAPS"
        result.offline_analysis_state = "PARTIAL"
    else:
        result.disposition = "READY_FOR_ANALYSIS"
        result.offline_analysis_state = "VALID"
    return result


def initialize_sqlite(path: Path) -> sqlite3.Connection:
    connection = sqlite3.connect(path)
    connection.executescript(
        """
        PRAGMA foreign_keys=ON;
        CREATE TABLE collections(
          collection_key INTEGER PRIMARY KEY,
          source TEXT NOT NULL,
          format TEXT NOT NULL,
          schema_version TEXT NOT NULL,
          release_id TEXT NOT NULL,
          seal_state TEXT NOT NULL,
          transport_state TEXT NOT NULL
        );
        CREATE TABLE processes(
          process_id TEXT PRIMARY KEY,
          snapshot_id TEXT,
          boot_id TEXT,
          pid INTEGER,
          start_ticks INTEGER,
          identity_state TEXT,
          raw_ref TEXT
        );
        CREATE TABLE content_objects(
          sha256 TEXT PRIMARY KEY,
          bytes INTEGER,
          completeness TEXT NOT NULL,
          package_ref TEXT
        );
        CREATE TABLE content_bindings(
          binding_id TEXT PRIMARY KEY,
          owner_id TEXT NOT NULL,
          owner_scope TEXT NOT NULL,
          object_kind TEXT NOT NULL,
          sha256 TEXT,
          identity_state TEXT,
          FOREIGN KEY(sha256) REFERENCES content_objects(sha256)
        );
        CREATE TABLE executable_bindings(
          binding_id TEXT PRIMARY KEY,
          process_id TEXT NOT NULL,
          object_kind TEXT NOT NULL,
          sha256 TEXT,
          identity_state TEXT,
          FOREIGN KEY(process_id) REFERENCES processes(process_id),
          FOREIGN KEY(sha256) REFERENCES content_objects(sha256)
        );
        CREATE TABLE validation_issues(
          issue_id INTEGER PRIMARY KEY,
          severity TEXT NOT NULL,
          code TEXT NOT NULL,
          message TEXT NOT NULL
        );
        """
    )
    return connection


def analyze_to_directory(source_path: Path, output: Path, result: ValidationResult) -> None:
    output.mkdir(parents=True, exist_ok=False)
    (output / "reports").mkdir()
    (output / "normalized").mkdir()
    (output / "validation.json").write_text(
        json.dumps(result.as_dict(), ensure_ascii=False, indent=2), encoding="utf-8"
    )
    db = initialize_sqlite(output / "case.sqlite")
    db.execute(
        "INSERT INTO collections(source,format,schema_version,release_id,seal_state,transport_state) VALUES(?,?,?,?,?,?)",
        (str(source_path), result.format, result.schema_version, result.release_id, result.seal_state, result.transport_state),
    )
    for issue in result.issues:
        db.execute(
            "INSERT INTO validation_issues(severity,code,message) VALUES(?,?,?)",
            (issue["severity"], issue["code"], issue["message"]),
        )

    with EvidenceSource(source_path) as source:
        if result.format == "v15":
            for row in _dict_rows(source, "01_raw/volatile/process_observations.tsv"):
                process_id = f"{row.get('boot_id', '')}_{row.get('pid', '')}_{row.get('start_ticks_pre', '')}"
                db.execute(
                    "INSERT OR IGNORE INTO processes VALUES(?,?,?,?,?,?,?)",
                    (
                        process_id,
                        row.get("snapshot_id"),
                        row.get("boot_id"),
                        int(row.get("pid") or 0),
                        int(row.get("start_ticks_pre") or 0),
                        row.get("identity_state"),
                        row.get("raw_dir_ref"),
                    ),
                )
            samples = _dict_rows(source, "03_samples/sample_sources.tsv")
            for row in samples:
                digest = row.get("sha256", "").lower()
                if row.get("completeness") == "FULL" and len(digest) == 64:
                    db.execute(
                        "INSERT OR IGNORE INTO content_objects VALUES(?,?,?,?)",
                        (digest, int(row.get("bytes") or 0), "FULL", f"03_samples/sha256/{digest}.bin"),
                    )
            for row in _dict_rows(source, "03_samples/content_bindings.tsv"):
                owner_id = row.get("process_id", "")
                object_kind = row.get("object_kind", "")
                owner_scope = _binding_owner_scope(object_kind)
                db.execute(
                    "INSERT OR IGNORE INTO content_bindings VALUES(?,?,?,?,?,?)",
                    (
                        row.get("binding_id"), owner_id, owner_scope, object_kind,
                        row.get("sha256") or None, row.get("identity_state"),
                    ),
                )
                if owner_scope == "PROCESS":
                    db.execute(
                        "INSERT OR IGNORE INTO executable_bindings VALUES(?,?,?,?,?)",
                        (
                            row.get("binding_id"), owner_id, object_kind,
                            row.get("sha256") or None, row.get("identity_state"),
                        ),
                    )
        elif result.format == "v14-compat":
            for row in _dict_rows(source, "00_meta/process_executable_handles.tsv"):
                process_id = row.get("process_id", "")
                if not process_id:
                    continue
                db.execute(
                    "INSERT OR IGNORE INTO processes VALUES(?,?,?,?,?,?,?)",
                    (
                        process_id, row.get("snapshot_id"), row.get("boot_id"), int(row.get("pid") or 0),
                        int(row.get("start_ticks") or 0), "STABLE" if row.get("identity_stable") == "1" else "CHANGED",
                        row.get("evidence"),
                    ),
                )
                digest = row.get("sha256", "").lower()
                if len(digest) == 64:
                    db.execute(
                        "INSERT OR IGNORE INTO content_objects VALUES(?,?,?,?)",
                        (digest, int(row.get("size") or 0), "FULL_HASH_OBSERVED", row.get("sample_destination")),
                    )
                    binding_id = hashlib.sha256(
                        f"{process_id}\0{row.get('snapshot_id','')}\0{digest}".encode()
                    ).hexdigest()
                    db.execute(
                        "INSERT OR IGNORE INTO content_bindings VALUES(?,?,?,?,?,?)",
                        (binding_id, process_id, "PROCESS", "MAIN_EXE", digest, "STABLE"),
                    )
                    db.execute(
                        "INSERT OR IGNORE INTO executable_bindings VALUES(?,?,?,?,?)",
                        (binding_id, process_id, "MAIN_EXE", digest, "STABLE"),
                    )
    db.commit()
    db.close()

    lines = [
        "# Linux IR 离线分析摘要",
        "",
        f"- 证据源：`{source_path}`",
        f"- 格式：`{result.format}`",
        f"- seal：`{result.seal_state}`",
        f"- disposition：`{result.disposition}`",
        f"- acquisition：`{result.acquisition_state}`",
        f"- samples：`{result.sample_state}`",
        f"- host advisory：`{result.host_advisory_state}`",
        f"- 错误数：`{sum(i['severity']=='ERROR' for i in result.issues)}`",
        f"- 警告数：`{sum(i['severity']=='WARNING' for i in result.issues)}`",
        "",
        "## 关键计数",
        "",
    ]
    lines.extend(f"- {key}: `{value}`" for key, value in sorted(result.counts.items()))
    if result.issues:
        lines += ["", "## 验证问题", ""]
        lines.extend(f"- [{item['severity']}] {item['code']}: {item['message']}" for item in result.issues)
    (output / "reports" / "summary.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
