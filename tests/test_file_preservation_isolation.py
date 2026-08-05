from __future__ import annotations

import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires Linux FIFOs and process groups")
class FilePreservationIsolationTests(unittest.TestCase):
    def test_slow_candidate_does_not_starve_following_root(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/samples.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions/test" \
    "$IR_ROOT/01_raw/filesystem/candidate_locators" "$IR_ROOT/02_host_advisory" \
    "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging" "$IR_ROOT/03_samples/source_locators" \
    "$IR_ROOT/99_diagnostics"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
printf 'requirement_id\\tobject_class\\towner_id\\treason\\tpriority\\trequested_level\\tlocator_ref\\n' > "$IR_ROOT/00_case/preservation_requirements.tsv"
printf 'requirement_id\\tattempt_id\\toutcome\\tartifact_ref\\tsha256\\tbytes\\tidentity_state\\tgap_reason\\n' > "$IR_ROOT/00_case/preservation_results.tsv"
printf 'gap_id\\tdomain\\tobject_id\\treason\\tstatus\\tdetail_ref\\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
printf 'source_id\\tprocess_id\\tsource_kind\\tlocator_raw_ref\\tsha256\\tbytes\\tcompleteness\\tcopy_state\\tbinding_id\\n' > "$IR_ROOT/03_samples/sample_sources.tsv"
printf 'source_id\\tstage\\trealtime_epoch\\tmonotonic_ns\\tstate\\tartifact_ref\\tsha256\\tbytes\\n' > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
printf 'binding_id\\tprocess_id\\tobject_kind\\tsha256\\tcompleteness\\tidentity_state\\n' > "$IR_ROOT/03_samples/content_bindings.tsv"
ACTION_TIMEOUT_SEC=20
FILE_ITEM_TIMEOUT_SEC=3
SAMPLE_ITEM_TIMEOUT_SEC=3
MAX_PERSISTENCE_TREE_BYTES=1048576
MAX_FILE_PRESERVES_PER_ROOT=8
MAX_SINGLE_SAMPLE_BYTES=1048576
SAMPLE_BUDGET_BYTES=10485760
IR_SAMPLE_BYTES_USED=0
IR_SAMPLE_REQUEST_COUNT=0
IR_SAMPLE_COMPLETE_COUNT=0
IR_SAMPLE_BOUNDED_COUNT=0
IR_SAMPLE_INCOMPLETE_COUNT=0
IR_PRESERVATION_REQUIRED_COUNT=0
IR_EVIDENCE_GAP_COUNT=0
IR_ACTION_OUTPUT_COUNT=0
IR_ACTION_STATUS=''
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 20))
mkfifo "$IR_ROOT/slow.fifo"
printf 'preserved-evidence\\n' > "$IR_ROOT/fast.bin"
printf '%s' "$IR_ROOT/slow.fifo" > "$IR_ROOT/01_raw/filesystem/candidate_locators/slow.path.raw"
printf '%s' "$IR_ROOT/fast.bin" > "$IR_ROOT/01_raw/filesystem/candidate_locators/fast.path.raw"
printf 'candidate_id\\troot_id\\towner_id\\treason\\tpriority\\tpath_hex\\tlocator_raw_ref\\trequested_level\\n' > "$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
printf 'slow\\troot_a\\tHOST\\tEXECUTABLE_IN_TRANSIENT_STORAGE\\t10\\t01\\t01_raw/filesystem/candidate_locators/slow.path.raw\\tFULL\\n' >> "$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
printf 'fast\\troot_b\\tHOST\\tEXECUTABLE_IN_TRANSIENT_STORAGE\\t10\\t02\\t01_raw/filesystem/candidate_locators/fast.path.raw\\tFULL\\n' >> "$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
if module_evidence_file_preservation; then rc=0; else rc=$?; fi
[ "$rc" -eq 0 ]
[ "$IR_ACTION_STATUS" = BOUNDED_TIME ]
awk -F '\\t' '$1 == "req_file_slow" && $3 == "BOUNDED_TIME" {{slow=1}} $1 == "req_file_fast" && $3 == "COMPLETE" {{fast=1}} END {{exit !(slow && fast)}}' \
    "$IR_ROOT/00_case/preservation_results.tsv"
awk -F '\\t' 'NR > 1 {{count[$1]++}} END {{for (id in count) if (count[id] != 1) exit 1}}' \
    "$IR_ROOT/00_case/preservation_results.tsv"
'''
            started = time.monotonic()
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=14,
                check=False,
            )
            elapsed = time.monotonic() - started
        diagnostic = result.stderr + "\n" + result.stdout
        self.assertEqual(result.returncode, 0, diagnostic)
        self.assertLess(elapsed, 10.0, diagnostic)


if __name__ == "__main__":
    unittest.main()
