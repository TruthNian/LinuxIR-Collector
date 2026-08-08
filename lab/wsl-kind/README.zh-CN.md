# WSL2 + kind 容器取证实验环境

这个实验环境用于复现 LinuxIR-Collector 在 Kubernetes 节点上的容器日志采集缺口，重点验证：

- CoreDNS 确实记录指定 DNS 查询；
- 节点的 `/var/log/containers` 与 `/var/log/pods` 中存在对应原始日志；
- 采集器是否在限时、限量和可审计的前提下带回这些证据；
- 修改后能够在相同环境中稳定回归。

它不是生产现场的完整替身。当前实验使用 Kubernetes 1.36.1、containerd 和 kind 默认网络；事件现场是 Kubernetes 1.20.6、Docker、Cilium 与 openEuler。旧版 Docker 的 `/opt/docker/containers/<id>/<id>-json.log` 布局应由独立测试夹具覆盖，最终仍需在真实或等价的旧环境做一次验收。

## 安全边界

实验域名默认为 `onlyoffice.lab.invalid`，由实验 CoreDNS 直接返回保留测试地址 `192.0.2.123`。脚本不会查询真实 DNSLog 域名，也不需要连接生产 Kubernetes。

实验取证包不要提交到 Git。默认写入 WSL 的 `/tmp/linuxir-lab-evidence`；也可给 `run-collector.sh` 传入仓库外的目录。

## 一次性安装

在 Windows PowerShell 中确认 WSL 用户名，然后以 WSL root 执行：

```powershell
wsl -d Ubuntu-24.04 -- id -un
wsl -d Ubuntu-24.04 -u root -- sh /mnt/s/projects/LinuxIR-Collector/lab/wsl-kind/setup-tools.sh bron
```

安装脚本优先使用 Docker 官方 Ubuntu 仓库；若该域名在当前网络持续超时，会明确提示并回退到 Ubuntu 的 `docker.io` 包。它同时固定：

- kind `v0.32.0`；
- kubectl `v1.36.1`；
- kind 节点镜像 `v1.36.1` 的不可变 SHA-256 digest。

下载的 kind 与 kubectl 均会在安装前校验 SHA-256。Docker Engine 跟随官方 stable 仓库，安装结束时会打印实际版本，供实验记录。

如果桌面代理采用 fake-IP/TUN，`docker pull` 可能解析到 `198.18.0.0/15` 后超时，而普通 `curl` 偶尔仍能联网。此时把 Windows 代理监听端口显式配置给 Docker daemon：

```powershell
wsl -d Ubuntu-24.04 -u root -- sh /mnt/s/projects/LinuxIR-Collector/lab/wsl-kind/configure-docker-proxy.sh
```

脚本会自动使用 WSL 默认网关和端口 `7890`，先验证 Docker Hub 连通性，再写入独立的 systemd drop-in。若代理端口不同，可把完整 URL 作为第一个参数。撤销时运行：

```powershell
wsl -d Ubuntu-24.04 -u root -- sh /mnt/s/projects/LinuxIR-Collector/lab/wsl-kind/configure-docker-proxy.sh --clear
```

## 创建集群并生成事件

重新打开一个 WSL 会话，使 docker 组权限生效。自动化运行时先启动一个隐藏的 Windows 侧 keepalive，避免每条 `wsl.exe` 命令结束后 systemd/Docker 被发行版自动关停：

```powershell
powershell -ExecutionPolicy Bypass -File S:\projects\LinuxIR-Collector\lab\wsl-kind\Start-WslLab.ps1
```

然后在 WSL 中创建集群并生成事件：

```sh
cd /mnt/s/projects/LinuxIR-Collector
sh lab/wsl-kind/create-lab.sh
sh lab/wsl-kind/generate-dns-event.sh
```

`generate-dns-event.sh` 会把 CoreDNS 当前 Corefile 的首次副本保存在忽略提交的 `lab/wsl-kind/.state/`，注入带标记的 `log` 与本地 `hosts` 规则，创建一个 BusyBox DNS 查询 Pod，并同时验证 Kubernetes API 日志与节点原始日志。BusyBox 先由宿主 Docker 拉取，再以单一宿主平台导入节点，避开 Docker 29 containerd image store 与 kind 多平台导入的兼容性问题。

## 运行当前采集器

先重新构建生成文件，再在 kind 控制平面节点中运行 quick 配置：

```sh
python3 build/build_release.py
sh lab/wsl-kind/run-collector.sh /tmp/linuxir-lab-evidence/baseline
```

稳定标签 `v0.1.3` 只能看到容器运行时基线，无法带回 CoreDNS 节点日志，这是修改前基线。`0.1.4-dev.1` 增强实现必须让同一条命令在 `01_raw/containers/log_source_index.tsv` 的可审计索引与受限内容中找到 `onlyoffice.lab.invalid`，并让 `log_coverage.tsv` 明确记录完整、有界或失败状态。

## 周一真实环境最小验收

在获得业务授权且不影响生产的维护窗口中，只做以下验收，不在现场临时开发：

1. 记录 OS、架构、Kubernetes、Docker/containerd 与 CNI 版本。
2. 在已有测试 DNS 事件后运行 quick 配置，确认容器日志索引能映射 CoreDNS 容器、Pod、namespace 与日志路径。
3. 确认 `/opt/docker` 自定义 data-root、轮转文件、权限不足和超限文件均给出明确状态，而不是静默遗漏。
4. 仅保存取证包外部路径、SHA-256 与 case ID；不要把真实证据提交进仓库。

## 清理

```sh
sh lab/wsl-kind/destroy-lab.sh
```

这只删除名为 `linuxir-lab` 的 kind 集群，不删除 Docker Engine，也不删除实验取证目录。最后可停止 Windows 侧 keepalive：

```powershell
powershell -ExecutionPolicy Bypass -File S:\projects\LinuxIR-Collector\lab\wsl-kind\Stop-WslLab.ps1
```
