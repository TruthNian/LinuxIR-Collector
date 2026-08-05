from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class FilePreservationSchedulerTests(unittest.TestCase):
    def test_malformed_candidate_rows_force_degraded_plan_without_silent_drop(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/99_diagnostics"
ACTION_TIMEOUT_SEC=10
MAX_PERSISTENCE_TREE_BYTES=1048576
cat > "$IR_ROOT/input.tsv" <<'EOF'
candidate_id\troot_id\towner_id\treason\tpriority\tpath_hex\tlocator_raw_ref\trequested_level
good\troot_a\towner_a\tTRANSIENT\t10\t2f746d702f78\tloc/good.raw\tFULL
bad\troot_b\towner_b\tTRUNCATED
EOF
ir_build_file_preservation_plan "$IR_ROOT/input.tsv" "$IR_ROOT/plan.tsv"
[ "$IR_FILE_PLAN_DEGRADED" -eq 1 ]
[ "$IR_FILE_PLAN_MALFORMED_COUNT" -eq 1 ]
[ "$(wc -l < "$IR_ROOT/plan.tsv")" -eq 2 ]
grep -q 'good' "$IR_ROOT/plan.tsv"
! grep -q 'bad' "$IR_ROOT/plan.tsv"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=5, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_failed_sort_cannot_silently_drop_candidates(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/99_diagnostics" "$IR_ROOT/fakebin"
printf '#!/bin/sh\\nexit 1\\n' > "$IR_ROOT/fakebin/sort"
chmod 700 "$IR_ROOT/fakebin/sort"
PATH="$IR_ROOT/fakebin:$PATH"
export PATH
ACTION_TIMEOUT_SEC=10
MAX_PERSISTENCE_TREE_BYTES=1048576
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 10))
printf 'candidate_id\\troot_id\\towner_id\\treason\\tpriority\\tpath_hex\\tlocator_raw_ref\\trequested_level\\n' > "$IR_ROOT/input.tsv"
printf 'one\\troot_a\\tHOST\\tEXECUTABLE_IN_TRANSIENT_STORAGE\\t10\\t01\\tloc/one\\tFULL\\n' >> "$IR_ROOT/input.tsv"
ir_build_file_preservation_plan "$IR_ROOT/input.tsv" "$IR_ROOT/plan.tsv"
[ "$IR_FILE_PLAN_DEGRADED" -eq 1 ]
[ "$(awk 'END {{print NR}}' "$IR_ROOT/plan.tsv")" -eq 2 ]
grep -q '^1.one.root_a' "$IR_ROOT/plan.tsv"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=10,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_priority_dedup_and_root_round_robin_are_deterministic(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/01_raw/filesystem" "$IR_ROOT/99_diagnostics"
ACTION_TIMEOUT_SEC=10
MAX_PERSISTENCE_TREE_BYTES=1048576
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 10))
write_candidates() {{
    out=$1
    printf 'candidate_id\\troot_id\\towner_id\\treason\\tpriority\\tpath_hex\\tlocator_raw_ref\\trequested_level\\n' > "$out"
    printf 'a_setid\\troot_a\\tHOST\\tSETID_REGULAR_FILE\\t80\\t2f7573722f62696e2f61\\tloc/a_setid\\tFULL\\n' >> "$out"
    printf 'a_tmp2\\troot_a\\tHOST\\tEXECUTABLE_IN_TRANSIENT_STORAGE\\t10\\t2f746d702f62\\tloc/a_tmp2\\tFULL\\n' >> "$out"
    printf 'b_tmp1\\troot_b\\tHOST\\tEXECUTABLE_IN_TRANSIENT_STORAGE\\t10\\t2f746d702f63\\tloc/b_tmp1\\tFULL\\n' >> "$out"
    printf 'a_tmp1\\troot_a\\tHOST\\tEXECUTABLE_IN_TRANSIENT_STORAGE\\t10\\t2f746d702f61\\tloc/a_tmp1\\tFULL\\n' >> "$out"
    printf 'dup_low_value\\troot_a\\tHOST\\tSETID_REGULAR_FILE\\t80\\t2f746d702f61\\tloc/dup\\tFULL\\n' >> "$out"
    printf 'b_setid\\troot_b\\tHOST\\tSETID_REGULAR_FILE\\t80\\t2f7573722f62696e2f62\\tloc/b_setid\\tFULL\\n' >> "$out"
}}
write_candidates "$IR_ROOT/input.tsv"
{{ head -n 1 "$IR_ROOT/input.tsv"; tail -n +2 "$IR_ROOT/input.tsv" | sort -r; }} > "$IR_ROOT/input_reversed.tsv"
ir_build_file_preservation_plan "$IR_ROOT/input.tsv" "$IR_ROOT/plan.tsv"
ir_build_file_preservation_plan "$IR_ROOT/input_reversed.tsv" "$IR_ROOT/plan_reversed.tsv"
cmp "$IR_ROOT/plan.tsv" "$IR_ROOT/plan_reversed.tsv"
awk -F '\\t' 'NR > 1 {{print $2 ":" $3 ":" $6 ":" $10}}' "$IR_ROOT/plan.tsv" > "$IR_ROOT/order.raw"
cat > "$IR_ROOT/expected.raw" <<'EOF'
a_tmp1:root_a:10:1
b_tmp1:root_b:10:1
a_tmp2:root_a:10:2
a_setid:root_a:80:1
b_setid:root_b:80:1
EOF
cmp "$IR_ROOT/order.raw" "$IR_ROOT/expected.raw"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=10,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
