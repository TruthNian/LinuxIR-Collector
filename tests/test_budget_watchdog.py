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

    def test_missing_or_broken_sleep_fails_closed_before_target_runs(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
printf 'keep\n' > "$IR_ROOT/marker"
sleep() {{ return 127; }}
if ir_run_bounded_command 5 4096 "$IR_ROOT/out" "$IR_ROOT/err" \
    rm -f "$IR_ROOT/marker"; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 126 ]
[ -f "$IR_ROOT/marker" ]
'''
            result = self._run(body, timeout=3)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_unverifiable_file_limit_fails_closed_before_target_runs(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
printf 'keep\n' > "$IR_ROOT/marker"
ulimit() {{ return 1; }}
if ir_run_bounded_command 5 4096 "$IR_ROOT/out" "$IR_ROOT/err" \
    rm -f "$IR_ROOT/marker"; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 126 ]
[ -f "$IR_ROOT/marker" ]
'''
            result = self._run(body, timeout=3)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_dd_diagnostics_do_not_consume_tiny_stdout_budget(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
printf '0123456789012345678901234567890123456' > "$IR_ROOT/source"
IR_BOUNDED_STDERR_MAX_BYTES=4096
if ir_run_bounded_command 5 38 "$IR_ROOT/out" "$IR_ROOT/err" \
    dd "if=$IR_ROOT/source" bs=1 count=37; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 0 ]
[ "$(wc -c < "$IR_ROOT/out")" -eq 37 ]
[ "$(wc -c < "$IR_ROOT/err")" -gt 38 ]
[ "$IR_LAST_BOUNDED_STDERR_STATE" = COMPLETE ]
'''
            result = self._run(body, timeout=5)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_large_stderr_is_drained_but_never_exceeds_diagnostic_cap(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
IR_BOUNDED_STDERR_MAX_BYTES=257
if ir_run_bounded_command 5 4096 "$IR_ROOT/out" "$IR_ROOT/err" sh -c '
    dd if=/dev/zero bs=4096 count=256 1>&2 2>/dev/null
    printf ok
'; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 0 ]
[ "$(cat "$IR_ROOT/out")" = ok ]
[ "$(wc -c < "$IR_ROOT/err")" -eq 257 ]
[ "$(grep -aFc 'IR_STDERR_TRUNCATED=YES' "$IR_ROOT/err")" -eq 1 ]
[ "$(cat "$IR_ROOT/err.truncated")" = IR_STDERR_TRUNCATED=YES ]
[ "$(wc -c < "$IR_ROOT/err.truncated")" -eq 24 ]
[ "$IR_LAST_BOUNDED_STDERR_STATE" = TRUNCATED ]
'''
            result = self._run(body, timeout=6)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_tiny_diagnostic_cap_uses_bounded_persistent_sidecar(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
IR_BOUNDED_STDERR_MAX_BYTES=8
if ir_run_bounded_command 5 4096 "$IR_ROOT/out" "$IR_ROOT/err" sh -c '
    dd if=/dev/zero bs=1024 count=4 1>&2 2>/dev/null
    printf ok
'; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 0 ]
[ "$(wc -c < "$IR_ROOT/err")" -eq 8 ]
[ "$(cat "$IR_ROOT/err.truncated")" = IR_STDERR_TRUNCATED=YES ]
[ "$(wc -c < "$IR_ROOT/err.truncated")" -eq 24 ]
[ "$IR_LAST_BOUNDED_STDERR_STATE" = TRUNCATED ]
'''
            result = self._run(body, timeout=6)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_drainer_has_an_independent_kernel_file_size_limit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics" "$IR_ROOT/bin"
REAL_DD=$(command -v dd)
export REAL_DD
cat > "$IR_ROOT/bin/dd" <<'EOF'
#!/bin/sh
out=
for arg
do
    case $arg in of=*) out=${{arg#of=}} ;; esac
done
if [ "$out" = /dev/null ]; then
    exec "$REAL_DD" "$@"
fi
i=0
while [ "$i" -lt 256 ]
do
    printf '0123456789abcdef0123456789abcdef' >> "$out"
    i=$((i + 1))
done
EOF
chmod 700 "$IR_ROOT/bin/dd"
PATH="$IR_ROOT/bin:$PATH"
export PATH
IR_BOUNDED_STDERR_MAX_BYTES=64
if ir_run_bounded_command 5 4096 "$IR_ROOT/out" "$IR_ROOT/err" \
    sh -c 'printf diagnostic >&2; printf ok'; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 126 ]
bytes=$(wc -c < "$IR_ROOT/err")
[ "$bytes" -gt 0 ]
[ "$bytes" -le 512 ]
'''
            result = self._run(body, timeout=6)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_stdout_can_exceed_diagnostic_cap_within_its_own_limit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
IR_BOUNDED_STDERR_MAX_BYTES=31
if ir_run_bounded_command 5 2048 "$IR_ROOT/out" "$IR_ROOT/err" sh -c '
    dd if=/dev/zero bs=1024 count=1 2>/dev/null
'; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 0 ]
[ "$(wc -c < "$IR_ROOT/out")" -eq 1024 ]
[ "$(wc -c < "$IR_ROOT/err")" -eq 0 ]
'''
            result = self._run(body, timeout=5)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_stdout_limit_still_returns_125(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
IR_BOUNDED_STDERR_MAX_BYTES=128
if ir_run_bounded_command 5 1024 "$IR_ROOT/out" "$IR_ROOT/err" sh -c '
    dd if=/dev/zero bs=4096 count=1 2>/dev/null
'; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 125 ]
[ "$(wc -c < "$IR_ROOT/out")" -ge 1024 ]
[ "$(wc -c < "$IR_ROOT/err")" -le 128 ]
'''
            result = self._run(body, timeout=5)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_set_e_remains_safe_for_success_and_captured_failure(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            body = f'''\
IR_ROOT="{temp}"
mkdir -p "$IR_ROOT/99_diagnostics"
IR_BOUNDED_STDERR_MAX_BYTES=64
ir_run_bounded_command 5 4096 "$IR_ROOT/out.ok" "$IR_ROOT/err.ok" sh -c '
    dd if=/dev/zero bs=1024 count=4 1>&2 2>/dev/null
    printf survived
'
printf 'after-success\n' > "$IR_ROOT/after"
if ir_run_bounded_command 5 4096 "$IR_ROOT/out.fail" "$IR_ROOT/err.fail" \
    sh -c 'printf expected-error >&2; exit 7'; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 7 ]
[ "$(cat "$IR_ROOT/out.ok")" = survived ]
[ "$(cat "$IR_ROOT/after")" = after-success ]
'''
            result = self._run(body, timeout=6)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
