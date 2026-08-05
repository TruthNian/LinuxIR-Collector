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
    ir_requirement_exists "$_ir_rr_id" && return 0
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_rr_id" "$_ir_rr_class" "$_ir_rr_owner" "$_ir_rr_reason" \
        "$_ir_rr_priority" "$_ir_rr_level" "$_ir_rr_locator" \
        >> "$IR_ROOT/00_case/preservation_requirements.tsv"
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
}

ir_preserve_regular_file_requirement() {
    _ir_prf_req=$1
    _ir_prf_owner=$2
    _ir_prf_kind=$3
    _ir_prf_path=$4
    _ir_prf_locator_ref=$5
    _ir_prf_attempt=$6
    ir_sample_source "file_${_ir_prf_attempt}" "$_ir_prf_owner" "$_ir_prf_kind" \
        "$_ir_prf_path" "$_ir_prf_locator_ref" "binding_${_ir_prf_attempt}" "$_ir_prf_req"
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
    _ir_efp_seen=0
    _ir_efp_selected=0
    _ir_efp_bounded=0
    _ir_efp_failed=0
    _ir_efp_root_state_dir="$IR_ROOT/99_diagnostics/file_preservation_roots"
    mkdir -p -- "$_ir_efp_root_state_dir"
    _ir_efp_outcome_index="$IR_ROOT/01_raw/filesystem/file_candidate_outcomes.tsv"
    printf 'candidate_id\troot_id\tselection_outcome\tstatus\trequirement_id\tlocator_raw_ref\tgap_reason\n' \
        > "$_ir_efp_outcome_index"
    while IFS="$IR_TAB" read -r _ir_fc_id _ir_fc_root _ir_fc_owner _ir_fc_reason _ir_fc_priority _ir_fc_path_hex _ir_fc_locator_ref _ir_fc_requested
    do
        [ "$_ir_fc_id" = candidate_id ] && continue
        [ -n "$_ir_fc_id" ] || continue
        _ir_efp_seen=$((_ir_efp_seen + 1))
        if ir_action_time_exceeded || ir_global_time_exceeded; then
            _ir_efp_bounded=$((_ir_efp_bounded + 1))
            printf '%s\t%s\tOMITTED_DEADLINE\tBOUNDED_TIME\tNONE\t%s\tDEADLINE\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            ir_register_gap FILESYSTEM "$_ir_fc_id" DEADLINE BOUNDED_TIME "$_ir_fc_locator_ref"
            continue
        fi
        _ir_efp_root_state="$_ir_efp_root_state_dir/${_ir_fc_root}.state.raw"
        _ir_efp_root_selected=0
        _ir_efp_root_omitted=0
        if [ -r "$_ir_efp_root_state" ]; then
            IFS=' ' read -r _ir_efp_root_selected _ir_efp_root_omitted < "$_ir_efp_root_state" || :
        fi
        case $_ir_efp_root_selected in ''|*[!0-9]*) _ir_efp_root_selected=0 ;; esac
        case $_ir_efp_root_omitted in ''|*[!0-9]*) _ir_efp_root_omitted=0 ;; esac
        if [ "$_ir_efp_root_selected" -ge "$MAX_FILE_PRESERVES_PER_ROOT" ]; then
            _ir_efp_bounded=$((_ir_efp_bounded + 1))
            _ir_efp_root_omitted=$((_ir_efp_root_omitted + 1))
            printf '%s %s\n' "$_ir_efp_root_selected" "$_ir_efp_root_omitted" > "$_ir_efp_root_state"
            printf '%s\t%s\tOMITTED_FAIR_QUOTA\tBOUNDED_COUNT\tNONE\t%s\tFAIR_QUOTA\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            ir_register_gap FILESYSTEM "$_ir_fc_id" FAIR_QUOTA BOUNDED_COUNT "$_ir_fc_locator_ref"
            continue
        fi
        if [ ! -r "$IR_ROOT/$_ir_fc_locator_ref" ]; then
            _ir_efp_failed=$((_ir_efp_failed + 1))
            _ir_efp_root_omitted=$((_ir_efp_root_omitted + 1))
            printf '%s %s\n' "$_ir_efp_root_selected" "$_ir_efp_root_omitted" > "$_ir_efp_root_state"
            printf '%s\t%s\tOMITTED_LOCATOR_UNREADABLE\tPARTIAL\tNONE\t%s\tLOCATOR_UNREADABLE\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            ir_register_gap FILESYSTEM "$_ir_fc_id" LOCATOR_UNREADABLE PARTIAL "$_ir_fc_locator_ref"
            continue
        fi
        # POSIX command substitution strips trailing newlines.  A sentinel
        # preserves the exact pathname bytes stored in the locator file.
        _ir_fc_path=$(cat "$IR_ROOT/$_ir_fc_locator_ref" 2>/dev/null && printf '.'); _ir_fc_locator_rc=$?
        _ir_fc_path=${_ir_fc_path%.}
        if [ "$_ir_fc_locator_rc" -ne 0 ]; then
            _ir_efp_failed=$((_ir_efp_failed + 1))
            _ir_efp_root_omitted=$((_ir_efp_root_omitted + 1))
            printf '%s %s\n' "$_ir_efp_root_selected" "$_ir_efp_root_omitted" > "$_ir_efp_root_state"
            printf '%s\t%s\tOMITTED_LOCATOR_READ_FAILED\tPARTIAL\tNONE\t%s\tLOCATOR_READ_FAILED\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            ir_register_gap FILESYSTEM "$_ir_fc_id" LOCATOR_READ_FAILED PARTIAL "$_ir_fc_locator_ref"
            continue
        fi
        _ir_req="req_file_${_ir_fc_id}"
        ir_register_requirement "$_ir_req" FILE "$_ir_fc_owner" "$_ir_fc_reason" \
            "$_ir_fc_priority" "${_ir_fc_requested:-FULL}" "$_ir_fc_locator_ref"
        _ir_efp_selected=$((_ir_efp_selected + 1))
        _ir_efp_root_selected=$((_ir_efp_root_selected + 1))
        printf '%s %s\n' "$_ir_efp_root_selected" "$_ir_efp_root_omitted" > "$_ir_efp_root_state"
        ir_preserve_regular_file_requirement "$_ir_req" "$_ir_fc_owner" FILESYSTEM_CANDIDATE \
            "$_ir_fc_path" "$_ir_fc_locator_ref" "$_ir_fc_id" || _ir_efp_rc=$?
        _ir_efp_rc=${_ir_efp_rc:-0}
        case $_ir_efp_rc in
            0)
                _ir_efp_outcome=PRESERVATION_ATTEMPTED
                _ir_efp_status=SUCCESS
                _ir_efp_gap=NONE
                ;;
            75)
                _ir_efp_bounded=$((_ir_efp_bounded + 1))
                _ir_efp_outcome=PRESERVATION_BOUNDED
                _ir_efp_status=BOUNDED_BYTES
                _ir_efp_gap=SAMPLE_RESOURCE_LIMIT
                ;;
            *)
                _ir_efp_failed=$((_ir_efp_failed + 1))
                _ir_efp_outcome=PRESERVATION_FAILED
                _ir_efp_status=PARTIAL
                _ir_efp_gap=PRESERVATION_ATTEMPT_FAILED
                ;;
        esac
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_fc_id" "$_ir_fc_root" "$_ir_efp_outcome" "$_ir_efp_status" \
            "$_ir_req" "$_ir_fc_locator_ref" "$_ir_efp_gap" >> "$_ir_efp_outcome_index"
        _ir_efp_rc=0
    done < "$_ir_efp_candidates"
    ir_record_output 00_case/preservation_requirements.tsv
    ir_record_output 00_case/preservation_results.tsv
    ir_record_output 00_case/evidence_gaps.tsv
    ir_record_output 01_raw/filesystem/file_candidate_outcomes.tsv
    if [ "$_ir_efp_failed" -gt 0 ]; then
        ir_set_action_status PARTIAL FILE_PRESERVATION_FAILURES
    elif [ "$_ir_efp_bounded" -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT FILE_PRESERVATION_QUOTA
    elif [ "$_ir_efp_selected" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_SELECTED_FILE_CANDIDATE
    else
        ir_set_action_status SUCCESS FILE_PRESERVATION_COMPLETE
    fi
    printf 'candidates=%s selected=%s bounded=%s failures=%s\n' \
        "$_ir_efp_seen" "$_ir_efp_selected" "$_ir_efp_bounded" "$_ir_efp_failed"
    [ "$_ir_efp_failed" -eq 0 ]
}
