from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires Linux /proc process trees")
class ActionWatchdogFailClosedTests(unittest.TestCase):
    def _prelude(self, temp: str) -> str:
        return f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" \
    "$IR_ROOT/02_host_advisory" "$IR_ROOT/03_samples/sha256" \
    "$IR_ROOT/03_samples/staging"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\taction_id\tevent\trealtime_epoch\tmonotonic_ns\tstatus\tartifact_ref\n' > "$IR_ACTION_EVENTS"
printf 'action_id\tcontract_version\tphase\timpact\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\n' > "$IR_ACTION_RUNS"
printf 'action_id\tpackage_bytes\trealtime_epoch\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=5
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
IR_CAN_REEXEC_ACTION_WORKER=0
'''

    @staticmethod
    def _write_sleep(path: Path, body: str) -> None:
        path.write_text("#!/bin/sh\n" + body, encoding="ascii")
        path.chmod(0o700)

    def test_missing_sleep_is_error_126_and_target_never_starts_under_errexit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            tool_dir = Path(temp) / "tools-without-sleep"
            tool_dir.mkdir()
            for name in ("date", "du", "mkdir", "rm"):
                source = shutil.which(name)
                self.assertIsNotNone(source, name)
                (tool_dir / name).symlink_to(source)
            script = self._prelude(temp) + f'''\
ORIGINAL_PATH=$PATH
PATH="{tool_dir}"
module_must_not_run() {{
    : > "$IR_ROOT/target_ran"
    ir_set_action_status SUCCESS SHOULD_NOT_RUN
}}
ir_run_action missing_timer PRESEAL_VALIDATION blocking module_must_not_run
PATH=$ORIGINAL_PATH
: > "$IR_ROOT/after_action"
status=$(awk -F '\t' '$1 == "missing_timer" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'ERROR:ACTION_WATCHDOG_PREREQUISITE_FAILED:126' ]
[ ! -e "$IR_ROOT/target_ran" ]
[ -e "$IR_ROOT/after_action" ]
grep -q '^SLEEP_PREFLIGHT_FAILED[[:space:]]*126$' \
    "$IR_ROOT/01_raw/actions/missing_timer/worker_watchdog_error.tsv"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_broken_sleep_is_error_126_and_target_never_starts_under_errexit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            fake_dir = Path(temp) / "fake-bin"
            fake_dir.mkdir()
            self._write_sleep(fake_dir / "sleep", "exit 127\n")
            script = self._prelude(temp) + f'''\
PATH="{fake_dir}:$PATH"
module_must_not_run() {{
    : > "$IR_ROOT/target_ran"
    ir_set_action_status SUCCESS SHOULD_NOT_RUN
}}
ir_run_action broken_timer PRESEAL_VALIDATION blocking module_must_not_run
: > "$IR_ROOT/after_action"
status=$(awk -F '\t' '$1 == "broken_timer" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'ERROR:ACTION_WATCHDOG_PREREQUISITE_FAILED:126' ]
[ ! -e "$IR_ROOT/target_ran" ]
[ -e "$IR_ROOT/after_action" ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_sleep_failure_after_validation_kills_tree_and_is_not_timeout(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            fake_dir = Path(temp) / "fake-bin"
            fake_dir.mkdir()
            state = Path(temp) / "sleep-validated"
            self._write_sleep(
                fake_dir / "sleep",
                f'''if [ "$1" = 0 ] && [ ! -e "{state}" ]; then
    : > "{state}"
    exit 0
fi
/bin/sleep 0.15
exit 127
''',
            )
            script = self._prelude(temp) + f'''\
PATH="{fake_dir}:$PATH"
module_long_running() {{
    sh -c 'trap "" TERM; while :; do :; done' ir-action-watchdog-failure-sentinel &
    child=$!
    start=$(awk '{{print $22}}' "/proc/$child/stat")
    printf '%s:%s\n' "$child" "$start" > "$IR_ROOT/child.pid"
    while :; do :; done
}}
ir_run_action runtime_timer_failure PRESEAL_VALIDATION blocking module_long_running
: > "$IR_ROOT/after_action"
status=$(awk -F '\t' '$1 == "runtime_timer_failure" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'ERROR:ACTION_WATCHDOG_RUNTIME_FAILED:126' ]
[ -e "$IR_ROOT/after_action" ]
[ -s "$IR_ROOT/child.pid" ]
[ ! -e "$IR_ROOT/01_raw/actions/runtime_timer_failure/worker_timeout.flag" ]
grep -q '^SLEEP_RUNTIME_FAILED[[:space:]]*127$' \
    "$IR_ROOT/01_raw/actions/runtime_timer_failure/worker_watchdog_error.tsv"
'''
            started = time.monotonic()
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=6,
                check=False,
            )
            elapsed = time.monotonic() - started
            child_record = Path(temp, "case", "child.pid")
            self.assertTrue(child_record.exists(), result.stderr + "\n" + result.stdout)
            child_pid_text, child_start = child_record.read_text(encoding="ascii").strip().split(":", 1)
            child_pid = int(child_pid_text)
            deadline = time.monotonic() + 1.0
            live_match = True
            while time.monotonic() < deadline:
                stat_path = Path(f"/proc/{child_pid}/stat")
                try:
                    stat_fields = stat_path.read_text(encoding="ascii").split()
                except (FileNotFoundError, ProcessLookupError):
                    live_match = False
                    break
                state_now = stat_fields[2]
                start_now = stat_fields[21]
                try:
                    cmdline = Path(f"/proc/{child_pid}/cmdline").read_bytes()
                except (FileNotFoundError, ProcessLookupError):
                    live_match = False
                    break
                live_match = (
                    state_now not in {"Z", "X"}
                    and start_now == child_start
                    and b"ir-action-watchdog-failure-sentinel" in cmdline
                )
                if not live_match:
                    break
                time.sleep(0.05)
        diagnostic = result.stderr + "\nstdout:\n" + result.stdout
        self.assertEqual(result.returncode, 0, diagnostic)
        self.assertLess(elapsed, 3.0, diagnostic)
        self.assertFalse(live_match, f"watchdog left child {child_pid} alive")


    def test_runtime_sleep_failure_in_setsid_mode_kills_the_process_group(self) -> None:
        if shutil.which("setsid") is None:
            self.skipTest("setsid is unavailable")
        with tempfile.TemporaryDirectory() as temp:
            fake_dir = Path(temp) / "fake-bin"
            fake_dir.mkdir()
            self._write_sleep(
                fake_dir / "sleep",
                '''case $1 in
    0) exit 0 ;;
    0.05) exec /bin/sleep 0.05 ;;
    *) /bin/sleep 0.15; exit 127 ;;
esac
''',
            )
            runner_path = Path(temp) / "setsid_action_runner.sh"
            runner_source = r'''#!/bin/sh
set -eu
. "@COMMON@"
. "@BUDGET@"
. "@ACTION_RUNNER@"
module_group_long_running() {
    sh -c 'trap "" TERM; while :; do :; done' ir-action-watchdog-group-sentinel &
    child=$!
    start=$(awk '{print $22}' "/proc/$child/stat")
    printf '%s:%s\n' "$child" "$start" > "$IR_ROOT/child.pid"
    while :; do :; done
}
if [ "${IR_INTERNAL_ACTION_WORKER:-0}" = 1 ] && [ "${1:-}" = --ir-internal-action-worker ]; then
    shift
    ir_internal_action_worker "$@"
    exit $?
fi
IR_ROOT="@TEMP@/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" \
    "$IR_ROOT/02_host_advisory" "$IR_ROOT/03_samples/sha256" \
    "$IR_ROOT/03_samples/staging"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\taction_id\tevent\trealtime_epoch\tmonotonic_ns\tstatus\tartifact_ref\n' > "$IR_ACTION_EVENTS"
printf 'action_id\tcontract_version\tphase\timpact\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\n' > "$IR_ACTION_RUNS"
printf 'action_id\tpackage_bytes\trealtime_epoch\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=5
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
IR_CAN_REEXEC_ACTION_WORKER=1
PATH="@FAKE_BIN@:$PATH"
ir_run_action group_runtime_timer_failure PRESEAL_VALIDATION blocking module_group_long_running
: > "$IR_ROOT/after_action"
status=$(awk -F '\t' '$1 == "group_runtime_timer_failure" {print $5 ":" $6 ":" $7}' "$IR_ACTION_RUNS")
[ "$status" = 'ERROR:ACTION_WATCHDOG_RUNTIME_FAILED:126' ]
[ -e "$IR_ROOT/after_action" ]
[ -s "$IR_ROOT/child.pid" ]
[ ! -e "$IR_ROOT/01_raw/actions/group_runtime_timer_failure/worker_timeout.flag" ]
grep -q '^SLEEP_RUNTIME_FAILED[[:space:]]*127$' \
    "$IR_ROOT/01_raw/actions/group_runtime_timer_failure/worker_watchdog_error.tsv"
'''
            runner_source = (
                runner_source.replace("@COMMON@", str(ROOT / "collector/core/common.sh"))
                .replace("@BUDGET@", str(ROOT / "collector/core/budget.sh"))
                .replace("@ACTION_RUNNER@", str(ROOT / "collector/core/action_runner.sh"))
                .replace("@TEMP@", temp)
                .replace("@FAKE_BIN@", str(fake_dir))
            )
            runner_path.write_text(runner_source, encoding="utf-8")
            runner_path.chmod(0o700)
            started = time.monotonic()
            result = subprocess.run(
                ["/bin/sh", str(runner_path)],
                text=True,
                capture_output=True,
                timeout=6,
                check=False,
            )
            elapsed = time.monotonic() - started
            child_record = Path(temp, "case", "child.pid")
            self.assertTrue(child_record.exists(), result.stderr + "\n" + result.stdout)
            child_pid_text, child_start = child_record.read_text(encoding="ascii").strip().split(":", 1)
            child_pid = int(child_pid_text)
            deadline = time.monotonic() + 1.0
            live_match = True
            while time.monotonic() < deadline:
                stat_path = Path(f"/proc/{child_pid}/stat")
                try:
                    stat_fields = stat_path.read_text(encoding="ascii").split()
                except (FileNotFoundError, ProcessLookupError):
                    live_match = False
                    break
                state_now = stat_fields[2]
                start_now = stat_fields[21]
                try:
                    cmdline = Path(f"/proc/{child_pid}/cmdline").read_bytes()
                except (FileNotFoundError, ProcessLookupError):
                    live_match = False
                    break
                live_match = (
                    state_now not in {"Z", "X"}
                    and start_now == child_start
                    and b"ir-action-watchdog-group-sentinel" in cmdline
                )
                if not live_match:
                    break
                time.sleep(0.05)
        diagnostic = result.stderr + "\nstdout:\n" + result.stdout
        self.assertEqual(result.returncode, 0, diagnostic)
        self.assertLess(elapsed, 3.0, diagnostic)
        self.assertFalse(live_match, f"watchdog left setsid child {child_pid} alive")


if __name__ == "__main__":
    unittest.main()
