# Linux IR v15.2（采集优先候选分支）

本目录是与 v14 分离的重构分支。唯一首要目标是：在失陷主机上用有界、可核验、
尽量一次完成的方式保存准确而充足的证据。现场脚本只做事实采集、结构性候选发现、
证据优先调度和内容保全；威胁判断与事件重建留给工作站分析。

当前候选阶段实现（`linux-ir-v15.2.0-dev.1`）：

- 模块化源码、可复现生成单文件现场脚本；
- append-only 动作事件与每动作独立 stdout/stderr/status；
- 多维整包状态，空输出不能仅凭退出码被判为成功；
- `/proc` 全局低成本快照及删除态、临时目录主执行文件的自动晋级；
- 每个 network namespace 的原始 socket 表和进程 socket FD 关系；
- 高价值进程微事务、主执行文件和可执行映射原始证据；
- 内容寻址样本、复制前后身份校验和三阶段样本生命周期；
- 单调时钟绝对截止、动作级硬 watchdog 和逐对象共享时间片；
- 文件候选按结构脆弱性优先、跨根轮询、去重并形成不可变调度表；
- 每个需保全对象的 requirement、attempt、terminal result 与缺口账本；
- 先记录全部进程结构发现，再按不可再生性选择，匿名 RWX 单信号仅观察；
- 账号、系统/用户持久化、日志、home、本地挂载、容器和内核基线；
- 轮转日志、native journal、逐对象持久化文件和 deep-lookback 实际采集；
- home 与大数据盘按挂载角色、逐 root 的时间/字节边界，证据输出目录显式排除；
- 纯结构文件候选发现与按 root 公平的内容保全，不依赖已知 IOC；
- 安全流式读取 tar 的可信离线验证器；
- v14 原始 executable handle 的兼容导入和静默派生失败检测。

本分支仍是候选版，不覆盖现有 `collect_linux_ir_universal.sh`。生成物位于
`dist/collect_linux_ir_universal_v15_acquisition_candidate.sh`，禁止手工编辑生成物。

现场退出码：`0` 表示证据包已归档且可直接分析；`10` 表示证据仍可分析但存在
明确缺口或预算边界；`20` 表示只保留了目录或归档失败；`30` 保留给结构/封存
不可接受、只能人工抢救的情况。退出码不代表主机安全或未感染。

现场默认串行执行证据动作；单个有界外部命令使用 watchdog 辅助进程监督。串行是
为了降低主机扰动、避免不同采集动作争用 I/O 和破坏时间关系，不代表扫描无边界。

## 构建

```powershell
python .\build\build_release.py
```

## 现场采集示例

```sh
  sudo sh collect_linux_ir_universal_v15_acquisition_candidate.sh \
  --profile extended \
  --asset-label 'server-a' \
  --case-id 'IR-20260804-01' \
  --lookback-days 30 \
  --deep-lookback-days 120 \
  --sensitive full \
  --ioc-file /root/iocs.txt \
  /var/tmp
```

如不希望现场生成压缩包：

```sh
  sudo sh collect_linux_ir_universal_v15_acquisition_candidate.sh \
  --profile standard --asset-label server-a --case-id CASE-001 \
  --no-archive /mnt/evidence
```

## 离线验证和分析

可信分析器必须从本目录或正式 release bundle 运行，不能执行证据包中的任何
程序：

```powershell
python .\analyzer\ir_analyze.py verify D:\evidence\ir_linux_HOST_TIME.tar.gz

python .\analyzer\ir_analyze.py analyze `
  D:\evidence\ir_linux_HOST_TIME.tar.gz `
  --output D:\evidence\_analysis_HOST_TIME

python .\analyzer\ir_analyze.py export-sample `
  D:\evidence\ir_linux_HOST_TIME.tar.gz `
  --sha256 <64位SHA256> `
  --output D:\evidence\isolated_samples
```

## 安全边界

- 现场脚本不联网、不安装软件、不执行样本、不对抗 EDR。
- `quick/standard/extended` 只改变资源包络，不关闭核心进程、网络、样本和状态校验。
- IOC 只用于优先级和上下文；没有 IOC 仍执行结构性发现。
- `standard` 与 `extended` 都采核心证据域，差别只在时间、数量与字节资源包络。
- `forensic` 默认避免批量保存低价值进程的完整环境变量；只有 `full` 且对象因
  deleted/memfd/IOC 等结构原因晋级时，才保存完整环境变量到 restricted 区。
- `--toolbox/--probe` 当前只核验并记录 hash，候选版不会执行它们。
- 当前主机内核若已被完全控制，本机证据可能被欺骗；需结合 EDR、网络、云平台、
  离线磁盘或内存证据。
- 当前候选版不承诺全内存取证、离线磁盘恢复、云控制面证据或所有应用专用 parser。
