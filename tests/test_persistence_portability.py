from __future__ import annotations

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SH = shutil.which("sh")


@unittest.skipUnless(SH, "requires a POSIX shell")
class PersistencePortabilityTests(unittest.TestCase):
    def _case_dir(self) -> tuple[tempfile.TemporaryDirectory[str], Path, str]:
        build = ROOT / ".build"
        build.mkdir(exist_ok=True)
        holder = tempfile.TemporaryDirectory(dir=build)
        path = Path(holder.name)
        relative = path.relative_to(ROOT).as_posix()
        return holder, path, relative

    def _run(self, script: str, timeout: float = 30) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [SH or "sh", "-c", script],
            cwd=ROOT,
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
        )

    @staticmethod
    def _read_tsv(path: Path) -> list[list[str]]:
        return [line.rstrip("\n").split("\t") for line in path.read_text(encoding="utf-8").splitlines()]

    def test_no_stat_keeps_content_and_marks_weak_identity(self) -> None:
        holder, temp, rel = self._case_dir()
        try:
            source = temp / "tree" / "unit with spaces.service"
            source.parent.mkdir()
            payload = b"[Service]\nExecStart=/usr/bin/true\n"
            source.write_bytes(payload)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_stat = fake_bin / "stat"
            fake_stat.write_text("#!/bin/sh\nexit 127\n", encoding="ascii")
            fake_stat.chmod(0o755)
            fake_head = fake_bin / "head"
            fake_head.write_text("#!/bin/sh\nexit 127\n", encoding="ascii")
            fake_head.chmod(0o755)
            script = f'''
set -eu
. collector/core/common.sh
. collector/core/budget.sh
. collector/modules/persistence.sh
case_root="{rel}/case"
source_root="{rel}/tree"
mkdir -p "$case_root/01_raw/persistence/objects" "$case_root/99_diagnostics" \
    "$case_root/action"
: > "$case_root/action/artifact_refs.txt"
PATH="{rel}/fake-bin:$PATH"
export PATH
IR_ROOT=$case_root
IR_CURRENT_ACTION_DIR="$case_root/action"
IR_ACTION_OUTPUT_COUNT=0
IR_DISABLE_SETSID=1
IR_ACTION_DEADLINE_MONO_SEC=0
IR_GLOBAL_DEADLINE_MONO_SEC=0
IR_GLOBAL_START_EPOCH=0
IR_UMASK=077
PROFILE=quick
MAX_PERSISTENCE_TREE_BYTES=1048576
MAX_CONFIG_FILE_BYTES=65536
SENSITIVE=full
ir_persistence_limits
_ir_persist_object_index="$case_root/01_raw/persistence/object_index.tsv"
printf 'object_id\tsource_id\tobject_type\tpath_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_provider\tidentity_strength\tselection_decision\tstatus\trepresentation\tsymlink_target_ref\tartifact_refs\tgap_reason\n' > "$_ir_persist_object_index"
printf 'source_id\tclass\tsource_path_hex\tlocator_raw_ref\tpre_identity\tidentity_strength\tsource_relation\tcanonical_source_id\tenumerator\tdiscovered_objects\tselected_files\tomitted_files\tstatus\tgap_reason\tobject_index_ref\n' > "$case_root/01_raw/persistence/source_index.tsv"
_ir_persist_artifact_list="$case_root/99_diagnostics/persistence_artifact_refs.raw"
: > "$_ir_persist_artifact_list"
_ir_persist_global_state="$case_root/99_diagnostics/persistence_global_state.raw"
printf '0 0 0 0\n' > "$_ir_persist_global_state"
_ir_persist_source_identity_index="$case_root/99_diagnostics/persistence_source_identity_index.tsv"
printf 'canonical_source_id\tstrong_source_identity\n' > "$_ir_persist_source_identity_index"
_ir_persist_helper="$case_root/99_diagnostics/persistence_capture_helper.sh"
ir_write_persistence_helper "$_ir_persist_helper"
_ir_persist_index=0
_ir_persist_ok=0
_ir_persist_fail=0
_ir_persist_bounded=0
_ir_persist_identity_degraded=0
_ir_persist_aliases=0
_ir_persist_seen='|'
ir_persistence_collect_source "$source_root" TEST_SOURCE
ir_persistence_collect_source "$source_root/../tree" TEST_SOURCE_ALIAS
'''
            result = self._run(script)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

            source_rows = self._read_tsv(temp / "case/01_raw/persistence/source_index.tsv")
            object_rows = self._read_tsv(temp / "case/01_raw/persistence/object_index.tsv")
            self.assertTrue(all(len(row) == 15 for row in source_rows), source_rows)
            self.assertTrue(all(len(row) == 15 for row in object_rows), object_rows)
            self.assertEqual(len(source_rows), 3)
            self.assertTrue(all(row[5] == "WEAK" for row in source_rows[1:]))
            self.assertTrue(all(row[6] == "INDEPENDENT_WEAK_IDENTITY" for row in source_rows[1:]))
            self.assertTrue(all(row[12:14] == ["SUCCESS", "IDENTITY_DEGRADED_CONTENT_CAPTURED"] for row in source_rows[1:]))

            file_rows = [row for row in object_rows[1:] if row[2] == "REGULAR_FILE"]
            self.assertEqual(len(file_rows), 2)
            self.assertTrue(all(row[7] in {"LS_LNI", "WC_C", "CKSUM_LENGTH"} for row in file_rows))
            self.assertTrue(all(row[8] == "WEAK" for row in file_rows))
            self.assertTrue(all(row[9:12] == ["SELECTED_CONTENT", "SUCCESS", "COMPLETE"] for row in file_rows))
            for file_row in file_rows:
                identity_fields = file_row[5].split(":")
                self.assertEqual(len(identity_fields), 8)
                self.assertEqual(identity_fields[6], "WEAK")
                content_ref = next(ref for ref in file_row[13].split(",") if ref.endswith(".content.raw"))
                self.assertEqual((temp / "case" / content_ref).read_bytes(), payload)
        finally:
            holder.cleanup()

    def test_strong_source_alias_is_recorded_and_enumerated_once(self) -> None:
        holder, temp, rel = self._case_dir()
        try:
            source_root = temp / "tree"
            source_root.mkdir()
            payload = b"canonical source content\n"
            (source_root / "unit.service").write_bytes(payload)
            script = f'''
set -eu
. collector/core/common.sh
. collector/core/budget.sh
. collector/modules/persistence.sh
case_root="{rel}/case"
mkdir -p "$case_root/01_raw/persistence/objects" "$case_root/99_diagnostics" "$case_root/action"
: > "$case_root/action/artifact_refs.txt"
IR_ROOT=$case_root
IR_CURRENT_ACTION_DIR="$case_root/action"
IR_ACTION_OUTPUT_COUNT=0
IR_DISABLE_SETSID=1
IR_ACTION_DEADLINE_MONO_SEC=0
IR_GLOBAL_DEADLINE_MONO_SEC=0
IR_GLOBAL_START_EPOCH=0
IR_UMASK=077
PROFILE=quick
MAX_PERSISTENCE_TREE_BYTES=1048576
MAX_CONFIG_FILE_BYTES=65536
SENSITIVE=full
ir_persistence_limits
_ir_persist_object_index="$case_root/01_raw/persistence/object_index.tsv"
printf 'object_id\tsource_id\tobject_type\tpath_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_provider\tidentity_strength\tselection_decision\tstatus\trepresentation\tsymlink_target_ref\tartifact_refs\tgap_reason\n' > "$_ir_persist_object_index"
printf 'source_id\tclass\tsource_path_hex\tlocator_raw_ref\tpre_identity\tidentity_strength\tsource_relation\tcanonical_source_id\tenumerator\tdiscovered_objects\tselected_files\tomitted_files\tstatus\tgap_reason\tobject_index_ref\n' > "$case_root/01_raw/persistence/source_index.tsv"
_ir_persist_artifact_list="$case_root/99_diagnostics/persistence_artifact_refs.raw"
: > "$_ir_persist_artifact_list"
_ir_persist_global_state="$case_root/99_diagnostics/persistence_global_state.raw"
printf '0 0 0 0\n' > "$_ir_persist_global_state"
_ir_persist_source_identity_index="$case_root/99_diagnostics/persistence_source_identity_index.tsv"
printf 'canonical_source_id\tstrong_source_identity\n' > "$_ir_persist_source_identity_index"
_ir_persist_helper="$case_root/99_diagnostics/persistence_capture_helper.sh"
ir_write_persistence_helper "$_ir_persist_helper"
_ir_persist_index=0
_ir_persist_ok=0
_ir_persist_fail=0
_ir_persist_bounded=0
_ir_persist_identity_degraded=0
_ir_persist_aliases=0
_ir_persist_seen='|'
ir_persistence_collect_source "{rel}/tree" TEST_CANONICAL
ir_persistence_collect_source "{rel}/tree/../tree" TEST_ALIAS
'''
            result = self._run(script)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

            source_rows = self._read_tsv(temp / "case/01_raw/persistence/source_index.tsv")
            object_rows = self._read_tsv(temp / "case/01_raw/persistence/object_index.tsv")
            self.assertTrue(all(len(row) == 15 for row in source_rows), source_rows)
            self.assertEqual(source_rows[1][6:8], ["CANONICAL_SOURCE", "persist_1"])
            self.assertEqual(source_rows[2][6:9], ["STRONG_IDENTITY_ALIAS", "persist_1", "ALIAS_SOURCE_SKIPPED"])
            self.assertEqual(source_rows[2][9:14], ["0", "0", "0", "SUCCESS", "ALIAS_SOURCE_SKIPPED"])
            self.assertTrue(all(row[1] == "persist_1" for row in object_rows[1:]))
            self.assertEqual(len([row for row in object_rows[1:] if row[2] == "REGULAR_FILE"]), 1)
            self.assertEqual(len(list((temp / "case/01_raw/persistence/objects").glob("*.content.raw"))), 1)
        finally:
            holder.cleanup()

    def test_equal_object_metadata_never_reuses_content_across_sources(self) -> None:
        holder, temp, rel = self._case_dir()
        try:
            first_payload = b"first-content\n"
            second_payload = b"other-content\n"
            self.assertEqual(len(first_payload), len(second_payload))
            (temp / "first.conf").write_bytes(first_payload)
            (temp / "second.conf").write_bytes(second_payload)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_stat = fake_bin / "stat"
            fake_stat.write_text(
                f"#!/bin/sh\nprintf '%s\\n' '7:77:{len(first_payload)}:1000:81a4'\n",
                encoding="ascii",
            )
            fake_stat.chmod(0o755)
            script = f'''
set -eu
. collector/modules/persistence.sh
root="{rel}/case"
mkdir -p "$root/objects"
: > "$root/object_index.tsv"
: > "$root/artifacts.raw"
printf '0 0 0 0\n' > "$root/source1.state"
printf '0 0 0 0\n' > "$root/source2.state"
printf '0 0 0 0\n' > "$root/global.state"
PATH="{rel}/fake-bin:$PATH"
export PATH
IR_UMASK=077
ir_write_persistence_helper "$root/helper.sh"
"$root/helper.sh" src1 "$root/objects" "$root/object_index.tsv" \
    "$root/artifacts.raw" "$root/source1.state" "$root/global.state" \
    10 {len(first_payload)} {2 * len(first_payload)} 65536 full "{rel}/first.conf"
"$root/helper.sh" src2 "$root/objects" "$root/object_index.tsv" \
    "$root/artifacts.raw" "$root/source2.state" "$root/global.state" \
    10 {len(first_payload)} {2 * len(first_payload)} 65536 full "{rel}/second.conf"
'''
            result = self._run(script)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            rows = self._read_tsv(temp / "case/object_index.tsv")
            self.assertEqual(len(rows), 2)
            self.assertEqual(rows[0][5], rows[1][5])
            self.assertTrue(all(row[9:12] == ["SELECTED_CONTENT", "SUCCESS", "COMPLETE"] for row in rows))
            content_paths = sorted((temp / "case/objects").glob("*.content.raw"))
            self.assertEqual(len(content_paths), 2)
            self.assertEqual({path.read_bytes() for path in content_paths}, {first_payload, second_payload})
            self.assertEqual(
                (temp / "case/global.state").read_text(encoding="ascii").split(),
                ["2", str(2 * len(first_payload)), "2", "0"],
            )
        finally:
            holder.cleanup()

    def test_metadata_policy_is_success_not_a_bounded_capture(self) -> None:
        holder, temp, rel = self._case_dir()
        try:
            source = temp / "policy.conf"
            source.write_text("metadata only\n", encoding="ascii")
            script = f'''
set -eu
. collector/core/common.sh
. collector/core/budget.sh
. collector/modules/persistence.sh
root="{rel}/case"
mkdir -p "$root/01_raw/persistence/objects" "$root/99_diagnostics" "$root/action"
: > "$root/action/artifact_refs.txt"
IR_ROOT=$root
IR_CURRENT_ACTION_DIR="$root/action"
IR_ACTION_OUTPUT_COUNT=0
IR_DISABLE_SETSID=1
IR_ACTION_DEADLINE_MONO_SEC=0
IR_GLOBAL_DEADLINE_MONO_SEC=0
IR_GLOBAL_START_EPOCH=0
IR_UMASK=077
PROFILE=quick
MAX_PERSISTENCE_TREE_BYTES=1048576
MAX_CONFIG_FILE_BYTES=65536
SENSITIVE=metadata
ir_persistence_limits
_ir_persist_object_index="$root/01_raw/persistence/object_index.tsv"
printf 'object_id\tsource_id\tobject_type\tpath_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_provider\tidentity_strength\tselection_decision\tstatus\trepresentation\tsymlink_target_ref\tartifact_refs\tgap_reason\n' > "$_ir_persist_object_index"
printf 'source_id\tclass\tsource_path_hex\tlocator_raw_ref\tpre_identity\tidentity_strength\tsource_relation\tcanonical_source_id\tenumerator\tdiscovered_objects\tselected_files\tomitted_files\tstatus\tgap_reason\tobject_index_ref\n' > "$root/01_raw/persistence/source_index.tsv"
_ir_persist_artifact_list="$root/99_diagnostics/persistence_artifact_refs.raw"
: > "$_ir_persist_artifact_list"
_ir_persist_global_state="$root/99_diagnostics/persistence_global_state.raw"
printf '0 0 0 0\n' > "$_ir_persist_global_state"
_ir_persist_source_identity_index="$root/99_diagnostics/persistence_source_identity_index.tsv"
printf 'canonical_source_id\tstrong_source_identity\n' > "$_ir_persist_source_identity_index"
_ir_persist_helper="$root/99_diagnostics/persistence_capture_helper.sh"
ir_write_persistence_helper "$_ir_persist_helper"
_ir_persist_index=0
_ir_persist_ok=0
_ir_persist_fail=0
_ir_persist_bounded=0
_ir_persist_identity_degraded=0
_ir_persist_aliases=0
_ir_persist_seen='|'
ir_persistence_collect_source "{rel}/policy.conf" TEST_SOURCE
'''
            result = self._run(script)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            source_rows = self._read_tsv(temp / "case/01_raw/persistence/source_index.tsv")
            self.assertEqual(source_rows[1][12:14], ["SUCCESS", "POLICY_METADATA_ONLY"])
            object_rows = self._read_tsv(temp / "case/01_raw/persistence/object_index.tsv")
            self.assertEqual(
                object_rows[1][9:12],
                ["NOT_SELECTED_SENSITIVE_METADATA_POLICY", "SUCCESS", "METADATA_ONLY_BY_POLICY"],
            )
        finally:
            holder.cleanup()

    def test_head_tail_representation_obeys_the_exact_byte_limit(self) -> None:
        holder, temp, rel = self._case_dir()
        try:
            source = temp / "large.conf"
            payload = bytes(range(101))
            source.write_bytes(payload)
            limit = 17
            script = f'''
set -eu
. collector/modules/persistence.sh
root="{rel}/case"
mkdir -p "$root/objects"
: > "$root/object_index.tsv"
: > "$root/artifacts.raw"
printf '0 0 0 0\n' > "$root/source.state"
printf '0 0 0 0\n' > "$root/global.state"
IR_UMASK=077
ir_write_persistence_helper "$root/helper.sh"
"$root/helper.sh" src "$root/objects" "$root/object_index.tsv" \
    "$root/artifacts.raw" "$root/source.state" "$root/global.state" \
    10 {limit} {limit} {limit} full "{rel}/large.conf"
'''
            result = self._run(script)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            row = self._read_tsv(temp / "case/object_index.tsv")[0]
            self.assertEqual(row[9:12], ["SELECTED_CONTENT", "BOUNDED_BYTES", "HEAD_TAIL"])
            refs = row[13].split(",")
            prefix_ref = next(ref for ref in refs if ref.endswith(".prefix.raw"))
            tail_ref = next(ref for ref in refs if ref.endswith(".tail.raw"))
            prefix = (temp / "case/objects" / Path(prefix_ref).name).read_bytes()
            tail = (temp / "case/objects" / Path(tail_ref).name).read_bytes()
            self.assertEqual(prefix, payload[: limit // 2])
            self.assertEqual(tail, payload[-(limit - limit // 2) :])
            self.assertEqual(len(prefix) + len(tail), limit)
            self.assertEqual(
                (temp / "case/source.state").read_text(encoding="ascii").split(),
                ["1", str(limit), "1", "0"],
            )
        finally:
            holder.cleanup()

    def test_cksum_length_fallback_preserves_content_without_crypto_hashing(self) -> None:
        holder, temp, rel = self._case_dir()
        try:
            source = temp / "cksum-only.conf"
            payload = b"length from cksum provider\n"
            source.write_bytes(payload)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            for name in ("stat", "ls", "wc"):
                tool = fake_bin / name
                tool.write_text("#!/bin/sh\nexit 127\n", encoding="ascii")
                tool.chmod(0o755)
            script = f'''
set -eu
command -v cksum >/dev/null 2>&1
. collector/modules/persistence.sh
root="{rel}/case"
mkdir -p "$root/objects"
: > "$root/object_index.tsv"
: > "$root/artifacts.raw"
printf '0 0 0 0\n' > "$root/source.state"
printf '0 0 0 0\n' > "$root/global.state"
PATH="{rel}/fake-bin:$PATH"
export PATH
IR_UMASK=077
ir_write_persistence_helper "$root/helper.sh"
"$root/helper.sh" src "$root/objects" "$root/object_index.tsv" \
    "$root/artifacts.raw" "$root/source.state" "$root/global.state" \
    10 65536 65536 65536 full "{rel}/cksum-only.conf"
'''
            result = self._run(script)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            row = self._read_tsv(temp / "case/object_index.tsv")[0]
            self.assertEqual(row[7:9], ["CKSUM_LENGTH", "WEAK"])
            self.assertEqual(row[9:12], ["SELECTED_CONTENT", "SUCCESS", "COMPLETE"])
            identity = row[5].split(":")
            self.assertEqual(identity[2], str(len(payload)))
            self.assertEqual(identity[5:8], ["CKSUM_LENGTH", "WEAK", "NONE"])
            content_ref = next(ref for ref in row[13].split(",") if ref.endswith(".content.raw"))
            self.assertEqual((temp / "case/objects" / Path(content_ref).name).read_bytes(), payload)
        finally:
            holder.cleanup()


if __name__ == "__main__":
    unittest.main()
