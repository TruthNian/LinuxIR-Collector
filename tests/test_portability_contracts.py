from __future__ import annotations

import os
import hashlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "analyzer"))

from irv15.archive import parse_gnu_sha256sums  # noqa: E402


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class PortabilityContractTests(unittest.TestCase):
    def _run(
        self,
        script: str,
        *,
        env: dict[str, str] | None = None,
        timeout: float = 20,
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/bin/sh", "-c", script],
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
            env=env,
        )

    def test_archive_falls_back_when_tar_has_no_gzip_flag(self) -> None:
        real_tar = shutil.which("tar")
        real_gzip = shutil.which("gzip")
        if not real_tar or not real_gzip:
            self.skipTest("real tar and gzip are required to validate the fallback archive")
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_tar = fake_bin / "tar"
            fake_tar.write_text(
                "#!/bin/sh\n"
                "case ${1-} in\n"
                "  *z*) printf 'tar: gzip flag unsupported\\n' >&2; exit 64 ;;\n"
                "esac\n"
                f'exec "{real_tar}" "$@"\n',
                encoding="ascii",
            )
            fake_tar.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
IR_CURRENT_ACTION_DIR="{temp}/action"
mkdir -p "$IR_CURRENT_ACTION_DIR" "{temp}/package/input"
printf 'archive fallback fixture\n' > "{temp}/package/input/payload.raw"
if ir_archive_direct_create "{temp}/package" input "{temp}/direct.tar.gz" "{temp}/direct.stderr"; then
    printf 'direct archive unexpectedly succeeded\n' >&2
    exit 1
fi
ir_archive_pipeline_create "{temp}/package" input "{temp}/pipeline.tar.gz" "{temp}/pipeline"
gzip -dc "{temp}/pipeline.tar.gz" | "{real_tar}" -tf - | grep -qx 'input/payload.raw'
[ "$(ir_probe_archive_backend)" = PIPELINE_TAR_GZIP ]
'''
            result = self._run(script, env=env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_archive_creation_does_not_mutate_the_sealed_directory(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
IR_ROOT="{temp}/sealed_case"
IR_OUTPUT_PARENT="{temp}"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/99_diagnostics"
printf 'payload\n' > "$IR_ROOT/evidence.raw"
printf '{{}}\n' > "$IR_ROOT/00_case/evidence_integrity_state.json"
printf 'capability\tstate\tsource\narchive_gzip\tDIRECT_TAR_GZIP\tTEST\n' \
    > "$IR_ROOT/00_case/capability_matrix.tsv"
(
    cd "$IR_ROOT"
    find . -type f -exec sha256sum -- '{{}}' \\; | sort
) > "{temp}/before.raw"
IR_RELEASE_ID=linux-ir-test
IR_SCHEMA_VERSION=15.3
COLLECTION_ID=test_collection
IR_FINAL_EXIT_CODE=0
DISPOSITION=READY
ACQUISITION_STATE=COMPLETE
SAMPLE_STATE=COMPLETE
ir_create_archive_and_receipt
(
    cd "$IR_ROOT"
    find . -type f -exec sha256sum -- '{{}}' \\; | sort
) > "{temp}/after.raw"
cmp "{temp}/before.raw" "{temp}/after.raw"
tar -tzf "$IR_ARCHIVE_PATH" | grep -q '/evidence.raw$'
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_manifest_uses_functional_openssl_fallback_and_gnu_escaping(self) -> None:
        if not shutil.which("openssl"):
            self.skipTest("openssl is required for the fallback fixture")
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            package = temp / "case"
            (package / "00_case").mkdir(parents=True)
            payloads = {
                "00_case/evidence_integrity_state.json": b"{}\n",
                "normal.bin": b"normal\n",
                "back\\slash.bin": b"backslash\n",
                "line\nbreak.bin": b"newline\n",
            }
            for relative, payload in payloads.items():
                target = package / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(payload)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_sha = fake_bin / "sha256sum"
            fake_sha.write_text("#!/bin/sh\nexit 127\n", encoding="ascii")
            fake_sha.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
IR_ROOT="{package}"
IR_OUTPUT_PARENT="{temp}"
IR_PACKAGE_MUTABLE=1
MANIFEST_TIMEOUT_SEC=20
MAX_MANIFEST_BYTES=1048576
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 30 ))
ir_generate_manifest
[ "$IR_PACKAGE_MUTABLE" -eq 0 ]
'''
            result = self._run(script, env=env)
            records = parse_gnu_sha256sums((package / "SHA256SUMS").read_bytes()) \
                if (package / "SHA256SUMS").exists() else []
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
        observed = {name: digest for digest, name in records}
        self.assertEqual(set(observed), set(payloads))
        for name, payload in payloads.items():
            self.assertEqual(observed[name], hashlib.sha256(payload).hexdigest())

    def test_common_hash_helpers_accept_hash_utility_filename_escaping(self) -> None:
        if not shutil.which("openssl"):
            self.skipTest("openssl is required for the fallback fixture")
        payload = b"odd-name-payload\n"
        expected = hashlib.sha256(payload).hexdigest()
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "back\\slash\nfile.bin"
            source.write_bytes(payload)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_sha = fake_bin / "sha256sum"
            fake_sha.write_text("#!/bin/sh\nexit 127\n", encoding="ascii")
            fake_sha.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/99_diagnostics"
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 20 ))
[ "$(ir_hash_file "{source}")" = "{expected}" ]
[ "$(ir_hash_file_bounded "{source}" 10)" = "{expected}" ]
'''
            result = self._run(script, env=env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_manifest_byte_boundary_fails_without_sealing_or_deleting_evidence(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            package = temp / "case"
            (package / "00_case").mkdir(parents=True)
            evidence = package / "evidence.raw"
            evidence.write_text("evidence\n", encoding="ascii")
            (package / "00_case/evidence_integrity_state.json").write_text("{}\n", encoding="ascii")
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
IR_ROOT="{package}"
IR_OUTPUT_PARENT="{temp}"
IR_PACKAGE_MUTABLE=1
MANIFEST_TIMEOUT_SEC=10
MAX_MANIFEST_BYTES=1
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 20 ))
if ir_generate_manifest; then rc=0; else rc=$?; fi
[ "$rc" -ne 0 ]
[ "$IR_PACKAGE_MUTABLE" -eq 1 ]
[ -f "$IR_ROOT/evidence.raw" ]
[ ! -e "$IR_ROOT/SHA256SUMS" ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_archive_timeout_and_output_limit_fail_without_deleting_directory(self) -> None:
        real_sleep = shutil.which("sleep")
        if not real_sleep:
            self.skipTest("sleep is required")
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            package = temp / "package"
            (package / "input").mkdir(parents=True)
            (package / "input/evidence.raw").write_text("evidence\n", encoding="ascii")
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_tar = fake_bin / "tar"
            fake_tar.write_text("#!/bin/sh\nsleep 5\n", encoding="ascii")
            fake_tar.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
if ir_archive_direct_create "{package}" input "{temp}/out.tar.gz" \
    "{temp}/archive.stderr" 1 4096; then rc=0; else rc=$?; fi
[ "$rc" -eq 124 ]
[ -f "{package}/input/evidence.raw" ]
[ ! -e "{temp}/out.tar.gz" ]
'''
            result = self._run(script, env=env, timeout=6)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_pipeline_gzip_failure_and_atomic_publish_failure_are_nonzero(self) -> None:
        real_tar = shutil.which("tar")
        real_gzip = shutil.which("gzip")
        if not real_tar or not real_gzip:
            self.skipTest("tar and gzip are required")
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            package = temp / "package"
            (package / "input").mkdir(parents=True)
            evidence = package / "input/evidence.raw"
            evidence.write_text("evidence\n", encoding="ascii")
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_gzip = fake_bin / "gzip"
            fake_gzip.write_text("#!/bin/sh\nexit 73\n", encoding="ascii")
            fake_gzip.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            gzip_script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 20 ))
if ir_archive_pipeline_create "{package}" input "{temp}/gzip-fail.tar.gz" \
    "{temp}/gzip-fail" 10 16777216; then rc=0; else rc=$?; fi
[ "$rc" -ne 0 ]
[ -f "{evidence}" ]
[ ! -e "{temp}/gzip-fail.tar.gz" ]
'''
            gzip_result = self._run(gzip_script, env=env)

            fake_gzip.unlink()
            fake_mv = fake_bin / "mv"
            fake_mv.write_text("#!/bin/sh\nexit 74\n", encoding="ascii")
            fake_mv.chmod(0o755)
            publish_script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 20 ))
if ir_archive_direct_create "{package}" input "{temp}/publish-fail.tar.gz" \
    "{temp}/publish-fail.stderr" 10 16777216; then rc=0; else rc=$?; fi
[ "$rc" -ne 0 ]
[ -f "{evidence}" ]
[ ! -e "{temp}/publish-fail.tar.gz" ]
'''
            publish_result = self._run(publish_script, env=env)
        self.assertEqual(gzip_result.returncode, 0, gzip_result.stderr + "\n" + gzip_result.stdout)
        self.assertEqual(publish_result.returncode, 0, publish_result.stderr + "\n" + publish_result.stdout)

    def test_archive_space_preflight_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            package = temp / "package"
            package.mkdir()
            (package / "evidence.raw").write_text("evidence\n", encoding="ascii")
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_df = fake_bin / "df"
            fake_df.write_text(
                "#!/bin/sh\n"
                "printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\\n'\n"
                "printf '/dev/test 100 99 1 99%% /tmp\\n'\n",
                encoding="ascii",
            )
            fake_df.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/finalize.sh'}"
MAX_ARCHIVE_BYTES=16777216
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 20 ))
if ir_archive_effective_limit "{temp}" package "{temp}/space" >/dev/null; then rc=0; else rc=$?; fi
[ "$rc" -eq 28 ]
[ -f "{package}/evidence.raw" ]
'''
            result = self._run(script, env=env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_tool_inventory_deduplicates_alias_identity_without_hashing(self) -> None:
        real_sh = shutil.which("sh")
        if not real_sh:
            self.skipTest("sh is required")
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            (fake_bin / "alias-one").symlink_to(real_sh)
            (fake_bin / "alias-two").symlink_to(real_sh)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/modules/precheck.sh'}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case"
printf 'tool\tstate\tpath_hex\tobject_id\tidentity_provider\tidentity_strength\n' \
    > "$IR_ROOT/00_case/tool_inventory.tsv"
printf 'object_id\tidentity_provider\tidentity_strength\tidentity_record\tcanonical_path_hex\n' \
    > "$IR_ROOT/00_case/tool_objects.tsv"
IR_TOOL_OBJECT_SEQ=0
sha256sum() {{ printf 'tool hash must not run\n' >&2; return 99; }}
ir_capture_tool_record alias-one
ir_capture_tool_record alias-two
[ "$(awk 'END {{print NR-1}}' "$IR_ROOT/00_case/tool_objects.tsv")" -eq 1 ]
[ "$(awk -F '\t' 'NR == 2 {{print $4}}' "$IR_ROOT/00_case/tool_inventory.tsv")" = \
  "$(awk -F '\t' 'NR == 3 {{print $4}}' "$IR_ROOT/00_case/tool_inventory.tsv")" ]
'''
            result = self._run(script, env=env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_portable_metadata_fallback_retains_weak_metadata_not_only_paths(self) -> None:
        real_find = shutil.which("find")
        if not real_find:
            self.skipTest("find is required")
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_find = fake_bin / "find"
            fake_find.write_text(
                "#!/bin/sh\n"
                "for arg do [ \"$arg\" != -printf ] || exit 64; done\n"
                f'exec "{real_find}" "$@"\n',
                encoding="ascii",
            )
            fake_find.chmod(0o755)
            scan_root = temp / "scan root"
            scan_root.mkdir()
            target = scan_root / "file with spaces.conf"
            target.write_text("fixture\n", encoding="ascii")
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_ACTION_OUTPUT_COUNT=0
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
out="$IR_ROOT/metadata.nul"
ir_capture_find_metadata "{scan_root}" "$out" 10 1048576 2
[ "$(cat "$out.mode.raw")" = TARGETED_PORTABLE_METADATA_V1_DEPTH_2 ]
'''
            result = self._run(script, env=env)
            payload = (temp / "case/metadata.nul").read_bytes() if (temp / "case/metadata.nul").exists() else b""
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
        self.assertIn(b"LS_LNDI\x00WEAK\x00", payload)
        self.assertIn(str(target).encode() + b"\x00", payload)

    def test_metadata_capture_propagates_bounded_output_status(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            scan_root = temp / "scan"
            scan_root.mkdir()
            for index in range(400):
                (scan_root / f"metadata-fixture-{index:03d}.raw").write_text(
                    "fixture\n", encoding="ascii"
                )
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_ACTION_OUTPUT_COUNT=0
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
out="$IR_ROOT/metadata.nul"
metadata_rc=0
if ir_capture_find_metadata "{scan_root}" "$out" 10 8192 2; then
    :
else
    metadata_rc=$?
fi
[ "$metadata_rc" -eq 125 ]
[ "$(wc -c < "$out")" -le 8192 ]
[ "$(cat "$out.mode.raw")" = TARGETED_FULL_METADATA_DEPTH_2 ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_log_capture_uses_weak_identity_and_exact_head_tail_without_stat(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            fake_stat = fake_bin / "stat"
            fake_stat.write_text("#!/bin/sh\nexit 127\n", encoding="ascii")
            fake_stat.chmod(0o755)
            source = temp / "messages"
            payload = bytes(range(101))
            source.write_bytes(payload)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/logs.sh'}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_ROOT/01_raw/logs" "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_ACTION_OUTPUT_COUNT=0
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
SENSITIVE=full
dest="$IR_ROOT/01_raw/logs/test.raw"
ir_logs_capture_file "{source}" "$dest" 17 10
[ "$IR_LOG_CAPTURE_STATUS" = BOUNDED_BYTES ]
[ "$IR_LOG_CAPTURE_REPRESENTATION" = HEAD_TAIL ]
case $IR_LOG_CAPTURE_IDENTITY in *:WEAK:NONE) ;; *) exit 1 ;; esac
[ $(( $(wc -c < "$dest.prefix.raw") + $(wc -c < "$dest.tail.raw") )) -eq 17 ]
[ ! -e "$dest.prefix.stderr.raw" ]
[ ! -e "$dest.tail.stderr.raw" ]
'''
            result = self._run(script, env=env)
            prefix = (temp / "case/01_raw/logs/test.raw.prefix.raw").read_bytes() if (temp / "case/01_raw/logs/test.raw.prefix.raw").exists() else b""
            tail = (temp / "case/01_raw/logs/test.raw.tail.raw").read_bytes() if (temp / "case/01_raw/logs/test.raw.tail.raw").exists() else b""
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
        self.assertEqual(prefix + tail, payload[:8] + payload[-9:])

    def test_accounts_parse_tab_uid_capture_ash_history_and_scope_service_homes(self) -> None:
        source = (ROOT / "collector/modules/accounts.sh").read_text(encoding="utf-8")
        replacements = {
            "for _ir_status_file in /proc/[0-9]*/status":
                'for _ir_status_file in "$IR_TEST_PROC"/[0-9]*/status',
            "printf 'root:x:0:0:root:/root:/bin/sh\\n' > \"$_ir_home_input\"":
                "printf 'root:x:0:0:root:%s:/bin/sh\\n' \"$IR_TEST_ROOT_HOME\" > \"$_ir_home_input\"",
            '[ -r /etc/passwd ] && cat /etc/passwd >> "$_ir_home_input" 2>/dev/null || :':
                '[ -r "$IR_TEST_PASSWD" ] && cat "$IR_TEST_PASSWD" >> "$_ir_home_input" 2>/dev/null || :',
        }
        for old, new in replacements.items():
            self.assertIn(old, source, f"accounts fixture hook no longer matches: {old}")
            source = source.replace(old, new, 1)

        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            module = temp / "accounts-fixture.sh"
            module.write_text(source, encoding="utf-8")
            fake_proc = temp / "proc"
            status_dir = fake_proc / "4242"
            status_dir.mkdir(parents=True)
            (status_dir / "status").write_text(
                "Name:\tfixture\nUid:\t123\t123\t123\t123\nGid:\t123\t123\t123\t123\n",
                encoding="ascii",
            )
            pseudo_status_dir = fake_proc / "4343"
            pseudo_status_dir.mkdir(parents=True)
            (pseudo_status_dir / "status").write_text(
                "Name:\tpseudo\nUid:\t125\t125\t125\t125\nGid:\t125\t125\t125\t125\n",
                encoding="ascii",
            )
            root_home = temp / "root-home"
            active_home = temp / "service-active"
            inactive_home = temp / "service-inactive"
            for home in (root_home, active_home, inactive_home):
                home.mkdir()
            (active_home / ".ash_history").write_text("ash-active\n", encoding="ascii")
            (inactive_home / ".ash_history").write_text("ash-inactive\n", encoding="ascii")
            passwd = temp / "passwd"
            passwd.write_text(
                f"active:x:123:123:active service:{active_home}:/sbin/nologin\n"
                f"inactive:x:124:124:inactive service:{inactive_home}:/sbin/nologin\n"
                "pseudo:x:125:125:pseudo service:/proc:/sbin/nologin\n",
                encoding="ascii",
            )
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{module}"
IR_ROOT="{temp}/case"
IR_TEST_PROC="{fake_proc}"
IR_TEST_PASSWD="{passwd}"
IR_TEST_ROOT_HOME="{root_home}"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/99_diagnostics" \
    "$IR_ROOT/restricted/accounts" "$IR_ROOT/01_raw/filesystem"
SENSITIVE=full
MAX_CONFIG_FILE_BYTES=1048576
HOME_ROOT_TIMEOUT_SEC=10
MAX_HOME_METADATA_BYTES=1048576
MAX_PERSISTENCE_TREE_BYTES=1048576
IR_CAPTURE_LOG="$IR_ROOT/99_diagnostics/capture_sources.raw"
: > "$IR_CAPTURE_LOG"
ir_record_output() {{ :; }}
ir_now_epoch() {{ printf '1\n'; }}
ir_set_action_status() {{ IR_ACTION_STATUS=$1; IR_ACTION_DETAIL=$2; }}
ir_capture_source_classify() {{
    case $1 in
        /proc) IR_CAPTURE_CLASSIFY_CLASS=DYNAMIC_PSEUDO ;;
        *) IR_CAPTURE_CLASSIFY_CLASS=STRICT_REGULAR ;;
    esac
}}
ir_capture_bounded_file() {{
    src=$1
    dst=$2
    printf '%s\n' "$src" >> "$IR_CAPTURE_LOG"
    [ -r "$src" ] || return 4
    mkdir -p "$(dirname "$dst")"
    cp -- "$src" "$dst"
}}
ir_capture_find_metadata() {{
    dst=$2
    mkdir -p "$(dirname "$dst")"
    : > "$dst"
    return 0
}}
ir_capture_tree_tar() {{ return 4; }}
module_home_coverage
[ "$IR_ACTION_STATUS" = SUCCESS ]
grep -qx '123' "$IR_ROOT/99_diagnostics/active_uids.raw"
awk -F '\t' '$1 == "active" && $2 == "123" && $5 == "SELECTED_DEEP" && $6 == "ACTIVE_UID" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/99_diagnostics/home_scope_decisions.tsv"
awk -F '\t' '$1 == "inactive" && $2 == "124" && $5 == "ANCHORS_ONLY" && $6 == "INACTIVE_SERVICE_ACCOUNT" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/99_diagnostics/home_scope_decisions.tsv"
awk -F '\t' '$1 == "pseudo" && $2 == "125" && $5 == "ANCHORS_ONLY" && $6 == "ACTIVE_UID_DYNAMIC_PSEUDO_HOME" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/99_diagnostics/home_scope_decisions.tsv"
grep -Fxq "{active_home}/.ash_history" "$IR_CAPTURE_LOG"
grep -Fxq "{inactive_home}/.ash_history" "$IR_CAPTURE_LOG"
grep -R -q 'ash-active' "$IR_ROOT/restricted/accounts"
grep -R -q 'ash-inactive' "$IR_ROOT/restricted/accounts"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_public_per_root_timeout_reaches_home_and_filesystem_walks(self) -> None:
        script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/policy.sh'}"
. "{ROOT / 'collector/modules/filesystem.sh'}"
PROFILE=standard
OVERRIDE_ROOT_TIMEOUT_SEC=7
OVERRIDE_GLOBAL_TIMEOUT_SEC=''
OVERRIDE_ACTION_TIMEOUT_SEC=''
OVERRIDE_RAW_BUDGET_BYTES=''
OVERRIDE_SAMPLE_BUDGET_BYTES=''
ir_load_policy
ir_filesystem_policy
[ "$HOME_ROOT_TIMEOUT_SEC" -eq 7 ]
[ "$FILESYSTEM_ROOT_TIMEOUT_SEC" -eq 7 ]
[ "$IR_FS_SYSTEM_TIMEOUT" -eq 7 ]
[ "$IR_FS_TARGET_TIMEOUT" -eq 7 ]
'''
        result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_legacy_no_host_advisory_flag_cannot_hide_actual_state(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/status.sh'}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'action_id\tcontract_version\tphase\timpact\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\n' > "$IR_ACTION_RUNS"
printf 'core_proc_snapshot\t1\tCORE\tblocking\tSUCCESS\tOK\t0\t1\t2\n' >> "$IR_ACTION_RUNS"
printf 'core_network_proc\t1\tCORE\tblocking\tSUCCESS\tOK\t0\t1\t2\n' >> "$IR_ACTION_RUNS"
NO_HOST_ADVISORY=1
IR_ADVISORY_FAILED=0
IR_ADVISORY_PARTIAL=1
IR_PRESERVATION_REQUIRED_COUNT=0
ir_reconcile_preservation_requirements() {{ :; }}
ir_derive_package_states
[ "$HOST_ADVISORY_STATE" = PARTIAL ]
[ "$IR_FINAL_EXIT_CODE" -eq 10 ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_metadata_walk_excludes_package_and_external_recovery_tree(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
scan_root="{temp}/scan"
IR_ROOT="$scan_root/evidence-package"
IR_PROCESS_RAW_RECOVERY_ROOT="$scan_root/.linux-ir-recovery-case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/filesystem" \
    "$IR_PROCESS_RAW_RECOVERY_ROOT/processes" "$scan_root/visible"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_ACTION_OUTPUT_COUNT=0
printf 'must-not-reenter\n' > "$IR_ROOT/private-evidence.raw"
printf 'must-not-reenter\n' > "$IR_PROCESS_RAW_RECOVERY_ROOT/processes/recovery.raw"
printf 'visible\n' > "$scan_root/visible/host-file.raw"
destination="$IR_ROOT/01_raw/filesystem/root_metadata.nul"
ir_capture_find_metadata "$scan_root" "$destination" 10 1048576
tr '\\0' '\\n' < "$destination" > "$scan_root/metadata.lines"
grep -q 'host-file.raw' "$scan_root/metadata.lines"
! grep -q 'private-evidence.raw' "$scan_root/metadata.lines"
! grep -q 'recovery.raw' "$scan_root/metadata.lines"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_network_commands_fall_back_by_supported_argument_set(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            ip = fake_bin / "ip"
            ip.write_text(
                "#!/bin/sh\n"
                "case \"$*\" in\n"
                "  '-details link show') exit 64 ;;\n"
                "  'link show') printf 'link-basic\\n' ;;\n"
                "  'address show') printf 'address-basic\\n' ;;\n"
                "  'route show table all') exit 64 ;;\n"
                "  'route show') printf 'route-basic\\n' ;;\n"
                "  'rule show') exit 64 ;;\n"
                "  'rule list') printf 'rule-list\\n' ;;\n"
                "  'neigh show') printf 'neigh-show\\n' ;;\n"
                "  *) exit 65 ;;\n"
                "esac\n",
                encoding="ascii",
            )
            ip.chmod(0o755)
            ss = fake_bin / "ss"
            ss.write_text(
                "#!/bin/sh\n"
                "case \"$*\" in\n"
                "  '-H -a -n -p -e -m -i'|'-a -n -p') exit 64 ;;\n"
                "  '-a -n') printf 'ss-minimal\\n' ;;\n"
                "  *) exit 65 ;;\n"
                "esac\n",
                encoding="ascii",
            )
            ss.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/network.sh'}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_ROOT/01_raw/network" "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
ACTION_TIMEOUT_SEC=10
NETWORK_COMMAND_TIMEOUT_SEC=2
MAX_NETWORK_COMMAND_BYTES=1048576
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
module_network_host_commands
[ "$IR_ACTION_STATUS" = SUCCESS ]
[ "$IR_ACTION_DETAIL" = NETWORK_COMMAND_OUTPUT_CAPTURED_WITH_FALLBACK ]
index="$IR_ROOT/01_raw/network/command_index.tsv"
awk -F '\t' '$1 == "ip_link" && $2 == "DETAILS" && $3 == "FAILED" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ip_link" && $2 == "BASIC" && $3 == "SUCCESS" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ip_route" && $2 == "ALL_TABLES" && $3 == "FAILED" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ip_route" && $2 == "BASIC" && $3 == "SUCCESS" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ip_rule" && $2 == "SHOW" && $3 == "FAILED" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ip_rule" && $2 == "LIST" && $3 == "SUCCESS" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ss_all" && $2 == "FULL" && $3 == "FAILED" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ss_all" && $2 == "BASIC" && $3 == "FAILED" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' '$1 == "ss_all" && $2 == "MINIMAL" && $3 == "SUCCESS" {{found=1}} END {{exit !found}}' "$index"
grep -qx 'link-basic' "$IR_ROOT/01_raw/network/ip_link.raw"
grep -qx 'ss-minimal' "$IR_ROOT/01_raw/network/ss_all.raw"
'''
            result = self._run(script, env=env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_kernel_supplemental_failures_do_not_negate_complete_core(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            fake_bin = temp / "fake-bin"
            fake_bin.mkdir()
            for name in (
                "lsmod", "bpftool", "tc", "nft", "iptables", "iptables-save",
                "ip6tables", "ip6tables-save", "ipset",
            ):
                command = fake_bin / name
                command.write_text(
                    f"#!/bin/sh\nprintf '{name} unavailable\\n' >&2\nexit 77\n",
                    encoding="ascii",
                )
                command.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
            script = f'''\
set -u
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/modules/kernel.sh'}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_ROOT/01_raw/kernel" "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
ACTION_TIMEOUT_SEC=10
MAX_CONFIG_FILE_BYTES=1048576
MAX_PERSISTENCE_TREE_BYTES=1048576
IR_KERNEL_BOUNDED=0
ir_capture_bounded_file() {{
    dst=$2
    mkdir -p "$(dirname "$dst")"
    printf 'core fixture\n' > "$dst"
    return 0
}}
ir_run_bounded_command() {{
    out=$3
    err=$4
    shift 4
    "$@" > "$out" 2> "$err"
}}
module_kernel_baseline
rc=$?
[ "$rc" -eq 0 ]
[ "$IR_ACTION_STATUS" = SUCCESS ]
[ "$IR_ACTION_DETAIL" = KERNEL_CORE_CAPTURED_SUPPLEMENTAL_UNAVAILABLE ]
index="$IR_ROOT/01_raw/kernel/command_index.tsv"
[ "$(awk -F '\t' 'NR > 1 && $2 == "UNAVAILABLE" {{count++}} END {{print count+0}}' "$index")" -eq 7 ]
! awk -F '\t' 'NR > 1 && $2 != "UNAVAILABLE" {{bad=1}} END {{exit !bad}}' "$index"
'''
            result = self._run(script, env=env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
