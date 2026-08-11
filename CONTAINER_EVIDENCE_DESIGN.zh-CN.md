# LinuxIR-Collector 通用容器证据采集框架设计

状态：v0.1.4 开发合同

适用范围：Linux 节点本地、只读、离线优先的容器与 Kubernetes 证据采集
最后更新：2026-08-08

## 1. 背景与问题定义

v0.1.3 的 `container_baseline` 只采集运行时列表、运行时信息和少量配置。真实事件证明：节点上已经存在于容器日志中的关键原始证据，可能完全没有进入证据包，而动作仍被标记为成功。

这个问题不能通过把某个产品名、域名、协议名或某次事件的 IOC 加入优先列表来解决。那样只能提高已知案例的命中率，并会让未知业务、改名组件和下一类事件继续落空。

本设计把问题重新定义为：

> 在未知发行版、未知运行时、未知工作负载名称和受限时间/空间条件下，发现节点上可获得的容器证据源；依据来源状态和证据代际进行与名称无关的公平调度；保留原始字节、来源身份和明确的覆盖缺口。

## 2. 设计目标

1. 通用性：选择策略不得依赖 CoreDNS、ONLYOFFICE、DNS、恶意家族、业务名或 IOC。
2. 证据优先：采集原始来源，不在采集端做恶意性判断或内容关键词筛选。
3. 自适应：根据实际存在的运行时、目录、日志驱动、工具和权限启用适配器。
4. 公平与高效：先覆盖不同容器的当前日志，再按代际轮转历史日志，避免单个容器耗尽预算。
5. 可审计：发现、去重、选择、跳过、截断、失败和委托覆盖都必须有账本。
6. 受控：保持 POSIX shell、只读、无容器内执行、无默认集群 API 请求、无公网请求。
7. 可扩展：新增运行时或来源只增加适配器，不修改通用调度与采集引擎。

## 3. 非目标

v0.1.4 不承诺：

- 进入容器、复制容器根文件系统或执行容器内命令；
- 默认调用 Kubernetes API、云厂商控制面或远程日志后端；
- 还原已被运行时删除或远程发送后本机不再保留的日志；
- 在采集端判断日志是否恶意；
- 声称支持无法在本地验证或无法形成覆盖账本的日志驱动。

远程日志驱动、集群 API 快照和容器文件系统保全属于后续独立适配器，必须显式启用并单独授权。

## 4. 分层架构

```text
运行时/编排适配器
  Kubernetes/CRI  Docker  Podman  CRI-O  containerd  host journal
              │ 只提交标准化根、候选源和能力状态
              ▼
标准化候选目录
  adapter/runtime/group/state/driver/generation/path/identity
              ▼
通用调度器
  当前源优先 → 代际轮转 → 稳定散列打散 → 全局边界
              ▼
通用原始证据引擎
  来源身份 → 物理去重 → 完整或精确 head/tail → 读取后身份
              ▼
覆盖账本
  root/candidate/source/adapter/coverage
```

### 4.1 适配器层

适配器只负责回答四类问题：

1. 此运行时或编排环境是否存在；
2. 可读取的日志根或来源在哪里；
3. 某个文件属于哪个容器组、当前代还是历史代；
4. 日志驱动或来源能力是已知、未知、委托还是不支持。

适配器不得读取日志内容来决定优先级，也不得按工作负载名称设置优先级。

### 4.2 标准化证据模型

最小逻辑关系为：

```text
adapter → runtime → scope/workload group → container source → generation → artifact
```

候选源字段：

| 字段 | 含义 |
|---|---|
| `candidate_id` | 本次采集内稳定编号 |
| `adapter` | 发现来源的适配器 |
| `runtime` | Docker、CRI、Podman 等运行时类别 |
| `root_id` | 来源根编号 |
| `group_key` | 容器/日志流分组的非语义稳定散列 |
| `state` | `ACTIVE/FAILED/STOPPED/UNKNOWN` 等可验证状态 |
| `log_driver` | `cri-file/json-file/local/k8s-file/journald/unknown` |
| `generation` | `CURRENT` 或 `ROTATED` |
| `generation_rank` | 当前为 0，历史代从 1 递增，未知代为较低优先级 |
| `source_path_hex` | 原始路径字节的十六进制表示 |
| `pre_identity` | 读取前身份 |
| `eligibility` | 是否进入调度队列以及原因 |

真实路径只保存在单独的 `*.source_path.raw` 定位文件中，控制 TSV 不直接嵌入未经验证的路径。

## 5. 发现与适配策略

### 5.1 Kubernetes 与 CRI

- 发现 `/var/log/containers` 链接和 `/var/log/pods` 原始日志；
- 从 kubelet 配置中发现非默认 `podLogsDir`，但默认路径始终作为独立候选验证；
- 当前日志和轮转日志均进入标准化目录；
- 通过物理身份去除 `/var/log/containers` 与 `/var/log/pods` 的别名重复；
- kubelet、containerd 和 CRI-O 的服务日志由主机日志模块覆盖，并在容器适配器账本中记录为委托覆盖，不伪装成文件日志已完整采集。

### 5.2 Docker

- 验证默认数据根，并通过 `docker info` 发现动态 `DockerRootDir`；
- 识别 `json-file` 当前与轮转文件；
- 识别 `local` 驱动的本地原始文件并按原始字节保全，不在采集端解码其内部格式；
- 采集 Docker 列表、信息和日志驱动上下文；
- `journald` 记录由主机日志模块委托覆盖；远程日志驱动标记为本机内容不可用。

### 5.3 Podman

- 验证 rootful 默认存储根；
- 通过当前调用上下文的 `podman info` 发现动态 graph root；
- 识别 `k8s-file`/文件型 `LogPath` 能落到的本地原始文件；
- journald 委托主机日志模块；
- 其他用户的 rootless Podman 若当前上下文不可见，明确记录 `ROOTLESS_CONTEXT_NOT_ENUMERATED`，不扫描全部用户主目录来制造高开销和误覆盖。

### 5.4 CRI-O 与 containerd

- Kubernetes 工作负载日志通过 CRI 标准路径和 kubelet `podLogsDir` 获取；
- 运行时配置和只读清单继续采集；
- 运行时服务日志委托主机日志模块；
- 不把 containerd 内部元数据目录当作应用日志目录进行盲目打包。

### 5.5 无运行时工具或权限不足

目录发现与运行时命令彼此独立。缺少 `docker`、`crictl`、`ctr`、`podman` 或 `journalctl` 时，仍尝试节点文件来源；每个不可用能力单独记账。

## 6. 与名称无关的调度算法

调度只使用可验证的状态和来源代际：

1. 当前且明确异常/重启的来源；
2. 其他当前来源；
3. 深度窗口内的第一代轮转来源；
4. 深度窗口内的第二代及后续轮转来源；
5. 修改时间未知但仍可读取的历史来源。

同一层级内使用 `group_key` 的稳定校验散列排序。结果因此可复现，但不会因为名称中包含某个产品、协议或安全关键词而提前。轮转源按 `generation_rank → group_key` 排序，使不同容器先各获得一代历史覆盖，再让某个容器获得更多代。

硬边界按以下顺序执行：

1. 全局动作时间；
2. 原始证据剩余预算；
3. 容器动作总字节；
4. 选择来源数；
5. 单来源字节和超时。

大规模目录发现本身也使用独立的时间、输出字节和候选数边界。达到边界必须返回 `BOUNDED_*`，不能返回完整成功。

## 7. 原始证据采集语义

通用引擎复用主机日志模块已经验证的能力：

- 读取前、读取后来源身份；
- 符号链接目标保全；
- 物理身份去重；
- 小文件完整复制；
- 大文件精确 head/tail；
- 单来源超时；
- 动作字节预算、全局原始证据预算和剩余空间检查；
- `CHANGED_DURING_READ`、弱身份和读取失败传播。

压缩或私有格式的轮转文件只作为原始字节保存，不在采集端解压。离线分析器可以在不改变原始证据的前提下增加解码器。

## 8. 输出与覆盖账本

容器证据目录至少包含：

- `log_root_index.tsv`：根路径发现、权限和适配器来源；
- `log_candidate_index.tsv`：所有已清点候选及标准化元数据；
- `log_source_index.tsv`：每个候选的最终选择和采集结果；
- `adapter_coverage.tsv`：适配器能力、委托、不支持和失败；
- `runtime_command_coverage.tsv`：补充运行时命令的独立状态、退出码和原始输出引用；
- `log_coverage.tsv`：动作级聚合覆盖。

动作级状态优先级：

```text
MATERIAL_PARTIAL/CHANGED > MATERIAL_BOUNDED_TIME > MATERIAL_BOUNDED_BYTES
> MATERIAL_BOUNDED_COUNT > SUCCESS_WITH_RUNTIME_INVENTORY_GAPS
> SUCCESS_WITH_DECLARED_GAPS > SUCCESS > EMPTY_VALIDATED
```

只有满足以下条件才能报告原始日志完整：所有已发现根完成清点；所有合格候选均未因边界省略；所有已选择来源均成功或按策略完整表示；没有未声明的文件适配器失败。运行时列表、状态等补充只读命令单独记账；它们失败时，如果原始文件日志已经完整，动作保持 `SUCCESS` 但使用明确的 `WITH_RUNTIME_INVENTORY_GAPS` detail。没有完整原始日志补偿时，命令失败仍必须传播为 `PARTIAL` 或相应边界状态。

## 9. 安全与隐私约束

- 所有适配器只执行只读命令；
- 不访问公网、不解析外部域名、不创建测试流量；
- 不进入容器、不重启服务、不改变日志轮转；
- 路径必须为绝对路径，拒绝控制字符和父目录穿越形式；
- 外部命令输出、stderr、目录发现和证据内容分别受限；
- TSV 仅保存受控枚举和十六进制路径，原始字符串放入独立 raw 文件；
- `SENSITIVE=metadata` 时只保留来源身份和账本，不复制日志正文。

## 10. v0.1.4 验收标准

### 10.1 静态约束

- 采集器代码中不存在 `coredns`、`core-dns`、`kube-dns`、案例域名或案例 IOC；
- 适配器不按容器名称、镜像名称或日志内容设置优先级；
- 生成脚本仍为 POSIX `/bin/sh`，不新增 Python/Perl/jq 运行时依赖。

### 10.2 单元与集成测试

- 任意命名的多个容器在紧张来源预算下先各获得当前日志；
- 一个容器拥有大量轮转文件时不能挤占其他容器的当前日志和第一代轮转日志；
- Kubernetes 链接与 Pod 原始文件按物理身份去重；
- Docker 动态数据根的 `json-file` 当前与轮转日志可采集；
- Docker `local`、Podman `k8s-file` 路径可被标准化登记；
- 超大来源产生精确 head/tail 和 `BOUNDED_BYTES`；
- 不可读根产生 `PARTIAL/ROOT_NOT_READABLE`；
- 目录清点超时、输出上限和候选上限均传播为覆盖缺口；
- 补充运行时命令失败在文件日志完整时保留成功附带缺口，在没有完整日志补偿时仍为 `PARTIAL`；
- 来源读取期间发生变化会提升动作状态；
- metadata 策略不复制正文；
- 全量现有测试通过，构建清单与生成物一致。

### 10.3 端到端回归

WSL/kind DNS 场景只作为一个黑盒回归：目标日志必须被采回，但实现中不得出现对 DNS/CoreDNS 的识别规则。另增加任意名称工作负载，证明相同预算下使用相同通用策略。

## 11. 迭代边界

v0.1.4 完成本地文件证据、适配器覆盖账本和公平调度。后续版本按相同接口扩展：

1. journald 结构化字段适配器，避免只保留渲染文本；
2. 显式授权的 Kubernetes API 快照适配器；
3. 远程日志驱动配置与可达性元数据适配器；
4. 容器挂载卷和应用自写日志的引用式选择器；
5. CRI-O、Podman rootless 和更多发行版的真实环境矩阵。

任何新增场景先转化为“缺失的证据类别、适配器能力或调度属性”，再进入框架；禁止直接增加产品名/IOC 特判。

## 12. 依据

- [Kubernetes 官方日志架构](https://kubernetes.io/docs/concepts/cluster-administration/logging/)：CRI 日志、默认 `/var/log/pods`、可配置 `podLogsDir`、kubelet/运行时 journald 行为。
- [Docker 官方日志驱动说明](https://docs.docker.com/engine/logging/configure/)：每容器日志驱动可能覆盖 daemon 默认值，`json-file`、`local`、`journald` 与远程驱动语义不同。
- [Docker journald 驱动说明](https://docs.docker.com/engine/logging/drivers/journald/)：容器 ID、名称、镜像等字段存在于 journal 元数据。
- [Podman 官方命令说明](https://docs.podman.io/en/latest/markdown/podman.1.html)：rootful/rootless graph root 不同，日志驱动和调用用户上下文会影响可见性。

实现不得把这些默认值误写成“唯一位置”；默认路径只是一个需要验证的适配器候选。
