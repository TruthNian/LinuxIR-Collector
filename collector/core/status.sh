# Package state derivation. States are intentionally independent.

ir_status_count() {
    _ir_sc_status=$1
    _ir_sc_count=0
    if [ -r "$IR_ACTION_RUNS" ]; then
        while IFS="$IR_TAB" read -r _ir_id _ir_ver _ir_phase _ir_impact _ir_status _ir_detail _ir_rc _ir_start _ir_end
        do
            [ "$_ir_status" = "$_ir_sc_status" ] && _ir_sc_count=$((_ir_sc_count + 1))
        done < "$IR_ACTION_RUNS"
    fi
    printf '%s\n' "$_ir_sc_count"
}

ir_impact_state_count() {
    _ir_isc_impact=$1
    _ir_isc_status=$2
    _ir_isc_count=0
    if [ -r "$IR_ACTION_RUNS" ]; then
        while IFS="$IR_TAB" read -r _ir_id _ir_ver _ir_phase _ir_impact _ir_status _ir_detail _ir_rc _ir_start _ir_end
        do
            [ "$_ir_impact" = "$_ir_isc_impact" ] && [ "$_ir_status" = "$_ir_isc_status" ] && \
                _ir_isc_count=$((_ir_isc_count + 1))
        done < "$IR_ACTION_RUNS"
    fi
    printf '%s\n' "$_ir_isc_count"
}

ir_action_state() {
    _ir_as_id=$1
    _ir_as_result=MISSING
    if [ -r "$IR_ACTION_RUNS" ]; then
        while IFS="$IR_TAB" read -r _ir_id _ir_ver _ir_phase _ir_impact _ir_status _ir_detail _ir_rc _ir_start _ir_end
        do
            [ "$_ir_id" = "$_ir_as_id" ] && _ir_as_result=$_ir_status
        done < "$IR_ACTION_RUNS"
    fi
    printf '%s\n' "$_ir_as_result"
}

ir_derive_package_states() {
    _ir_errors=$(ir_status_count ERROR)
    _ir_aborted=$(( $(ir_impact_state_count blocking ABORTED) + $(ir_impact_state_count core-gap ABORTED) ))
    _ir_partial=0
    for _ir_failure_state in PARTIAL DENIED UNSUPPORTED CHANGED_DURING_READ INTERFERED ERROR
    do
        _ir_partial=$((_ir_partial + $(ir_impact_state_count blocking "$_ir_failure_state") + $(ir_impact_state_count core-gap "$_ir_failure_state")))
    done
    _ir_bounded=0
    for _ir_bounded_state in BOUNDED_TIME BOUNDED_COUNT BOUNDED_BYTES
    do
        _ir_bounded=$((_ir_bounded + $(ir_impact_state_count blocking "$_ir_bounded_state") + $(ir_impact_state_count core-gap "$_ir_bounded_state")))
    done

    if [ "$_ir_aborted" -gt 0 ]; then
        ACQUISITION_STATE=ABORTED
    elif [ "$_ir_errors" -gt 0 ]; then
        ACQUISITION_STATE=INCOMPLETE
    elif [ "$_ir_partial" -gt 0 ]; then
        ACQUISITION_STATE=INCOMPLETE
    elif [ "$_ir_bounded" -gt 0 ]; then
        ACQUISITION_STATE=BOUNDED
    else
        ACQUISITION_STATE=COMPLETE
    fi

    _ir_proc_state=$(ir_action_state core_proc_snapshot)
    _ir_net_state=$(ir_action_state core_network_proc)
    case "$_ir_proc_state:$_ir_net_state" in
        SUCCESS:SUCCESS)
        VOLATILE_STATE=COMPLETE
        ;;
        SUCCESS:BOUNDED_*|BOUNDED_*:SUCCESS|BOUNDED_*:BOUNDED_*)
        VOLATILE_STATE=BOUNDED
        [ "$ACQUISITION_STATE" = COMPLETE ] && ACQUISITION_STATE=BOUNDED
        ;;
        *)
        VOLATILE_STATE=INCOMPLETE
        [ "$ACQUISITION_STATE" = COMPLETE ] && ACQUISITION_STATE=INCOMPLETE
        ;;
    esac

    ir_reconcile_preservation_requirements
    if [ -r "$IR_ROOT/00_case/preservation_results_reconciled.tsv" ]; then
        IR_PRESERVATION_REQUIRED_COUNT=0
        IR_PRESERVATION_COMPLETE_COUNT=0
        IR_PRESERVATION_BOUNDED_COUNT=0
        IR_PRESERVATION_INCOMPLETE_COUNT=0
        IR_PRESERVATION_UNTERMINATED_COUNT=0
        while IFS="$IR_TAB" read -r _ir_req _ir_outcome _ir_attempt _ir_artifact _ir_hash _ir_bytes _ir_identity _ir_gap
        do
            [ "$_ir_req" = requirement_id ] && continue
            [ -n "$_ir_req" ] || continue
            IR_PRESERVATION_REQUIRED_COUNT=$((IR_PRESERVATION_REQUIRED_COUNT + 1))
            case $_ir_outcome in
                COMPLETE|EMPTY_VALIDATED) IR_PRESERVATION_COMPLETE_COUNT=$((IR_PRESERVATION_COMPLETE_COUNT + 1)) ;;
                BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) IR_PRESERVATION_BOUNDED_COUNT=$((IR_PRESERVATION_BOUNDED_COUNT + 1)) ;;
                INCOMPLETE|DENIED|UNSUPPORTED|CHANGED|INTERFERED) IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1)) ;;
                *) IR_PRESERVATION_UNTERMINATED_COUNT=$((IR_PRESERVATION_UNTERMINATED_COUNT + 1)); IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1)) ;;
            esac
        done < "$IR_ROOT/00_case/preservation_results_reconciled.tsv"
    fi
    if [ "${IR_PRESERVATION_REQUIRED_COUNT:-0}" -eq 0 ]; then
        SAMPLE_STATE=NOT_REQUESTED
    elif [ "${IR_PRESERVATION_INCOMPLETE_COUNT:-0}" -gt 0 ]; then
        SAMPLE_STATE=INCOMPLETE
    elif [ "${IR_PRESERVATION_BOUNDED_COUNT:-0}" -gt 0 ]; then
        SAMPLE_STATE=BOUNDED
    elif [ "${IR_PRESERVATION_COMPLETE_COUNT:-0}" -eq "${IR_PRESERVATION_REQUIRED_COUNT:-0}" ]; then
        SAMPLE_STATE=COMPLETE
    else
        SAMPLE_STATE=INCOMPLETE
    fi

    # Host advisory state reports what was actually produced.  The legacy
    # --no-host-advisory flag is deliberately unable to suppress candidate
    # promotion or hide advisory failures because both would reduce or
    # misrepresent the acquired evidence.
    if [ "${IR_ADVISORY_FAILED:-0}" -gt 0 ]; then
        HOST_ADVISORY_STATE=FAILED
    elif [ "${IR_ADVISORY_PARTIAL:-0}" -gt 0 ]; then
        HOST_ADVISORY_STATE=PARTIAL
    else
        HOST_ADVISORY_STATE=VALID
    fi

    SEAL_STATE=UNSEALED
    TRANSPORT_STATE=NOT_VERIFIED
    OFFLINE_ANALYSIS_STATE=NOT_RUN

    if [ "$ACQUISITION_STATE" = ABORTED ] || [ "$ACQUISITION_STATE" = INCOMPLETE ] || [ "$SAMPLE_STATE" = INCOMPLETE ]; then
        DISPOSITION=ANALYZE_WITH_GAPS
        IR_FINAL_EXIT_CODE=10
    elif [ "$ACQUISITION_STATE" = BOUNDED ] || [ "$SAMPLE_STATE" = BOUNDED ] || [ "$HOST_ADVISORY_STATE" = PARTIAL ] || [ "$HOST_ADVISORY_STATE" = FAILED ]; then
        DISPOSITION=ANALYZE_WITH_GAPS
        IR_FINAL_EXIT_CODE=10
    else
        DISPOSITION=READY_FOR_ANALYSIS
        IR_FINAL_EXIT_CODE=0
    fi
}

ir_write_integrity_state() {
    ir_derive_package_states
    _ir_state="$IR_ROOT/00_case/evidence_integrity_state.json"
    _ir_error_count=$(ir_status_count ERROR)
    _ir_partial_count=$(ir_status_count PARTIAL)
    _ir_bounded_count=$(( $(ir_status_count BOUNDED_TIME) + $(ir_status_count BOUNDED_COUNT) + $(ir_status_count BOUNDED_BYTES) ))
    cat > "${_ir_state}.tmp.$$" <<EOF
{
  "release_id": "$IR_RELEASE_ID",
  "schema_version": "$IR_SCHEMA_VERSION",
  "policy_id": "$POLICY_ID",
  "collection_id": "$COLLECTION_ID",
  "acquisition_state": "$ACQUISITION_STATE",
  "volatile_state": "$VOLATILE_STATE",
  "sample_state": "$SAMPLE_STATE",
  "host_advisory_state": "$HOST_ADVISORY_STATE",
  "seal_state": "$SEAL_STATE",
  "transport_state": "$TRANSPORT_STATE",
  "offline_analysis_state": "$OFFLINE_ANALYSIS_STATE",
  "disposition": "$DISPOSITION",
  "expected_collector_exit_code": $IR_FINAL_EXIT_CODE,
  "action_summary": {
    "error": $_ir_error_count,
    "partial": $_ir_partial_count,
    "bounded": $_ir_bounded_count
  },
  "sample_summary": {
    "tier_a": ${IR_TIER_A_COUNT:-0},
    "required": ${IR_PRESERVATION_REQUIRED_COUNT:-0},
    "complete": ${IR_PRESERVATION_COMPLETE_COUNT:-0},
    "bounded": ${IR_PRESERVATION_BOUNDED_COUNT:-0},
    "incomplete": ${IR_PRESERVATION_INCOMPLETE_COUNT:-0},
    "unterminated": ${IR_PRESERVATION_UNTERMINATED_COUNT:-0}
  },
  "external_receipt_generated": false,
  "state_semantics": "pre-seal; trusted analyzer determines final seal and transport state"
}
EOF
    mv -- "${_ir_state}.tmp.$$" "$_ir_state" || return 1
    return 0
}
