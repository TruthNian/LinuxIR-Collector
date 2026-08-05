from __future__ import annotations

import hashlib
import io
import json
import sqlite3
import tarfile
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
ANALYZER = ROOT / "analyzer"
import sys

sys.path.insert(0, str(ANALYZER))

from irv15.archive import ArchiveSafetyError, EvidenceSource  # noqa: E402
from irv15.model import analyze_to_directory, verify_source  # noqa: E402


def _manifest(root: Path) -> None:
    lines = []
    for path in sorted(item for item in root.rglob("*") if item.is_file() and item.name != "SHA256SUMS"):
        relative = path.relative_to(root).as_posix()
        lines.append(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {relative}\n")
    (root / "SHA256SUMS").write_text("".join(lines), encoding="utf-8")


def _archive_directory(root: Path, archive: Path) -> None:
    with tarfile.open(archive, "w:gz") as handle:
        handle.add(root, arcname=root.name, recursive=True)


def _write_v15(root: Path, *, broken_sample: bool = False) -> None:
    for relative in [
        "00_case", "01_raw/volatile/processes/123_456", "02_host_advisory",
        "03_samples/sha256", "analyzer_requirements",
    ]:
        (root / relative).mkdir(parents=True, exist_ok=True)
    schema = {
        "schema_id": "linux-ir-evidence",
        "schema_version": "15.1",
        "release_id": "test-release",
    }
    (root / "00_case/schema_manifest.json").write_text(json.dumps(schema), encoding="utf-8")
    (root / "00_case/evidence_integrity_state.json").write_text(
        json.dumps({"sample_summary": {"tier_a": 1 if broken_sample else 0}}), encoding="utf-8"
    )
    (root / "01_raw/volatile/processes/123_456/link_exe.raw").write_bytes(b"/usr/bin/test")
    (root / "01_raw/volatile/process_observations.tsv").write_text(
        "snapshot_id\tboot_id\tpid\tstart_ticks_pre\tstart_ticks_post\tidentity_state\traw_dir_ref\n"
        "snap\tboot\t123\t456\t456\tSTABLE\t01_raw/volatile/processes/123_456\n",
        encoding="ascii",
    )
    (root / "01_raw/volatile/main_executable_observations.tsv").write_text(
        "snapshot_id\tprocess_id\tpid\tlocator_kind\tdev\tinode\tsize\tmtime_epoch\tmode_hex\tdeleted\ttemp_path\tmemfd\tidentity_state\ttarget_raw_ref\ttarget_path_hex\n"
        "snap\tboot_123_456\t123\tPROC_EXE\t1\t2\t3\t4\t81ed\t0\t0\t0\tSTABLE\t01_raw/volatile/processes/123_456/link_exe.raw\t2f7573722f62696e2f74657374\n",
        encoding="ascii",
    )
    (root / "01_raw/volatile/main_executable_evaluations.tsv").write_text(
        "snapshot_id\tprocess_id\tpid\tstart_ticks\tidentity_state\tevaluation_state\treason\traw_ref\n"
        "snap\tboot_123_456\t123\t456\tSTABLE\tOBSERVED\tPROC_EXE_OBSERVED\t01_raw/volatile/processes/123_456/link_exe.raw\n",
        encoding="ascii",
    )
    candidate = (
        "cand_1\tboot_123_456\t123\t456\tA\t1\t0\t0\t0\t0\t0\t0\n"
        if broken_sample else ""
    )
    (root / "02_host_advisory/candidates.tsv").write_text(
        "candidate_id\tprocess_id\tpid\tstart_ticks\ttier\tmain_deleted\tmain_temp\tmain_memfd\tmap_deleted_exec\tmap_memfd_exec\tmap_rwx_anon\tioc_match\n"
        + candidate,
        encoding="ascii",
    )
    digest = hashlib.sha256(b"missing-sample").hexdigest()
    sample = (
        f"exe_123_456_tx1\tboot_123_456\tMAIN_EXE\t03_samples/source_locators/x.raw\t{digest}\t14\tFULL\tSTABLE\tmain_boot_123_456_tx1\n"
        if broken_sample else ""
    )
    binding = (
        f"main_boot_123_456_tx1\tboot_123_456\tMAIN_EXE\t{digest}\tFULL\tSTABLE\n"
        if broken_sample else ""
    )
    (root / "03_samples/sample_sources.tsv").write_text(
        "source_id\tprocess_id\tsource_kind\tlocator_raw_ref\tsha256\tbytes\tcompleteness\tcopy_state\tbinding_id\n" + sample,
        encoding="ascii",
    )
    (root / "03_samples/content_bindings.tsv").write_text(
        "binding_id\tprocess_id\tobject_kind\tsha256\tcompleteness\tidentity_state\n" + binding,
        encoding="ascii",
    )
    (root / "00_case/preservation_requirements.tsv").write_text(
        "requirement_id\tobject_class\towner_id\treason\tpriority\trequested_level\tlocator_ref\n",
        encoding="ascii",
    )
    (root / "00_case/preservation_results.tsv").write_text(
        "requirement_id\tattempt_id\toutcome\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n",
        encoding="ascii",
    )
    (root / "00_case/preservation_results_reconciled.tsv").write_text(
        "requirement_id\tterminal_outcome\tselected_attempt\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n",
        encoding="ascii",
    )
    (root / "00_case/action_runs.tsv").write_text(
        "action_id\tcontract_version\tphase\timpact\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\n"
        "precheck_identity\t1.0\tPRECHECK\tblocking\tSUCCESS\tOK\t0\t1\t2\n"
        "precheck_capabilities\t1.0\tPRECHECK\tcore-gap\tSUCCESS\tOK\t0\t1\t2\n"
        "precheck_space\t1.0\tPRECHECK\tblocking\tSUCCESS\tOK\t0\t1\t2\n"
        "core_network_proc\t1.0\tCORE_VOLATILE\tcore-gap\tSUCCESS\tOK\t0\t1\t2\n"
        "core_proc_snapshot\t1.0\tCORE_VOLATILE\tblocking\tSUCCESS\tOK\t0\t1\t2\n"
        "priority_process_transactions\t1.0\tPRIORITY_PRESERVATION\tcore-gap\tEMPTY_VALIDATED\tNONE\t0\t1\t2\n"
        "kernel_baseline\t1.0\tBASELINE_COVERAGE\tcore-gap\tSUCCESS\tOK\t0\t1\t2\n"
        "accounts_baseline\t1.0\tBASELINE_COVERAGE\tcore-gap\tSUCCESS\tOK\t0\t1\t2\n"
        "persistence_baseline\t1.0\tBASELINE_COVERAGE\tcore-gap\tSUCCESS\tOK\t0\t1\t2\n"
        "logs_baseline\t1.0\tBASELINE_COVERAGE\tcore-gap\tSUCCESS\tOK\t0\t1\t2\n"
        "home_coverage\t1.0\tBASELINE_COVERAGE\tcore-gap\tSUCCESS\tOK\t0\t1\t2\n"
        "filesystem_roots\t1.0\tBASELINE_COVERAGE\tcore-gap\tEMPTY_VALIDATED\tNONE\t0\t1\t2\n"
        "evidence_file_preservation\t1.0\tPRIORITY_PRESERVATION\tcore-gap\tEMPTY_VALIDATED\tNONE\t0\t1\t2\n"
        "priority_sample_validation\t1.0\tPRESEAL_VALIDATION\tsample-blocking\tEMPTY_VALIDATED\tNONE\t0\t1\t2\n"
        "preseal_validation\t1.0\tPRESEAL_VALIDATION\tblocking\tSUCCESS\tOK\t0\t1\t2\n",
        encoding="ascii",
    )
    (root / "00_case/action_events.tsv").write_text(
        "event_seq\taction_id\tevent\trealtime_epoch\tmonotonic_ns\tstatus\tartifact_ref\n"
        "1\tcore_proc_snapshot\tSTARTED\t1\t1\tRUNNING\tx\n"
        "2\tcore_proc_snapshot\tFINISHED\t2\t2\tSUCCESS\ty\n",
        encoding="ascii",
    )
    _manifest(root)


def _write_preservation_contract(
    root: Path,
    *,
    requirement_id: str = "req_test",
    outcome: str = "COMPLETE",
    artifact: str = "03_samples/sha256/test.bin",
    payload: bytes = b"test-payload",
    declared_hash: str | None = None,
    declared_bytes: int | None = None,
    duplicate_evaluation: bool = False,
) -> None:
    _write_v15(root)
    if artifact != "NONE":
        target = root / artifact
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(payload)
    digest = declared_hash or hashlib.sha256(payload).hexdigest()
    size = len(payload) if declared_bytes is None else declared_bytes
    (root / "00_case/preservation_requirements.tsv").write_text(
        "requirement_id\tobject_class\towner_id\treason\tpriority\trequested_level\tlocator_ref\n"
        f"{requirement_id}\tFILE\towner\tSTRUCTURAL\t10\tFULL\tlocator.raw\n",
        encoding="ascii",
    )
    (root / "00_case/preservation_results.tsv").write_text(
        "requirement_id\tattempt_id\toutcome\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n"
        f"{requirement_id}\tattempt\t{outcome}\t{artifact}\t{digest}\t{size}\tSTABLE\tNONE\n",
        encoding="ascii",
    )
    (root / "00_case/preservation_results_reconciled.tsv").write_text(
        "requirement_id\tterminal_outcome\tselected_attempt\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n"
        f"{requirement_id}\t{outcome}\tattempt\t{artifact}\t{digest}\t{size}\tSTABLE\tNONE\n",
        encoding="ascii",
    )
    if duplicate_evaluation:
        path = root / "01_raw/volatile/main_executable_evaluations.tsv"
        path.write_text(path.read_text(encoding="ascii") + path.read_text(encoding="ascii").splitlines()[1] + "\n", encoding="ascii")
    _manifest(root)


def _add_full_content_binding(
    root: Path,
    *,
    binding_id: str,
    owner_id: str,
    object_kind: str,
    payload: bytes = b"preserved-content",
) -> str:
    digest = hashlib.sha256(payload).hexdigest()
    content = root / f"03_samples/sha256/{digest}.bin"
    content.parent.mkdir(parents=True, exist_ok=True)
    content.write_bytes(payload)
    locator_ref = f"03_samples/source_locators/{binding_id}.raw"
    locator = root / locator_ref
    locator.parent.mkdir(parents=True, exist_ok=True)
    locator.write_bytes(b"/preserved/source")
    with (root / "03_samples/sample_sources.tsv").open("a", encoding="ascii") as handle:
        handle.write(
            f"source_{binding_id}\t{owner_id}\t{object_kind}\t{locator_ref}\t"
            f"{digest}\t{len(payload)}\tFULL\tSTABLE\t{binding_id}\n"
        )
    with (root / "03_samples/content_bindings.tsv").open("a", encoding="ascii") as handle:
        handle.write(
            f"{binding_id}\t{owner_id}\t{object_kind}\t{digest}\tFULL\tSTABLE\n"
        )
    _manifest(root)
    return digest


class ArchiveSafetyTests(unittest.TestCase):
    def test_reject_absolute_member(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            archive = Path(temp) / "bad.tar"
            with tarfile.open(archive, "w") as handle:
                info = tarfile.TarInfo("/etc/passwd")
                info.size = 1
                handle.addfile(info, io.BytesIO(b"x"))
            with self.assertRaises(ArchiveSafetyError):
                EvidenceSource(archive)

    def test_reject_parent_traversal(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            archive = Path(temp) / "bad.tar"
            with tarfile.open(archive, "w") as handle:
                info = tarfile.TarInfo("root/../../escape")
                info.size = 1
                handle.addfile(info, io.BytesIO(b"x"))
            with self.assertRaises(ArchiveSafetyError):
                EvidenceSource(archive)

    def test_link_members_are_never_openable(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            archive = Path(temp) / "links.tar"
            with tarfile.open(archive, "w") as handle:
                info = tarfile.TarInfo("root/link")
                info.type = tarfile.SYMTYPE
                info.linkname = "/etc/passwd"
                handle.addfile(info)
            with EvidenceSource(archive) as source:
                self.assertEqual(source.inspection.link_count, 1)
                self.assertFalse(source.exists("link"))
                with self.assertRaises(FileNotFoundError):
                    source.open_binary("link")


class SemanticTests(unittest.TestCase):
    def test_valid_v15_minimum_package(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_test_1"
            root.mkdir()
            _write_v15(root)
            archive = temp_path / "valid.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertFalse(result.has_errors, result.issues)
            self.assertTrue(result.manifest_valid)
            self.assertEqual(result.seal_state, "SEALED")

    def test_directory_package_is_not_called_sealed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp) / "ir_linux_test_dir"
            root.mkdir()
            _write_v15(root)
            result = verify_source(root)
            self.assertFalse(result.has_errors, result.issues)
            self.assertTrue(result.manifest_valid)
            self.assertEqual(result.seal_state, "UNSEALED")
            self.assertEqual(result.disposition, "DIRECTORY_ONLY_UNSEALED")

    def test_missing_full_sample_is_blocking(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_test_2"
            root.mkdir()
            _write_v15(root, broken_sample=True)
            archive = temp_path / "broken.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            codes = {item["code"] for item in result.issues}
            self.assertIn("INV_SAMPLE_MEMBER_MISSING", codes)
            self.assertIn("INV_BINDING_WITHOUT_CONTENT", codes)

    def test_host_filesystem_binding_is_not_required_to_name_a_process(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_host_binding"
            root.mkdir()
            _write_v15(root)
            _add_full_content_binding(
                root,
                binding_id="binding_fs_candidate_1",
                owner_id="HOST_FILESYSTEM",
                object_kind="FILESYSTEM_CANDIDATE",
            )
            archive = temp_path / "host-binding.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            codes = {item["code"] for item in result.issues}
            self.assertNotIn("INV_BINDING_UNKNOWN_PROCESS", codes)
            self.assertFalse(result.has_errors, result.issues)

    def test_host_filesystem_binding_requires_the_host_owner_namespace(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_bad_host_binding"
            root.mkdir()
            _write_v15(root)
            _add_full_content_binding(
                root,
                binding_id="binding_fs_candidate_bad_owner",
                owner_id="boot_123_456",
                object_kind="FILESYSTEM_CANDIDATE",
            )
            archive = temp_path / "bad-host-binding.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertIn(
                "INV_BINDING_HOST_OWNER_INVALID",
                {item["code"] for item in result.issues},
            )

    def test_process_binding_still_requires_a_known_process(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_unknown_process_binding"
            root.mkdir()
            _write_v15(root)
            _add_full_content_binding(
                root,
                binding_id="binding_unknown_process",
                owner_id="not_a_process",
                object_kind="MAIN_EXE",
            )
            archive = temp_path / "unknown-process-binding.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertIn(
                "INV_BINDING_UNKNOWN_PROCESS",
                {item["code"] for item in result.issues},
            )

    def test_known_process_binding_keeps_process_scope(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_known_process_binding"
            root.mkdir()
            _write_v15(root)
            _add_full_content_binding(
                root,
                binding_id="binding_known_process",
                owner_id="boot_123_456",
                object_kind="MAIN_EXE",
            )
            archive = temp_path / "known-process-binding.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            codes = {item["code"] for item in result.issues}
            self.assertNotIn("INV_BINDING_UNKNOWN_PROCESS", codes)
            self.assertNotIn("INV_BINDING_OWNER_SCOPE_UNKNOWN", codes)
            self.assertFalse(result.has_errors, result.issues)

    def test_normalized_database_preserves_host_scoped_content_binding(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_host_binding_database"
            root.mkdir()
            _write_v15(root)
            digest = _add_full_content_binding(
                root,
                binding_id="binding_fs_candidate_db",
                owner_id="HOST_FILESYSTEM",
                object_kind="FILESYSTEM_CANDIDATE",
            )
            archive = temp_path / "host-binding-database.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertFalse(result.has_errors, result.issues)
            output = temp_path / "analysis"
            analyze_to_directory(archive, output, result)
            connection = sqlite3.connect(output / "case.sqlite")
            try:
                row = connection.execute(
                    "SELECT owner_id, owner_scope, object_kind, sha256 "
                    "FROM content_bindings WHERE binding_id=?",
                    ("binding_fs_candidate_db",),
                ).fetchone()
                executable_count = connection.execute(
                    "SELECT COUNT(*) FROM executable_bindings WHERE binding_id=?",
                    ("binding_fs_candidate_db",),
                ).fetchone()[0]
            finally:
                connection.close()
            self.assertEqual(
                row,
                ("HOST_FILESYSTEM", "HOST", "FILESYSTEM_CANDIDATE", digest),
            )
            self.assertEqual(executable_count, 0)

    def test_unclosed_started_action_is_aborted_invariant(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_test_3"
            root.mkdir()
            _write_v15(root)
            (root / "00_case/action_events.tsv").write_text(
                "event_seq\taction_id\tevent\trealtime_epoch\tmonotonic_ns\tstatus\tartifact_ref\n"
                "1\tcore_proc_snapshot\tSTARTED\t1\t1\tRUNNING\tx\n",
                encoding="ascii",
            )
            _manifest(root)
            archive = temp_path / "unclosed.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertIn("INV_ACTION_ABORTED_UNCLOSED", {item["code"] for item in result.issues})

    def test_multiple_attempts_for_one_requirement_are_allowed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_test_multi_attempt"
            root.mkdir()
            _write_v15(root)
            (root / "00_case/preservation_requirements.tsv").write_text(
                "requirement_id\tobject_class\towner_id\treason\tpriority\trequested_level\tlocator_raw_ref\n"
                "req_1\tPROCESS_EXECUTABLE\tboot_123_456\tSTRUCTURAL_PROCESS_PROMOTION\t10\tFULL\tNONE\n",
                encoding="ascii",
            )
            (root / "00_case/preservation_results.tsv").write_text(
                "requirement_id\tattempt_id\toutcome\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n"
                "req_1\ttx1\tDENIED\tNONE\tNONE\t0\tNONE\tSOURCE_NOT_READABLE\n"
                "req_1\ttx2\tBOUNDED_TIME\tNONE\tNONE\t0\tNONE\tCOPY_TIMEOUT\n",
                encoding="ascii",
            )
            (root / "00_case/preservation_results_reconciled.tsv").write_text(
                "requirement_id\tterminal_outcome\tselected_attempt\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n"
                "req_1\tBOUNDED_TIME\ttx2\tNONE\tNONE\t0\tNONE\tCOPY_TIMEOUT\n",
                encoding="ascii",
            )
            _manifest(root)
            archive = temp_path / "multi-attempt.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            codes = {item["code"] for item in result.issues}
            self.assertNotIn("INV_REQUIREMENT_RECONCILIATION_COUNT", codes)
            self.assertEqual(result.sample_state, "BOUNDED")

    def test_stable_process_requires_exactly_one_main_executable_evaluation(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_eval_duplicate"
            root.mkdir()
            _write_preservation_contract(root, duplicate_evaluation=True)
            archive = temp_path / "eval-duplicate.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertIn(
                "INV_STABLE_PROCESS_MAIN_EXE_EVALUATION_COUNT",
                {item["code"] for item in result.issues},
            )

    def test_each_requirement_requires_one_reconciled_terminal(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_missing_terminal"
            root.mkdir()
            _write_v15(root)
            (root / "00_case/preservation_requirements.tsv").write_text(
                "requirement_id\tobject_class\towner_id\treason\tpriority\trequested_level\tlocator_ref\n"
                "req_missing\tFILE\towner\tSTRUCTURAL\t10\tFULL\tlocator.raw\n",
                encoding="ascii",
            )
            _manifest(root)
            archive = temp_path / "missing-terminal.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertIn(
                "INV_PRESERVATION_REQUIREMENT_TERMINAL_COUNT",
                {item["code"] for item in result.issues},
            )
            self.assertEqual(result.sample_state, "INCOMPLETE")

    def test_complete_result_artifact_hash_and_size_must_match(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_bad_complete"
            root.mkdir()
            _write_preservation_contract(root, declared_bytes=999)
            archive = temp_path / "bad-complete.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertIn(
                "INV_COMPLETE_RESULT_SIZE_MISMATCH",
                {item["code"] for item in result.issues},
            )
            self.assertEqual(result.sample_state, "INCOMPLETE")

    def test_bounded_requirement_derives_bounded_sample_state(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            root = temp_path / "ir_linux_bounded"
            root.mkdir()
            _write_preservation_contract(
                root,
                outcome="BOUNDED_BYTES",
                artifact="NONE",
                declared_hash="NONE",
                declared_bytes=0,
            )
            archive = temp_path / "bounded.tar.gz"
            _archive_directory(root, archive)
            result = verify_source(archive)
            self.assertEqual(result.sample_state, "BOUNDED")


class PrivateCompatibilityTests(unittest.TestCase):
    def test_real_v14_fixture_detects_silent_derivation_failure(self) -> None:
        fixture = ROOT.parent / "ir_linux_10.11.13.131_20260804_120524.tar.gz"
        if not fixture.exists():
            self.skipTest("private v14 fixture is not present")
        result = verify_source(fixture)
        codes = {item["code"] for item in result.issues}
        self.assertGreater(result.counts["stable_hashed_handles"], 0)
        self.assertGreater(result.counts["recoverable_content_objects"], 0)
        self.assertEqual(result.counts["declared_executable_objects"], 0)
        self.assertIn("V14_SILENT_EXECUTABLE_DERIVATION_FAILURE", codes)
        self.assertIn("V14_SILENT_BINDING_DERIVATION_FAILURE", codes)


if __name__ == "__main__":
    unittest.main()
