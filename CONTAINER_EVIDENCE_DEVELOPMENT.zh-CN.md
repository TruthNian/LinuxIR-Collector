# 通用容器证据框架交接与验收记录

状态日期：2026-08-11

开发分支：`develop/0.1.4-k8s-evidence`

发布版本：`0.1.4`

上一稳定基线：`v0.1.3`
schema / collector API / analyzer API：`15.3`

## 1. 设计合同

本开发线以 [`CONTAINER_EVIDENCE_DESIGN.zh-CN.md`](CONTAINER_EVIDENCE_DESIGN.zh-CN.md) 为实现和验收合同。

真实事件只负责证明一种通用缺口：节点上存在容器原始日志，但 v0.1.3 的 `container_baseline` 没有采集日志，动作仍报告成功。事件没有授权我们把某个组件名、协议名、域名或 IOC 固化进选择规则。

当前实现必须满足：

- 采集策略与容器名、镜像名和日志内容无关；
- DNS/CoreDNS 只保留为实验室黑盒回归，不参与代码调度；
- 适配器负责发现，通用引擎负责身份、调度、边界和账本；
- 无法覆盖的日志驱动、权限、工具和上下文必须显式记账；
- 默认只做节点本地、只读、离线优先采集。

仓库不保存真实证据包、真实 IOC、业务域名、主机地址或恶意样本。实验室只使用 `.invalid` 保留域名和 TEST-NET 地址。

## 2. 当前实现

### 2.1 通用引擎

新增 `collector/modules/container_evidence.sh`，提供：

- 标准化 root、candidate、source、adapter 与 coverage 账本；
- 路径定位 raw 与控制 TSV 分离；
- 读取前后身份、symlink 目标、物理来源去重；
- 完整复制或精确 head/tail；
- 单源、动作、全包、空间、时间与发现输出边界；
- 当前源先于轮转源；
- 轮转源按代际排序；
- 同层级使用稳定 group 校验散列打散；
- 每个来源根和每个容器组的独立候选配额；
- `metadata` 策略只登记身份，不复制正文；
- 名称/内容优先级被明确标记为 `DISABLED`。

### 2.2 适配器

`collector/modules/containers.sh` 现在只实现发现和运行时上下文：

- Kubernetes/CRI：
  - `/var/log/containers`；
  - `/var/log/pods`；
  - kubelet 配置中的自定义 `podLogsDir`；
  - 链接与 Pod 实体按物理身份去重。
- Docker：
  - 默认和动态 `DockerRootDir`；
  - 常见 `/opt/docker` 数据根回退；
  - `json-file` 当前与轮转日志；
  - `local` 驱动原始文件；
  - 每容器状态、重启次数、日志驱动和 LogPath 映射。
- Podman：
  - rootful 默认 graph root；
  - 当前调用上下文动态 graph root；
  - `k8s-file` 本地原始日志；
  - 其他用户 rootless 上下文明确列为未枚举。
- containerd / CRI-O：
  - 工作负载日志通过 CRI/kubelet 路径进入同一引擎；
  - 运行时清单和配置继续采集；
  - 服务日志委托主机日志模块。
- journald、`none`、远程和插件日志驱动：
  - journald 标记为委托主机日志模块；
  - 禁用日志标记为本地内容不可用；
  - 远程/插件驱动标记为本机不可取得；
  - 不把这些状态伪装为文件日志完整覆盖。

### 2.3 证据账本

- `01_raw/containers/log_root_index.tsv`
- `01_raw/containers/log_candidate_index.tsv`
- `01_raw/containers/log_source_index.tsv`
- `01_raw/containers/adapter_coverage.tsv`
- `01_raw/containers/runtime_command_coverage.tsv`
- `01_raw/containers/log_coverage.tsv`

`log_coverage.tsv` 同时记录候选、合格、选择、采集、窗口外、省略、别名重复、适配器缺口和 payload 字节。只要发现、选择或适配器能力存在未声明缺口，就不能报告无条件完整覆盖。

## 3. Profile 边界

| 边界 | quick | standard | extended |
| --- | ---: | ---: | ---: |
| 实际选择源数量 | 64 | 256 | 1024 |
| 全局候选数量 | 2048 | 8192 | 32768 |
| 每来源根候选数量 | 512 | 2048 | 8192 |
| 每容器组轮转候选数量 | 3 | 8 | 16 |
| 动作日志 payload | 128 MiB | 1 GiB | 4 GiB |
| 单源字节 | 8 MiB | 32 MiB | 128 MiB |

目录发现另受动作超时和 2/8/32 MiB 路径输出限制。达到任何边界都会进入 `BOUNDED_*`，而不是成功。

## 4. 验证状态

### 4.1 缺口复现

WSL2/kind 单节点实验已经证明：

- 测试事件同时存在于 Kubernetes API、`/var/log/containers` 与 `/var/log/pods`；
- v0.1.3 的容器目录对目标标记零命中；
- v0.1.3 仍报告 `SUCCESS / CONTAINER_BASELINE_CAPTURED`。

这只证明需要采集容器证据类别，不证明某个组件应有名称优先级。

### 4.2 已完成自动测试

当前测试覆盖：

1. 任意命名的多个容器在紧张预算下先各获得当前日志；
2. 单个容器的大量轮转日志不能挤占其他根的当前日志；
3. Kubernetes 链接与 Pod 实体按物理身份去重；
4. Docker 自定义数据根的 `json-file` 当前和轮转日志；
5. Docker `local` 与 Podman `k8s-file` 走同一原始证据引擎；
6. kubelet 自定义 `podLogsDir`；
7. journald、远程和禁用驱动的覆盖状态；
8. 精确 head/tail 和 payload 字节边界；
9. 不可读根、候选边界和 metadata 策略；
10. 采集器源码不存在案例或组件名称优先级。

### 4.3 已完成端到端验证

通用重构后的 kind 黑盒回归结果：

- 实验标记存在于 3 个采集产物；
- 2 个根、34 个候选、17 个唯一合格来源、17 个物理别名；
- 17 个来源全部采集，0 省略、0 失败，payload 413,940 字节；
- `scheduler=GENERATION_THEN_STABLE_GROUP_HASH`；
- `name_or_content_priority=DISABLED`；
- 容器动作 `SUCCESS / CONTAINER_BASELINE_AND_LOGS_CAPTURED`；
- trusted analyzer：`manifest_valid=true`、`offline_analysis_state=VALID`、`issues=[]`。

WSL 宿主机 Docker 适配器实测结果：

- 动态 data-root、每容器映射和 `json-file` 来源均成功；
- Docker 容器状态标准化为 `ACTIVE`，驱动为 `json-file`；
- `PER_CONTAINER_LOCAL_DRIVERS=PRESENT`；
- 1 个根、1 个候选、1 个成功来源，payload 57,928 字节；
- 容器 coverage 为 `COMPLETE`，trusted analyzer 验证 manifest 有效。

该 Docker 整包使用 5 秒动作边界，因此其它模块的全局 acquisition 为 `BOUNDED`；这不影响容器适配器的独立完整状态。旧的“把 CoreDNS 标为 HIGH”结果已经作废，不得作为新实现的验收依据。

## 5. 可复现实验环境

完整说明见 [`lab/wsl-kind/README.zh-CN.md`](lab/wsl-kind/README.zh-CN.md)。

```powershell
powershell -ExecutionPolicy Bypass -File S:\projects\LinuxIR-Collector\lab\wsl-kind\Start-WslLab.ps1
wsl -d Ubuntu-24.04 -- sh /mnt/s/projects/LinuxIR-Collector/lab/wsl-kind/create-lab.sh
wsl -d Ubuntu-24.04 -- sh /mnt/s/projects/LinuxIR-Collector/lab/wsl-kind/generate-dns-event.sh
wsl -d Ubuntu-24.04 -- python3 /mnt/s/projects/LinuxIR-Collector/tests/run_tests.py
```

实验域名不得替换为真实 DNSLog 域名，也不得在生产节点临时修改集群组件来制造流量。

## 6. 旧环境验收矩阵

关键环境仍包括 openEuler、Kubernetes 1.20.6、Docker、Cilium 和自定义 `/opt/docker` data-root，但验收维度改为通用能力：

1. 记录系统、架构、Kubernetes、运行时和 CNI 版本；
2. 记录运行时数据根、默认/每容器日志驱动和 kubelet `podLogsDir`；
3. 验证所有可读根都进入 `log_root_index.tsv`；
4. 验证任意命名的当前/轮转日志进入标准化候选目录；
5. 验证不同容器在小预算下公平获得当前和第一代轮转证据；
6. 验证 symlink、Docker LogPath 与物理文件不重复消耗 payload；
7. 验证权限、时间、输出、候选和字节限制全部显式降级；
8. 验证 trusted analyzer、manifest 与动作状态；
9. 记录包大小、动作耗时、候选数和选择数，用于校准 profile。

不在生产节点执行破坏性测试。真实验收只在外部登记 case ID、证据包路径和 SHA-256。

## 7. 换电脑继续

开发状态由 Git 分支、设计文档、测试和实验脚本承载；WSL 虚拟盘不是交接物。分支发布到私有 GitHub 后，在另一台电脑执行：

```powershell
git clone https://github.com/TruthNian/LinuxIR-Collector.git S:\projects\LinuxIR-Collector
Set-Location S:\projects\LinuxIR-Collector
git fetch origin
git switch develop/0.1.4-k8s-evidence
```

不要提交：

- `lab/wsl-kind/.state/`；
- `/tmp/linuxir-lab-evidence`；
- 真实事件包、SQLite、PCAP、样本；
- token、私钥、业务 IOC。

## 8. 后续增强项目

- Kubernetes 1.20.6 + Docker + Cilium + openEuler 兼容验收；
- openEuler、BusyBox、Ubuntu 既有回归矩阵；
- journald 结构化字段适配，当前主机日志模块只保存 rendered text；
- Podman rootless 多用户枚举策略；
- 远程日志驱动和 Kubernetes API 的显式授权适配器；
- 代码审阅与 profile 实测校准；
- 决定是否提升 schema/API；当前仍保持 15.3；

`0.1.4` 已作为新的稳定采集基线；以上项目属于后续能力增强，不得通过改写既有 release ID 或历史 tag 的方式交付。
