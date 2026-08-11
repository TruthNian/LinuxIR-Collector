#!/bin/sh
set -eu

_ir_lab_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
_ir_lab_state="$_ir_lab_dir/.state"
_ir_lab_cluster=${KIND_CLUSTER_NAME:-linuxir-lab}
_ir_lab_context="kind-$_ir_lab_cluster"
_ir_lab_domain=${LINUXIR_LAB_DOMAIN:-onlyoffice.lab.invalid}
_ir_lab_ip=${LINUXIR_LAB_IP:-192.0.2.123}
_ir_lab_probe=${LINUXIR_LAB_PROBE_POD:-linuxir-dns-probe}
_ir_lab_node="${_ir_lab_cluster}-control-plane"
_ir_lab_probe_image=${LINUXIR_LAB_PROBE_IMAGE:-busybox:1.36.1}

mkdir -p "$_ir_lab_state"
kubectl config use-context "$_ir_lab_context" >/dev/null

kubectl -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' \
    > "$_ir_lab_state/Corefile.current"
if [ ! -f "$_ir_lab_state/Corefile.original" ]; then
    cp "$_ir_lab_state/Corefile.current" "$_ir_lab_state/Corefile.original"
fi

if grep -F '# linuxir-lab:start' "$_ir_lab_state/Corefile.current" >/dev/null 2>&1; then
    cp "$_ir_lab_state/Corefile.current" "$_ir_lab_state/Corefile.patched"
else
    awk -v domain="$_ir_lab_domain" -v answer="$_ir_lab_ip" '
        BEGIN { inserted = 0 }
        /^[[:space:]]*\.:53[[:space:]]*\{/ && inserted == 0 {
            print
            print "    # linuxir-lab:start"
            print "    log"
            print "    hosts {"
            print "        " answer " " domain
            print "        fallthrough"
            print "    }"
            print "    # linuxir-lab:end"
            inserted = 1
            next
        }
        { print }
        END { if (inserted == 0) exit 42 }
    ' "$_ir_lab_state/Corefile.current" > "$_ir_lab_state/Corefile.patched"
fi

kubectl -n kube-system create configmap coredns \
    --from-file="Corefile=$_ir_lab_state/Corefile.patched" \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n kube-system rollout restart deployment/coredns >/dev/null
kubectl -n kube-system rollout status deployment/coredns --timeout=180s

if ! docker image inspect "$_ir_lab_probe_image" >/dev/null 2>&1; then
    docker pull "$_ir_lab_probe_image"
fi
# Docker 29's containerd image store may expose a multi-platform index whose
# auxiliary digest is absent from `docker save`; kind's --all-platforms import
# then fails. Import the host-platform archive directly into the node instead.
docker save "$_ir_lab_probe_image" | docker exec -i "$_ir_lab_node" \
    ctr --namespace=k8s.io images import --snapshotter=overlayfs - >/dev/null

kubectl delete pod "$_ir_lab_probe" --ignore-not-found=true --wait=true >/dev/null
kubectl run "$_ir_lab_probe" \
    --image="$_ir_lab_probe_image" \
    --restart=Never \
    --command -- sh -c "i=0; while [ \$i -lt 5 ]; do nslookup $_ir_lab_domain; i=\$((i + 1)); done"
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded "pod/$_ir_lab_probe" --timeout=180s
kubectl logs "$_ir_lab_probe" > "$_ir_lab_state/dns-probe.log"

kubectl -n kube-system logs -l k8s-app=kube-dns --tail=500 \
    > "$_ir_lab_state/coredns.log"
grep -F "$_ir_lab_domain" "$_ir_lab_state/coredns.log" >/dev/null

docker exec "$_ir_lab_node" sh -c \
    "grep -R -a -F '$_ir_lab_domain' /var/log/containers /var/log/pods" \
    > "$_ir_lab_state/node-log-source.txt"

printf '\n已生成并验证实验 DNS 事件。\n'
printf 'domain=%s\nanswer=%s\n' "$_ir_lab_domain" "$_ir_lab_ip"
printf 'CoreDNS API 日志: %s\n' "$_ir_lab_state/coredns.log"
printf '节点原始日志命中: %s\n' "$_ir_lab_state/node-log-source.txt"
