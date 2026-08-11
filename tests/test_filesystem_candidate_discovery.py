from __future__ import annotations

import os
import hashlib
import json
import shlex
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class FilesystemCandidateDiscoveryTests(unittest.TestCase):
    def _write_prior_package(self, root: Path) -> Path:
        package = root / "renamed evidence"
        for relative in (
            "00_case",
            "99_diagnostics",
            "analyzer_requirements",
            "03_samples/sha256",
        ):
            (package / relative).mkdir(parents=True, exist_ok=True)
        (package / "README.txt").write_text("Linux IR evidence package\n", encoding="ascii")
        schema = {"schema_id": "linux-ir-evidence", "release_id": "linux-ir-test", "schema_version": "15.3"}
        for relative in (
            "00_case/schema_manifest.json",
            "00_case/evidence_integrity_state.json",
            "analyzer_requirements/required_release.json",
        ):
            (package / relative).write_text(json.dumps(schema, indent=2) + "\n", encoding="ascii")
        (package / "99_diagnostics/self_image.tsv").write_text(
            "state\tPINNED\n"
            "destination_ref\t99_diagnostics/collector_self_pinned.sh\n",
            encoding="ascii",
        )
        pinned = package / "99_diagnostics/collector_self_pinned.sh"
        pinned.write_bytes(b"#!/bin/sh\nexit 0\n")
        sample = package / "03_samples/sha256/prior.bin"
        sample.write_bytes(b"\x7fELFprior-sample\n")
        package.chmod(0o700)
        pinned.chmod(0o700)
        sample.chmod(0o700)
        pinned_hash = hashlib.sha256(pinned.read_bytes()).hexdigest()
        (package / "00_case/collector_identity.tsv").write_text(
            "collector_pid\tcollector_ppid\tcollector_path_hex\tcollector_sha256\n"
            f"1\t0\t00\t{pinned_hash}\n",
            encoding="ascii",
        )
        entries = []
        for path in sorted(item for item in package.rglob("*") if item.is_file()):
            relative = "./" + path.relative_to(package).as_posix()
            entries.append(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {relative}\n")
        (package / "SHA256SUMS").write_text("".join(entries), encoding="ascii")
        return package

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

    def test_root_path_join_never_creates_double_slash_collector_paths(self) -> None:
        script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
[ "$(ir_path_join / var/tmp)" = /var/tmp ]
[ "$(ir_path_join / tmp)" = /tmp ]
[ "$(ir_path_join /var/tmp/ evidence)" = /var/tmp/evidence ]
[ "$(ir_path_join relative/output child)" = relative/output/child ]
'''
        result = subprocess.run(
            ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=5, check=False
        )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_output_directory_resolution_is_independent_of_working_directory_and_readlink(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp)
            output = base / "parent" / "output dir"
            output.mkdir(parents=True)
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
cd "{base / 'parent'}"
readlink() {{ return 1; }}
resolved=$(ir_existing_absolute_path './output dir')
[ "$resolved" = "{output}" ]
[ "$(ir_path_join "$resolved" child)" = "{output}/child" ]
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

    def test_manifest_verified_prior_package_is_suppressed_but_extra_package_is_scanned(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp)
            transient = base / "transient"
            transient.mkdir()
            package = self._write_prior_package(transient)
            fake = transient / "fake evidence"
            shutil.copytree(package, fake)
            (fake / "extra.bin").write_bytes(b"extra\n")
            real = transient / "real.sh"
            real.write_bytes(b"#!/bin/sh\nexit 0\n")
            real.chmod(0o700)
            ir_root = base / "case"
            script = f'''\
set -eu
. {shlex.quote(str(ROOT / "collector/core/common.sh"))}
. {shlex.quote(str(ROOT / "collector/core/budget.sh"))}
. {shlex.quote(str(ROOT / "collector/modules/filesystem.sh"))}
IR_ROOT={shlex.quote(str(ir_root))}
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/filesystem/candidate_locators" "$IR_ROOT/99_diagnostics"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_FS_CANDIDATE_TIMEOUT=10
IR_FS_CANDIDATE_BYTES=10485760
IR_FS_CANDIDATE_COUNT_PER_ROOT=64
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
_ir_fs_candidate_helper="$IR_ROOT/99_diagnostics/filesystem_candidate_helper.sh"
ir_write_filesystem_candidate_helper "$_ir_fs_candidate_helper"
_ir_fs_candidate_index="$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
printf 'candidate_id\troot_id\towner_id\treason\tpriority\tpath_hex\tlocator_raw_ref\trequested_level\n' > "$_ir_fs_candidate_index"
ir_filesystem_discover_candidates fs_prior TRANSIENT {shlex.quote(str(transient))}
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=30, check=False
            )
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            locators = [path.read_text(encoding="utf-8") for path in (ir_root / "01_raw/filesystem/candidate_locators").glob("*.path.raw")]
            self.assertIn(str(real), locators)
            self.assertNotIn(str(package / "03_samples/sha256/prior.bin"), locators)
            state = (ir_root / "99_diagnostics/fs_prior_candidate_state.raw").read_text(encoding="ascii").split()
            self.assertGreater(int(state[2]), 0)
            roots = (ir_root / "99_diagnostics/prior_evidence_roots.tsv").read_text(encoding="utf-8")
            self.assertIn("\tVERIFIED\t", roots)

            script_fake = script.replace("fs_prior", "fs_fake").replace(
                shlex.quote(str(transient)), shlex.quote(str(transient))
            )
            result = subprocess.run(
                ["/bin/sh", "-c", script_fake], text=True, capture_output=True, timeout=30, check=False
            )
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            locators = [path.read_text(encoding="utf-8") for path in (ir_root / "01_raw/filesystem/candidate_locators").glob("*.path.raw")]
            self.assertIn(str(fake / "03_samples/sha256/prior.bin"), locators)
            roots = (ir_root / "99_diagnostics/prior_evidence_roots.tsv").read_text(encoding="utf-8")
            self.assertIn("\tREJECTED\t", roots)

    def test_verified_package_identity_change_fails_open_and_ledger_rows_are_well_formed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp)
            transient = base / "transient"
            transient.mkdir()
            package_one = self._write_prior_package(transient)
            package_two = transient / "second evidence"
            shutil.copytree(package_one, package_two)
            sample_one = package_one / "03_samples/sha256/prior.bin"
            sample_two = package_two / "03_samples/sha256/prior.bin"
            ir_root = base / "case"
            script = f'''
set -eu
. {shlex.quote(str(ROOT / "collector/core/common.sh"))}
. {shlex.quote(str(ROOT / "collector/core/budget.sh"))}
. {shlex.quote(str(ROOT / "collector/modules/filesystem.sh"))}
IR_ROOT={shlex.quote(str(ir_root))}
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/filesystem/candidate_locators" "$IR_ROOT/99_diagnostics"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_FS_CANDIDATE_TIMEOUT=10
IR_FS_CANDIDATE_BYTES=10485760
IR_FS_CANDIDATE_COUNT_PER_ROOT=64
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
_ir_fs_candidate_helper="$IR_ROOT/99_diagnostics/filesystem_candidate_helper.sh"
ir_write_filesystem_candidate_helper "$_ir_fs_candidate_helper"
_ir_fs_candidate_index="$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
printf 'candidate_id\troot_id\towner_id\treason\tpriority\tpath_hex\tlocator_raw_ref\trequested_level\n' > "$_ir_fs_candidate_index"
mkdir -p "$IR_ROOT/01_raw/filesystem/prior_evidence_locators"
printf '0\n' > "$IR_ROOT/99_diagnostics/prior_evidence_state.raw"
printf 'container_id\tmount_root_id\troot_path_hex\tlocator_raw_ref\tstatus\treason\trelease_id\tschema_version\tcollector_sha256\troot_identity\n' > "$IR_ROOT/99_diagnostics/prior_evidence_roots.tsv"
ir_write_filesystem_candidate_helper "$_ir_fs_candidate_helper"
"$_ir_fs_candidate_helper" fs_prior TRANSIENT_CONTENT_PROBE 20 FULL "$IR_ROOT/01_raw/filesystem/candidate_locators" "$_ir_fs_candidate_index" "$IR_ROOT/state.raw" 64 "$IR_ROOT/99_diagnostics/prior_evidence_roots.tsv" "$IR_ROOT/01_raw/filesystem/prior_evidence_locators" "$IR_ROOT/99_diagnostics/prior_evidence_state.raw" "$IR_ROOT/runtime" "{shlex.quote(str(transient))}" "$IR_ROOT" {shlex.quote(str(sample_one))}
printf 'changed\n' > {shlex.quote(str(package_one / 'changed.bin'))}
"$_ir_fs_candidate_helper" fs_prior TRANSIENT_CONTENT_PROBE 20 FULL "$IR_ROOT/01_raw/filesystem/candidate_locators" "$_ir_fs_candidate_index" "$IR_ROOT/state.raw" 64 "$IR_ROOT/99_diagnostics/prior_evidence_roots.tsv" "$IR_ROOT/01_raw/filesystem/prior_evidence_locators" "$IR_ROOT/99_diagnostics/prior_evidence_state.raw" "$IR_ROOT/runtime" "{shlex.quote(str(transient))}" "$IR_ROOT" {shlex.quote(str(sample_two))}
"$_ir_fs_candidate_helper" fs_prior TRANSIENT_CONTENT_PROBE 20 FULL "$IR_ROOT/01_raw/filesystem/candidate_locators" "$_ir_fs_candidate_index" "$IR_ROOT/state.raw" 64 "$IR_ROOT/99_diagnostics/prior_evidence_roots.tsv" "$IR_ROOT/01_raw/filesystem/prior_evidence_locators" "$IR_ROOT/99_diagnostics/prior_evidence_state.raw" "$IR_ROOT/runtime" "{shlex.quote(str(transient))}" "$IR_ROOT" {shlex.quote(str(sample_one))}
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=30, check=False
            )
            self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
            locators = [path.read_text(encoding="utf-8") for path in (ir_root / "01_raw/filesystem/candidate_locators").glob("*.path.raw")]
            self.assertIn(str(sample_one), locators)
            roots = (ir_root / "99_diagnostics/prior_evidence_roots.tsv").read_text(encoding="utf-8").splitlines()
            self.assertGreaterEqual(len(roots), 3)
            self.assertTrue(all(len(line.split("\t")) == 10 for line in roots[1:]))


if __name__ == "__main__":
    unittest.main()
