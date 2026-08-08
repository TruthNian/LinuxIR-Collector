#!/bin/sh
set -eu

_ir_lab_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
_ir_lab_repo=$(CDPATH= cd -- "$_ir_lab_dir/../.." && pwd)
_ir_lab_cluster=${KIND_CLUSTER_NAME:-linuxir-lab}
_ir_lab_node="${_ir_lab_cluster}-control-plane"
_ir_lab_domain=${LINUXIR_LAB_DOMAIN:-onlyoffice.lab.invalid}
_ir_lab_run_id=$(date -u +%Y%m%dT%H%M%SZ)
_ir_lab_local_output=${1:-/tmp/linuxir-lab-evidence/$_ir_lab_run_id}
_ir_lab_remote_collector=/var/tmp/linuxir-collector.sh
_ir_lab_remote_output="/var/tmp/linuxir-lab-output-$_ir_lab_run_id"
_ir_lab_artifact=$(awk -F= '$1 == "artifact_name" { print $2 }' "$_ir_lab_repo/RELEASE")
_ir_lab_collector="$_ir_lab_repo/dist/$_ir_lab_artifact"

if [ ! -r "$_ir_lab_collector" ]; then
    printf '找不到生成的采集器: %s\n' "$_ir_lab_collector" >&2
    exit 1
fi
docker inspect "$_ir_lab_node" >/dev/null
mkdir -p "$_ir_lab_local_output"

docker cp "$_ir_lab_collector" "$_ir_lab_node:$_ir_lab_remote_collector"
docker exec "$_ir_lab_node" mkdir -p -m 700 "$_ir_lab_remote_output"

set +e
docker exec "$_ir_lab_node" sh "$_ir_lab_remote_collector" \
    --profile quick \
    --asset-label kind-control-plane \
    --case-id LINUXIR-KIND-DNS \
    --lookback-days 1 \
    --deep-lookback-days 1 \
    --reference-epoch "$(date -u +%s)" \
    --global-timeout 600 \
    --action-timeout 60 \
    --per-root-timeout 30 \
    --raw-budget-mb 512 \
    --sample-budget-mb 256 \
    --sensitive forensic \
    --ioc "$_ir_lab_domain" \
    --no-archive \
    "$_ir_lab_remote_output"
_ir_lab_collector_rc=$?
set -e

docker cp "$_ir_lab_node:$_ir_lab_remote_output/." "$_ir_lab_local_output/"
printf '%s\n' "$_ir_lab_collector_rc" > "$_ir_lab_local_output/collector.rc"

printf '\n采集器退出码: %s\n' "$_ir_lab_collector_rc"
printf '实验取证目录: %s\n' "$_ir_lab_local_output"
exit "$_ir_lab_collector_rc"
