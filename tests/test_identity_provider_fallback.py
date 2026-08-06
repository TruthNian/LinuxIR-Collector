from __future__ import annotations

import hashlib
import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MAIN_SOURCE = (ROOT / "collector/main.sh").read_text(encoding="utf-8")
PIN_START = MAIN_SOURCE.index("ir_pin_collector_self_image() {")
PIN_END = MAIN_SOURCE.index("\nir_reset_top_level_internal_state() {", PIN_START)
PIN_FUNCTION = MAIN_SOURCE[PIN_START:PIN_END]


@unittest.skipUnless(os.name == "posix", "requires Linux /proc and POSIX shell tools")
class IdentityProviderFallbackTests(unittest.TestCase):
    def _without_stat(self, temp: Path) -> dict[str, str]:
        fake_bin = temp / "fake-bin"
        fake_bin.mkdir()
        stat = fake_bin / "stat"
        stat.write_text("#!/bin/sh\nexit 127\n", encoding="ascii")
        stat.chmod(0o755)
        env = os.environ.copy()
        env["PATH"] = f"{fake_bin}:{env.get('PATH', '')}"
        return env

    def _run(self, script: str, env: dict[str, str], timeout: float = 20) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/bin/sh", "-c", script],
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
            env=env,
        )

    def test_identity_falls_back_and_self_pin_gets_content_fingerprint(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "source with spaces.bin"
            payload = b"provider-aware identity\n"
            source.write_bytes(payload)
            env = self._without_stat(temp)
            script = f'''
set -eu
. "{ROOT / 'collector/core/common.sh'}"
IR_SELF_PATH=/not-the-source
identity=$(ir_file_identity "{source}")
ir_identity_decode "$identity"
[ "$IR_IDENTITY_STRENGTH" = WEAK ]
case $IR_IDENTITY_PROVIDER in LS_LNI|WC_C) ;; *) exit 11 ;; esac
[ "$IR_IDENTITY_SIZE" -eq {len(payload)} ]
IR_SELF_PATH="{source}"
self_identity=$(ir_stat_identity "{source}")
ir_identity_decode "$self_identity"
[ "$IR_IDENTITY_STRENGTH" = CONTENT_STRONG ]
[ "$IR_IDENTITY_FINGERPRINT" = "{hashlib.sha256(payload).hexdigest()}" ]
'''
            result = self._run(script, env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_size_provider_falls_back_when_wc_exists_but_is_unusable(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "sized.bin"
            payload = b"size fallback does not trust a broken wc\n"
            source.write_bytes(payload)
            env = self._without_stat(temp)
            wc = Path(env["PATH"].split(":", 1)[0]) / "wc"
            wc.write_text("#!/bin/sh\nexit 126\n", encoding="ascii")
            wc.chmod(0o755)
            script = f'''
set -eu
. "{ROOT / 'collector/core/common.sh'}"
[ "$(ir_file_bytes "{source}")" -eq {len(payload)} ]
'''
            result = self._run(script, env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_identity_records_cksum_length_provider_when_metadata_tools_fail(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "cksum-sized.bin"
            payload = b"last-resort size provider\n"
            source.write_bytes(payload)
            env = self._without_stat(temp)
            fake_bin = Path(env["PATH"].split(":", 1)[0])
            for name in ("ls", "wc"):
                tool = fake_bin / name
                tool.write_text("#!/bin/sh\nexit 126\n", encoding="ascii")
                tool.chmod(0o755)
            script = f'''
set -eu
. "{ROOT / 'collector/core/common.sh'}"
IR_SELF_PATH=/not-the-source
identity=$(ir_file_identity "{source}")
ir_identity_decode "$identity"
[ "$IR_IDENTITY_PROVIDER" = CKSUM_LENGTH ]
[ "$IR_IDENTITY_STRENGTH" = WEAK ]
[ "$IR_IDENTITY_SIZE" -eq {len(payload)} ]
'''
            result = self._run(script, env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_collector_self_pin_succeeds_without_stat(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "collector.sh"
            source.write_text("#!/bin/sh\nprintf 'collector image\\n'\n", encoding="ascii")
            case = temp / "case"
            env = self._without_stat(temp)
            script = (
                "set -eu\n"
                f'. "{ROOT / "collector/core/common.sh"}"\n'
                f'. "{ROOT / "collector/core/budget.sh"}"\n'
                + PIN_FUNCTION
                + f'''
IR_ROOT="{case}"
IR_SELF_PATH="{source}"
mkdir -p "$IR_ROOT/99_diagnostics"
ACTION_TIMEOUT_SEC=15
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 15 ))
ir_pin_collector_self_image
[ "$IR_CAN_REEXEC_ACTION_WORKER" -eq 1 ]
cmp "{source}" "$IR_ROOT/99_diagnostics/collector_self_pinned.sh"
grep -q '^state[[:space:]]PINNED$' "$IR_ROOT/99_diagnostics/self_image.tsv"
grep -q 'CONTENT_STRONG' "$IR_ROOT/99_diagnostics/self_image.tsv"
'''
            )
            result = self._run(script, env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_budget_capture_copies_bytes_and_marks_weak_identity(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "account.conf"
            source.write_text("PermitRootLogin no\n", encoding="ascii")
            case = temp / "case"
            env = self._without_stat(temp)
            script = f'''
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
IR_ROOT="{case}"
IR_SELF_PATH=/not-the-source
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/accounts"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
: > "$IR_CURRENT_ACTION_DIR/stderr.raw"
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
destination="$IR_ROOT/01_raw/accounts/account.raw"
if ir_capture_bounded_file "{source}" "$destination" 4096; then
    capture_rc=0
else
    capture_rc=$?
fi
[ "$capture_rc" -eq "$IR_CAPTURE_RC_WEAK_IDENTITY" ]
cmp "{source}" "$destination"
[ -s "$destination.identity.tsv" ]
grep -q '^identity_state[[:space:]]WEAKLY_OBSERVED$' "$destination.identity.tsv"
grep -Eq '^pre_provider[[:space:]](LS_LNI|WC_C)$' "$destination.identity.tsv"
grep -q '^pre_strength[[:space:]]WEAK$' "$destination.identity.tsv"
'''
            result = self._run(script, env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_sample_is_preserved_and_declared_weak_instead_of_dropped(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "candidate.bin"
            payload = b"bounded candidate content\n"
            source.write_bytes(payload)
            digest = hashlib.sha256(payload).hexdigest()
            case = temp / "case"
            env = self._without_stat(temp)
            script = f'''
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/samples.sh'}"
. "{ROOT / 'collector/modules/file_preservation.sh'}"
IR_ROOT="{case}"
IR_SELF_PATH=/not-the-source
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
mkdir -p "$IR_ROOT/00_case" "$IR_CURRENT_ACTION_DIR" \
    "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging" \
    "$IR_ROOT/03_samples/source_locators" "$IR_ROOT/99_diagnostics"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
: > "$IR_CURRENT_ACTION_DIR/stderr.raw"
printf 'requirement_id\tobject_class\towner_id\treason\tpriority\trequested_level\tlocator_ref\n' > "$IR_ROOT/00_case/preservation_requirements.tsv"
printf 'requirement_id\tattempt_id\toutcome\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n' > "$IR_ROOT/00_case/preservation_results.tsv"
printf 'gap_id\tdomain\tobject_id\treason\tstatus\tdetail_ref\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
printf 'source_id\tprocess_id\tsource_kind\tlocator_raw_ref\tsha256\tbytes\tcompleteness\tcopy_state\tbinding_id\n' > "$IR_ROOT/03_samples/sample_sources.tsv"
printf 'source_id\tstage\trealtime_epoch\tmonotonic_ns\tstate\tartifact_ref\tsha256\tbytes\n' > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
printf 'binding_id\tprocess_id\tobject_kind\tsha256\tcompleteness\tidentity_state\n' > "$IR_ROOT/03_samples/content_bindings.tsv"
printf '%s' "{source}" > "$IR_ROOT/03_samples/source_locators/candidate.raw"
ACTION_TIMEOUT_SEC=15
SAMPLE_ITEM_TIMEOUT_SEC=10
MAX_SINGLE_SAMPLE_BYTES=1048576
SAMPLE_BUDGET_BYTES=1048576
IR_SAMPLE_BYTES_USED=0
IR_SAMPLE_REQUEST_COUNT=0
IR_SAMPLE_COMPLETE_COUNT=0
IR_SAMPLE_BOUNDED_COUNT=0
IR_SAMPLE_INCOMPLETE_COUNT=0
IR_PRESERVATION_REQUIRED_COUNT=0
IR_EVIDENCE_GAP_COUNT=0
IR_ACTION_OUTPUT_COUNT=0
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 15 ))
ir_sample_source candidate host FILESYSTEM_CANDIDATE "{source}" \
    03_samples/source_locators/candidate.raw binding_candidate req_candidate 10
[ -f "$IR_ROOT/03_samples/sha256/{digest}.bin" ]
awk -F '\t' '$1 == "candidate" && $5 == "{digest}" && $7 == "FULL" && $8 == "WEAK_IDENTITY" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/03_samples/sample_sources.tsv"
awk -F '\t' '$1 == "req_candidate" && $3 == "COMPLETE" && $7 == "WEAK_IDENTITY" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/00_case/preservation_results.tsv"
awk -F '\t' '$1 == "binding_candidate" && $6 == "WEAK_IDENTITY" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/03_samples/content_bindings.tsv"
awk -F '\t' '$1 == "candidate" && $3 == "WEAK" && $6 == "WEAK_IDENTITY" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/03_samples/source_identities.tsv"
'''
            result = self._run(script, env)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_proc_executable_remains_observed_without_stat(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            case = temp / "case"
            env = self._without_stat(temp)
            script = f'''
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/volatile.sh'}"
. "{ROOT / 'collector/modules/file_preservation.sh'}"
IR_ROOT="{case}"
IR_SELF_PATH=/not-the-source
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
mkdir -p "$IR_ROOT/00_case" "$IR_CURRENT_ACTION_DIR" \
    "$IR_ROOT/01_raw/volatile/processes" "$IR_ROOT/01_raw/network/netns" \
    "$IR_ROOT/02_host_advisory" "$IR_ROOT/99_diagnostics"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
: > "$IR_CURRENT_ACTION_DIR/stderr.raw"
printf 'gap_id\tdomain\tobject_id\treason\tstatus\tdetail_ref\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
IR_BOOT_ID_SAFE=test_boot
IR_IOC_COUNT=0
IR_TIER_A_COUNT=0
IR_ADVISORY_PARTIAL=0
IR_ACTION_OUTPUT_COUNT=0
IR_EVIDENCE_GAP_COUNT=0
MAX_PROCESS_COUNT=65536
MAX_GLOBAL_FD_SCAN_PER_PROCESS=64
MAX_NETNS_COUNT=1024
MAX_PRIORITY_PROCESS_COUNT=1024
ACTION_TIMEOUT_SEC=30
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 30 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 30 ))
module_core_proc_snapshot || :
awk -F '\t' -v pid="$$" '$3 == pid && $6 == "OBSERVED" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
awk -F '\t' -v pid="$$" '$3 == pid && $4 != "NONE" && ($5 == "WEAK" || $5 == "LOCATOR_ONLY") {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/01_raw/volatile/main_executable_identity_providers.tsv"
'''
            result = self._run(script, env, timeout=35)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
