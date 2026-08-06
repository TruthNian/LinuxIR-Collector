from __future__ import annotations

import re
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "analyzer"))

from irv15.archive import (  # noqa: E402
    ArchiveSafetyError,
    ArchiveLimits,
    COLLECTOR_OUTER_PROCESS_MEMBER_REQUIREMENT,
    COLLECTOR_PROCESS_BUNDLE_MEMBER_REQUIREMENT,
    PROCESS_RAW_CAPTURE_FILES_PER_PROCESS,
    PROCESS_RAW_RETAINED_FILES_PER_PROCESS,
    EvidenceSource,
)


def _profile_assignments(policy: str, profile: str) -> dict[str, int]:
    match = re.search(
        rf"^\s*{re.escape(profile)}\)\s*$\n(?P<body>.*?)^\s*;;\s*$",
        policy,
        flags=re.MULTILINE | re.DOTALL,
    )
    if match is None:
        raise AssertionError(f"profile not found: {profile}")
    return {
        name: int(value)
        for name, value in re.findall(
            r"^\s*([A-Z][A-Z0-9_]*)=([0-9]+)\s*$",
            match.group("body"),
            flags=re.MULTILINE,
        )
    }


def _shell_loop_words(source: str, loop_variable: str) -> tuple[str, ...]:
    match = re.search(
        rf"for\s+{re.escape(loop_variable)}\s+in\s+(?P<words>.*?)\n\s*do\b",
        source,
        flags=re.DOTALL,
    )
    if match is None:
        raise AssertionError(f"loop not found: {loop_variable}")
    return tuple(match.group("words").split())


class ArchiveLimitContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.policy_source = (ROOT / "collector/core/policy.sh").read_text(encoding="utf-8")
        cls.volatile_source = (ROOT / "collector/modules/volatile.sh").read_text(encoding="utf-8")
        cls.extended = _profile_assignments(cls.policy_source, "extended")

    def test_analyzer_byte_limits_cover_public_extended_profile(self) -> None:
        limits = ArchiveLimits()
        self.assertGreaterEqual(limits.max_archive_bytes, self.extended["MAX_ARCHIVE_BYTES"])
        self.assertGreaterEqual(limits.max_member_bytes, self.extended["RAW_BUDGET_BYTES"])
        self.assertGreaterEqual(
            limits.max_total_bytes,
            self.extended["RAW_BUDGET_BYTES"] + self.extended["FINALIZE_RESERVE_BYTES"],
        )
        self.assertLessEqual(limits.max_total_bytes, 2 * limits.max_archive_bytes)

    def test_process_structure_constants_match_collector(self) -> None:
        proc_files = _shell_loop_words(self.volatile_source, "_ir_proc_file")
        proc_links = _shell_loop_words(self.volatile_source, "_ir_link")
        self.assertEqual(PROCESS_RAW_CAPTURE_FILES_PER_PROCESS, len(proc_files) + len(proc_links))

        retained_match = re.search(
            r"case\s+\$_ir_prr_name\s+in\s+(?P<names>[^)]+)\)\s+continue",
            self.volatile_source,
        )
        self.assertIsNotNone(retained_match)
        retained_names = tuple(retained_match.group("names").split("|"))
        self.assertEqual(PROCESS_RAW_RETAINED_FILES_PER_PROCESS, len(retained_names))

    def test_member_limits_cover_outer_and_inner_process_envelopes(self) -> None:
        max_processes = self.extended["MAX_PROCESS_COUNT"]
        expected_inner = 1 + max_processes * (1 + PROCESS_RAW_CAPTURE_FILES_PER_PROCESS)
        expected_outer_core = 1 + max_processes * (1 + PROCESS_RAW_RETAINED_FILES_PER_PROCESS)

        self.assertEqual(COLLECTOR_PROCESS_BUNDLE_MEMBER_REQUIREMENT, expected_inner)
        self.assertEqual(COLLECTOR_OUTER_PROCESS_MEMBER_REQUIREMENT, expected_outer_core)

        limits = ArchiveLimits()
        self.assertGreaterEqual(limits.max_process_bundle_members, expected_inner)
        self.assertGreaterEqual(limits.max_members, expected_outer_core)
        self.assertGreaterEqual(limits.max_members - expected_outer_core, expected_outer_core)
        self.assertLessEqual(limits.max_process_bundle_members, 2 * expected_inner)
        self.assertLessEqual(limits.max_members, 4 * expected_outer_core)

    def test_archive_input_size_is_bounded_before_tar_parsing(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            archive = Path(temp) / "oversized.tar"
            archive.write_bytes(b"not-a-tar")
            limits = ArchiveLimits(max_archive_bytes=archive.stat().st_size - 1)
            with self.assertRaisesRegex(ArchiveSafetyError, "archive bytes exceed"):
                EvidenceSource(archive, limits=limits)


if __name__ == "__main__":
    unittest.main()
