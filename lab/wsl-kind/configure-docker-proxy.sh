#!/bin/sh
set -eu

_ir_lab_dropin_dir=/etc/systemd/system/docker.service.d
_ir_lab_dropin="$_ir_lab_dropin_dir/20-linuxir-lab-proxy.conf"

if [ "$(id -u)" -ne 0 ]; then
    printf '请以 root 运行。\n' >&2
    exit 1
fi

if [ "${1:-}" = --clear ]; then
    if [ -f "$_ir_lab_dropin" ]; then
        rm -f "$_ir_lab_dropin"
        systemctl daemon-reload
        systemctl restart docker
        printf '已删除 LinuxIR 实验用 Docker 代理配置。\n'
    else
        printf 'LinuxIR 实验用 Docker 代理配置不存在。\n'
    fi
    exit 0
fi

_ir_lab_gateway=$(ip route show default | awk 'NR == 1 { print $3 }')
_ir_lab_proxy=${1:-http://${_ir_lab_gateway}:7890}
case $_ir_lab_proxy in
    http://*|https://*) : ;;
    *)
        printf '代理必须是 http:// 或 https:// URL。\n' >&2
        exit 1
        ;;
esac
case $_ir_lab_proxy in
    *@*)
        printf '本实验脚本不接受带凭据的代理 URL，避免写入明文密码。\n' >&2
        exit 1
        ;;
esac

curl -x "$_ir_lab_proxy" -sSIL --connect-timeout 10 --max-time 30 \
    https://registry-1.docker.io/v2/ >/dev/null

install -m 0755 -d "$_ir_lab_dropin_dir"
_ir_lab_tmp=$(mktemp /tmp/linuxir-docker-proxy.XXXXXX)
trap 'rm -f "$_ir_lab_tmp"' EXIT HUP INT TERM
printf '%s\n' \
    '[Service]' \
    "Environment=\"HTTP_PROXY=$_ir_lab_proxy\"" \
    "Environment=\"HTTPS_PROXY=$_ir_lab_proxy\"" \
    'Environment="NO_PROXY=localhost,127.0.0.1,::1,.local,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"' \
    > "$_ir_lab_tmp"
install -m 0644 "$_ir_lab_tmp" "$_ir_lab_dropin"

systemctl daemon-reload
systemctl restart docker
docker info >/dev/null
printf 'Docker daemon 已使用代理: %s\n' "$_ir_lab_proxy"
