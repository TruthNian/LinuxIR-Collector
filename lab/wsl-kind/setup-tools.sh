#!/bin/sh
set -eu

KIND_VERSION=${KIND_VERSION:-v0.32.0}
KUBECTL_VERSION=${KUBECTL_VERSION:-v1.36.1}

if [ "$(id -u)" -ne 0 ]; then
    printf '请以 root 运行: setup-tools.sh WSL_USER\n' >&2
    exit 1
fi

_ir_lab_user=${1:-}
if [ -z "$_ir_lab_user" ] || ! id "$_ir_lab_user" >/dev/null 2>&1; then
    printf '必须提供现有 WSL 用户名。\n' >&2
    exit 1
fi

if [ ! -r /etc/os-release ]; then
    printf '无法识别 Linux 发行版。\n' >&2
    exit 1
fi
. /etc/os-release
if [ "${ID:-}" != ubuntu ] || [ -z "${VERSION_CODENAME:-}" ]; then
    printf '当前脚本仅支持 Ubuntu WSL；检测到 ID=%s。\n' "${ID:-UNKNOWN}" >&2
    exit 1
fi

case $(dpkg --print-architecture) in
    amd64) _ir_lab_arch=amd64 ;;
    arm64) _ir_lab_arch=arm64 ;;
    *)
        printf 'kind 不支持当前架构: %s\n' "$(dpkg --print-architecture)" >&2
        exit 1
        ;;
esac

export DEBIAN_FRONTEND=noninteractive
_ir_lab_apt_options='-o Acquire::Retries=3 -o Acquire::http::Timeout=20 -o Acquire::https::Timeout=20'
if ! command -v curl >/dev/null 2>&1 || [ ! -r /etc/ssl/certs/ca-certificates.crt ]; then
    # Intentional word splitting: apt options are fixed constants, not user input.
    # shellcheck disable=SC2086
    apt-get $_ir_lab_apt_options update
    # shellcheck disable=SC2086
    apt-get $_ir_lab_apt_options install -y ca-certificates curl
fi

_ir_lab_tmp=$(mktemp -d /tmp/linuxir-kind-setup.XXXXXX)
trap 'rm -rf "$_ir_lab_tmp"' EXIT HUP INT TERM

# Docker's official repository is preferred. Ubuntu's docker.io is an explicit
# fallback for networks where download.docker.com is intermittently unreachable.
if command -v docker >/dev/null 2>&1; then
    printf '复用现有 Docker 安装。\n'
else
    install -m 0755 -d /etc/apt/keyrings
    curl --connect-timeout 20 --max-time 300 --retry 5 --retry-delay 2 --retry-all-errors -fsSL \
        https://download.docker.com/linux/ubuntu/gpg \
        -o "$_ir_lab_tmp/docker.asc"
    install -m 0644 "$_ir_lab_tmp/docker.asc" /etc/apt/keyrings/docker.asc

    printf '%s\n' \
        'Types: deb' \
        "URIs: https://download.docker.com/linux/ubuntu" \
        "Suites: $VERSION_CODENAME" \
        'Components: stable' \
        "Architectures: $(dpkg --print-architecture)" \
        'Signed-By: /etc/apt/keyrings/docker.asc' \
        > /etc/apt/sources.list.d/docker.sources

    # shellcheck disable=SC2086
    apt-get $_ir_lab_apt_options update
    # shellcheck disable=SC2086
    if ! apt-get $_ir_lab_apt_options install -y \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; then
        printf 'Docker 官方源下载失败；回退安装 Ubuntu docker.io。\n' >&2
        # shellcheck disable=SC2086
        apt-get $_ir_lab_apt_options install -y docker.io
    fi
fi
systemctl enable --now docker
usermod -aG docker "$_ir_lab_user"

_ir_lab_kind_name="kind-linux-${_ir_lab_arch}"
_ir_lab_kind_base="https://github.com/kubernetes-sigs/kind/releases/download/${KIND_VERSION}"
curl --connect-timeout 20 --max-time 300 --retry 5 --retry-delay 2 --retry-all-errors -fsSL \
    "${_ir_lab_kind_base}/${_ir_lab_kind_name}" \
    -o "$_ir_lab_tmp/$_ir_lab_kind_name"
curl --connect-timeout 20 --max-time 300 --retry 5 --retry-delay 2 --retry-all-errors -fsSL \
    "${_ir_lab_kind_base}/${_ir_lab_kind_name}.sha256sum" \
    -o "$_ir_lab_tmp/${_ir_lab_kind_name}.sha256sum"
(
    cd "$_ir_lab_tmp"
    sha256sum -c "${_ir_lab_kind_name}.sha256sum"
)
install -m 0755 "$_ir_lab_tmp/$_ir_lab_kind_name" /usr/local/bin/kind

_ir_lab_kubectl_base="https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${_ir_lab_arch}"
curl --connect-timeout 20 --max-time 300 --retry 5 --retry-delay 2 --retry-all-errors -fsSL \
    "${_ir_lab_kubectl_base}/kubectl" \
    -o "$_ir_lab_tmp/kubectl"
curl --connect-timeout 20 --max-time 300 --retry 5 --retry-delay 2 --retry-all-errors -fsSL \
    "${_ir_lab_kubectl_base}/kubectl.sha256" \
    -o "$_ir_lab_tmp/kubectl.sha256"
printf '%s  %s\n' "$(cat "$_ir_lab_tmp/kubectl.sha256")" "$_ir_lab_tmp/kubectl" | sha256sum -c -
install -m 0755 "$_ir_lab_tmp/kubectl" /usr/local/bin/kubectl

printf '\n安装完成。新开一个 WSL 会话后，用户 %s 将获得 docker 组权限。\n' "$_ir_lab_user"
docker --version
kind version
kubectl version --client=true
