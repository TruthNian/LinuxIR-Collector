ir_capture_priority_fd_snapshot() {
    _ir_cfps_pid=$1
    _ir_cfps_dir=$2
    _ir_cfps_phase=$3
    _ir_cfps_max=${MAX_FD_PER_PRIORITY_PROCESS:-4096}
    _ir_cfps_snapshot_id="${_ir_cfps_phase}_$(ir_monotonic_ns 2>/dev/null || printf '0')"
    _ir_cfps_index="$_ir_cfps_dir/fd_${_ir_cfps_phase}_index.tsv"
    _ir_cfps_state="$_ir_cfps_dir/fd_snapshots.tsv"
    if [ ! -s "$_ir_cfps_state" ]; then
        printf 'snapshot_id\tphase\tstart_epoch\tstart_monotonic_ns\tend_epoch\tend_monotonic_ns\tobserved_fds\tsocket_fds\tbounded\tsnapshot_state\tread_failures\n' > "$_ir_cfps_state"
    fi
    printf 'snapshot_id\tfd\ttarget_path_hex\ttarget_raw_ref\ttarget_kind\tsocket_inode\n' > "$_ir_cfps_index"
    _ir_cfps_start_epoch=$(ir_now_epoch)
    _ir_cfps_start_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
    _ir_cfps_count=0
    _ir_cfps_socket_count=0
    _ir_cfps_bounded=0
    _ir_cfps_read_failures=0
    _ir_cfps_snapshot_state=SUCCESS
    [ -d "/proc/$_ir_cfps_pid/fd" ] || {
        _ir_cfps_snapshot_state=RACED
        [ -d "/proc/$_ir_cfps_pid" ] && _ir_cfps_snapshot_state=DENIED
        printf '%s\t%s\t%s\t%s\t%s\t%s\t0\t0\t0\t%s\t0\n' \
            "$_ir_cfps_snapshot_id" "$_ir_cfps_phase" "$_ir_cfps_start_epoch" \
            "$_ir_cfps_start_mono" "$_ir_cfps_start_epoch" "$_ir_cfps_start_mono" \
            "$_ir_cfps_snapshot_state" >> "$_ir_cfps_state"
        ir_record_output "${_ir_cfps_index#"$IR_ROOT"/}"
        ir_record_output "${_ir_cfps_state#"$IR_ROOT"/}"
        IR_PRIORITY_FD_SNAPSHOT_ID=$_ir_cfps_snapshot_id
        IR_PRIORITY_FD_SOCKET_COUNT=0
        IR_PRIORITY_FD_BOUNDED=0
        IR_PRIORITY_FD_RESULT=$_ir_cfps_snapshot_state
        IR_PRIORITY_FD_READ_FAILURES=0
        return 0
    }
    for _ir_fd_path in /proc/"$_ir_cfps_pid"/fd/[0-9]*
    do
        [ -L "$_ir_fd_path" ] || continue
        _ir_cfps_count=$((_ir_cfps_count + 1))
        if [ "$_ir_cfps_count" -gt "$_ir_cfps_max" ]; then
            IR_TRANSACTION_BOUNDED=1
            _ir_cfps_bounded=1
            break
        fi
        _ir_fd=${_ir_fd_path##*/}
        _ir_target_file="$_ir_cfps_dir/fd_${_ir_cfps_phase}_${_ir_fd}_target.raw"
        if ! ir_readlink_raw "$_ir_fd_path" "$_ir_target_file"; then
            _ir_cfps_read_failures=$((_ir_cfps_read_failures + 1))
            continue
        fi
        _ir_target=''
        IFS= read -r _ir_target < "$_ir_target_file" || :
        # Hex encoding is only needed for socket targets in the priority
        # transaction.  The raw target remains preserved for every descriptor;
        # skipping redundant external hex conversion for ordinary FDs keeps
        # the network snapshot close to the process identity/sample snapshot.
        _ir_hex=UNAVAILABLE
        _ir_kind=NON_SOCKET
        _ir_inode=NONE
        case $_ir_target in
            'socket:['*']')
                _ir_kind=SOCKET
                _ir_hex=$(ir_file_hex "$_ir_target_file" 2>/dev/null) || _ir_hex=UNAVAILABLE
                _ir_inode=${_ir_target#socket:[}
                _ir_inode=${_ir_inode%]}
                ir_is_uint "$_ir_inode" || _ir_inode=UNKNOWN
                [ "$_ir_inode" = UNKNOWN ] || _ir_cfps_socket_count=$((_ir_cfps_socket_count + 1))
                ;;
        esac
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_cfps_snapshot_id" "$_ir_fd" "$_ir_hex" "${_ir_target_file#"$IR_ROOT"/}" \
            "$_ir_kind" "$_ir_inode" >> "$_ir_cfps_index"
        ir_record_output "${_ir_target_file#"$IR_ROOT"/}"
    done
    _ir_cfps_end_epoch=$(ir_now_epoch)
    _ir_cfps_end_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
    if [ "$_ir_cfps_bounded" -gt 0 ]; then
        _ir_cfps_snapshot_state=BOUNDED_COUNT
    elif [ "$_ir_cfps_read_failures" -gt 0 ]; then
        _ir_cfps_snapshot_state=PARTIAL
    elif [ "$_ir_cfps_count" -eq 0 ]; then
        _ir_cfps_snapshot_state=EMPTY_VALIDATED
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_cfps_snapshot_id" "$_ir_cfps_phase" "$_ir_cfps_start_epoch" "$_ir_cfps_start_mono" \
        "$_ir_cfps_end_epoch" "$_ir_cfps_end_mono" "$_ir_cfps_count" "$_ir_cfps_socket_count" \
        "$_ir_cfps_bounded" "$_ir_cfps_snapshot_state" "$_ir_cfps_read_failures" >> "$_ir_cfps_state"
    ir_record_output "${_ir_cfps_index#"$IR_ROOT"/}"
    ir_record_output "${_ir_cfps_state#"$IR_ROOT"/}"
    IR_PRIORITY_FD_SNAPSHOT_ID=$_ir_cfps_snapshot_id
    IR_PRIORITY_FD_SOCKET_COUNT=$_ir_cfps_socket_count
    IR_PRIORITY_FD_BOUNDED=$_ir_cfps_bounded
    IR_PRIORITY_FD_RESULT=$_ir_cfps_snapshot_state
    IR_PRIORITY_FD_READ_FAILURES=$_ir_cfps_read_failures
    return 0
}

ir_capture_priority_fdinfo_from_index() {
    _ir_cpfi_pid=$1
    _ir_cpfi_dir=$2
    _ir_cpfi_index=$3
    while IFS="$IR_TAB" read -r _ir_snap _ir_fd _ir_hex _ir_ref _ir_kind _ir_inode
    do
        [ "$_ir_snap" = snapshot_id ] && continue
        ir_is_uint "$_ir_fd" || continue
        ir_safe_copy_if_readable "/proc/$_ir_cpfi_pid/fdinfo/$_ir_fd" \
            "$_ir_cpfi_dir/fd_post_${_ir_fd}_info.raw" || :
    done < "$_ir_cpfi_index"
}

ir_capture_priority_network_tables() {
    _ir_cpnt_pid=$1
    _ir_cpnt_dir=$2
    _ir_cpnt_fd_snapshot_id=${3:-UNKNOWN}
    _ir_cpnt_timeout=${PRIORITY_NET_TABLE_TIMEOUT_SEC:-15}
    _ir_cpnt_table_max=${MAX_PRIORITY_NET_TABLE_BYTES:-1048576}
    _ir_cpnt_transaction_max=${MAX_PRIORITY_NET_TRANSACTION_BYTES:-4194304}
    _ir_cpnt_action_max=${MAX_PRIORITY_NET_ACTION_BYTES:-33554432}
    _ir_cpnt_index=$_ir_cpnt_dir/net_index.tsv
    _ir_cpnt_netns=UNKNOWN
    if [ -r "$_ir_cpnt_dir/link_ns_net.raw" ]; then
        _ir_cpnt_netns_target=''
        IFS= read -r _ir_cpnt_netns_target < "$_ir_cpnt_dir/link_ns_net.raw" || :
        case $_ir_cpnt_netns_target in
            'net:['*']')
                _ir_cpnt_netns=${_ir_cpnt_netns_target#net:[}
                _ir_cpnt_netns=${_ir_cpnt_netns%]}
                ;;
        esac
    fi
    printf 'fd_snapshot_id\ttable_name\tnetns_inode\tsource_path\tartifact_ref\tcapture_start_epoch\tcapture_start_monotonic_ns\tcapture_end_epoch\tcapture_end_monotonic_ns\tstatus\tbytes\tlimit_bytes\tstderr_ref\traw_budget_state\n' > "$_ir_cpnt_index"
    _ir_cpnt_table_bytes=0
    _ir_cpnt_time_bound=0
    _ir_cpnt_byte_bound=0
    _ir_cpnt_fail=0
    _ir_cpnt_present=0
    _ir_cpnt_raw_budget_state=NOT_CONFIGURED
    _ir_cpnt_raw_budget_unavailable=0
    _ir_cpnt_raw_remaining=$_ir_cpnt_action_max
    if ir_is_uint "${RAW_BUDGET_BYTES:-}" && [ "${RAW_BUDGET_BYTES:-0}" -gt 0 ]; then
        _ir_cpnt_raw_budget_state=UNAVAILABLE
        _ir_cpnt_pkg=$(ir_package_bytes 2>/dev/null) || _ir_cpnt_pkg=''
        if ir_is_uint "$_ir_cpnt_pkg"; then
            _ir_cpnt_ceiling=$((${RAW_BUDGET_BYTES} - ${FINALIZE_RESERVE_BYTES:-0}))
            [ "$_ir_cpnt_ceiling" -gt 0 ] || _ir_cpnt_ceiling=$RAW_BUDGET_BYTES
            _ir_cpnt_raw_remaining=$((_ir_cpnt_ceiling - _ir_cpnt_pkg))
            [ "$_ir_cpnt_raw_remaining" -gt 0 ] || _ir_cpnt_raw_remaining=0
            _ir_cpnt_raw_budget_state=ENFORCED
        else
            _ir_cpnt_raw_budget_unavailable=1
        fi
    fi
    for _ir_cpnt_name in tcp tcp6 udp udp6 raw raw6 unix netlink
    do
        _ir_cpnt_start_epoch=$(ir_now_epoch)
        _ir_cpnt_start_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
        _ir_cpnt_src="/proc/$_ir_cpnt_pid/net/$_ir_cpnt_name"
        _ir_cpnt_dst="$_ir_cpnt_dir/net_${_ir_cpnt_name}.raw"
        rm -f -- "$_ir_cpnt_dst" "${_ir_cpnt_dst}.stderr.raw" 2>/dev/null || :
        _ir_cpnt_artifact=NONE
        _ir_cpnt_stderr=NONE
        _ir_cpnt_status=NOT_PRESENT
        _ir_cpnt_bytes=0
        _ir_cpnt_limit=0
        _ir_cpnt_rc=NOT_RUN
        if [ -r "$_ir_cpnt_src" ]; then
            _ir_cpnt_present=$((_ir_cpnt_present + 1))
            _ir_cpnt_remaining_action=$((_ir_cpnt_action_max - ${IR_PRIORITY_NET_BYTES_USED:-0}))
            _ir_cpnt_remaining_tx=$((_ir_cpnt_transaction_max - _ir_cpnt_table_bytes))
            _ir_cpnt_limit=$_ir_cpnt_table_max
            [ "$_ir_cpnt_limit" -le "$_ir_cpnt_remaining_action" ] || _ir_cpnt_limit=$_ir_cpnt_remaining_action
            [ "$_ir_cpnt_limit" -le "$_ir_cpnt_remaining_tx" ] || _ir_cpnt_limit=$_ir_cpnt_remaining_tx
            [ "$_ir_cpnt_limit" -le "$_ir_cpnt_raw_remaining" ] || _ir_cpnt_limit=$_ir_cpnt_raw_remaining
            if [ "$_ir_cpnt_limit" -le 0 ]; then
                _ir_cpnt_status=BOUNDED_BYTES
                _ir_cpnt_byte_bound=$((_ir_cpnt_byte_bound + 1))
            elif command -v dd >/dev/null 2>&1; then
                ir_run_bounded_command "$_ir_cpnt_timeout" "$_ir_cpnt_limit" \
                    "$_ir_cpnt_dst" "${_ir_cpnt_dst}.stderr.raw" dd "if=$_ir_cpnt_src" bs=4096
                _ir_cpnt_rc=$?
            elif command -v cat >/dev/null 2>&1; then
                ir_run_bounded_command "$_ir_cpnt_timeout" "$_ir_cpnt_limit" \
                    "$_ir_cpnt_dst" "${_ir_cpnt_dst}.stderr.raw" cat "$_ir_cpnt_src"
                _ir_cpnt_rc=$?
            else
                _ir_cpnt_rc=127
                _ir_cpnt_status=UNSUPPORTED
                _ir_cpnt_fail=$((_ir_cpnt_fail + 1))
            fi
            if [ -f "$_ir_cpnt_dst" ]; then
                _ir_cpnt_bytes=$(ir_file_bytes "$_ir_cpnt_dst" 2>/dev/null) || _ir_cpnt_bytes=0
                _ir_cpnt_artifact=${_ir_cpnt_dst#"$IR_ROOT"/}
                ir_record_output "$_ir_cpnt_artifact"
                _ir_cpnt_table_bytes=$((_ir_cpnt_table_bytes + _ir_cpnt_bytes))
                IR_PRIORITY_NET_BYTES_USED=$((IR_PRIORITY_NET_BYTES_USED + _ir_cpnt_bytes))
                _ir_cpnt_raw_remaining=$((_ir_cpnt_raw_remaining - _ir_cpnt_bytes))
                [ "$_ir_cpnt_raw_remaining" -gt 0 ] || _ir_cpnt_raw_remaining=0
            fi
            if [ "$_ir_cpnt_rc" != NOT_RUN ]; then
                case $_ir_cpnt_rc in
                    0)
                        if [ ! -f "$_ir_cpnt_dst" ]; then
                            _ir_cpnt_status=READ_FAILED
                            _ir_cpnt_fail=$((_ir_cpnt_fail + 1))
                        elif [ "$_ir_cpnt_bytes" -eq 0 ]; then
                            _ir_cpnt_status=EMPTY_VALIDATED
                        else
                            _ir_cpnt_status=FULL
                        fi
                        ;;
                    124) _ir_cpnt_status=BOUNDED_TIME; _ir_cpnt_time_bound=$((_ir_cpnt_time_bound + 1)) ;;
                    125) _ir_cpnt_status=BOUNDED_BYTES; _ir_cpnt_byte_bound=$((_ir_cpnt_byte_bound + 1)) ;;
                    127)
                        if [ "$_ir_cpnt_status" != UNSUPPORTED ]; then
                            _ir_cpnt_status=UNSUPPORTED
                            _ir_cpnt_fail=$((_ir_cpnt_fail + 1))
                        fi
                        ;;
                    *) _ir_cpnt_status=READ_FAILED; _ir_cpnt_fail=$((_ir_cpnt_fail + 1)) ;;
                esac
            fi
            if [ -s "${_ir_cpnt_dst}.stderr.raw" ]; then
                _ir_cpnt_stderr=${_ir_cpnt_dst#"$IR_ROOT"/}.stderr.raw
                ir_record_output "$_ir_cpnt_stderr"
            fi
        fi
        _ir_cpnt_end_epoch=$(ir_now_epoch)
        _ir_cpnt_end_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_cpnt_fd_snapshot_id" "$_ir_cpnt_name" "$_ir_cpnt_netns" "$_ir_cpnt_src" \
            "$_ir_cpnt_artifact" "$_ir_cpnt_start_epoch" "$_ir_cpnt_start_mono" \
            "$_ir_cpnt_end_epoch" "$_ir_cpnt_end_mono" "$_ir_cpnt_status" \
            "$_ir_cpnt_bytes" "$_ir_cpnt_limit" "$_ir_cpnt_stderr" "$_ir_cpnt_raw_budget_state" \
            >> "$_ir_cpnt_index"
    done
    ir_record_output "${_ir_cpnt_index#"$IR_ROOT"/}"
    if [ "$_ir_cpnt_present" -eq 0 ]; then
        IR_PRIORITY_NET_RESULT=DENIED
    elif [ "$_ir_cpnt_fail" -gt 0 ] || [ "$_ir_cpnt_raw_budget_unavailable" -gt 0 ]; then
        IR_PRIORITY_NET_RESULT=PARTIAL
    elif [ "$_ir_cpnt_time_bound" -gt 0 ]; then
        IR_PRIORITY_NET_RESULT=BOUNDED_TIME
    elif [ "$_ir_cpnt_byte_bound" -gt 0 ]; then
        IR_PRIORITY_NET_RESULT=BOUNDED_BYTES
    else
        IR_PRIORITY_NET_RESULT=SUCCESS
    fi
    return 0
}

ir_capture_priority_transaction() {
    _ir_cpt_process_id=$1
    _ir_cpt_pid=$2
    _ir_cpt_expected_start=$3
    _ir_cpt_tier=$4
    _ir_cpt_tx=$5
    _ir_cpt_ioc=$6
    IR_PRIORITY_NET_RESULT=UNKNOWN
    IR_PRIORITY_FD_PRE_RESULT=UNKNOWN
    IR_PRIORITY_FD_POST_RESULT=UNKNOWN
    _ir_cpt_dir="$IR_ROOT/01_raw/volatile/priority_transactions/$_ir_cpt_process_id/$_ir_cpt_tx"
    mkdir -p -- "$_ir_cpt_dir" || return 1
    _ir_cpt_pre=$(ir_proc_start_ticks "$_ir_cpt_pid" 2>/dev/null) || return 2
    if [ "$_ir_cpt_pre" != "$_ir_cpt_expected_start" ]; then
        printf '%s\t%s\t%s\t%s\t%s\tCHANGED_BEFORE_TRANSACTION\t0\tUNKNOWN\n' \
            "$_ir_cpt_process_id" "$_ir_cpt_pid" "$_ir_cpt_tx" "$_ir_cpt_expected_start" "$_ir_cpt_pre" \
            >> "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
        return 3
    fi

    for _ir_file in stat status cmdline comm cgroup loginuid sessionid maps smaps_rollup schedstat io limits
    do
        ir_safe_copy_if_readable "/proc/$_ir_cpt_pid/$_ir_file" "$_ir_cpt_dir/${_ir_file}.raw" || :
    done
    if [ "$SENSITIVE" = full ] && { [ "$_ir_cpt_tier" = A ] || [ "$_ir_cpt_ioc" = 1 ]; }; then
        ir_safe_copy_if_readable "/proc/$_ir_cpt_pid/environ" "$IR_ROOT/restricted/volatile/${_ir_cpt_process_id}_${_ir_cpt_tx}_environ.raw" || :
    fi
    ir_capture_proc_links "$_ir_cpt_pid" "$_ir_cpt_dir"
    _ir_sample_rc=0
    if [ "$_ir_cpt_tier" = A ] || [ "$_ir_cpt_ioc" = 1 ]; then
        # Preserve the highest-value executable before descriptor and network
        # enumeration can race process exit or cleanup.
        ir_sample_main_executable "$_ir_cpt_pid" "$_ir_cpt_expected_start" "$_ir_cpt_process_id" "$_ir_cpt_tx" || _ir_sample_rc=$?
    fi
    ir_capture_priority_fd_snapshot "$_ir_cpt_pid" "$_ir_cpt_dir" pre
    _ir_cpt_fd_pre_id=${IR_PRIORITY_FD_SNAPSHOT_ID:-UNKNOWN}
    _ir_cpt_fd_pre_result=${IR_PRIORITY_FD_RESULT:-UNKNOWN}
    IR_PRIORITY_FD_PRE_RESULT=$_ir_cpt_fd_pre_result
    ir_capture_priority_network_tables "$_ir_cpt_pid" "$_ir_cpt_dir" "$_ir_cpt_fd_pre_id"
    ir_capture_priority_fd_snapshot "$_ir_cpt_pid" "$_ir_cpt_dir" post
    _ir_cpt_fd_post_result=${IR_PRIORITY_FD_RESULT:-UNKNOWN}
    IR_PRIORITY_FD_POST_RESULT=$_ir_cpt_fd_post_result
    ir_capture_priority_fdinfo_from_index "$_ir_cpt_pid" "$_ir_cpt_dir" "$_ir_cpt_dir/fd_post_index.tsv"
    if ir_readlink_raw "/proc/$_ir_cpt_pid/ns/net" "$_ir_cpt_dir/link_ns_net_post.raw"; then
        ir_record_output "${_ir_cpt_dir#"$IR_ROOT"/}/link_ns_net_post.raw"
        _ir_cpt_net_pre=''
        _ir_cpt_net_post=''
        IFS= read -r _ir_cpt_net_pre < "$_ir_cpt_dir/link_ns_net.raw" || :
        IFS= read -r _ir_cpt_net_post < "$_ir_cpt_dir/link_ns_net_post.raw" || :
        if [ -n "$_ir_cpt_net_pre" ] && [ -n "$_ir_cpt_net_post" ] && [ "$_ir_cpt_net_pre" != "$_ir_cpt_net_post" ]; then
            # Preserve an already observed acquisition failure.  A namespace
            # change upgrades a clean result to CHANGED; when a byte/time bound
            # also occurred, PARTIAL communicates the compound evidence gap and
            # the per-table index retains the exact bound reason.
            case ${IR_PRIORITY_NET_RESULT:-UNKNOWN} in
                SUCCESS) IR_PRIORITY_NET_RESULT=CHANGED_DURING_READ ;;
                BOUNDED_TIME|BOUNDED_BYTES) IR_PRIORITY_NET_RESULT=PARTIAL ;;
                *) : ;;
            esac
        fi
    fi

    ir_sample_high_risk_mappings "$_ir_cpt_pid" "$_ir_cpt_expected_start" "$_ir_cpt_process_id" "$_ir_cpt_tx" "$_ir_cpt_dir/maps.raw" || {
        _ir_mapping_rc=$?
        [ "$_ir_sample_rc" -ne 0 ] || _ir_sample_rc=$_ir_mapping_rc
    }

    _ir_cpt_post=$(ir_proc_start_ticks "$_ir_cpt_pid" 2>/dev/null) || _ir_cpt_post=0
    if [ "$_ir_cpt_pre" = "$_ir_cpt_post" ]; then
        _ir_cpt_identity=STABLE
    else
        _ir_cpt_identity=CHANGED_DURING_READ
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_cpt_process_id" "$_ir_cpt_pid" "$_ir_cpt_tx" "$_ir_cpt_pre" "$_ir_cpt_post" \
        "$_ir_cpt_identity" "$_ir_sample_rc" "${IR_PRIORITY_NET_RESULT:-UNKNOWN}" >> "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
    [ "$_ir_cpt_identity" = STABLE ] || return 3
    [ "${_ir_sample_rc:-0}" -eq 0 ] || {
        [ "$_ir_sample_rc" -eq 75 ] && return 5
        return 4
    }
    return 0
}

ir_account_priority_transaction_result() {
    _ir_aptr_rc=$1
    case $_ir_aptr_rc in
        0) ;;
        3) _ir_tx_changed=$((_ir_tx_changed + 1)) ;;
        5) _ir_tx_bounded=$((_ir_tx_bounded + 1)) ;;
        *) _ir_tx_error=$((_ir_tx_error + 1)) ;;
    esac
    case ${IR_PRIORITY_NET_RESULT:-UNKNOWN} in
        PARTIAL|DENIED|CHANGED_DURING_READ) _ir_tx_network_partial=$((_ir_tx_network_partial + 1)) ;;
        BOUNDED_BYTES) _ir_tx_network_bytes=$((_ir_tx_network_bytes + 1)) ;;
        BOUNDED_TIME) _ir_tx_network_time=$((_ir_tx_network_time + 1)) ;;
        UNKNOWN) _ir_tx_network_unknown=$((_ir_tx_network_unknown + 1)) ;;
    esac
    case ${IR_PRIORITY_FD_PRE_RESULT:-UNKNOWN}:${IR_PRIORITY_FD_POST_RESULT:-UNKNOWN} in
        *PARTIAL*|*DENIED*|*RACED*) _ir_tx_fd_partial=$((_ir_tx_fd_partial + 1)) ;;
        *BOUNDED_COUNT*) _ir_tx_fd_bounded=$((_ir_tx_fd_bounded + 1)) ;;
        *UNKNOWN*) _ir_tx_fd_unknown=$((_ir_tx_fd_unknown + 1)) ;;
    esac
}

module_priority_process_transactions() {
    printf 'process_id\tpid\ttransaction_id\tstart_ticks_pre\tstart_ticks_post\tidentity_state\tsample_result\tnetwork_result\n' \
        > "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
    printf 'mapping_id\tprocess_id\taddress_range\tperms\tdev\tinode\tmapping_kind\tlabel_hex\tlocator_raw_ref\n' \
        > "$IR_ROOT/01_raw/volatile/mapping_observations.tsv"
    printf 'source_id\tprocess_id\tsource_kind\tlocator_raw_ref\tsha256\tbytes\tcompleteness\tcopy_state\tbinding_id\n' \
        > "$IR_ROOT/03_samples/sample_sources.tsv"
    printf 'source_id\tstage\trealtime_epoch\tmonotonic_ns\tstate\tartifact_ref\tsha256\tbytes\n' \
        > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
    printf 'binding_id\tprocess_id\tobject_kind\tsha256\tcompleteness\tidentity_state\n' \
        > "$IR_ROOT/03_samples/content_bindings.tsv"

    _ir_tx_count=0
    _ir_tx_changed=0
    _ir_tx_bounded=0
    _ir_tx_error=0
    _ir_tx_network_partial=0
    _ir_tx_network_bytes=0
    _ir_tx_network_time=0
    _ir_tx_network_unknown=0
    _ir_tx_fd_partial=0
    _ir_tx_fd_bounded=0
    _ir_tx_fd_unknown=0
    IR_PRIORITY_NET_BYTES_USED=0
    while IFS="$IR_TAB" read -r _ir_candidate_id _ir_process_id _ir_pid _ir_start _ir_tier _ir_deleted _ir_temp _ir_memfd _ir_map_deleted _ir_map_memfd _ir_map_rwx _ir_ioc
    do
        [ "$_ir_candidate_id" = candidate_id ] && continue
        [ -n "$_ir_candidate_id" ] || continue
        if ir_action_time_exceeded || ir_global_time_exceeded; then
            ir_set_action_status BOUNDED_TIME PRIORITY_TRANSACTION_DEADLINE
            break
        fi
        _ir_tx_count=$((_ir_tx_count + 1))
        ir_capture_priority_transaction "$_ir_process_id" "$_ir_pid" "$_ir_start" "$_ir_tier" tx1 "$_ir_ioc"
        _ir_rc=$?
        ir_account_priority_transaction_result "$_ir_rc"
    done < "$IR_ROOT/02_host_advisory/candidates.tsv"

    # Give every selected candidate its first transaction before spending a
    # second transaction on Tier-A stability. This keeps early Tier-A entries
    # from consuming the network/sample envelope ahead of later candidates.
    if [ -z "$IR_ACTION_STATUS" ]; then
        while IFS="$IR_TAB" read -r _ir_candidate_id _ir_process_id _ir_pid _ir_start _ir_tier _ir_deleted _ir_temp _ir_memfd _ir_map_deleted _ir_map_memfd _ir_map_rwx _ir_ioc
        do
            [ "$_ir_candidate_id" = candidate_id ] && continue
            [ "$_ir_tier" = A ] || continue
            if ir_action_time_exceeded || ir_global_time_exceeded; then
                ir_set_action_status BOUNDED_TIME PRIORITY_TRANSACTION_DEADLINE
                break
            fi
            _ir_tx_count=$((_ir_tx_count + 1))
            ir_capture_priority_transaction "$_ir_process_id" "$_ir_pid" "$_ir_start" "$_ir_tier" tx2 "$_ir_ioc"
            _ir_rc=$?
            ir_account_priority_transaction_result "$_ir_rc"
        done < "$IR_ROOT/02_host_advisory/candidates.tsv"
    fi

    ir_record_output 02_host_advisory/priority_transactions.tsv
    ir_record_output 01_raw/volatile/mapping_observations.tsv
    ir_record_output 03_samples/sample_sources.tsv
    ir_record_output 03_samples/sample_lifecycle.tsv
    ir_record_output 03_samples/content_bindings.tsv

    if [ -n "$IR_ACTION_STATUS" ]; then
        :
    elif [ "$_ir_tx_count" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED CANDIDATE_COUNT_ZERO
    elif [ "$_ir_tx_error" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_PRIORITY_TRANSACTIONS_FAILED
    elif [ "$_ir_tx_fd_partial" -gt 0 ] || [ "$_ir_tx_fd_unknown" -gt 0 ]; then
        ir_set_action_status PARTIAL PRIORITY_FD_CAPTURE_FAILED
    elif [ "$_ir_tx_network_partial" -gt 0 ] || [ "$_ir_tx_network_unknown" -gt 0 ]; then
        ir_set_action_status PARTIAL PRIORITY_NETWORK_CAPTURE_FAILED
    elif [ "$_ir_tx_changed" -gt 0 ]; then
        ir_set_action_status CHANGED_DURING_READ PROCESS_IDENTITY_CHANGED
    elif [ "$_ir_tx_bounded" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES PRIORITY_SAMPLE_BOUNDED
    elif [ "$_ir_tx_network_time" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME PRIORITY_NETWORK_BOUNDED
    elif [ "$_ir_tx_network_bytes" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES PRIORITY_NETWORK_BOUNDED
    elif [ "$_ir_tx_fd_bounded" -gt 0 ] || [ "${IR_TRANSACTION_BOUNDED:-0}" -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT FD_LIMIT_REACHED
    else
        ir_set_action_status SUCCESS PRIORITY_TRANSACTIONS_COMPLETE
    fi
    printf 'transactions=%s changed=%s bounded=%s errors=%s network_partial=%s network_time=%s network_bytes=%s network_unknown=%s fd_partial=%s fd_bounded=%s fd_unknown=%s samples=%s\n' \
        "$_ir_tx_count" "$_ir_tx_changed" "$_ir_tx_bounded" "$_ir_tx_error" \
        "$_ir_tx_network_partial" "$_ir_tx_network_time" "$_ir_tx_network_bytes" "$_ir_tx_network_unknown" \
        "$_ir_tx_fd_partial" "$_ir_tx_fd_bounded" "$_ir_tx_fd_unknown" "${IR_SAMPLE_COMPLETE_COUNT:-0}"
    [ "$_ir_tx_error" -eq 0 ] && [ "$_ir_tx_network_partial" -eq 0 ] && [ "$_ir_tx_network_unknown" -eq 0 ] \
        && [ "$_ir_tx_fd_partial" -eq 0 ] && [ "$_ir_tx_fd_unknown" -eq 0 ]
}
