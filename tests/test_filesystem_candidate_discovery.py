from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class FilesystemCandidateDiscoveryTests(unittest.TestCase):
    def test_mount_roles_cover_root_transient_and_virtual_filesystems(self) -> None:
        script = f'''\
set -eu
. "{ROOT / "collector/modules/filesystem.sh"}"
[ "$(ir_mount_classify ext4 / /dev/root)" = SYSTEM ]
[ "$(ir_mount_classify tmpfs /tmp tmpfs)" = TRANSIENT ]
[ "$(ir_mount_classify selinuxfs /sys/fs/selinux selinuxfs)" = VIRTUAL ]
'''
        result = subprocess.run(
            ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=5, check=False
        )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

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

    def test_transient_discovery_excludes_collector_images_and_probes_non_executable_content(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/filesystem.sh"}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
transient="{temp}/transient"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/filesystem/candidate_locators" \
    "$IR_ROOT/99_diagnostics" "$transient"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
printf '#!/bin/sh\nexit 0\n' > "$transient/pinned-collector.sh"
printf '#!/bin/sh\nexit 0\n' > "$transient/source-collector.sh"
printf '\177ELFfixture' > "$transient/nonexec-elf.bin"
printf '#!/bin/sh\nprintf fixture\n' > "$transient/nonexec-script.sh"
printf 'ordinary data\n' > "$transient/plain.dat"
printf '#!/bin/sh\nprintf executable\n' > "$transient/executable.sh"
chmod 600 "$transient/pinned-collector.sh" "$transient/nonexec-elf.bin" \
    "$transient/nonexec-script.sh" "$transient/plain.dat"
chmod 700 "$transient/source-collector.sh" "$transient/executable.sh"
IR_SELF_PATH="$transient/pinned-collector.sh"
IR_COLLECTOR_SOURCE_PATH="$transient/source-collector.sh"
export IR_SELF_PATH IR_COLLECTOR_SOURCE_PATH
IR_FS_CANDIDATE_TIMEOUT=10
IR_FS_CANDIDATE_BYTES=1048576
IR_FS_CANDIDATE_COUNT_PER_ROOT=64
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
_ir_fs_candidate_helper="$IR_ROOT/99_diagnostics/filesystem_candidate_helper.sh"
ir_write_filesystem_candidate_helper "$_ir_fs_candidate_helper"
_ir_fs_candidate_index="$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
printf 'candidate_id\troot_id\towner_id\treason\tpriority\tpath_hex\tlocator_raw_ref\trequested_level\n' \
    > "$_ir_fs_candidate_index"
ir_filesystem_discover_candidates fs_transient TRANSIENT "$transient"
[ "$IR_FS_CANDIDATE_STATUS" = SUCCESS ]
awk -F '\t' '$4 == "EXECUTABLE_IN_TRANSIENT_STORAGE" {{found=1}} END {{exit !found}}' "$_ir_fs_candidate_index"
awk -F '\t' '$4 == "ELF_IN_TRANSIENT_STORAGE" {{found=1}} END {{exit !found}}' "$_ir_fs_candidate_index"
awk -F '\t' '$4 == "SCRIPT_IN_TRANSIENT_STORAGE" {{found=1}} END {{exit !found}}' "$_ir_fs_candidate_index"
seen_executable=0
seen_elf=0
seen_script=0
for locator in "$IR_ROOT/01_raw/filesystem/candidate_locators/"*.path.raw
do
    path=$(cat "$locator")
    case $path in
        "$transient/executable.sh") seen_executable=1 ;;
        "$transient/nonexec-elf.bin") seen_elf=1 ;;
        "$transient/nonexec-script.sh") seen_script=1 ;;
        "$transient/pinned-collector.sh"|"$transient/source-collector.sh"|"$transient/plain.dat")
            printf 'unexpected candidate: %s\n' "$path" >&2
            exit 1
            ;;
    esac
done
[ "$seen_executable" -eq 1 ]
[ "$seen_elf" -eq 1 ]
[ "$seen_script" -eq 1 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=15, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
