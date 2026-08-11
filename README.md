# Linux IR Collector User Guide

> Linux IR Collector is a collection-first incident-response and forensic
> acquisition tool for compromised Linux hosts. Its on-host script preserves
> factual evidence within explicit time, count, and byte boundaries; the offline
> analyzer on a trusted workstation validates the evidence package, rebuilds a
> baseline data model, and reports evidence quality. It does not declare a host
> compromised or clean solely from one IOC or one scan.

**Language:** **English** | [简体中文](README.zh-CN.md)

The current product version, schema/API versions, on-host script filename, and
release status are defined by [`RELEASE`](RELEASE) and
[`dist/release_manifest.json`](dist/release_manifest.json). The single-file
script in `dist` is a deployment artifact and must not be edited manually.

The formal development plan is in
[`DEVELOPMENT_PLAN.zh-CN.md`](DEVELOPMENT_PLAN.zh-CN.md). Version `0.1.3`
remains the stable baseline; future releases must be triggered by reproducible
acquisition gaps, with priority on reducing dependence on the target host shell
and userland tools rather than expanding automated analysis.

The current container-evidence development status and old-environment
acceptance matrix are recorded in
[`CONTAINER_EVIDENCE_DEVELOPMENT.zh-CN.md`](CONTAINER_EVIDENCE_DEVELOPMENT.zh-CN.md).
The implementation contract and extension boundaries are defined in
[`CONTAINER_EVIDENCE_DESIGN.zh-CN.md`](CONTAINER_EVIDENCE_DESIGN.zh-CN.md).

## 1. Scope and safety boundaries

This tool is intended for authorized live incident-response collection from
Linux hosts. Its main coverage includes:

- Running processes, their main executables, executable mappings, file
  descriptors, sockets, and network namespaces.
- Current network state, routes, neighbors, DNS/hosts, and kernel network
  tables.
- Accounts, SSH, PAM, sudo, user homes, command history, and user-level
  persistence.
- System persistence locations such as systemd, cron, init, profiles, udev,
  tmpfiles, kernel-module loading, and `ld.so.preload`.
- Security, authentication, audit, system, kernel, scheduled-task, package
  management, cloud-init, and native journal logs.
- Mount inventory; metadata from the system volume and homes; shallow metadata
  and structurally high-risk candidate files from large data volumes.
- Read-only baselines for Docker, Podman, containerd/`ctr`, and other available
  container runtimes, plus bounded node-local container logs with auditable,
  name-independent source scheduling and gap reasons.
- Preservation of high-value candidates such as deleted executables, memfd
  objects, executables in temporary directories, and similar files.

This tool is not a disk imager, memory imager, rootkit detector, network-flow
reconstruction platform, or application-specific forensic suite. It cannot
guarantee discovery of every malicious action and cannot prove that a host is
safe. Use EDR, NDR/firewall, cloud-control-plane, offline-disk, memory, and
application evidence as appropriate when any of the following applies:

- A privileged attacker may have tampered with the kernel, `/proc`, or commands
  commonly used on the host.
- A malicious process ended before collection and left no log, persistence, or
  file artifact.
- A malicious file is in an ordinary business directory and has no structural
  anomaly in name, permissions, location, or runtime state.
- You need to recover deleted files, memory payloads, historical network
  sessions, or internal application actions.
- You need to establish a natural person's identity, attacker intent, or legal
  attribution.

The on-host script does not make network requests, install software, execute
collected programs, actively bypass EDR, or automatically execute files supplied
through `--toolbox` or `--probe`. Collection still reads many system objects,
runs local read-only commands, and creates disk I/O, so it can trigger EDR
alerts. Run it only with authorization, monitoring, and adequate capacity.

## 2. Before you run it

1. Confirm authorization for the host, time range, output location, and scope
   of sensitive-data collection.
2. Do not kill processes, delete files, clear logs, or restart the host before
   collection; these actions can destroy the most volatile evidence.
3. Prefer running as `root`. Non-root execution is not forcibly rejected, but
   `/proc`, logs, homes, persistence, and sample reads will often be `DENIED` or
   `INCOMPLETE`; it is not an equivalent collection.
4. Choose an existing, writable parent output directory with enough free space.
   The script creates a new evidence directory, archive, and possibly a
   recovery directory beneath it, and refuses to overwrite same-named paths.
5. Obtain the current UNIX epoch from a trusted management terminal and start
   collection promptly. If the target clock is suspect, do not generate this
   value on the target.
6. Use the SHA-256 in `dist/release_manifest.json` to verify the deployed
   script. This confirms the deployed byte version; it does not mean the hash
   tool on the target is necessarily trustworthy.

Get a reference time from a trusted Linux management terminal:

```sh
date -u +%s
```

Get a reference time from trusted Windows PowerShell:

```powershell
[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
```

The target needs at least POSIX `sh`, readable `/proc`, and a writable output
filesystem. Bounded command execution also requires `sleep`, `dd`, and a shell
with executable `ulimit -f`. Creating the internal manifest requires usable
`sha256sum` or OpenSSL SHA-256; creating `.tar.gz` also requires usable `tar`
and `gzip`. When other commands are unavailable, the script uses verifiable
fallback paths where possible and records the gap in the capability matrix,
action status, and evidence-gap table.

## 3. Command form

```text
sudo sh collect_linux_ir_universal.sh [options] OUTPUT_DIRECTORY
```

`OUTPUT_DIRECTORY` is the output parent directory, not the final evidence
directory. It must already exist and be writable before execution, and the
command accepts exactly one output parent directory.

The examples below assume that the on-host script from the current release has
been copied to the target as `/var/tmp/collect_linux_ir_universal.sh`. Renaming
does not change the script content, but you should still verify its SHA-256
before execution.

## 4. Complete parameter reference

| Parameter | Required | Default | Meaning |
| --- | --- | --- | --- |
| `--profile quick\|standard\|extended` | No | `standard` | Selects the resource envelope. All three profiles run the core evidence domains; they differ only in time, count, and byte limits. |
| `--asset-label ID` | Yes | None | Asset identifier. It is included in the collection ID and filenames. Only letters, digits, dots, underscores, and hyphens are allowed. |
| `--case-id ID` | Yes | None | Incident or ticket identifier. It has the same character restrictions as `--asset-label`. |
| `--lookback-days N` | No | `30` | Recent-log window, primarily for rendered journal output. Accepts a non-negative integer. |
| `--deep-lookback-days N` | No | `180` | Deepest selection window for rotated logs and historical log sources. It must be greater than or equal to `--lookback-days`. |
| `--alert-time TEXT` | No | Empty | Preserves the operator-supplied alert-time text as context only. It does not filter time or perform automatic inference. |
| `--reference-epoch N` | No | Empty | Non-negative UNIX epoch obtained from a trusted management endpoint at startup. Used for package naming time, log windows, clock-offset/trust recording, and the receipt. Strongly recommended when the target clock is suspect. |
| `--global-timeout N` | No | Profile-specific | Total deadline for the collection-action phase, in seconds; must be a positive integer. The sealing phase has its own independent bounded timeout. |
| `--action-timeout N` | No | Profile-specific | Default limit for one collection action, in seconds. Some subcommands use smaller specialized limits. |
| `--per-root-timeout N` | No | Profile-specific | Metadata-traversal limit, in seconds, for each home and filesystem root. File-candidate discovery still uses independent profile time and count budgets. |
| `--raw-budget-mb N` | No | Profile-specific | Raw-byte budget for the on-host evidence working directory, in MiB. Integer `0` parses but must not be used for an actual collection. Each major evidence write is dynamically constrained by the smaller of raw budget remaining and filesystem free space minus sealing reserve; this option never raises the profile's archive maximum. |
| `--sample-budget-mb N` | No | Profile-specific | Total-byte budget for all preserved samples, in MiB. It does not raise the profile's per-sample limit. |
| `--sensitive metadata\|forensic\|full` | No | `forensic` | Controls preservation depth for sensitive evidence such as logs, history, persistence content, and process environments. |
| `--ioc VALUE` | No | None | Adds one IOC. It may be repeated. One value is limited to 4096 bytes and may not contain a newline. |
| `--ioc-file FILE` | No | None | Loads a text IOC file with one value per line, up to 4 MiB. It can be combined with multiple `--ioc` arguments. |
| `--toolbox PATH` + `--toolbox-sha256 HASH` | No | None | These options must be supplied together. `PATH` must be a readable regular file and `HASH` must be a 64-hex-character SHA-256. The script verifies and records it only; it does not copy or execute it, nor use it as a substitute for a missing command. |
| `--probe PATH` + `--probe-sha256 HASH` | No | None | Has the same input rules as `--toolbox`; it is verified and recorded only, never executed. |
| `--no-archive` | No | Off | Does not create the outer `.tar.gz`, receipt, or external `.sha256`; keeps directory evidence with internal `SHA256SUMS`. The analyzer classifies the directory as `UNSEALED`. |
| `--no-host-advisory` | No | Off | Deprecated compatibility option. To avoid evidence loss, it does not disable candidate promotion or collection; it only records the compatibility request and emits a warning. Do not use it in new procedures. |
| `-h`, `--help` | No | None | Shows the on-host script's built-in help and exits. |

### Default profile resource envelopes

The following table lists the defaults most likely to affect collection time and
package size. Actual effective values are written to
`00_case/effective_policy.tsv`.

| Item | quick | standard | extended |
| --- | ---: | ---: | ---: |
| Total collection-action timeout | 900 seconds | 3600 seconds | 10800 seconds |
| Default per-action timeout | 120 seconds | 300 seconds | 900 seconds |
| Per-root metadata timeout for home/filesystem | 60 seconds | 180 seconds | 600 seconds |
| Raw-evidence budget | 1 GiB | 8 GiB | 32 GiB |
| Total sample budget | 512 MiB | 4 GiB | 16 GiB |
| Per-sample limit | 256 MiB | 1 GiB | 4 GiB |
| Container-log source count | 64 | 256 | 1024 |
| Container-log action payload | 128 MiB | 1 GiB | 4 GiB |
| File-candidate limit per root | 128 | 512 | 2048 |
| Actual-preservation limit per root | 24 | 96 | 384 |
| Outer archive maximum | 2 GiB | 16 GiB | 64 GiB |

- `quick` is suitable for constrained devices or situations where volatile
  evidence must be preserved quickly; `BOUNDED_*` outcomes are more likely.
- `standard` is the recommended starting point for most servers.
- `extended` is for situations where you want to collect as much as practical
  in one pass and the host has sufficient capacity and maintenance window. It
  only expands the resource envelope of the same collection model.

The raw-evidence budget and sealing reserve are independent constraints. The
script does not subtract sealing reserve from raw budget twice; it chooses the
next major write limit with `min(raw budget remaining, filesystem free space -
sealing reserve)`. If free space cannot be measured reliably, the budget is
exhausted, or an action that bypasses the normal write path fails post-check,
the current action is downgraded to `BOUNDED_BYTES`/`PARTIAL` and subsequent
non-validation collection actions stop. The result is never presented as a
complete success.

### Sensitive modes

| Mode | Primary behavior |
| --- | --- |
| `metadata` | Preserves identities and metadata for logs, persistence objects, and sensitive home anchors. It does not preserve shell/history content or render journals. Core process and network evidence is still collected. |
| `forensic` | Recommended default. Preserves logs, persistence objects, SSH/user anchors, and common history content within byte limits, but does not collect complete environments for high-value processes. |
| `full` | Includes `forensic` and preserves `/proc/PID/environ` for Tier A or IOC-promoted processes. Use only with explicit authorization for sensitive data. |

`restricted/` is a sensitive-evidence partition inside the package. It is not
encrypted and is not excluded from the archive. The on-host script uses
`umask 077` to limit permissions on new files, but downloaded evidence must
still be kept in a controlled location.

## 5. IOC files and matching semantics

IOCs do not need to use TSV. A plain-text file with one exact value per line is
recommended:

```text
203.0.113.50
example-c2.invalid
/tmp/suspicious.bin
```

Notes:

- Blank lines are ignored. The current format does not define comment lines, so
  `# comment` is treated as an IOC.
- `--ioc-file` reads Linux LF and Windows CRLF directly. It removes one trailing
  CR from each parsed line while preserving the original file byte-for-byte in
  `04_operator_context/iocs_supplied.raw`; other leading and trailing spaces
  remain part of the value.
- IOCs use fixed-string matching, primarily against the `cmdline` and main
  executable link target of processes still running during collection. They
  raise the priority of process transactions and sample preservation.
- An IOC is not a full-disk content-scan rule and does not replace offline log,
  file, or network analysis.
- Deleted executables, memfd objects, temporary-directory executables,
  executable mappings, persistence locations, and structural file-candidate
  discovery still run with no IOC or with an IOC that does not match the host.

## 6. On-host command examples

### 6.1 Standard profile, no known IOC

First create a dedicated output parent directory. The epoch below is a syntax
example only; replace it during an incident with a current value generated by a
trusted management terminal.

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

### 6.2 Extended profile with an IOC file and direct IOC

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

### 6.3 Constrained or BusyBox device

If the current session is already root, `sudo` is not needed:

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

### 6.4 Retain directory evidence only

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

The normal exit code for `--no-archive` is `20`. The directory can be checked
by the trusted analyzer against its internal manifest, but it has no sealing
boundary supplied by an outer archive; its final `seal_state` is `UNSEALED`.

## 7. What the script actually collects

### 7.1 Case, clock, and capability information

- Invocation, case ID, asset label, profile, time window, IOC count, and
  effective policy.
- Target realtime, monotonic time, time zone, reference-time offset, and clock
  trust state.
- Availability of local commands, identities of tool objects, feature probes,
  and archive/manifest backends.
- Expected and observed SHA-256 for a supplied toolbox/probe, recorded but never
  executed.
- Start, end, exit state, stdout/stderr, output counts, budget checkpoints, and
  evidence gaps for every action.
- Command stderr has an independent 64 KiB diagnostic limit. When that limit is
  exceeded, the script continues draining stderr to preserve the real target
  exit code and writes `IR_STDERR_TRUNCATED=YES` or a `.truncated` sidecar into
  the evidence.

### 7.2 Volatile process and network evidence

- Raw `stat`, `status`, `cmdline`, `comm`, `cgroup`, `loginuid`, `maps`,
  `limits`, I/O, and related objects from `/proc/PID`.
- Process identity composed of boot ID, PID, and start ticks, plus its state
  before and after collection.
- `/proc/PID/exe` target, identity provider/strength, deleted, memfd,
  temporary-path, and mapping features.
- Process FDs, socket inodes, network namespaces, and pre/post microtransactions
  of FDs and network tables for high-priority processes.
- Kernel tables including `/proc/net/tcp*`, UDP, raw, UNIX sockets, routes, ARP,
  netlink, and sockstat.
- Available `ip` and `ss` option variants; address, route, rule, neighbor, and
  current-socket output.

### 7.3 Sample and file preservation

- Prioritizes preservation of main executables and executable mappings for
  high-value processes.
- Creates a deterministic, root-fair schedule for structurally significant
  filesystem candidates.
- Records source identity before and after copying, detecting changes during
  read, races, denial, and time/byte boundaries.
- Stores complete samples content-addressed as
  `03_samples/sha256/<sha256>.bin` and describes source relationships through
  lifecycle, identity, and content-binding tables.
- Never executes a sample or automatically declares it malicious because a hash
  matched.

### 7.4 Accounts, homes, and persistence

- `/etc/passwd`, group, login.defs, shells, nsswitch, PAM, sudo, and SSH
  client/server configuration.
- Home metadata for root, active users, `/home/*`, and interactive users;
  service accounts retain at least the decisions for critical anchors.
- Authorized keys, SSH config/known_hosts, shell profiles, user systemd,
  autostart entries, and common history.
- System/user systemd units, generators, transient units, cron/anacron/at,
  init/rc, profile/environment, udev, tmpfiles, modules-load, modprobe, sysctl,
  `ld.so.preload`, PAM, sudo, SSH, NetworkManager dispatcher, MOTD, and
  OpenRC/runit/s6 locations.
- Each persistence source and object has a path locator, identity, selection
  result, representation, and reason for any gap.

### 7.5 Logs, kernel, and containers

- Activity and rotated logs for auth/secure, messages/syslog, audit, kern, cron,
  mail, wtmp/btmp/lastlog, accounting, firewall, package management, cloud-init,
  boot, and similar sources.
- Native journal files and, outside `metadata` mode, bounded-window rendered
  journal output.
- `/proc/modules`, kernel command line, mountinfo, filesystems, LSM/lockdown,
  and relevant sysctl values.
- When available, read-only output from `lsmod`, BPF, `tc`, nftables, and
  iptables/ipset.
- When available, Docker, Podman, `ctr`, and `crictl` state plus common
  container configuration locations.
- Node-local Kubernetes/CRI logs from `/var/log/containers`, `/var/log/pods`,
  and a kubelet-configured `podLogsDir`. Current sources are scheduled before
  rotations without using workload names or log contents.
- Docker `json-file` and `local` raw sources under the runtime-reported data
  root, `/var/lib/docker`, or the common `/opt/docker` layout, plus Podman
  `k8s-file` sources in the current runtime context.
- Stable group hashing, per-root candidate quotas, and per-group rotation
  quotas prevent one workload from consuming the source budget. Count,
  per-file, action-payload, raw-package, free-space, discovery-output, and time
  limits remain independent.
- `log_root_index.tsv`, `log_candidate_index.tsv`, `log_source_index.tsv`,
  `adapter_coverage.tsv`, `runtime_command_coverage.tsv`, and `log_coverage.tsv`
  record discovery, identity, scheduling, representation, artifacts, aliases,
  delegated sources, supplemental runtime-command results, and every bounded,
  unsupported, unavailable, or failed reason. Supplemental command failures do
  not override a complete raw file-log coverage result.

### 7.6 Filesystem coverage and large-data-volume policy

The script does not make unbounded full-content copies of every mount. It
classifies roots from `/proc/self/mountinfo` and applies different policies:

- System filesystems: collects broader NUL-safe metadata within the same
  filesystem boundary and explicitly excludes the current evidence output and
  recovery directories. Structural-candidate discovery also avoids bulk trees
  such as pseudo-filesystems, homes, `/var/lib`, and `/var/cache`; the dedicated
  home module covers homes per user.
- Homes: collects metadata and critical account/persistence anchors for each
  user root, subject to per-root time and byte limits.
- Local large-data volumes or unknown local mounts: metadata defaults to depth
  2 and structural-candidate discovery defaults to depth 4.
- Transient mounts such as `/tmp`, `/var/tmp`, `/dev/shm`, and `/run`: prioritizes
  executable, ELF, and script candidates.
- Remote mounts such as NFS, CIFS, and SSHFS, and virtual mounts such as
  proc/sysfs/cgroup: retains the mount inventory only by default; no deep
  traversal occurs.
- Every root is still constrained by total time, action time, per-root time,
  metadata bytes, candidate count, actual-preservation count, and whole-package
  byte budgets.

As a result, a large data volume does not run indefinitely simply because of its
size. A huge number of small files can still make a root reach a time or count
boundary. The script then writes `BOUNDED_TIME`, `BOUNDED_COUNT`, or
`BOUNDED_BYTES` rather than presenting a truncated collection as a complete
success. Do not blindly make `--per-root-timeout` and budgets extremely large
just to “scan every disk.”

## 8. Concurrency and host impact

Independent evidence actions run serially by default; the script does not scan
multiple large directories concurrently. Within one action it may use pipelines,
watchdogs, compression processes, or controlled helper processes to implement
hard timeouts, byte limits, and process-group cleanup. These helpers are not a
multithreaded full-disk scan.

The serial design reduces I/O contention and confusion in timing relationships
between actions, but it cannot eliminate business impact. Monitor CPU, I/O,
free space, and EDR alerts on production hosts. If the available maintenance
window is short, first preserve volatile evidence with `quick`, then decide
whether to supplement based on `evidence_gaps.tsv`; do not use unbounded
commands on the first run.

## 9. Output layout

In normal archive mode, the evidence directory is retained and the archive,
receipt, and external SHA-256 are written to the same output parent directory:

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
└── .linux-ir-recovery-ir_linux_ASSET_TIMESTAMP/    # appears only when the process raw tree is successfully compressed and the copies are relocated
```

Main directories and files:

- `00_case/`: invocation parameters, effective policy, capability matrix,
  action status, gaps, coverage, preservation requirements/results, pre-seal
  invariants, and host-side integrity state.
- `01_raw/`: process, network, kernel, account, persistence, log, filesystem,
  container, and per-action raw output.
- `02_host_advisory/`: candidate discovery, ranking, and priority transactions
  based on structural signals; it is not a malware verdict.
- `03_samples/`: content-addressed samples plus source/lifecycle/binding tables;
  treat as malicious samples.
- `04_operator_context/`: original IOC input, alert time, and reference epoch.
- `restricted/`: sensitive evidence such as history, user anchors, and process
  environments.
- `99_diagnostics/`: command stderr, scope decisions, boundary states,
  downgrades, and sealing-failure details. `prior_evidence_roots.tsv` records
  historical Linux IR evidence roots discovered in this run and their validation
  result; `prior_evidence_state.raw` preserves probing boundary state.
- `SHA256SUMS`: manifest for files inside the package.
- External `receipt.json`: archive name, archive SHA-256, byte count, pre-seal
  state, and expected collector exit code.
- External `.sha256`: archive digest for manual-tool verification.

### 9.1 Controlling repeat collection of prior evidence packages

The script can encounter Linux IR evidence packages produced in earlier runs in
temporary directories, user directories, or other mounted volumes. The ELF,
scripts, and content-addressed samples inside a historical package are not, by
themselves, new malicious files on the current host. Treating them as fresh
on-host candidates every time wastes candidate quota, increases collection time,
and obscures genuine live objects.

The candidate-discovery phase therefore probes historical evidence roots without
depending on directory names and strictly checks their control plane, manifest,
fixed collector copy, file set, and root identity:

- `VERIFIED`: complete validation succeeded. Historical derived files declared
  by the manifest are recorded only as suppression counts; they do not enter
  this run's file candidates or sample preservation.
- `REJECTED`: any validation failure, unavailable tool, path change, or unmet
  permission boundary. The script immediately falls back to normal scanning and
  does not trust the directory as a historical package.
- A probe timeout, boundary, or inability to decide also fails open; remaining
  paths continue through normal scanning.

This is not a malware verdict or a permanent exclusion for a directory. New
files, extra ELF objects, scripts, or tampered content not declared by the
historical manifest still enter candidate discovery normally. On the analysis
workstation, inspect `99_diagnostics/prior_evidence_roots.tsv` and the
`suppressed` count in `candidate_state` to determine whether duplicate evidence
suppression occurred. This mechanism relies on the host-local control plane and
DAC protection; it cannot resist an attacker who completely controls root and
forges a complete evidence package. Add an external signing trust anchor when
you must resist that type of forgery.

## 10. External process-raw recovery

Raw `/proc/PID` objects for running processes are initially collected as
ordinary loose files. In archive mode, the script may write a complete process
raw tree to the uncompressed in-package
`01_raw/volatile/process_raw_full.tar` and validate member count and tar content
before release. `status.raw`, `cmdline.raw`, and `link_exe.raw` remain direct,
authoritative in-package references.

Even if the host's tar self-check passes, do not rely solely on the same tool on
a compromised host to justify irreversibly deleting the originals. Other loose
process-raw files are not deleted; they are atomically moved to a hidden sibling
under the output parent directory:

```text
.linux-ir-recovery-<collection_id>/01_raw/volatile/processes/
```

Handling rules:

1. Do not delete recovery immediately after collection on the target.
2. First download the `.tar.gz`, `.receipt.json`, and `.sha256` to a trusted
   workstation.
3. Run the matching-release analyzer with `verify` and confirm that the outer
   archive, in-package manifest, schema, invariants, and process-raw bundle all
   pass.
4. Only after verification succeeds and no target-side rollback copy is needed,
   manually verify and remove the exact recovery path.
5. If `verify` fails, archive transfer is corrupted, or the process-raw bundle
   is invalid, retain recovery and the evidence directory for remediation; do
   not overwrite the live scene by rerunning cleanup commands.

With `--no-archive`, process-tree compression does not run. Loose files stay in
the evidence directory and an external recovery directory is usually not
created.

## 11. On-host exit codes

| Exit code | Meaning | Next action |
| ---: | --- | --- |
| `0` | Outer archive, receipt, and SHA-256 were created; host-side state meets `READY_FOR_ANALYSIS`. | You must still download and validate with the trusted analyzer. It does not mean the host is not compromised. |
| `10` | The archive was created and is analyzable, but explicit collection gaps, identity degradation, action failures, or time/count/byte boundaries exist. | Inspect `action_runs.tsv`, `evidence_gaps.tsv`, and analyzer issues to decide whether supplemental collection is required. |
| `20` | `--no-archive` was explicitly used, or the outer archive/receipt could not be created; directory evidence and its internal manifest usually remain. | Protect the directory and recovery; validate the directory on a trusted workstation, and use secure transfer or repackaging if needed. |
| `2` | A fatal parameter, precondition, initialization, manifest, or finalize error occurred. | Inspect terminal errors and any `99_diagnostics/` already produced; do not assume a complete evidence package exists. |
| `130` | Collection stopped after HUP/INT/TERM. | Retain the partial directory, record the abort time, and decide whether to recollect based on live conditions. |

Exit codes describe collection and sealing quality, not an infection conclusion.
`0` cannot prove safety, and `10` does not mean the script is useless.

## 12. Downloading evidence

At the end of collection, the terminal prints the actual archive, receipt,
SHA-256, and recovery paths. Copy the exact filenames rather than using broad
wildcards that can match results from multiple collection runs.

Standard OpenSSH:

```sh
scp root@HOST:/var/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz .
scp root@HOST:/var/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.receipt.json .
scp root@HOST:/var/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.sha256 .
```

When an older BusyBox host lacks `sftp-server`, force the legacy SCP protocol
required by modern OpenSSH `scp`:

```sh
scp -O root@HOST:/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz .
scp -O root@HOST:/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.receipt.json .
scp -O root@HOST:/tmp/linux-ir-output/ir_linux_ASSET_TIMESTAMP.tar.gz.sha256 .
```

For large packages, prefer controlled `rsync`, SFTP, or file-transfer systems
that support resume. Do not use terminal `sz` workflows that have a 4 GiB limit
or lack integrity validation. Do not delete the evidence directory or recovery
on the target until the download is complete.

## 13. Offline validation and analysis on a trusted workstation

The analyzer uses only the Python standard library. Run it from a release bundle
that matches the evidence schema; never run any script or program from inside
the evidence package.

### 13.1 Verify archive and transfer

Windows PowerShell:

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

Without a receipt, the analyzer still validates archive structure, schema,
manifest, and cross-table invariants, but `transport_state` remains
`NOT_VERIFIED`. Directory evidence can also be supplied as `evidence`, but do
not supply an archive receipt for a directory. A valid directory receives
`seal_state: UNSEALED` and `disposition: DIRECTORY_ONLY_UNSEALED`.

### 13.2 Create an offline analysis directory

`--output` must name a new directory that does not already exist:

```powershell
$Analysis = 'D:\Evidence\analysis_ASSET_TIMESTAMP'

python .\analyzer\ir_analyze.py analyze `
  "$Evidence" `
  --receipt "$Receipt" `
  --output "$Analysis"

$LASTEXITCODE
```

Normal output includes:

- `validation.json`: complete validation state, counts, and issues.
- `case.sqlite`: baseline normalized case model.
- `reports/summary.md`: human-readable validation and count summary.
- `normalized/`: reserved directory for subsequent normalized output.

If archive/schema/seal/transport has an unsafe error, `analyze` refuses to
continue by default. `--analyze-invalid-as-untrusted` is only for manual salvage
on a copy. It does not restore evidence trustworthiness or turn an invalid
package into valid evidence.

### 13.3 Explicitly export one sample

Only an evidence source with no validation error may export a sample. Output is
named by SHA-256, and the analyzer refuses to overwrite an existing file with
the same name:

```powershell
python .\analyzer\ir_analyze.py export-sample `
  "$Evidence" `
  --receipt "$Receipt" `
  --sha256 '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef' `
  --output 'D:\Evidence\isolated_samples'
```

An exported object may be an active malicious program. Keep it in an isolated,
non-executable, access-controlled analysis environment; do not double-click or
run it directly.

### 13.4 Analyzer exit codes

| Command | `0` | `1` | `2` |
| --- | --- | --- | --- |
| `verify` | No error | Validation completed but errors exist | Parameter, I/O, or archive-safety error caused the command to fail |
| `analyze` | Modeling completed with no error | Modeling completed but validation still has errors | Invalid evidence was refused, or parameters/I/O failed |
| `export-sample` | Sample validated and exported | Not used | Invalid evidence, incorrect SHA-256/path, destination conflict, or export failure |

## 14. How to interpret results

Review results in this order:

1. `seal_state`, `transport_state`, `disposition`, and `issues` from the trusted
   analyzer.
2. `00_case/evidence_integrity_state.json`: acquisition/sample/advisory state
   declared by the target before sealing. This is the host-side view, not the
   final validation conclusion.
3. `00_case/action_runs.tsv`: terminal state of each collection action. Focus on
   `ERROR`, `PARTIAL`, `DENIED`, `UNSUPPORTED`, `CHANGED_DURING_READ`,
   `INTERFERED`, and `BOUNDED_*`.
4. `00_case/evidence_gaps.tsv`: omissions, incomplete work, racing changes,
   insufficient permission, and budget boundaries.
5. `00_case/preseal_invariants.tsv` and
   `00_case/preservation_results_reconciled.tsv`: cross-evidence relationships
   and the final state of every preservation requirement.
6. `00_case/coverage_by_root.tsv`,
   `99_diagnostics/local_mount_roots.tsv`, and
   `99_diagnostics/home_scope_decisions.tsv`: actual coverage of homes, the
   system volume, large data volumes, remote volumes, and virtual mounts.
7. `01_raw/volatile/process_raw_compaction.tsv`: whether the process raw tree
   fully entered the bundle, whether recovery was created, and whether relocation
   failed.
8. `01_raw/logs/source_index.tsv`, persistence-object tables,
   sample source/lifecycle/binding tables, and the candidate schedule: determine
   whether a particular object is complete, HEAD/TAIL, metadata-only, bounded,
   or failed.

Common dispositions:

- `READY_FOR_ANALYSIS`: structure, manifest, and critical invariants are valid,
  and no gap requires downgraded handling. It does not mean the host is not
  compromised.
- `ANALYZE_WITH_GAPS`: evidence is still analyzable, but the conclusion must
  describe the gaps or boundaries.
- `DIRECTORY_ONLY_UNSEALED`: the inside of the directory is verifiable, but no
  immutable outer-archive boundary exists.
- `REJECT_OR_MANUAL_SALVAGE`: archive, schema, seal, or transport has an unsafe
  error. It can only be manually salvaged on a copy and must not be treated as
  normal evidence.

The receipt and `.sha256` are generated by the target. They are not digital
signatures and cannot prove that the target kernel or commands did not deceive
the collector. Their primary use is to bind the downloaded archive to the digest
created during on-host collection. Higher assurance requires an independently
trusted acquisition chain, signatures, EDR/network-side evidence, or offline
imaging.

## 15. Build and release maintenance

Project maintainers can build on Windows PowerShell and run tests that do not
depend on Linux `/proc`:

```powershell
cd D:\Projects\LinuxIR-Collector
python .\build\build_release.py
python .\tests\run_tests.py
```

The full contract test suite must run on Linux. Windows users can use WSL
directly:

```powershell
wsl -e sh -lc "cd /mnt/d/Projects/LinuxIR-Collector && python3 tests/run_tests.py"
```

GitHub Actions repeats shell syntax checks, deterministic builds, and the full
test suite on Ubuntu. POSIX `/proc`, process-group, or shell fault-injection
tests shown as `skipped` on Windows cannot replace this step.

The build script generates the on-host script in `dist` and
`release_manifest.json` from `RELEASE`, schemas, and module source. Never edit
the generated on-host script directly. Before releasing, confirm at least that:

- `RELEASE`, in-package schema, collector/analyzer API, and artifact filename
  agree.
- The SHA-256 in `dist/release_manifest.json` matches the final deployed file.
- Shell syntax, automated tests, and trusted-workstation analyzer tests pass.
- The source repository contains no live evidence package, password, private
  key, token, real sensitive IOC list, or exported malicious sample.
