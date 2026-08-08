from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class CaptureIdentityPropagationTests(unittest.TestCase):
    def _run(self, script: str, timeout: float = 20) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/bin/sh", "-c", script],
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
        )

    def test_complete_and_small_captures_propagate_strong_identity_change(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "source.raw"
            source.write_bytes(b"before-read\n")
            case = temp / "case"
            bounded = case / "bounded.raw"
            small = case / "small.raw"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
IR_ROOT="{case}"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_ACTION_OUTPUT_COUNT=0
ir_copy_file_bounded() {{
    cp -- "$1" "$2"
    : > "$5"
    printf 'changed-after-copy\n' >> "$1"
    return 0
}}
if ir_capture_bounded_file "{source}" "{bounded}" 4096; then rc=0; else rc=$?; fi
[ "$rc" -eq "$IR_CAPTURE_RC_CHANGED_DURING_READ" ]
[ "$IR_LAST_CAPTURE_IDENTITY_STATE" = CHANGED_DURING_READ ]
printf 'before-read\n' | cmp - "{bounded}"
grep -q '^identity_state[[:space:]]CHANGED_DURING_READ$' "{bounded}.identity.tsv"
printf 'small-before\n' > "{source}"
if ir_capture_small_file "{source}" "{small}" 4096; then rc=0; else rc=$?; fi
[ "$rc" -eq "$IR_CAPTURE_RC_CHANGED_DURING_READ" ]
[ -s "{small}" ]
grep -q '^identity_state[[:space:]]CHANGED_DURING_READ$' "{small}.identity.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_proc_mountinfo_is_pinned_to_the_action_shell_pid(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/kernel.sh'}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_ROOT/01_raw/kernel" "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_ACTION_OUTPUT_COUNT=0
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
out="$IR_ROOT/01_raw/kernel/fixed_mountinfo.raw"
capture_rc=0
if ir_capture_bounded_file "/proc/self/mountinfo" "$out" 1048576; then
    :
else
    capture_rc=$?
fi
[ "$capture_rc" -eq "$IR_CAPTURE_RC_WEAK_IDENTITY" ]
[ "$IR_LAST_CAPTURE_IDENTITY_STATE" = WEAKLY_OBSERVED ]
[ -s "$out" ]
grep -q '^capture_policy[[:space:]]DYNAMIC_SNAPSHOT$' "$out.identity.tsv"
grep -q '^source_class[[:space:]]DYNAMIC_PSEUDO$' "$out.identity.tsv"
expected_read_hex=$(ir_path_hex "/proc/$$/mountinfo")
grep -q "^read_source_hex[[:space:]]$expected_read_hex$" "$out.identity.tsv"

mountinfo_source=NONE
ir_capture_bounded_file() {{
    case $2 in
        */mounts.raw) mountinfo_source=$1 ;;
    esac
    return 4
}}
ir_run_bounded_command() {{ return 127; }}
ir_record_output() {{ :; }}
ir_set_action_status() {{ IR_ACTION_STATUS=$1; IR_ACTION_DETAIL=$2; }}
MAX_CONFIG_FILE_BYTES=1048576
MAX_PERSISTENCE_TREE_BYTES=1048576
set +e
module_kernel_baseline >/dev/null 2>&1
set -e
[ "$mountinfo_source" = "/proc/$$/mountinfo" ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_bounded_head_tail_preserves_bytes_and_exports_changed_identity(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = temp / "large.raw"
            source.write_bytes(bytes(range(100)))
            case = temp / "case"
            destination = case / "captured.raw"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
IR_ROOT="{case}"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
IR_ACTION_OUTPUT_COUNT=0
ir_copy_prefix_bounded() {{
    head -c "$3" "$1" > "$2"
    : > "$5"
    printf 'X' >> "$1"
    return 0
}}
ir_copy_tail_bounded() {{
    tail -c "$3" "$1" > "$2"
    : > "$5"
    return 0
}}
if ir_capture_bounded_file "{source}" "{destination}" 20; then rc=0; else rc=$?; fi
[ "$rc" -eq 125 ]
[ "$IR_LAST_CAPTURE_IDENTITY_STATE" = CHANGED_DURING_READ ]
[ -s "{destination}.prefix.raw" ]
[ -s "{destination}.tail.raw" ]
grep -q '^identity_state[[:space:]]CHANGED_DURING_READ$' "{destination}.identity.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_accounts_and_kernel_modules_promote_changed_sources_to_partial(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            script = f'''\
set -eu
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/accounts.sh'}"
. "{ROOT / 'collector/modules/kernel.sh'}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/01_raw/accounts" "$IR_ROOT/01_raw/kernel"
MAX_CONFIG_FILE_BYTES=4096
MAX_PERSISTENCE_TREE_BYTES=4096
ACTION_TIMEOUT_SEC=5
ir_capture_bounded_file() {{ IR_LAST_CAPTURE_IDENTITY_STATE=CHANGED_DURING_READ; return "$IR_CAPTURE_RC_CHANGED_DURING_READ"; }}
ir_capture_tree_tar() {{ return 0; }}
ir_run_bounded_command() {{ return 127; }}
ir_record_output() {{ :; }}
ir_set_action_status() {{ IR_ACTION_STATUS=$1; IR_ACTION_DETAIL=$2; }}
set +e
module_accounts_baseline
account_rc=$?
set -e
[ "$account_rc" -ne 0 ]
[ "$IR_ACTION_STATUS" = PARTIAL ]
set +e
module_kernel_baseline
kernel_rc=$?
set -e
[ "$kernel_rc" -ne 0 ]
[ "$IR_ACTION_STATUS" = PARTIAL ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_accounts_and_kernel_modules_label_weak_identity_quality(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            script = f'''\
set -eu
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/accounts.sh'}"
. "{ROOT / 'collector/modules/kernel.sh'}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/01_raw/accounts" "$IR_ROOT/01_raw/kernel"
MAX_CONFIG_FILE_BYTES=4096
MAX_PERSISTENCE_TREE_BYTES=4096
ACTION_TIMEOUT_SEC=5
ir_capture_bounded_file() {{ IR_LAST_CAPTURE_IDENTITY_STATE=WEAKLY_OBSERVED; return "$IR_CAPTURE_RC_WEAK_IDENTITY"; }}
ir_capture_tree_tar() {{ return 0; }}
ir_run_bounded_command() {{ return 127; }}
ir_record_output() {{ :; }}
ir_set_action_status() {{ IR_ACTION_STATUS=$1; IR_ACTION_DETAIL=$2; }}
module_accounts_baseline
[ "$IR_ACTION_STATUS" = SUCCESS ]
[ "$IR_ACTION_DETAIL" = ACCOUNT_BASELINE_CAPTURED_IDENTITY_DEGRADED ]
module_kernel_baseline
[ "$IR_ACTION_STATUS" = SUCCESS ]
[ "$IR_ACTION_DETAIL" = KERNEL_CORE_CAPTURED_IDENTITY_DEGRADED ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_container_file_identity_change_is_aggregated(self) -> None:
        source = (ROOT / "collector/modules/containers.sh").read_text(encoding="utf-8")
        original = (
            "    for _ir_path in \\\n"
            "        /etc/docker /etc/containerd /etc/crio /etc/containers /etc/cni/net.d \\\n"
            "        /var/lib/kubelet/config.yaml /etc/kubernetes/manifests\n"
        )
        self.assertIn(original, source)
        source = source.replace(original, '    for _ir_path in "$IR_TEST_CONTAINER_CONFIG"\n', 1)
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            module = temp / "containers-fixture.sh"
            module.write_text(source, encoding="utf-8")
            config = temp / "config.yaml"
            config.write_text("fixture: true\n", encoding="ascii")
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/logs.sh'}"
. "{ROOT / 'collector/modules/container_evidence.sh'}"
. "{module}"
IR_ROOT="{temp}/case"
IR_TEST_CONTAINER_CONFIG="{config}"
mkdir -p "$IR_ROOT/01_raw/containers" "$IR_ROOT/99_diagnostics" "$IR_ROOT/04_operator_context"
PROFILE=quick
DEEP_LOOKBACK_DAYS=30
SENSITIVE=forensic
ACTION_TIMEOUT_SEC=5
MAX_CONFIG_FILE_BYTES=4096
MAX_PERSISTENCE_TREE_BYTES=4096
MAX_LOG_FILE_BYTES=4096
RAW_BUDGET_BYTES=10485760
FINALIZE_RESERVE_BYTES=0
ir_capture_bounded_file() {{ IR_LAST_CAPTURE_IDENTITY_STATE=CHANGED_DURING_READ; return "$IR_CAPTURE_RC_CHANGED_DURING_READ"; }}
ir_record_output() {{ :; }}
ir_set_action_status() {{ IR_ACTION_STATUS=$1; IR_ACTION_DETAIL=$2; }}
ir_run_bounded_command() {{ return 0; }}
ir_container_prepare_kubernetes() {{ IR_CONTAINER_KUBERNETES_DETECTED=0; }}
ir_container_prepare_docker() {{ IR_CONTAINER_DOCKER_DETECTED=0; }}
ir_container_prepare_podman() {{ IR_CONTAINER_PODMAN_DETECTED=0; }}
ir_container_note_host_journal_coverage() {{ :; }}
module_container_baseline
[ "$IR_ACTION_STATUS" = PARTIAL ]
[ "$IR_ACTION_DETAIL" = SOME_CONTAINER_SOURCES_DEGRADED ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_log_complete_read_promotes_identity_change(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            log = temp / "small.log"
            log.write_bytes(b"complete-log\n")
            case = temp / "case"
            destination = case / "log.raw"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/modules/logs.sh'}"
IR_ROOT="{case}"
mkdir -p "$IR_ROOT/01_raw/logs"
SENSITIVE=full
ir_record_output() {{ :; }}
ir_copy_file_bounded() {{
    cp -- "$1" "$2"
    : > "$5"
    printf 'mutation\n' >> "$1"
    return 0
}}
ir_logs_capture_file "{log}" "{destination}" 4096 5
[ "$IR_LOG_CAPTURE_STATUS" = CHANGED_DURING_READ ]
[ "$IR_LOG_CAPTURE_ACQUISITION_STATUS" = SUCCESS ]
[ "$IR_LOG_CAPTURE_IDENTITY_STATE" = CHANGED_DURING_READ ]
[ "$IR_LOG_CAPTURE_REPRESENTATION" = COMPLETE ]
[ "$IR_LOG_CAPTURE_GAP" = SOURCE_IDENTITY_CHANGED ]
[ "$IR_LOG_CAPTURE_IDENTITY" != "$IR_LOG_CAPTURE_POST_IDENTITY" ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_logs_keep_bounded_acquisition_and_promote_identity_change(self) -> None:
        source = (ROOT / "collector/modules/logs.sh").read_text(encoding="utf-8")
        first_start = source.index("    for _ir_log_path in \\\n        /var/log/auth.log")
        first_end = source.index("\n    done", first_start) + len("\n    done")
        source = (
            source[:first_start]
            + '    for _ir_log_path in "$IR_TEST_LOG_SOURCE"\n'
            + '    do\n        ir_logs_consider_source "$_ir_log_path" LOG_FILE\n    done'
            + source[first_end:]
        )
        journal_start = source.index("    for _ir_log_path in /var/log/journal/")
        journal_end = source.index("\n    done", journal_start) + len("\n    done")
        source = (
            source[:journal_start]
            + '    for _ir_log_path in "$IR_TEST_NO_JOURNAL"\n'
            + '    do\n        ir_logs_consider_source "$_ir_log_path" NATIVE_JOURNAL_FILE\n    done'
            + source[journal_end:]
        )
        source = source.replace(
            '    if command -v journalctl >/dev/null 2>&1 && [ "$SENSITIVE" != metadata ]; then',
            "    if false; then",
            1,
        )

        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            module = temp / "logs-fixture.sh"
            module.write_text(source, encoding="utf-8")
            log = temp / "large.log"
            log.write_bytes(bytes(range(100)))
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{module}"
IR_ROOT="{temp}/case"
IR_TEST_LOG_SOURCE="{log}"
IR_TEST_NO_JOURNAL="{temp}/missing.journal"
mkdir -p "$IR_ROOT/01_raw/logs" "$IR_ROOT/99_diagnostics" "$IR_ROOT/04_operator_context"
printf '%s' "$(date +%s)" > "$IR_ROOT/04_operator_context/reference_epoch.raw"
PROFILE=quick
LOOKBACK_DAYS=30
DEEP_LOOKBACK_DAYS=36500
SENSITIVE=full
MAX_LOG_FILE_BYTES=20
MAX_PERSISTENCE_TREE_BYTES=4096
ACTION_TIMEOUT_SEC=10
RAW_BUDGET_BYTES=10485760
FINALIZE_RESERVE_BYTES=0
IR_ACTION_OUTPUT_COUNT=0
ir_record_output() {{ :; }}
ir_package_bytes() {{ printf '0\n'; }}
ir_global_time_exceeded() {{ return 1; }}
ir_action_time_exceeded() {{ return 1; }}
ir_set_action_status() {{ IR_ACTION_STATUS=$1; IR_ACTION_DETAIL=$2; }}
ir_copy_prefix_bounded() {{
    head -c "$3" "$1" > "$2"
    : > "$5"
    printf 'X' >> "$1"
    return 0
}}
ir_copy_tail_bounded() {{
    tail -c "$3" "$1" > "$2"
    : > "$5"
    return 0
}}
module_logs_baseline
[ "$IR_ACTION_STATUS" = PARTIAL ]
[ "$IR_ACTION_DETAIL" = LOG_SOURCE_IDENTITY_CHANGED ]
index="$IR_ROOT/01_raw/logs/source_index.tsv"
awk -F '\t' 'NR == 2 && $7 == "CHANGED_DURING_READ" && $9 == "CHANGED_DURING_READ" && $10 == "BOUNDED_BYTES" && $11 == "HEAD_TAIL" && $13 == "SOURCE_IDENTITY_CHANGED_AFTER_BOUNDED_BYTES" {{found=1}} END {{exit !found}}' "$index"
awk -F '\t' 'NR == 2 && $5 != $6 {{found=1}} END {{exit !found}}' "$index"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
