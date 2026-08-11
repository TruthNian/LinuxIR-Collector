#!/bin/sh
set -eu

trap 'exit 0' HUP INT TERM
while :
do
    sleep 300 &
    wait "$!"
done
