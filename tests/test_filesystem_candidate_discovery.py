from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class FilesystemCandidateDiscoveryTests(unittest.TestCase):
    def test_collector_output_tree_is_not_discovered_as_a_candidate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/filesystem.sh"}"
IR_ROOT="{temp}/root/var/tmp/ir"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/filesystem/candidate_locators" "$IR_ROOT/99_diagnostics"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
root="{temp}/root"
mkdir -p "$root/tmp" "$root/var/tmp" "$root/dev/shm" "$root/home" "$root/var/lib" "$root/var/cache" "$root/run" "$root/proc" "$root/sys" "$root/dev"
printf '#!/bin/sh\\n' > "$root/tmp/victim.sh"
chmod 700 "$root/tmp/victim.sh"
IR_FS_CANDIDATE_TIMEOUT=10
IR_FS_CANDIDATE_BYTES=1048576
IR_FS_CANDIDATE_COUNT_PER_ROOT=64
PROFILE=standard
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
_ir_fs_candidate_helper="$IR_ROOT/99_diagnostics/filesystem_candidate_helper.sh"
ir_write_filesystem_candidate_helper "$_ir_fs_candidate_helper"
_ir_fs_candidate_index="$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
printf 'candidate_id\\troot_id\\towner_id\\treason\\tpriority\\tpath_hex\\tlocator_raw_ref\\trequested_level\\n' > "$_ir_fs_candidate_index"
ir_filesystem_discover_candidates fs_test SYSTEM "$root"
grep -q 'victim.sh' "$IR_ROOT/01_raw/filesystem/candidate_locators/"*.path.raw
! grep -R -q 'filesystem_candidate_helper.sh' "$IR_ROOT/01_raw/filesystem/file_candidates.tsv" "$IR_ROOT/01_raw/filesystem/candidate_locators" 2>/dev/null
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=15, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
