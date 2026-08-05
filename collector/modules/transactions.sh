ir_capture_priority_fd() {
    _ir_cpf_pid=$1
    _ir_cpf_dir=$2
    _ir_cpf_index=$3
    _ir_cpf_count=0
    [ -d "/proc/$_ir_cpf_pid/fd" ] || return 0
    for _ir_fd_path in /proc/"$_ir_cpf_pid"/fd/[0-9]*
    do
        [ -L "$_ir_fd_path" ] || continue
        _ir_cpf_count=$((_ir_cpf_count + 1))
        if [ "$_ir_cpf_count" -gt "$MAX_FD_PER_PRIORITY_PROCESS" ]; then
            IR_TRANSACTION_BOUNDED=1
            break
        fi
        _ir_fd=${_ir_fd_path##*/}
        _ir_target_file="$_ir_cpf_dir/fd_${_ir_fd}_target.raw"
        if ir_readlink_raw "$_ir_fd_path" "$_ir_target_file"; then
            _ir_target=''
            IFS= read -r _ir_target < "$_ir_target_file" || :
            _ir_hex=$(ir_file_hex "$_ir_target_file" 2>/dev/null) || _ir_hex=UNAVAILABLE
            printf '%s\t%s\t%s\t%s\n' "$_ir_fd" "$_ir_hex" "${_ir_target_file#"$IR_ROOT"/}" SAME_TRANSACTION \
                >> "$_ir_cpf_index"
            ir_record_output "${_ir_target_file#"$IR_ROOT"/}"
        fi
        ir_safe_copy_if_readable "/proc/$_ir_cpf_pid/fdinfo/$_ir_fd" "$_ir_cpf_dir/fd_${_ir_fd}_info.raw" || :
    done
}

ir_capture_priority_transaction() {
    _ir_cpt_process_id=$1
    _ir_cpt_pid=$2
    _ir_cpt_expected_start=$3
    _ir_cpt_tier=$4
    _ir_cpt_tx=$5
    _ir_cpt_ioc=$6
    _ir_cpt_dir="$IR_ROOT/01_raw/volatile/priority_transactions/$_ir_cpt_process_id/$_ir_cpt_tx"
    mkdir -p -- "$_ir_cpt_dir" || return 1
    _ir_cpt_pre=$(ir_proc_start_ticks "$_ir_cpt_pid" 2>/dev/null) || return 2
    if [ "$_ir_cpt_pre" != "$_ir_cpt_expected_start" ]; then
        printf '%s\t%s\t%s\t%s\t%s\tCHANGED_BEFORE_TRANSACTION\n' \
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
    printf 'fd\ttarget_path_hex\ttarget_raw_ref\ttemporal_quality\n' > "$_ir_cpt_dir/fd_index.tsv"
    ir_capture_priority_fd "$_ir_cpt_pid" "$_ir_cpt_dir" "$_ir_cpt_dir/fd_index.tsv"
    ir_record_output "${_ir_cpt_dir#"$IR_ROOT"/}/fd_index.tsv"

    # Network tables are already captured once per network namespace by the
    # core snapshot. A priority transaction keeps the namespace link and FD
    # relations, avoiding repeated copies for every promoted process.

    _ir_sample_rc=0
    if [ "$_ir_cpt_tier" = A ] || [ "$_ir_cpt_ioc" = 1 ]; then
        ir_sample_main_executable "$_ir_cpt_pid" "$_ir_cpt_expected_start" "$_ir_cpt_process_id" "$_ir_cpt_tx" || _ir_sample_rc=$?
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
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_cpt_process_id" "$_ir_cpt_pid" "$_ir_cpt_tx" "$_ir_cpt_pre" "$_ir_cpt_post" \
        "$_ir_cpt_identity" "$_ir_sample_rc" >> "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
    [ "$_ir_cpt_identity" = STABLE ] || return 3
    [ "${_ir_sample_rc:-0}" -eq 0 ] || {
        [ "$_ir_sample_rc" -eq 75 ] && return 5
        return 4
    }
    return 0
}

module_priority_process_transactions() {
    printf 'process_id\tpid\ttransaction_id\tstart_ticks_pre\tstart_ticks_post\tidentity_state\tsample_result\n' \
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
        case $_ir_rc in
            0) ;;
            3) _ir_tx_changed=$((_ir_tx_changed + 1)) ;;
            5) _ir_tx_bounded=$((_ir_tx_bounded + 1)) ;;
            *) _ir_tx_error=$((_ir_tx_error + 1)) ;;
        esac
        if [ "$_ir_tier" = A ]; then
            ir_capture_priority_transaction "$_ir_process_id" "$_ir_pid" "$_ir_start" "$_ir_tier" tx2 "$_ir_ioc"
            _ir_rc=$?
            case $_ir_rc in
                0) ;;
                3) _ir_tx_changed=$((_ir_tx_changed + 1)) ;;
                5) _ir_tx_bounded=$((_ir_tx_bounded + 1)) ;;
                *) _ir_tx_error=$((_ir_tx_error + 1)) ;;
            esac
        fi
    done < "$IR_ROOT/02_host_advisory/candidates.tsv"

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
    elif [ "$_ir_tx_changed" -gt 0 ]; then
        ir_set_action_status CHANGED_DURING_READ PROCESS_IDENTITY_CHANGED
    elif [ "$_ir_tx_bounded" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES PRIORITY_SAMPLE_BOUNDED
    elif [ "${IR_TRANSACTION_BOUNDED:-0}" -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT FD_LIMIT_REACHED
    else
        ir_set_action_status SUCCESS PRIORITY_TRANSACTIONS_COMPLETE
    fi
    printf 'transactions=%s changed=%s bounded=%s errors=%s samples=%s\n' \
        "$_ir_tx_count" "$_ir_tx_changed" "$_ir_tx_bounded" "$_ir_tx_error" "${IR_SAMPLE_COMPLETE_COUNT:-0}"
    [ "$_ir_tx_error" -eq 0 ]
}
