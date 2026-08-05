from __future__ import annotations

import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires Linux /proc process trees")
class ActionDeadlineTests(unittest.TestCase):
    def test_nonzero_module_under_errexit_commits_explicit_result(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=5
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
module_fail() {{ ir_set_action_status PARTIAL EXPECTED_NONZERO; return 7; }}
ir_run_action fail CORE_VOLATILE core-gap module_fail
status=$(awk -F '\\t' '$1 == "fail" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'PARTIAL:EXPECTED_NONZERO:7' ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=5, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_preseal_uses_relative_timeout_when_monotonic_clock_is_unavailable(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
ACTION_TIMEOUT_SEC=7
ir_monotonic_sec() {{ return 1; }}
ir_action_begin preseal PRESEAL_VALIDATION blocking
[ "$IR_ACTION_DEADLINE_MONO_SEC" -eq 0 ]
[ "$(ir_remaining_action_seconds)" -eq 7 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=5, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_completed_worker_status_and_runtime_state_round_trip(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/03_samples/sha256"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=5
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
IR_TIER_A_COUNT=0
IR_SAMPLE_BYTES_USED=0
IR_EVIDENCE_GAP_COUNT=0
module_complete() {{
    IR_TIER_A_COUNT=7
    ir_set_action_status SUCCESS ROUND_TRIP_OK
}}
ir_run_action complete CORE_VOLATILE core-gap module_complete
status=$(awk -F '\\t' '$1 == "complete" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'SUCCESS:ROUND_TRIP_OK:0' ]
[ "$IR_TIER_A_COUNT" -eq 7 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_action_deadline_kills_uncooperative_process_tree(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/03_samples/sha256"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=1
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
module_slow() {{
    sh -c 'trap "" TERM; sleep 20' ir-action-deadline-sentinel &
    child=$!
    start=$(awk '{{print $22}}' "/proc/$child/stat")
    printf '%s:%s\\n' "$child" "$start" > "$IR_ROOT/child.pid"
    wait "$child"
    ir_set_action_status SUCCESS SHOULD_NOT_COMPLETE
}}
ir_run_action slow CORE_VOLATILE core-gap module_slow
status=$(awk -F '\\t' '$1 == "slow" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'PARTIAL:ACTION_TIMEOUT_ISOLATION_DEGRADED:124' ] || {{
    printf 'unexpected_status=%s\\n' "$status"
    cat "$IR_ACTION_RUNS"
    exit 1
}}
child_record=$(cat "$IR_ROOT/child.pid")
child=${{child_record%%:*}}
expected_start=${{child_record#*:}}
if kill -0 "$child" 2>/dev/null; then
    state=$(awk '{{print $3}}' "/proc/$child/stat" 2>/dev/null || printf '?')
    observed_start=$(awk '{{print $22}}' "/proc/$child/stat" 2>/dev/null || printf '?')
    cmdline=$(cat "/proc/$child/cmdline" 2>/dev/null || true)
    [ "$state" = Z ] || [ "$observed_start" != "$expected_start" ] || \
        ! printf '%s' "$cmdline" | grep -q 'ir-action-deadline-sentinel' || {{
        printf 'child_still_alive=%s state=%s\\n' "$child" "$state"
        printf 'captured_tree='
        cat "$IR_ROOT/01_raw/actions/slow/worker_timeout_pids.raw" 2>/dev/null || true
        printf 'survivors='
        cat "$IR_ROOT/01_raw/actions/slow/worker_timeout_survivors.raw" 2>/dev/null || true
        exit 1
    }}
fi
'''
            started = time.monotonic()
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=8,
                check=False,
            )
            elapsed = time.monotonic() - started
        diagnostic = result.stderr + "\nstdout:\n" + result.stdout
        self.assertEqual(result.returncode, 0, diagnostic)
        self.assertLess(elapsed, 5.0, diagnostic)

    def test_result_is_not_committed_when_runtime_state_write_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=5
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
IR_ADVISORY_FAILED=3
module_complete() {{
    IR_ADVISORY_FAILED=9
    ir_set_action_status SUCCESS MUST_NOT_COMMIT
}}
ir_runtime_state_write() {{ return 1; }}
ir_run_action state_fail CORE_VOLATILE core-gap module_complete
status=$(awk -F '\\t' '$1 == "state_fail" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'ERROR:WORKER_RESULT_MISSING:1' ]
[ "$IR_ADVISORY_FAILED" -eq 3 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_invalid_runtime_state_cannot_authorize_success_result(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=5
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
module_complete() {{ ir_set_action_status SUCCESS MUST_NOT_COMMIT; }}
ir_runtime_state_write() {{ printf 'name\\tvalue\\nstate_version\\t1\\nstate_end\\t1\\n' > "$1"; }}
ir_run_action invalid_state CORE_VOLATILE core-gap module_complete
status=$(awk -F '\\t' '$1 == "invalid_state" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'ERROR:WORKER_STATE_INVALID:1' ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_invalid_result_does_not_apply_otherwise_valid_state(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=5
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
IR_TIER_A_COUNT=3
module_complete() {{ IR_TIER_A_COUNT=99; ir_set_action_status SUCCESS MUST_NOT_COMMIT; }}
mv() {{
    command mv "$@" || return $?
    case ${{3:-}} in */worker_result.tsv) printf 'corrupt\\trow\\n' >> "$3" ;; esac
}}
ir_run_action invalid_result CORE_VOLATILE core-gap module_complete
status=$(awk -F '\\t' '$1 == "invalid_result" {{print $5 ":" $6 ":" $7}}' "$IR_ACTION_RUNS")
[ "$status" = 'ERROR:WORKER_RESULT_INVALID:1' ]
[ "$IR_TIER_A_COUNT" -eq 0 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_timeout_reconciles_tier_count_from_committed_ledger(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/02_host_advisory" \
    "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
printf 'requirement_id\\tobject_class\\towner_id\\treason\\tpriority\\trequested_level\\tlocator_ref\\n' > "$IR_ROOT/00_case/preservation_requirements.tsv"
printf 'requirement_id\\tattempt_id\\toutcome\\tartifact_ref\\tsha256\\tbytes\\tidentity_state\\tgap_reason\\n' > "$IR_ROOT/00_case/preservation_results.tsv"
printf 'gap_id\\tdomain\\tobject_id\\treason\\tstatus\\tdetail_ref\\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
: > "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv"
ACTION_TIMEOUT_SEC=1
GLOBAL_TIMEOUT_SEC=30
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
IR_TIER_A_COUNT=0
IR_ADVISORY_PARTIAL=0
module_slow() {{
    printf '10\\tcand_1\\tproc_1\\t123\\t456\\tA\\t1\\t0\\t0\\t0\\t0\\t0\\t0\\n' \
        >> "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv"
    IR_TIER_A_COUNT=7
    sh -c 'trap "" TERM; sleep 20'
}}
ir_run_action timeout_state CORE_VOLATILE core-gap module_slow
[ "$IR_TIER_A_COUNT" -eq 1 ]
[ "$IR_ADVISORY_PARTIAL" -eq 1 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=7,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_abort_handler_terminates_active_worker_tree(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            child_record = Path(temp) / "case" / "child.pid"
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/core/action_runner.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions" "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging" "$IR_ROOT/99_diagnostics"
IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
printf 'event_seq\\taction_id\\tevent\\trealtime_epoch\\tmonotonic_ns\\tstatus\\tartifact_ref\\n' > "$IR_ACTION_EVENTS"
printf 'action_id\\tcontract_version\\tphase\\timpact\\tstatus\\tdetail\\texit_code\\tstart_epoch\\tend_epoch\\n' > "$IR_ACTION_RUNS"
printf 'action_id\\tpackage_bytes\\trealtime_epoch\\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
ACTION_TIMEOUT_SEC=30
GLOBAL_TIMEOUT_SEC=60
RAW_BUDGET_BYTES=10485760
IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec)
IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
IR_ABORTING=0
trap 'ir_abort_handler TERM' TERM
module_slow() {{
    sh -c 'trap "" TERM; sleep 30' ir-action-abort-sentinel &
    child=$!
    start=$(ir_proc_start_ticks "$child")
    printf '%s:%s\\n' "$child" "$start" > "$IR_ROOT/child.pid"
    wait "$child"
}}
ir_run_action abort_me CORE_VOLATILE core-gap module_slow
'''
            process = subprocess.Popen(
                ["/bin/sh", "-c", script],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            deadline = time.monotonic() + 4
            while time.monotonic() < deadline and not child_record.exists():
                time.sleep(0.05)
            self.assertTrue(child_record.exists(), "worker child was not started")
            process.terminate()
            stdout, stderr = process.communicate(timeout=6)
            record = child_record.read_text(encoding="utf-8").strip()
            child_pid_text, child_start = record.split(":", 1)
            child_pid = int(child_pid_text)
            proc_stat = Path(f"/proc/{child_pid}/stat")
            if proc_stat.exists():
                stat_line = proc_stat.read_text(encoding="utf-8", errors="replace")
                after = stat_line.rsplit(") ", 1)[1].split()
                state = after[0]
                observed_start = after[19]
                cmdline = Path(f"/proc/{child_pid}/cmdline").read_bytes()
                self.assertTrue(
                    state == "Z"
                    or observed_start != child_start
                    or b"ir-action-abort-sentinel" not in cmdline,
                    f"active worker child survived abort: {child_pid}",
                )
        self.assertEqual(process.returncode, 130, stderr + "\n" + stdout)


if __name__ == "__main__":
    unittest.main()
