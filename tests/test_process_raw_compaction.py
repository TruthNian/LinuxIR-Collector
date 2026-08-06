from __future__ import annotations

import os
import subprocess
import tarfile
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class ProcessRawCompactionTests(unittest.TestCase):
    def _fixture(self, temp: Path) -> tuple[Path, Path]:
        case = temp / "case"
        action = case / "01_raw/actions/core_proc_snapshot"
        process = case / "01_raw/volatile/processes/123_456"
        action.mkdir(parents=True)
        process.mkdir(parents=True)
        payloads = {
            "status.raw": b"Name:\tfixture\n",
            "cmdline.raw": b"/usr/bin/fixture\x00--test\x00",
            "link_exe.raw": b"/usr/bin/fixture",
            "stat.raw": b"123 (fixture) S 1 2 3\n",
            "cgroup.raw": b"0::/fixture\n",
            "io.raw": b"read_bytes: 1\n",
            "link_cwd.raw": b"/tmp",
            "link_ns_net.raw": b"net:[42]",
        }
        for name, payload in payloads.items():
            (process / name).write_bytes(payload)
        refs = action / "artifact_refs.txt"
        refs.write_text(
            "".join(
                f"01_raw/volatile/processes/123_456/{name}\n" for name in payloads
            ),
            encoding="ascii",
        )
        return case, action

    def _run(self, case: Path, action: Path, mode: str = "success") -> subprocess.CompletedProcess[str]:
        script = f'''\
set -eu
. "{ROOT / 'collector/modules/volatile.sh'}"
IR_TAB=$(printf '\\t')
IR_ROOT="{case}"
IR_OUTPUT_PARENT="{case.parent}"
COLLECTION_ID=process_raw_fixture_{mode}
IR_PROCESS_RAW_RECOVERY_ROOT="$IR_OUTPUT_PARENT/.linux-ir-recovery-$COLLECTION_ID"
NO_ARCHIVE=0
IR_CURRENT_ACTION_DIR="{action}"
IR_SNAPSHOT_ID=snap_test
IR_ACTION_OUTPUT_COUNT=$(wc -l < "$IR_CURRENT_ACTION_DIR/artifact_refs.txt")
RAW_BUDGET_BYTES=10485760
IR_TEST_RUN_COUNT=0
ir_is_uint() {{ case ${{1-}} in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }}
ir_file_bytes() {{ wc -c < "$1" | tr -d ' '; }}
ir_path_hex() {{ printf '2f746d70\\n'; }}
ir_package_bytes() {{ du -sk "$IR_ROOT" | awk '{{print $1 * 1024}}'; }}
ir_remaining_action_seconds() {{ printf '30\\n'; }}
ir_record_output() {{
    IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
    printf '%s\\n' "$1" >> "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
}}
ir_run_bounded_command() {{
    IR_TEST_RUN_COUNT=$((IR_TEST_RUN_COUNT + 1))
    out=$3
    err=$4
    shift 4
    case "{mode}:$IR_TEST_RUN_COUNT" in
        fail_create:1)
            printf 'partial tar' > "$out"
            printf 'forced create failure\\n' > "$err"
            return 1
            ;;
        bounded_create:1)
            printf 'partial tar' > "$out"
            printf 'forced create bound\\n' > "$err"
            return 125
            ;;
        mismatch_verify:2)
            printf './processes/123_456/status.raw\\n' > "$out"
            : > "$err"
            return 0
            ;;
        compare_unsupported:3)
            : > "$out"
            printf 'tar compare unsupported\\n' > "$err"
            return 2
            ;;
    esac
    "$@" > "$out" 2> "$err"
}}
ir_compact_process_raw_tree
actual=$(wc -l < "$IR_CURRENT_ACTION_DIR/artifact_refs.txt" | tr -d ' ')
[ "$actual" -eq "$IR_ACTION_OUTPUT_COUNT" ]
'''
        return subprocess.run(
            ["/bin/sh", "-c", script],
            text=True,
            capture_output=True,
            timeout=20,
            check=False,
        )

    def test_success_bundles_full_tree_and_only_keeps_contract_files_loose(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            case, action = self._fixture(temp)
            result = self._run(case, action)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

            process = case / "01_raw/volatile/processes/123_456"
            self.assertEqual(
                {path.name for path in process.iterdir() if path.is_file()},
                {"status.raw", "cmdline.raw", "link_exe.raw"},
            )
            recovery = (
                case.parent
                / ".linux-ir-recovery-process_raw_fixture_success"
                / "01_raw/volatile/processes/123_456"
            )
            self.assertEqual(
                {path.name for path in recovery.iterdir() if path.is_file()},
                {"stat.raw", "cgroup.raw", "io.raw", "link_cwd.raw", "link_ns_net.raw"},
            )
            self.assertEqual((recovery / "io.raw").read_bytes(), b"read_bytes: 1\n")
            archive = case / "01_raw/volatile/process_raw_full.tar"
            with tarfile.open(archive, "r:") as handle:
                members = set(handle.getnames())
                self.assertIn("./processes/123_456/stat.raw", members)
                self.assertIn("./processes/123_456/cgroup.raw", members)
                self.assertIn("./processes/123_456/io.raw", members)
                self.assertIn("./processes/123_456/link_ns_net.raw", members)
                extracted = handle.extractfile("./processes/123_456/io.raw")
                self.assertIsNotNone(extracted)
                self.assertEqual(extracted.read(), b"read_bytes: 1\n")

            refs = (action / "artifact_refs.txt").read_text(encoding="ascii").splitlines()
            self.assertIn("01_raw/volatile/process_raw_full.tar", refs)
            self.assertIn("01_raw/volatile/processes/123_456/status.raw", refs)
            self.assertIn("01_raw/volatile/processes/123_456/cmdline.raw", refs)
            self.assertIn("01_raw/volatile/processes/123_456/link_exe.raw", refs)
            self.assertNotIn("01_raw/volatile/processes/123_456/stat.raw", refs)
            state = (case / "01_raw/volatile/process_raw_compaction.tsv").read_text(encoding="ascii")
            self.assertIn("\tCOMPLETE\tTAR_UNCOMPRESSED\t", state)
            self.assertIn("\t8\t8\t3\t5\t0\t", state)
            self.assertIn("\tBUNDLE_VALIDATED_EXTERNAL_RECOVERY_RETAINED\t", state)

    def test_create_failure_preserves_every_original(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            case, action = self._fixture(temp)
            before = {
                path.name: path.read_bytes()
                for path in (case / "01_raw/volatile/processes/123_456").iterdir()
            }
            result = self._run(case, action, "fail_create")
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            process = case / "01_raw/volatile/processes/123_456"
            after = {path.name: path.read_bytes() for path in process.iterdir()}
            self.assertEqual(after, before)
            self.assertFalse((case / "01_raw/volatile/process_raw_full.tar").exists())
            state = (case / "01_raw/volatile/process_raw_compaction.tsv").read_text(encoding="ascii")
            self.assertIn("\tFAILED\tTAR_UNCOMPRESSED\tNONE\t", state)
            self.assertIn("\tTAR_CREATE_FAILED\t", state)

    def test_create_bound_preserves_every_original(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            case, action = self._fixture(temp)
            before = sorted(path.name for path in (case / "01_raw/volatile/processes/123_456").iterdir())
            result = self._run(case, action, "bounded_create")
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            after = sorted(path.name for path in (case / "01_raw/volatile/processes/123_456").iterdir())
            self.assertEqual(after, before)
            self.assertFalse((case / "01_raw/volatile/process_raw_full.tar").exists())
            state = (case / "01_raw/volatile/process_raw_compaction.tsv").read_text(encoding="ascii")
            self.assertIn("\tBOUNDED_BYTES\tTAR_UNCOMPRESSED\tNONE\t", state)
            self.assertIn("\tTAR_CREATE_OUTPUT_LIMIT\t", state)

    def test_member_count_mismatch_never_publishes_or_deletes(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            case, action = self._fixture(temp)
            before = {
                path.name: path.read_bytes()
                for path in (case / "01_raw/volatile/processes/123_456").iterdir()
            }
            result = self._run(case, action, "mismatch_verify")
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            process = case / "01_raw/volatile/processes/123_456"
            after = {path.name: path.read_bytes() for path in process.iterdir()}
            self.assertEqual(after, before)
            self.assertFalse((case / "01_raw/volatile/process_raw_full.tar").exists())
            state = (case / "01_raw/volatile/process_raw_compaction.tsv").read_text(encoding="ascii")
            self.assertIn("\tFAILED\tTAR_UNCOMPRESSED\tNONE\t8\t1\t", state)
            self.assertIn("\tTAR_MEMBER_COUNT_MISMATCH\t", state)

    def test_compare_unsupported_keeps_all_loose_evidence(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            case, action = self._fixture(temp)
            before = {
                path.name: path.read_bytes()
                for path in (case / "01_raw/volatile/processes/123_456").iterdir()
            }
            result = self._run(case, action, "compare_unsupported")
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            process = case / "01_raw/volatile/processes/123_456"
            after = {path.name: path.read_bytes() for path in process.iterdir()}
            self.assertEqual(after, before)
            self.assertFalse((case / "01_raw/volatile/process_raw_full.tar").exists())
            state = (case / "01_raw/volatile/process_raw_compaction.tsv").read_text(encoding="ascii")
            self.assertIn("\tSKIPPED\tTAR_UNCOMPRESSED\tNONE\t8\t8\t", state)
            self.assertIn("\t0\tTAR_CONTENT_COMPARE_FAILED_OR_UNSUPPORTED\t", state)

    def test_current_analyzer_direct_reference_invariants_still_pass(self) -> None:
        try:
            from tests.test_analyzer import _manifest, _write_v15
        except ModuleNotFoundError:
            # tests/run_tests.py discovers this directory as a top-level test
            # path, while `python -m unittest tests...` imports it as a package.
            from test_analyzer import _manifest, _write_v15
        from irv15.model import verify_source

        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            case = temp / "ir_linux_compacted"
            case.mkdir()
            _write_v15(case)
            action = case / "01_raw/actions/core_proc_snapshot"
            action.mkdir(parents=True)
            process = case / "01_raw/volatile/processes/123_456"
            (process / "status.raw").write_text("Name:\tfixture\n", encoding="ascii")
            (process / "cmdline.raw").write_bytes(b"/usr/bin/test\x00")
            (process / "stat.raw").write_text("123 (test) S 1 2 3\n", encoding="ascii")
            (action / "artifact_refs.txt").write_text(
                "01_raw/volatile/processes/123_456/link_exe.raw\n"
                "01_raw/volatile/processes/123_456/status.raw\n"
                "01_raw/volatile/processes/123_456/cmdline.raw\n"
                "01_raw/volatile/processes/123_456/stat.raw\n",
                encoding="ascii",
            )
            result = self._run(case, action)
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            _manifest(case)
            validation = verify_source(case)
            self.assertFalse(validation.has_errors, validation.issues)
            codes = {issue["code"] for issue in validation.issues}
            self.assertNotIn("INV_PROCESS_RAW_REF_MISSING", codes)
            self.assertNotIn("INV_MAIN_EXE_RAW_REF_MISSING", codes)
            self.assertNotIn("INV_MAIN_EXE_EVALUATION_RAW_REF_MISSING", codes)


if __name__ == "__main__":
    unittest.main()
