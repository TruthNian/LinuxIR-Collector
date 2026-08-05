ir_capture_tool_record() {
    _ir_tool=$1
    _ir_tool_path=$(command -v "$_ir_tool" 2>/dev/null) || _ir_tool_path=''
    if [ -z "$_ir_tool_path" ]; then
        printf '%s\tMISSING\tNONE\tNONE\n' "$_ir_tool" >> "$IR_ROOT/00_case/tool_inventory.tsv"
        return 1
    fi
    _ir_tool_hex=$(ir_path_hex "$_ir_tool_path" 2>/dev/null) || _ir_tool_hex=UNAVAILABLE
    _ir_tool_hash=UNAVAILABLE
    [ -f "$_ir_tool_path" ] && _ir_tool_hash=$(ir_hash_file "$_ir_tool_path" 2>/dev/null || printf 'UNAVAILABLE')
    printf '%s\tPRESENT\t%s\t%s\n' "$_ir_tool" "$_ir_tool_hex" "$_ir_tool_hash" \
        >> "$IR_ROOT/00_case/tool_inventory.tsv"
    return 0
}

ir_record_supplied_component() {
    _ir_rsc_id=$1
    _ir_rsc_path=$2
    _ir_rsc_expected=$3
    [ -n "$_ir_rsc_path" ] || return 0
    _ir_rsc_hex=$(ir_path_hex "$_ir_rsc_path" 2>/dev/null) || _ir_rsc_hex=UNAVAILABLE
    _ir_rsc_observed=$(ir_hash_file "$_ir_rsc_path" 2>/dev/null) || _ir_rsc_observed=UNAVAILABLE
    if [ "$_ir_rsc_observed" = "$_ir_rsc_expected" ]; then
        _ir_rsc_state=HASH_MATCH_HOST_VERIFIER
    else
        _ir_rsc_state=HASH_MISMATCH_OR_UNAVAILABLE
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
    fi
    printf '%s\t%s\t%s\t%s\t%s\tNOT_EXECUTED_CANDIDATE_RELEASE\n' \
        "$_ir_rsc_id" "$_ir_rsc_state" "$_ir_rsc_hex" "$_ir_rsc_expected" "$_ir_rsc_observed" \
        >> "$IR_ROOT/00_case/supplied_components.tsv"
}

module_precheck_identity() {
    _ir_uid=UNKNOWN
    if command -v id >/dev/null 2>&1; then
        _ir_uid=$(id -u 2>/dev/null) || _ir_uid=UNKNOWN
        id > "$IR_ROOT/01_raw/kernel/precheck_id.raw" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw" || :
        ir_record_output 01_raw/kernel/precheck_id.raw
    fi

    ir_safe_copy_if_readable /proc/self/status "$IR_ROOT/01_raw/kernel/collector_self_status.raw" || :
    ir_safe_copy_if_readable /proc/self/cgroup "$IR_ROOT/01_raw/kernel/collector_self_cgroup.raw" || :
    ir_safe_copy_if_readable /proc/self/mountinfo "$IR_ROOT/01_raw/kernel/collector_mountinfo.raw" || :
    ir_safe_copy_if_readable /proc/uptime "$IR_ROOT/01_raw/kernel/proc_uptime.raw" || :
    ir_safe_copy_if_readable /proc/sys/kernel/random/boot_id "$IR_ROOT/01_raw/kernel/boot_id.raw" || :
    ir_safe_copy_if_readable /etc/os-release "$IR_ROOT/01_raw/kernel/os_release.raw" || :
    ir_safe_copy_if_readable /proc/version "$IR_ROOT/01_raw/kernel/proc_version.raw" || :
    ir_safe_copy_if_readable /proc/meminfo "$IR_ROOT/01_raw/kernel/proc_meminfo.raw" || :
    ir_safe_copy_if_readable /proc/loadavg "$IR_ROOT/01_raw/kernel/proc_loadavg.raw" || :

    _ir_collector_path=${0-UNKNOWN}
    _ir_collector_hex=$(ir_path_hex "$_ir_collector_path" 2>/dev/null) || _ir_collector_hex=UNAVAILABLE
    if [ -f "$_ir_collector_path" ]; then
        _ir_collector_hash=$(ir_hash_file "$_ir_collector_path" 2>/dev/null) || _ir_collector_hash=UNAVAILABLE
    else
        _ir_collector_hash=UNAVAILABLE
    fi
    printf 'collector_pid\tcollector_ppid\tcollector_path_hex\tcollector_sha256\n%s\t%s\t%s\t%s\n' \
        "$$" "${PPID:-UNKNOWN}" "$_ir_collector_hex" "$_ir_collector_hash" \
        > "$IR_ROOT/00_case/collector_identity.tsv"
    ir_record_output 00_case/collector_identity.tsv

    printf 'clock_id\trealtime_epoch\tmonotonic_ns\ttimezone_raw_ref\n' > "$IR_ROOT/00_case/clock.tsv"
    if command -v date >/dev/null 2>&1; then
        date '+%Z %z' > "$IR_ROOT/01_raw/kernel/timezone.raw" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw" || :
    else
        : > "$IR_ROOT/01_raw/kernel/timezone.raw"
    fi
    printf 'precheck\t%s\t%s\t%s\n' "$(ir_now_epoch)" "$(ir_monotonic_ns)" \
        '01_raw/kernel/timezone.raw' >> "$IR_ROOT/00_case/clock.tsv"
    ir_record_output 00_case/clock.tsv

    if [ "$_ir_uid" != 0 ]; then
        ir_set_action_status DENIED ROOT_REQUIRED
        printf 'root_required\n'
        return 13
    fi
    ir_set_action_status SUCCESS IDENTITY_AND_CLOCK_CAPTURED
    printf 'precheck_identity_complete\n'
    return 0
}

module_precheck_capabilities() {
    printf 'tool\tstate\tpath_hex\tsha256\n' > "$IR_ROOT/00_case/tool_inventory.tsv"
    _ir_present=0
    _ir_missing=0
    for _ir_tool in sh date id mkdir rm mv cp dd od tr wc du stat readlink find sort xargs tar gzip sha256sum openssl awk sed grep getconf df sync ip ss journalctl systemctl crontab getfacl getcap lsattr setsid
    do
        if ir_capture_tool_record "$_ir_tool"; then
            _ir_present=$((_ir_present + 1))
        else
            _ir_missing=$((_ir_missing + 1))
        fi
    done
    ir_record_output 00_case/tool_inventory.tsv

    printf 'capability\tstate\tsource\n' > "$IR_ROOT/00_case/capability_matrix.tsv"
    for _ir_node in proc proc_pid proc_net proc_modules proc_mounts sysfs cgroup
    do
        case $_ir_node in
            proc) _ir_path=/proc ;;
            proc_pid) _ir_path=/proc/self/stat ;;
            proc_net) _ir_path=/proc/net/tcp ;;
            proc_modules) _ir_path=/proc/modules ;;
            proc_mounts) _ir_path=/proc/self/mountinfo ;;
            sysfs) _ir_path=/sys ;;
            cgroup) _ir_path=/proc/self/cgroup ;;
        esac
        if [ -r "$_ir_path" ]; then
            printf '%s\tAVAILABLE\tHOST_KERNEL_VIEW\n' "$_ir_node"
        else
            printf '%s\tUNAVAILABLE\tHOST_KERNEL_VIEW\n' "$_ir_node"
        fi
    done >> "$IR_ROOT/00_case/capability_matrix.tsv"
    ir_record_output 00_case/capability_matrix.tsv
    ir_record_supplied_component toolbox "$TOOLBOX" "$TOOLBOX_SHA256"
    ir_record_supplied_component probe "$PROBE" "$PROBE_SHA256"
    ir_record_output 00_case/supplied_components.tsv

    if ! command -v sha256sum >/dev/null 2>&1 && ! command -v openssl >/dev/null 2>&1; then
        ir_set_action_status UNSUPPORTED NO_SHA256_IMPLEMENTATION
        printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
        return 127
    fi
    if [ ! -r /proc/self/stat ] || [ ! -r /proc/net/tcp ]; then
        ir_set_action_status DENIED CORE_PROCFS_UNAVAILABLE
        printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
        return 13
    fi
    ir_set_action_status SUCCESS CAPABILITY_MATRIX_RECORDED
    printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
    return 0
}

module_precheck_space() {
    _ir_space_file="$IR_ROOT/01_raw/kernel/output_space.raw"
    if command -v df >/dev/null 2>&1; then
        df -Pk "$IR_OUTPUT_PARENT" > "$_ir_space_file" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw"
        _ir_rc=$?
        if [ "$_ir_rc" -eq 0 ]; then
            ir_record_output 01_raw/kernel/output_space.raw
            _ir_last=''
            while IFS= read -r _ir_line; do [ -n "$_ir_line" ] && _ir_last=$_ir_line; done < "$_ir_space_file"
            set -- $_ir_last
            _ir_avail_kb=${4:-0}
            if ir_is_uint "$_ir_avail_kb"; then
                _ir_avail_bytes=$((_ir_avail_kb * 1024))
                if [ "$_ir_avail_bytes" -lt "$FINALIZE_RESERVE_BYTES" ]; then
                    ir_set_action_status DENIED FINALIZE_RESERVE_UNAVAILABLE
                    return 28
                fi
            else
                ir_set_action_status PARTIAL SPACE_PARSE_FAILED
                return 1
            fi
            ir_set_action_status SUCCESS SPACE_RECORDED
            return 0
        fi
    fi
    ir_set_action_status UNSUPPORTED DF_UNAVAILABLE_OR_FAILED
    return 127
}
