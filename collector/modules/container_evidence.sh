# Generic, node-local container evidence engine.  Runtime adapters submit
# normalized file candidates; this module performs name-independent scheduling,
# bounded raw acquisition, and coverage accounting.

ir_container_log_source_limit() {
    case $PROFILE in
        quick) printf '64\n' ;;
        standard) printf '256\n' ;;
        extended) printf '1024\n' ;;
        *) printf '256\n' ;;
    esac
}

ir_container_log_inventory_limit() {
    _ir_cil_selected=$(ir_container_log_source_limit)
    printf '%s\n' $((_ir_cil_selected * 32))
}

ir_container_log_root_inventory_limit() {
    _ir_cril_selected=$(ir_container_log_source_limit)
    printf '%s\n' $((_ir_cril_selected * 8))
}

ir_container_rotation_per_group_limit() {
    case $PROFILE in
        quick) printf '3\n' ;;
        standard) printf '8\n' ;;
        extended) printf '16\n' ;;
        *) printf '8\n' ;;
    esac
}

ir_container_log_total_limit() {
    case $PROFILE in
        quick) printf '134217728\n' ;;
        standard) printf '1073741824\n' ;;
        extended) printf '4294967296\n' ;;
        *) printf '1073741824\n' ;;
    esac
}

ir_container_discovery_output_limit() {
    case $PROFILE in
        quick) printf '2097152\n' ;;
        standard) printf '8388608\n' ;;
        extended) printf '33554432\n' ;;
        *) printf '8388608\n' ;;
    esac
}

ir_container_add_artifact_bytes() {
    _ir_cab_refs=$1
    [ -n "$_ir_cab_refs" ] && [ "$_ir_cab_refs" != NONE ] || return 0
    _ir_cab_oldifs=$IFS
    IFS=,
    set -- $_ir_cab_refs
    IFS=$_ir_cab_oldifs
    for _ir_cab_ref
    do
        case $_ir_cab_ref in
            *.identity.raw|*.bounded_identity.raw|*.identity.tsv|*.symlink_target.raw|*.stderr.raw)
                continue
                ;;
        esac
        [ -f "$IR_ROOT/$_ir_cab_ref" ] || continue
        _ir_cab_bytes=$(ir_file_bytes "$IR_ROOT/$_ir_cab_ref" 2>/dev/null) || _ir_cab_bytes=0
        ir_is_uint "$_ir_cab_bytes" || _ir_cab_bytes=0
        IR_CONTAINER_LOG_BYTES_USED=$((IR_CONTAINER_LOG_BYTES_USED + _ir_cab_bytes))
    done
}

ir_container_value_seen() {
    _ir_cvs_value=$1
    _ir_cvs_file=$2
    [ -r "$_ir_cvs_file" ] || return 1
    if command -v grep >/dev/null 2>&1; then
        grep -F -x -q "$_ir_cvs_value" "$_ir_cvs_file" 2>/dev/null
        return $?
    fi
    ir_file_contains_line "$_ir_cvs_value" "$_ir_cvs_file"
}

ir_container_group_key() {
    _ir_cgk_group=$1
    if command -v cksum >/dev/null 2>&1; then
        set -- $(printf '%s' "$_ir_cgk_group" | cksum 2>/dev/null)
        if ir_is_uint "${1-}" && ir_is_uint "${2-}"; then
            printf '%010u_%010u\n' "$1" "$2"
            return 0
        fi
    fi
    ir_path_hex "$_ir_cgk_group" 2>/dev/null || printf 'UNAVAILABLE\n'
}

ir_container_safe_absolute_path() {
    case $1 in
        /*) ;;
        *) return 1 ;;
    esac
    case $1 in
        *"$IR_TAB"*|*"$IR_NEWLINE"*|*"$IR_CARRIAGE_RETURN"*|*/../*|*/..)
            return 1
            ;;
    esac
    return 0
}

ir_container_evidence_note_adapter() {
    _ir_cna_adapter=$1
    _ir_cna_runtime=$2
    _ir_cna_capability=$3
    _ir_cna_status=$4
    _ir_cna_refs=$5
    _ir_cna_gap=$6
    _ir_cna_impact=${7:-0}
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_cna_adapter" "$_ir_cna_runtime" "$_ir_cna_capability" \
        "$_ir_cna_status" "$_ir_cna_refs" "$_ir_cna_gap" \
        >> "$IR_CONTAINER_ADAPTER_INDEX"
    if [ "$_ir_cna_impact" -eq 1 ]; then
        IR_CONTAINER_ADAPTER_DECLARED_GAPS=$((IR_CONTAINER_ADAPTER_DECLARED_GAPS + 1))
    fi
}

ir_container_evidence_init() {
    IR_CONTAINER_ROOT_INDEX="$IR_ROOT/01_raw/containers/log_root_index.tsv"
    IR_CONTAINER_CANDIDATE_INDEX="$IR_ROOT/01_raw/containers/log_candidate_index.tsv"
    IR_CONTAINER_SOURCE_INDEX="$IR_ROOT/01_raw/containers/log_source_index.tsv"
    IR_CONTAINER_ADAPTER_INDEX="$IR_ROOT/01_raw/containers/adapter_coverage.tsv"
    IR_CONTAINER_COVERAGE_INDEX="$IR_ROOT/01_raw/containers/log_coverage.tsv"
    IR_CONTAINER_PATH_SEEN="$IR_ROOT/99_diagnostics/container_log_path_seen_hex.raw"
    IR_CONTAINER_IDENTITY_SEEN="$IR_ROOT/99_diagnostics/container_log_identity_seen.raw"
    IR_CONTAINER_ROOT_SEEN="$IR_ROOT/99_diagnostics/container_log_root_seen_hex.raw"
    IR_CONTAINER_ROOT_MAP="$IR_ROOT/99_diagnostics/container_log_root_map.tsv"
    IR_CONTAINER_CANDIDATE_QUEUE="$IR_ROOT/99_diagnostics/container_log_candidate_queue.tsv"
    IR_CONTAINER_SORTED_QUEUE="$IR_ROOT/99_diagnostics/container_log_candidate_queue.sorted.tsv"

    printf 'root_id\tadapter\truntime\troot_kind\troot_path_hex\tlocator_raw_ref\troot_identity\tdiscovery_state\tgap_reason\n' \
        > "$IR_CONTAINER_ROOT_INDEX"
    printf 'candidate_id\troot_id\tadapter\truntime\tsource_class\tstate\tlog_driver\tgeneration\tgeneration_rank\tgroup_key\tsource_path_hex\tlocator_raw_ref\tpre_identity\tmtime_epoch\teligibility\n' \
        > "$IR_CONTAINER_CANDIDATE_INDEX"
    printf 'candidate_id\troot_id\tadapter\truntime\tsource_class\tstate\tlog_driver\tgeneration\tgeneration_rank\tgroup_key\tsource_path_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_state\tselection_decision\tstatus\tacquisition_status\trepresentation\tartifact_refs\tgap_reason\tdeep_lookback_days\n' \
        > "$IR_CONTAINER_SOURCE_INDEX"
    printf 'adapter\truntime\tcapability\tstatus\tartifact_refs\tgap_reason\n' \
        > "$IR_CONTAINER_ADAPTER_INDEX"
    : > "$IR_CONTAINER_PATH_SEEN"
    : > "$IR_CONTAINER_IDENTITY_SEEN"
    : > "$IR_CONTAINER_ROOT_SEEN"
    : > "$IR_CONTAINER_ROOT_MAP"
    : > "$IR_CONTAINER_CANDIDATE_QUEUE"

    IR_CONTAINER_LOG_ROOT_COUNT=0
    IR_CONTAINER_LOG_INDEX=0
    IR_CONTAINER_LOG_ELIGIBLE=0
    IR_CONTAINER_LOG_SELECTED=0
    IR_CONTAINER_LOG_CAPTURED=0
    IR_CONTAINER_LOG_FAILED=0
    IR_CONTAINER_LOG_BOUNDED_TIME=0
    IR_CONTAINER_LOG_BOUNDED_BYTES=0
    IR_CONTAINER_LOG_BOUNDED_COUNT=0
    IR_CONTAINER_LOG_IDENTITY_WEAK=0
    IR_CONTAINER_LOG_IDENTITY_CHANGED=0
    IR_CONTAINER_LOG_OMITTED=0
    IR_CONTAINER_LOG_OMITTED_WINDOW=0
    IR_CONTAINER_LOG_OMITTED_DISCOVERY=0
    IR_CONTAINER_LOG_DUPLICATE_ALIASES=0
    IR_CONTAINER_LOG_BYTES_USED=0
    IR_CONTAINER_LOG_DISCOVERY_BOUNDED=0
    IR_CONTAINER_LOG_INVENTORY_EXHAUSTED=0
    IR_CONTAINER_LOG_DISCOVERY_TIME=0
    IR_CONTAINER_LOG_DISCOVERY_BYTES=0
    IR_CONTAINER_ADAPTER_DECLARED_GAPS=0
    IR_CONTAINER_LOG_COVERAGE_STATUS=UNKNOWN
    IR_CONTAINER_LOG_COVERAGE_GAP=NOT_FINALIZED
    IR_CONTAINER_LOG_SOURCE_LIMIT=$(ir_container_log_source_limit)
    IR_CONTAINER_LOG_INVENTORY_LIMIT=$(ir_container_log_inventory_limit)
    IR_CONTAINER_LOG_TOTAL_LIMIT=$(ir_container_log_total_limit)
    IR_CONTAINER_LOG_SOURCE_TIMEOUT=$(ir_logs_source_timeout)

    _ir_cei_now=''
    if [ -r "$IR_ROOT/04_operator_context/reference_epoch.raw" ]; then
        IFS= read -r _ir_cei_now < "$IR_ROOT/04_operator_context/reference_epoch.raw" || _ir_cei_now=''
    fi
    ir_is_uint "$_ir_cei_now" || _ir_cei_now=$(ir_now_epoch)
    ir_is_uint "$_ir_cei_now" || _ir_cei_now=0
    IR_CONTAINER_LOG_DEEP_CUTOFF=$((_ir_cei_now - (DEEP_LOOKBACK_DAYS * 86400)))
    [ "$IR_CONTAINER_LOG_DEEP_CUTOFF" -ge 0 ] || IR_CONTAINER_LOG_DEEP_CUTOFF=0
}

ir_container_evidence_add_root() {
    _ir_car_adapter=$1
    _ir_car_runtime=$2
    _ir_car_kind=$3
    _ir_car_path=$4
    IR_CONTAINER_LAST_ROOT_ID=''
    [ -d "$_ir_car_path" ] || return 0
    if ! ir_container_safe_absolute_path "$_ir_car_path"; then
        ir_container_evidence_note_adapter "$_ir_car_adapter" "$_ir_car_runtime" \
            "ROOT_$_ir_car_kind" PARTIAL NONE INVALID_ROOT_PATH 1
        return 1
    fi
    _ir_car_hex=$(ir_path_hex "$_ir_car_path" 2>/dev/null) || _ir_car_hex=UNAVAILABLE
    if [ "$_ir_car_hex" != UNAVAILABLE ] && \
       ir_container_value_seen "$_ir_car_hex" "$IR_CONTAINER_ROOT_SEEN"; then
        return 0
    fi
    [ "$_ir_car_hex" = UNAVAILABLE ] || printf '%s\n' "$_ir_car_hex" >> "$IR_CONTAINER_ROOT_SEEN"
    IR_CONTAINER_LOG_ROOT_COUNT=$((IR_CONTAINER_LOG_ROOT_COUNT + 1))
    IR_CONTAINER_LAST_ROOT_ID="container_root_${IR_CONTAINER_LOG_ROOT_COUNT}"
    _ir_car_locator="$IR_ROOT/01_raw/containers/${IR_CONTAINER_LAST_ROOT_ID}.source_path.raw"
    printf '%s' "$_ir_car_path" > "$_ir_car_locator"
    ir_record_output "${_ir_car_locator#"$IR_ROOT"/}"
    _ir_car_identity=$(ir_stat_identity "$_ir_car_path" 2>/dev/null) || _ir_car_identity=UNAVAILABLE
    if [ ! -r "$_ir_car_path" ] || [ ! -x "$_ir_car_path" ]; then
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\tDENIED\tROOT_NOT_READABLE\n' \
            "$IR_CONTAINER_LAST_ROOT_ID" "$_ir_car_adapter" "$_ir_car_runtime" \
            "$_ir_car_kind" "$_ir_car_hex" "${_ir_car_locator#"$IR_ROOT"/}" \
            "$_ir_car_identity" >> "$IR_CONTAINER_ROOT_INDEX"
        IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1))
        ir_container_evidence_note_adapter "$_ir_car_adapter" "$_ir_car_runtime" \
            "ROOT_$_ir_car_kind" PARTIAL "${_ir_car_locator#"$IR_ROOT"/}" ROOT_NOT_READABLE 1
        IR_CONTAINER_LAST_ROOT_ID=''
        return 0
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\tPRESENT\tNONE\n' \
        "$IR_CONTAINER_LAST_ROOT_ID" "$_ir_car_adapter" "$_ir_car_runtime" \
        "$_ir_car_kind" "$_ir_car_hex" "${_ir_car_locator#"$IR_ROOT"/}" \
        "$_ir_car_identity" >> "$IR_CONTAINER_ROOT_INDEX"
    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$IR_CONTAINER_LAST_ROOT_ID" "$_ir_car_adapter" "$_ir_car_runtime" \
        "$_ir_car_kind" "$_ir_car_path" >> "$IR_CONTAINER_ROOT_MAP"
    return 0
}

ir_container_evidence_record_unselected() {
    _ir_cru_candidate=$1
    _ir_cru_root=$2
    _ir_cru_adapter=$3
    _ir_cru_runtime=$4
    _ir_cru_class=$5
    _ir_cru_state=$6
    _ir_cru_driver=$7
    _ir_cru_generation=$8
    _ir_cru_rank=$9
    shift 9
    _ir_cru_group=$1
    _ir_cru_hex=$2
    _ir_cru_locator=$3
    _ir_cru_identity=$4
    _ir_cru_decision=$5
    _ir_cru_status=$6
    _ir_cru_gap=$7
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\tNOT_CAPTURED\tNOT_EVALUATED\t%s\t%s\tNOT_RUN\tINVENTORY_ONLY\tNONE\t%s\t%s\n' \
        "$_ir_cru_candidate" "$_ir_cru_root" "$_ir_cru_adapter" "$_ir_cru_runtime" \
        "$_ir_cru_class" "$_ir_cru_state" "$_ir_cru_driver" "$_ir_cru_generation" \
        "$_ir_cru_rank" "$_ir_cru_group" "$_ir_cru_hex" "$_ir_cru_locator" \
        "$_ir_cru_identity" "$_ir_cru_decision" "$_ir_cru_status" "$_ir_cru_gap" \
        "$DEEP_LOOKBACK_DAYS" >> "$IR_CONTAINER_SOURCE_INDEX"
}

ir_container_evidence_register_file() {
    _ir_crf_adapter=$1
    _ir_crf_runtime=$2
    _ir_crf_root=$3
    _ir_crf_class=$4
    _ir_crf_group_ref=$5
    _ir_crf_state=$6
    _ir_crf_driver=$7
    _ir_crf_generation=$8
    _ir_crf_rank=$9
    shift 9
    _ir_crf_path=$1
    [ -e "$_ir_crf_path" ] || [ -L "$_ir_crf_path" ] || return 0

    if [ "$IR_CONTAINER_LOG_INDEX" -ge "$IR_CONTAINER_LOG_INVENTORY_LIMIT" ]; then
        IR_CONTAINER_LOG_DISCOVERY_BOUNDED=1
        IR_CONTAINER_LOG_INVENTORY_EXHAUSTED=1
        IR_CONTAINER_LOG_OMITTED_DISCOVERY=$((IR_CONTAINER_LOG_OMITTED_DISCOVERY + 1))
        return 0
    fi
    _ir_crf_hex=$(ir_path_hex "$_ir_crf_path" 2>/dev/null) || _ir_crf_hex=UNAVAILABLE
    if [ "$_ir_crf_hex" != UNAVAILABLE ] && \
       ir_container_value_seen "$_ir_crf_hex" "$IR_CONTAINER_PATH_SEEN"; then
        return 0
    fi
    [ "$_ir_crf_hex" = UNAVAILABLE ] || printf '%s\n' "$_ir_crf_hex" >> "$IR_CONTAINER_PATH_SEEN"

    IR_CONTAINER_LOG_INDEX=$((IR_CONTAINER_LOG_INDEX + 1))
    _ir_crf_id="container_log_${IR_CONTAINER_LOG_INDEX}"
    _ir_crf_locator="$IR_ROOT/01_raw/containers/${_ir_crf_id}.source_path.raw"
    printf '%s' "$_ir_crf_path" > "$_ir_crf_locator"
    ir_record_output "${_ir_crf_locator#"$IR_ROOT"/}"
    _ir_crf_identity=$(ir_stat_identity "$_ir_crf_path" 2>/dev/null) || _ir_crf_identity=UNAVAILABLE
    _ir_crf_mtime=''
    if [ "$_ir_crf_identity" != UNAVAILABLE ] && ir_identity_decode "$_ir_crf_identity"; then
        _ir_crf_mtime=$IR_IDENTITY_MTIME
    fi
    _ir_crf_group=$(ir_container_group_key "$_ir_crf_group_ref")
    ir_is_uint "$_ir_crf_rank" || _ir_crf_rank=999999
    _ir_crf_eligibility=ELIGIBLE

    if ! ir_container_safe_absolute_path "$_ir_crf_path"; then
        _ir_crf_eligibility=NOT_ELIGIBLE_UNSAFE_PATH
    elif [ "$_ir_crf_identity" != UNAVAILABLE ] && \
         ir_container_value_seen "$_ir_crf_identity" "$IR_CONTAINER_IDENTITY_SEEN"; then
        _ir_crf_eligibility=NOT_ELIGIBLE_DUPLICATE_IDENTITY
    elif [ "$_ir_crf_generation" = ROTATED ] && ir_is_uint "$_ir_crf_mtime" && \
         [ "$_ir_crf_mtime" -lt "$IR_CONTAINER_LOG_DEEP_CUTOFF" ]; then
        _ir_crf_eligibility=NOT_ELIGIBLE_OUTSIDE_DEEP_WINDOW
    fi
    if [ "$_ir_crf_identity" != UNAVAILABLE ] && \
       [ "$_ir_crf_eligibility" != NOT_ELIGIBLE_DUPLICATE_IDENTITY ]; then
        printf '%s\n' "$_ir_crf_identity" >> "$IR_CONTAINER_IDENTITY_SEEN"
    fi

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
        "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
        "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
        "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" "${_ir_crf_mtime:-UNKNOWN}" \
        "$_ir_crf_eligibility" >> "$IR_CONTAINER_CANDIDATE_INDEX"

    case $_ir_crf_eligibility in
        NOT_ELIGIBLE_DUPLICATE_IDENTITY)
            IR_CONTAINER_LOG_DUPLICATE_ALIASES=$((IR_CONTAINER_LOG_DUPLICATE_ALIASES + 1))
            ir_container_evidence_record_unselected \
                "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
                "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
                "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
                "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" \
                NOT_SELECTED_DUPLICATE_IDENTITY EMPTY_VALIDATED DUPLICATE_PHYSICAL_SOURCE
            return 0
            ;;
        NOT_ELIGIBLE_OUTSIDE_DEEP_WINDOW)
            IR_CONTAINER_LOG_OMITTED_WINDOW=$((IR_CONTAINER_LOG_OMITTED_WINDOW + 1))
            ir_container_evidence_record_unselected \
                "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
                "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
                "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
                "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" \
                NOT_SELECTED_OUTSIDE_DEEP_WINDOW EMPTY_VALIDATED OUTSIDE_DEEP_WINDOW
            return 0
            ;;
        NOT_ELIGIBLE_*)
            IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1))
            ir_container_evidence_record_unselected \
                "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
                "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
                "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
                "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" \
                NOT_SELECTED_UNSAFE_PATH PARTIAL UNSAFE_SOURCE_PATH
            return 0
            ;;
    esac

    IR_CONTAINER_LOG_ELIGIBLE=$((IR_CONTAINER_LOG_ELIGIBLE + 1))
    case $_ir_crf_generation:$_ir_crf_state in
        CURRENT:FAILED|CURRENT:RESTARTED) _ir_crf_tier=0 ;;
        CURRENT:*) _ir_crf_tier=10 ;;
        ROTATED:*)
            if ir_is_uint "$_ir_crf_mtime"; then _ir_crf_tier=20; else _ir_crf_tier=30; fi
            ;;
        *) _ir_crf_tier=40 ;;
    esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_crf_tier" "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_id" \
        "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" "$_ir_crf_class" \
        "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" "$_ir_crf_hex" \
        "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_path" \
        >> "$IR_CONTAINER_CANDIDATE_QUEUE"
}

ir_container_evidence_schedule() {
    if command -v sort >/dev/null 2>&1; then
        if ! LC_ALL=C sort -t "$IR_TAB" -k1,1n -k2,2n -k3,3 \
            "$IR_CONTAINER_CANDIDATE_QUEUE" > "$IR_CONTAINER_SORTED_QUEUE" 2>/dev/null; then
            cp "$IR_CONTAINER_CANDIDATE_QUEUE" "$IR_CONTAINER_SORTED_QUEUE"
            ir_container_evidence_note_adapter ENGINE GENERIC FAIR_SCHEDULER \
                PARTIAL NONE SORT_FAILED_STABLE_INSERTION_ORDER 1
        fi
    else
        cp "$IR_CONTAINER_CANDIDATE_QUEUE" "$IR_CONTAINER_SORTED_QUEUE"
        ir_container_evidence_note_adapter ENGINE GENERIC FAIR_SCHEDULER PARTIAL NONE SORT_UNAVAILABLE 1
    fi

    while IFS="$IR_TAB" read -r _ir_ces_tier _ir_ces_rank _ir_ces_group \
        _ir_ces_id _ir_ces_root _ir_ces_adapter _ir_ces_runtime _ir_ces_class \
        _ir_ces_state _ir_ces_driver _ir_ces_generation _ir_ces_hex \
        _ir_ces_locator _ir_ces_path
    do
        [ -n "$_ir_ces_id" ] || continue
        _ir_ces_identity=$(ir_stat_identity "$_ir_ces_path" 2>/dev/null) || _ir_ces_identity=UNAVAILABLE
        _ir_ces_decision=SELECTED_BY_GENERIC_SCHEDULER
        if [ "$IR_CONTAINER_LOG_SELECTED" -ge "$IR_CONTAINER_LOG_SOURCE_LIMIT" ]; then
            _ir_ces_decision=NOT_SELECTED_SOURCE_COUNT_LIMIT
        elif ir_global_time_exceeded || ir_action_time_exceeded; then
            _ir_ces_decision=NOT_SELECTED_TIME_LIMIT
        else
            _ir_ces_remaining=$((IR_CONTAINER_LOG_TOTAL_LIMIT - IR_CONTAINER_LOG_BYTES_USED))
            if [ "$_ir_ces_remaining" -lt 2 ]; then
                _ir_ces_decision=NOT_SELECTED_ACTION_BYTE_LIMIT
            elif ! ir_remaining_evidence_budget >/dev/null 2>&1 || \
                 [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
                _ir_ces_decision=NOT_SELECTED_RAW_BUDGET
            fi
        fi

        case $_ir_ces_decision in
            NOT_SELECTED_TIME_LIMIT)
                _ir_ces_status=BOUNDED_TIME
                IR_CONTAINER_LOG_BOUNDED_TIME=$((IR_CONTAINER_LOG_BOUNDED_TIME + 1))
                ;;
            NOT_SELECTED_ACTION_BYTE_LIMIT|NOT_SELECTED_RAW_BUDGET)
                _ir_ces_status=BOUNDED_BYTES
                IR_CONTAINER_LOG_BOUNDED_BYTES=$((IR_CONTAINER_LOG_BOUNDED_BYTES + 1))
                ;;
            NOT_SELECTED_SOURCE_COUNT_LIMIT)
                _ir_ces_status=BOUNDED_COUNT
                IR_CONTAINER_LOG_BOUNDED_COUNT=$((IR_CONTAINER_LOG_BOUNDED_COUNT + 1))
                ;;
            *) _ir_ces_status='' ;;
        esac
        if [ -n "$_ir_ces_status" ]; then
            IR_CONTAINER_LOG_OMITTED=$((IR_CONTAINER_LOG_OMITTED + 1))
            ir_container_evidence_record_unselected \
                "$_ir_ces_id" "$_ir_ces_root" "$_ir_ces_adapter" "$_ir_ces_runtime" \
                "$_ir_ces_class" "$_ir_ces_state" "$_ir_ces_driver" "$_ir_ces_generation" \
                "$_ir_ces_rank" "$_ir_ces_group" "$_ir_ces_hex" "$_ir_ces_locator" \
                "$_ir_ces_identity" "$_ir_ces_decision" "$_ir_ces_status" "$_ir_ces_decision"
            continue
        fi

        _ir_ces_remaining=$((IR_CONTAINER_LOG_TOTAL_LIMIT - IR_CONTAINER_LOG_BYTES_USED))
        _ir_ces_limit=$MAX_LOG_FILE_BYTES
        [ "$_ir_ces_limit" -le "$_ir_ces_remaining" ] || _ir_ces_limit=$_ir_ces_remaining
        IR_CONTAINER_LOG_SELECTED=$((IR_CONTAINER_LOG_SELECTED + 1))
        _ir_ces_dest="$IR_ROOT/01_raw/containers/${_ir_ces_id}.raw"
        ir_logs_capture_file "$_ir_ces_path" "$_ir_ces_dest" \
            "$_ir_ces_limit" "$IR_CONTAINER_LOG_SOURCE_TIMEOUT"
        _ir_ces_pre=$IR_LOG_CAPTURE_IDENTITY
        _ir_ces_post=$IR_LOG_CAPTURE_POST_IDENTITY
        _ir_ces_identity_state=$IR_LOG_CAPTURE_IDENTITY_STATE
        _ir_ces_status=$IR_LOG_CAPTURE_STATUS
        _ir_ces_acquisition=$IR_LOG_CAPTURE_ACQUISITION_STATUS
        _ir_ces_rep=$IR_LOG_CAPTURE_REPRESENTATION
        _ir_ces_refs=${IR_LOG_CAPTURE_REFS:-NONE}
        _ir_ces_gap=$IR_LOG_CAPTURE_GAP
        ir_container_add_artifact_bytes "$_ir_ces_refs"
        case $_ir_ces_identity_state in
            WEAKLY_OBSERVED) IR_CONTAINER_LOG_IDENTITY_WEAK=$((IR_CONTAINER_LOG_IDENTITY_WEAK + 1)) ;;
            CHANGED_DURING_READ) IR_CONTAINER_LOG_IDENTITY_CHANGED=$((IR_CONTAINER_LOG_IDENTITY_CHANGED + 1)) ;;
        esac
        case $_ir_ces_status in
            SUCCESS) IR_CONTAINER_LOG_CAPTURED=$((IR_CONTAINER_LOG_CAPTURED + 1)) ;;
            BOUNDED_TIME) IR_CONTAINER_LOG_BOUNDED_TIME=$((IR_CONTAINER_LOG_BOUNDED_TIME + 1)) ;;
            BOUNDED_BYTES) IR_CONTAINER_LOG_BOUNDED_BYTES=$((IR_CONTAINER_LOG_BOUNDED_BYTES + 1)) ;;
            *) IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1)) ;;
        esac
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_ces_id" "$_ir_ces_root" "$_ir_ces_adapter" "$_ir_ces_runtime" \
            "$_ir_ces_class" "$_ir_ces_state" "$_ir_ces_driver" "$_ir_ces_generation" \
            "$_ir_ces_rank" "$_ir_ces_group" "$_ir_ces_hex" "$_ir_ces_locator" \
            "$_ir_ces_pre" "$_ir_ces_post" "$_ir_ces_identity_state" "$_ir_ces_decision" \
            "$_ir_ces_status" "$_ir_ces_acquisition" "$_ir_ces_rep" "${_ir_ces_refs:-NONE}" \
            "$_ir_ces_gap" "$DEEP_LOOKBACK_DAYS" >> "$IR_CONTAINER_SOURCE_INDEX"
    done < "$IR_CONTAINER_SORTED_QUEUE"
}

ir_container_evidence_finalize() {
    _ir_cef_coverage=COMPLETE
    _ir_cef_gap=NONE
    if [ "$IR_CONTAINER_LOG_FAILED" -gt 0 ] || [ "$IR_CONTAINER_LOG_IDENTITY_CHANGED" -gt 0 ]; then
        _ir_cef_coverage=PARTIAL
        _ir_cef_gap=SOURCE_OR_ROOT_DEGRADED
    elif [ "$IR_CONTAINER_LOG_DISCOVERY_TIME" -gt 0 ] || \
         [ "$IR_CONTAINER_LOG_BOUNDED_TIME" -gt 0 ]; then
        _ir_cef_coverage=BOUNDED_TIME
        _ir_cef_gap=DISCOVERY_OR_SOURCE_TIME_LIMIT
    elif [ "$IR_CONTAINER_LOG_DISCOVERY_BYTES" -gt 0 ] || \
         [ "$IR_CONTAINER_LOG_BOUNDED_BYTES" -gt 0 ]; then
        _ir_cef_coverage=BOUNDED_BYTES
        _ir_cef_gap=DISCOVERY_OR_SOURCE_BYTE_LIMIT
    elif [ "$IR_CONTAINER_LOG_DISCOVERY_BOUNDED" -gt 0 ] || \
         [ "$IR_CONTAINER_LOG_BOUNDED_COUNT" -gt 0 ]; then
        _ir_cef_coverage=BOUNDED_COUNT
        _ir_cef_gap=SOURCE_OR_INVENTORY_COUNT_LIMIT
    elif [ "$IR_CONTAINER_ADAPTER_DECLARED_GAPS" -gt 0 ]; then
        _ir_cef_coverage=COMPLETE_WITH_DECLARED_GAPS
        _ir_cef_gap=ADAPTER_CAPABILITY_GAPS
    elif [ "$IR_CONTAINER_LOG_ROOT_COUNT" -eq 0 ]; then
        _ir_cef_coverage=EMPTY_VALIDATED
        _ir_cef_gap=NO_LOCAL_CONTAINER_LOG_ROOT
    fi
    IR_CONTAINER_LOG_COVERAGE_STATUS=$_ir_cef_coverage
    IR_CONTAINER_LOG_COVERAGE_GAP=$_ir_cef_gap
    {
        printf 'field\tvalue\n'
        printf 'coverage_status\t%s\n' "$_ir_cef_coverage"
        printf 'gap_reason\t%s\n' "$_ir_cef_gap"
        printf 'roots\t%s\n' "$IR_CONTAINER_LOG_ROOT_COUNT"
        printf 'inventoried_sources\t%s\n' "$IR_CONTAINER_LOG_INDEX"
        printf 'eligible_sources\t%s\n' "$IR_CONTAINER_LOG_ELIGIBLE"
        printf 'selected_sources\t%s\n' "$IR_CONTAINER_LOG_SELECTED"
        printf 'captured_sources\t%s\n' "$IR_CONTAINER_LOG_CAPTURED"
        printf 'failed_sources\t%s\n' "$IR_CONTAINER_LOG_FAILED"
        printf 'omitted_sources\t%s\n' "$IR_CONTAINER_LOG_OMITTED"
        printf 'outside_window_sources\t%s\n' "$IR_CONTAINER_LOG_OMITTED_WINDOW"
        printf 'discovery_omitted_sources\t%s\n' "$IR_CONTAINER_LOG_OMITTED_DISCOVERY"
        printf 'duplicate_aliases\t%s\n' "$IR_CONTAINER_LOG_DUPLICATE_ALIASES"
        printf 'adapter_declared_gaps\t%s\n' "$IR_CONTAINER_ADAPTER_DECLARED_GAPS"
        printf 'payload_bytes_used\t%s\n' "$IR_CONTAINER_LOG_BYTES_USED"
        printf 'bytes_used\t%s\n' "$IR_CONTAINER_LOG_BYTES_USED"
        printf 'source_limit\t%s\n' "$IR_CONTAINER_LOG_SOURCE_LIMIT"
        printf 'inventory_limit\t%s\n' "$IR_CONTAINER_LOG_INVENTORY_LIMIT"
        printf 'byte_limit\t%s\n' "$IR_CONTAINER_LOG_TOTAL_LIMIT"
        printf 'scheduler\tGENERATION_THEN_STABLE_GROUP_HASH\n'
        printf 'name_or_content_priority\tDISABLED\n'
    } > "$IR_CONTAINER_COVERAGE_INDEX"
    ir_record_output 01_raw/containers/log_root_index.tsv
    ir_record_output 01_raw/containers/log_candidate_index.tsv
    ir_record_output 01_raw/containers/log_source_index.tsv
    ir_record_output 01_raw/containers/adapter_coverage.tsv
    ir_record_output 01_raw/containers/log_coverage.tsv
}
