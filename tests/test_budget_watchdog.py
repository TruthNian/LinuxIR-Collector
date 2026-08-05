from __future__ import annotations

import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX process groups")
class BudgetWatchdogTests(unittest.TestCase):
    def _run(self, body: str, timeout: float = 10.0) -> subprocess.CompletedProcess[str]:
        script = "\n".join(
            [
                "set -eu",
                f'. "{ROOT / "collector/core/common.sh"}"',
                f'. "{ROOT / "collector/core/budget.sh"}"',
                body,
            ]
        )
        return subprocess.run(
            ["/bin/sh", "-c", script],
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
        )

    def test_command_substitution_does_not_wait_for_orphaned_sleep(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
printf 'sample-data\\n' > "$IR_ROOT/sample"
for disable in 0 1; do
    IR_DISABLE_SETSID=$disable
    start=$(date +%s)
    hash=$(ir_hash_file_bounded "$IR_ROOT/sample" 5)
    elapsed=$(( $(date +%s) - start ))
    [ "${{#hash}}" -eq 64 ]
    [ "$elapsed" -lt 2 ]
done
'''
            started = time.monotonic()
            result = self._run(body, timeout=4)
            elapsed = time.monotonic() - started
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertLess(elapsed, 2.0, result.stderr)

    def test_watchdog_still_enforces_timeout(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
start=$(date +%s)
if ir_run_bounded_command 1 4096 "$IR_ROOT/out" "$IR_ROOT/err" sh -c 'sleep 5'; then
    rc=0
else
    rc=$?
fi
elapsed=$(( $(date +%s) - start ))
[ "$rc" -eq 124 ]
[ "$elapsed" -lt 4 ]
'''
            result = self._run(body, timeout=8)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_setsid_group_kill_catches_child_spawned_by_term_handler(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
cat > "$IR_ROOT/term_spawn.sh" <<'EOF'
#!/bin/sh
record=$1
on_term() {{
    sh -c 'trap "" TERM; sleep 30' ir-late-child-sentinel &
    child=$!
    start=$(awk '{{print $22}}' "/proc/$child/stat")
    printf '%s:%s\\n' "$child" "$start" > "$record"
    exit 0
}}
trap on_term TERM
# Keep the shell itself runnable so dash handles TERM deterministically; a
# foreground sleep can consume the signal and make this a test of dash timing.
while :; do :; done
EOF
chmod 700 "$IR_ROOT/term_spawn.sh"
if ir_run_bounded_command 1 4096 "$IR_ROOT/out" "$IR_ROOT/err" \
    sh "$IR_ROOT/term_spawn.sh" "$IR_ROOT/late_child.record"; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 124 ] || {{ printf 'unexpected_rc=%s\\n' "$rc"; exit 1; }}
[ -s "$IR_ROOT/late_child.record" ] || {{ printf 'late_child_record_missing\\n'; cat "$IR_ROOT/err" 2>/dev/null || true; exit 1; }}
record=$(cat "$IR_ROOT/late_child.record")
pid=${{record%%:*}}
expected_start=${{record#*:}}
if kill -0 "$pid" 2>/dev/null; then
    state=$(awk '{{print $3}}' "/proc/$pid/stat" 2>/dev/null || printf '?')
    observed_start=$(awk '{{print $22}}' "/proc/$pid/stat" 2>/dev/null || printf '?')
    cmdline=$(cat "/proc/$pid/cmdline" 2>/dev/null || true)
    [ "$state" = Z ] || [ "$observed_start" != "$expected_start" ] || \
        ! printf '%s' "$cmdline" | grep -q 'ir-late-child-sentinel' || {{
        printf 'late_child_survived pid=%s state=%s expected_start=%s observed_start=%s\\n' \
            "$pid" "$state" "$expected_start" "$observed_start"
        exit 1
    }}
fi
'''
            result = self._run(body, timeout=8)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_monotonic_deadline_ignores_wall_clock_jump(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
ACTION_TIMEOUT_SEC=30
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 5))
before=$(ir_remaining_action_seconds)
ir_now_epoch() {{ printf '9999999999\\n'; }}
after=$(ir_remaining_action_seconds)
[ "$before" -ge 4 ]
[ "$after" -ge 4 ]
[ "$after" -le "$before" ]
'''
            result = self._run(body, timeout=3)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_disabled_nested_setsid_keeps_command_in_outer_group(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
IR_DISABLE_SETSID=1
outer_pgid=$(ir_proc_pgid "$$")
ir_run_bounded_command 5 4096 "$IR_ROOT/out" "$IR_ROOT/err" sh -c '
    line=$(cat "/proc/$$/stat")
    after=${{line##*) }}
    set -- $after
    printf "%s\\n" "$3"
'
target_pgid=$(cat "$IR_ROOT/out")
[ "$target_pgid" = "$outer_pgid" ]
'''
            command = [
                "setsid",
                "/bin/sh",
                "-c",
                "\n".join(
                    [
                        "set -eu",
                        f'. "{ROOT / "collector/core/common.sh"}"',
                        f'. "{ROOT / "collector/core/budget.sh"}"',
                        body,
                    ]
                ),
            ]
            result = subprocess.run(
                command,
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
