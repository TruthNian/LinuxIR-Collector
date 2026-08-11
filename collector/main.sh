ir_usage() {
    cat <<'EOF'
Usage:
  sudo sh collect_linux_ir_universal_VERSION.sh [options] OUTPUT_DIRECTORY

Required:
  --asset-label ID              Asset label; safe characters only
  --case-id ID                  Case identifier; safe characters only

Profiles (resource envelopes, not feature switches):
  --profile quick|standard|extended       Default: standard

Time and scope:
  --lookback-days N             Default: 30
  --deep-lookback-days N        Default: 180
  --alert-time TEXT             Operator context only; saved as raw bytes
  --reference-epoch N           Trusted controller UNIX time at launch
  --global-timeout N            Seconds
  --action-timeout N            Seconds per bounded action
  --per-root-timeout N          Seconds per filesystem/home root

Evidence budgets:
  --raw-budget-mb N
  --sample-budget-mb N
  --sensitive metadata|forensic|full      Default: forensic

IOC context (optional; structural discovery still runs without IOC):
  --ioc VALUE                   May be repeated
  --ioc-file FILE               Text file, one IOC per line

Trust/degraded operation:
  --toolbox PATH --toolbox-sha256 HASH    Verify/record only; never auto-executed
  --probe PATH --probe-sha256 HASH        Verify/record only; never auto-executed
  --no-host-advisory            Deprecated compatibility flag; acquisition remains unchanged
  --no-archive                  Leave an unarchived directory with an internal manifest
  -h, --help
EOF
}

ir_defaults() {
    PROFILE=standard
    ASSET_LABEL=''
    CASE_ID=''
    LOOKBACK_DAYS=30
    DEEP_LOOKBACK_DAYS=180
    SENSITIVE=forensic
    ALERT_TIME=''
    REFERENCE_EPOCH=''
    IOC_FILE=''
    IOC_VALUES_FILE=''
    NO_HOST_ADVISORY=0
    NO_ARCHIVE=0
    TOOLBOX=''
    TOOLBOX_SHA256=''
    PROBE=''
    PROBE_SHA256=''
    OVERRIDE_GLOBAL_TIMEOUT_SEC=''
    OVERRIDE_ACTION_TIMEOUT_SEC=''
    OVERRIDE_ROOT_TIMEOUT_SEC=''
    OVERRIDE_RAW_BUDGET_BYTES=''
    OVERRIDE_SAMPLE_BUDGET_BYTES=''
}

ir_pin_collector_self_image() {
    _ir_pci_source=${IR_SELF_PATH:-}
    _ir_pci_dest="$IR_ROOT/99_diagnostics/collector_self_pinned.sh"
    _ir_pci_tmp="${_ir_pci_dest}.tmp.$$"
    _ir_pci_pre=$(ir_stat_identity "$_ir_pci_source" 2>/dev/null) || _ir_pci_pre=''
    if [ -z "$_ir_pci_pre" ] || [ ! -r "$_ir_pci_source" ] || \
       ! ir_identity_decode "$_ir_pci_pre"; then
        IR_CAN_REEXEC_ACTION_WORKER=0
        printf 'state\tDEGRADED\nreason\tSELF_SOURCE_OR_IDENTITY_UNAVAILABLE\n' \
            > "$IR_ROOT/99_diagnostics/self_image.tsv"
        return 0
    fi
    _ir_pci_declared_bytes=$IR_IDENTITY_SIZE
    _ir_pci_source_hash=$IR_IDENTITY_FINGERPRINT
    if ir_is_uint "$_ir_pci_declared_bytes"; then
        _ir_pci_copy_limit=$((_ir_pci_declared_bytes + 1))
    else
        _ir_pci_copy_limit=67108864
    fi
    _ir_pci_stderr="$IR_ROOT/99_diagnostics/self_image.stderr.raw"
    if ! ir_copy_file_bounded "$_ir_pci_source" "$_ir_pci_tmp" 10 \
        "$_ir_pci_copy_limit" "$_ir_pci_stderr"; then
        rm -f -- "$_ir_pci_tmp" 2>/dev/null || :
        IR_CAN_REEXEC_ACTION_WORKER=0
        printf 'state\tDEGRADED\nreason\tSELF_IMAGE_COPY_FAILED\n' \
            > "$IR_ROOT/99_diagnostics/self_image.tsv"
        return 0
    fi
    rm -f -- "$_ir_pci_stderr" 2>/dev/null || :
    _ir_pci_post=$(ir_stat_identity "$_ir_pci_source" 2>/dev/null) || _ir_pci_post=''
    _ir_pci_src_bytes=$(ir_file_bytes "$_ir_pci_source" 2>/dev/null) || _ir_pci_src_bytes=0
    _ir_pci_dst_bytes=$(ir_file_bytes "$_ir_pci_tmp" 2>/dev/null) || _ir_pci_dst_bytes=0
    _ir_pci_dst_hash=$(ir_hash_file "$_ir_pci_tmp" 2>/dev/null) || _ir_pci_dst_hash=''
    if [ "$_ir_pci_pre" != "$_ir_pci_post" ] || [ "$_ir_pci_src_bytes" != "$_ir_pci_dst_bytes" ] || \
       ! ir_is_sha256 "$_ir_pci_source_hash" || [ "$_ir_pci_source_hash" != "$_ir_pci_dst_hash" ] || \
       ! mv -- "$_ir_pci_tmp" "$_ir_pci_dest"; then
        rm -f -- "$_ir_pci_tmp" "$_ir_pci_dest" 2>/dev/null || :
        IR_CAN_REEXEC_ACTION_WORKER=0
        printf 'state\tDEGRADED\nreason\tSELF_SOURCE_CHANGED_OR_PIN_COMMIT_FAILED\n' \
            > "$IR_ROOT/99_diagnostics/self_image.tsv"
        return 0
    fi
    IR_SELF_PATH=$_ir_pci_dest
    IR_CAN_REEXEC_ACTION_WORKER=1
    printf 'state\tPINNED\nsource_ref\t%s\nsource_identity\t%s\ndestination_ref\t%s\nbytes\t%s\n' \
        "$_ir_pci_source" "$_ir_pci_pre" "${_ir_pci_dest#"$IR_ROOT"/}" "$_ir_pci_dst_bytes" \
        > "$IR_ROOT/99_diagnostics/self_image.tsv"
}

ir_reset_top_level_internal_state() {
    IR_ACTION_SEQ=0
    IR_CURRENT_ACTION=''
    IR_CURRENT_ACTION_DIR=''
    IR_ABORTING=0
    IR_SAMPLE_BYTES_USED=0
    IR_ACTION_STATUS=''
    IR_ACTION_DETAIL=NONE
    IR_ACTION_OUTPUT_COUNT=0
    IR_ACTION_OUTPUT_BYTES=0
    IR_PACKAGE_MUTABLE=1
    IR_GLOBAL_START_EPOCH=0
    IR_GLOBAL_START_MONO_SEC=0
    IR_GLOBAL_DEADLINE_MONO_SEC=0
    IR_ACTION_DEADLINE_MONO_SEC=0
    IR_ITEM_DEADLINE_MONO_SEC=0
    IR_MONOTONIC_DEGRADED=0
    IR_SELF_PATH=$0
    if [ -z "${IR_COLLECTOR_SOURCE_PATH:-}" ]; then
        IR_COLLECTOR_SOURCE_PATH=$(ir_existing_absolute_path "$0" 2>/dev/null) || \
            IR_COLLECTOR_SOURCE_PATH=$0
    fi
    IR_ACTIVE_ACTION_PID=0
    IR_ACTIVE_ACTION_START_TICKS=0
    IR_ACTIVE_ACTION_SESSION_ID=0
    IR_ACTIVE_ACTION_GROUP=0
    IR_ACTIVE_ACTION_WATCHDOG_PID=0
    IR_DISABLE_SETSID=0
    IR_REQUIREMENT_INDEX_DIR=''
}

ir_cleanup_runtime_indexes() {
    if [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && [ -d "$IR_REQUIREMENT_INDEX_DIR" ]; then
        rm -rf -- "$IR_REQUIREMENT_INDEX_DIR" 2>/dev/null || :
    fi
    IR_REQUIREMENT_INDEX_DIR=''
}

ir_parse_args() {
    _ir_ioc_seq=0
    _ir_arg_tmp_base=${TMPDIR:-/tmp}/linux_ir_v15_args_$$
    IOC_VALUES_FILE="${_ir_arg_tmp_base}.iocs"
    : > "$IOC_VALUES_FILE" || ir_die '无法创建临时 IOC 参数文件'
    while [ "$#" -gt 0 ]; do
        case $1 in
            --profile) [ "$#" -ge 2 ] || ir_die '--profile 缺少值'; PROFILE=$2; shift 2 ;;
            --asset-label) [ "$#" -ge 2 ] || ir_die '--asset-label 缺少值'; ASSET_LABEL=$2; shift 2 ;;
            --case-id) [ "$#" -ge 2 ] || ir_die '--case-id 缺少值'; CASE_ID=$2; shift 2 ;;
            --lookback-days) [ "$#" -ge 2 ] || ir_die '--lookback-days 缺少值'; LOOKBACK_DAYS=$2; shift 2 ;;
            --deep-lookback-days) [ "$#" -ge 2 ] || ir_die '--deep-lookback-days 缺少值'; DEEP_LOOKBACK_DAYS=$2; shift 2 ;;
            --sensitive) [ "$#" -ge 2 ] || ir_die '--sensitive 缺少值'; SENSITIVE=$2; shift 2 ;;
            --alert-time) [ "$#" -ge 2 ] || ir_die '--alert-time 缺少值'; ALERT_TIME=$2; shift 2 ;;
            --reference-epoch) [ "$#" -ge 2 ] || ir_die '--reference-epoch 缺少值'; REFERENCE_EPOCH=$2; shift 2 ;;
            --ioc)
                [ "$#" -ge 2 ] || ir_die '--ioc 缺少值'
                [ -n "$2" ] || ir_die '--ioc 不允许空值'
                [ ${#2} -le 4096 ] || ir_die '单个 IOC 超过 4096 字节'
                case $2 in *"$IR_NEWLINE"*|*"$IR_CARRIAGE_RETURN"*) ir_die '--ioc 不允许换行，请改用 --ioc-file' ;; esac
                printf '%s\n' "$2" >> "$IOC_VALUES_FILE"
                _ir_ioc_seq=$((_ir_ioc_seq + 1))
                shift 2
                ;;
            --ioc-file) [ "$#" -ge 2 ] || ir_die '--ioc-file 缺少值'; IOC_FILE=$2; shift 2 ;;
            --global-timeout) [ "$#" -ge 2 ] || ir_die '--global-timeout 缺少值'; OVERRIDE_GLOBAL_TIMEOUT_SEC=$2; shift 2 ;;
            --action-timeout) [ "$#" -ge 2 ] || ir_die '--action-timeout 缺少值'; OVERRIDE_ACTION_TIMEOUT_SEC=$2; shift 2 ;;
            --per-root-timeout) [ "$#" -ge 2 ] || ir_die '--per-root-timeout 缺少值'; OVERRIDE_ROOT_TIMEOUT_SEC=$2; shift 2 ;;
            --raw-budget-mb) [ "$#" -ge 2 ] || ir_die '--raw-budget-mb 缺少值'; OVERRIDE_RAW_BUDGET_BYTES=$2; shift 2 ;;
            --sample-budget-mb) [ "$#" -ge 2 ] || ir_die '--sample-budget-mb 缺少值'; OVERRIDE_SAMPLE_BUDGET_BYTES=$2; shift 2 ;;
            --toolbox) [ "$#" -ge 2 ] || ir_die '--toolbox 缺少值'; TOOLBOX=$2; shift 2 ;;
            --toolbox-sha256) [ "$#" -ge 2 ] || ir_die '--toolbox-sha256 缺少值'; TOOLBOX_SHA256=$2; shift 2 ;;
            --probe) [ "$#" -ge 2 ] || ir_die '--probe 缺少值'; PROBE=$2; shift 2 ;;
            --probe-sha256) [ "$#" -ge 2 ] || ir_die '--probe-sha256 缺少值'; PROBE_SHA256=$2; shift 2 ;;
            --no-host-advisory) NO_HOST_ADVISORY=1; shift ;;
            --no-archive) NO_ARCHIVE=1; shift ;;
            -h|--help) ir_usage; rm -f -- "$IOC_VALUES_FILE" 2>/dev/null || :; exit 0 ;;
            --) shift; break ;;
            -*) ir_die "未知选项: $1" ;;
            *) break ;;
        esac
    done
    [ "$#" -eq 1 ] || ir_die '必须且只能提供一个输出目录'
    IR_OUTPUT_PARENT=$1
}

ir_validate_args() {
    [ -n "$ASSET_LABEL" ] || ir_die '必须提供 --asset-label'
    [ -n "$CASE_ID" ] || ir_die '必须提供 --case-id'
    ir_require_safe_id asset_label "$ASSET_LABEL"
    ir_require_safe_id case_id "$CASE_ID"
    case $PROFILE in quick|standard|extended) ;; *) ir_die 'profile 必须是 quick、standard 或 extended' ;; esac
    case $SENSITIVE in metadata|forensic|full) ;; *) ir_die 'sensitive 必须是 metadata、forensic 或 full' ;; esac
    for _ir_num in "$LOOKBACK_DAYS" "$DEEP_LOOKBACK_DAYS"
    do
        ir_is_uint "$_ir_num" || ir_die 'lookback 必须为非负整数'
    done
    [ -z "$REFERENCE_EPOCH" ] || ir_is_uint "$REFERENCE_EPOCH" || ir_die '--reference-epoch 必须是非负 UNIX 秒数'
    [ "$DEEP_LOOKBACK_DAYS" -ge "$LOOKBACK_DAYS" ] || ir_die '--deep-lookback-days 必须大于或等于 --lookback-days'
    for _ir_num in "$OVERRIDE_GLOBAL_TIMEOUT_SEC" "$OVERRIDE_ACTION_TIMEOUT_SEC" "$OVERRIDE_ROOT_TIMEOUT_SEC" "$OVERRIDE_RAW_BUDGET_BYTES" "$OVERRIDE_SAMPLE_BUDGET_BYTES"
    do
        [ -z "$_ir_num" ] || ir_is_uint "$_ir_num" || ir_die '时间与预算覆盖值必须为非负整数'
    done
    for _ir_num in "$OVERRIDE_GLOBAL_TIMEOUT_SEC" "$OVERRIDE_ACTION_TIMEOUT_SEC" "$OVERRIDE_ROOT_TIMEOUT_SEC"
    do
        [ -z "$_ir_num" ] || [ "$_ir_num" -gt 0 ] || ir_die '时间覆盖值必须为正整数'
    done
    [ -z "$OVERRIDE_RAW_BUDGET_BYTES" ] || OVERRIDE_RAW_BUDGET_BYTES=$((OVERRIDE_RAW_BUDGET_BYTES * 1048576))
    [ -z "$OVERRIDE_SAMPLE_BUDGET_BYTES" ] || OVERRIDE_SAMPLE_BUDGET_BYTES=$((OVERRIDE_SAMPLE_BUDGET_BYTES * 1048576))
    [ -z "$TOOLBOX_SHA256" ] || ir_is_sha256 "$TOOLBOX_SHA256" || ir_die 'toolbox SHA-256 格式错误'
    [ -z "$PROBE_SHA256" ] || ir_is_sha256 "$PROBE_SHA256" || ir_die 'probe SHA-256 格式错误'
    if [ -n "$TOOLBOX" ] || [ -n "$TOOLBOX_SHA256" ]; then
        [ -n "$TOOLBOX" ] && [ -n "$TOOLBOX_SHA256" ] || ir_die 'toolbox 路径与 SHA-256 必须同时提供'
        [ -r "$TOOLBOX" ] && [ -f "$TOOLBOX" ] || ir_die 'toolbox 必须是可读普通文件'
    fi
    if [ -n "$PROBE" ] || [ -n "$PROBE_SHA256" ]; then
        [ -n "$PROBE" ] && [ -n "$PROBE_SHA256" ] || ir_die 'probe 路径与 SHA-256 必须同时提供'
        [ -r "$PROBE" ] && [ -f "$PROBE" ] || ir_die 'probe 必须是可读普通文件'
    fi
    if [ "$NO_HOST_ADVISORY" -eq 1 ]; then
        ir_warn '--no-host-advisory 已弃用；为避免证据遗漏，候选晋级和采集不会被关闭'
    fi
    [ -d "$IR_OUTPUT_PARENT" ] || ir_die "输出父目录不存在: $IR_OUTPUT_PARENT"
    [ -w "$IR_OUTPUT_PARENT" ] || ir_die "输出父目录不可写: $IR_OUTPUT_PARENT"
    _ir_output_parent_absolute=$(ir_existing_absolute_path "$IR_OUTPUT_PARENT" 2>/dev/null) || \
        ir_die "无法解析输出父目录: $IR_OUTPUT_PARENT"
    [ -d "$_ir_output_parent_absolute" ] || ir_die "解析后的输出父目录不存在: $_ir_output_parent_absolute"
    [ -w "$_ir_output_parent_absolute" ] || ir_die "解析后的输出父目录不可写: $_ir_output_parent_absolute"
    IR_OUTPUT_PARENT=$_ir_output_parent_absolute
    if [ -n "$IOC_FILE" ]; then
        [ -r "$IOC_FILE" ] || ir_die "IOC 文件不可读: $IOC_FILE"
        _ir_ioc_file_bytes=$(ir_file_bytes "$IOC_FILE")
        [ "$_ir_ioc_file_bytes" -le 4194304 ] || ir_die 'IOC 文件超过 4 MiB 上限'
    fi
}

ir_initialize_package() {
    IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
    IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec 2>/dev/null) || { IR_GLOBAL_START_MONO_SEC=0; IR_MONOTONIC_DEGRADED=1; }
    if [ "$IR_GLOBAL_START_MONO_SEC" -gt 0 ]; then
        IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
    else
        IR_GLOBAL_DEADLINE_MONO_SEC=0
    fi
    if ir_is_uint "${REFERENCE_EPOCH:-}"; then
        _ir_stamp=$(date -u -d "@$REFERENCE_EPOCH" '+%Y%m%d_%H%M%S' 2>/dev/null) || \
            _ir_stamp="ref${REFERENCE_EPOCH}"
    else
        _ir_stamp=$(date '+%Y%m%d_%H%M%S' 2>/dev/null || printf '%s' "$IR_GLOBAL_START_EPOCH")
    fi
    COLLECTION_ID="ir_linux_${ASSET_LABEL}_${_ir_stamp}"
    IR_ROOT=$(ir_path_join "$IR_OUTPUT_PARENT" "$COLLECTION_ID")
    IR_PROCESS_RAW_RECOVERY_ROOT=$(ir_path_join "$IR_OUTPUT_PARENT" ".linux-ir-recovery-$COLLECTION_ID")
    [ ! -e "$IR_ROOT" ] || ir_die "拒绝覆盖现有路径: $IR_ROOT"
    [ ! -e "$IR_PROCESS_RAW_RECOVERY_ROOT" ] || ir_die "拒绝覆盖现有回退路径: $IR_PROCESS_RAW_RECOVERY_ROOT"
    mkdir -p -- \
        "$IR_ROOT/00_case" \
        "$IR_ROOT/01_raw/actions" \
        "$IR_ROOT/01_raw/volatile/processes" \
        "$IR_ROOT/01_raw/volatile/priority_transactions" \
        "$IR_ROOT/01_raw/network/proc_net" \
        "$IR_ROOT/01_raw/kernel" \
        "$IR_ROOT/01_raw/accounts" \
        "$IR_ROOT/01_raw/persistence" \
        "$IR_ROOT/01_raw/logs" \
        "$IR_ROOT/01_raw/filesystem" \
        "$IR_ROOT/01_raw/filesystem/candidate_sources" \
        "$IR_ROOT/01_raw/containers" \
        "$IR_ROOT/02_host_advisory" \
        "$IR_ROOT/03_samples/sha256" \
        "$IR_ROOT/03_samples/staging" \
        "$IR_ROOT/03_samples/source_locators" \
        "$IR_ROOT/04_operator_context" \
        "$IR_ROOT/analyzer_requirements" \
        "$IR_ROOT/restricted/volatile" \
        "$IR_ROOT/restricted/accounts" \
        "$IR_ROOT/restricted/logs" \
        "$IR_ROOT/99_diagnostics" || ir_die '无法创建证据包目录'

    IR_REQUIREMENT_INDEX_DIR="${TMPDIR:-/tmp}/linux_ir_v15_reqidx_${COLLECTION_ID}_$$"
    mkdir -p -- "$IR_REQUIREMENT_INDEX_DIR" || IR_REQUIREMENT_INDEX_DIR=''

    IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
    IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
    printf 'event_seq\taction_id\tevent\trealtime_epoch\tmonotonic_ns\tstatus\tartifact_ref\n' > "$IR_ACTION_EVENTS"
    printf 'action_id\tcontract_version\tphase\timpact\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\n' > "$IR_ACTION_RUNS"

    IR_BOOT_ID='unknown-boot'
    if [ -r /proc/sys/kernel/random/boot_id ]; then
        IFS= read -r IR_BOOT_ID < /proc/sys/kernel/random/boot_id || IR_BOOT_ID='unknown-boot'
    fi
    IR_BOOT_ID_SAFE=$(printf '%s' "$IR_BOOT_ID" | tr -cd 'A-Za-z0-9._-')
    [ -n "$IR_BOOT_ID_SAFE" ] || IR_BOOT_ID_SAFE=unknown-boot

    : > "$IR_ROOT/04_operator_context/iocs.txt"
    while IFS= read -r _ir_line || [ -n "$_ir_line" ]; do
        [ -n "$_ir_line" ] && printf '%s\n' "$_ir_line" >> "$IR_ROOT/04_operator_context/iocs.txt"
    done < "$IOC_VALUES_FILE"
    if [ -n "$IOC_FILE" ]; then
        ir_copy_raw "$IOC_FILE" "$IR_ROOT/04_operator_context/iocs_supplied.raw" 4194304 || \
            ir_die '复制 IOC 文件失败'
        while IFS= read -r _ir_line || [ -n "$_ir_line" ]; do
            # IOC lists are commonly prepared on Windows. Preserve the
            # supplied file byte-for-byte above, but normalize one terminal
            # CR so CRLF lines match Linux evidence.
            case $_ir_line in
                *"$IR_CARRIAGE_RETURN")
                    _ir_line=${_ir_line%"$IR_CARRIAGE_RETURN"}
                    ;;
            esac
            [ -n "$_ir_line" ] && printf '%s\n' "$_ir_line" >> "$IR_ROOT/04_operator_context/iocs.txt"
        done < "$IOC_FILE"
    fi
    rm -f -- "$IOC_VALUES_FILE" 2>/dev/null || :
    IR_IOC_COUNT=0
    while IFS= read -r _ir_line || [ -n "$_ir_line" ]; do
        [ -n "$_ir_line" ] && IR_IOC_COUNT=$((IR_IOC_COUNT + 1))
    done < "$IR_ROOT/04_operator_context/iocs.txt"
    printf '%s' "$ALERT_TIME" > "$IR_ROOT/04_operator_context/alert_time.raw"
    printf '%s' "$REFERENCE_EPOCH" > "$IR_ROOT/04_operator_context/reference_epoch.raw"
    printf 'action_id\tpackage_bytes\trealtime_epoch\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
    printf 'requirement_id\tobject_class\towner_id\treason\tpriority\trequested_level\tlocator_ref\n' \
        > "$IR_ROOT/00_case/preservation_requirements.tsv"
    printf 'requirement_id\tattempt_id\toutcome\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n' \
        > "$IR_ROOT/00_case/preservation_results.tsv"
    printf 'gap_id\tdomain\tobject_id\treason\tstatus\tdetail_ref\n' \
        > "$IR_ROOT/00_case/evidence_gaps.tsv"

    printf 'key\tvalue\n' > "$IR_ROOT/00_case/invocation.tsv"
    printf 'asset_label\t%s\ncase_id\t%s\nprofile\t%s\nlookback_days\t%s\ndeep_lookback_days\t%s\nsensitive\t%s\nioc_count\t%s\nlegacy_no_host_advisory_requested\t%s\nalert_time_ref\t04_operator_context/alert_time.raw\nreference_epoch_ref\t04_operator_context/reference_epoch.raw\n' \
        "$ASSET_LABEL" "$CASE_ID" "$PROFILE" "$LOOKBACK_DAYS" "$DEEP_LOOKBACK_DAYS" "$SENSITIVE" "$IR_IOC_COUNT" "$NO_HOST_ADVISORY" \
        >> "$IR_ROOT/00_case/invocation.tsv"
    printf 'key\tvalue\npolicy_id\t%s\nglobal_timeout_sec\t%s\naction_timeout_sec\t%s\nmax_process_count\t%s\nmax_priority_process_count\t%s\nmax_single_sample_bytes\t%s\nsample_budget_bytes\t%s\nsample_item_timeout_sec\t%s\nfile_item_timeout_sec\t%s\nraw_budget_bytes\t%s\nexec_mapping_sampling\t%s\nfilesystem_root_timeout_sec\t%s\nmax_file_candidates_per_root\t%s\nmax_file_preserves_per_root\t%s\n' \
        "$POLICY_ID" "$GLOBAL_TIMEOUT_SEC" "$ACTION_TIMEOUT_SEC" "$MAX_PROCESS_COUNT" \
        "$MAX_PRIORITY_PROCESS_COUNT" "$MAX_SINGLE_SAMPLE_BYTES" "$SAMPLE_BUDGET_BYTES" \
        "$SAMPLE_ITEM_TIMEOUT_SEC" "$FILE_ITEM_TIMEOUT_SEC" "$RAW_BUDGET_BYTES" \
        "$EXEC_MAPPING_SAMPLING" "$FILESYSTEM_ROOT_TIMEOUT_SEC" \
        "$MAX_FILE_CANDIDATES_PER_ROOT" "$MAX_FILE_PRESERVES_PER_ROOT" \
        > "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'priority_net_table_timeout_sec\t%s\nmax_priority_net_table_bytes\t%s\nmax_priority_net_transaction_bytes\t%s\nmax_priority_net_action_bytes\t%s\n' \
        "$PRIORITY_NET_TABLE_TIMEOUT_SEC" "$MAX_PRIORITY_NET_TABLE_BYTES" \
        "$MAX_PRIORITY_NET_TRANSACTION_BYTES" "$MAX_PRIORITY_NET_ACTION_BYTES" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'network_command_timeout_sec\t%s\nmax_network_command_bytes\t%s\n' \
        "$NETWORK_COMMAND_TIMEOUT_SEC" "$MAX_NETWORK_COMMAND_BYTES" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'bounded_stderr_max_bytes\t%s\n' "$BOUNDED_STDERR_MAX_BYTES" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'evidence_budget_guard_units\t%s\n' "$EVIDENCE_BUDGET_GUARD_UNITS" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'evidence_budget_enforced\t%s\n' "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'component_id\tstate\tpath_hex\texpected_sha256\tobserved_sha256\tusage\n' > "$IR_ROOT/00_case/supplied_components.tsv"
    ir_write_embedded_schema || ir_die '写入 schema 失败'
}

ir_main() {
    ir_reset_top_level_internal_state
    umask 077
    LC_ALL=C
    export LC_ALL
    ir_defaults
    ir_parse_args "$@"
    ir_validate_args
    ir_load_policy
    # Evidence-producing actions share one package/space budget.  Finalization
    # is deliberately outside this gate because it needs the reserved free
    # space to create the manifest and archive.
    IR_EVIDENCE_BUDGET_ENFORCED=1
    export IR_EVIDENCE_BUDGET_ENFORCED
    ir_initialize_package
    ir_pin_collector_self_image
    trap 'ir_abort_handler HUP' HUP
    trap 'ir_abort_handler INT' INT
    trap 'ir_abort_handler TERM' TERM

    IR_TIER_A_COUNT=0
    IR_SAMPLE_COMPLETE_COUNT=0
    IR_SAMPLE_REQUEST_COUNT=0
    IR_SAMPLE_BOUNDED_COUNT=0
    IR_SAMPLE_INCOMPLETE_COUNT=0
    IR_ADVISORY_FAILED=0
    IR_ADVISORY_PARTIAL=0
    IR_PATH_ENCODING_DEGRADED=0
    IR_PRESERVATION_REQUIRED_COUNT=0
    IR_PRESERVATION_COMPLETE_COUNT=0
    IR_PRESERVATION_BOUNDED_COUNT=0
    IR_PRESERVATION_INCOMPLETE_COUNT=0
    IR_EVIDENCE_GAP_COUNT=0
    IR_TRANSACTION_BOUNDED=0
    IR_GLOBAL_FD_BOUNDED=0
    IR_NETNS_BOUNDED=0
    IR_CANDIDATE_BOUNDED=0

    ir_run_action precheck_identity PRECHECK blocking module_precheck_identity
    ir_run_action precheck_capabilities PRECHECK core-gap module_precheck_capabilities
    ir_run_action precheck_space PRECHECK blocking module_precheck_space
    ir_run_action core_network_proc CORE_VOLATILE core-gap module_core_network_proc
    ir_run_action network_host_commands CORE_VOLATILE supplemental-gap module_network_host_commands
    ir_run_action core_proc_snapshot CORE_VOLATILE blocking module_core_proc_snapshot
    ir_run_action priority_process_transactions PRIORITY_PRESERVATION core-gap module_priority_process_transactions
    ir_run_action kernel_baseline BASELINE_COVERAGE core-gap module_kernel_baseline
    ir_run_action accounts_baseline BASELINE_COVERAGE core-gap module_accounts_baseline
    ir_run_action persistence_baseline BASELINE_COVERAGE core-gap module_persistence_baseline
    ir_run_action logs_baseline BASELINE_COVERAGE core-gap module_logs_baseline
    ir_run_action home_coverage BASELINE_COVERAGE core-gap module_home_coverage
    ir_run_action filesystem_roots BASELINE_COVERAGE core-gap module_filesystem_roots
    ir_run_action evidence_file_preservation PRIORITY_PRESERVATION core-gap module_evidence_file_preservation
    ir_run_action container_baseline BASELINE_COVERAGE supplemental-gap module_container_baseline
    ir_run_action priority_sample_validation PRESEAL_VALIDATION sample-blocking module_priority_sample_validation
    ir_run_action preseal_validation PRESEAL_VALIDATION blocking module_preseal_validation

    # Finalization is a separate, explicitly bounded phase.  The previous
    # action deadline must never leak into manifest/archive commands, and the
    # phase must never become unbounded merely because action execution ended.
    IR_EVIDENCE_BUDGET_ENFORCED=0
    export IR_EVIDENCE_BUDGET_ENFORCED
    _ir_finalize_now=$(ir_monotonic_sec 2>/dev/null) || ir_die '无法建立封存阶段单调时钟边界'
    IR_ACTION_DEADLINE_MONO_SEC=$((_ir_finalize_now + FINALIZE_TIMEOUT_SEC))
    IR_ITEM_DEADLINE_MONO_SEC=0
    ir_write_readme || ir_die '写入 README 失败'
    ir_write_integrity_state || ir_die '写入包内状态失败'
    if ! ir_generate_manifest; then
        ir_die 'manifest 生成失败；保留未封装目录供人工检查'
    fi

    if [ "$NO_ARCHIVE" -eq 1 ]; then
        ir_log "目录证据已生成: $IR_ROOT"
        ir_log "包内 manifest: $IR_ROOT/SHA256SUMS"
        ir_log "请在工作站使用可信分析器 verify 该目录"
        ir_log "Collector exit code: 20 (DIRECTORY_ONLY_UNSEALED)"
        ir_cleanup_runtime_indexes
        return 20
    fi

    if ir_create_archive_and_receipt; then
        ir_log "Archive: $IR_ARCHIVE_PATH"
        ir_log "Receipt: $IR_RECEIPT_PATH"
        ir_log "SHA-256: $IR_ARCHIVE_HASH_PATH"
        ir_log "Pre-seal disposition: $DISPOSITION"
        ir_log "Collector exit code: $IR_FINAL_EXIT_CODE"
        if [ -d "$IR_PROCESS_RAW_RECOVERY_ROOT" ]; then
            ir_warn "进程松散原始证据回退副本仍保留在: $IR_PROCESS_RAW_RECOVERY_ROOT"
            ir_warn "仅在可信工作站 verify 归档通过后人工清理该目录"
        fi
        _ir_main_final_rc=$IR_FINAL_EXIT_CODE
        ir_cleanup_runtime_indexes
        return "$_ir_main_final_rc"
    fi
    ir_warn "归档失败；目录证据和内部 manifest 仍保留在 $IR_ROOT"
    [ ! -d "$IR_PROCESS_RAW_RECOVERY_ROOT" ] || \
        ir_warn "包外进程原始证据回退目录: $IR_PROCESS_RAW_RECOVERY_ROOT"
    ir_cleanup_runtime_indexes
    return 20
}

if [ "${IR_INTERNAL_ACTION_WORKER:-0}" = 1 ] && [ "${1:-}" = --ir-internal-action-worker ]; then
    shift
    ir_internal_action_worker "$@"
    exit $?
fi

ir_main "$@"
exit $?
