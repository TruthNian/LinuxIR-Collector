#!/bin/sh
set -eu

_ir_lab_cluster=${KIND_CLUSTER_NAME:-linuxir-lab}
if kind get clusters 2>/dev/null | grep -Fx "$_ir_lab_cluster" >/dev/null 2>&1; then
    kind delete cluster --name "$_ir_lab_cluster"
else
    printf '集群不存在: %s\n' "$_ir_lab_cluster"
fi
