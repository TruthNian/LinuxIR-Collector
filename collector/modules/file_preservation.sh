# Evidence-directed filesystem preservation.
#
# This module intentionally performs no threat scoring. Upstream acquisition
# modules append structurally justified, bounded candidates to
# 01_raw/filesystem/file_candidates.tsv. This module applies a deterministic
# priority/fairness policy and reuses the content-addressed sample lifecycle.

ir_register_gap() {
    _ir_rg_domain=$1
    _ir_rg_object=$2
    _ir_rg_reason=$3
    _ir_rg_status=$4
    _ir_rg_ref=${5:-NONE}
    IR_EVIDENCE_GAP_COUNT=$((IR_EVIDENCE_GAP_COUNT + 1))
    printf 'gap_%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_EVIDENCE_GAP_COUNT" "$_ir_rg_domain" "$_ir_rg_object" \
        "$_ir_rg_reason" "$_ir_rg_status" "$_ir_rg_ref" \
        >> "$IR_ROOT/00_case/evidence_gaps.tsv"
}

ir_requirement_exists() {
    _ir_re_id=$1
    if [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && [ -d "$IR_REQUIREMENT_INDEX_DIR/$_ir_re_id" ]; then
        return 0
    fi
    [ -r "$IR_ROOT/00_case/preservation_requirements.tsv" ] || return 1
    while IFS="$IR_TAB" read -r _ir_re_req _ir_re_rest
    do
        [ "$_ir_re_req" = "$_ir_re_id" ] && return 0
    done < "$IR_ROOT/00_case/preservation_requirements.tsv"
    return 1
}

ir_register_requirement() {
    _ir_rr_id=$1
    _ir_rr_class=$2
    _ir_rr_owner=$3
    _ir_rr_reason=$4
    _ir_rr_priority=$5
    _ir_rr_level=$6
    _ir_rr_locator=$7
    ir_is_safe_id "$_ir_rr_id" || return 2
    if [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && [ -d "$IR_REQUIREMENT_INDEX_DIR" ]; then
        if ! mkdir "$IR_REQUIREMENT_INDEX_DIR/$_ir_rr_id" 2>/dev/null; then
            return 0
        fi
    elif ir_requirement_exists "$_ir_rr_id"; then
        return 0
    fi
    if ! printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_rr_id" "$_ir_rr_class" "$_ir_rr_owner" "$_ir_rr_reason" \
        "$_ir_rr_priority" "$_ir_rr_level" "$_ir_rr_locator" \
        >> "$IR_ROOT/00_case/preservation_requirements.tsv"; then
        [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && rmdir "$IR_REQUIREMENT_INDEX_DIR/$_ir_rr_id" 2>/dev/null || :
        return 1
    fi
    IR_PRESERVATION_REQUIRED_COUNT=$((IR_PRESERVATION_REQUIRED_COUNT + 1))
}

ir_record_preservation_result() {
    _ir_rpr_req=$1
    _ir_rpr_attempt=$2
    _ir_rpr_outcome=$3
    _ir_rpr_artifact=$4
    _ir_rpr_hash=$5
    _ir_rpr_bytes=$6
    _ir_rpr_identity=$7
    _ir_rpr_gap=$8
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_rpr_req" "$_ir_rpr_attempt" "$_ir_rpr_outcome" "$_ir_rpr_artifact" \
        "$_ir_rpr_hash" "$_ir_rpr_bytes" "$_ir_rpr_identity" "$_ir_rpr_gap" \
        >> "$IR_ROOT/00_case/preservation_results.tsv"
    case $_ir_rpr_outcome in
        COMPLETE|EMPTY_VALIDATED) ;;
        *) ir_register_gap PRESERVATION "$_ir_rpr_attempt" "${_ir_rpr_gap:-PRESERVATION_RESULT_NONCOMPLETE}" \
            "$_ir_rpr_outcome" 00_case/preservation_results.tsv ;;
    esac
}

ir_preserve_regular_file_requirement() {
    _ir_prf_req=$1
    _ir_prf_owner=$2
    _ir_prf_kind=$3
    _ir_prf_path=$4
    _ir_prf_locator_ref=$5
    _ir_prf_attempt=$6
    ir_sample_source "file_${_ir_prf_attempt}" "$_ir_prf_owner" "$_ir_prf_kind" \
        "$_ir_prf_path" "$_ir_prf_locator_ref" "binding_${_ir_prf_attempt}" "$_ir_prf_req" \
        "${FILE_ITEM_TIMEOUT_SEC:-${SAMPLE_ITEM_TIMEOUT_SEC:-0}}"
}

ir_requirement_latest_outcome() {
    _ir_rlo_req=$1
    _ir_rlo_value=''
    while IFS="$IR_TAB" read -r _ir_rlo_row_req _ir_rlo_attempt _ir_rlo_outcome _ir_rlo_rest
    do
        [ "$_ir_rlo_row_req" = "$_ir_rlo_req" ] && _ir_rlo_value=$_ir_rlo_outcome
    done < "$IR_ROOT/00_case/preservation_results.tsv"
    [ -n "$_ir_rlo_value" ] || return 1
    printf '%s\n' "$_ir_rlo_value"
}

ir_build_file_preservation_plan_fallback() {
    _ir_bfpf_input=$1
    _ir_bfpf_output=$2
    printf 'schedule_rank\tcandidate_id\troot_id\towner_id\treason\tpriority\tpath_hex\tlocator_raw_ref\trequested_level\troot_ordinal\n' \
        > "$_ir_bfpf_output"
    _ir_bfpf_rank=0
    IR_FILE_PLAN_MALFORMED_COUNT=0
    while IFS="$IR_TAB" read -r _ir_bfpf_id _ir_bfpf_root _ir_bfpf_owner _ir_bfpf_reason _ir_bfpf_priority _ir_bfpf_hex _ir_bfpf_locator _ir_bfpf_level _ir_bfpf_extra
    do
        [ "$_ir_bfpf_id" = candidate_id ] && continue
        [ -n "$_ir_bfpf_id" ] || continue
        if [ -z "$_ir_bfpf_root" ] || [ -z "$_ir_bfpf_owner" ] || [ -z "$_ir_bfpf_reason" ] || \
           [ -z "$_ir_bfpf_priority" ] || [ -z "$_ir_bfpf_hex" ] || [ -z "$_ir_bfpf_locator" ] || \
           [ -z "$_ir_bfpf_level" ] || [ -n "$_ir_bfpf_extra" ]; then
            IR_FILE_PLAN_MALFORMED_COUNT=$((IR_FILE_PLAN_MALFORMED_COUNT + 1))
            continue
        fi
        _ir_bfpf_rank=$((_ir_bfpf_rank + 1))
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_bfpf_rank" "$_ir_bfpf_id" "$_ir_bfpf_root" "$_ir_bfpf_owner" \
            "$_ir_bfpf_reason" "$_ir_bfpf_priority" "$_ir_bfpf_hex" "$_ir_bfpf_locator" \
            "$_ir_bfpf_level" "$_ir_bfpf_rank" >> "$_ir_bfpf_output"
    done < "$_ir_bfpf_input"
}

ir_build_file_preservation_plan() {
    _ir_bfp_input=$1
    _ir_bfp_output=$2
    _ir_bfp_temp="${_ir_bfp_output}.tmp.$$"
    _ir_bfp_stderr="${_ir_bfp_output}.stderr.raw"
    _ir_bfp_work="$IR_ROOT/99_diagnostics/file_plan_work.$$"
    _ir_bfp_input_count=0
    while IFS="$IR_TAB" read -r _ir_bfp_count_id _ir_bfp_count_rest
    do
        [ "$_ir_bfp_count_id" = candidate_id ] && continue
        [ -n "$_ir_bfp_count_id" ] && _ir_bfp_input_count=$((_ir_bfp_input_count + 1))
    done < "$_ir_bfp_input"
    if command -v awk >/dev/null 2>&1 && command -v sort >/dev/null 2>&1; then
        mkdir -p -- "$_ir_bfp_work" || return 1
        if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" \
            "$_ir_bfp_temp" "$_ir_bfp_stderr" sh -c '
                tab=$1; input=$2; work=$3
                printf "schedule_rank%scandidate_id%sroot_id%sowner_id%sreason%spriority%spath_hex%slocator_raw_ref%srequested_level%sroot_ordinal\\n" \
                    "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab"
                awk -F "$tab" "NR > 1 { if (NF != 8) exit 2; print }" "$input" > "$work/eligible" || exit 1
                sort -t "$tab" -k5,5n -k2,2 -k1,1 "$work/eligible" > "$work/sorted" || exit 1
                awk -F "$tab" -v OFS="$tab" '\''
                    {
                        key = ($6 != "" && $6 != "UNAVAILABLE") ? $6 : $7
                        if (seen[key]++) next
                        ordinal[$5 SUBSEP $2]++
                        print $5, ordinal[$5 SUBSEP $2], $2, $0
                    }
                '\'' "$work/sorted" > "$work/ranked" || exit 1
                sort -t "$tab" -k1,1n -k2,2n -k3,3 -k4,4 "$work/ranked" > "$work/ordered" || exit 1
                awk -F "$tab" -v OFS="$tab" '\''
                    { rank++; print rank, $4, $5, $6, $7, $8, $9, $10, $11, $2 }
                '\'' "$work/ordered" || exit 1
            ' sh "$IR_TAB" "$_ir_bfp_input" "$_ir_bfp_work"; then
            _ir_bfp_rc=0
        else
            _ir_bfp_rc=$?
        fi
        if [ "$_ir_bfp_rc" -eq 0 ] && [ -s "$_ir_bfp_temp" ]; then
            _ir_bfp_output_count=0
            while IFS="$IR_TAB" read -r _ir_bfp_rank _ir_bfp_rest
            do
                [ "$_ir_bfp_rank" = schedule_rank ] && continue
                ir_is_uint "$_ir_bfp_rank" && _ir_bfp_output_count=$((_ir_bfp_output_count + 1))
            done < "$_ir_bfp_temp"
            if [ "$_ir_bfp_input_count" -eq 0 ] || [ "$_ir_bfp_output_count" -gt 0 ]; then
                mv -- "$_ir_bfp_temp" "$_ir_bfp_output" || return 1
                rm -rf -- "$_ir_bfp_work" 2>/dev/null || :
                IR_FILE_PLAN_DEGRADED=0
                IR_FILE_PLAN_MALFORMED_COUNT=0
                return 0
            fi
        fi
    fi
    rm -f -- "$_ir_bfp_temp" 2>/dev/null || :
    rm -rf -- "$_ir_bfp_work" 2>/dev/null || :
    IR_FILE_PLAN_DEGRADED=1
    ir_build_file_preservation_plan_fallback "$_ir_bfp_input" "$_ir_bfp_output"
}
ir_requirement_has_terminal() {
    _ir_rht_id=$1
    [ -r "$IR_ROOT/00_case/preservation_results.tsv" ] || return 1
    while IFS="$IR_TAB" read -r _ir_rht_req _ir_rht_attempt _ir_rht_outcome _ir_rht_rest
    do
        [ "$_ir_rht_req" = "$_ir_rht_id" ] || continue
        case $_ir_rht_outcome in
            COMPLETE|EMPTY_VALIDATED|BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT|INCOMPLETE|DENIED|UNSUPPORTED|CHANGED|INTERFERED) return 0 ;;
        esac
    done < "$IR_ROOT/00_case/preservation_results.tsv"
    return 1
}

ir_reconcile_preservation_requirements() {
    IR_PRESERVATION_REQUIRED_COUNT=0
    IR_PRESERVATION_COMPLETE_COUNT=0
    IR_PRESERVATION_BOUNDED_COUNT=0
    IR_PRESERVATION_INCOMPLETE_COUNT=0
    IR_PRESERVATION_UNTERMINATED_COUNT=0
    while IFS="$IR_TAB" read -r _ir_pr_req _ir_pr_class _ir_pr_owner _ir_pr_reason _ir_pr_priority _ir_pr_level _ir_pr_locator
    do
        [ "$_ir_pr_req" = requirement_id ] && continue
        [ -n "$_ir_pr_req" ] || continue
        IR_PRESERVATION_REQUIRED_COUNT=$((IR_PRESERVATION_REQUIRED_COUNT + 1))
        _ir_pr_complete=0
        _ir_pr_bounded=0
        _ir_pr_incomplete=0
        _ir_pr_terminal=0
        while IFS="$IR_TAB" read -r _ir_res_req _ir_res_attempt _ir_res_outcome _ir_res_artifact _ir_res_hash _ir_res_bytes _ir_res_identity _ir_res_gap
        do
            [ "$_ir_res_req" = "$_ir_pr_req" ] || continue
            _ir_pr_terminal=1
            case $_ir_res_outcome in
                COMPLETE|EMPTY_VALIDATED) _ir_pr_complete=1 ;;
                BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) _ir_pr_bounded=1 ;;
                *) _ir_pr_incomplete=1 ;;
            esac
        done < "$IR_ROOT/00_case/preservation_results.tsv"
        if [ "$_ir_pr_complete" -eq 1 ]; then
            IR_PRESERVATION_COMPLETE_COUNT=$((IR_PRESERVATION_COMPLETE_COUNT + 1))
        elif [ "$_ir_pr_incomplete" -eq 1 ]; then
            IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1))
        elif [ "$_ir_pr_bounded" -eq 1 ]; then
            IR_PRESERVATION_BOUNDED_COUNT=$((IR_PRESERVATION_BOUNDED_COUNT + 1))
        else
            IR_PRESERVATION_UNTERMINATED_COUNT=$((IR_PRESERVATION_UNTERMINATED_COUNT + 1))
            IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1))
            ir_register_gap PRESERVATION "$_ir_pr_req" NO_TERMINAL_RESULT INCOMPLETE "$_ir_pr_locator"
        fi
    done < "$IR_ROOT/00_case/preservation_requirements.tsv"
}

module_evidence_file_preservation() {
    _ir_efp_candidates="$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
    if [ ! -r "$_ir_efp_candidates" ]; then
        ir_set_action_status EMPTY_VALIDATED NO_FILE_CANDIDATE_LEDGER
        return 0
    fi
    _ir_efp_plan="$IR_ROOT/01_raw/filesystem/file_preservation_schedule.tsv"
    ir_build_file_preservation_plan "$_ir_efp_candidates" "$_ir_efp_plan" || {
        ir_set_action_status ERROR FILE_PRESERVATION_PLAN_FAILED
        return 1
    }
    _ir_efp_malformed=${IR_FILE_PLAN_MALFORMED_COUNT:-0}
    if [ "$_ir_efp_malformed" -gt 0 ]; then
        ir_register_gap FILE_PLAN file_candidates MALFORMED_CANDIDATE_ROWS PARTIAL \
            01_raw/filesystem/file_candidates.tsv
    fi
    _ir_efp_seen=0
    _ir_efp_attempted=0
    _ir_efp_complete=0
    _ir_efp_bounded_time=0
    _ir_efp_bounded_count=0
    _ir_efp_bounded_bytes=0
    _ir_efp_failed=0
    _ir_efp_root_state_dir="$IR_ROOT/99_diagnostics/file_preservation_roots"
    mkdir -p -- "$_ir_efp_root_state_dir"
    _ir_efp_outcome_index="$IR_ROOT/01_raw/filesystem/file_candidate_outcomes.tsv"
    printf 'candidate_id\troot_id\tselection_outcome\tstatus\trequirement_id\tlocator_raw_ref\tgap_reason\n' \
        > "$_ir_efp_outcome_index"
    while IFS="$IR_TAB" read -r _ir_fc_rank _ir_fc_id _ir_fc_root _ir_fc_owner _ir_fc_reason _ir_fc_priority _ir_fc_path_hex _ir_fc_locator_ref _ir_fc_requested _ir_fc_root_ordinal
    do
        [ "$_ir_fc_rank" = schedule_rank ] && continue
        [ -n "$_ir_fc_id" ] || continue
        _ir_efp_seen=$((_ir_efp_seen + 1))
        _ir_req="req_file_${_ir_fc_id}"
        _ir_attempt="file_${_ir_fc_id}"
        ir_register_requirement "$_ir_req" FILE "$_ir_fc_owner" "$_ir_fc_reason" \
            "$_ir_fc_priority" "${_ir_fc_requested:-FULL}" "$_ir_fc_locator_ref"

        _ir_efp_root_state="$_ir_efp_root_state_dir/${_ir_fc_root}.state.raw"
        _ir_efp_root_attempted=0
        if [ -r "$_ir_efp_root_state" ]; then
            IFS=' ' read -r _ir_efp_root_attempted < "$_ir_efp_root_state" || _ir_efp_root_attempted=0
        fi
        case $_ir_efp_root_attempted in ''|*[!0-9]*) _ir_efp_root_attempted=0 ;; esac

        _ir_efp_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_efp_remaining=0
        if [ "$_ir_efp_remaining" -le 2 ]; then
            _ir_efp_bounded_time=$((_ir_efp_bounded_time + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" BOUNDED_TIME NONE NONE 0 NOT_STARTED ACTION_DEADLINE
            printf '%s\t%s\tOMITTED_DEADLINE\tBOUNDED_TIME\t%s\t%s\tACTION_DEADLINE\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi
        if [ "$_ir_efp_root_attempted" -ge "$MAX_FILE_PRESERVES_PER_ROOT" ]; then
            _ir_efp_bounded_count=$((_ir_efp_bounded_count + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" BOUNDED_COUNT NONE NONE 0 NOT_STARTED FAIR_QUOTA
            printf '%s\t%s\tOMITTED_FAIR_QUOTA\tBOUNDED_COUNT\t%s\t%s\tFAIR_QUOTA\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi
        if [ ! -r "$IR_ROOT/$_ir_fc_locator_ref" ]; then
            _ir_efp_failed=$((_ir_efp_failed + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" INCOMPLETE NONE NONE 0 UNKNOWN LOCATOR_UNREADABLE
            printf '%s\t%s\tOMITTED_LOCATOR_UNREADABLE\tPARTIAL\t%s\t%s\tLOCATOR_UNREADABLE\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi
        _ir_fc_path=$(cat "$IR_ROOT/$_ir_fc_locator_ref" 2>/dev/null && printf '.'); _ir_fc_locator_rc=$?
        _ir_fc_path=${_ir_fc_path%.}
        if [ "$_ir_fc_locator_rc" -ne 0 ]; then
            _ir_efp_failed=$((_ir_efp_failed + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" INCOMPLETE NONE NONE 0 UNKNOWN LOCATOR_READ_FAILED
            printf '%s\t%s\tOMITTED_LOCATOR_READ_FAILED\tPARTIAL\t%s\t%s\tLOCATOR_READ_FAILED\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi

        _ir_efp_attempted=$((_ir_efp_attempted + 1))
        _ir_efp_root_attempted=$((_ir_efp_root_attempted + 1))
        printf '%s\n' "$_ir_efp_root_attempted" > "$_ir_efp_root_state"
        _ir_efp_rc=0
        ir_preserve_regular_file_requirement "$_ir_req" "$_ir_fc_owner" FILESYSTEM_CANDIDATE \
            "$_ir_fc_path" "$_ir_fc_locator_ref" "$_ir_fc_id" || _ir_efp_rc=$?
        _ir_efp_terminal=$(ir_requirement_latest_outcome "$_ir_req" 2>/dev/null) || _ir_efp_terminal=INCOMPLETE
        case $_ir_efp_terminal in
            COMPLETE|EMPTY_VALIDATED)
                _ir_efp_complete=$((_ir_efp_complete + 1)); _ir_efp_status=SUCCESS; _ir_efp_gap=NONE ;;
            BOUNDED_TIME)
                _ir_efp_bounded_time=$((_ir_efp_bounded_time + 1)); _ir_efp_status=BOUNDED_TIME; _ir_efp_gap=ITEM_DEADLINE ;;
            BOUNDED_COUNT)
                _ir_efp_bounded_count=$((_ir_efp_bounded_count + 1)); _ir_efp_status=BOUNDED_COUNT; _ir_efp_gap=ITEM_COUNT_LIMIT ;;
            BOUNDED_BYTES)
                _ir_efp_bounded_bytes=$((_ir_efp_bounded_bytes + 1)); _ir_efp_status=BOUNDED_BYTES; _ir_efp_gap=ITEM_BYTE_LIMIT ;;
            *)
                _ir_efp_failed=$((_ir_efp_failed + 1)); _ir_efp_status=PARTIAL; _ir_efp_gap=PRESERVATION_ATTEMPT_FAILED ;;
        esac
        printf '%s\t%s\tPRESERVATION_ATTEMPTED\t%s\t%s\t%s\t%s\n' \
            "$_ir_fc_id" "$_ir_fc_root" "$_ir_efp_status" "$_ir_req" "$_ir_fc_locator_ref" \
            "$_ir_efp_gap" >> "$_ir_efp_outcome_index"
    done < "$_ir_efp_plan"
    ir_record_output 00_case/preservation_requirements.tsv
    ir_record_output 00_case/preservation_results.tsv
    ir_record_output 00_case/evidence_gaps.tsv
    ir_record_output 01_raw/filesystem/file_preservation_schedule.tsv
    ir_record_output 01_raw/filesystem/file_candidate_outcomes.tsv
    [ ! -s "${_ir_efp_plan}.stderr.raw" ] || ir_record_output 01_raw/filesystem/file_preservation_schedule.tsv.stderr.raw
    if [ "$_ir_efp_malformed" -gt 0 ]; then
        ir_set_action_status PARTIAL FILE_CANDIDATE_LEDGER_MALFORMED
    elif [ "$_ir_efp_failed" -gt 0 ]; then
        ir_set_action_status PARTIAL FILE_PRESERVATION_FAILURES
    elif [ "$_ir_efp_bounded_time" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME FILE_PRESERVATION_DEADLINE
    elif [ "$_ir_efp_bounded_bytes" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES FILE_PRESERVATION_BYTE_LIMIT
    elif [ "$_ir_efp_bounded_count" -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT FILE_PRESERVATION_QUOTA
    elif [ "$_ir_efp_seen" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_SELECTED_FILE_CANDIDATE
    elif [ "${IR_FILE_PLAN_DEGRADED:-0}" -eq 1 ]; then
        ir_set_action_status PARTIAL FILE_PRESERVATION_PLAN_DEGRADED
    else
        ir_set_action_status SUCCESS FILE_PRESERVATION_COMPLETE
    fi
    printf 'candidates=%s attempted=%s complete=%s bounded_time=%s bounded_count=%s bounded_bytes=%s failures=%s plan_degraded=%s malformed=%s\n' \
        "$_ir_efp_seen" "$_ir_efp_attempted" "$_ir_efp_complete" "$_ir_efp_bounded_time" \
        "$_ir_efp_bounded_count" "$_ir_efp_bounded_bytes" "$_ir_efp_failed" "${IR_FILE_PLAN_DEGRADED:-0}" \
        "$_ir_efp_malformed"
    [ "$_ir_efp_failed" -eq 0 ] && [ "$_ir_efp_malformed" -eq 0 ]
}
