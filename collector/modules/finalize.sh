ir_write_embedded_schema() {
    cat > "$IR_ROOT/00_case/schema_manifest.json" <<EOF
{
  "schema_id": "linux-ir-evidence",
  "schema_version": "$IR_SCHEMA_VERSION",
  "release_id": "$IR_RELEASE_ID",
  "object_id_algorithms": {
    "collection_id": "collection-id-v1",
    "process_id": "boot-id+pid+start-ticks-v1",
    "content_id": "sha256-v1"
  },
  "control_encoding": "ASCII TSV with enumerated fields only; empty fields forbidden; NONE/UNKNOWN are explicit sentinels",
  "arbitrary_path_encoding": "NUL stream plus lowercase path_hex",
  "raw_encoding": "unchanged bytes",
    "tables": {
    "action_events": "1.0",
    "action_runs": "1.0",
    "process_observations": "1.0",
    "main_executable_observations": "1.0",
    "main_executable_evaluations": "1.0",
    "priority_transactions": "1.0",
    "priority_transaction_network": "1.0",
    "priority_transaction_fd": "1.0",
    "mapping_observations": "1.0",
    "sample_sources": "1.0",
    "sample_lifecycle": "1.0",
    "preservation_requirements": "1.0",
    "preservation_results": "1.0",
    "evidence_gaps": "1.0",
    "coverage_roots": "1.0",
    "file_preservation_schedule": "1.0"
  },
  "analyzer_compatibility": {"minimum": "15.0", "maximum_major": 15}
}
EOF
    cat > "$IR_ROOT/analyzer_requirements/required_release.json" <<EOF
{
  "release_id": "$IR_RELEASE_ID",
  "schema_version": "$IR_SCHEMA_VERSION",
  "trusted_analyzer_minimum": "15.0",
  "package_code_execution_allowed": false
}
EOF
    cp -- "$IR_ROOT/00_case/schema_manifest.json" "$IR_ROOT/analyzer_requirements/schema_manifest.json" 2>/dev/null || \
        ir_copy_raw "$IR_ROOT/00_case/schema_manifest.json" "$IR_ROOT/analyzer_requirements/schema_manifest.json" || return 1
}

ir_validate_preseal_action_registry() {
    _ir_vpar_missing=0
    for _ir_vpar_action in \
        precheck_identity precheck_capabilities precheck_space \
        core_network_proc network_host_commands core_proc_snapshot \
        priority_process_transactions kernel_baseline accounts_baseline \
        persistence_baseline logs_baseline home_coverage filesystem_roots \
        evidence_file_preservation container_baseline priority_sample_validation
    do
        _ir_vpar_state=$(ir_action_state "$_ir_vpar_action")
        if [ "$_ir_vpar_state" = MISSING ]; then
            _ir_vpar_missing=$((_ir_vpar_missing + 1))
            printf 'MISSING_REQUIRED_PRESEAL_ACTION\t%s\n' "$_ir_vpar_action" \
                >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done
    [ "$_ir_vpar_missing" -eq 0 ]
}

ir_validate_preseal_priority_transaction_contract() {
    # The transaction tables are a cross-artifact contract, not a best-effort
    # log.  Validate them before the manifest is sealed so an incomplete
    # network/fd relationship is reported as a gap instead of silently
    # appearing complete to the workstation analyzer.
    _ir_pt_bad=0
    _ir_pt_tx="$IR_ROOT/02_host_advisory/priority_transactions.tsv"
    [ -f "$_ir_pt_tx" ] || {
        printf 'MISSING_PRIORITY_TRANSACTIONS_TABLE\n' >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        IR_PRIORITY_TX_CONTRACT_BAD=1
        return 1
    }
    _ir_pt_header=$(sed -n '1p' "$_ir_pt_tx" 2>/dev/null || printf '')
    _ir_pt_expected='process_id	pid	transaction_id	start_ticks_pre	start_ticks_post	identity_state	sample_result	network_result'
    [ "$_ir_pt_header" = "$_ir_pt_expected" ] || {
        printf 'INVALID_PRIORITY_TRANSACTIONS_HEADER\n' >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        _ir_pt_bad=$((_ir_pt_bad + 1))
    }
    while IFS="$IR_TAB" read -r _ir_pt_process _ir_pt_pid _ir_pt_txid _ir_pt_pre _ir_pt_post _ir_pt_identity _ir_pt_sample _ir_pt_network
    do
        [ "$_ir_pt_process" = process_id ] && continue
        [ -n "$_ir_pt_process" ] || continue
        case $_ir_pt_process in *[!A-Za-z0-9._-]*|'')
            printf 'INVALID_PRIORITY_TRANSACTION_PROCESS_ID\t%s\n' "$_ir_pt_process" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue ;;
        esac
        case $_ir_pt_txid in tx1|tx2) : ;; *)
            printf 'INVALID_PRIORITY_TRANSACTION_ID\t%s\t%s\n' "$_ir_pt_process" "$_ir_pt_txid" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue ;;
        esac
        case $_ir_pt_identity in STABLE|CHANGED_DURING_READ) : ;; CHANGED_BEFORE_TRANSACTION) continue ;; *)
            printf 'INVALID_PRIORITY_TRANSACTION_IDENTITY\t%s\t%s\n' "$_ir_pt_process" "$_ir_pt_identity" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue ;;
        esac
        _ir_pt_dir="$IR_ROOT/01_raw/volatile/priority_transactions/$_ir_pt_process/$_ir_pt_txid"
        for _ir_pt_required in link_ns_net.raw fd_pre_index.tsv fd_post_index.tsv fd_snapshots.tsv net_index.tsv
        do
            if [ ! -f "$_ir_pt_dir/$_ir_pt_required" ]; then
                printf 'MISSING_PRIORITY_TRANSACTION_ARTIFACT\t%s\t%s\n' "$_ir_pt_process" "$_ir_pt_required" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            fi
        done
        for _ir_pt_phase in pre post
        do
            _ir_pt_fd="$_ir_pt_dir/fd_${_ir_pt_phase}_index.tsv"
            [ -f "$_ir_pt_fd" ] || continue
            _ir_pt_fd_header=$(sed -n '1p' "$_ir_pt_fd" 2>/dev/null || printf '')
            _ir_pt_fd_expected='snapshot_id	fd	target_path_hex	target_raw_ref	target_kind	socket_inode'
            [ "$_ir_pt_fd_header" = "$_ir_pt_fd_expected" ] || {
                printf 'INVALID_PRIORITY_FD_INDEX_HEADER\t%s\n' "$_ir_pt_fd" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
                continue
            }
            while IFS="$IR_TAB" read -r _ir_fd_snap _ir_fd_num _ir_fd_hex _ir_fd_ref _ir_fd_kind _ir_fd_inode
            do
                [ "$_ir_fd_snap" = snapshot_id ] && continue
                [ -n "$_ir_fd_num" ] || continue
                case $_ir_fd_num in *[!0-9]*)
                    printf 'INVALID_PRIORITY_FD_NUMBER\t%s\n' "$_ir_pt_fd" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
                esac
                if [ "$_ir_fd_ref" = NONE ] || [ ! -f "$IR_ROOT/$_ir_fd_ref" ]; then
                    printf 'MISSING_PRIORITY_FD_TARGET\t%s\t%s\n' "$_ir_pt_fd" "$_ir_fd_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    _ir_pt_bad=$((_ir_pt_bad + 1))
                fi
                case $_ir_fd_kind in SOCKET|NON_SOCKET) : ;; *)
                    printf 'INVALID_PRIORITY_FD_KIND\t%s\t%s\n' "$_ir_pt_fd" "$_ir_fd_kind" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
                esac
            done < "$_ir_pt_fd"
        done
        _ir_pt_snap="$_ir_pt_dir/fd_snapshots.tsv"
        if [ -f "$_ir_pt_snap" ]; then
            _ir_pt_snap_header=$(sed -n '1p' "$_ir_pt_snap" 2>/dev/null || printf '')
            _ir_pt_snap_expected=$(printf 'snapshot_id\tphase\tstart_epoch\tstart_monotonic_ns\tend_epoch\tend_monotonic_ns\tobserved_fds\tsocket_fds\tbounded\tsnapshot_state\tread_failures')
            [ "$_ir_pt_snap_header" = "$_ir_pt_snap_expected" ] || {
                printf 'INVALID_PRIORITY_FD_SNAPSHOT_HEADER\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            }
            while IFS="$IR_TAB" read -r _ir_snap_id _ir_snap_phase _ir_snap_se _ir_snap_sm _ir_snap_ee _ir_snap_em _ir_snap_count _ir_snap_sockets _ir_snap_bounded _ir_snap_state _ir_snap_failures
            do
                [ "$_ir_snap_id" = snapshot_id ] && continue
                case $_ir_snap_phase in pre|post) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_PHASE\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
                case $_ir_snap_state in SUCCESS|EMPTY_VALIDATED|DENIED|RACED|PARTIAL|BOUNDED_COUNT) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_STATE\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
                case $_ir_snap_failures in *[!0-9]*|'') _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_FAILURE_COUNT\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
                case $_ir_snap_bounded in 0|1) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_BOUND\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            done < "$_ir_pt_snap"
        fi
        _ir_pt_net="$_ir_pt_dir/net_index.tsv"
        [ -f "$_ir_pt_net" ] || continue
        _ir_pt_net_header=$(sed -n '1p' "$_ir_pt_net" 2>/dev/null || printf '')
        _ir_pt_net_expected='fd_snapshot_id	table_name	netns_inode	source_path	artifact_ref	capture_start_epoch	capture_start_monotonic_ns	capture_end_epoch	capture_end_monotonic_ns	status	bytes	limit_bytes	stderr_ref	raw_budget_state'
        [ "$_ir_pt_net_header" = "$_ir_pt_net_expected" ] || {
            printf 'INVALID_PRIORITY_NETWORK_INDEX_HEADER\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue
        }
        _ir_pt_net_rows=0
        _ir_pt_seen_tcp=0; _ir_pt_seen_tcp6=0; _ir_pt_seen_udp=0; _ir_pt_seen_udp6=0
        _ir_pt_seen_raw=0; _ir_pt_seen_raw6=0; _ir_pt_seen_unix=0; _ir_pt_seen_netlink=0
        while IFS="$IR_TAB" read -r _ir_net_snap _ir_net_name _ir_netns _ir_net_src _ir_net_ref _ir_net_se _ir_net_sm _ir_net_ee _ir_net_em _ir_net_status _ir_net_bytes _ir_net_limit _ir_net_err _ir_net_budget
        do
            [ "$_ir_net_snap" = fd_snapshot_id ] && continue
            [ -n "$_ir_net_name" ] || continue
            _ir_pt_net_rows=$((_ir_pt_net_rows + 1))
            case $_ir_net_name in tcp|tcp6|udp|udp6|raw|raw6|unix|netlink) : ;; *)
                printf 'INVALID_PRIORITY_NETWORK_TABLE\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_name" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
            esac
            case $_ir_net_name in
                tcp) _ir_pt_seen_tcp=$((_ir_pt_seen_tcp + 1)) ;;
                tcp6) _ir_pt_seen_tcp6=$((_ir_pt_seen_tcp6 + 1)) ;;
                udp) _ir_pt_seen_udp=$((_ir_pt_seen_udp + 1)) ;;
                udp6) _ir_pt_seen_udp6=$((_ir_pt_seen_udp6 + 1)) ;;
                raw) _ir_pt_seen_raw=$((_ir_pt_seen_raw + 1)) ;;
                raw6) _ir_pt_seen_raw6=$((_ir_pt_seen_raw6 + 1)) ;;
                unix) _ir_pt_seen_unix=$((_ir_pt_seen_unix + 1)) ;;
                netlink) _ir_pt_seen_netlink=$((_ir_pt_seen_netlink + 1)) ;;
            esac
            case $_ir_net_status in NOT_PRESENT|FULL|EMPTY_VALIDATED|BOUNDED_TIME|BOUNDED_BYTES|READ_FAILED|UNSUPPORTED) : ;; *)
                printf 'INVALID_PRIORITY_NETWORK_STATUS\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_status" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
            esac
            case $_ir_net_bytes in *[!0-9]*|'') _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_BYTES\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            case $_ir_net_limit in *[!0-9]*|'') _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_LIMIT\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            case $_ir_net_budget in NOT_CONFIGURED|UNAVAILABLE|ENFORCED) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_BUDGET_STATE\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            case $_ir_net_status in
                FULL)
                    if [ "$_ir_net_ref" = NONE ] || [ "$_ir_net_bytes" = 0 ]; then
                        _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_FULL_SEMANTICS\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    fi ;;
                EMPTY_VALIDATED)
                    if [ "$_ir_net_ref" = NONE ] || [ "$_ir_net_bytes" != 0 ]; then
                        _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_EMPTY_SEMANTICS\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    fi ;;
                NOT_PRESENT)
                    if [ "$_ir_net_ref" != NONE ] || [ "$_ir_net_bytes" != 0 ]; then
                        _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_NOT_PRESENT_SEMANTICS\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    fi ;;
            esac
            if [ "$_ir_net_ref" != NONE ] && [ ! -f "$IR_ROOT/$_ir_net_ref" ]; then
                printf 'MISSING_PRIORITY_NETWORK_ARTIFACT\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            fi
            if [ "$_ir_net_err" != NONE ] && [ ! -f "$IR_ROOT/$_ir_net_err" ]; then
                printf 'MISSING_PRIORITY_NETWORK_STDERR\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_err" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            fi
        done < "$_ir_pt_net"
        if [ "$_ir_pt_net_rows" -ne 8 ] || [ "$_ir_pt_seen_tcp" -ne 1 ] || [ "$_ir_pt_seen_tcp6" -ne 1 ] || [ "$_ir_pt_seen_udp" -ne 1 ] || [ "$_ir_pt_seen_udp6" -ne 1 ] || [ "$_ir_pt_seen_raw" -ne 1 ] || [ "$_ir_pt_seen_raw6" -ne 1 ] || [ "$_ir_pt_seen_unix" -ne 1 ] || [ "$_ir_pt_seen_netlink" -ne 1 ]; then
            _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INCOMPLETE_PRIORITY_NETWORK_TABLE_SET\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$_ir_pt_tx"
    IR_PRIORITY_TX_CONTRACT_BAD=$_ir_pt_bad
    [ "$_ir_pt_bad" -eq 0 ]
}

module_preseal_validation() {
    _ir_missing_process_refs=0
    _ir_missing_main_exe_refs=0
    _ir_missing_sample_refs=0
    _ir_semantic_failures=0
    _ir_stable=0
    _ir_main=0
    _ir_hashed_bindings=0
    _ir_full_samples=0
    _ir_stable_full_samples=0
    _ir_process_eval_missing=0
    _ir_process_eval_duplicate=0
    _ir_process_eval_gap=0
    _ir_requirement_unterminated=0
    _ir_requirement_bad_ref=0
    _ir_requirement_duplicate=0
    _ir_result_duplicate=0
    _ir_result_unknown_requirement=0
    _ir_bad_sample_hash=0
    _ir_bad_sample_size=0
    _ir_required_action_missing=0
    _ir_priority_tx_contract_bad=0
    ir_validate_preseal_action_registry || _ir_required_action_missing=1
    ir_validate_preseal_priority_transaction_contract || _ir_priority_tx_contract_bad=1
    _ir_result_keys="$IR_ROOT/99_diagnostics/preservation_result_keys.tsv"
    : > "$_ir_result_keys"

    while IFS="$IR_TAB" read -r _ir_snapshot _ir_boot _ir_pid _ir_pre _ir_post _ir_state _ir_ref
    do
        [ "$_ir_snapshot" = snapshot_id ] && continue
        [ "$_ir_state" = STABLE ] && _ir_stable=$((_ir_stable + 1))
        if [ ! -d "$IR_ROOT/$_ir_ref" ]; then
            _ir_missing_process_refs=$((_ir_missing_process_refs + 1))
            printf 'MISSING_PROCESS_RAW_REF\t%s\n' "$_ir_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/01_raw/volatile/process_observations.tsv"

    while IFS="$IR_TAB" read -r _ir_psnap _ir_pboot _ir_ppid _ir_ppre _ir_ppost _ir_pstate _ir_pref
    do
        [ "$_ir_psnap" = snapshot_id ] && continue
        [ "$_ir_pstate" = STABLE ] || continue
        _ir_eval_found=0
        _ir_eval_state=NONE
        while IFS="$IR_TAB" read -r _ir_esnap _ir_eprocess _ir_epid _ir_estart _ir_eidentity _ir_estate _ir_ereason _ir_eref
        do
            [ "$_ir_esnap" = snapshot_id ] && continue
            if [ "$_ir_eprocess" = "${_ir_pboot}_${_ir_ppid}_${_ir_ppre}" ] && [ "$_ir_epid" = "$_ir_ppid" ] && [ "$_ir_estart" = "$_ir_ppre" ]; then
                _ir_eval_found=$((_ir_eval_found + 1))
                _ir_eval_state=$_ir_estate
            fi
        done < "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
        if [ "$_ir_eval_found" -eq 0 ]; then
            _ir_process_eval_missing=$((_ir_process_eval_missing + 1))
            printf 'MISSING_MAIN_EXE_EVALUATION\t%s:%s\n' "$_ir_ppid" "$_ir_ppre" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        elif [ "$_ir_eval_found" -gt 1 ]; then
            _ir_process_eval_duplicate=$((_ir_process_eval_duplicate + 1))
            printf 'DUPLICATE_MAIN_EXE_EVALUATION\t%s:%s\n' "$_ir_ppid" "$_ir_ppre" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        elif [ "$_ir_eval_state" = GAP ]; then
            _ir_process_eval_gap=$((_ir_process_eval_gap + 1))
            printf 'GAP_MAIN_EXE_EVALUATION\t%s:%s\n' "$_ir_ppid" "$_ir_ppre" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/01_raw/volatile/process_observations.tsv"

    while IFS="$IR_TAB" read -r _ir_snapshot _ir_process _ir_pid _ir_kind _ir_dev _ir_inode _ir_size _ir_mtime _ir_mode _ir_deleted _ir_temp _ir_memfd _ir_state _ir_ref _ir_hex
    do
        [ "$_ir_snapshot" = snapshot_id ] && continue
        _ir_main=$((_ir_main + 1))
        if [ ! -f "$IR_ROOT/$_ir_ref" ]; then
            _ir_missing_main_exe_refs=$((_ir_missing_main_exe_refs + 1))
            printf 'MISSING_MAIN_EXE_TARGET_REF\t%s\n' "$_ir_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/01_raw/volatile/main_executable_observations.tsv"

    while IFS="$IR_TAB" read -r _ir_binding _ir_process _ir_kind _ir_hash _ir_complete _ir_identity
    do
        [ "$_ir_binding" = binding_id ] && continue
        if [ "$_ir_complete" = FULL ] && ir_is_sha256 "$_ir_hash"; then
            _ir_hashed_bindings=$((_ir_hashed_bindings + 1))
            if [ ! -f "$IR_ROOT/03_samples/sha256/${_ir_hash}.bin" ]; then
                _ir_missing_sample_refs=$((_ir_missing_sample_refs + 1))
                printf 'MISSING_SAMPLE_REF\t%s\n' "$_ir_hash" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            fi
        fi
    done < "$IR_ROOT/03_samples/content_bindings.tsv"

    while IFS="$IR_TAB" read -r _ir_source _ir_process _ir_kind _ir_locator _ir_hash _ir_bytes _ir_complete _ir_state _ir_binding
    do
        [ "$_ir_source" = source_id ] && continue
        if [ "$_ir_complete" = FULL ]; then
            _ir_full_samples=$((_ir_full_samples + 1))
            [ "$_ir_state" = STABLE ] && _ir_stable_full_samples=$((_ir_stable_full_samples + 1))
            _ir_sample_path="$IR_ROOT/03_samples/sha256/${_ir_hash}.bin"
            if [ -f "$_ir_sample_path" ]; then
                _ir_sample_actual_hash=$(ir_hash_file_bounded "$_ir_sample_path" "$ACTION_TIMEOUT_SEC" 2>/dev/null) || _ir_sample_actual_hash=''
                if [ "$_ir_sample_actual_hash" != "$_ir_hash" ]; then
                    _ir_bad_sample_hash=$((_ir_bad_sample_hash + 1))
                    printf 'SAMPLE_SOURCE_HASH_MISMATCH\t%s\n' "$_ir_source" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                fi
                _ir_sample_actual_bytes=$(ir_file_bytes "$_ir_sample_path" 2>/dev/null) || _ir_sample_actual_bytes=UNKNOWN
                if [ "$_ir_sample_actual_bytes" != "$_ir_bytes" ]; then
                    _ir_bad_sample_size=$((_ir_bad_sample_size + 1))
                    printf 'SAMPLE_SOURCE_SIZE_MISMATCH\t%s\n' "$_ir_source" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                fi
            fi
        fi
    done < "$IR_ROOT/03_samples/sample_sources.tsv"

    ir_reconcile_preservation_requirements
    _ir_requirement_unterminated=${IR_PRESERVATION_UNTERMINATED_COUNT:-0}
    _ir_reconciled_req="$IR_ROOT/00_case/preservation_results_reconciled.tsv"
    printf 'requirement_id\tterminal_outcome\tselected_attempt\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n' > "$_ir_reconciled_req"
    while IFS="$IR_TAB" read -r _ir_req_id _ir_req_class _ir_req_owner _ir_req_reason _ir_req_priority _ir_req_level _ir_req_locator
    do
        [ "$_ir_req_id" = requirement_id ] && continue
        [ -n "$_ir_req_id" ] || continue
        _ir_req_occurrences=0
        while IFS="$IR_TAB" read -r _ir_req2 _ir_class2 _ir_owner2 _ir_reason2 _ir_priority2 _ir_level2 _ir_locator2
        do
            [ "$_ir_req2" = "$_ir_req_id" ] && _ir_req_occurrences=$((_ir_req_occurrences + 1))
        done < "$IR_ROOT/00_case/preservation_requirements.tsv"
        [ "$_ir_req_occurrences" -eq 1 ] || _ir_requirement_duplicate=$((_ir_requirement_duplicate + 1))
        _ir_best_rank=99
        _ir_best_outcome=INCOMPLETE
        _ir_best_attempt=NONE
        _ir_best_artifact=NONE
        _ir_best_hash=NONE
        _ir_best_bytes=0
        _ir_best_identity=NONE
        _ir_best_gap=NO_TERMINAL_RESULT
        _ir_result_count=0
        while IFS="$IR_TAB" read -r _ir_res_req _ir_res_attempt _ir_res_outcome _ir_res_artifact _ir_res_hash _ir_res_bytes _ir_res_identity _ir_res_gap
        do
            [ "$_ir_res_req" = "$_ir_req_id" ] || continue
            _ir_result_count=$((_ir_result_count + 1))
            case $_ir_res_outcome in
                COMPLETE|EMPTY_VALIDATED) _ir_rank=1 ;;
                BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) _ir_rank=2 ;;
                *) _ir_rank=3 ;;
            esac
            if [ "$_ir_rank" -lt "$_ir_best_rank" ]; then
                _ir_best_rank=$_ir_rank
                _ir_best_outcome=$_ir_res_outcome
                _ir_best_attempt=$_ir_res_attempt
                _ir_best_artifact=$_ir_res_artifact
                _ir_best_hash=$_ir_res_hash
                _ir_best_bytes=$_ir_res_bytes
                _ir_best_identity=$_ir_res_identity
                _ir_best_gap=$_ir_res_gap
            fi
        done < "$IR_ROOT/00_case/preservation_results.tsv"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_req_id" "$_ir_best_outcome" "$_ir_best_attempt" "$_ir_best_artifact" \
            "$_ir_best_hash" "$_ir_best_bytes" "$_ir_best_identity" "$_ir_best_gap" \
            >> "$_ir_reconciled_req"
    done < "$IR_ROOT/00_case/preservation_requirements.tsv"
    while IFS="$IR_TAB" read -r _ir_res_req _ir_res_attempt _ir_res_outcome _ir_res_artifact _ir_res_hash _ir_res_bytes _ir_res_identity _ir_res_gap
    do
        [ "$_ir_res_req" = requirement_id ] && continue
        ir_requirement_exists "$_ir_res_req" || _ir_result_unknown_requirement=$((_ir_result_unknown_requirement + 1))
        # A requirement may legitimately have several attempts (for example,
        # two process transactions observing the same executable).  The
        # uniqueness contract is therefore the pair
        # (requirement_id, attempt_id), not requirement_id alone.
        _ir_result_key_seen=0
        while IFS="$IR_TAB" read -r _ir_seen_req _ir_seen_attempt
        do
            [ "$_ir_seen_req" = "$_ir_res_req" ] || continue
            [ "$_ir_seen_attempt" = "$_ir_res_attempt" ] || continue
            _ir_result_key_seen=1
            break
        done < "$_ir_result_keys"
        if [ "$_ir_result_key_seen" -eq 1 ]; then
            _ir_result_duplicate=$((_ir_result_duplicate + 1))
            printf 'DUPLICATE_PRESERVATION_RESULT\t%s\t%s\n' \
                "$_ir_res_req" "$_ir_res_attempt" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        else
            printf '%s\t%s\n' "$_ir_res_req" "$_ir_res_attempt" >> "$_ir_result_keys"
        fi
    done < "$IR_ROOT/00_case/preservation_results.tsv"
    while IFS="$IR_TAB" read -r _ir_req _ir_attempt _ir_outcome _ir_artifact _ir_hash _ir_bytes _ir_identity _ir_gap
    do
        [ "$_ir_req" = requirement_id ] && continue
        [ "$_ir_outcome" = COMPLETE ] || continue
        [ "$_ir_artifact" != NONE ] || { _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1)); continue; }
        if [ ! -f "$IR_ROOT/$_ir_artifact" ]; then
            _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
            printf 'MISSING_PRESERVATION_ARTIFACT\t%s\t%s\n' "$_ir_req" "$_ir_artifact" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            continue
        fi
        if ir_is_sha256 "$_ir_hash"; then
            _ir_actual_req_hash=$(ir_hash_file_bounded "$IR_ROOT/$_ir_artifact" "$ACTION_TIMEOUT_SEC" 2>/dev/null) || _ir_actual_req_hash=''
            if [ "$_ir_actual_req_hash" != "$_ir_hash" ]; then
                _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
                printf 'PRESERVATION_HASH_MISMATCH\t%s\t%s\n' "$_ir_req" "$_ir_artifact" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            fi
        else
            _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
        fi
        _ir_actual_req_bytes=$(ir_file_bytes "$IR_ROOT/$_ir_artifact" 2>/dev/null) || _ir_actual_req_bytes=UNKNOWN
        if [ "$_ir_actual_req_bytes" != "$_ir_bytes" ]; then
            _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
            printf 'PRESERVATION_SIZE_MISMATCH\t%s\t%s\n' "$_ir_req" "$_ir_artifact" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/00_case/preservation_results.tsv"

    if [ "$_ir_process_eval_missing" -gt 0 ] || [ "$_ir_process_eval_duplicate" -gt 0 ] || [ "$_ir_process_eval_gap" -gt 0 ]; then
        _ir_semantic_failures=$((_ir_semantic_failures + 1))
        IR_ADVISORY_FAILED=$((IR_ADVISORY_FAILED + 1))
        printf 'stable_process_main_executable_evaluation_failed\n' >&2
    fi
    if [ "$_ir_stable_full_samples" -gt 0 ] && [ "$_ir_hashed_bindings" -eq 0 ]; then
        _ir_semantic_failures=$((_ir_semantic_failures + 1))
        IR_ADVISORY_FAILED=$((IR_ADVISORY_FAILED + 1))
        printf 'full_samples_without_content_binding\n' >&2
    fi
    if [ "${IR_TIER_A_COUNT:-0}" -gt 0 ] && [ "$_ir_full_samples" -eq 0 ] && [ "${IR_SAMPLE_BOUNDED_COUNT:-0}" -eq 0 ]; then
        _ir_semantic_failures=$((_ir_semantic_failures + 1))
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + IR_TIER_A_COUNT))
        printf 'tier_a_without_full_or_bounded_sample\n' >&2
    fi

    printf 'invariant\tresult\tobserved\n' > "$IR_ROOT/00_case/preseal_invariants.tsv"
    _ir_process_invariant=PASS
    [ $((_ir_process_eval_missing + _ir_process_eval_duplicate + _ir_process_eval_gap)) -eq 0 ] || _ir_process_invariant=FAIL
    _ir_sample_invariant=PASS
    [ "$_ir_stable_full_samples" -eq 0 ] || [ "$_ir_hashed_bindings" -gt 0 ] || _ir_sample_invariant=FAIL
    printf 'stable_process_has_main_executable\t%s\tstable=%s_main=%s\n' \
        "$_ir_process_invariant" "$_ir_stable" "$_ir_main" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'full_sample_has_content_binding\t%s\tfull=%s_bindings=%s\n' \
        "$_ir_sample_invariant" "$_ir_stable_full_samples" "$_ir_hashed_bindings" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'artifact_refs_exist\t%s\tmissing_process=%s_missing_main=%s_missing_sample=%s\n' \
        "$([ $((_ir_missing_process_refs + _ir_missing_main_exe_refs + _ir_missing_sample_refs)) -eq 0 ] && printf PASS || printf FAIL)" \
        "$_ir_missing_process_refs" "$_ir_missing_main_exe_refs" "$_ir_missing_sample_refs" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'stable_process_has_one_evaluation\t%s\tmissing=%s_duplicate=%s_gap=%s\n' \
        "$([ $((_ir_process_eval_missing + _ir_process_eval_duplicate + _ir_process_eval_gap)) -eq 0 ] && printf PASS || printf FAIL)" \
        "$_ir_process_eval_missing" "$_ir_process_eval_duplicate" "$_ir_process_eval_gap" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'preservation_requirements_terminal\t%s\trequired=%s_unterminated=%s_bad_ref=%s_duplicate_req=%s_duplicate_result=%s_unknown_result=%s\n' \
        "$([ $((_ir_requirement_unterminated + _ir_requirement_bad_ref + _ir_requirement_duplicate + _ir_result_duplicate + _ir_result_unknown_requirement)) -eq 0 ] && printf PASS || printf FAIL)" \
        "${IR_PRESERVATION_REQUIRED_COUNT:-0}" "$_ir_requirement_unterminated" "$_ir_requirement_bad_ref" \
        "$_ir_requirement_duplicate" "$_ir_result_duplicate" "$_ir_result_unknown_requirement" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'priority_transaction_contract	%s	bad=%s\n' \
        "$([ "${_ir_priority_tx_contract_bad:-0}" -eq 0 ] && printf PASS || printf FAIL)" \
        "${_ir_priority_tx_contract_bad:-0}" >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    ir_record_output 00_case/preseal_invariants.tsv
    ir_record_output 00_case/preservation_results_reconciled.tsv
    _ir_failure_total=$((_ir_missing_process_refs + _ir_missing_main_exe_refs + _ir_missing_sample_refs + _ir_bad_sample_hash + _ir_bad_sample_size + _ir_semantic_failures + _ir_process_eval_missing + _ir_process_eval_duplicate + _ir_process_eval_gap + _ir_requirement_unterminated + _ir_requirement_bad_ref + _ir_requirement_duplicate + _ir_result_duplicate + _ir_result_unknown_requirement + _ir_required_action_missing + _ir_priority_tx_contract_bad))
    if [ "$_ir_failure_total" -gt 0 ]; then
        ir_set_action_status ERROR CROSS_ARTIFACT_INVARIANT_FAILED
        return 1
    fi
    ir_set_action_status SUCCESS CROSS_ARTIFACT_INVARIANTS_VALID
    printf 'stable=%s main=%s full_samples=%s bindings=%s\n' \
        "$_ir_stable" "$_ir_main" "$_ir_full_samples" "$_ir_hashed_bindings"
    return 0
}

ir_write_readme() {
    cat > "$IR_ROOT/README.txt" <<EOF
Linux IR evidence package

release_id: $IR_RELEASE_ID
schema_version: $IR_SCHEMA_VERSION
collection_id: $COLLECTION_ID
case_id: $CASE_ID
asset_label: $ASSET_LABEL
profile: $PROFILE

Trust boundary:
- Files under 01_raw and 03_samples are evidence bytes, not programs to execute.
- Do not execute any binary, script, Python file or ELF found in this package.
- Verify with the trusted workstation analyzer from the matching release bundle.
- evidence_integrity_state.json is the pre-seal host view. The trusted analyzer
  determines final seal_state and transport_state.

Expected commands on the workstation:
  python ir_analyze.py verify <archive.tar.gz> --receipt <archive.receipt.json>
  python ir_analyze.py analyze <archive.tar.gz> --output <new_analysis_directory>
EOF
}

ir_generate_manifest() {
    _ir_manifest_tmp="$IR_ROOT/SHA256SUMS.tmp.$$"
    rm -f -- "$_ir_manifest_tmp" 2>/dev/null || :
    command -v find >/dev/null 2>&1 || return 1
    command -v sha256sum >/dev/null 2>&1 || return 1
    (
        cd -- "$IR_ROOT" || exit 1
        find . -type f ! -name 'SHA256SUMS' ! -name 'SHA256SUMS.tmp.*' \
            -exec sha256sum -- '{}' \;
    ) > "$_ir_manifest_tmp" || return 1
    mv -- "$_ir_manifest_tmp" "$IR_ROOT/SHA256SUMS" || return 1
    IR_PACKAGE_MUTABLE=0
    return 0
}

ir_create_archive_and_receipt() {
    _ir_base=${IR_ROOT##*/}
    _ir_archive="$IR_OUTPUT_PARENT/${_ir_base}.tar.gz"
    _ir_receipt="${_ir_archive}.receipt.json"
    _ir_hash_file="${_ir_archive}.sha256"
    if ! command -v tar >/dev/null 2>&1; then
        printf 'tar unavailable; directory evidence remains at %s\n' "$IR_ROOT" >&2
        return 127
    fi
    (
        cd -- "$IR_OUTPUT_PARENT" || exit 1
        tar -czf "$_ir_archive" -- "$_ir_base"
    ) || return 1
    _ir_archive_hash=$(ir_hash_file "$_ir_archive" 2>/dev/null) || return 1
    _ir_archive_bytes=$(ir_file_bytes "$_ir_archive")
    _ir_state_hash=$(ir_hash_file "$IR_ROOT/00_case/evidence_integrity_state.json" 2>/dev/null) || _ir_state_hash=UNAVAILABLE
    printf '%s  %s\n' "$_ir_archive_hash" "${_ir_archive##*/}" > "$_ir_hash_file"
    cat > "$_ir_receipt" <<EOF
{
  "release_id": "$IR_RELEASE_ID",
  "schema_version": "$IR_SCHEMA_VERSION",
  "collection_id": "$COLLECTION_ID",
  "archive_name": "${_ir_archive##*/}",
  "archive_sha256": "$_ir_archive_hash",
  "archive_bytes": $_ir_archive_bytes,
  "preseal_state_sha256": "$_ir_state_hash",
  "collector_exit_code": $IR_FINAL_EXIT_CODE,
  "preseal_disposition": "$DISPOSITION",
  "acquisition_state": "$ACQUISITION_STATE",
  "sample_state": "$SAMPLE_STATE",
  "seal_state": "PENDING_TRUSTED_ANALYZER",
  "generated_epoch": $(ir_now_epoch)
}
EOF
    IR_ARCHIVE_PATH=$_ir_archive
    IR_RECEIPT_PATH=$_ir_receipt
    IR_ARCHIVE_HASH_PATH=$_ir_hash_file
    return 0
}
