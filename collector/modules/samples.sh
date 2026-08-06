ir_sample_lifecycle_append() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$1" "$2" "$(ir_now_epoch)" "$(ir_monotonic_ns)" "$3" "$4" "$5" "$6" \
        >> "$IR_ROOT/03_samples/sample_lifecycle.tsv"
}

ir_sample_identity_append() {
    _ir_sia_source=$1
    _ir_sia_pre_provider=$2
    _ir_sia_pre_strength=$3
    _ir_sia_post_provider=$4
    _ir_sia_post_strength=$5
    _ir_sia_state=$6
    _ir_sia_file="$IR_ROOT/03_samples/source_identities.tsv"
    if [ ! -f "$_ir_sia_file" ]; then
        printf 'source_id\tpre_provider\tpre_strength\tpost_provider\tpost_strength\tidentity_state\n' \
            > "$_ir_sia_file" || return 1
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_sia_source" "$_ir_sia_pre_provider" "$_ir_sia_pre_strength" \
        "$_ir_sia_post_provider" "$_ir_sia_post_strength" "$_ir_sia_state" \
        >> "$_ir_sia_file"
}

ir_sample_terminal() {
    _ir_st_source=$1
    _ir_st_process=$2
    _ir_st_kind=$3
    _ir_st_locator_ref=$4
    _ir_st_hash=$5
    _ir_st_bytes=$6
    _ir_st_completeness=$7
    _ir_st_copy_state=$8
    _ir_st_binding=$9
    shift 9
    _ir_st_requirement=$1
    _ir_st_outcome=$2
    _ir_st_artifact=$3
    _ir_st_identity=$4
    _ir_st_gap=$5
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_st_source" "$_ir_st_process" "$_ir_st_kind" "$_ir_st_locator_ref" \
        "$_ir_st_hash" "$_ir_st_bytes" "$_ir_st_completeness" "$_ir_st_copy_state" \
        "$_ir_st_binding" >> "$IR_ROOT/03_samples/sample_sources.tsv"
    ir_record_preservation_result "$_ir_st_requirement" "$_ir_st_source" "$_ir_st_outcome" \
        "$_ir_st_artifact" "$_ir_st_hash" "$_ir_st_bytes" "$_ir_st_identity" "$_ir_st_gap"
}

ir_sample_preserve_staging() {
    _ir_sps_path=$1
    if [ -f "$_ir_sps_path" ]; then
        ir_record_output "${_ir_sps_path#"$IR_ROOT"/}"
        return 0
    fi
    return 1
}

ir_sample_recover_atomic_commit() {
    _ir_src_source=$1
    _ir_src_final=$2
    _ir_src_expected_hash=$3
    _ir_src_expected_bytes=$4
    _ir_src_source_id=$5
    _ir_src_retry="$IR_ROOT/03_samples/staging/${_ir_src_source_id}.recovery.part"
    _ir_src_stderr="${_ir_src_retry}.stderr.raw"
    rm -f -- "$_ir_src_retry" 2>/dev/null || :
    _ir_src_limit=$((_ir_src_expected_bytes + 1048576))
    [ "$_ir_src_limit" -gt 0 ] || _ir_src_limit=1048576
    if ! command -v dd >/dev/null 2>&1; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_DD_UNAVAILABLE
        return 1
    fi
    ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$_ir_src_limit" \
        "$_ir_src_retry" "$_ir_src_stderr" dd if="$_ir_src_source" bs=1048576
    _ir_src_rc=$?
    if [ "$_ir_src_rc" -ne 0 ]; then
        case $_ir_src_rc in
            124) IR_SAMPLE_RECOVERY_GAP=RECOVERY_COPY_TIMEOUT; return 124 ;;
            125) IR_SAMPLE_RECOVERY_GAP=RECOVERY_COPY_OUTPUT_LIMIT; return 125 ;;
            *) IR_SAMPLE_RECOVERY_GAP=RECOVERY_COPY_FAILED; return 1 ;;
        esac
    fi
    _ir_src_bytes=$(ir_file_bytes "$_ir_src_retry" 2>/dev/null) || _ir_src_bytes=0
    if _ir_src_hash=$(ir_hash_file_bounded "$_ir_src_retry" "$ACTION_TIMEOUT_SEC" 2>/dev/null); then
        _ir_src_hash_rc=0
    else
        _ir_src_hash_rc=$?
        _ir_src_hash=''
    fi
    if [ "$_ir_src_hash_rc" -eq 124 ]; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_HASH_TIMEOUT
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 124
    fi
    if [ "$_ir_src_hash_rc" -eq 125 ]; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_HASH_OUTPUT_LIMIT
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 125
    fi
    if [ "$_ir_src_bytes" != "$_ir_src_expected_bytes" ] || [ "$_ir_src_hash" != "$_ir_src_expected_hash" ]; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_CONTENT_MISMATCH
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 1
    fi
    if ! mv -- "$_ir_src_retry" "$_ir_src_final" 2>> "$_ir_src_stderr"; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_ATOMIC_RENAME_FAILED
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 1
    fi
    IR_SAMPLE_RECOVERY_GAP=NONE
    return 0
}

ir_sample_source() {
    _ir_ss_saved_item_deadline=${IR_ITEM_DEADLINE_MONO_SEC:-0}
    _ir_ss_source_id=$1
    _ir_ss_process_id=$2
    _ir_ss_kind=$3
    _ir_ss_locator=$4
    _ir_ss_locator_ref=$5
    _ir_ss_binding_ref=$6
    _ir_ss_requirement=${7:-req_$1}
    _ir_ss_item_cap=${8:-${SAMPLE_ITEM_TIMEOUT_SEC:-0}}
    if ir_is_uint "$_ir_ss_item_cap" && [ "$_ir_ss_item_cap" -gt 0 ]; then
        ir_set_item_deadline "$_ir_ss_item_cap" || :
    else
        IR_ITEM_DEADLINE_MONO_SEC=0
    fi
    if ir_sample_source_inner "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
        "$_ir_ss_locator" "$_ir_ss_locator_ref" "$_ir_ss_binding_ref" "$_ir_ss_requirement"; then
        _ir_ss_wrapper_rc=0
    else
        _ir_ss_wrapper_rc=$?
    fi
    IR_ITEM_DEADLINE_MONO_SEC=$_ir_ss_saved_item_deadline
    return "$_ir_ss_wrapper_rc"
}
ir_sample_source_inner() {
    _ir_ss_source_id=$1
    _ir_ss_process_id=$2
    _ir_ss_kind=$3
    _ir_ss_locator=$4
    _ir_ss_locator_ref=$5
    _ir_ss_binding_ref=$6
    _ir_ss_requirement=${7:-req_sample_$1}
    if ! ir_is_safe_id "$_ir_ss_source_id"; then
        ir_register_gap PRESERVATION INVALID_SAMPLE_SOURCE_ID INVALID_ID INCOMPLETE "$_ir_ss_locator_ref"
        return 2
    fi
    if ! ir_is_safe_id "$_ir_ss_requirement"; then
        ir_register_gap PRESERVATION "$_ir_ss_source_id" INVALID_REQUIREMENT_ID INCOMPLETE "$_ir_ss_locator_ref"
        return 2
    fi
    if ! ir_requirement_exists "$_ir_ss_requirement"; then
        ir_register_requirement "$_ir_ss_requirement" SAMPLE "$_ir_ss_process_id" \
            "$_ir_ss_kind" 10 FULL "$_ir_ss_locator_ref"
        IR_SAMPLE_REQUEST_COUNT=$((IR_SAMPLE_REQUEST_COUNT + 1))
    fi
    # Retained partial and recovery artifacts consume the same finite evidence
    # volume as committed samples. Reconcile from disk before every admission
    # decision so a sequence of failed copies cannot bypass the sample budget.
    ir_refresh_sample_budget_from_artifacts 2>/dev/null || :

    if _ir_ss_pre=$(ir_file_identity_bounded "$_ir_ss_locator" "${SAMPLE_ITEM_TIMEOUT_SEC:-$ACTION_TIMEOUT_SEC}" 2>/dev/null); then
        _ir_ss_pre_rc=0
    else
        _ir_ss_pre_rc=$?
        _ir_ss_pre=''
    fi
    if [ -z "$_ir_ss_pre" ]; then
        case $_ir_ss_pre_rc in
            124) _ir_ss_pre_state=BOUNDED_TIME; _ir_ss_pre_outcome=BOUNDED_TIME; _ir_ss_pre_gap=SOURCE_STAT_TIMEOUT ;;
            125) _ir_ss_pre_state=BOUNDED_BYTES; _ir_ss_pre_outcome=BOUNDED_BYTES; _ir_ss_pre_gap=SOURCE_STAT_OUTPUT_LIMIT ;;
            127) _ir_ss_pre_state=UNSUPPORTED; _ir_ss_pre_outcome=UNSUPPORTED; _ir_ss_pre_gap=IDENTITY_PROVIDER_UNAVAILABLE ;;
            *) _ir_ss_pre_state=DENIED; _ir_ss_pre_outcome=DENIED; _ir_ss_pre_gap=SOURCE_NOT_READABLE ;;
        esac
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_PRECHECK "$_ir_ss_pre_state" "$_ir_ss_locator_ref" NONE 0
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE 0 MISSING "$_ir_ss_pre_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_pre_outcome" NONE NONE "$_ir_ss_pre_gap"
        case $_ir_ss_pre_outcome in
            BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
            *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 13 ;;
        esac
    fi
    if ! ir_identity_decode "$_ir_ss_pre"; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_PRECHECK ERROR "$_ir_ss_locator_ref" NONE 0
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE 0 NONE IDENTITY_PARSE_ERROR "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" INCOMPLETE NONE UNKNOWN SOURCE_IDENTITY_INVALID
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 1
    fi
    _ir_ss_size=$IR_IDENTITY_SIZE
    _ir_ss_pre_provider=$IR_IDENTITY_PROVIDER
    _ir_ss_pre_strength=$IR_IDENTITY_STRENGTH
    if ir_is_uint "$_ir_ss_size"; then
        _ir_ss_size_known=1
        _ir_ss_lifecycle_size=$_ir_ss_size
    else
        _ir_ss_size_known=0
        _ir_ss_lifecycle_size=0
    fi
    ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_PRECHECK PRESENT "$_ir_ss_locator_ref" NONE "$_ir_ss_lifecycle_size"

    _ir_ss_remaining=$(ir_remaining_sample_budget)
    _ir_ss_copy_cap=$MAX_SINGLE_SAMPLE_BYTES
    [ "$_ir_ss_remaining" -lt "$_ir_ss_copy_cap" ] && _ir_ss_copy_cap=$_ir_ss_remaining
    if [ "$_ir_ss_copy_cap" -le 0 ] || \
       { [ "$_ir_ss_size_known" -eq 1 ] && { [ "$_ir_ss_size" -gt "$MAX_SINGLE_SAMPLE_BYTES" ] || [ "$_ir_ss_size" -gt "$_ir_ss_remaining" ]; }; }; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" COPY BOUNDED_BYTES "$_ir_ss_locator_ref" NONE 0
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE 0 NONE BOUNDED_BYTES "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" BOUNDED_BYTES NONE PRECHECKED SAMPLE_OR_GLOBAL_BUDGET
        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
        return 75
    fi

    _ir_ss_stage="$IR_ROOT/03_samples/staging/${_ir_ss_source_id}.part"
    _ir_ss_copy_stderr="${_ir_ss_stage}.stderr.raw"
    rm -f -- "$_ir_ss_stage" 2>/dev/null || :
    _ir_ss_copy_limit=$((_ir_ss_copy_cap + 1))
    [ "$_ir_ss_copy_limit" -gt 0 ] || _ir_ss_copy_limit=1
    if ir_copy_file_bounded "$_ir_ss_locator" "$_ir_ss_stage" "$ACTION_TIMEOUT_SEC" \
        "$_ir_ss_copy_limit" "$_ir_ss_copy_stderr"; then
        _ir_ss_copy_rc=0
    else
        _ir_ss_copy_rc=$?
    fi
    if [ "$_ir_ss_copy_rc" -ne 0 ]; then
        case $_ir_ss_copy_rc in
            124) _ir_ss_copy_state=BOUNDED_TIME; _ir_ss_terminal_outcome=BOUNDED_TIME; _ir_ss_gap=COPY_TIMEOUT ;;
            125) _ir_ss_copy_state=BOUNDED_BYTES; _ir_ss_terminal_outcome=BOUNDED_BYTES; _ir_ss_gap=SOURCE_GREW_OR_LIMIT ;;
            127) _ir_ss_copy_state=UNSUPPORTED; _ir_ss_terminal_outcome=UNSUPPORTED; _ir_ss_gap=COPY_PROVIDER_UNAVAILABLE ;;
            *) _ir_ss_copy_state=COPY_ERROR; _ir_ss_terminal_outcome=INCOMPLETE; _ir_ss_gap=COPY_FAILED ;;
        esac
        _ir_ss_partial_bytes=$(ir_file_bytes "$_ir_ss_stage" 2>/dev/null) || _ir_ss_partial_bytes=0
        if [ "$_ir_ss_partial_bytes" -gt "$_ir_ss_copy_cap" ] && [ "$_ir_ss_copy_cap" -gt 0 ]; then
            _ir_ss_partial_trim="${_ir_ss_stage}.bounded.$$"
            _ir_ss_partial_trim_err="${_ir_ss_partial_trim}.stderr.raw"
            if ir_copy_prefix_bounded "$_ir_ss_stage" "$_ir_ss_partial_trim" \
                "$_ir_ss_copy_cap" "$ACTION_TIMEOUT_SEC" "$_ir_ss_partial_trim_err"; then
                _ir_ss_trimmed_bytes=$(ir_file_bytes "$_ir_ss_partial_trim" 2>/dev/null) || _ir_ss_trimmed_bytes=0
                if [ "$_ir_ss_trimmed_bytes" -le "$_ir_ss_copy_cap" ] && \
                   mv -- "$_ir_ss_partial_trim" "$_ir_ss_stage" 2>/dev/null; then
                    _ir_ss_partial_bytes=$_ir_ss_trimmed_bytes
                else
                    rm -f -- "$_ir_ss_stage" "$_ir_ss_partial_trim" 2>/dev/null || :
                    _ir_ss_partial_bytes=0
                fi
            else
                rm -f -- "$_ir_ss_stage" "$_ir_ss_partial_trim" 2>/dev/null || :
                _ir_ss_partial_bytes=0
            fi
            rm -f -- "$_ir_ss_partial_trim_err" 2>/dev/null || :
        fi
        _ir_ss_partial_ref=NONE
        _ir_ss_partial_level=NONE
        if [ "$_ir_ss_partial_bytes" -gt 0 ] && ir_sample_preserve_staging "$_ir_ss_stage"; then
            _ir_ss_partial_ref=${_ir_ss_stage#"$IR_ROOT"/}
            _ir_ss_partial_level=PARTIAL
        else
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
        fi
        ir_sample_lifecycle_append "$_ir_ss_source_id" COPY "$_ir_ss_copy_state" "$_ir_ss_locator_ref" NONE "$_ir_ss_partial_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE "$_ir_ss_partial_bytes" "$_ir_ss_partial_level" "$_ir_ss_copy_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_terminal_outcome" \
            "$_ir_ss_partial_ref" PRECHECKED "$_ir_ss_gap"
        case $_ir_ss_copy_rc in 124|125) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;; esac
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 1
    fi
    _ir_ss_bytes=$(ir_file_bytes "$_ir_ss_stage")
    _ir_ss_remaining_after_copy=$(ir_remaining_sample_budget)
    [ "$_ir_ss_remaining_after_copy" -lt "$_ir_ss_copy_cap" ] && \
        _ir_ss_copy_cap=$_ir_ss_remaining_after_copy
    if [ "$_ir_ss_bytes" -gt "$_ir_ss_copy_cap" ]; then
        _ir_ss_bounded_stage="${_ir_ss_stage}.bounded.$$"
        _ir_ss_bounded_err="${_ir_ss_bounded_stage}.stderr.raw"
        _ir_ss_bounded_ref=NONE
        if [ "$_ir_ss_copy_cap" -gt 0 ] && command -v dd >/dev/null 2>&1; then
            ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$_ir_ss_copy_cap" \
                "$_ir_ss_bounded_stage" "$_ir_ss_bounded_err" \
                dd if="$_ir_ss_stage" bs=1 count="$_ir_ss_copy_cap"
            _ir_ss_bounded_rc=$?
            _ir_ss_bounded_bytes=$(ir_file_bytes "$_ir_ss_bounded_stage" 2>/dev/null) || _ir_ss_bounded_bytes=0
            if [ "$_ir_ss_bounded_bytes" -gt 0 ] && [ "$_ir_ss_bounded_bytes" -le "$_ir_ss_copy_cap" ]; then
                rm -f -- "$_ir_ss_stage" 2>/dev/null || :
                if mv -- "$_ir_ss_bounded_stage" "$_ir_ss_stage" 2>/dev/null; then
                    _ir_ss_bounded_ref=$_ir_ss_stage
                    _ir_ss_bytes=$(ir_file_bytes "$_ir_ss_stage" 2>/dev/null) || _ir_ss_bytes=0
                else
                    rm -f -- "$_ir_ss_bounded_stage" 2>/dev/null || :
                fi
            else
                rm -f -- "$_ir_ss_bounded_stage" 2>/dev/null || :
            fi
        else
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
        fi
        if [ "$_ir_ss_bounded_ref" = NONE ]; then
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
            _ir_ss_bytes=0
        fi
        rm -f -- "$_ir_ss_stage.stderr.raw" "$_ir_ss_bounded_err" 2>/dev/null || :
        _ir_ss_bounded_artifact=NONE
        _ir_ss_bounded_level=NONE
        if [ "$_ir_ss_bounded_ref" != NONE ] && [ -f "$_ir_ss_bounded_ref" ]; then
            _ir_ss_bounded_artifact=${_ir_ss_bounded_ref#"$IR_ROOT"/}
            _ir_ss_bounded_level=PARTIAL_STAGED
        fi
        [ "$_ir_ss_bounded_artifact" != NONE ] && ir_sample_preserve_staging "$_ir_ss_stage" || :
        ir_sample_lifecycle_append "$_ir_ss_source_id" COPY BOUNDED_BYTES "${_ir_ss_bounded_artifact:-NONE}" NONE "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE "$_ir_ss_bytes" "$_ir_ss_bounded_level" BOUNDED_BYTES "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" BOUNDED_BYTES "${_ir_ss_bounded_artifact:-NONE}" PRECHECKED SOURCE_EXCEEDED_SAMPLE_BUDGET
        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
        return 75
    fi
    _ir_ss_hash=$(ir_hash_file_bounded "$_ir_ss_stage" "$ACTION_TIMEOUT_SEC" 2>/dev/null)
    _ir_ss_hash_rc=$?
    if ! ir_is_sha256 "$_ir_ss_hash"; then
        case $_ir_ss_hash_rc in
            124) _ir_ss_hash_state=BOUNDED_TIME; _ir_ss_hash_outcome=BOUNDED_TIME; _ir_ss_hash_gap=HASH_TIMEOUT ;;
            125) _ir_ss_hash_state=BOUNDED_BYTES; _ir_ss_hash_outcome=BOUNDED_BYTES; _ir_ss_hash_gap=HASH_OUTPUT_LIMIT ;;
            127) _ir_ss_hash_state=UNSUPPORTED; _ir_ss_hash_outcome=UNSUPPORTED; _ir_ss_hash_gap=HASH_TOOL_UNAVAILABLE ;;
            *) _ir_ss_hash_state=ERROR; _ir_ss_hash_outcome=INCOMPLETE; _ir_ss_hash_gap=HASH_FAILED ;;
        esac
        _ir_ss_unverified_ref=NONE
        ir_sample_preserve_staging "$_ir_ss_stage" && _ir_ss_unverified_ref=${_ir_ss_stage#"$IR_ROOT"/}
        ir_sample_lifecycle_append "$_ir_ss_source_id" HASH "$_ir_ss_hash_state" "$_ir_ss_unverified_ref" NONE "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE "$_ir_ss_bytes" COPIED_UNVERIFIED "$_ir_ss_hash_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_hash_outcome" "$_ir_ss_unverified_ref" PRECHECKED "$_ir_ss_hash_gap"
        case $_ir_ss_hash_outcome in
            BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
            *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 1 ;;
        esac
    fi

    _ir_ss_identity_bounded=0
    if _ir_ss_post=$(ir_file_identity_bounded "$_ir_ss_locator" "${SAMPLE_ITEM_TIMEOUT_SEC:-$ACTION_TIMEOUT_SEC}" 2>/dev/null); then
        _ir_ss_post_rc=0
    else
        _ir_ss_post_rc=$?
        _ir_ss_post=''
    fi
    _ir_ss_post_provider=UNAVAILABLE
    _ir_ss_post_strength=UNKNOWN
    if [ -n "$_ir_ss_post" ] && ir_identity_decode "$_ir_ss_post"; then
        _ir_ss_post_provider=$IR_IDENTITY_PROVIDER
        _ir_ss_post_strength=$IR_IDENTITY_STRENGTH
    fi
    if [ "$_ir_ss_post_rc" -eq 124 ] || [ "$_ir_ss_post_rc" -eq 125 ]; then
        _ir_ss_identity=UNKNOWN_BOUNDED
        _ir_ss_identity_bounded=1
        [ "$_ir_ss_post_rc" -eq 124 ] && _ir_ss_identity_bounded_state=BOUNDED_TIME || _ir_ss_identity_bounded_state=BOUNDED_BYTES
    elif [ -z "$_ir_ss_post" ] || [ "$_ir_ss_pre" != "$_ir_ss_post" ]; then
        _ir_ss_identity=CHANGED_DURING_READ
    elif [ "$_ir_ss_pre_strength" = STRONG ] || [ "$_ir_ss_pre_strength" = CONTENT_STRONG ]; then
        _ir_ss_identity=STABLE
    else
        _ir_ss_identity=WEAK_IDENTITY
    fi
    ir_sample_identity_append "$_ir_ss_source_id" "$_ir_ss_pre_provider" "$_ir_ss_pre_strength" \
        "$_ir_ss_post_provider" "$_ir_ss_post_strength" "$_ir_ss_identity" || :

    _ir_ss_final_rel="03_samples/sha256/${_ir_ss_hash}.bin"
    _ir_ss_final="$IR_ROOT/$_ir_ss_final_rel"
    if [ -f "$_ir_ss_final" ]; then
        _ir_ss_existing=$(ir_hash_file_bounded "$_ir_ss_final" "$ACTION_TIMEOUT_SEC" 2>/dev/null)
        _ir_ss_existing_rc=$?
        if [ "$_ir_ss_existing" != "$_ir_ss_hash" ]; then
            _ir_ss_conflict_ref=NONE
            ir_sample_preserve_staging "$_ir_ss_stage" && _ir_ss_conflict_ref=${_ir_ss_stage#"$IR_ROOT"/}
            case $_ir_ss_existing_rc in
                124) _ir_ss_conflict_outcome=BOUNDED_TIME; _ir_ss_conflict_gap=DEDUP_HASH_TIMEOUT ;;
                125) _ir_ss_conflict_outcome=BOUNDED_BYTES; _ir_ss_conflict_gap=DEDUP_HASH_OUTPUT_LIMIT ;;
                *) _ir_ss_conflict_outcome=INTERFERED; _ir_ss_conflict_gap=CONTENT_ADDRESS_CONFLICT ;;
            esac
            ir_sample_lifecycle_append "$_ir_ss_source_id" DEDUP_CONFLICT "$_ir_ss_conflict_outcome" "$_ir_ss_conflict_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
            ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
                "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL_STAGED DEDUP_CONFLICT "$_ir_ss_binding_ref" \
                "$_ir_ss_requirement" "$_ir_ss_conflict_outcome" "$_ir_ss_conflict_ref" "$_ir_ss_identity" "$_ir_ss_conflict_gap"
            case $_ir_ss_conflict_outcome in
                BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
                *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 1 ;;
            esac
        fi
        rm -f -- "$_ir_ss_stage" 2>/dev/null || :
    else
        if ! mv -- "$_ir_ss_stage" "$_ir_ss_final" 2>> "$_ir_ss_copy_stderr"; then
            _ir_ss_rename_ref=NONE
            [ -f "$_ir_ss_stage" ] && _ir_ss_rename_ref=${_ir_ss_stage#"$IR_ROOT"/}
            ir_sample_lifecycle_append "$_ir_ss_source_id" ATOMIC_RENAME ERROR "$_ir_ss_rename_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
            if [ -r "$_ir_ss_stage" ]; then
                _ir_ss_recovery_source=$_ir_ss_stage
            else
                _ir_ss_recovery_source=$_ir_ss_locator
            fi
            IR_SAMPLE_RECOVERY_GAP=RECOVERY_NOT_ATTEMPTED
            ir_sample_recover_atomic_commit "$_ir_ss_recovery_source" "$_ir_ss_final" \
                "$_ir_ss_hash" "$_ir_ss_bytes" "$_ir_ss_source_id"
            _ir_ss_recovery_rc=$?
            if [ "$_ir_ss_recovery_rc" -ne 0 ]; then
                _ir_ss_recovery_ref=NONE
                _ir_ss_recovery_level=NONE
                if [ -f "$_ir_ss_stage" ]; then
                    ir_sample_preserve_staging "$_ir_ss_stage" || :
                    _ir_ss_recovery_ref=${_ir_ss_stage#"$IR_ROOT"/}
                    _ir_ss_recovery_level=FULL_STAGED
                elif ir_sample_preserve_staging "$IR_ROOT/03_samples/staging/${_ir_ss_source_id}.recovery.part"; then
                    _ir_ss_recovery_ref="03_samples/staging/${_ir_ss_source_id}.recovery.part"
                    _ir_ss_recovery_level=PARTIAL_STAGED
                fi
                case $_ir_ss_recovery_rc in
                    124)
                        _ir_ss_recovery_outcome=BOUNDED_TIME
                        _ir_ss_recovery_state=BOUNDED_TIME
                        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
                        ;;
                    125)
                        _ir_ss_recovery_outcome=BOUNDED_BYTES
                        _ir_ss_recovery_state=BOUNDED_BYTES
                        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
                        ;;
                    *)
                        _ir_ss_recovery_outcome=INCOMPLETE
                        _ir_ss_recovery_state=RENAME_ERROR
                        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
                        ;;
                esac
                ir_sample_lifecycle_append "$_ir_ss_source_id" RECOVERY_COMMIT "$_ir_ss_recovery_state" \
                    "$_ir_ss_recovery_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
                ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
                    "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" "$_ir_ss_recovery_level" "$_ir_ss_recovery_state" "$_ir_ss_binding_ref" \
                    "$_ir_ss_requirement" "$_ir_ss_recovery_outcome" "$_ir_ss_recovery_ref" "$_ir_ss_identity" \
                    "${IR_SAMPLE_RECOVERY_GAP:-ATOMIC_RENAME_FAILED}"
                case $_ir_ss_recovery_rc in 124|125) return 75 ;; esac
                return 1
            fi
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
            ir_sample_lifecycle_append "$_ir_ss_source_id" RECOVERY_COMMIT PRESENT "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
        fi
        IR_SAMPLE_BYTES_USED=$((IR_SAMPLE_BYTES_USED + _ir_ss_bytes))
    fi

    _ir_ss_checkpoint=$(ir_hash_file_bounded "$_ir_ss_final" "$ACTION_TIMEOUT_SEC" 2>/dev/null)
    _ir_ss_checkpoint_rc=$?
    if [ "$_ir_ss_checkpoint" != "$_ir_ss_hash" ]; then
        case $_ir_ss_checkpoint_rc in
            124) _ir_ss_checkpoint_state=BOUNDED_TIME; _ir_ss_checkpoint_outcome=BOUNDED_TIME; _ir_ss_checkpoint_gap=CHECKPOINT_TIMEOUT ;;
            125) _ir_ss_checkpoint_state=BOUNDED_BYTES; _ir_ss_checkpoint_outcome=BOUNDED_BYTES; _ir_ss_checkpoint_gap=CHECKPOINT_OUTPUT_LIMIT ;;
            *) _ir_ss_checkpoint_state=INTERFERED; _ir_ss_checkpoint_outcome=INTERFERED; _ir_ss_checkpoint_gap=CHECKPOINT_HASH_MISMATCH ;;
        esac
        ir_sample_lifecycle_append "$_ir_ss_source_id" IMMEDIATE_CHECKPOINT "$_ir_ss_checkpoint_state" "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL_UNVERIFIED "$_ir_ss_checkpoint_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_checkpoint_outcome" "$_ir_ss_final_rel" "$_ir_ss_identity" "$_ir_ss_checkpoint_gap"
        case $_ir_ss_checkpoint_outcome in
            BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
            *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 1 ;;
        esac
    fi

    ir_sample_lifecycle_append "$_ir_ss_source_id" IMMEDIATE_CHECKPOINT PRESENT "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
    ir_record_output "$_ir_ss_final_rel"
    if [ "$_ir_ss_identity_bounded" -eq 1 ]; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_RECONCILIATION "$_ir_ss_identity_bounded_state" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL "$_ir_ss_identity_bounded_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_identity_bounded_state" "$_ir_ss_final_rel" UNKNOWN SOURCE_POST_STAT_BOUNDED
        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
        return 75
    fi
    if [ "$_ir_ss_identity" != STABLE ] && [ "$_ir_ss_identity" != WEAK_IDENTITY ]; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_RECONCILIATION CHANGED_DURING_READ "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL CHANGED_DURING_READ "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" CHANGED "$_ir_ss_final_rel" "$_ir_ss_identity" SOURCE_IDENTITY_CHANGED
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 3
    fi
    if ! printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_ss_binding_ref" "$_ir_ss_process_id" "$_ir_ss_kind" "$_ir_ss_hash" FULL "$_ir_ss_identity" \
        >> "$IR_ROOT/03_samples/content_bindings.tsv"; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" BINDING ERROR "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL BINDING_ERROR "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" INCOMPLETE "$_ir_ss_final_rel" "$_ir_ss_identity" BINDING_WRITE_FAILED
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 1
    fi
    ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
        "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL "$_ir_ss_identity" "$_ir_ss_binding_ref" \
        "$_ir_ss_requirement" COMPLETE "$_ir_ss_final_rel" "$_ir_ss_identity" NONE
    IR_SAMPLE_COMPLETE_COUNT=$((IR_SAMPLE_COMPLETE_COUNT + 1))
    return 0
}

ir_sample_main_executable() {
    _ir_sme_pid=$1
    _ir_sme_start=$2
    _ir_sme_process_id=$3
    _ir_sme_tx=$4
    _ir_sme_locator_ref="01_raw/volatile/priority_transactions/${_ir_sme_process_id}/${_ir_sme_tx}/link_exe.raw"
    _ir_sme_source_id="exe_${_ir_sme_pid}_${_ir_sme_start}_${_ir_sme_tx}"
    _ir_sme_binding="main_${_ir_sme_process_id}_${_ir_sme_tx}"
    _ir_sme_requirement="req_main_${_ir_sme_process_id}"
    printf '%s\n' "/proc/$_ir_sme_pid/exe" > "$IR_ROOT/03_samples/source_locators/${_ir_sme_source_id}.raw"
    ir_register_requirement "$_ir_sme_requirement" PROCESS_EXECUTABLE "$_ir_sme_process_id" \
        STRUCTURAL_PROCESS_PROMOTION 10 FULL "03_samples/source_locators/${_ir_sme_source_id}.raw"
    ir_sample_source "$_ir_sme_source_id" "$_ir_sme_process_id" MAIN_EXE "/proc/$_ir_sme_pid/exe" \
        "03_samples/source_locators/${_ir_sme_source_id}.raw" "$_ir_sme_binding" "$_ir_sme_requirement"
}

ir_sample_high_risk_mappings() {
    _ir_shm_pid=$1
    _ir_shm_start=$2
    _ir_shm_process_id=$3
    _ir_shm_tx=$4
    _ir_shm_maps=$5
    _ir_shm_count=0
    _ir_shm_rc=0
    [ -r "$_ir_shm_maps" ] || return 0

    while IFS=' ' read -r _ir_range _ir_perms _ir_offset _ir_dev _ir_inode _ir_label_rest
    do
        case $_ir_perms in *x*) ;; *) continue ;; esac
        _ir_map_kind=''
        case $_ir_label_rest in
            *memfd:*) _ir_map_kind=MAPPING_MEMFD ;;
            *' (deleted)'*) _ir_map_kind=MAPPING_DELETED ;;
        esac
        [ -n "$_ir_map_kind" ] || continue
        case $_ir_range in *-*) ;; *) continue ;; esac
        case $_ir_range in *[!0-9A-Fa-f-]*) continue ;; esac
        _ir_shm_count=$((_ir_shm_count + 1))
        _ir_label_hex=$(ir_path_hex "$_ir_label_rest" 2>/dev/null) || _ir_label_hex=UNAVAILABLE
        [ -n "$_ir_label_hex" ] || _ir_label_hex=NONE
        [ -n "$_ir_dev" ] || _ir_dev=UNKNOWN
        [ -n "$_ir_inode" ] || _ir_inode=UNKNOWN
        _ir_map_locator="/proc/$_ir_shm_pid/map_files/$_ir_range"
        _ir_source_id="map_${_ir_shm_pid}_${_ir_shm_start}_${_ir_range}_${_ir_shm_tx}"
        _ir_binding="mapping_${_ir_shm_process_id}_${_ir_range}_${_ir_shm_tx}"
        _ir_requirement="req_map_${_ir_shm_process_id}_${_ir_range}"
        printf '%s\n' "$_ir_map_locator" > "$IR_ROOT/03_samples/source_locators/${_ir_source_id}.raw"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_binding" "$_ir_shm_process_id" "$_ir_range" "$_ir_perms" "$_ir_dev" \
            "$_ir_inode" "$_ir_map_kind" "$_ir_label_hex" \
            "03_samples/source_locators/${_ir_source_id}.raw" \
            >> "$IR_ROOT/01_raw/volatile/mapping_observations.tsv"
        ir_register_requirement "$_ir_requirement" PROCESS_MAPPING "$_ir_shm_process_id" \
            "$_ir_map_kind" 5 FULL "03_samples/source_locators/${_ir_source_id}.raw"
        if [ "$_ir_shm_count" -gt "$MAX_MAPPING_SAMPLES_PER_PROCESS" ]; then
            ir_record_preservation_result "$_ir_requirement" "$_ir_source_id" BOUNDED_COUNT NONE NONE 0 STABLE MAPPING_SAMPLE_LIMIT
            IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
            _ir_shm_rc=75
            continue
        fi
        ir_sample_source "$_ir_source_id" "$_ir_shm_process_id" "$_ir_map_kind" "$_ir_map_locator" \
            "03_samples/source_locators/${_ir_source_id}.raw" "$_ir_binding" "$_ir_requirement" || {
            _ir_shm_one_rc=$?
            [ "$_ir_shm_rc" -ne 0 ] || _ir_shm_rc=$_ir_shm_one_rc
        }
    done < "$_ir_shm_maps"
    return "$_ir_shm_rc"
}

module_priority_sample_validation() {
    _ir_seen=0
    _ir_missing=0
    _ir_bad_hash=0
    _ir_bad_size=0
    while IFS="$IR_TAB" read -r _ir_source _ir_process _ir_kind _ir_locator_ref _ir_hash _ir_bytes _ir_complete _ir_copy_state _ir_binding
    do
        [ "$_ir_source" = source_id ] && continue
        [ -n "$_ir_source" ] || continue
        _ir_seen=$((_ir_seen + 1))
        if [ "$_ir_complete" = FULL ] && ir_is_sha256 "$_ir_hash"; then
            _ir_file="$IR_ROOT/03_samples/sha256/${_ir_hash}.bin"
            if [ ! -f "$_ir_file" ]; then
                _ir_missing=$((_ir_missing + 1))
                ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION MISSING "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_bytes"
                continue
            fi
            _ir_actual=$(ir_hash_file_bounded "$_ir_file" "$ACTION_TIMEOUT_SEC" 2>/dev/null) || _ir_actual=''
            if [ "$_ir_actual" != "$_ir_hash" ]; then
                _ir_bad_hash=$((_ir_bad_hash + 1))
                ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION HASH_MISMATCH "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_bytes"
            else
                _ir_actual_bytes=$(ir_file_bytes "$_ir_file" 2>/dev/null) || _ir_actual_bytes=UNKNOWN
                if [ "$_ir_actual_bytes" != "$_ir_bytes" ]; then
                    _ir_bad_size=$((_ir_bad_size + 1))
                    ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION SIZE_MISMATCH "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_actual_bytes"
                else
                    ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION PRESENT "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_bytes"
                fi
            fi
        fi
    done < "$IR_ROOT/03_samples/sample_sources.tsv"
    if [ "$_ir_missing" -gt 0 ] || [ "$_ir_bad_hash" -gt 0 ] || [ "$_ir_bad_size" -gt 0 ]; then
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + _ir_missing + _ir_bad_hash + _ir_bad_size))
        ir_set_action_status INTERFERED SAMPLE_MISSING_OR_CHANGED_PRESEAL
        return 1
    fi
    if [ "${IR_SAMPLE_INCOMPLETE_COUNT:-0}" -gt 0 ]; then
        ir_set_action_status PARTIAL SAMPLE_SOURCE_FAILURE_RECORDED
        return 1
    fi
    if [ "${IR_SAMPLE_BOUNDED_COUNT:-0}" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES SAMPLE_BUDGET_RECORDED
        return 0
    fi
    if [ "${IR_TIER_A_COUNT:-0}" -gt 0 ] && [ "$_ir_seen" -eq 0 ]; then
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + IR_TIER_A_COUNT))
        ir_set_action_status ERROR TIER_A_WITHOUT_SAMPLE_SOURCE
        return 1
    fi
    if [ "$_ir_seen" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_PRIORITY_SAMPLE_REQUESTED
    else
        ir_set_action_status SUCCESS SAMPLE_RECONCILIATION_VALID
    fi
    ir_record_output 03_samples/sample_sources.tsv
    ir_record_output 03_samples/sample_lifecycle.tsv
    ir_record_output 03_samples/content_bindings.tsv
    ir_record_output 03_samples/source_identities.tsv
    printf 'sources=%s missing=%s bad_hash=%s bad_size=%s\n' "$_ir_seen" "$_ir_missing" "$_ir_bad_hash" "$_ir_bad_size"
    return 0
}
