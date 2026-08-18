# Linux IR Collector 正式开发计划

计划版本：`3.0`

日期：`2026-08-19`

当前稳定基线：`0.1.4`

当前主开发线：`0.2.x Web 应用执行与部署证据`

核心调查用途：`文件型 WebShell 发现、采集、保全、离线分析与关联取证`

后续候选线：`0.3+ 可信静态核心、主动运行时取证、离线介质与带外交接`

## 1. 决策摘要

1. `0.1.4` 继续作为可投入真实事件的稳定采集基线；`0.2.x` 不回写或重解释已经发布的 `0.1.4` 证据合同。
2. WebShell 保持当前最高开发优先级，但工程目标不定义为“多命中恶意规则”，而定义为：在可说明的范围、观察时刻和信任等级内，重建 Web 应用的执行映射、部署文件、请求日志、运行关系和证据缺口。
3. `0.2.x` 优先解决 PHP/JSP 文件型 WebShell，同时让 CGI、Perl、Python、Ruby、Shell 等由服务器明确映射为可执行处理程序的源文件进入同一通用证据模型。
4. 用户已经确定内容策略：在操作员明确授权、严格资源预算和有效执行映射范围内，服务器可执行源文件必须保存完整内容，不能只保留目标机哈希、头尾片段或选择性样本。
5. “必须保存完整内容”是一项覆盖合同，不是无界扫描许可：只有完整内容已经保全并通过绑定校验的对象才计入内容覆盖；因时间、空间、数量、权限、竞争或文件大小未完整保存的对象必须登记为未覆盖，不能被分析器视为已经检查。
6. 现场采集器继续保持只读、离线优先、不执行候选代码、不主动触发网站行为、不访问公网威胁情报、不自动隔离或删除对象。
7. 原始证据与派生分析永久分离：目标侧证据包封存后不可被离线分析修改；WebShell 候选、基线差异和时间线输出进入独立分析目录，并绑定源证据包、规则、基线、工具和配置的哈希与版本。
8. 配置文件是可能被攻击者控制的发现输入，不是采集授权；目标机提供的时间、文件身份、哈希和命令输出是来源声明，不自动等于独立可信事实。
9. `0.2.x` 采用纵向交付：每个小版本至少完成一个具体技术栈从发现、采集、封存、可信验证到离线候选输出的闭环，不发布只有框架或横向占位能力的版本。
10. 容器文件系统不是末期补丁。宿主机、容器合并视图、bind mount、local volume 和运行时快照从第一个纵向版本开始使用同一证据语义；后续版本只扩展更多运行时和视图类型。
11. 已确认会造成错误证据绑定、静默漏采、封存污染、安全问题或严重兼容性故障的 P0 问题可以中断功能开发；普通增强项不得挤占 Web 应用证据主线。
12. 本次只修改计划文档，不修改采集器、分析器、schema 或发布产物，因此不重复运行未受影响的 `0.1.4` 基线测试。

## 2. 第一性原理

### 2.1 最终目标是支持调查决策

采集数量、规则命中率和候选数量都不是最终目标。真正目标是让调查人员能够基于可追溯证据回答：

- 目标主机在什么观察范围内存在何种 Web 工作负载；
- 哪些 URI 或部署路径可以到达哪些服务器端执行处理器；
- 某个现场文件的完整字节是否已被保全，它与哪个路径、文件系统视图和观察时刻绑定；
- 它是否偏离经过认证且版本匹配的授权发布；
- 日志究竟记录了什么，是否存在执行、派生进程或其它独立证据；
- 哪些结论因为权限、预算、轮转、竞争、远程存储或不可观察运行时而不能得出。

任何不能改善上述问题可回答性的功能，不应仅因为“可能多扫到一些东西”而获得优先级。

### 2.2 证据处理顺序不可倒置

标准顺序为：

1. 确定授权、观察范围、资源边界和案件时间；
2. 优先保全正在消失的原始事实；
3. 发现工作负载、配置来源、文件系统视图和执行映射；
4. 枚举并保全声明范围内的完整服务器可执行源文件；
5. 封存、传输并在可信工作站验证证据；
6. 使用可信发布基线进行差异比较；
7. 执行版本固定的静态规则和有限语义分析；
8. 建立带证据强度的关联，而不是把时间相近包装为因果；
9. 由人工结合业务和外部证据作出最终处置判断。

离线分析不能补回第一次采集没有保存的字节；传输哈希不能证明目标机没有欺骗采集器；规则没有命中不能证明对象安全。

### 2.3 原始观察、规范化事实、分析推断和人工结论分层

四类信息不得混写：

| 层级 | 示例 | 允许的结论 |
| --- | --- | --- |
| 原始观察 | 配置字节、文件字节、日志字节、`/proc` 快照、mount 信息 | “采集器在该时刻取得这些字节或状态” |
| 规范化事实 | 一个配置引用、一条处理器映射、一个文件身份、一个日志字段 | “解析器按声明语法得到该事实” |
| 分析推断 | 基线偏差、语义信号、时间相关、执行关系候选 | “现有证据以某种强度支持该假设” |
| 人工处置 | 确认恶意、确认授权、继续调查 | 只能由调查流程产生，不能由现场脚本自动生成 |

### 2.4 完整性只能相对于声明范围成立

“完成”“为空”和“未发现候选”必须同时携带：

- collection、host、boot 和 observation 标识；
- 工作负载、文件系统视图、根目录和配置适配器范围；
- 开始/结束时间及目标机时钟可信度；
- 授权内容类别和实际内容策略；
- 枚举、完整内容、基线和规则分析的分母与分子；
- 所有未解析、未访问、未保存和未分析原因。

因此项目不得输出不带限定条件的 `EMPTY_VALIDATED` 或“未发现 WebShell”。统一表述为 `EMPTY_WITHIN_DECLARED_SCOPE` 或“在所列范围和缺口下未形成候选”。

### 2.5 最小充分证据

| 调查命题 | 最小充分证据 | 明确不能替代它的材料 |
| --- | --- | --- |
| 某文件在观察时存在 | locator、视图、观察区间、读取前后身份；涉及内容时还需完整保存字节 | 单独的路径字符串或目标机哈希 |
| 某文件偏离授权发布 | 已保存字节的离线复算哈希、经过认证且版本匹配的基线、工作负载绑定 | 目标机本地清单或错误版本制品 |
| 某 URI 被请求 | 原始日志字节、来源身份、格式/时区、代理链说明 | 仅规范化后的 TSV 或不受信任的 `X-Forwarded-For` |
| 某脚本被执行 | 请求到处理器/脚本的直接标识、进程/审计/跟踪事件或其它独立运行证据 | 只有时间相近的 mtime 与 access log |
| 高置信 WebShell 候选 | 可达执行映射、完整内容语义、未经授权的发布偏差和/或独立执行证据 | 单个危险函数、文件名、IOC 或高熵 |
| 本次未形成候选 | 完整的声明范围、内容覆盖、分析覆盖和缺口账本 | “扫描结果为 0” |

## 3. 目标、范围与非目标

### 3.1 `0.2.x` 目标

1. 发现正在运行、已经配置但当前未运行，以及能够从现场残留定位的 Web 工作负载。
2. 重建 URI、虚拟主机、路径、处理器/SAPI、部署对象和文件系统视图之间的有效执行映射。
3. 先记录声明根内所有普通文件的有界元数据，再完整保全执行映射覆盖的服务器端源文件。
4. 保全活跃、轮转、截断、已删除但仍打开以及节点本地可见的 Web/应用日志来源。
5. 保全上传临时区、session、Servlet work/temp、JSP 编译产物及其它易失运行残留中的高价值证据。
6. 在可信工作站上先进行可信基线比较，再执行静态规则、有限语义分析和时间线关联。
7. 让宿主机与容器证据共享同一对象、覆盖、预算和失败语义。
8. 对不能可靠观察的短进程、内存态组件、远程日志和共享存储明确给出升级交接，而不是错误排除。

### 3.2 首要支持对象

- PHP、PHTML，以及通过 Nginx、Apache、`.htaccess`、`.user.ini`、FastCGI 或其它配置映射为 PHP 的非标准扩展文件；
- JSP、JSPX、Servlet 部署描述、WAR 展开目录、JSP 生成的 Java/class 和关联运行残留；
- 被 `SetHandler`、`AddHandler`、`FilesMatch`、`Action`、`ScriptAlias`、CGI 或等价机制映射的脚本；
- 由 `auto_prepend_file`、`auto_append_file`、`include_path`、loader、模板或框架入口间接进入执行链的文件；
- 位于宿主机、容器合并视图、bind mount、local volume、节点本地 snapshot 或明确授权共享存储中的同类对象。

扩展名、文件名和 MIME 只用于辅助解释，不是进入内容保全或候选判断的唯一条件。

### 3.3 非目标

`0.2.x` 不执行：

- 漏洞利用、上传探针、HTTP 主动触发或 WebShell 命令验证；
- include、反序列化、解释、加载或执行候选文件；
- 自动删除、隔离、改名、修改权限、清缓存或重启服务；
- 默认 JVM attach、JMX、heap dump、进程注入、OPcache 修改或运行时导出；
- 目标机公网查询、远程规则更新或未经授权的集群 API 访问；
- 无界全盘正文扫描、设备/FIFO/socket 读取或自动触发未挂载存储；
- 对内存马、被恶意内核隐藏的对象或已经完全消失且无残留的历史活动作排除性承诺。

文件型稳定版不以“已经排除内存马”为发布前提。内存态主动检查作为独立、高风险、需单独授权的后续能力。

## 4. 授权、内容与隐私合同

### 4.1 授权与发现分离

授权由操作员输入决定，配置只能产生待审查 locator。至少独立控制以下内容类别：

- `mapped-source`：服务器可执行源文件；
- `config`：Web、运行时和部署配置正文；
- `logs`：Web、反向代理、应用和运行时日志正文；
- `session`：PHP/框架 session 正文；
- `upload`：上传区和临时上传正文；
- `request-body`：请求正文或可能含请求正文的日志；
- `deployment-artifact`：WAR/JAR、发布包、镜像层文件或其它大型制品。

profile 只定义时间、数量和字节上限，不能替代内容授权。设计阶段必须提供显式 CLI 或范围文件；未显式授权的类别只允许采集安全元数据，并记录 `CONTENT_NOT_AUTHORIZED`。

为了在可信工作站复现执行映射，`mapped-source` 的强覆盖结论依赖相关 `config` 正文同时获得授权和保全。若操作员只授权 mapped-source，现场可以依据配置进行保守采集，但映射只能标为目标侧推导，最终覆盖必须包含 `CONFIG_CONTENT_NOT_ACQUIRED`，不能声称已经独立验证全部执行关系。

### 4.2 服务器可执行源文件完整保全合同

mapped-source 集合不只包含可由 URI 直接访问的入口文件，还包含可被该工作负载解释、加载或调用的服务器端源代码闭包：直接和继承 handler 映射、配置声明的 prepend/append/include、部署描述和插件/loader 路径，以及适配器无法可靠证明为不可执行时纳入的保守源文件类别。每项成员关系都必须记录映射依据和强度。

当操作员授权 `mapped-source` 后，以下不变量必须成立：

1. 每个被纳入声明内容覆盖范围的服务器可执行普通文件必须保存完整字节。
2. 目标机哈希、头尾片段、抽样块、字符串结果或静态特征不能替代完整字节。
3. 文件只有在完整字节写入内容寻址存储、离线复算哈希成功、实际大小一致且来源绑定通过后，才进入 `CONTENT_ACQUIRED_COMPLETE`。
4. 超过单文件或剩余总预算的对象不进行伪完整采集；登记 `CONTENT_NOT_ACQUIRED_FILE_LIMIT` 或 `CONTENT_NOT_ACQUIRED_BUDGET`，并使对应工作负载的内容覆盖保持不完整。
5. 读取中发生变化、路径替换、symlink 目标变化或视图变化时，不把取得字节绑定为稳定原对象；保存可用字节时也必须记录竞争状态和弱化后的证据强度。
6. 离线语义检测只处理 `CONTENT_ACQUIRED_COMPLETE` 且绑定可验证的对象；其它对象进入 `NOT_EVALUATED`，不得按无命中处理。

严格预算通过“限制声明覆盖规模并诚实登记缺口”实现，而不是通过把已声明覆盖的文件静默截断实现。

### 4.3 两阶段、高效率调度

文件采集分为：

1. 元数据普查：在有界时间内记录声明根中的普通文件、路径别名、大小、身份、时间和映射类别，不读取所有正文。
2. 内容准入：依据有效执行映射决定必须完整保全的服务器端源文件集合；基线、近期变化和结构信号只改变调度顺序，不改变其最终内容义务。
3. 分层公平执行：先让每个工作负载、每个执行根获得最低覆盖，再进行后续轮次；调度结果必须与目录遍历顺序无关。
4. 缺口结算：每个未准入、未开始、未完成或发生竞争的对象都必须有唯一终态和原因。

攻击者不能通过大量 vendor 文件、诱饵文件、轮转日志、容器或单个超大文件让其它工作负载完全失去最低覆盖。

物理身份稳定且相同的路径别名可以避免重复读取；内容哈希相同的完整样本可以只保存一份字节，但每个路径、视图、工作负载和观察时刻的来源绑定都必须保留。去重只能节省存储，不能删除证据关系或隐瞒重复出现位置。

### 4.4 敏感数据保护

- `restricted/` 只是包内权限分区，不是加密区；文档和 CLI 必须明确提示证据包包含源码、配置、凭据或个人信息的风险。
- 配置、session、upload、request body 和部署制品分别授权，不能由 `mapped-source` 连带授权。
- 默认拒绝设备、socket、FIFO、密钥库、数据库正文和无关业务上传；即使配置引用它们也只登记 locator 和拒绝原因。
- 输出目录继续使用严格权限；下载、保存、解密、共享和销毁由案件流程控制。
- 后续如增加证据包加密，应作为传输/保管能力实现，不能改变原始证据哈希和来源绑定。

## 5. 信任、身份与主机扰动模型

### 5.1 信任等级

至少区分：

| 等级 | 含义 |
| --- | --- |
| `HOST_ASSERTED` | 由目标机工具、配置或 API 返回，尚未获得独立保证 |
| `PATH_BOUND_BEST_EFFORT` | 对路径执行前后检查，但活动替换竞争不能完全排除 |
| `ACQUIRED_BYTES_VERIFIED` | 保存字节已在可信工作站复算哈希和大小，传输完整性成立 |
| `SOURCE_BINDING_STRONG` | 同一打开文件描述符完成类型、身份、读取和后验检查，来源绑定较强 |
| `INDEPENDENTLY_ATTESTED` | 与签名基线、独立日志、EDR、镜像或其它信任锚一致 |

匹配哈希只证明字节相同，不证明对象良性；receipt 证明传输绑定，不证明目标机内核和工具可信。

### 5.2 最小安全文件读取原语

完整内容能力不得简单放大现有 `stat(path) → copy(path) → stat(path)` 的竞争窗口。`0.2.0` 前必须设计并验证最小读取原语：

- 优先以同一文件描述符执行打开、普通文件检查、身份查询、读取、哈希和后验查询；
- 支持时使用 `openat`/`openat2`、`O_NOFOLLOW`、`fstat`/`statx` 和 mount identity；
- 拒绝或显式处理 symlink、设备、FIFO、socket、procfs/sysfs 等特殊来源；
- 强读取原语不可用时允许便携降级采集，但必须标为 `PATH_BOUND_BEST_EFFORT` 或 `RACE_NOT_EXCLUDED`，不能输出强来源绑定结论；
- 完整的多架构可信静态核心仍可在 `0.3+` 扩展，但 v0.2 不得等待它才修复 Web 内容绑定语义。

### 5.3 Provider 信任

- 优先读取已经存在的配置文件、`/proc`、systemd unit、mount 和节点本地状态。
- 默认不执行 `nginx -T`、`apachectl`、`php`、`jcmd`、候选业务二进制或容器内命令获取权威证据。
- 必须调用目标机 CLI 时，将其结果视为补充来源，记录可执行文件 locator/身份、命令、退出码、stderr、超时和 `HOST_TOOL_UNTRUSTED` 状态。
- 配置解析器只承诺声明的语法子集；未知指令、变量展开、动态 include 和解析上限必须产生 `PARSER_UNSUPPORTED` 或 `CONFIG_PARSE_PARTIAL`。

### 5.4 只读不等于零扰动

计划和操作手册必须披露：读取可能改变 atime、触发 automount/FUSE、填充 page cache、增加磁盘 I/O，并触发审计或 EDR。默认策略为：

- 不自动触发尚未挂载的远程源；
- 对 autofs、FUSE、NFS/CSI 和其它共享存储记录 mount/provider 后再按单独策略处理；
- 只读取普通文件，设置动作超时、I/O 和字节边界；
- 能使用 `O_NOATIME` 时记录实际使用，不能使用时记录 `ATIME_MAY_CHANGE`；
- 记录采集开始、结束和动作窗口，便于调查人员区分采集扰动。

## 6. 证据对象与关系模型

Web 证据至少包含以下对象：

| 对象 | 必需关系或属性 |
| --- | --- |
| `web_workload` | 服务、进程、用户、监听、cgroup、namespace、容器 incarnation |
| `filesystem_view` | `HOST`、`LIVE_MERGED_VIEW`、`BIND`、`LOCAL_VOLUME`、`REMOTE_SHARED_VOLUME`、`IMAGE_LAYER`、`HISTORICAL_SNAPSHOT` |
| `config_object` | locator、完整/部分内容、解析器版本、引用链、解析完整性 |
| `effective_execution_mapping` | URI 模式、处理器/SAPI、路径表达式、继承链、来源和强度 |
| `web_root` | 根类别、工作负载、视图、mount、授权和枚举状态 |
| `path_observation` | locator、观察时间、symlink/别名、文件类型、前后身份 |
| `file_version` | 保存内容哈希、大小、来源绑定、内容覆盖状态 |
| `preservation_requirement` | 为什么必须保存、优先层、预算域和授权类别 |
| `acquisition_attempt` | 实际字节、结果、竞争状态、provider、起止时间和 artifact |
| `log_stream` / `log_segment` | sink、格式、时区、代际、byte offset/length/hash、轮转与缺口 |
| `process_event` | PID、start ticks、boot ID、时间区间、来源和丢失率 |
| `runtime_artifact` | JSP class、JAR、deleted map、OPcache 可见性和来源 |
| `deployment_baseline` | 来源、签名/哈希、版本、适用工作负载和验证状态 |
| `analysis_run` / `signal` | 工具、依赖、规则、基线、配置、资源策略和证据引用 |
| `correlation_edge` | 两端对象、关系类型、直接/推断、强度、时间容差和反证 |

所有观察对象必须携带 collection、observation、boot、workload、view 和 adapter 标识；仅有 device/inode 不足以跨 overlay、namespace、重启和 inode 重用建立稳定身份。

Web 适配器只产生标准对象和 `preservation_requirement`。通用保全引擎是内容复制结果的唯一权威来源；Web 模块不得另建一套平行的“复制成功”账本。

## 7. 总体架构

### 7.1 现场动作顺序

`0.2.x` 必须保留现有系统级易失证据优先次序，并按以下阶段插入 Web 能力：

1. 现有进程、网络、优先事务和 `/proc` 快照；
2. 快速 Web 运行态快照：相关进程、FD、deleted-open 对象、mount/namespace、日志 sink 和可获得的 journal cursor；
3. 配置来源与有效执行映射；
4. 活跃日志事件窗口、上传临时区、session、work/temp 和其它易失来源；
5. Web 根元数据普查和完整 mapped-source 内容保全；
6. 轮转日志、部署制品、较低优先级缓存和历史视图；
7. 统一引用校验、缺口结算、preseal 和封存。

全局调度必须为系统级易失证据、Web 易失证据、mapped-source 内容、其它现有采集域以及封存分别保留时间和空间，Web 大目录不得耗尽后续动作与封存资源。必须记录从采集开始到首次系统快照、首次 Web 快照和首次活跃日志字节的延迟。

### 7.2 工作负载与执行映射适配器

适配器负责发现和解释，不负责恶意判定。逐步支持：

- Nginx、Apache/httpd、PHP-FPM 和常见 FastCGI 关系；
- `.htaccess`、`.user.ini`、`SetHandler`、`AddHandler`、`FilesMatch`、`Action`、`ScriptAlias`、`auto_prepend_file`、`auto_append_file` 和 `include_path`；
- Tomcat、Jetty、`web.xml`、Context、appBase/docBase、WAR 和展开部署；
- systemd、直接命令行、open FD、工作目录、监听和通用未知产品回退；
- Docker、Podman、containerd/CRI/Kubernetes 节点本地可见视图。

执行映射必须记录 `DIRECT`、`INHERITED`、`INFERRED_CONSERVATIVE` 或 `UNRESOLVED` 强度。配置确定的 handler、继承配置和保守可执行映射均可进入 mapped-source 内容范围；无法解析的映射必须留下缺口，不能把扩展名白名单当作完整替代。

除活动配置外，还应通过 unit、进程参数、open FD、常见部署元数据和已停用配置发现孤立或未运行工作负载。通用回退用于扩大元数据覆盖，不得自动扩展正文授权。

### 7.3 日志与外部证据

日志来源必须先描述 sink：`FILE`、`JOURNAL`、`PIPE`、`REMOTE` 或 `DISABLED`。文件日志支持：

- 活跃文件、轮转代际、copytruncate、截断状态和已删除但仍打开的 FD；
- 事件窗口的 byte offset、length 和 hash，而不是只保存可能遗漏中间记录的固定 head/tail；
- 原始字节永久保留，离线解析结果回指原始 offset；
- 代理链和客户端地址信任配置，不能自动信任 `X-Forwarded-For`；
- 无法获得的远程/WAF/CDN/LB 日志生成明确导入清单。

WAF、CDN、负载均衡、Kubernetes audit、EDR、CI/CD、IAM 和云控制面证据不由目标机脚本默认拉取，但离线分析工作区必须支持导入，并记录来源、保管人、取得时间、哈希、时钟和信任等级。

### 7.4 原始证据包与分析包

目标侧证据包只包含原始观察、现场规范化索引、调度决策、采集结果和缺口。建议的原始表包括：

- `01_raw/web/workload_index.tsv`；
- `01_raw/web/filesystem_view_index.tsv`；
- `01_raw/web/config_source_index.tsv`；
- `01_raw/web/execution_mapping_index.tsv`；
- `01_raw/web/root_index.tsv`；
- `01_raw/web/path_observations.tsv`；
- `01_raw/web/preservation_requirements.tsv`；
- `01_raw/web/acquisition_attempts.tsv`；
- `01_raw/web/log_source_index.tsv`；
- `01_raw/web/log_segment_index.tsv`；
- `01_raw/web/runtime_index.tsv`；
- `01_raw/web/web_coverage.tsv`；
- 复用 `03_samples/sha256/`、样本 source/lifecycle/binding 表；
- 复用 `00_case/evidence_gaps.tsv` 和 preseal 不变量。

`webshell_candidates.tsv`、基线差异、规范化时间线和关联边不得写回封存包。离线分析目录至少记录：

- 源 archive 或目录证据的哈希、seal、transport 和 schema 状态；
- analyzer、依赖、规则、基线、配置和资源策略的版本与哈希；
- 候选、信号、基线比较、时间线、关联边和分析缺口；
- 每个派生结果到原始表行、样本哈希或日志 byte range 的引用。

### 7.5 可信验证与 Schema 握手

第一版正式 Web 证据合同使用新的 evidence schema、collector API 和 analyzer API major `16.0`，原因是新增必需证据域和跨表不变量不能被旧 v15 analyzer 静默忽略。

- v15 analyzer 必须因 major 不匹配而拒绝把 v16 包声明为已完整验证；
- v16 analyzer 必须验证所有声明为 required 的 Web 表、字段、引用和 preservation 终态；
- 包内 capability manifest 列出 required/optional 能力及版本；分析器遇到未知 required capability 必须拒绝完整验证；
- 新表不能仅因为 archive manifest 中存在就被视为语义有效；
- 旧证据包继续由匹配版本分析器验证，规则包版本继续独立于证据 schema。

### 7.6 离线分析顺序与隔离

离线调查按以下顺序运行：

1. 安全打开归档并验证 seal、transport、schema、manifest 和引用不变量；
2. 对保存内容复算哈希和大小，建立可信输入集合；
3. 匹配经过认证且版本适用的发布基线；
4. 对完整内容执行语言解析、有限数据流、YARA 和辅助特征；
5. 规范化日志和外部证据；
6. 建立带强度的关系和候选；
7. 输出覆盖、缺口、候选理由和人工复核材料。

复杂解析器和规则引擎在低权限、无网络、只读证据、副本输出、单文件进程隔离、CPU/内存/文件大小/递归/解码限制下运行。可信封存验证器不加载候选代码、class/JAR 或复杂语言插件。单个解析失败只使该对象 `NOT_EVALUATED`，不能把整个批次当作无命中，也不能覆盖其它对象结果。

## 8. 覆盖、失败与结论语义

### 8.1 覆盖分母

每个工作负载至少报告：

- 已发现、可定位和未解析的配置数量；
- 已建立、部分建立和未解析的执行映射数量；
- 声明根、成功枚举根和中断根数量；
- 普通文件观察总数；
- mapped-source 应保全、完整保全、竞争、拒绝和预算省略数量及字节；
- 日志源、sink、取得代际、事件窗口和缺失来源；
- 具有适用基线、完成比较和无法比较的文件数量；
- 应分析、成功分析、解析失败和资源受限的完整内容数量。

任何汇总数都必须能够下钻到对象终态；所有分母在排序和去重前后都要可核对。

### 8.2 典型缺口状态

至少需要表达：

- `CONTENT_NOT_AUTHORIZED`、`CONTENT_NOT_ACQUIRED_BUDGET`、`CONTENT_NOT_ACQUIRED_FILE_LIMIT`；
- `RACED_GONE`、`RACED_REPLACED`、`SYMLINK_TARGET_CHANGED`、`MOUNT_VIEW_CHANGED`；
- `SPECIAL_FILE_REJECTED`、`AUTOMOUNT_OR_FUSE_SKIPPED`、`ATIME_MAY_CHANGE`；
- `HOST_TOOL_UNTRUSTED`、`PARSER_UNSUPPORTED`、`CONFIG_PARSE_PARTIAL`；
- `LAYER_ONLY_NOT_LIVE_VIEW`、`REMOTE_SHARED_LIVE_UNSTABLE`、`OTHER_NODE_UNOBSERVED`；
- `LOG_DISABLED`、`LOG_REMOTE`、`LOG_PIPE`、`LOG_TRUNCATED`、`OPEN_DELETED_NOT_RECOVERED`；
- `SHORT_LIVED_UNOBSERVED`、`EVENT_SOURCE_DROPS`、`PASSIVE_RUNTIME_NOT_OBSERVABLE`；
- `BASELINE_UNTRUSTED`、`BASELINE_VERSION_MISMATCH`、`RULE_TIMEOUT`、`DECODE_BOUNDED`。

### 8.3 分离采集、分析和人工状态

采集状态示例：

- `OBSERVED_METADATA`；
- `CONTENT_ACQUIRED_COMPLETE`；
- `CONTENT_NOT_ACQUIRED_*`；
- `CHANGED_DURING_READ`；
- `NOT_OBSERVED`。

分析状态示例：

- `NOT_EVALUATED`；
- `BASELINE_MATCH`、`BASELINE_ADDED`、`BASELINE_MODIFIED`、`BASELINE_MISSING`、`BASELINE_UNVERIFIED`；
- `NO_RULE_SIGNAL_WITHIN_ANALYZED_CONTENT`；
- `CANDIDATE`；
- `HIGH_CONFIDENCE_CANDIDATE`；
- `INCONCLUSIVE`。

人工处置另行记录 `CONFIRMED_MALICIOUS`、`CONFIRMED_AUTHORIZED` 或 `UNRESOLVED`。分析器不得输出含糊的 `LIKELY_LEGITIMATE`，基线匹配是事实，不是良性证明。

### 8.4 关联强度

关联边至少区分：

- `DIRECT_IDENTIFIER`：日志或运行事件直接给出规范化脚本/请求标识；
- `STRONG_MULTI_SOURCE`：两个以上真正独立来源一致；
- `TEMPORAL_AND_CONTEXTUAL`：时间、工作负载和路径上下文一致，但无直接标识；
- `COEXISTENCE_ONLY`：仅同机、同进程组或时间邻近；
- `CONFLICTING`：存在反证或时钟/代理链冲突。

访问日志只证明该来源记录了请求字段；短时进程只有在被事件源实际观察或历史日志明确记录时才能关联。一次普通快照不得声称覆盖已消失短进程。

## 9. `0.2.x` 纵向版本路线

每个小版本使用 `0.2.N-dev.K` 开发标识。版本只有在对应纵向证据链和验收门禁全部通过后才能发布；公共核心回归随每个受影响版本执行，不推迟到最终整合版。

### 9.0 实现前设计门禁（不单独发布）

必须先完成：

- `WEB_APPLICATION_EVIDENCE_DESIGN.zh-CN.md`；
- v16 对象、表、required capability 和跨表不变量；
- 结论—最小充分证据矩阵；
- 原始证据包/分析包边界；
- 显式内容授权与范围文件合同；
- 最小安全读取原语及便携降级语义；
- 全局动作次序、保护预算和两阶段公平调度算法；
- 流式校验方案，禁止大规模嵌套全表扫描；
- 主机、容器、共享存储和外部证据的视图/信任模型。

门禁产物通过文档审查和可执行合同测试后，才进入 `0.2.0` 功能实现。

### 9.1 `0.2.0`：Nginx + PHP-FPM 纵向闭环

#### 证据增量

- 实现 v16 schema/capability 握手和 v16 trusted validation；
- 实现 Web 运行态快速快照、Nginx/PHP-FPM 工作负载发现和配置子集解析；
- 建立 root、alias、location、FastCGI、regex、`try_files`、`.user.ini` 和 PHP prepend/append 的有效执行映射；
- 采集活跃/轮转 access、error、PHP-FPM 日志以及 upload/session/temp 的授权证据；
- 在 native 和基本 Docker/Podman bind/local-volume 视图中完成元数据普查；
- 对授权 mapped-source 集合完整保全内容，并用统一 preservation/preseal 合同验证；
- 离线先执行可选可信基线比较，再运行最小、确定性的 PHP 候选规则；
- 输出独立分析包、内容覆盖、分析覆盖和 scoped non-observation。

#### 发布门槛

- 任意命名、权限正常、无外联、未执行的安全 PHP 夹具仍能因执行映射进入完整内容保全；
- 非标准扩展和继承配置映射不会被扩展名过滤；
- metadata 未授权模式保存的 Web 正文字节为零，且分析状态为 `NOT_EVALUATED`；
- 预算不足、配置部分解析、路径竞争、远程日志和容器视图不可见都有对象级终态；
- v15 analyzer 明确拒绝 v16 完整验证，v16 analyzer 验证所有 required Web 合同；
- native 与基本容器夹具产生同语义对象和结论边界。

### 9.2 `0.2.1`：Apache/PHP、继承配置与可信发布

#### 证据增量

- 完成 Apache/httpd vhost、Directory、Alias、ScriptAlias、FilesMatch、Set/AddHandler、Action 和 CGI 映射；
- 正确处理 `.htaccess` 与目录继承、PHP-FPM/模块 SAPI 和 `.user.ini`；
- 支持经过认证的哈希清单、签名制品、CI 发布包和版本匹配基线；
- 输出 `MATCH`、`ADDED`、`MODIFIED`、`MISSING`、`UNVERIFIED`、`BASELINE_CONFLICT`，不输出良性判定；
- 支持导入 WAF/CDN/LB/EDR/CI 等外部证据并保留独立来源链；
- 扩展 PHP 解析和有限数据流，但仍要求组合信号才可提升高置信等级。

#### 发布门槛

- `.htaccess` 改变处理器的无扩展安全夹具进入内容保全；
- 错工作负载、错版本、损坏或签名失败的基线不能产生可信差异结论；
- 同一完整内容在相同 analyzer、规则、基线和配置下结果可复现；
- 外部日志与目标侧证据保持来源分离，所有关联携带强度和时钟说明；
- Apache/PHP native 和基本容器场景均形成完整纵向闭环。

### 9.3 `0.2.2`：Tomcat/JSP 与被动运行残留

#### 证据增量

- 解析 server/context、appBase/docBase、`web.xml`、Servlet/JSP 映射、WAR 和展开部署；
- 完整保全授权 JSP/JSPX、部署描述和映射到服务器执行的源文件；
- 采集 Catalina/access 日志、work/temp、JSP 生成 Java/class、临时 JAR/class 和 deleted/open 运行残留；
- 记录 JVM 命令行、classpath、agent、动态库和可被动取得的类/映射事实；
- 离线比较可信 WAR/发布基线并执行隔离式 JSP 候选分析；
- 明确区分磁盘源文件证据、编译残留和未观察的运行时内存状态。

#### 发布门槛

- JSP 源文件、编译产物、请求记录和部署基线能够按实际证据强度关联；
- 源文件删除后留下的 class/work 残留独立保全，但不自动推断其恶意或当前加载；
- 未授权时不调用 attach、JMX、heap dump 或容器内命令；
- `JVM_LOADED_CLASSES_UNOBSERVED`、`PASSIVE_RUNTIME_NOT_OBSERVABLE` 等边界进入最终报告；
- 文件型 JSP 能力可稳定发布，不以排除内存马为门槛。

### 9.4 `0.2.3`：容器/CRI 扩展、共享视图与短时事件来源

#### 证据增量

- 扩展 containerd、CRI-O、Kubernetes 节点本地 rootfs/snapshot、overlay、whiteout、copy-up 和 volume 关系；
- 区分 live merged view、image layer、historical snapshot、bind、local volume 和 remote shared volume；
- 处理容器重启、旧 snapshot、rootless、其它节点和共享存储造成的身份/覆盖边界；
- 增加可选、显式授权、被动且有界的短时事件 provider，记录观察窗口和事件丢失；
- 将 Web 进程、请求、文件、网络和容器事件按 relation strength 关联；
- 不把 image layer 或旧 snapshot 替代为当前容器 live view。

#### 发布门槛

- 同一夹具在 native、Docker/Podman 和 kind/CRI 的等价可见视图中具有一致证据语义；
- overlay whiteout、共享 volume、旧 snapshot 和容器 incarnation 不发生对象混淆；
- 20–50 ms 安全子进程只在 provider 实际捕获时报告，未捕获时如实保留窗口和 drop/coverage 状态；
- 无法观察其它节点或远程共享存储时不宣称集群级完整覆盖；
- Web 与现有容器日志、公用预算和封存合同完成相关回归。

### 9.5 `0.2.4`：离线检测成熟、规模校准与稳定收口

#### 证据增量

- 完善隔离式 PHP/JSP 词法、语法、有限数据流和版本化 YARA 规则；
- 建立版本化正常业务、框架、管理功能和不可执行正向语料；
- 校准候选分级、独立信号、人工复核负担和典型绕过场景；
- 完成 10k、100k、1M 文件索引的流式调度、校验和分析性能测试；
- 固定 quick、standard、extended 的 Web 保护预算、默认授权提示和包大小预期；
- 发布操作员流程：授权、采集、传输验证、基线导入、离线 triage、人工处置和升级交接；
- 固定稳定能力声明、已知缺口和 `0.3+` 接口。

#### 稳定门槛

- 所有声明支持的适配器夹具都能完成工作负载到候选/无候选边界的纵向链；
- 每个 mapped-source 对象具有完整样本或唯一明确缺口，不存在“只有目标机哈希却计入已分析”的对象；
- 调度对输入顺序确定、不同工作负载最低份额差不超过一轮，所有省略可计数；
- 大规模路径使用流式、排序归并或磁盘索引，不存在随文件数增长的嵌套全表扫描；
- 正常语料不会因单个 `eval`、反射、编码、高熵或文件名信号直接成为高置信候选；
- 误报、漏报和人工复核负担以固定语料和版本化指标报告；阈值由语料校准后冻结，不在缺少数据时任意设定；
- 新能力不破坏 `0.1.4` 的普通主机、容器、预算、样本和封存合同。

## 10. 测试、验证与发布门禁

### 10.1 安全实验室

建立可在 WSL、Docker 和 kind 本地复现的实验环境：

- Nginx + PHP-FPM；
- Apache/httpd + PHP；
- Tomcat + JSP；
- Docker/Podman bind mount 与 local volume；
- kind/CRI 的节点本地 rootfs、日志和可见存储；
- 当前、轮转、copytruncate、事件在文件中部、远程、pipe 和 deleted-open 日志；
- `.htaccess`、`.user.ini`、无扩展 handler、loader/second-stage、WAR 展开和 JSP 编译缓存；
- symlink/rename 竞争、FIFO/device/FUSE/autofs、timestomp、诱饵洪泛和反向输入顺序；
- overlay whiteout/copy-up、共享 volume、容器重启和历史 snapshot；
- 短时安全子进程、无子进程请求、源文件删除但编译产物保留。

仓库不得保存能够接收任意命令、建立控制通道或直接用于未授权控制的功能性 WebShell。正向夹具使用不可执行静态语料，或只能返回固定标记、没有任意输入到危险 sink 的安全程序。

### 10.2 每个功能的最低测试

1. 正常发现、完整保全、封存、可信验证和离线分析路径；
2. 权限、缺失工具、不支持语法和不可见视图路径；
3. 时间、数量、字节、空间和单文件边界；
4. 读取中变化、路径替换、symlink 和 mount 竞争；
5. 能证明新增原始证据字节和派生引用的端到端测试；
6. 失败、部分和未授权状态不会被写成成功或无命中；
7. 正常业务负例和组合信号正例；
8. 任意命名、非标准扩展和自定义 handler；
9. 输入顺序反转、诱饵洪泛和跨工作负载公平性；
10. host 与 container 等价场景；
11. 原始证据包封存后字节不因离线分析发生变化；
12. v15/v16 analyzer 兼容与明确拒绝路径。

### 10.3 定量不变量

- Required schema/capability 合同验证覆盖率：`100%`；未知 required capability 不得静默通过。
- 完整内容绑定：每个 `CONTENT_ACQUIRED_COMPLETE` 对象在可信工作站复算大小和哈希均一致。
- 内容授权：未授权类别的正文保存字节为 `0`。
- 覆盖核算：应保全数 = 完整数 + 每类未完整终态数；应分析数 = 已分析数 + 每类未分析终态数。
- 调度确定性：相同输入集合和策略产生相同准入/顺序，不受发现顺序影响。
- 规模目标：至少对 10k、100k、1M 对象报告耗时、峰值内存、临时空间和包大小；实现复杂度目标不高于 `O(N log N)`，禁止按 requirement/result 嵌套全表扫描。
- 性能阈值在首个基准环境记录后冻结；后续相同环境回退超过约定比例必须解释并审核。
- 规则指标必须绑定固定语料版本，同时报告各置信级别的检出、误报和人工复核量，不能只报告总命中率。

### 10.4 相称回归

- 仅修改计划、文档或注释时，不重跑未受影响的采集器基线。
- 修改某个适配器时，运行该纵向栈、通用 Web 合同及相关容器视图测试。
- 修改 action runner、预算、读取原语、身份、preservation、preseal、schema 或 analyzer 验证器时，运行完整共享合同回归。
- 每个小版本都在发布候选阶段运行它触及的共享回归，不把风险集中推迟到 `0.2.4`。
- 真实环境验证用于验证新增能力和缺口表达，不以覆盖或修改业务系统为代价。

## 11. 后续版本边界

### 11.1 `0.3`：可信静态采集核心

- 扩大关键证据对目标机 shell、动态链接器和常用用户态工具的独立性；
- 为更多架构提供经过验证的静态读取核心；
- 直接读取 `/proc`、FD、socket、namespace 和关键文件对象；
- 将 v0.2 最小安全读取原语扩展为通用系统证据能力。

### 11.2 `0.4`：主动运行时与短生命周期深度观察

- 在单独授权和业务风险评估下扩展 JVM、PHP 及其它运行时取证；
- 增加长期、低丢失的进程/文件/网络事件观察；
- 对 attach、dump、agent 和运行时导出建立独立证据与扰动合同。

### 11.3 `0.5`：离线介质与带外交接

- 只读 rootfs、磁盘、LVM、云盘和虚拟机快照采集；
- 内存、内核、initramfs、模块、BPF、Secure Boot/IMA 等专项交接；
- 大包分块、传输、重组、加密保管和统一案件交接。

这些版本号表示当前依赖顺序，不是发布日期承诺。P0 缺陷或新的高价值证据缺口可以调整顺序，但必须以证据、影响和修改后的合同记录在仓库中。

## 12. 项目与发布管理

- 使用 GitHub Issue 记录已复现缺口和每个纵向交付项；Issue 必须包含证据对象、复现方法、当前/期望结果、资源成本、失败语义和验收测试。
- `main` 只保存可发布状态；开发使用独立分支和 PR 审查。
- 每个小版本先固定设计合同和测试，再实现采集与分析，不先写大量产品特判。
- 新案例必须抽象为缺失的证据类别、视图、适配器、映射、信任或调度属性；禁止直接加入域名、产品名、IOC 或某个受害环境专用分支。
- `RELEASE`、CHANGELOG、schema、collector/analyzer API、构建产物、release manifest 和 Git tag 必须一致。
- 不提交真实事件证据、业务源码、凭据、私钥、业务 IOC 或功能性 WebShell。
- 重大架构决策、信任边界、能力声明和失败语义写入仓库，不依赖聊天记录。

## 13. 当前执行顺序

1. 以本计划替换旧的横向 `0.2.0`–`0.2.7` 路线。
2. 完成实现前设计门禁，重点固定内容授权、v16 schema、原始/派生边界、安全读取、预算和覆盖不变量。
3. 建立不可执行语料及 Nginx/PHP-FPM 的 native + 基本容器实验环境。
4. 开发并验收 `0.2.0` 纵向闭环。
5. 依次交付 `0.2.1` Apache/PHP、`0.2.2` Tomcat/JSP、`0.2.3` 容器/短时事件扩展和 `0.2.4` 稳定收口。
6. 每次实现只运行相称测试；公共核心变化才触发完整回归，不因计划调整重复验证未变化的 `0.1.4`。
7. `0.3+` 保持暂停，除非 v0.2 的可靠性前提需要最小前置能力、出现已确认 P0，或用户明确重新调整优先级。

## 14. 设计依据

- [NIST SP 800-86](https://csrc.nist.gov/pubs/sp/800/86/final)：强调数字取证中的证据获取、保存、检查、分析和报告，以及对易失性和现场条件的考虑。
- [NSA/ASD《Detect and Prevent Web Shell Malware》](https://media.defense.gov/2020/Jun/09/2002313081/-1/-1/0/CSI-DETECT-AND-PREVENT-WEB-SHELL-MALWARE-20200422.PDF)：强调可信已知版本比较、日志、文件完整性和多层检测，而不是依赖单一特征。
- [MITRE ATT&CK T1505.003 Web Shell](https://attack.mitre.org/techniques/T1505/003/)：将 WebShell 作为服务器软件组件和持久化/访问手段，支持从部署、完整性、服务器组件和执行关系进行观察。

上述资料提供原则和威胁背景；Linux IR Collector 的具体能力声明只由仓库中的实现、版本化合同和可重复测试决定。
