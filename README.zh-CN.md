# Linux IR Collector 使用手册

**语言：** [English](README.md) | **简体中文**

Linux IR Collector 是一个“采集优先”的 Linux 失陷主机应急取证工具。现场脚本负责在明确的时间、数量和字节边界内保存事实证据，可信工作站上的离线分析器负责验证证据包、重建基础数据模型并报告证据质量。它不会仅凭一条 IOC 或一次扫描直接判定“是否中毒”。

当前产品版本、schema/API 版本、现场脚本文件名和发布状态以 [`RELEASE`](RELEASE) 与 [`dist/release_manifest.json`](dist/release_manifest.json) 为准。`dist` 中的单文件脚本是现场部署产物，不能手工修改。

正式开发计划见 [`DEVELOPMENT_PLAN.zh-CN.md`](DEVELOPMENT_PLAN.zh-CN.md)。计划以 `0.1.3` 为稳定基线，后续版本只由可复现的采集缺口触发，优先降低对目标机 shell 和用户态工具的依赖，不把自动分析作为当前阶段的核心目标。

当前容器证据开发状态、复现结果和旧环境验收矩阵见 [`CONTAINER_EVIDENCE_DEVELOPMENT.zh-CN.md`](CONTAINER_EVIDENCE_DEVELOPMENT.zh-CN.md)。
实现合同和扩展边界见 [`CONTAINER_EVIDENCE_DESIGN.zh-CN.md`](CONTAINER_EVIDENCE_DESIGN.zh-CN.md)。

## 1. 适用范围与安全边界

本工具适合对已获授权的 Linux 主机进行在线应急采集，重点覆盖：

- 运行中进程、主执行文件、可执行映射、文件描述符、socket 与 network namespace；
- 当前网络状态、路由、邻居、DNS/hosts 和内核网络表；
- 账号、SSH、PAM、sudo、用户 home、命令历史和用户级持久化；
- systemd、cron、init、profile、udev、tmpfiles、内核模块加载、`ld.so.preload` 等系统持久化位置；
- 安全、认证、审计、系统、内核、计划任务、包管理、云初始化及 native journal 日志；
- 挂载点清单、系统盘与 home 元数据、大数据盘的浅层元数据和结构性高风险文件候选；
- Docker、Podman、containerd/`ctr` 等容器运行时的只读基线，以及带名称无关调度和缺口原因的有界节点本地容器日志；
- deleted executable、memfd、临时目录执行文件及其它高价值候选的内容保全。

本工具不是磁盘镜像、内存镜像、Rootkit 检测器、网络流量回溯平台或应用专用取证套件。它不能保证发现所有恶意行为，也不能证明主机安全。以下情况仍需结合 EDR、NDR/防火墙、云控制面、离线磁盘、内存和业务日志：

- 内核、`/proc` 或主机常用命令已被高权限攻击者篡改；
- 恶意进程在采集前已经退出，且没有留下日志、持久化或文件痕迹；
- 恶意文件位于普通业务目录，文件名、权限、位置和运行状态均没有结构性异常；
- 需要恢复已删除文件、内存载荷、历史网络会话或应用内部操作；
- 需要确认自然人身份、攻击意图或完成法律意义上的归因。

现场脚本不联网、不安装软件、不执行采集到的程序、不主动绕过 EDR，也不会自动执行通过 `--toolbox` 或 `--probe` 提供的文件。采集过程仍会读取大量系统对象、调用本机只读命令并产生磁盘 I/O，可能触发 EDR 告警，因此应在授权、监控和容量可控的条件下运行。

## 2. 运行前准备

1. 确认主机、时间范围、输出位置和敏感数据采集范围已经获得授权。
2. 不要在采集前先杀进程、删除文件、清理日志或重启主机；这些操作会破坏最易消失的证据。
3. 优先以 `root` 运行。非 root 运行不会被脚本强制拒绝，但 `/proc`、日志、home、持久化和样本读取会产生大量 `DENIED` 或 `INCOMPLETE`，不能视为等价采集。
4. 选择一个已经存在、可写且容量足够的输出父目录。脚本会在其下创建新的证据目录、归档和可能的 recovery 目录，并拒绝覆盖同名路径。
5. 从可信管理终端获取当前 UNIX 秒数，尽量在获取后立即启动采集。目标主机时钟可疑时，不要在目标机上生成这个值。
6. 使用 `dist/release_manifest.json` 中的 SHA-256 核对实际部署脚本。该核对用于确认部署字节版本，不代表目标主机上的哈希工具一定可信。

可信 Linux 管理终端获取参考时间：

```sh
date -u +%s
```

可信 Windows PowerShell 获取参考时间：

```powershell
[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
```

目标机至少应具备 POSIX `sh`、可读的 `/proc` 和可写的输出文件系统；有界命令执行还要求 `sleep`、`dd` 和可执行的 shell `ulimit -f`。成功生成内部 manifest 需要可用的 `sha256sum` 或 OpenSSL SHA-256；生成 `.tar.gz` 还需要可用的 `tar` 与 `gzip`。其它命令缺失时，脚本会尽量使用可验证的降级路径，并把缺口写入能力矩阵、动作状态和证据缺口表。

## 3. 命令格式

```text
sudo sh collect_linux_ir_universal.sh [选项] OUTPUT_DIRECTORY
```

`OUTPUT_DIRECTORY` 是输出父目录，不是最终证据目录。它必须在运行前存在且可写，并且整条命令只能提供一个输出父目录。

下文假设已经把当前 release 的现场脚本复制到目标机，并命名为 `/var/tmp/collect_linux_ir_universal.sh`。重命名不会改变脚本内容，但仍应在执行前核对 SHA-256。

## 4. 参数完整说明

| 参数 | 是否必需 | 默认值 | 含义 |
| --- | --- | --- | --- |
| `--profile quick\|standard\|extended` | 否 | `standard` | 选择资源包络。三个 profile 都运行核心证据域，只改变时间、数量和字节上限。 |
| `--asset-label ID` | 是 | 无 | 资产标识，会进入 collection ID 和文件名。只允许字母、数字、点、下划线和短横线。 |
| `--case-id ID` | 是 | 无 | 事件或工单标识。字符限制与 `--asset-label` 相同。 |
| `--lookback-days N` | 否 | `30` | 近期日志窗口，主要用于 rendered journal。允许非负整数。 |
| `--deep-lookback-days N` | 否 | `180` | 轮转日志和历史日志源的最深选择窗口，必须大于或等于 `--lookback-days`。 |
| `--alert-time TEXT` | 否 | 空 | 保存操作员提供的告警时间原文，仅作为上下文，不参与时间过滤或自动推断。 |
| `--reference-epoch N` | 否 | 空 | 启动时可信管理端的非负 UNIX 秒数。用于包名时间、日志窗口、时钟偏移/可信度记录和 receipt。目标机时钟可疑时强烈建议提供。 |
| `--global-timeout N` | 否 | 由 profile 决定 | 采集动作阶段的总截止时间，单位秒，必须为正整数。封存阶段另有独立的有界超时。 |
| `--action-timeout N` | 否 | 由 profile 决定 | 单个采集动作的默认上限，单位秒。部分子命令还会使用更小的专用上限。 |
| `--per-root-timeout N` | 否 | 由 profile 决定 | 每个 home 与每个文件系统 root 的元数据遍历上限，单位秒。文件候选发现仍使用独立的 profile 时间/数量预算。 |
| `--raw-budget-mb N` | 否 | 由 profile 决定 | 现场证据工作目录的原始字节预算，单位 MiB。整数 `0` 虽可解析，但实际采集不应使用。每次主要证据写入会按“原始预算剩余值”和“文件系统可用空间减去封存保留空间”的较小值动态收紧；该参数不会提高 profile 的归档最大值。 |
| `--sample-budget-mb N` | 否 | 由 profile 决定 | 所有保全样本的总字节预算，单位 MiB。它不会提高 profile 的单样本上限。 |
| `--sensitive metadata\|forensic\|full` | 否 | `forensic` | 控制日志、历史、持久化内容和进程环境等敏感证据的保全级别。 |
| `--ioc VALUE` | 否 | 无 | 添加一个 IOC，可重复使用。单值最大 4096 字节，不允许换行。 |
| `--ioc-file FILE` | 否 | 无 | 加载文本 IOC 文件，一行一个值，最大 4 MiB。可与多个 `--ioc` 同时使用。 |
| `--toolbox PATH` + `--toolbox-sha256 HASH` | 否 | 无 | 两个参数必须成对提供；PATH 必须是可读普通文件，HASH 必须是 64 位十六进制 SHA-256。脚本只核验并记录，不复制、不执行，也不把它当作缺失命令的替代品。 |
| `--probe PATH` + `--probe-sha256 HASH` | 否 | 无 | 输入要求与 toolbox 相同，只核验并记录，不执行。 |
| `--no-archive` | 否 | 关闭 | 不创建外层 `.tar.gz`、receipt 和外部 `.sha256`，保留带内部 `SHA256SUMS` 的目录证据；分析器会把目录判为 `UNSEALED`。 |
| `--no-host-advisory` | 否 | 关闭 | 已弃用的兼容参数。为避免证据遗漏，它不会关闭候选晋级或采集；使用时只会记录兼容请求并产生告警。不要在新流程中使用。 |
| `-h`、`--help` | 否 | 无 | 显示现场脚本内置帮助并退出。 |

### Profile 默认资源包络

下表列出最常影响现场时长和包大小的默认值。实际生效值会写入 `00_case/effective_policy.tsv`。

| 项目 | quick | standard | extended |
| --- | ---: | ---: | ---: |
| 采集动作总超时 | 900 秒 | 3600 秒 | 10800 秒 |
| 单动作默认超时 | 120 秒 | 300 秒 | 900 秒 |
| home/文件系统每 root 元数据超时 | 60 秒 | 180 秒 | 600 秒 |
| 原始证据预算 | 1 GiB | 8 GiB | 32 GiB |
| 样本总预算 | 512 MiB | 4 GiB | 16 GiB |
| 单样本上限 | 256 MiB | 1 GiB | 4 GiB |
| 容器日志源数量 | 64 | 256 | 1024 |
| 容器日志动作 payload | 128 MiB | 1 GiB | 4 GiB |
| 每 root 文件候选上限 | 128 | 512 | 2048 |
| 每 root 实际保全上限 | 24 | 96 | 384 |
| 外层归档最大值 | 2 GiB | 16 GiB | 64 GiB |

- `quick` 适合资源受限设备或需要尽快保全易失证据的场景，更容易出现 `BOUNDED_*`。
- `standard` 是大多数服务器的推荐起点。
- `extended` 适合“尽量一次采足”、主机容量和业务窗口充足的场景；它只是扩大同一套采集的资源包络。

原始证据预算与封存保留空间是两个独立约束：脚本不会从原始预算中重复扣除封存保留空间，而是按 `min(原始预算剩余值, 文件系统可用空间 - 封存保留空间)` 决定下一次主要写入的最大值。若剩余空间无法可靠测量、预算已经耗尽或某个绕过正常写入路径的动作导致事后复核失败，当前动作会降级为 `BOUNDED_BYTES`/`PARTIAL`，并停止后续非验证采集动作；不会继续把结果声明为完整成功。

### Sensitive 模式

| 模式 | 主要行为 |
| --- | --- |
| `metadata` | 日志、持久化对象和 home 敏感锚点以身份/元数据为主；不保全 shell/history 内容，也不生成 rendered journal。核心进程和网络证据仍会采集。 |
| `forensic` | 推荐默认值。按字节上限保全日志、持久化对象、SSH/用户锚点和常见 history 内容，但不采集高价值进程的完整环境变量。 |
| `full` | 包含 `forensic`，并对 Tier A 或 IOC 晋级进程保全 `/proc/PID/environ`。仅在敏感数据授权明确时使用。 |

`restricted/` 只是包内的敏感证据分区，不是加密区，也不会从归档中排除。现场脚本使用 `umask 077` 限制新文件权限，但下载后的证据仍应存放在受控位置。

## 5. IOC 文件与匹配语义

IOC 不必使用 TSV。推荐使用纯文本，一行一个精确值：

```text
203.0.113.50
example-c2.invalid
/tmp/suspicious.bin
```

注意：

- 空行会忽略；当前格式不定义注释行，`# comment` 会被当成 IOC；
- `--ioc-file` 可直接读取 Linux LF 或 Windows CRLF，解析时会移除每行末尾的一个 CR，同时在 `04_operator_context/iocs_supplied.raw` 中逐字节保留原文件；其它行首、行尾空格仍是值的一部分；
- IOC 使用固定字符串匹配，主要检查采集时仍在运行的进程 `cmdline` 和主执行文件链接目标，用于提高进程事务与样本保全优先级；
- IOC 不是全盘内容扫描规则，也不会替代离线日志、文件和网络分析；
- 没有 IOC，或提供的 IOC 与本机实际 IOC 不一致时，deleted executable、memfd、临时目录执行、可执行映射、持久化位置和结构性文件候选发现仍会运行。

## 6. 现场命令示例

### 6.1 标准模式，无已知 IOC

先创建专用输出父目录。下面的 epoch 只是语法示例，现场必须替换为可信管理终端刚生成的当前值。

```sh
sudo mkdir -p -m 700 /var/tmp/linux-ir-output

TRUSTED_REFERENCE_EPOCH=1785974400
sudo sh /var/tmp/collect_linux_ir_universal.sh \
  --profile standard \
  --asset-label 'server-a' \
  --case-id 'IR-20260806-001' \
  --lookback-days 30 \
  --deep-lookback-days 180 \
  --reference-epoch "$TRUSTED_REFERENCE_EPOCH" \
  --sensitive forensic \
  /var/tmp/linux-ir-output

collector_rc=$?
printf 'collector_rc=%s\n' "$collector_rc"
```

### 6.2 Extended 模式，同时使用 IOC 文件和直接 IOC

```sh
TRUSTED_REFERENCE_EPOCH=1785974400
sudo sh /var/tmp/collect_linux_ir_universal.sh \
  --profile extended \
  --asset-label 'server-b' \
  --case-id 'FW-20260806-001' \
  --lookback-days 30 \
  --deep-lookback-days 180 \
  --reference-epoch "$TRUSTED_REFERENCE_EPOCH" \
  --sensitive full \
  --ioc-file /root/ir/iocs.txt \
  --ioc 'another-indicator.invalid' \
  /var/tmp/linux-ir-output
```

### 6.3 资源受限或 BusyBox 设备

如果当前会话已经是 root，不需要再使用 `sudo`：

```sh
mkdir -p -m 700 /tmp/linux-ir-output

TRUSTED_REFERENCE_EPOCH=1785974400
sh /tmp/collect_linux_ir_universal.sh \
  --profile quick \
  --asset-label 'embedded-01' \
  --case-id 'IR-20260806-EMBEDDED' \
  --lookback-days 14 \
  --deep-lookback-days 30 \
  --reference-epoch "$TRUSTED_REFERENCE_EPOCH" \
  --global-timeout 600 \
  --action-timeout 60 \
  --per-root-timeout 30 \
  --raw-budget-mb 256 \
  --sample-budget-mb 128 \
  --sensitive forensic \
  /tmp/linux-ir-output
```

### 6.4 只保留目录证据

```sh
TRUSTED_REFERENCE_EPOCH=1785974400
sudo sh /var/tmp/collect_linux_ir_universal.sh \
  --profile standard \
  --asset-label 'server-a' \
  --case-id 'IR-20260806-DIR' \
  --reference-epoch "$TRUSTED_REFERENCE_EPOCH" \
  --sensitive forensic \
  --no-archive \
  /mnt/evidence
```

`--no-archive` 的正常退出码是 `20`。目录可以由可信分析器验证内部 manifest，但它没有外层归档提供的封存边界，最终 `seal_state` 会是 `UNSEALED`。

## 7. 脚本实际采集什么

### 7.1 案件、时钟和能力信息

- invocation、case ID、asset label、profile、时间窗口、IOC 数量和实际策略；
- 目标机 realtime、monotonic、时区、参考时间偏移和时钟可信状态；
- 本机命令存在性、工具对象身份、功能探测、归档和 manifest 后端；
- supplied toolbox/probe 的期望与观测 SHA-256，仅记录不执行；
- 每个动作的开始、结束、退出状态、stdout/stderr、输出计数、预算检查点和证据缺口。
- 命令 stderr 使用独立的 64 KiB 诊断上限；超出时继续排空以保留目标真实退出码，并在证据中写入 `IR_STDERR_TRUNCATED=YES` 或 `.truncated` sidecar。

### 7.2 易失进程与网络证据

- `/proc/PID` 中的 stat、status、cmdline、comm、cgroup、loginuid、maps、limits、I/O 等原始对象；
- boot ID、PID 与 start ticks 组合的进程身份，及采集前后变化状态；
- `/proc/PID/exe` 目标、身份 provider/strength、deleted、memfd、临时路径和映射特征；
- 进程 FD、socket inode、network namespace 以及高优先级进程的 pre/post FD 与网络表微事务；
- `/proc/net/tcp*`、UDP、raw、UNIX socket、route、ARP、netlink、sockstat 等内核表；
- `ip`、`ss` 的可用参数变体、地址、路由、规则、邻居和当前 socket 输出。

### 7.3 样本与文件保全

- 对高价值进程优先尝试保全主执行文件和可执行映射；
- 对文件系统结构性候选建立确定性、按 root 公平的调度表；
- 复制前后记录来源身份，检测读取期间的变化、竞争、拒绝、时间和字节边界；
- 完整样本按 SHA-256 内容寻址保存到 `03_samples/sha256/<sha256>.bin`，并通过 source、lifecycle、identity 和 content binding 表描述来源关系；
- 不会执行样本，也不会因为哈希命中自动宣布其恶意。

### 7.4 账号、home 与持久化

- `/etc/passwd`、group、login.defs、shells、nsswitch、PAM、sudo、SSH 客户端/服务端配置；
- root、活动用户、`/home/*` 和交互式用户的 home 元数据；服务账号至少保留关键锚点决策；
- authorized_keys、SSH config/known_hosts、shell profile、用户 systemd、autostart 和常见 history；
- systemd system/user unit、generator、transient unit、cron/anacron/at、init/rc、profile/environment、udev、tmpfiles、modules-load、modprobe、sysctl、`ld.so.preload`、PAM、sudo、SSH、NetworkManager dispatcher、MOTD、OpenRC/runit/s6 等位置；
- 每个持久化来源和对象都有路径 locator、身份、选择结果、表示方式和缺口原因。

### 7.5 日志、内核与容器

- auth/secure、messages/syslog、audit、kern、cron、mail、wtmp/btmp/lastlog、accounting、防火墙、包管理、cloud-init、boot 等活动与轮转日志；
- native journal 文件及在非 `metadata` 模式下生成的限定窗口 rendered journal；
- `/proc/modules`、内核 cmdline、mountinfo、文件系统、LSM/lockdown 和相关 sysctl；
- 可用时采集 `lsmod`、BPF、`tc`、nftables、iptables/ipset 的只读输出；
- 可用时采集 Docker、Podman、`ctr`、`crictl` 状态和常见容器配置位置；
- 从 `/var/log/containers`、`/var/log/pods` 和 kubelet 自定义 `podLogsDir` 采集节点本地 Kubernetes/CRI 日志；当前源先于轮转源，选择不使用工作负载名称或日志内容；
- 从 Docker 实际 data-root、`/var/lib/docker` 或常见 `/opt/docker` 布局采集 `json-file` 与 `local` 原始日志，并采集当前 Podman 上下文的 `k8s-file` 来源；
- 稳定 group 散列、每根候选配额和每组轮转配额防止单个工作负载耗尽来源预算；数量、单文件、动作 payload、全包预算、剩余空间、发现输出和时间限制彼此独立；
- `log_root_index.tsv`、`log_candidate_index.tsv`、`log_source_index.tsv`、`adapter_coverage.tsv`、`runtime_command_coverage.tsv` 与 `log_coverage.tsv` 记录发现、身份、调度、表示、产物、别名、委托来源、补充运行时命令结果以及所有有界、不支持、不可用或失败原因；补充命令失败不会覆盖完整的原始文件日志结论。

### 7.6 文件系统覆盖与大数据盘策略

脚本不会对所有挂载点进行无界的全内容复制。它根据 `/proc/self/mountinfo` 对 root 分类并使用不同策略：

- 系统文件系统：在同一文件系统边界内采集较广的 NUL 安全元数据，并显式排除当前证据输出目录与 recovery；结构性候选搜索会另外避开伪文件系统、home、`/var/lib` 和 `/var/cache` 等批量树，home 由专用模块逐用户覆盖；
- home：逐个用户 root 采集元数据和关键账号/持久化锚点，受每 root 时间和字节上限控制；
- 本地大数据盘或未知本地挂载：元数据默认只到深度 2，结构性候选搜索默认只到深度 4；
- `/tmp`、`/var/tmp`、`/dev/shm`、`/run` 等 transient 挂载：优先发现可执行文件、ELF 和脚本候选；
- NFS、CIFS、SSHFS 等远程挂载及 proc/sysfs/cgroup 等虚拟挂载：默认只保留挂载清单，不进行深度遍历；
- 所有 root 仍受总时间、动作时间、每 root 时间、元数据字节、候选数量、实际保全数量和整包字节预算共同限制。

因此，大容量数据盘不会仅因容量大而无限运行；海量小文件仍可能使某个 root 达到时间或数量边界，此时脚本会写入 `BOUNDED_TIME`、`BOUNDED_COUNT` 或 `BOUNDED_BYTES`，而不是把截断伪装成完整成功。不要为了“扫完所有盘”盲目把 `--per-root-timeout` 和预算调得极大。

## 8. 并发与主机扰动

独立证据动作默认串行执行，不会同时并发扫描多个大目录。单个动作内部可能使用管道、watchdog、压缩进程或受控辅助进程来实现硬超时、字节限制和进程组清理。这些辅助并发不等于多线程全盘扫描。

串行设计减少 I/O 争用和跨动作时间关系混乱，但不能消除业务影响。生产主机应监控 CPU、I/O、剩余空间和 EDR 告警；如果业务窗口很短，先用 `quick` 保全易失证据，再根据 `evidence_gaps.tsv` 决定是否补充，而不是在第一次运行中使用无界命令。

## 9. 输出结构

正常归档模式会保留证据目录，并在同一输出父目录生成归档、receipt 和外部 SHA-256：

```text
OUTPUT_DIRECTORY/
├── ir_linux_ASSET_TIMESTAMP/
│   ├── 00_case/
│   ├── 01_raw/
│   ├── 02_host_advisory/
│   ├── 03_samples/
│   ├── 04_operator_context/
│   ├── analyzer_requirements/
│   ├── restricted/
│   ├── 99_diagnostics/
│   ├── README.txt
│   └── SHA256SUMS
├── ir_linux_ASSET_TIMESTAMP.tar.gz
├── ir_linux_ASSET_TIMESTAMP.tar.gz.receipt.json
├── ir_linux_ASSET_TIMESTAMP.tar.gz.sha256
└── .linux-ir-recovery-ir_linux_ASSET_TIMESTAMP/    # 仅在进程原始树成功压缩并迁移副本时出现
```

主要目录含义：

- `00_case/`：调用参数、实际策略、能力矩阵、动作状态、缺口、覆盖、保全需求/结果、pre-seal invariants 和主机侧完整性状态；
- `01_raw/`：进程、网络、内核、账号、持久化、日志、文件系统、容器和每动作原始输出；
- `02_host_advisory/`：基于结构信号的候选发现、排序和优先级事务，不是恶意判决；
- `03_samples/`：内容寻址样本和来源/生命周期/绑定表，按恶意样本对待；
- `04_operator_context/`：原始 IOC、alert time 和 reference epoch；
- `restricted/`：history、用户锚点、进程环境等敏感证据；
- `99_diagnostics/`：命令 stderr、范围决策、边界状态、降级和封存失败细节；其中 `prior_evidence_roots.tsv` 记录本轮发现的历史 Linux IR 证据根目录及验证结果，`prior_evidence_state.raw` 保存探测边界状态；
- `SHA256SUMS`：包内文件 manifest；
- 外部 `receipt.json`：归档名、归档 SHA-256、字节数、pre-seal 状态和期望采集器退出码；
- 外部 `.sha256`：便于人工工具核对的归档摘要。

### 9.1 历史证据包的重复采集控制

脚本可能在临时目录、用户目录或其它挂载盘中遇到以前生成的 Linux IR 证据包。历史包里的 ELF、脚本和内容寻址样本本身并不等同于本轮主机上的新恶意文件；如果每次都把它们重新当作现场候选，会浪费候选配额、延长采集时间，并掩盖真正的现场对象。

因此，候选发现阶段会对目录名不敏感地探测历史证据根目录，并对其控制面、清单、固定采集器副本、文件集合和根目录身份做严格校验：

- `VERIFIED`：完整验证通过。清单声明的历史派生文件只记录为抑制计数，不进入本轮文件候选和样本保全；
- `REJECTED`：任一校验失败、工具不可用、路径发生变化或权限边界不满足。脚本立即回退为正常扫描，不把该目录当作可信历史包；
- 探测超时、达到边界或无法判定时同样 fail-open，剩余路径继续正常扫描。

这不是恶意判定，也不是对目录的永久排除。历史包中未被清单声明的新文件、额外 ELF、脚本或篡改内容仍会正常进入候选发现。请在分析工作站查看 `99_diagnostics/prior_evidence_roots.tsv`，结合 `candidate_state` 中的 `suppressed` 数量判断本轮是否发生了重复证据抑制。该机制依赖主机本地控制面和 DAC 保护，不能抵抗已经完全控制 root 的攻击者伪造整套证据包；需要抵抗此类伪造时，应增加外部签名信任锚。

## 10. 外部 process raw recovery

运行中进程的 `/proc/PID` 原始对象最初以普通松散文件采集。归档模式下，脚本可能把完整进程原始树写入包内未压缩的 `01_raw/volatile/process_raw_full.tar`，并在发布前验证成员数和 tar 内容比较。`status.raw`、`cmdline.raw` 和 `link_exe.raw` 仍保留为包内直接权威引用。

即使主机 tar 自检通过，也不能仅依赖失陷主机上的同一个工具来证明可以不可逆删除原件。因此，其它松散进程原始文件不会被删除，而会原子迁移到输出父目录下的隐藏 sibling：

```text
.linux-ir-recovery-<collection_id>/01_raw/volatile/processes/
```

处理规则：

1. 不要在目标机采集完成后立即删除 recovery。
2. 先把 `.tar.gz`、`.receipt.json` 和 `.sha256` 下载到可信工作站。
3. 使用匹配 release 的分析器执行 `verify`，确认外层归档、包内 manifest、schema、不变量和 process raw bundle 均通过。
4. 只有验证通过并确认不再需要目标机回退副本后，才人工核对并清理 recovery 的精确路径。
5. 如果 verify 失败、归档下载损坏或 process raw bundle 无效，保留 recovery 和证据目录用于补救，不要重新运行清理命令覆盖现场。

使用 `--no-archive` 时不会进行这项进程树压缩，松散文件保留在证据目录内，通常不会创建外部 recovery。

## 11. 现场退出码

| 退出码 | 含义 | 后续动作 |
| ---: | --- | --- |
| `0` | 外层归档、receipt 和 SHA-256 已生成；主机侧状态满足 `READY_FOR_ANALYSIS`。 | 仍必须下载并用可信分析器验证。它不代表主机无感染。 |
| `10` | 归档已生成且可分析，但存在明确的采集缺口、身份降级、动作失败或时间/数量/字节边界。 | 查看 `action_runs.tsv`、`evidence_gaps.tsv` 和分析器 issues，决定是否补采。 |
| `20` | 显式使用 `--no-archive`，或外层归档/receipt 生成失败；目录证据和内部 manifest 通常仍保留。 | 保护目录和 recovery；在可信工作站验证目录，必要时使用安全传输或重新封装。 |
| `2` | 参数、前置条件、初始化或 manifest/finalize 出现致命错误。 | 查看终端错误和已经生成的 `99_diagnostics/`；不要假定已有完整证据包。 |
| `130` | 收到 HUP/INT/TERM 并中止。 | 保留部分目录，记录中止时间；根据现场状态决定是否重新采集。 |

退出码描述的是采集与封存质量，不是感染结论。`0` 不能证明安全，`10` 也不等于“脚本无用”。

## 12. 下载证据

采集结束时终端会打印实际 archive、receipt、SHA-256 和 recovery 路径。建议复制准确文件名，不使用可能匹配多轮采集结果的宽泛通配符。

普通 OpenSSH：

```sh
scp root@HOST:/var/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz .
scp root@HOST:/var/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.receipt.json .
scp root@HOST:/var/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.sha256 .
```

老旧 BusyBox 没有 `sftp-server` 时，现代 OpenSSH `scp` 需要强制旧 SCP 协议：

```sh
scp -O root@HOST:/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz .
scp -O root@HOST:/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.receipt.json .
scp -O root@HOST:/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.sha256 .
```

大包优先使用支持断点续传的受控 `rsync`/SFTP/文件传输平台，不建议使用存在 4 GiB 限制或缺乏完整性校验的终端 `sz` 流程。下载完成前不要删除目标机上的证据目录或 recovery。

## 13. 可信工作站离线验证与分析

分析器只需要 Python 标准库。必须从与证据 schema 匹配的 release bundle 运行，不要使用证据包里的任何脚本或程序。

### 13.1 验证归档和传输

Windows PowerShell：

```powershell
cd D:\Projects\LinuxIR-Collector

$Evidence = 'D:\Evidence\ir_linux_ASSET_TIMESTAMP.tar.gz'
$Receipt = "${Evidence}.receipt.json"
$VerifyJson = 'D:\Evidence\verify_ASSET_TIMESTAMP.json'

python .\analyzer\ir_analyze.py verify `
  "$Evidence" `
  --receipt "$Receipt" `
  --json-output "$VerifyJson"

$LASTEXITCODE
```

不提供 receipt 时仍会验证归档结构、schema、manifest 和跨表不变量，但 `transport_state` 会保持 `NOT_VERIFIED`。目录证据也可以作为 `evidence` 验证，但不要给目录传 archive receipt；有效目录会得到 `seal_state: UNSEALED` 和 `disposition: DIRECTORY_ONLY_UNSEALED`。

### 13.2 建立离线分析目录

`--output` 必须是尚不存在的新目录：

```powershell
$Analysis = 'D:\Evidence\analysis_ASSET_TIMESTAMP'

python .\analyzer\ir_analyze.py analyze `
  "$Evidence" `
  --receipt "$Receipt" `
  --output "$Analysis"

$LASTEXITCODE
```

正常输出包括：

- `validation.json`：完整验证状态、计数和 issues；
- `case.sqlite`：基础规范化案件模型；
- `reports/summary.md`：便于人工阅读的验证与计数摘要；
- `normalized/`：为后续规范化输出预留的目录。

若 archive/schema/seal/transport 存在不安全错误，`analyze` 默认拒绝继续。`--analyze-invalid-as-untrusted` 只用于在副本上进行人工抢救，它不会恢复证据可信度，也不能把 invalid 包变成有效证据。

### 13.3 显式导出一个样本

只有验证无 error 的证据源才能导出样本。输出文件按 SHA-256 命名，已有同名文件时分析器会拒绝覆盖：

```powershell
python .\analyzer\ir_analyze.py export-sample `
  "$Evidence" `
  --receipt "$Receipt" `
  --sha256 '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef' `
  --output 'D:\Evidence\isolated_samples'
```

导出的对象可能是正在使用的恶意程序。应放在隔离、不可执行、受访问控制的分析环境中，不能双击或直接运行。

### 13.4 分析器退出码

| 命令 | `0` | `1` | `2` |
| --- | --- | --- | --- |
| `verify` | 没有 error | 完成验证但存在 error | 参数、I/O 或 archive 安全错误导致命令失败 |
| `analyze` | 建模完成且没有 error | 建模完成但验证结果仍有 error | invalid 证据被拒绝，或参数/I/O 失败 |
| `export-sample` | 样本已校验并导出 | 不使用 | 证据无效、SHA-256/路径错误、目标冲突或导出失败 |

## 14. 如何判读结果

优先按以下顺序查看：

1. 可信分析器输出的 `seal_state`、`transport_state`、`disposition` 和 `issues`；
2. `00_case/evidence_integrity_state.json`：目标机在封存前声明的 acquisition/sample/advisory 状态；这是主机侧视图，不是最终验证结论；
3. `00_case/action_runs.tsv`：每个采集动作的终态，重点关注 `ERROR`、`PARTIAL`、`DENIED`、`UNSUPPORTED`、`CHANGED_DURING_READ`、`INTERFERED` 和 `BOUNDED_*`；
4. `00_case/evidence_gaps.tsv`：未采、未完成、竞争变化、权限不足和预算边界；
5. `00_case/preseal_invariants.tsv` 与 `00_case/preservation_results_reconciled.tsv`：跨证据关系和每项保全需求的终态；
6. `00_case/coverage_by_root.tsv`、`99_diagnostics/local_mount_roots.tsv` 和 `99_diagnostics/home_scope_decisions.tsv`：home、系统盘、大数据盘、远程盘和虚拟挂载的实际覆盖；
7. `01_raw/volatile/process_raw_compaction.tsv`：进程原始树是否完整进入 bundle、是否创建 recovery、是否存在 relocation failure；
8. `01_raw/logs/source_index.tsv`、持久化对象表、样本 source/lifecycle/binding 表和候选调度表：判断具体对象是完整、HEAD/TAIL、metadata-only、bounded 还是失败。

常见 disposition：

- `READY_FOR_ANALYSIS`：结构、manifest 和关键不变量有效，且没有导致降级处置的缺口；不代表未感染。
- `ANALYZE_WITH_GAPS`：证据仍可分析，但必须在结论中说明缺口或边界。
- `DIRECTORY_ONLY_UNSEALED`：目录内部可验证，但没有不可变外层归档边界。
- `REJECT_OR_MANUAL_SALVAGE`：archive、schema、seal 或 transport 存在不安全错误，只能在副本上人工抢救，不能当作正常证据使用。

Receipt 和 `.sha256` 由目标机生成，不是数字签名，也不能证明目标机内核或命令没有欺骗采集器。它们的主要用途是把下载后的 archive 与现场生成时的摘要绑定；更高保证需要独立可信采集链、签名、EDR/网络侧证据或离线镜像。

## 15. 构建与发布维护

项目维护者可在 Windows PowerShell 中构建并运行不依赖 Linux `/proc` 的测试：

```powershell
cd D:\Projects\LinuxIR-Collector
python .\build\build_release.py
python .\tests\run_tests.py
```

完整契约测试必须在 Linux 上运行；Windows 主机可直接使用 WSL：

```powershell
wsl -e sh -lc "cd /mnt/d/Projects/LinuxIR-Collector && python3 tests/run_tests.py"
```

GitHub Actions 会在 Ubuntu 上重复执行 shell 语法检查、确定性构建和完整测试。Windows 上显示为 `skipped` 的 POSIX `/proc`、进程组或 shell 故障注入测试，不能代替这一步。

构建脚本根据 `RELEASE`、schema 和模块源码生成 `dist` 现场脚本及 `release_manifest.json`。禁止直接编辑生成后的现场脚本。发布前至少应确认：

- `RELEASE`、包内 schema、collector/analyzer API 和产物文件名一致；
- `dist/release_manifest.json` 中的 SHA-256 与最终部署文件一致；
- shell 语法、自动化测试和可信工作站 analyzer 测试通过；
- 源码仓库不包含现场证据包、密码、私钥、token、真实 IOC 敏感清单或导出的恶意样本。
