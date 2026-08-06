ir_capture_tool_record() {
    _ir_tool=$1
    _ir_tool_path=$(command -v "$_ir_tool" 2>/dev/null) || _ir_tool_path=''
    if [ -z "$_ir_tool_path" ]; then
        printf '%s\tMISSING\tNONE\tNONE\tUNAVAILABLE\tUNAVAILABLE\n' "$_ir_tool" \
            >> "$IR_ROOT/00_case/tool_inventory.tsv"
        return 1
    fi
    _ir_tool_hex=$(ir_path_hex "$_ir_tool_path" 2>/dev/null) || _ir_tool_hex=UNAVAILABLE
    _ir_tool_identity=$(ir_file_identity "$_ir_tool_path" 2>/dev/null) || _ir_tool_identity=UNAVAILABLE
    _ir_tool_provider=UNAVAILABLE
    _ir_tool_strength=UNAVAILABLE
    if ir_identity_decode "$_ir_tool_identity"; then
        _ir_tool_provider=$IR_IDENTITY_PROVIDER
        _ir_tool_strength=$IR_IDENTITY_STRENGTH
    fi
    _ir_tool_object_id=''
    while IFS="$IR_TAB" read -r _ir_obj_id _ir_obj_provider _ir_obj_strength \
        _ir_obj_identity _ir_obj_path_hex
    do
        [ "$_ir_obj_id" = object_id ] && continue
        [ "$_ir_tool_identity" != UNAVAILABLE ] || continue
        if [ "$_ir_obj_identity" = "$_ir_tool_identity" ]; then
            _ir_tool_object_id=$_ir_obj_id
            break
        fi
    done < "$IR_ROOT/00_case/tool_objects.tsv"
    if [ -z "$_ir_tool_object_id" ]; then
        IR_TOOL_OBJECT_SEQ=$((IR_TOOL_OBJECT_SEQ + 1))
        _ir_tool_object_id=$(printf 'tool-object-%04d' "$IR_TOOL_OBJECT_SEQ")
        printf '%s\t%s\t%s\t%s\t%s\n' "$_ir_tool_object_id" "$_ir_tool_provider" \
            "$_ir_tool_strength" "$_ir_tool_identity" "$_ir_tool_hex" \
            >> "$IR_ROOT/00_case/tool_objects.tsv"
    fi
    # Host tool hashes are intentionally absent: without a trusted baseline
    # they do not support a collection decision.  Identity objects still show
    # aliases such as many BusyBox applets without repeatedly reading the same
    # executable.  Supplied toolbox/probe and evidence manifests remain hashed.
    printf '%s\tPRESENT\t%s\t%s\t%s\t%s\n' "$_ir_tool" "$_ir_tool_hex" \
        "$_ir_tool_object_id" "$_ir_tool_provider" "$_ir_tool_strength" \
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
    printf '%s\t%s\t%s\t%s\t%s\tVERIFIED_ONLY_NOT_EXECUTED\n' \
        "$_ir_rsc_id" "$_ir_rsc_state" "$_ir_rsc_hex" "$_ir_rsc_expected" "$_ir_rsc_observed" \
        >> "$IR_ROOT/00_case/supplied_components.tsv"
}

module_precheck_identity() {
    # Evidence labelled as the collector process must name the action worker
    # explicitly.  Passing /proc/self to dd/cp would capture the helper
    # process instead of the collector shell.
    _ir_precheck_proc_root="/proc/$$"
    _ir_uid=UNKNOWN
    if command -v id >/dev/null 2>&1; then
        _ir_uid=$(id -u 2>/dev/null) || _ir_uid=UNKNOWN
        id > "$IR_ROOT/01_raw/kernel/precheck_id.raw" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw" || :
        ir_record_output 01_raw/kernel/precheck_id.raw
    fi

    ir_safe_copy_if_readable "$_ir_precheck_proc_root/status" "$IR_ROOT/01_raw/kernel/collector_self_status.raw" || :
    ir_safe_copy_if_readable "$_ir_precheck_proc_root/cgroup" "$IR_ROOT/01_raw/kernel/collector_self_cgroup.raw" || :
    ir_safe_copy_if_readable "$_ir_precheck_proc_root/mountinfo" "$IR_ROOT/01_raw/kernel/collector_mountinfo.raw" || :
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

    _ir_clock_now=$(ir_now_epoch)
    _ir_clock_reference=NONE
    _ir_clock_offset=UNKNOWN
    _ir_clock_trust=UNSPECIFIED
    if ir_is_uint "${REFERENCE_EPOCH:-}"; then
        _ir_clock_reference=$REFERENCE_EPOCH
        _ir_clock_offset=$((_ir_clock_now - REFERENCE_EPOCH))
        _ir_clock_abs=$_ir_clock_offset
        [ "$_ir_clock_abs" -ge 0 ] || _ir_clock_abs=$((-_ir_clock_abs))
        if [ "$_ir_clock_abs" -le 300 ]; then
            _ir_clock_trust=TRUSTED_WITHIN_300_SECONDS
        else
            _ir_clock_trust=UNTRUSTED_REFERENCE_SKEW
        fi
    fi
    printf 'clock_id\trealtime_epoch\tmonotonic_ns\ttimezone_raw_ref\treference_epoch\toffset_seconds\ttrust_state\n' > "$IR_ROOT/00_case/clock.tsv"
    if command -v date >/dev/null 2>&1; then
        date '+%Z %z' > "$IR_ROOT/01_raw/kernel/timezone.raw" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw" || :
    else
        : > "$IR_ROOT/01_raw/kernel/timezone.raw"
    fi
    printf 'precheck\t%s\t%s\t%s\t%s\t%s\t%s\n' "$_ir_clock_now" "$(ir_monotonic_ns)" \
        '01_raw/kernel/timezone.raw' "$_ir_clock_reference" "$_ir_clock_offset" "$_ir_clock_trust" \
        >> "$IR_ROOT/00_case/clock.tsv"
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
    printf 'tool\tstate\tpath_hex\tobject_id\tidentity_provider\tidentity_strength\n' \
        > "$IR_ROOT/00_case/tool_inventory.tsv"
    printf 'object_id\tidentity_provider\tidentity_strength\tidentity_record\tcanonical_path_hex\n' \
        > "$IR_ROOT/00_case/tool_objects.tsv"
    IR_TOOL_OBJECT_SEQ=0
    _ir_present=0
    _ir_missing=0
    for _ir_tool in sh date id mkdir rm mv cp dd od tr wc du stat readlink find sort xargs tar gzip sha256sum openssl awk sed grep getconf df sync sleep ip ss journalctl systemctl crontab getfacl getcap lsattr setsid
    do
        if ir_capture_tool_record "$_ir_tool"; then
            _ir_present=$((_ir_present + 1))
        else
            _ir_missing=$((_ir_missing + 1))
        fi
    done
    ir_record_output 00_case/tool_inventory.tsv
    ir_record_output 00_case/tool_objects.tsv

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

    _ir_identity_state=UNAVAILABLE
    if command -v ir_identity_provider_detect >/dev/null 2>&1; then
        _ir_identity_state=$(ir_identity_provider_detect 2>/dev/null) || _ir_identity_state=UNAVAILABLE
    elif command -v stat >/dev/null 2>&1 && stat -Lc '%d:%i:%s:%Y:%f' -- /proc/self/exe >/dev/null 2>&1; then
        _ir_identity_state=PRIMARY_STAT
    fi
    printf 'file_identity\t%s\tFUNCTION_PROBE\n' "$_ir_identity_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_archive_state=$(ir_probe_archive_backend 2>/dev/null) || _ir_archive_state=UNAVAILABLE
    printf 'archive_gzip\t%s\tFUNCTION_PROBE\n' "$_ir_archive_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_sha256_state=$(ir_sha256_backend_detect /proc/self/stat 10 \
        "$IR_CURRENT_ACTION_DIR/sha256_backend_probe" 2>/dev/null) || _ir_sha256_state=UNAVAILABLE
    printf 'manifest_sha256\t%s\tFUNCTION_PROBE\n' "$_ir_sha256_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_metadata_state=UNAVAILABLE
    if command -v find >/dev/null 2>&1 && find /proc/self -maxdepth 0 -printf '' >/dev/null 2>&1; then
        _ir_metadata_state=GNU_FIND_METADATA
    elif command -v ir_portable_metadata_supported >/dev/null 2>&1 && ir_portable_metadata_supported; then
        _ir_metadata_state=PORTABLE_NUL_METADATA
    elif command -v find >/dev/null 2>&1 && find /proc/self -maxdepth 0 -print0 >/dev/null 2>&1; then
        _ir_metadata_state=PATH_ONLY
    fi
    printf 'metadata_walk\t%s\tFUNCTION_PROBE\n' "$_ir_metadata_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_self_state=$(sed -n 's/^state[[:space:]]*//p' "$IR_ROOT/99_diagnostics/self_image.tsv" 2>/dev/null | head -n 1)
    if [ "$_ir_self_state" = PINNED ] && command -v setsid >/dev/null 2>&1; then
        _ir_isolation_state=PROCESS_GROUP
    else
        _ir_isolation_state=PROCESS_TREE_FALLBACK
    fi
    printf 'action_isolation\t%s\tSELF_IMAGE_AND_SETSID\n' "$_ir_isolation_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"
    ir_record_output 00_case/capability_matrix.tsv
    ir_record_supplied_component toolbox "$TOOLBOX" "$TOOLBOX_SHA256"
    ir_record_supplied_component probe "$PROBE" "$PROBE_SHA256"
    ir_record_output 00_case/supplied_components.tsv

    if [ "$_ir_sha256_state" = UNAVAILABLE ]; then
        ir_set_action_status UNSUPPORTED NO_SHA256_IMPLEMENTATION
        printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
        return 127
    fi
    if [ ! -r /proc/self/stat ] || [ ! -r /proc/net/tcp ]; then
        ir_set_action_status DENIED CORE_PROCFS_UNAVAILABLE
        printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
        return 13
    fi
    _ir_core_gap=0
    _ir_functional_fallback=0
    [ "$_ir_identity_state" != UNAVAILABLE ] || _ir_core_gap=1
    case $_ir_identity_state in *_STRONG) ;; UNAVAILABLE) ;; *) _ir_functional_fallback=1 ;; esac
    [ "$_ir_archive_state" != UNAVAILABLE ] || _ir_core_gap=1
    case $_ir_archive_state in PIPELINE_TAR_GZIP) _ir_functional_fallback=1 ;; esac
    case $_ir_metadata_state in
        GNU_FIND_METADATA) ;;
        PORTABLE_NUL_METADATA) _ir_functional_fallback=1 ;;
        *) _ir_core_gap=1 ;;
    esac
    [ "$_ir_isolation_state" = PROCESS_GROUP ] || _ir_functional_fallback=1
    if [ "$_ir_core_gap" -gt 0 ]; then
        ir_set_action_status PARTIAL CORE_CAPABILITY_FALLBACK_OR_GAP
    elif [ "$_ir_functional_fallback" -gt 0 ]; then
        ir_set_action_status SUCCESS CAPABILITY_MATRIX_RECORDED_WITH_FUNCTIONAL_FALLBACK
    else
        ir_set_action_status SUCCESS CAPABILITY_MATRIX_RECORDED
    fi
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
