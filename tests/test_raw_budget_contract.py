from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell and filesystem probes")
class RawBudgetContractTests(unittest.TestCase):
    def _run(self, script: str, timeout: float = 10.0) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/bin/sh", "-c", script],
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
        )

    def test_remaining_budget_uses_raw_and_free_limits_independently(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT"
RAW_BUDGET_BYTES=10000
FINALIZE_RESERVE_BYTES=1000
ir_package_bytes() {{ printf '7000\\n'; }}
ir_filesystem_available_bytes() {{ printf '6000\\n'; }}
ir_remaining_evidence_budget > "{temp}/remaining"
[ "$(cat "{temp}/remaining")" = 3000 ]
[ "$IR_EVIDENCE_BUDGET_STATE" = AVAILABLE_RAW_LIMITING ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_bounded_runner_and_direct_copy_stop_before_raw_budget(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/raw_budget"
mkdir -p "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
RAW_BUDGET_BYTES=131072
FINALIZE_RESERVE_BYTES=4096
ACTION_TIMEOUT_SEC=5
IR_EVIDENCE_BUDGET_ENFORCED=1
dd if=/dev/zero of="$IR_ROOT/already.raw" bs=4096 count=3 2>/dev/null
if ir_run_bounded_command 3 1048576 "$IR_ROOT/command.raw" "$IR_ROOT/command.stderr.raw" \\
    sh -c 'dd if=/dev/zero bs=1048576 count=1 2>/dev/null'; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 125 ]
package_bytes=$(ir_package_bytes)
[ "$package_bytes" -le "$RAW_BUDGET_BYTES" ]
dd if=/dev/zero of="$IR_ROOT/source.raw" bs=1048576 count=1 2>/dev/null
if ir_copy_raw "$IR_ROOT/source.raw" "$IR_ROOT/copied.raw" 1048576; then
    copy_rc=0
else
    copy_rc=$?
fi
[ "$copy_rc" -ne 0 ]
if [ -e "$IR_ROOT/copied.raw" ]; then
    copied_bytes=$(ir_file_bytes "$IR_ROOT/copied.raw")
    [ "$copied_bytes" -le "$RAW_BUDGET_BYTES" ]
fi
'''
            result = self._run(script, timeout=15.0)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)


if __name__ == "__main__":
    unittest.main()
