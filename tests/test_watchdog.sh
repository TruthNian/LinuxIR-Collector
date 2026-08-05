#!/bin/sh
set -u

ROOT=${1:?source root required}
OUT=${2:?output directory required}
. "$ROOT/collector/core/common.sh"
. "$ROOT/collector/core/budget.sh"

mkdir -p -- "$OUT"
PID_FILE="$OUT/child.pid"
STDOUT_FILE="$OUT/stdout.raw"
STDERR_FILE="$OUT/stderr.raw"
rm -f -- "$PID_FILE" "$STDOUT_FILE" "$STDERR_FILE" 2>/dev/null || :

ir_run_bounded_command 1 1048576 "$STDOUT_FILE" "$STDERR_FILE" \
    sh -c 'printf "%s\n" "$$" > "$1"; trap "" TERM; while :; do :; done' watchdog-child "$PID_FILE"
RC=$?

[ "$RC" -eq 124 ] || {
    printf 'expected rc=124, got rc=%s\n' "$RC" >&2
    exit 1
}
[ -s "$PID_FILE" ] || {
    printf 'watchdog child PID was not recorded\n' >&2
    exit 1
}
IFS= read -r CHILD_PID < "$PID_FILE"
case $CHILD_PID in ''|*[!0-9]*) exit 1 ;; esac
if kill -0 "$CHILD_PID" 2>/dev/null; then
    printf 'watchdog left child process alive: %s\n' "$CHILD_PID" >&2
    kill -KILL "$CHILD_PID" 2>/dev/null || :
    exit 1
fi
printf 'watchdog_ok rc=%s child=%s\n' "$RC" "$CHILD_PID"

