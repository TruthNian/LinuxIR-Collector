#!/bin/sh
set -u

COLLECTOR=${1:?collector required}
OUTPUT=${2:?output directory required}
FIXTURE=/tmp/ir_v15_deleted_fixture_$$

cleanup() {
    [ -z "${FIXTURE_PID-}" ] || kill "$FIXTURE_PID" 2>/dev/null || :
    rm -f -- "$FIXTURE" 2>/dev/null || :
}
trap cleanup EXIT HUP INT TERM

cp -- /usr/bin/sleep "$FIXTURE"
chmod 0700 "$FIXTURE"
"$FIXTURE" 600 &
FIXTURE_PID=$!
rm -f -- "$FIXTURE"
sleep 1

"$COLLECTOR" \
    --profile quick \
    --asset-label smoke-deleted-exe \
    --case-id V15-DELETED-EXE-SMOKE \
    --global-timeout 300 \
    --action-timeout 45 \
    --sensitive metadata \
    "$OUTPUT"

