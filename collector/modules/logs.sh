# Raw host-log acquisition.  This module deliberately does not grep, decode,
# decompress, or classify log contents.  Its only decisions are bounded
# acquisition decisions that can be audited from source_index.tsv.

ir_logs_source_timeout() {
    if ir_is_uint "${LOG_SOURCE_TIMEOUT_SEC-}" && [ "$LOG_SOURCE_TIMEOUT_SEC" -gt 0 ]; then
        printf '%s\n' "$LOG_SOURCE_TIMEOUT_SEC"
        return 0
    fi
    case $PROFILE in
        quick) printf '15\n' ;;
        standard) printf '30\n' ;;
        extended) printf '60\n' ;;
        *) printf '30\n' ;;
    esac
}

ir_logs_source_limit() {
    if ir_is_uint "${MAX_LOG_SOURCE_COUNT-}" && [ "$MAX_LOG_SOURCE_COUNT" -gt 0 ]; then
        printf '%s\n' "$MAX_LOG_SOURCE_COUNT"
        return 0
    fi
    case $PROFILE in
        quick) printf '256\n' ;;
        standard) printf '1024\n' ;;
        extended) printf '4096\n' ;;
        *) printf '1024\n' ;;
    esac
}

ir_logs_active_source() {
    case $1 in
        /var/log/auth.log|/var/log/secure|/var/log/messages|/var/log/syslog|\
        /var/log/audit/audit.log|/var/log/kern.log|/var/log/cron|/var/log/cron.log|\
        /var/log/maillog|/var/log/mail.log|/var/log/wtmp|/var/log/btmp|\
        /var/log/lastlog|/var/log/faillog|/var/log/tallylog|/var/log/pacct|\
        /var/log/acct|/var/log/ufw.log|/var/log/firewalld|/var/log/dpkg.log|\
        /var/log/apt/history.log|/var/log/apt/term.log|/var/log/dnf.log|\
        /var/log/yum.log|/var/log/cloud-init.log|/var/log/cloud-init-output.log|\
        /var/log/boot.log)
            return 0
            ;;
        /var/log/journal/*/system.journal|/run/log/journal/*/system.journal)
            return 0
            ;;
        /var/log/journal/*/user-*.journal|/run/log/journal/*/user-*.journal)
            _ir_las_base=${1##*/}
            case $_ir_las_base in
                user-*'@'*.journal) return 1 ;;
                user-*.journal) return 0 ;;
            esac
            return 1
            ;;
        *) return 1 ;;
    esac
}

ir_logs_add_ref() {
    _ir_lar_ref=$1
    [ -n "$_ir_lar_ref" ] || return 0
    if [ -z "${IR_LOG_CAPTURE_REFS-}" ]; then
        IR_LOG_CAPTURE_REFS=$_ir_lar_ref
    else
        IR_LOG_CAPTURE_REFS="${IR_LOG_CAPTURE_REFS},${_ir_lar_ref}"
    fi
}

ir_logs_finalize_identity() {
    _ir_lfi_source=$1
    IR_LOG_CAPTURE_ACQUISITION_STATUS=$IR_LOG_CAPTURE_STATUS
    IR_LOG_CAPTURE_POST_IDENTITY=$(ir_stat_identity "$_ir_lfi_source" 2>/dev/null) || \
        IR_LOG_CAPTURE_POST_IDENTITY=UNAVAILABLE
    if [ "$IR_LOG_CAPTURE_POST_IDENTITY" = "$IR_LOG_CAPTURE_IDENTITY" ]; then
        if [ "${_ir_lc_identity_weak:-0}" -eq 1 ]; then
            IR_LOG_CAPTURE_IDENTITY_STATE=WEAKLY_OBSERVED
            if [ "$IR_LOG_CAPTURE_STATUS" = SUCCESS ]; then
                IR_LOG_CAPTURE_GAP=IDENTITY_WEAK_SIZE_ONLY
            fi
        else
            IR_LOG_CAPTURE_IDENTITY_STATE=STRONG_STABLE
        fi
        return 0
    fi

    IR_LOG_CAPTURE_IDENTITY_STATE=CHANGED_DURING_READ
    case $IR_LOG_CAPTURE_ACQUISITION_STATUS in
        SUCCESS) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED ;;
        BOUNDED_BYTES) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED_AFTER_BOUNDED_BYTES ;;
        BOUNDED_TIME) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED_AFTER_BOUNDED_TIME ;;
        *) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED_AFTER_PARTIAL_READ ;;
    esac
    IR_LOG_CAPTURE_STATUS=CHANGED_DURING_READ
    return 0
}

ir_logs_capture_file() {
    _ir_lc_source=$1
    _ir_lc_destination=$2
    _ir_lc_limit=$3
    _ir_lc_timeout=$4
    IR_LOG_CAPTURE_STATUS=PARTIAL
    IR_LOG_CAPTURE_REPRESENTATION=NONE
    IR_LOG_CAPTURE_REFS=''
    IR_LOG_CAPTURE_IDENTITY=UNKNOWN
    IR_LOG_CAPTURE_POST_IDENTITY=NOT_CAPTURED
    IR_LOG_CAPTURE_IDENTITY_STATE=NOT_EVALUATED
    IR_LOG_CAPTURE_ACQUISITION_STATUS=NOT_RUN
    IR_LOG_CAPTURE_GAP=READ_FAILED
    _ir_lc_identity_weak=0
    _ir_lc_size_known=0

    if [ -L "$_ir_lc_source" ]; then
        if ir_readlink_raw "$_ir_lc_source" "${_ir_lc_destination}.symlink_target.raw"; then
            ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}.symlink_target.raw"
            ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}.symlink_target.raw"
        fi
    fi
    IR_LOG_CAPTURE_IDENTITY=$(ir_stat_identity "$_ir_lc_source" 2>/dev/null) || IR_LOG_CAPTURE_IDENTITY=UNAVAILABLE
    if [ "$IR_LOG_CAPTURE_IDENTITY" != UNAVAILABLE ] && \
       ir_identity_decode "$IR_LOG_CAPTURE_IDENTITY"; then
        _ir_lc_size=$IR_IDENTITY_SIZE
        case $IR_IDENTITY_STRENGTH in STRONG|CONTENT_STRONG) ;; *) _ir_lc_identity_weak=1 ;; esac
    else
        _ir_lc_weak_size=$(ir_file_bytes "$_ir_lc_source" 2>/dev/null) || _ir_lc_weak_size=0
        ir_is_uint "$_ir_lc_weak_size" || _ir_lc_weak_size=0
        IR_LOG_CAPTURE_IDENTITY="UNKNOWN:UNKNOWN:${_ir_lc_weak_size}:UNKNOWN:UNKNOWN:SIZE_ONLY:WEAK:NONE"
        _ir_lc_size=$_ir_lc_weak_size
        IR_LOG_CAPTURE_GAP=IDENTITY_WEAK_SIZE_ONLY
        _ir_lc_identity_weak=1
    fi
    ir_is_uint "$_ir_lc_size" && _ir_lc_size_known=1

    if [ "$SENSITIVE" = metadata ]; then
        printf '%s\n' "$IR_LOG_CAPTURE_IDENTITY" > "${_ir_lc_destination}.identity.raw"
        ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}.identity.raw"
        ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}.identity.raw"
        IR_LOG_CAPTURE_REPRESENTATION=METADATA_ONLY_BY_POLICY
        if [ "$_ir_lc_identity_weak" -eq 1 ]; then
            IR_LOG_CAPTURE_STATUS=PARTIAL
            IR_LOG_CAPTURE_GAP=IDENTITY_WEAK_SIZE_ONLY
        else
            IR_LOG_CAPTURE_STATUS=SUCCESS
            IR_LOG_CAPTURE_GAP=NONE
        fi
        ir_logs_finalize_identity "$_ir_lc_source"
        return 0
    fi

    if [ "$_ir_lc_size_known" -eq 0 ] || [ "$_ir_lc_size" -le "$_ir_lc_limit" ]; then
        _ir_lc_stage="${_ir_lc_destination}.copy.$$"
        _ir_lc_stderr="${_ir_lc_destination}.stderr.raw"
        if ir_copy_file_bounded "$_ir_lc_source" "$_ir_lc_stage" "$_ir_lc_timeout" \
            "$((_ir_lc_limit + 1))" "$_ir_lc_stderr"; then
            _ir_lc_rc=0
        else
            _ir_lc_rc=$?
        fi
        _ir_lc_observed=$(ir_file_bytes "$_ir_lc_stage" 2>/dev/null) || _ir_lc_observed=0
        if [ "$_ir_lc_rc" -eq 0 ] && [ "$_ir_lc_observed" -le "$_ir_lc_limit" ] && \
           mv -- "$_ir_lc_stage" "$_ir_lc_destination"; then
            ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}"
            ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}"
            rm -f -- "$_ir_lc_stderr" 2>/dev/null || :
            IR_LOG_CAPTURE_STATUS=SUCCESS
            IR_LOG_CAPTURE_REPRESENTATION=COMPLETE
            IR_LOG_CAPTURE_GAP=NONE
        else
            _ir_lc_partial="${_ir_lc_destination}.partial.raw"
            _ir_lc_trim_err="${_ir_lc_partial}.trim.stderr.raw"
            if [ "$_ir_lc_observed" -gt "$_ir_lc_limit" ]; then
                if ir_copy_prefix_bounded "$_ir_lc_stage" "$_ir_lc_partial" \
                    "$_ir_lc_limit" "$_ir_lc_timeout" "$_ir_lc_trim_err"; then
                    :
                else
                    rm -f -- "$_ir_lc_partial" 2>/dev/null || :
                fi
            elif [ "$_ir_lc_observed" -gt 0 ]; then
                mv -- "$_ir_lc_stage" "$_ir_lc_partial" 2>/dev/null || :
            fi
            rm -f -- "$_ir_lc_stage" "$_ir_lc_trim_err" 2>/dev/null || :
            if [ -s "$_ir_lc_partial" ]; then
                ir_record_output "${_ir_lc_partial#"$IR_ROOT"/}"
                ir_logs_add_ref "${_ir_lc_partial#"$IR_ROOT"/}"
                IR_LOG_CAPTURE_REPRESENTATION=PARTIAL_STREAM
            else
                IR_LOG_CAPTURE_REPRESENTATION=NONE
            fi
            if [ -s "$_ir_lc_stderr" ]; then
                ir_record_output "${_ir_lc_stderr#"$IR_ROOT"/}"
                ir_logs_add_ref "${_ir_lc_stderr#"$IR_ROOT"/}"
            else
                rm -f -- "$_ir_lc_stderr" 2>/dev/null || :
            fi
            case $_ir_lc_rc in
                124) IR_LOG_CAPTURE_STATUS=BOUNDED_TIME; IR_LOG_CAPTURE_GAP=PER_SOURCE_TIMEOUT ;;
                125) IR_LOG_CAPTURE_STATUS=BOUNDED_BYTES; IR_LOG_CAPTURE_GAP=SOURCE_GREW_OR_OUTPUT_LIMIT ;;
                127) IR_LOG_CAPTURE_STATUS=UNSUPPORTED; IR_LOG_CAPTURE_GAP=COPY_PROVIDER_UNAVAILABLE ;;
                *) IR_LOG_CAPTURE_STATUS=PARTIAL; IR_LOG_CAPTURE_GAP=READ_FAILED ;;
            esac
        fi
    else
        _ir_lc_half=$((_ir_lc_limit / 2))
        [ "$_ir_lc_half" -gt 0 ] || _ir_lc_half=1
        _ir_lc_tail_bytes=$((_ir_lc_limit - _ir_lc_half))
        [ "$_ir_lc_tail_bytes" -gt 0 ] || _ir_lc_tail_bytes=1
        if ir_copy_prefix_bounded "$_ir_lc_source" "${_ir_lc_destination}.prefix.raw" \
            "$_ir_lc_half" "$_ir_lc_timeout" "${_ir_lc_destination}.prefix.stderr.raw"; then
            _ir_lc_prefix_rc=0
            rm -f -- "${_ir_lc_destination}.prefix.stderr.raw" 2>/dev/null || :
        else
            _ir_lc_prefix_rc=$?
        fi
        if ir_copy_tail_bounded "$_ir_lc_source" "${_ir_lc_destination}.tail.raw" \
            "$_ir_lc_tail_bytes" "$_ir_lc_timeout" "${_ir_lc_destination}.tail.stderr.raw"; then
            _ir_lc_tail_rc=0
            rm -f -- "${_ir_lc_destination}.tail.stderr.raw" 2>/dev/null || :
        else
            _ir_lc_tail_rc=$?
        fi
        printf '%s\n' "$IR_LOG_CAPTURE_IDENTITY" > "${_ir_lc_destination}.bounded_identity.raw"
        for _ir_lc_suffix in prefix.raw tail.raw bounded_identity.raw prefix.stderr.raw tail.stderr.raw
        do
            [ -s "${_ir_lc_destination}.${_ir_lc_suffix}" ] || continue
            ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}.${_ir_lc_suffix}"
            ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}.${_ir_lc_suffix}"
        done
        if [ -s "${_ir_lc_destination}.prefix.raw" ] && [ -s "${_ir_lc_destination}.tail.raw" ]; then
            IR_LOG_CAPTURE_REPRESENTATION=HEAD_TAIL
        elif [ -s "${_ir_lc_destination}.prefix.raw" ]; then
            IR_LOG_CAPTURE_REPRESENTATION=PREFIX_ONLY
        elif [ -s "${_ir_lc_destination}.tail.raw" ]; then
            IR_LOG_CAPTURE_REPRESENTATION=TAIL_ONLY
        else
            IR_LOG_CAPTURE_REPRESENTATION=NONE
        fi
        IR_LOG_CAPTURE_GAP=SOURCE_EXCEEDS_PER_FILE_LIMIT
        if [ "$_ir_lc_prefix_rc" -eq 124 ] || [ "$_ir_lc_tail_rc" -eq 124 ]; then
            IR_LOG_CAPTURE_STATUS=BOUNDED_TIME
            IR_LOG_CAPTURE_GAP=PER_SOURCE_TIMEOUT
        elif [ "$_ir_lc_prefix_rc" -eq 127 ] || [ "$_ir_lc_tail_rc" -eq 127 ]; then
            IR_LOG_CAPTURE_STATUS=PARTIAL
            IR_LOG_CAPTURE_GAP=SEGMENT_PROVIDER_UNAVAILABLE
        elif [ "$_ir_lc_prefix_rc" -ne 0 ] && [ "$_ir_lc_prefix_rc" -ne 125 ] || \
             [ "$_ir_lc_tail_rc" -ne 0 ] && [ "$_ir_lc_tail_rc" -ne 125 ]; then
            IR_LOG_CAPTURE_STATUS=PARTIAL
            IR_LOG_CAPTURE_GAP=SEGMENT_READ_FAILED
        else
            IR_LOG_CAPTURE_STATUS=BOUNDED_BYTES
        fi
    fi

    ir_logs_finalize_identity "$_ir_lc_source"
    return 0
}

ir_logs_consider_source() {
    _ir_ls_path=$1
    _ir_ls_class=$2
    [ -e "$_ir_ls_path" ] || [ -L "$_ir_ls_path" ] || return 0
    _ir_ls_hex=$(ir_path_hex "$_ir_ls_path" 2>/dev/null) || _ir_ls_hex=UNAVAILABLE
    if [ "$_ir_ls_hex" != UNAVAILABLE ] && ir_file_contains_line "$_ir_ls_hex" "$_ir_log_seen"; then
        return 0
    fi
    [ "$_ir_ls_hex" = UNAVAILABLE ] || printf '%s\n' "$_ir_ls_hex" >> "$_ir_log_seen"
    _ir_log_index=$((_ir_log_index + 1))
    _ir_ls_id="log_${_ir_log_index}"
    _ir_ls_locator="$IR_ROOT/01_raw/logs/${_ir_ls_id}.source_path.raw"
    printf '%s' "$_ir_ls_path" > "$_ir_ls_locator"
    ir_record_output "${_ir_ls_locator#"$IR_ROOT"/}"
    _ir_ls_identity=$(ir_stat_identity "$_ir_ls_path" 2>/dev/null) || _ir_ls_identity=UNAVAILABLE
    _ir_ls_pre_identity=$_ir_ls_identity
    _ir_ls_mtime=''
    if [ "$_ir_ls_identity" != UNAVAILABLE ]; then
        _ir_ls_saved_ifs=$IFS
        IFS=:
        set -- $_ir_ls_identity
        IFS=$_ir_ls_saved_ifs
        _ir_ls_mtime=${4-}
    fi
    _ir_ls_decision=SELECTED_WITHIN_DEEP_WINDOW
    if ir_logs_active_source "$_ir_ls_path"; then
        _ir_ls_decision=SELECTED_ACTIVE_SOURCE
    elif ir_is_uint "$_ir_ls_mtime" && [ "$_ir_ls_mtime" -lt "$_ir_log_deep_cutoff" ]; then
        _ir_ls_decision=NOT_SELECTED_OUTSIDE_DEEP_WINDOW
    elif ! ir_is_uint "$_ir_ls_mtime"; then
        _ir_ls_decision=SELECTED_MTIME_UNKNOWN
    fi
    if [ "$_ir_log_index" -gt "$_ir_log_source_limit" ]; then
        _ir_ls_decision=NOT_SELECTED_SOURCE_COUNT_LIMIT
    elif ir_global_time_exceeded || ir_action_time_exceeded; then
        _ir_ls_decision=NOT_SELECTED_TIME_LIMIT
    else
        if ! ir_remaining_evidence_budget >/dev/null 2>&1; then
            _ir_ls_decision=NOT_SELECTED_RAW_BUDGET
        elif [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
            _ir_ls_decision=NOT_SELECTED_RAW_BUDGET
        fi
    fi

    if [ "${_ir_ls_decision#NOT_SELECTED_}" != "$_ir_ls_decision" ]; then
        case $_ir_ls_decision in
            NOT_SELECTED_OUTSIDE_DEEP_WINDOW)
                _ir_ls_status=EMPTY_VALIDATED
                _ir_log_omitted_window=$((_ir_log_omitted_window + 1))
                ;;
            NOT_SELECTED_TIME_LIMIT)
                _ir_ls_status=BOUNDED_TIME
                _ir_log_omitted_time=$((_ir_log_omitted_time + 1))
                ;;
            NOT_SELECTED_RAW_BUDGET)
                _ir_ls_status=BOUNDED_BYTES
                _ir_log_omitted_bytes=$((_ir_log_omitted_bytes + 1))
                ;;
            *)
                _ir_ls_status=BOUNDED_COUNT
                _ir_log_omitted_count=$((_ir_log_omitted_count + 1))
                ;;
        esac
        _ir_ls_rep=INVENTORY_ONLY
        _ir_ls_refs="${_ir_ls_locator#"$IR_ROOT"/}"
        _ir_ls_gap=$_ir_ls_decision
        _ir_ls_post_identity=NOT_CAPTURED
        _ir_ls_identity_state=NOT_EVALUATED
        _ir_ls_acquisition_status=NOT_RUN
        _ir_log_omitted=$((_ir_log_omitted + 1))
    else
        _ir_ls_dest="$IR_ROOT/01_raw/logs/${_ir_ls_id}.raw"
        ir_logs_capture_file "$_ir_ls_path" "$_ir_ls_dest" "$MAX_LOG_FILE_BYTES" "$_ir_log_source_timeout"
        _ir_ls_pre_identity=$IR_LOG_CAPTURE_IDENTITY
        _ir_ls_status=$IR_LOG_CAPTURE_STATUS
        _ir_ls_rep=$IR_LOG_CAPTURE_REPRESENTATION
        _ir_ls_refs=$IR_LOG_CAPTURE_REFS
        _ir_ls_gap=$IR_LOG_CAPTURE_GAP
        _ir_ls_post_identity=$IR_LOG_CAPTURE_POST_IDENTITY
        _ir_ls_identity_state=$IR_LOG_CAPTURE_IDENTITY_STATE
        _ir_ls_acquisition_status=$IR_LOG_CAPTURE_ACQUISITION_STATUS
        case $_ir_ls_identity_state in
            WEAKLY_OBSERVED) _ir_log_identity_degraded=$((_ir_log_identity_degraded + 1)) ;;
            CHANGED_DURING_READ) _ir_log_identity_changed=$((_ir_log_identity_changed + 1)) ;;
        esac
        case $_ir_ls_status in
            SUCCESS)
                _ir_log_ok=$((_ir_log_ok + 1))
                ;;
            BOUNDED_TIME) _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_time=$((_ir_log_bounded_time + 1)) ;;
            BOUNDED_BYTES) _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_bytes=$((_ir_log_bounded_bytes + 1)) ;;
            BOUNDED_COUNT) _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_count=$((_ir_log_bounded_count + 1)) ;;
            *) _ir_log_fail=$((_ir_log_fail + 1)) ;;
        esac
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_ls_id" "$_ir_ls_class" "$_ir_ls_hex" "${_ir_ls_locator#"$IR_ROOT"/}" \
        "$_ir_ls_pre_identity" "$_ir_ls_post_identity" "$_ir_ls_identity_state" \
        "$_ir_ls_decision" "$_ir_ls_status" "$_ir_ls_acquisition_status" "$_ir_ls_rep" \
        "${_ir_ls_refs:-NONE}" "$_ir_ls_gap" "$DEEP_LOOKBACK_DAYS" \
        >> "$IR_ROOT/01_raw/logs/source_index.tsv"
}

module_logs_baseline() {
    printf 'source_id\tclass\tsource_path_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_state\tselection_decision\tstatus\tacquisition_status\trepresentation\tartifact_refs\tgap_reason\tdeep_lookback_days\n' \
        > "$IR_ROOT/01_raw/logs/source_index.tsv"
    _ir_log_seen="$IR_ROOT/99_diagnostics/log_source_seen_hex.raw"
    : > "$_ir_log_seen"
    _ir_log_index=0
    _ir_log_ok=0
    _ir_log_bounded=0
    _ir_log_bounded_time=0
    _ir_log_bounded_bytes=0
    _ir_log_bounded_count=0
    _ir_log_fail=0
    _ir_log_identity_degraded=0
    _ir_log_identity_changed=0
    _ir_log_omitted=0
    _ir_log_omitted_window=0
    _ir_log_omitted_time=0
    _ir_log_omitted_bytes=0
    _ir_log_omitted_count=0
    _ir_log_source_timeout=$(ir_logs_source_timeout)
    _ir_log_source_limit=$(ir_logs_source_limit)
    _ir_log_now=''
    _ir_log_reference_valid=0
    if [ -r "$IR_ROOT/04_operator_context/reference_epoch.raw" ]; then
        IFS= read -r _ir_log_now < "$IR_ROOT/04_operator_context/reference_epoch.raw" || _ir_log_now=''
    fi
    if ir_is_uint "$_ir_log_now"; then
        _ir_log_reference_valid=1
    else
        _ir_log_now=$(ir_now_epoch)
    fi
    ir_is_uint "$_ir_log_now" || _ir_log_now=0
    _ir_log_deep_cutoff=$((_ir_log_now - (DEEP_LOOKBACK_DAYS * 86400)))
    [ "$_ir_log_deep_cutoff" -ge 0 ] || _ir_log_deep_cutoff=0
    _ir_log_lookback_cutoff=$((_ir_log_now - (LOOKBACK_DAYS * 86400)))
    [ "$_ir_log_lookback_cutoff" -ge 0 ] || _ir_log_lookback_cutoff=0

    # Shell pathname expansion preserves each pathname as one argument, so tabs
    # and newlines never enter the control TSV; only path_hex is written there.
    for _ir_log_path in \
        /var/log/auth.log /var/log/auth.log.* /var/log/auth.log-* \
        /var/log/secure /var/log/secure.* /var/log/secure-* \
        /var/log/messages /var/log/messages.* /var/log/messages-* \
        /var/log/syslog /var/log/syslog.* /var/log/syslog-* \
        /var/log/audit/audit.log /var/log/audit/audit.log.* \
        /var/log/kern.log /var/log/kern.log.* \
        /var/log/cron /var/log/cron.* /var/log/cron.log /var/log/cron.log.* \
        /var/log/maillog /var/log/maillog.* /var/log/mail.log /var/log/mail.log.* \
        /var/log/wtmp /var/log/wtmp.* /var/log/btmp /var/log/btmp.* \
        /var/log/lastlog /var/log/faillog /var/log/tallylog \
        /var/log/pacct /var/log/pacct.* /var/log/acct /var/log/acct.* \
        /var/log/ufw.log /var/log/ufw.log.* /var/log/firewalld /var/log/firewalld.* \
        /var/log/dpkg.log /var/log/dpkg.log.* \
        /var/log/apt/history.log /var/log/apt/history.log.* \
        /var/log/apt/term.log /var/log/apt/term.log.* \
        /var/log/dnf.log /var/log/dnf.log.* /var/log/yum.log /var/log/yum.log.* \
        /var/log/cloud-init.log /var/log/cloud-init.log.* \
        /var/log/cloud-init-output.log /var/log/cloud-init-output.log.* \
        /var/log/boot.log /var/log/boot.log.*
    do
        ir_logs_consider_source "$_ir_log_path" LOG_FILE
    done

    for _ir_log_path in /var/log/journal/*/*.journal /var/log/journal/*/*.journal~ \
        /run/log/journal/*/*.journal /run/log/journal/*/*.journal~
    do
        ir_logs_consider_source "$_ir_log_path" NATIVE_JOURNAL_FILE
    done

    # A rendered journal view is supplemental.  Native files above remain the
    # primary raw evidence and are never decompressed or rewritten.
    if command -v journalctl >/dev/null 2>&1 && [ "$SENSITIVE" != metadata ]; then
        _ir_log_index=$((_ir_log_index + 1))
        _ir_journal_id="log_${_ir_log_index}"
        _ir_journal_out="$IR_ROOT/01_raw/logs/journal_lookback.raw"
        _ir_journal_err="$IR_ROOT/01_raw/logs/journal_lookback.stderr.raw"
        if [ "$_ir_log_reference_valid" -eq 1 ]; then
            _ir_journal_since="@$_ir_log_lookback_cutoff"
            _ir_journal_decision=SELECTED_REFERENCE_EPOCH_LOOKBACK
        else
            _ir_journal_since="-${LOOKBACK_DAYS} days"
            _ir_journal_decision=SELECTED_HOST_RELATIVE_LOOKBACK
        fi
        ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" \
            "$_ir_journal_out" "$_ir_journal_err" \
            journalctl --no-pager -o short-iso-precise --since "$_ir_journal_since"
        _ir_journal_rc=$?
        _ir_journal_refs=''
        if [ -f "$_ir_journal_out" ]; then
            ir_record_output 01_raw/logs/journal_lookback.raw
            _ir_journal_refs=01_raw/logs/journal_lookback.raw
        fi
        if [ -s "$_ir_journal_err" ]; then
            ir_record_output 01_raw/logs/journal_lookback.stderr.raw
            [ -z "$_ir_journal_refs" ] || _ir_journal_refs="${_ir_journal_refs},"
            _ir_journal_refs="${_ir_journal_refs}01_raw/logs/journal_lookback.stderr.raw"
        fi
        case $_ir_journal_rc in
            0) _ir_journal_status=SUCCESS; _ir_journal_gap=NONE; _ir_log_ok=$((_ir_log_ok + 1)) ;;
            124) _ir_journal_status=BOUNDED_TIME; _ir_journal_gap=COMMAND_TIMEOUT; _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_time=$((_ir_log_bounded_time + 1)) ;;
            125) _ir_journal_status=BOUNDED_BYTES; _ir_journal_gap=OUTPUT_LIMIT; _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_bytes=$((_ir_log_bounded_bytes + 1)) ;;
            *) _ir_journal_status=PARTIAL; _ir_journal_gap=COMMAND_FAILED; _ir_log_fail=$((_ir_log_fail + 1)) ;;
        esac
        printf '%s\tJOURNALCTL_RENDERED\tNOT_APPLICABLE\tNOT_APPLICABLE\tNOT_APPLICABLE\tNOT_APPLICABLE\tNOT_APPLICABLE\t%s\t%s\t%s\tRENDERED_TEXT\t%s\t%s\t%s\n' \
            "$_ir_journal_id" "$_ir_journal_decision" "$_ir_journal_status" "$_ir_journal_status" "${_ir_journal_refs:-NONE}" \
            "$_ir_journal_gap" "$DEEP_LOOKBACK_DAYS" >> "$IR_ROOT/01_raw/logs/source_index.tsv"

        ir_run_bounded_command 30 "$MAX_LOG_FILE_BYTES" \
            "$IR_ROOT/01_raw/logs/journal_list_boots.raw" \
            "$IR_ROOT/01_raw/logs/journal_list_boots.stderr.raw" \
            journalctl --list-boots --no-pager
        [ -f "$IR_ROOT/01_raw/logs/journal_list_boots.raw" ] && ir_record_output 01_raw/logs/journal_list_boots.raw || :
        [ -s "$IR_ROOT/01_raw/logs/journal_list_boots.stderr.raw" ] && ir_record_output 01_raw/logs/journal_list_boots.stderr.raw || :
        ir_run_bounded_command 30 "$MAX_LOG_FILE_BYTES" \
            "$IR_ROOT/01_raw/logs/journal_disk_usage.raw" \
            "$IR_ROOT/01_raw/logs/journal_disk_usage.stderr.raw" \
            journalctl --disk-usage
        [ -f "$IR_ROOT/01_raw/logs/journal_disk_usage.raw" ] && ir_record_output 01_raw/logs/journal_disk_usage.raw || :
        [ -s "$IR_ROOT/01_raw/logs/journal_disk_usage.stderr.raw" ] && ir_record_output 01_raw/logs/journal_disk_usage.stderr.raw || :
    fi

    ir_record_output 01_raw/logs/source_index.tsv
    if [ "$_ir_log_index" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_LOG_SOURCE_PRESENT
    elif [ "$_ir_log_identity_changed" -gt 0 ]; then
        ir_set_action_status PARTIAL LOG_SOURCE_IDENTITY_CHANGED
    elif [ "$_ir_log_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_LOG_SOURCES_FAILED
    elif [ $((_ir_log_bounded_time + _ir_log_omitted_time)) -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME LOG_ACQUISITION_TIME_BOUND
    elif [ $((_ir_log_bounded_bytes + _ir_log_omitted_bytes)) -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES LOG_ACQUISITION_BYTE_BOUND
    elif [ $((_ir_log_bounded_count + _ir_log_omitted_count)) -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT LOG_ACQUISITION_COUNT_BOUND
    elif [ "$_ir_log_omitted_window" -gt 0 ]; then
        ir_set_action_status SUCCESS LOG_BASELINE_CAPTURED_POLICY_FILTERED
    elif [ "$_ir_log_identity_degraded" -gt 0 ]; then
        ir_set_action_status SUCCESS LOG_BASELINE_CAPTURED_IDENTITY_DEGRADED
    else
        ir_set_action_status SUCCESS LOG_BASELINE_CAPTURED
    fi
    printf 'log_sources=%s complete=%s identity_degraded=%s identity_changed=%s bounded=%s omitted=%s policy_omitted_window=%s bounded_time=%s bounded_bytes=%s bounded_count=%s failures=%s deep_lookback_days=%s\n' \
        "$_ir_log_index" "$_ir_log_ok" "$_ir_log_identity_degraded" "$_ir_log_identity_changed" \
        "$_ir_log_bounded" "$_ir_log_omitted" \
        "$_ir_log_omitted_window" "$((_ir_log_bounded_time + _ir_log_omitted_time))" \
        "$((_ir_log_bounded_bytes + _ir_log_omitted_bytes))" \
        "$((_ir_log_bounded_count + _ir_log_omitted_count))" \
        "$_ir_log_fail" "$DEEP_LOOKBACK_DAYS"
    return 0
}
