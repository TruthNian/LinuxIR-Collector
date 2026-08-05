from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class LogSelectionTests(unittest.TestCase):
    def test_rotated_user_journal_is_not_treated_as_active(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/modules/logs.sh"}"
ir_logs_active_source /var/log/journal/boot/user-1000.journal
! ir_logs_active_source /var/log/journal/boot/user-1000@old-0000000000000001-0000000000000002.journal
ir_logs_active_source /var/log/journal/boot/system.journal
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=5, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
