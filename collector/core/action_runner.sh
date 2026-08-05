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

ir_run_action() {
    _ir_ra_id=$1
    _ir_ra_phase=$2
    _ir_ra_impact=$3
    _ir_ra_func=$4
    ir_log "Action $_ir_ra_id"
    ir_action_begin "$_ir_ra_id" "$_ir_ra_phase" "$_ir_ra_impact" || ir_die "无法开始动作 $_ir_ra_id"
    case $_ir_ra_phase in
        BASELINE_COVERAGE|EVIDENCE_DIRECTED_EXPANSION)
            if ir_global_time_exceeded; then
                ir_set_action_status BOUNDED_TIME GLOBAL_DEADLINE_BEFORE_ACTION
                ir_action_finish 0
                return 0
            fi
            _ir_ra_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_bytes=''
            if [ -n "$_ir_ra_bytes" ] && [ "$_ir_ra_bytes" -ge "$RAW_BUDGET_BYTES" ]; then
                ir_set_action_status BOUNDED_BYTES RAW_BUDGET_BEFORE_ACTION
                ir_action_finish 0
                return 0
            fi
            ;;
    esac
    "$_ir_ra_func" > "$IR_CURRENT_ACTION_DIR/stdout.raw" 2> "$IR_CURRENT_ACTION_DIR/stderr.raw"
    _ir_ra_rc=$?
    ir_action_finish "$_ir_ra_rc"
    _ir_ra_after_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_after_bytes=UNKNOWN
    printf '%s\t%s\t%s\n' "$_ir_ra_id" "$_ir_ra_after_bytes" "$(ir_now_epoch)" >> "$IR_ROOT/00_case/budget_checkpoints.tsv"
}

ir_abort_handler() {
    _ir_sig=$1
    [ "$IR_ABORTING" -eq 0 ] || exit 130
    IR_ABORTING=1
    if [ -n "$IR_CURRENT_ACTION" ] && [ -n "${IR_ACTION_EVENTS-}" ]; then
        IR_ACTION_STATUS=ABORTED
        IR_ACTION_DETAIL="SIGNAL_${_ir_sig}"
        ir_action_finish 130
    fi
    if [ -n "${IR_ROOT-}" ] && [ -d "${IR_ROOT-}" ]; then
        printf '%s\t%s\t%s\n' "$(ir_now_epoch)" "$(ir_monotonic_ns)" "$_ir_sig" \
            > "$IR_ROOT/99_diagnostics/collector_aborted.tsv" 2>/dev/null || :
    fi
    exit 130
}
