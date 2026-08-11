#!/bin/sh
set -eu

_ir_lab_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
_ir_lab_cluster=${KIND_CLUSTER_NAME:-linuxir-lab}
_ir_lab_image=${KIND_NODE_IMAGE:-kindest/node:v1.36.1@sha256:3489c7674813ba5d8b1a9977baea8a6e553784dab7b84759d1014dbd78f7ebd5}

for _ir_lab_tool in docker kind kubectl grep
do
    command -v "$_ir_lab_tool" >/dev/null 2>&1 || {
        printf '缺少工具: %s\n' "$_ir_lab_tool" >&2
        exit 1
    }
done
docker info >/dev/null

_ir_lab_create=1
if kind get clusters 2>/dev/null | grep -Fx "$_ir_lab_cluster" >/dev/null 2>&1; then
    if [ "$(docker inspect -f '{{.State.Running}}' "${_ir_lab_cluster}-control-plane" 2>/dev/null || printf false)" = true ]; then
        printf '复用现有 kind 集群: %s\n' "$_ir_lab_cluster"
        _ir_lab_create=0
    else
        printf '检测到停止或损坏的实验节点，重建集群: %s\n' "$_ir_lab_cluster" >&2
        kind delete cluster --name "$_ir_lab_cluster"
    fi
fi

if [ "$_ir_lab_create" -eq 1 ]; then
    kind create cluster \
        --name "$_ir_lab_cluster" \
        --image "$_ir_lab_image" \
        --config "$_ir_lab_dir/kind-config.yaml" \
        --wait 180s
fi

kubectl config use-context "kind-$_ir_lab_cluster" >/dev/null
kubectl wait --for=condition=Ready node --all --timeout=180s
kubectl -n kube-system rollout status deployment/coredns --timeout=180s

printf '\n实验集群已就绪。\n'
kind version
kubectl version
kubectl get nodes -o wide
