# Append-only action journal and explicit terminal-state runner.

ir_event_append() {
    _ir_e_action=$1
    _ir_e_event=$2
    _ir_e_status=$3
    _ir_e_ref=$4
    IR_ACTION_SEQ=$((IR_ACTION_SEQ + 1))
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_ACTION_SEQ" "$_ir_e_action" "$_ir_e_event" \
        "$(ir_now_epoch)" "$(ir_monotonic_ns)" "$_ir_e_status" "$_ir_e_ref" \
        >> "$IR_ACTION_EVENTS"
}

ir_action_begin() {
    IR_CURRENT_ACTION=$1
    _ir_phase=$2
    _ir_impact=$3
    IR_CURRENT_ACTION_PHASE=$_ir_phase
    IR_CURRENT_ACTION_IMPACT=$_ir_impact
    IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/$IR_CURRENT_ACTION"
    mkdir -p -- "$IR_CURRENT_ACTION_DIR" || return 1
    : > "$IR_CURRENT_ACTION_DIR/stdout.raw"
    : > "$IR_CURRENT_ACTION_DIR/stderr.raw"
    : > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
    printf 'action_id\tcontract_version\tphase\timpact\n%s\t1.0\t%s\t%s\n' \
        "$IR_CURRENT_ACTION" "$_ir_phase" "$_ir_impact" \
        > "$IR_CURRENT_ACTION_DIR/request.tsv"
    IR_ACTION_STATUS=''
    IR_ACTION_DETAIL='NONE'
    IR_ACTION_OUTPUT_COUNT=0
    IR_ACTION_OUTPUT_BYTES=0
    IR_ACTION_START_EPOCH=$(ir_now_epoch)
    IR_ACTION_START_MONO=$(ir_monotonic_ns)
    _ir_ab_now_sec=$(ir_monotonic_sec 2>/dev/null) || _ir_ab_now_sec=0
    if [ "$_ir_phase" = PRESEAL_VALIDATION ] && [ "$_ir_ab_now_sec" -gt 0 ]; then
        IR_ACTION_DEADLINE_MONO_SEC=$((_ir_ab_now_sec + ACTION_TIMEOUT_SEC))
    elif [ "${IR_GLOBAL_DEADLINE_MONO_SEC:-0}" -gt 0 ] && [ "$_ir_ab_now_sec" -gt 0 ]; then
        IR_ACTION_DEADLINE_MONO_SEC=$((_ir_ab_now_sec + ACTION_TIMEOUT_SEC))
        [ "$IR_GLOBAL_DEADLINE_MONO_SEC" -lt "$IR_ACTION_DEADLINE_MONO_SEC" ] && IR_ACTION_DEADLINE_MONO_SEC=$IR_GLOBAL_DEADLINE_MONO_SEC
    else
        IR_ACTION_DEADLINE_MONO_SEC=0
    fi
    IR_ITEM_DEADLINE_MONO_SEC=0
    ir_event_append "$IR_CURRENT_ACTION" STARTED RUNNING "01_raw/actions/$IR_CURRENT_ACTION"
}

ir_action_finish() {
    _ir_rc=$1
    IR_ACTION_END_EPOCH=$(ir_now_epoch)
    IR_ACTION_END_MONO=$(ir_monotonic_ns)
    if [ -z "$IR_ACTION_STATUS" ]; then
        if [ "$_ir_rc" -eq 0 ]; then
            IR_ACTION_STATUS=ERROR
            IR_ACTION_DETAIL=MISSING_EXPLICIT_TERMINAL_STATE
        elif [ "$IR_ACTION_OUTPUT_COUNT" -gt 0 ]; then
            IR_ACTION_STATUS=PARTIAL
            IR_ACTION_DETAIL=NONZERO_WITH_PARTIAL_OUTPUT
        else
            IR_ACTION_STATUS=ERROR
            IR_ACTION_DETAIL=NONZERO_WITHOUT_OUTPUT
        fi
    fi
    printf 'action_id\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\tstart_mono_ns\tend_mono_ns\toutput_count\n' \
        > "$IR_CURRENT_ACTION_DIR/status.tsv"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_CURRENT_ACTION" "$IR_ACTION_STATUS" "$IR_ACTION_DETAIL" "$_ir_rc" \
        "$IR_ACTION_START_EPOCH" "$IR_ACTION_END_EPOCH" \
        "$IR_ACTION_START_MONO" "$IR_ACTION_END_MONO" "$IR_ACTION_OUTPUT_COUNT" \
        >> "$IR_CURRENT_ACTION_DIR/status.tsv"
    printf '%s\t1.0\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_CURRENT_ACTION" "$IR_CURRENT_ACTION_PHASE" "$IR_CURRENT_ACTION_IMPACT" \
        "$IR_ACTION_STATUS" "$IR_ACTION_DETAIL" \
        "$_ir_rc" "$IR_ACTION_START_EPOCH" "$IR_ACTION_END_EPOCH" \
        >> "$IR_ACTION_RUNS"
    ir_event_append "$IR_CURRENT_ACTION" FINISHED "$IR_ACTION_STATUS" "01_raw/actions/$IR_CURRENT_ACTION/status.tsv"
    IR_CURRENT_ACTION=''
    IR_CURRENT_ACTION_DIR=''
    IR_CURRENT_ACTION_PHASE=''
    IR_CURRENT_ACTION_IMPACT=''
}

ir_export_action_worker_context() {
    export IR_ROOT IR_PROCESS_RAW_RECOVERY_ROOT IR_ACTION_EVENTS IR_ACTION_RUNS IR_CURRENT_ACTION IR_CURRENT_ACTION_DIR
    export IR_CURRENT_ACTION_PHASE IR_CURRENT_ACTION_IMPACT IR_ACTION_START_EPOCH IR_ACTION_START_MONO
    export IR_ACTION_DEADLINE_MONO_SEC IR_ITEM_DEADLINE_MONO_SEC IR_ACTION_STATUS IR_ACTION_DETAIL
    export IR_ACTION_OUTPUT_COUNT IR_ACTION_OUTPUT_BYTES IR_PACKAGE_MUTABLE
    export IR_EVIDENCE_BUDGET_ENFORCED
    export IR_GLOBAL_START_EPOCH IR_GLOBAL_START_MONO_SEC IR_GLOBAL_DEADLINE_MONO_SEC
    export IR_BOOT_ID IR_BOOT_ID_SAFE IR_SELF_PATH IR_COLLECTOR_SOURCE_PATH IR_RELEASE_ID IR_SCHEMA_VERSION
    export IR_REQUIREMENT_INDEX_DIR
    export PROFILE ASSET_LABEL CASE_ID LOOKBACK_DAYS DEEP_LOOKBACK_DAYS SENSITIVE REFERENCE_EPOCH
    export NO_HOST_ADVISORY NO_ARCHIVE TOOLBOX TOOLBOX_SHA256 PROBE PROBE_SHA256
    export IR_IOC_COUNT IR_OUTPUT_PARENT COLLECTION_ID POLICY_ID
    export GLOBAL_TIMEOUT_SEC ACTION_TIMEOUT_SEC MAX_PROCESS_COUNT MAX_NETNS_COUNT
    export MAX_PRIORITY_PROCESS_COUNT MAX_GLOBAL_FD_SCAN_PER_PROCESS MAX_FD_PER_PRIORITY_PROCESS
    export PRIORITY_NET_TABLE_TIMEOUT_SEC MAX_PRIORITY_NET_TABLE_BYTES
    export MAX_PRIORITY_NET_TRANSACTION_BYTES MAX_PRIORITY_NET_ACTION_BYTES
    export NETWORK_COMMAND_TIMEOUT_SEC MAX_NETWORK_COMMAND_BYTES
    export MAX_MAPPING_SAMPLES_PER_PROCESS MAX_SINGLE_SAMPLE_BYTES SAMPLE_BUDGET_BYTES
    export SAMPLE_ITEM_TIMEOUT_SEC FILE_ITEM_TIMEOUT_SEC RAW_BUDGET_BYTES FINALIZE_RESERVE_BYTES
    export FINALIZE_TIMEOUT_SEC MANIFEST_TIMEOUT_SEC MAX_MANIFEST_BYTES MAX_ARCHIVE_BYTES
    export BOUNDED_STDERR_MAX_BYTES IR_BOUNDED_STDERR_MAX_BYTES EVIDENCE_BUDGET_GUARD_UNITS
    export MAX_CONFIG_FILE_BYTES MAX_PERSISTENCE_TREE_BYTES MAX_LOG_FILE_BYTES
    export MAX_HOME_METADATA_BYTES HOME_ROOT_TIMEOUT_SEC EXEC_MAPPING_SAMPLING
    export FILESYSTEM_ROOT_TIMEOUT_SEC MAX_FILE_CANDIDATES_PER_ROOT MAX_FILE_PRESERVES_PER_ROOT
    export FILE_CANDIDATE_MAX_BYTES NATIVE_JOURNAL_BUDGET_BYTES
    export IR_TIER_A_COUNT IR_SAMPLE_COMPLETE_COUNT IR_SAMPLE_REQUEST_COUNT IR_SAMPLE_BOUNDED_COUNT
    export IR_SAMPLE_INCOMPLETE_COUNT IR_SAMPLE_BYTES_USED IR_ADVISORY_FAILED IR_ADVISORY_PARTIAL
    export IR_PATH_ENCODING_DEGRADED IR_EVIDENCE_GAP_COUNT IR_PRESERVATION_REQUIRED_COUNT
    export IR_PRESERVATION_COMPLETE_COUNT IR_PRESERVATION_BOUNDED_COUNT
    export IR_PRESERVATION_INCOMPLETE_COUNT IR_PRESERVATION_UNTERMINATED_COUNT
    export IR_TRANSACTION_BOUNDED IR_GLOBAL_FD_BOUNDED IR_NETNS_BOUNDED IR_CANDIDATE_BOUNDED
}

ir_internal_action_worker() {
    _ir_iaw_func=$1
    _ir_iaw_result=$2
    _ir_iaw_state=$3
    _ir_iaw_ready=$4
    _ir_iaw_go=$5
    ir_is_safe_id "$_ir_iaw_func" || return 2
    case $_ir_iaw_func in module_*) ;; *) return 2 ;; esac
    trap - HUP INT TERM
    _ir_iaw_pgid=$(ir_proc_pgid "$$" 2>/dev/null) || _ir_iaw_pgid=0
    _ir_iaw_session=$(ir_proc_session "$$" 2>/dev/null) || _ir_iaw_session=0
    _ir_iaw_start=$(ir_proc_start_ticks "$$" 2>/dev/null) || _ir_iaw_start=0
    {
        printf 'pid\tpgid\tsession_id\tstart_ticks\n'
        printf '%s\t%s\t%s\t%s\n' "$$" "$_ir_iaw_pgid" "$_ir_iaw_session" "$_ir_iaw_start"
    } > "${_ir_iaw_ready}.tmp.$$" && mv -- "${_ir_iaw_ready}.tmp.$$" "$_ir_iaw_ready" || return 2
    while [ ! -r "$_ir_iaw_go" ]; do
        _ir_iaw_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_iaw_remaining=0
        [ "$_ir_iaw_remaining" -gt 0 ] || return 124
        sleep 0.05 2>/dev/null || sleep 1
    done
    IFS= read -r _ir_iaw_mode < "$_ir_iaw_go" || return 2
    case $_ir_iaw_mode in
        GROUP) IR_DISABLE_SETSID=1 ;;
        FALLBACK) IR_DISABLE_SETSID=1 ;;
        *) return 2 ;;
    esac
    export IR_DISABLE_SETSID
    set +e
    "$_ir_iaw_func"
    _ir_iaw_rc=$?
    if ! ir_runtime_state_write "$_ir_iaw_state"; then
        printf '%s\n' 'worker runtime state publication failed' >&2
        rm -f -- "$_ir_iaw_result" "${_ir_iaw_result}.tmp.$$" 2>/dev/null || :
        return 1
    fi
    if ! {
        printf 'status\tdetail\texit_code\toutput_count\n'
        printf '%s\t%s\t%s\t%s\n' "${IR_ACTION_STATUS:-}" "${IR_ACTION_DETAIL:-NONE}" \
            "$_ir_iaw_rc" "${IR_ACTION_OUTPUT_COUNT:-0}"
    } > "${_ir_iaw_result}.tmp.$$" || ! mv -- "${_ir_iaw_result}.tmp.$$" "$_ir_iaw_result"; then
        printf '%s\n' 'worker result commit publication failed' >&2
        rm -f -- "${_ir_iaw_result}.tmp.$$" 2>/dev/null || :
        return 1
    fi
    return "$_ir_iaw_rc"
}

ir_action_worker_ready_read() {
    _ir_awrr_path=$1
    [ -r "$_ir_awrr_path" ] || return 1
    IFS="$IR_TAB" read -r _ir_awrr_h1 _ir_awrr_h2 _ir_awrr_h3 _ir_awrr_h4 _ir_awrr_hextra \
        < "$_ir_awrr_path" || return 1
    [ "$_ir_awrr_h1" = pid ] && [ "$_ir_awrr_h2" = pgid ] && \
        [ "$_ir_awrr_h3" = session_id ] && [ "$_ir_awrr_h4" = start_ticks ] && \
        [ -z "$_ir_awrr_hextra" ] || return 1
    _ir_awrr_row=''
    _ir_awrr_seen=0
    while IFS= read -r _ir_awrr_line || [ -n "$_ir_awrr_line" ]; do
        _ir_awrr_seen=$((_ir_awrr_seen + 1))
        [ "$_ir_awrr_seen" -eq 1 ] && continue
        [ -z "$_ir_awrr_line" ] && continue
        [ -z "$_ir_awrr_row" ] || return 1
        _ir_awrr_row=$_ir_awrr_line
    done < "$_ir_awrr_path"
    [ -n "$_ir_awrr_row" ] || return 1
    IFS="$IR_TAB" read -r IR_WORKER_READY_PID IR_WORKER_READY_PGID \
        IR_WORKER_READY_SESSION IR_WORKER_READY_START _ir_awrr_extra <<EOF
$_ir_awrr_row
EOF
    [ -z "$_ir_awrr_extra" ] || return 1
    ir_is_uint "${IR_WORKER_READY_PID:-}" || return 1
    ir_is_uint "${IR_WORKER_READY_PGID:-}" || return 1
    ir_is_uint "${IR_WORKER_READY_SESSION:-}" || return 1
    ir_is_uint "${IR_WORKER_READY_START:-}" || return 1
}

ir_action_worker_result_read() {
    _ir_awr_path=$1
    [ -r "$_ir_awr_path" ] || return 1
    IFS="$IR_TAB" read -r _ir_awr_h1 _ir_awr_h2 _ir_awr_h3 _ir_awr_h4 _ir_awr_hextra \
        < "$_ir_awr_path" || return 1
    [ "$_ir_awr_h1" = status ] && [ "$_ir_awr_h2" = detail ] && \
        [ "$_ir_awr_h3" = exit_code ] && [ "$_ir_awr_h4" = output_count ] && \
        [ -z "$_ir_awr_hextra" ] || return 1
    _ir_awr_row=''
    _ir_awr_extra=''
    _ir_awr_seen=0
    while IFS= read -r _ir_awr_line || [ -n "$_ir_awr_line" ]; do
        _ir_awr_seen=$((_ir_awr_seen + 1))
        [ "$_ir_awr_seen" -eq 1 ] && continue
        [ -z "$_ir_awr_line" ] && continue
        [ -z "$_ir_awr_row" ] || return 1
        _ir_awr_row=$_ir_awr_line
    done < "$_ir_awr_path"
    [ -n "$_ir_awr_row" ] || return 1
    IFS="$IR_TAB" read -r IR_WORKER_STATUS IR_WORKER_DETAIL IR_WORKER_RC \
        IR_WORKER_OUTPUT_COUNT _ir_awr_extra <<EOF
$_ir_awr_row
EOF
    [ -z "$_ir_awr_extra" ] || return 1
    case ${IR_WORKER_STATUS:-} in
        SUCCESS|EMPTY_VALIDATED|BOUNDED_TIME|BOUNDED_COUNT|BOUNDED_BYTES|PARTIAL|DENIED|UNSUPPORTED|CHANGED_DURING_READ|INTERFERED|ERROR|ABORTED) ;;
        *) return 1 ;;
    esac
    ir_is_safe_id "${IR_WORKER_DETAIL:-}" || return 1
    ir_is_uint "${IR_WORKER_RC:-}" || return 1
    ir_is_uint "${IR_WORKER_OUTPUT_COUNT:-}" || return 1
    return 0
}

ir_active_action_identity_matches() {
    _ir_aaim_pid=${IR_ACTIVE_ACTION_PID:-0}
    _ir_aaim_expected=${IR_ACTIVE_ACTION_START_TICKS:-0}
    ir_is_uint "$_ir_aaim_pid" || return 1
    [ "$_ir_aaim_pid" -gt 0 ] || return 1
    _ir_aaim_observed=$(ir_proc_start_ticks "$_ir_aaim_pid" 2>/dev/null) || return 1
    [ "$_ir_aaim_observed" = "$_ir_aaim_expected" ]
}

ir_clear_active_action() {
    IR_ACTIVE_ACTION_PID=0
    IR_ACTIVE_ACTION_START_TICKS=0
    IR_ACTIVE_ACTION_SESSION_ID=0
    IR_ACTIVE_ACTION_GROUP=0
    IR_ACTIVE_ACTION_WATCHDOG_PID=0
}

ir_action_watchdog_sleep_prepare() {
    IR_ACTION_WATCHDOG_SLEEP=''
    _ir_awsp_command=$(command -v sleep 2>/dev/null) || return 126
    [ -n "$_ir_awsp_command" ] || return 126
    "$_ir_awsp_command" 0 </dev/null >/dev/null 2>&1 || return 126
    IR_ACTION_WATCHDOG_SLEEP=$_ir_awsp_command
}

ir_action_watchdog_error_write() {
    _ir_awew_path=$1
    _ir_awew_reason=$2
    _ir_awew_rc=$3
    {
        printf 'reason\texit_code\n'
        printf '%s\t%s\n' "$_ir_awew_reason" "$_ir_awew_rc"
    } > "$_ir_awew_path"
}

ir_terminate_active_action() {
    if ir_active_action_identity_matches; then
        if [ "${IR_ACTIVE_ACTION_GROUP:-0}" -eq 1 ] && \
           [ "${IR_ACTIVE_ACTION_SESSION_ID:-0}" -gt 0 ] && \
           ir_process_group_has_live_members "$IR_ACTIVE_ACTION_PID" "$IR_ACTIVE_ACTION_SESSION_ID"; then
            kill -TERM "-${IR_ACTIVE_ACTION_PID}" 2>/dev/null || :
            sleep 0.05 2>/dev/null || :
            kill -KILL "-${IR_ACTIVE_ACTION_PID}" 2>/dev/null || :
            ir_wait_process_group_quiescent "$IR_ACTIVE_ACTION_PID" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
        else
            _ir_taa_tree=$(ir_process_tree_pids "$IR_ACTIVE_ACTION_PID" 2>/dev/null) || _ir_taa_tree=$IR_ACTIVE_ACTION_PID
            ir_signal_pid_list TERM $_ir_taa_tree
            sleep 0.05 2>/dev/null || :
            ir_signal_pid_list KILL $_ir_taa_tree
        fi
        wait "$IR_ACTIVE_ACTION_PID" 2>/dev/null || :
    fi
    if ir_is_uint "${IR_ACTIVE_ACTION_WATCHDOG_PID:-0}" && [ "$IR_ACTIVE_ACTION_WATCHDOG_PID" -gt 0 ]; then
        kill -TERM "$IR_ACTIVE_ACTION_WATCHDOG_PID" 2>/dev/null || :
        wait "$IR_ACTIVE_ACTION_WATCHDOG_PID" 2>/dev/null || :
    fi
    ir_clear_active_action
}

ir_run_action() {
    _ir_ra_id=$1
    _ir_ra_phase=$2
    _ir_ra_impact=$3
    _ir_ra_func=$4
    ir_log "Action $_ir_ra_id"
    ir_action_begin "$_ir_ra_id" "$_ir_ra_phase" "$_ir_ra_impact" || ir_die "无法开始动作 $_ir_ra_id"
    if ir_global_time_exceeded; then
        ir_set_action_status BOUNDED_TIME GLOBAL_DEADLINE_BEFORE_ACTION
        ir_action_finish 0
        return 0
    fi
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       [ "$_ir_ra_phase" != PRESEAL_VALIDATION ] && \
       [ -s "$IR_ROOT/00_case/evidence_budget_stop.flag" ]; then
        ir_set_action_status BOUNDED_BYTES EVIDENCE_BUDGET_STOPPED_AFTER_VIOLATION
        ir_action_finish 0
        return 0
    fi
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       [ "$_ir_ra_phase" != PRESEAL_VALIDATION ]; then
        if ! ir_remaining_evidence_budget >/dev/null 2>&1; then
            ir_set_action_status PARTIAL EVIDENCE_BUDGET_UNMEASURABLE
            ir_action_finish 1
            return 0
        fi
        if [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
            ir_set_action_status BOUNDED_BYTES "${IR_EVIDENCE_BUDGET_STATE:-RAW_BUDGET_EXHAUSTED}"
            ir_action_finish 0
            return 0
        fi
    fi

    _ir_ra_result="$IR_CURRENT_ACTION_DIR/worker_result.tsv"
    _ir_ra_state="$IR_CURRENT_ACTION_DIR/worker_state.tsv"
    _ir_ra_timeout_flag="$IR_CURRENT_ACTION_DIR/worker_timeout.flag"
    _ir_ra_watchdog_error_flag="$IR_CURRENT_ACTION_DIR/worker_watchdog_error.tsv"
    _ir_ra_ready="$IR_CURRENT_ACTION_DIR/worker_ready.tsv"
    _ir_ra_go="$IR_CURRENT_ACTION_DIR/worker_go.raw"
    rm -f -- "$_ir_ra_result" "$_ir_ra_state" "$_ir_ra_timeout_flag" \
        "$_ir_ra_watchdog_error_flag" "$_ir_ra_ready" "$_ir_ra_go" 2>/dev/null || :
    if ! ir_action_watchdog_sleep_prepare; then
        ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
            SLEEP_PREFLIGHT_FAILED 126 || :
        [ ! -f "$_ir_ra_watchdog_error_flag" ] || \
            ir_record_output "${_ir_ra_watchdog_error_flag#"$IR_ROOT"/}"
        ir_set_action_status ERROR ACTION_WATCHDOG_PREREQUISITE_FAILED
        ir_action_finish 126
        _ir_ra_after_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_after_bytes=UNKNOWN
        printf '%s\t%s\t%s\n' "$_ir_ra_id" "$_ir_ra_after_bytes" "$(ir_now_epoch)" >> "$IR_ROOT/00_case/budget_checkpoints.tsv"
        return 0
    fi
    _ir_ra_sleep_command=$IR_ACTION_WATCHDOG_SLEEP
    _ir_ra_group=0
    _ir_ra_startup_failure=0
    _ir_ra_watchdog_failure=0
    if [ "${IR_CAN_REEXEC_ACTION_WORKER:-0}" -eq 1 ] && [ -r "${IR_SELF_PATH:-}" ] && \
       command -v setsid >/dev/null 2>&1; then
        ir_export_action_worker_context
        IR_INTERNAL_ACTION_WORKER=1 setsid sh "$IR_SELF_PATH" --ir-internal-action-worker \
            "$_ir_ra_func" "$_ir_ra_result" "$_ir_ra_state" "$_ir_ra_ready" "$_ir_ra_go" \
            > "$IR_CURRENT_ACTION_DIR/stdout.raw" 2> "$IR_CURRENT_ACTION_DIR/stderr.raw" &
        _ir_ra_pid=$!
        _ir_ra_group=1
    else
        (
            trap - HUP INT TERM
            set +e
            "$_ir_ra_func"
            _ir_worker_rc=$?
            if ! ir_runtime_state_write "$_ir_ra_state"; then
                printf '%s\n' 'worker runtime state publication failed' >&2
                rm -f -- "$_ir_ra_result" "${_ir_ra_result}.tmp.$$" 2>/dev/null || :
                exit 1
            fi
            if ! {
                printf 'status\tdetail\texit_code\toutput_count\n'
                printf '%s\t%s\t%s\t%s\n' "${IR_ACTION_STATUS:-}" "${IR_ACTION_DETAIL:-NONE}" \
                    "$_ir_worker_rc" "${IR_ACTION_OUTPUT_COUNT:-0}"
            } > "${_ir_ra_result}.tmp.$$" || ! mv -- "${_ir_ra_result}.tmp.$$" "$_ir_ra_result"; then
                printf '%s\n' 'worker result commit publication failed' >&2
                rm -f -- "${_ir_ra_result}.tmp.$$" 2>/dev/null || :
                exit 1
            fi
            exit "$_ir_worker_rc"
        ) > "$IR_CURRENT_ACTION_DIR/stdout.raw" 2> "$IR_CURRENT_ACTION_DIR/stderr.raw" &
        _ir_ra_pid=$!
    fi
    IR_ACTIVE_ACTION_PID=$_ir_ra_pid
    IR_ACTIVE_ACTION_START_TICKS=$(ir_proc_start_ticks "$_ir_ra_pid" 2>/dev/null) || IR_ACTIVE_ACTION_START_TICKS=0
    if [ "$_ir_ra_group" -eq 1 ]; then
        _ir_ra_ready_attempt=0
        while [ ! -r "$_ir_ra_ready" ] && [ "$_ir_ra_ready_attempt" -lt 20 ] && \
              kill -0 "$_ir_ra_pid" 2>/dev/null; do
            _ir_ra_ready_attempt=$((_ir_ra_ready_attempt + 1))
            if ! "$_ir_ra_sleep_command" 0.05 2>/dev/null; then
                _ir_ra_startup_failure=1
                _ir_ra_watchdog_failure=1
                ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
                    SLEEP_RUNTIME_FAILED 126 || :
                break
            fi
        done
        if [ "$_ir_ra_watchdog_failure" -eq 0 ] && \
           ir_action_worker_ready_read "$_ir_ra_ready" && \
           [ "$IR_WORKER_READY_PID" = "$_ir_ra_pid" ] && \
           [ "$IR_WORKER_READY_PGID" = "$_ir_ra_pid" ] && \
           [ "$IR_WORKER_READY_SESSION" = "$_ir_ra_pid" ]; then
            IR_ACTIVE_ACTION_START_TICKS=$IR_WORKER_READY_START
            IR_ACTIVE_ACTION_SESSION_ID=$IR_WORKER_READY_SESSION
            _ir_ra_mode=GROUP
        else
            _ir_ra_startup_failure=1
            _ir_ra_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_tree=$_ir_ra_pid
            ir_signal_pid_list TERM $_ir_ra_tree
            "$_ir_ra_sleep_command" 1 2>/dev/null || :
            ir_signal_pid_list KILL $_ir_ra_tree
        fi
        if [ "$_ir_ra_startup_failure" -eq 0 ]; then
            printf '%s\n' "$_ir_ra_mode" > "${_ir_ra_go}.tmp.$$" && \
                if ! mv -- "${_ir_ra_go}.tmp.$$" "$_ir_ra_go"; then
                    _ir_ra_startup_failure=1
                    _ir_ra_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_tree=$_ir_ra_pid
                    ir_signal_pid_list TERM $_ir_ra_tree
                    "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
                    ir_signal_pid_list KILL $_ir_ra_tree
                fi
        fi
    fi
    IR_ACTIVE_ACTION_GROUP=$_ir_ra_group

    if [ "$_ir_ra_startup_failure" -eq 1 ]; then
        wait "$_ir_ra_pid" 2>/dev/null || :
        ir_clear_active_action
        if [ "$_ir_ra_watchdog_failure" -eq 1 ]; then
            [ ! -f "$_ir_ra_watchdog_error_flag" ] || \
                ir_record_output "${_ir_ra_watchdog_error_flag#"$IR_ROOT"/}"
            ir_set_action_status ERROR ACTION_WATCHDOG_RUNTIME_FAILED
            ir_action_finish 126
        else
            ir_set_action_status ERROR WORKER_READY_TIMEOUT
            ir_action_finish 1
        fi
        _ir_ra_after_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_after_bytes=UNKNOWN
        printf '%s\t%s\t%s\n' "$_ir_ra_id" "$_ir_ra_after_bytes" "$(ir_now_epoch)" >> "$IR_ROOT/00_case/budget_checkpoints.tsv"
        [ "$_ir_ra_watchdog_failure" -eq 1 ] && return 0
        return 1
    fi

    _ir_ra_seconds=$(ir_remaining_action_seconds 2>/dev/null) || _ir_ra_seconds=0
    _ir_ra_watchdog=''
    if [ "$_ir_ra_seconds" -le 0 ]; then
        : > "$_ir_ra_timeout_flag"
        _ir_ra_tree=''
        if [ "$_ir_ra_group" -eq 1 ]; then
            printf 'PGID:%s\n' "$_ir_ra_pid" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
            kill -TERM "-$_ir_ra_pid" 2>/dev/null || :
        else
            _ir_ra_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_tree=$_ir_ra_pid
            printf '%s\n' "$_ir_ra_tree" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
            ir_signal_pid_list TERM $_ir_ra_tree
        fi
        "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
        if [ "$_ir_ra_group" -eq 1 ]; then
            kill -KILL "-$_ir_ra_pid" 2>/dev/null || :
            ir_wait_process_group_quiescent "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
        else
            ir_signal_pid_list KILL $_ir_ra_tree
        fi
        : > "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
        if [ "$_ir_ra_group" -eq 1 ]; then
            kill -0 "-$_ir_ra_pid" 2>/dev/null && printf 'PGID:%s\n' "$_ir_ra_pid" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
        else
            for _ir_ra_survivor in $_ir_ra_tree; do
                kill -0 "$_ir_ra_survivor" 2>/dev/null && printf '%s\n' "$_ir_ra_survivor" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
            done
        fi
    else
        (
            set +e
            _ir_aw_sleep_pid=''
            trap '[ -n "${_ir_aw_sleep_pid:-}" ] && kill "$_ir_aw_sleep_pid" 2>/dev/null || :; exit 0' HUP INT TERM
            "$_ir_ra_sleep_command" "$_ir_ra_seconds" &
            _ir_aw_sleep_pid=$!
            if wait "$_ir_aw_sleep_pid"; then
                _ir_aw_state=TIMEOUT
                _ir_aw_sleep_rc=0
            else
                _ir_aw_sleep_rc=$?
                _ir_aw_state=WATCHDOG_ERROR
                ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
                    SLEEP_RUNTIME_FAILED "$_ir_aw_sleep_rc" || :
            fi
            if { [ "$_ir_ra_group" -eq 1 ] && ir_process_group_has_live_members "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID"; } || \
               { [ "$_ir_ra_group" -ne 1 ] && kill -0 "$_ir_ra_pid" 2>/dev/null; }; then
                [ "$_ir_aw_state" != TIMEOUT ] || : > "$_ir_ra_timeout_flag"
                _ir_aw_tree=''
                if [ "$_ir_ra_group" -eq 1 ]; then
                    printf 'PGID:%s\n' "$_ir_ra_pid" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
                    kill -TERM "-$_ir_ra_pid" 2>/dev/null || :
                else
                    _ir_aw_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_aw_tree=$_ir_ra_pid
                    printf '%s\n' "$_ir_aw_tree" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
                    ir_signal_pid_list TERM $_ir_aw_tree
                fi
                "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
                if [ "$_ir_ra_group" -eq 1 ]; then
                    kill -KILL "-$_ir_ra_pid" 2>/dev/null || :
                    ir_wait_process_group_quiescent "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
                else
                    ir_signal_pid_list KILL $_ir_aw_tree
                fi
                : > "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
                if [ "$_ir_ra_group" -eq 1 ]; then
                    kill -0 "-$_ir_ra_pid" 2>/dev/null && printf 'PGID:%s\n' "$_ir_ra_pid" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
                else
                    for _ir_aw_survivor in $_ir_aw_tree; do
                        kill -0 "$_ir_aw_survivor" 2>/dev/null && printf '%s\n' "$_ir_aw_survivor" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
                    done
                fi
            fi
            [ "$_ir_aw_state" != WATCHDOG_ERROR ] || exit 126
            exit 0
        ) </dev/null >/dev/null 2>&1 &
        _ir_ra_watchdog=$!
        IR_ACTIVE_ACTION_WATCHDOG_PID=$_ir_ra_watchdog
    fi
    if wait "$_ir_ra_pid" 2>/dev/null; then
        _ir_ra_rc=0
    else
        _ir_ra_rc=$?
    fi
    _ir_ra_residual_group=0
    if [ "$_ir_ra_group" -eq 1 ] && [ ! -f "$_ir_ra_timeout_flag" ] && \
       [ ! -f "$_ir_ra_watchdog_error_flag" ]; then
        _ir_ra_residual_pids=$(ir_process_group_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_residual_pids=''
        if [ -n "$_ir_ra_residual_pids" ]; then
            _ir_ra_residual_group=1
            {
                printf 'pid\tstart_ticks\n'
                for _ir_ra_residual_pid in $_ir_ra_residual_pids; do
                    _ir_ra_residual_start=$(ir_proc_start_ticks "$_ir_ra_residual_pid" 2>/dev/null) || _ir_ra_residual_start=UNKNOWN
                    printf '%s\t%s\n' "$_ir_ra_residual_pid" "$_ir_ra_residual_start"
                done
            } > "$IR_CURRENT_ACTION_DIR/worker_residual_processes.tsv"
            for _ir_ra_residual_pid in $_ir_ra_residual_pids; do
                _ir_ra_residual_session=$(ir_proc_session "$_ir_ra_residual_pid" 2>/dev/null) || continue
                [ "$_ir_ra_residual_session" = "$IR_ACTIVE_ACTION_SESSION_ID" ] || continue
                kill -TERM "$_ir_ra_residual_pid" 2>/dev/null || :
            done
            "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
            for _ir_ra_residual_pid in $_ir_ra_residual_pids; do
                _ir_ra_residual_session=$(ir_proc_session "$_ir_ra_residual_pid" 2>/dev/null) || continue
                [ "$_ir_ra_residual_session" = "$IR_ACTIVE_ACTION_SESSION_ID" ] || continue
                kill -KILL "$_ir_ra_residual_pid" 2>/dev/null || :
            done
            ir_wait_process_group_quiescent "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
        fi
    fi
    _ir_ra_watchdog_rc=0
    _ir_ra_watchdog_cancelled=0
    if [ -n "${_ir_ra_watchdog:-}" ]; then
        if [ -f "$_ir_ra_timeout_flag" ] || [ -f "$_ir_ra_watchdog_error_flag" ]; then
            # The worker shell can exit on TERM before its descendants. Wait
            # for the watchdog's captured-tree KILL phase to finish.
            :
        else
            _ir_ra_watchdog_cancelled=1
            kill -TERM "$_ir_ra_watchdog" 2>/dev/null || :
        fi
        if wait "$_ir_ra_watchdog" 2>/dev/null; then
            _ir_ra_watchdog_rc=0
        else
            _ir_ra_watchdog_rc=$?
        fi
    fi
    ir_clear_active_action
    if [ -f "$_ir_ra_watchdog_error_flag" ] || \
       { [ "$_ir_ra_watchdog_cancelled" -eq 0 ] && [ "$_ir_ra_watchdog_rc" -ne 0 ]; }; then
        rm -f -- "$_ir_ra_timeout_flag" 2>/dev/null || :
        if [ ! -f "$_ir_ra_watchdog_error_flag" ]; then
            ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
                WATCHDOG_PROCESS_FAILED "$_ir_ra_watchdog_rc" || :
        fi
        [ ! -f "$_ir_ra_watchdog_error_flag" ] || \
            ir_record_output "${_ir_ra_watchdog_error_flag#"$IR_ROOT"/}"
        IR_ACTION_OUTPUT_COUNT=0
        while IFS= read -r _ir_ra_artifact_ref || [ -n "$_ir_ra_artifact_ref" ]; do
            IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
        done < "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
        ir_set_action_status ERROR ACTION_WATCHDOG_RUNTIME_FAILED
        _ir_ra_rc=126
        ir_reconcile_runtime_counters_from_ledgers
    elif [ -f "$_ir_ra_timeout_flag" ]; then
        rm -f -- "$_ir_ra_timeout_flag" 2>/dev/null || :
        IR_ACTION_OUTPUT_COUNT=0
        while IFS= read -r _ir_ra_artifact_ref || [ -n "$_ir_ra_artifact_ref" ]; do
            IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
        done < "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
        if [ "$_ir_ra_group" -eq 1 ]; then
            ir_set_action_status BOUNDED_TIME ACTION_HARD_DEADLINE
        else
            printf 'timeout_isolation\tPROCESS_TREE_FALLBACK\n' \
                > "$IR_CURRENT_ACTION_DIR/worker_timeout_isolation.tsv"
            ir_record_output "${IR_CURRENT_ACTION_DIR#"$IR_ROOT"/}/worker_timeout_isolation.tsv"
            ir_set_action_status PARTIAL ACTION_TIMEOUT_ISOLATION_DEGRADED
        fi
        _ir_ra_rc=124
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
        ir_reconcile_runtime_counters_from_ledgers
    elif [ -r "$_ir_ra_result" ]; then
        _ir_ra_commit_valid=0
        if [ ! -r "$_ir_ra_state" ]; then
            ir_set_action_status ERROR WORKER_STATE_MISSING
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        elif ! ir_action_worker_result_read "$_ir_ra_result"; then
            ir_set_action_status ERROR WORKER_RESULT_INVALID
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        elif ! ir_runtime_state_validate "$_ir_ra_state"; then
            ir_set_action_status ERROR WORKER_STATE_INVALID
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        elif [ "$IR_WORKER_RC" -ne "$_ir_ra_rc" ]; then
            ir_set_action_status ERROR WORKER_EXIT_MISMATCH
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        else
            if ir_runtime_state_load "$_ir_ra_state"; then
                _ir_ra_commit_valid=1
            else
                ir_set_action_status ERROR WORKER_STATE_APPLY_FAILED
                _ir_ra_rc=1
                ir_reconcile_runtime_counters_from_ledgers
            fi
        fi
        if [ "$_ir_ra_commit_valid" -eq 1 ]; then
            IR_ACTION_STATUS=$IR_WORKER_STATUS
            IR_ACTION_DETAIL=$IR_WORKER_DETAIL
            IR_ACTION_OUTPUT_COUNT=$IR_WORKER_OUTPUT_COUNT
            _ir_ra_rc=$IR_WORKER_RC
            if [ "$_ir_ra_residual_group" -eq 1 ]; then
                ir_record_output "${IR_CURRENT_ACTION_DIR#"$IR_ROOT"/}/worker_residual_processes.tsv"
                ir_set_action_status PARTIAL ACTION_RESIDUAL_PROCESSES_TERMINATED
                _ir_ra_rc=1
            fi
        fi
    else
        ir_set_action_status ERROR WORKER_RESULT_MISSING
        _ir_ra_rc=1
        ir_reconcile_runtime_counters_from_ledgers
    fi
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       ! ir_evidence_budget_postwrite_check; then
        _ir_ra_budget_detail=${IR_EVIDENCE_POSTWRITE_STATE:-UNAVAILABLE}
        printf '%s\t%s\n' "$_ir_ra_id" "$_ir_ra_budget_detail" \
            > "$IR_ROOT/00_case/evidence_budget_stop.flag" 2>/dev/null || :
        case $_ir_ra_budget_detail in
            RAW_BUDGET_EXCEEDED|FINALIZE_RESERVE_CONSUMED)
                ir_set_action_status BOUNDED_BYTES EVIDENCE_BUDGET_${_ir_ra_budget_detail}
                [ "$_ir_ra_rc" -eq 124 ] || [ "$_ir_ra_rc" -eq 126 ] || _ir_ra_rc=125
                ;;
            *)
                ir_set_action_status PARTIAL EVIDENCE_BUDGET_UNMEASURABLE
                [ "$_ir_ra_rc" -eq 124 ] || [ "$_ir_ra_rc" -eq 126 ] || _ir_ra_rc=1
                ;;
        esac
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
    fi
    ir_refresh_sample_budget_from_artifacts 2>/dev/null || :
    ir_action_finish "$_ir_ra_rc"
    _ir_ra_after_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_after_bytes=UNKNOWN
    printf '%s\t%s\t%s\n' "$_ir_ra_id" "$_ir_ra_after_bytes" "$(ir_now_epoch)" >> "$IR_ROOT/00_case/budget_checkpoints.tsv"
}
ir_abort_handler() {
    _ir_sig=$1
    [ "$IR_ABORTING" -eq 0 ] || exit 130
    IR_ABORTING=1
    ir_terminate_active_action
    if [ -n "$IR_CURRENT_ACTION" ] && [ -n "${IR_ACTION_EVENTS-}" ]; then
        IR_ACTION_STATUS=ABORTED
        IR_ACTION_DETAIL="SIGNAL_${_ir_sig}"
        ir_action_finish 130
    fi
    if [ -n "${IR_ROOT-}" ] && [ -d "${IR_ROOT-}" ]; then
        printf '%s\t%s\t%s\n' "$(ir_now_epoch)" "$(ir_monotonic_ns)" "$_ir_sig" \
            > "$IR_ROOT/99_diagnostics/collector_aborted.tsv" 2>/dev/null || :
    fi
    command -v ir_cleanup_runtime_indexes >/dev/null 2>&1 && ir_cleanup_runtime_indexes
    exit 130
}
