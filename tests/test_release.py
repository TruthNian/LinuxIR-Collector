from __future__ import annotations

import hashlib
import json
import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class ReleaseContractTests(unittest.TestCase):
    def test_release_metadata_has_one_authority(self) -> None:
        release = dict(
            line.split("=", 1)
            for line in (ROOT / "RELEASE").read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("#")
        )
        schema = json.loads((ROOT / "schemas/schema_manifest.json").read_text(encoding="utf-8"))
        analyzer_init = (ROOT / "analyzer/irv15/__init__.py").read_text(encoding="utf-8")
        policy = (ROOT / "collector/core/policy.sh").read_text(encoding="utf-8")
        finalize = (ROOT / "collector/modules/finalize.sh").read_text(encoding="utf-8")
        self.assertRegex(
            release["product_version"],
            r"^\d+\.\d+\.\d+(?:-[0-9A-Za-z]+(?:\.[0-9A-Za-z]+)*)?$",
        )
        self.assertEqual(release["release_id"], f'linux-ir-v{release["product_version"]}')
        self.assertIn(release["stability"], {"development", "stable"})
        self.assertEqual(
            release["artifact_name"],
            f'collect_linux_ir_universal_{release["product_version"]}.sh',
        )
        if release["stability"] == "stable":
            self.assertNotIn("-", release["product_version"])
        else:
            self.assertRegex(release["product_version"], r"-dev(?:\.|$)")
        self.assertNotIn("candidate", release["artifact_name"])
        self.assertEqual(schema["release_id"], release["release_id"])
        self.assertEqual(schema["schema_version"], release["schema_version"])
        self.assertIn(f'RELEASE_ID = "{release["release_id"]}"', analyzer_init)
        self.assertIn(f'quick-v{release["collector_api"]}', policy)
        self.assertIn(f'standard-v{release["collector_api"]}', policy)
        self.assertIn(f'extended-v{release["collector_api"]}', policy)
        for table_name, table_version in schema["tables"].items():
            self.assertIn(f'"{table_name}": "{table_version}"', finalize)
        for format_name in schema.get("metadata_stream_formats", {}):
            self.assertIn(f'"{format_name}":', finalize)
        self.assertEqual(list((ROOT / "collector/policies").glob("*.env")), [])

    def test_action_contracts_exactly_match_collector_actions(self) -> None:
        main_source = (ROOT / "collector" / "main.sh").read_text(encoding="utf-8")
        actual = set(re.findall(r"^\s*ir_run_action\s+([A-Za-z0-9._-]+)\s+", main_source, re.MULTILINE))
        contracts = json.loads((ROOT / "schemas" / "action_contracts.json").read_text(encoding="utf-8"))
        declared = {item["action_id"] for item in contracts["actions"]}
        self.assertEqual(actual, declared)

    def test_generated_collector_matches_release_manifest(self) -> None:
        release = dict(
            line.split("=", 1)
            for line in (ROOT / "RELEASE").read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("#")
        )
        manifest = json.loads((ROOT / "dist" / "release_manifest.json").read_text(encoding="utf-8"))
        collector = ROOT / "dist" / manifest["collector"]["path"]
        payload = collector.read_bytes()
        self.assertEqual(manifest["release_id"], release["release_id"])
        self.assertEqual(manifest["product_version"], release["product_version"])
        self.assertEqual(manifest["stability"], release["stability"])
        self.assertEqual(manifest["schema_version"], release["schema_version"])
        self.assertEqual(manifest["collector_api"], release["collector_api"])
        self.assertEqual(manifest["analyzer_api"], release["analyzer_api"])
        self.assertEqual(manifest["collector"]["path"], release["artifact_name"])
        self.assertEqual(hashlib.sha256(payload).hexdigest(), manifest["collector"]["sha256"])
        self.assertEqual(len(payload), manifest["collector"]["bytes"])

    def test_collector_logic_has_no_case_specific_ioc(self) -> None:
        text = "\n".join(
            path.read_text(encoding="utf-8")
            for path in sorted((ROOT / "collector").rglob("*.sh"))
        )
        forbidden = [
            r"10\.11\.", r"10\.13\.", r"159\.223\.", r"161\.118\.",
            r"001830034229", r"CoinMiner", r"n-am\.lnxx", r"212\.132\.",
        ]
        for pattern in forbidden:
            self.assertIsNone(re.search(pattern, text, re.IGNORECASE), pattern)

    def test_preservation_result_identity_is_requirement_plus_attempt(self) -> None:
        finalize = (ROOT / "collector" / "modules" / "finalize.sh").read_text(encoding="utf-8")
        self.assertIn("_ir_seen_req", finalize)
        self.assertIn("_ir_seen_attempt", finalize)
        self.assertIn("DUPLICATE_PRESERVATION_RESULT", finalize)
        self.assertNotIn(
            '[ "${_ir_result_count:-0}" -le 1 ] || _ir_result_duplicate=',
            finalize,
        )

    def test_release_has_no_stale_contract_markers(self) -> None:
        text = "\n".join(
            path.read_text(encoding="utf-8")
            for path in sorted((ROOT / "collector").rglob("*.sh"))
        )
        text += (ROOT / "README.md").read_text(encoding="utf-8")
        text += (ROOT / "build" / "build_release.py").read_text(encoding="utf-8")
        for marker in [
            "MEMORY_SAMPLING",
            "quick-v15.0",
            "standard-v15.0",
            "extended-v15.0",
            "collect_linux_ir_universal_v15_candidate.sh",
            "collect_linux_ir_universal_v15_acquisition_candidate.sh",
            "linux-ir-v15.2.0-dev.3",
            "候选分支",
            "候选版",
            "NOT_EXECUTED_CANDIDATE_RELEASE",
        ]:
            self.assertNotIn(marker, text)

    def test_deep_lookback_and_file_candidate_contract_are_active(self) -> None:
        logs = (ROOT / "collector" / "modules" / "logs.sh").read_text(encoding="utf-8")
        filesystem = (ROOT / "collector" / "modules" / "filesystem.sh").read_text(encoding="utf-8")
        self.assertIn("DEEP_LOOKBACK_DAYS * 86400", logs)
        self.assertIn(
            "candidate_id\\troot_id\\towner_id\\treason\\tpriority\\tpath_hex\\tlocator_raw_ref\\trequested_level",
            filesystem,
        )
        self.assertIn("printf '%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\n'", filesystem)

    def test_action_reexec_uses_startup_pinned_private_image(self) -> None:
        main_source = (ROOT / "collector" / "main.sh").read_text(encoding="utf-8")
        runner = (ROOT / "collector" / "core" / "action_runner.sh").read_text(encoding="utf-8")
        self.assertIn("ir_pin_collector_self_image", main_source)
        self.assertIn("collector_self_pinned.sh", main_source)
        self.assertLess(
            main_source.index("ir_pin_collector_self_image\n"),
            main_source.index("ir_run_action precheck_identity"),
        )
        self.assertIn('setsid sh "$IR_SELF_PATH"', runner)
        self.assertIn("WORKER_READY_TIMEOUT", runner)
        self.assertIn(
            'IR_COLLECTOR_SOURCE_PATH=$(ir_existing_absolute_path "$0"',
            main_source,
        )


if __name__ == "__main__":
    unittest.main()
