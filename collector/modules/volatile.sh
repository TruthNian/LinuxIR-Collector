ir_process_id() {
    printf '%s_%s_%s\n' "$IR_BOOT_ID_SAFE" "$1" "$2"
}

ir_target_is_temp() {
    case $1 in
        /tmp/*|/var/tmp/*|/dev/shm/*|/run/user/*) return 0 ;;
        *) return 1 ;;
    esac
}

ir_target_is_deleted() {
    case $1 in
        *' (deleted)') return 0 ;;
        *) return 1 ;;
    esac
}

ir_target_is_memfd() {
    case $1 in
        *memfd:*|*/memfd:*) return 0 ;;
        *) return 1 ;;
    esac
}

ir_maps_structural_flags() {
    _ir_msf_file=$1
    IR_MAP_DELETED_EXEC=0
    IR_MAP_MEMFD_EXEC=0
    IR_MAP_RWX_ANON=0
    [ -r "$_ir_msf_file" ] || return 1
    while IFS=' ' read -r _ir_msf_addr _ir_msf_perms _ir_msf_offset _ir_msf_dev _ir_msf_inode _ir_msf_label
    do
        case $_ir_msf_perms in *x*) ;; *) continue ;; esac
        case $_ir_msf_label in
            *memfd:*) IR_MAP_MEMFD_EXEC=1 ;;
            *' (deleted)'*) IR_MAP_DELETED_EXEC=1 ;;
        esac
        case $_ir_msf_perms in
            rwx*|*rwx*)
                case $_ir_msf_label in
                    ''|'[heap]'|'[stack]'|'[anon:'*) IR_MAP_RWX_ANON=1 ;;
                esac
                ;;
        esac
    done < "$_ir_msf_file"
    return 0
}

ir_ioc_match_raw_files() {
    [ "${IR_IOC_COUNT:-0}" -gt 0 ] || return 1
    command -v grep >/dev/null 2>&1 || return 1
    grep -aFf "$IR_ROOT/04_operator_context/iocs.txt" "$@" >/dev/null 2>&1
}

ir_capture_proc_links() {
    _ir_cpl_pid=$1
    _ir_cpl_dir=$2
    for _ir_link in exe cwd root ns_mnt ns_pid ns_net ns_user ns_uts ns_ipc ns_cgroup ns_time
    do
        case $_ir_link in
            ns_*) _ir_src="/proc/$_ir_cpl_pid/ns/${_ir_link#ns_}" ;;
            *) _ir_src="/proc/$_ir_cpl_pid/$_ir_link" ;;
        esac
        _ir_dst="$_ir_cpl_dir/link_${_ir_link}.raw"
        if ir_readlink_raw "$_ir_src" "$_ir_dst"; then
            ir_record_output "${_ir_dst#"$IR_ROOT"/}"
        fi
    done
}

ir_capture_socket_fds_global() {
    _ir_sfg_pid=$1
    _ir_sfg_process_id=$2
    _ir_sfg_count=0
    [ -d "/proc/$_ir_sfg_pid/fd" ] || return 0
    for _ir_fd_path in /proc/"$_ir_sfg_pid"/fd/[0-9]*
    do
        [ -L "$_ir_fd_path" ] || continue
        _ir_sfg_count=$((_ir_sfg_count + 1))
        if [ "$_ir_sfg_count" -gt "$MAX_GLOBAL_FD_SCAN_PER_PROCESS" ]; then
            IR_GLOBAL_FD_BOUNDED=1
            break
        fi
        _ir_fd=${_ir_fd_path##*/}
        _ir_sfg_target=$(readlink -- "$_ir_fd_path" 2>/dev/null) || continue
        case $_ir_sfg_target in
            'socket:['*']')
                _ir_sfg_inode=${_ir_sfg_target#socket:[}
                _ir_sfg_inode=${_ir_sfg_inode%]}
                if ir_is_uint "$_ir_sfg_inode"; then
                    printf '%s\t%s\t%s\t%s\t%s\tSAME_PROCESS_PASS\n' \
                        "$IR_SNAPSHOT_ID" "$_ir_sfg_process_id" "$_ir_sfg_pid" "$_ir_fd" "$_ir_sfg_inode" \
                        >> "$IR_ROOT/01_raw/volatile/socket_fd_observations.tsv"
                fi
                ;;
        esac
    done
}

ir_capture_netns_once() {
    _ir_cno_pid=$1
    _ir_cno_process_id=$2
    _ir_cno_link_file=$3
    [ -r "$_ir_cno_link_file" ] || return 0
    _ir_cno_target=''
    IFS= read -r _ir_cno_target < "$_ir_cno_link_file" || return 0
    case $_ir_cno_target in
        'net:['*']')
            _ir_cno_inode=${_ir_cno_target#net:[}
            _ir_cno_inode=${_ir_cno_inode%]}
            ;;
        *) return 0 ;;
    esac
    ir_is_uint "$_ir_cno_inode" || return 0
    case "$IR_NETNS_SEEN" in *"|$_ir_cno_inode|"*) return 0 ;; esac
    IR_NETNS_SEEN="${IR_NETNS_SEEN}${_ir_cno_inode}|"
    IR_NETNS_COUNT=$((IR_NETNS_COUNT + 1))
    if [ "$IR_NETNS_COUNT" -gt "$MAX_NETNS_COUNT" ]; then
        IR_NETNS_BOUNDED=1
        return 1
    fi
    _ir_cno_rel="01_raw/network/netns/${_ir_cno_inode}"
    _ir_cno_dir="$IR_ROOT/$_ir_cno_rel"
    mkdir -p -- "$_ir_cno_dir" || return 1
    _ir_cno_files=0
    for _ir_cno_name in tcp tcp6 udp udp6 raw raw6 unix route ipv6_route arp dev netlink sockstat sockstat6 protocols
    do
        if ir_safe_copy_if_readable "/proc/$_ir_cno_pid/net/$_ir_cno_name" "$_ir_cno_dir/${_ir_cno_name}.raw"; then
            _ir_cno_files=$((_ir_cno_files + 1))
        fi
    done
    if [ "$_ir_cno_files" -gt 0 ]; then
        _ir_cno_state=SUCCESS
    else
        _ir_cno_state=DENIED
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_SNAPSHOT_ID" "$_ir_cno_inode" "$_ir_cno_process_id" "$_ir_cno_pid" "$_ir_cno_state" "$_ir_cno_rel" \
        >> "$IR_ROOT/01_raw/network/netns_observations.tsv"
    return 0
}

ir_append_candidate() {
    _ir_ac_process_id=$1
    _ir_ac_pid=$2
    _ir_ac_start=$3
    _ir_ac_tier=$4
    _ir_ac_deleted=$5
    _ir_ac_temp=$6
    _ir_ac_memfd=$7
    _ir_ac_map_deleted=$8
    _ir_ac_map_memfd=$9
    shift 9
    _ir_ac_map_rwx=$1
    _ir_ac_ioc=$2

    IR_CANDIDATE_DISCOVERED_COUNT=$((IR_CANDIDATE_DISCOVERED_COUNT + 1))
    _ir_candidate_id="cand_${IR_CANDIDATE_DISCOVERED_COUNT}"
    case $_ir_ac_tier in A) _ir_priority=10 ;; B) _ir_priority=20 ;; *) _ir_priority=90 ;; esac
    [ "$_ir_ac_ioc" -eq 0 ] || _ir_priority=15
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_priority" \
        "$_ir_candidate_id" "$_ir_ac_process_id" "$_ir_ac_pid" "$_ir_ac_start" "$_ir_ac_tier" \
        "$_ir_ac_deleted" "$_ir_ac_temp" "$_ir_ac_memfd" "$_ir_ac_map_deleted" \
        "$_ir_ac_map_memfd" "$_ir_ac_map_rwx" "$_ir_ac_ioc" \
        >> "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv"
    [ "$_ir_ac_tier" = A ] && IR_TIER_A_COUNT=$((IR_TIER_A_COUNT + 1))
    return 0
}

ir_select_candidates() {
    _ir_sc_sorted="$IR_ROOT/02_host_advisory/candidate_discoveries.sorted.tsv"
    printf 'candidate_id\tprocess_id\tpid\tstart_ticks\ttier\tmain_deleted\tmain_temp\tmain_memfd\tmap_deleted_exec\tmap_memfd_exec\tmap_rwx_anon\tioc_match\n' \
        > "$IR_ROOT/02_host_advisory/candidates.tsv"
    printf 'candidate_id\tpriority\tselection_state\treason\n' \
        > "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
    command -v sort >/dev/null 2>&1 || {
        IR_CANDIDATE_BOUNDED=1
        ir_register_gap PROCESS candidate_set SORT_UNAVAILABLE UNSUPPORTED 02_host_advisory/candidate_discoveries.tsv
        return 127
    }
    sort -t "$IR_TAB" -k1,1n -k4,4n "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv" > "$_ir_sc_sorted" || return 1
    while IFS="$IR_TAB" read -r _ir_pri _ir_id _ir_process _ir_pid _ir_start _ir_tier _ir_deleted _ir_temp _ir_memfd _ir_map_deleted _ir_map_memfd _ir_map_rwx _ir_ioc
    do
        [ -n "$_ir_id" ] || continue
        if [ "$_ir_tier" = C ]; then
            printf '%s\t%s\tOBSERVE_ONLY\tSINGLE_ANON_RWX\n' "$_ir_id" "$_ir_pri" \
                >> "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
            continue
        fi
        if [ "$IR_CANDIDATE_COUNT" -ge "$MAX_PRIORITY_PROCESS_COUNT" ]; then
            IR_CANDIDATE_BOUNDED=1
            printf '%s\t%s\tBOUNDED_NOT_SELECTED\tPRIORITY_PROCESS_LIMIT\n' "$_ir_id" "$_ir_pri" \
                >> "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
            ir_register_gap PROCESS "$_ir_id" PRIORITY_PROCESS_LIMIT BOUNDED_COUNT 02_host_advisory/candidate_discoveries.tsv
            continue
        fi
        IR_CANDIDATE_COUNT=$((IR_CANDIDATE_COUNT + 1))
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_id" "$_ir_process" "$_ir_pid" "$_ir_start" "$_ir_tier" "$_ir_deleted" "$_ir_temp" \
            "$_ir_memfd" "$_ir_map_deleted" "$_ir_map_memfd" "$_ir_map_rwx" "$_ir_ioc" \
            >> "$IR_ROOT/02_host_advisory/candidates.tsv"
        printf '%s\t%s\tSELECTED\tSTRUCTURAL_PRIORITY\n' "$_ir_id" "$_ir_pri" \
            >> "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
    done < "$_ir_sc_sorted"
    rm -f -- "$_ir_sc_sorted" 2>/dev/null || :
    return 0
}

# The per-process tree is intentionally captured as ordinary files first.  That
# makes every observation independently inspectable while the process is live
# and ensures a failed optimization can never cost evidence.  Once the snapshot
# is complete, the full tree may be sealed into one uncompressed tar to reduce
# inode/directory-entry pressure in the outer evidence package.  Only the three
# loose files used by cross-artifact contracts remain in-package; every other
# original is atomically relocated to an external recovery tree, never deleted.
ir_process_raw_compaction_state_write() {
    _ir_prcs_state=$1
    _ir_prcs_bundle=$2
    _ir_prcs_source=$3
    _ir_prcs_members=$4
    _ir_prcs_retained=$5
    _ir_prcs_removed=$6
    _ir_prcs_remove_failures=$7
    _ir_prcs_bytes=$8
    _ir_prcs_detail=$9
    _ir_prcs_diag=${10}
    _ir_prcs_recovery_hex=${11}
    _ir_prcs_path="$IR_ROOT/01_raw/volatile/process_raw_compaction.tsv"
    {
        printf 'snapshot_id\toptimization_state\tbundle_format\tbundle_ref\tsource_loose_file_count\tbundle_member_file_count\tretained_loose_file_count\trelocated_loose_file_count\trelocation_failure_count\tbundle_bytes\tdetail\tdiagnostic_ref\trecovery_path_hex\n'
        printf '%s\t%s\tTAR_UNCOMPRESSED\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$IR_SNAPSHOT_ID" "$_ir_prcs_state" "$_ir_prcs_bundle" "$_ir_prcs_source" \
            "$_ir_prcs_members" "$_ir_prcs_retained" "$_ir_prcs_removed" \
            "$_ir_prcs_remove_failures" "$_ir_prcs_bytes" \
            "$_ir_prcs_detail" "$_ir_prcs_diag" "$_ir_prcs_recovery_hex"
    } > "$_ir_prcs_path"
}

ir_process_raw_count_loose_files() {
    _ir_prcr_tree=$1
    _ir_prcr_count=0
    for _ir_prcr_dir in "$_ir_prcr_tree"/*
    do
        [ -d "$_ir_prcr_dir" ] || continue
        _ir_prcr_base=${_ir_prcr_dir##*/}
        case $_ir_prcr_base in ''|*[!0-9_]*) continue ;; esac
        for _ir_prcr_path in "$_ir_prcr_dir"/*
        do
            [ -f "$_ir_prcr_path" ] && _ir_prcr_count=$((_ir_prcr_count + 1))
        done
    done
    printf '%s\n' "$_ir_prcr_count"
}

ir_process_raw_count_bundle_file_members() {
    _ir_prcbm_list=$1
    _ir_prcbm_count=0
    [ -r "$_ir_prcbm_list" ] || return 1
    while IFS= read -r _ir_prcbm_member || [ -n "$_ir_prcbm_member" ]
    do
        case $_ir_prcbm_member in
            ./processes/*/*|processes/*/*)
                case $_ir_prcbm_member in */) : ;; *) _ir_prcbm_count=$((_ir_prcbm_count + 1)) ;; esac
                ;;
        esac
    done < "$_ir_prcbm_list"
    printf '%s\n' "$_ir_prcbm_count"
}

ir_process_raw_tree_disk_bytes() {
    _ir_prtd_tree=$1
    command -v du >/dev/null 2>&1 || return 1
    _ir_prtd_value=$(du -sk -- "$_ir_prtd_tree" 2>/dev/null) || \
        _ir_prtd_value=$(du -sk "$_ir_prtd_tree" 2>/dev/null) || return 1
    set -- $_ir_prtd_value
    ir_is_uint "${1-}" || return 1
    printf '%s\n' $((${1} * 1024))
}

ir_process_raw_relocate_redundant_loose_files() {
    _ir_prr_tree=$1
    _ir_prr_survivors=$2
    IR_PROCESS_RAW_REMOVED_COUNT=0
    IR_PROCESS_RAW_REMOVE_FAILURES=0
    _ir_prr_recovery=$3
    : > "$_ir_prr_survivors" || return 1
    mkdir -p -- "$_ir_prr_recovery" || return 1
    for _ir_prr_dir in "$_ir_prr_tree"/*
    do
        [ -d "$_ir_prr_dir" ] || continue
        _ir_prr_base=${_ir_prr_dir##*/}
        case $_ir_prr_base in ''|*[!0-9_]*) continue ;; esac
        _ir_prr_recovery_dir="$_ir_prr_recovery/$_ir_prr_base"
        mkdir -p -- "$_ir_prr_recovery_dir" || return 1
        for _ir_prr_path in "$_ir_prr_dir"/*
        do
            [ -f "$_ir_prr_path" ] || continue
            _ir_prr_name=${_ir_prr_path##*/}
            case $_ir_prr_name in status.raw|cmdline.raw|link_exe.raw) continue ;; esac
            _ir_prr_destination="$_ir_prr_recovery_dir/$_ir_prr_name"
            if [ ! -e "$_ir_prr_destination" ] && \
               mv -- "$_ir_prr_path" "$_ir_prr_destination" 2>/dev/null && \
               [ ! -e "$_ir_prr_path" ] && [ -f "$_ir_prr_destination" ]; then
                IR_PROCESS_RAW_REMOVED_COUNT=$((IR_PROCESS_RAW_REMOVED_COUNT + 1))
            else
                IR_PROCESS_RAW_REMOVE_FAILURES=$((IR_PROCESS_RAW_REMOVE_FAILURES + 1))
                printf '%s\n' "${_ir_prr_path#"$IR_ROOT"/}" >> "$_ir_prr_survivors" || return 1
            fi
        done
    done
}

ir_process_raw_reconcile_artifact_refs() {
    _ir_prar_refs="$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
    _ir_prar_tmp="${_ir_prar_refs}.tmp.$$"
    : > "$_ir_prar_tmp" || return 1
    if [ -r "$_ir_prar_refs" ]; then
        while IFS= read -r _ir_prar_ref || [ -n "$_ir_prar_ref" ]
        do
            [ -n "$_ir_prar_ref" ] || continue
            case $_ir_prar_ref in
                01_raw/volatile/processes/*)
                    _ir_prar_name=${_ir_prar_ref##*/}
                    case $_ir_prar_name in
                        status.raw|cmdline.raw|link_exe.raw) : ;;
                        *) continue ;;
                    esac
                    [ -f "$IR_ROOT/$_ir_prar_ref" ] || continue
                    ;;
            esac
            printf '%s\n' "$_ir_prar_ref" >> "$_ir_prar_tmp" || {
                rm -f -- "$_ir_prar_tmp" 2>/dev/null || :
                return 1
            }
        done < "$_ir_prar_refs"
    fi
    mv -- "$_ir_prar_tmp" "$_ir_prar_refs" || {
        rm -f -- "$_ir_prar_tmp" 2>/dev/null || :
        return 1
    }
    IR_ACTION_OUTPUT_COUNT=0
    while IFS= read -r _ir_prar_ref || [ -n "$_ir_prar_ref" ]
    do
        [ -n "$_ir_prar_ref" ] && IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
    done < "$_ir_prar_refs"
    return 0
}

ir_compact_process_raw_tree() {
    _ir_prc_tree="$IR_ROOT/01_raw/volatile/processes"
    _ir_prc_parent="$IR_ROOT/01_raw/volatile"
    _ir_prc_bundle_rel=01_raw/volatile/process_raw_full.tar
    _ir_prc_bundle="$IR_ROOT/$_ir_prc_bundle_rel"
    _ir_prc_tmp="${_ir_prc_bundle}.tmp.$$"
    _ir_prc_create_err="$IR_CURRENT_ACTION_DIR/process_raw_bundle_create.stderr.raw"
    _ir_prc_verify_out="$IR_CURRENT_ACTION_DIR/process_raw_bundle_verify.members.raw"
    _ir_prc_verify_err="$IR_CURRENT_ACTION_DIR/process_raw_bundle_verify.stderr.raw"
    _ir_prc_compare_out="$IR_CURRENT_ACTION_DIR/process_raw_bundle_compare.stdout.raw"
    _ir_prc_compare_err="$IR_CURRENT_ACTION_DIR/process_raw_bundle_compare.stderr.raw"
    _ir_prc_survivors="$IR_CURRENT_ACTION_DIR/process_raw_cleanup_survivors.refs.raw"
    _ir_prc_recovery_root=${IR_PROCESS_RAW_RECOVERY_ROOT:-${IR_ROOT}.process_raw_recovery}
    _ir_prc_recovery_tree="$_ir_prc_recovery_root/01_raw/volatile/processes"
    _ir_prc_state=FAILED
    _ir_prc_detail=NOT_ATTEMPTED
    _ir_prc_diag=NONE
    _ir_prc_bundle_ref=NONE
    _ir_prc_bundle_bytes=0
    _ir_prc_temp_bytes=0
    _ir_prc_removed=0
    _ir_prc_remove_failures=0
    _ir_prc_retained=UNKNOWN
    _ir_prc_source=UNKNOWN
    _ir_prc_members=UNKNOWN
    _ir_prc_recovery_hex=NONE
    rm -f -- "$_ir_prc_tmp" "$_ir_prc_create_err" "$_ir_prc_verify_out" \
        "$_ir_prc_verify_err" "$_ir_prc_compare_out" "$_ir_prc_compare_err" \
        "$_ir_prc_survivors" 2>/dev/null || :

    while :
    do
        if [ ! -d "$_ir_prc_tree" ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=PROCESS_RAW_TREE_UNAVAILABLE
            break
        fi
        if ! command -v tar >/dev/null 2>&1; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=TAR_UNAVAILABLE
            break
        fi
        if [ "${NO_ARCHIVE:-0}" -eq 1 ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=DIRECTORY_ONLY_MODE_PRESERVES_LOOSE_FILES
            break
        fi
        if [ -e "$_ir_prc_recovery_root" ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=RECOVERY_PATH_ALREADY_EXISTS
            break
        fi
        _ir_prc_source=$(ir_process_raw_count_loose_files "$_ir_prc_tree" 2>/dev/null) || _ir_prc_source=UNKNOWN
        if ! ir_is_uint "$_ir_prc_source"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=SOURCE_FILE_COUNT_FAILED
            break
        fi
        if [ "$_ir_prc_source" -eq 0 ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=NO_PROCESS_RAW_FILES
            break
        fi
        _ir_prc_tree_bytes=$(ir_process_raw_tree_disk_bytes "$_ir_prc_tree" 2>/dev/null) || _ir_prc_tree_bytes=UNKNOWN
        if ! ir_is_uint "$_ir_prc_tree_bytes" || \
           { [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
             ! ir_remaining_evidence_budget >/dev/null 2>&1; }; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=TEMP_BUNDLE_BUDGET_UNMEASURABLE
            break
        fi
        # The tar limit is derived from the already captured tree rather than
        # reusing the whole-package budget. Allocated source bytes plus one KiB
        # per member safely covers tar headers/alignment; the final +1 avoids
        # treating an exact successful bound as truncation.
        _ir_prc_limit=$((_ir_prc_tree_bytes + (_ir_prc_source * 1024) + 1048576 + 1))
        if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
           [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
            _ir_prc_state=BOUNDED_BYTES
            _ir_prc_detail=TEMP_BUNDLE_WOULD_EXCEED_RAW_BUDGET
            break
        fi
        if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ]; then
            [ "$_ir_prc_limit" -le "$IR_EVIDENCE_REMAINING_BYTES" ] || \
                _ir_prc_limit=$IR_EVIDENCE_REMAINING_BYTES
        fi
        _ir_prc_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_prc_remaining=0
        if [ "$_ir_prc_remaining" -le 6 ]; then
            _ir_prc_state=BOUNDED_TIME
            _ir_prc_detail=INSUFFICIENT_ACTION_TIME
            break
        fi
        _ir_prc_timeout=$((_ir_prc_remaining - 5))
        if ir_run_bounded_command "$_ir_prc_timeout" "$_ir_prc_limit" \
            "$_ir_prc_tmp" "$_ir_prc_create_err" \
            tar -cf - -C "$_ir_prc_parent" ./processes; then
            _ir_prc_create_rc=0
        else
            _ir_prc_create_rc=$?
        fi
        case $_ir_prc_create_rc in
            0) : ;;
            124) _ir_prc_state=BOUNDED_TIME; _ir_prc_detail=TAR_CREATE_TIMEOUT; break ;;
            125) _ir_prc_state=BOUNDED_BYTES; _ir_prc_detail=TAR_CREATE_OUTPUT_LIMIT; break ;;
            *) _ir_prc_state=FAILED; _ir_prc_detail=TAR_CREATE_FAILED; break ;;
        esac
        if [ ! -s "$_ir_prc_tmp" ]; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TAR_CREATE_EMPTY
            break
        fi
        _ir_prc_temp_bytes=$(ir_file_bytes "$_ir_prc_tmp" 2>/dev/null) || _ir_prc_temp_bytes=UNKNOWN
        if ! ir_is_uint "$_ir_prc_temp_bytes"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TEMP_BUNDLE_SIZE_UNMEASURABLE
            break
        fi
        if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
           ! ir_evidence_budget_postwrite_check; then
            _ir_prc_state=BOUNDED_BYTES
            _ir_prc_detail=TEMP_BUNDLE_${IR_EVIDENCE_POSTWRITE_STATE:-BUDGET_VIOLATION}
            break
        fi
        _ir_prc_verify_limit=$((_ir_prc_source * 512 + 1048576 + 1))
        _ir_prc_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_prc_remaining=0
        if [ "$_ir_prc_remaining" -le 4 ]; then
            _ir_prc_state=BOUNDED_TIME
            _ir_prc_detail=VERIFY_TIME_UNAVAILABLE
            break
        fi
        _ir_prc_timeout=$((_ir_prc_remaining - 3))
        if ir_run_bounded_command "$_ir_prc_timeout" "$_ir_prc_verify_limit" \
            "$_ir_prc_verify_out" "$_ir_prc_verify_err" tar -tf "$_ir_prc_tmp"; then
            _ir_prc_verify_rc=0
        else
            _ir_prc_verify_rc=$?
        fi
        case $_ir_prc_verify_rc in
            0) : ;;
            124) _ir_prc_state=BOUNDED_TIME; _ir_prc_detail=TAR_VERIFY_TIMEOUT; break ;;
            125) _ir_prc_state=BOUNDED_BYTES; _ir_prc_detail=TAR_VERIFY_OUTPUT_LIMIT; break ;;
            *) _ir_prc_state=FAILED; _ir_prc_detail=TAR_VERIFY_FAILED; break ;;
        esac
        _ir_prc_members=$(ir_process_raw_count_bundle_file_members "$_ir_prc_verify_out" 2>/dev/null) || _ir_prc_members=UNKNOWN
        if ! ir_is_uint "$_ir_prc_members"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TAR_MEMBER_COUNT_FAILED
            break
        fi
        if [ "$_ir_prc_members" -ne "$_ir_prc_source" ]; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TAR_MEMBER_COUNT_MISMATCH
            break
        fi
        # Listing the archive is not enough to justify deleting originals.
        # A functional tar compare must confirm metadata and payload equality.
        # Implementations without compare support simply keep all loose files.
        _ir_prc_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_prc_remaining=0
        if [ "$_ir_prc_remaining" -le 2 ]; then
            _ir_prc_state=BOUNDED_TIME
            _ir_prc_detail=CONTENT_COMPARE_TIME_UNAVAILABLE
            break
        fi
        _ir_prc_timeout=$((_ir_prc_remaining - 1))
        if ir_run_bounded_command "$_ir_prc_timeout" "$_ir_prc_verify_limit" \
            "$_ir_prc_compare_out" "$_ir_prc_compare_err" \
            tar -df "$_ir_prc_tmp" -C "$_ir_prc_parent" ./processes; then
            _ir_prc_compare_rc=0
        else
            _ir_prc_compare_rc=$?
        fi
        case $_ir_prc_compare_rc in
            0) : ;;
            124) _ir_prc_state=BOUNDED_TIME; _ir_prc_detail=TAR_CONTENT_COMPARE_TIMEOUT; break ;;
            125) _ir_prc_state=BOUNDED_BYTES; _ir_prc_detail=TAR_CONTENT_COMPARE_OUTPUT_LIMIT; break ;;
            *) _ir_prc_state=SKIPPED; _ir_prc_detail=TAR_CONTENT_COMPARE_FAILED_OR_UNSUPPORTED; break ;;
        esac
        if ! mv -- "$_ir_prc_tmp" "$_ir_prc_bundle"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=BUNDLE_PUBLISH_FAILED
            break
        fi
        _ir_prc_bundle_ref=$_ir_prc_bundle_rel
        _ir_prc_bundle_bytes=$_ir_prc_temp_bytes
        ir_record_output "$_ir_prc_bundle_rel"
        if ! ir_process_raw_reconcile_artifact_refs; then
            _ir_prc_state=PARTIAL
            _ir_prc_detail=ARTIFACT_REF_RECONCILIATION_FAILED
            break
        fi
        _ir_prc_recovery_hex=$(ir_path_hex "$_ir_prc_recovery_root" 2>/dev/null) || _ir_prc_recovery_hex=UNAVAILABLE
        if ! ir_process_raw_relocate_redundant_loose_files \
            "$_ir_prc_tree" "$_ir_prc_survivors" "$_ir_prc_recovery_tree"; then
            _ir_prc_state=PARTIAL
            _ir_prc_detail=LOOSE_RELOCATION_LEDGER_FAILED
            break
        fi
        _ir_prc_removed=$IR_PROCESS_RAW_REMOVED_COUNT
        _ir_prc_remove_failures=$IR_PROCESS_RAW_REMOVE_FAILURES
        if [ -s "$_ir_prc_survivors" ]; then
            while IFS= read -r _ir_prc_survivor || [ -n "$_ir_prc_survivor" ]
            do
                [ -n "$_ir_prc_survivor" ] && ir_record_output "$_ir_prc_survivor"
            done < "$_ir_prc_survivors"
            ir_record_output "${_ir_prc_survivors#"$IR_ROOT"/}"
        else
            rm -f -- "$_ir_prc_survivors" 2>/dev/null || :
        fi
        _ir_prc_retained=$(ir_process_raw_count_loose_files "$_ir_prc_tree" 2>/dev/null) || _ir_prc_retained=UNKNOWN
        if ! ir_is_uint "$_ir_prc_retained" || \
           [ $((_ir_prc_removed + _ir_prc_retained)) -ne "$_ir_prc_source" ]; then
            _ir_prc_state=PARTIAL
            _ir_prc_detail=LOOSE_FILE_ACCOUNTING_MISMATCH
        elif [ "$_ir_prc_remove_failures" -eq 0 ]; then
            _ir_prc_state=COMPLETE
            _ir_prc_detail=BUNDLE_VALIDATED_EXTERNAL_RECOVERY_RETAINED
        else
            _ir_prc_state=PARTIAL
            _ir_prc_detail=LOOSE_RELOCATION_PARTIAL
        fi
        break
    done

    rm -f -- "$_ir_prc_tmp" "$_ir_prc_verify_out" 2>/dev/null || :
    if [ -s "$_ir_prc_create_err" ]; then
        _ir_prc_diag=${_ir_prc_create_err#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_diag"
    else
        rm -f -- "$_ir_prc_create_err" 2>/dev/null || :
    fi
    if [ -s "$_ir_prc_verify_err" ]; then
        _ir_prc_verify_diag=${_ir_prc_verify_err#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_verify_diag"
        if [ "$_ir_prc_diag" = NONE ]; then
            _ir_prc_diag=$_ir_prc_verify_diag
        else
            _ir_prc_diag=MULTIPLE_DIAGNOSTICS_IN_ACTION_DIR
        fi
    else
        rm -f -- "$_ir_prc_verify_err" 2>/dev/null || :
    fi
    if [ -s "$_ir_prc_compare_out" ]; then
        _ir_prc_compare_out_diag=${_ir_prc_compare_out#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_compare_out_diag"
        [ "$_ir_prc_diag" = NONE ] && _ir_prc_diag=$_ir_prc_compare_out_diag || _ir_prc_diag=MULTIPLE_DIAGNOSTICS_IN_ACTION_DIR
    else
        rm -f -- "$_ir_prc_compare_out" 2>/dev/null || :
    fi
    if [ -s "$_ir_prc_compare_err" ]; then
        _ir_prc_compare_err_diag=${_ir_prc_compare_err#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_compare_err_diag"
        [ "$_ir_prc_diag" = NONE ] && _ir_prc_diag=$_ir_prc_compare_err_diag || _ir_prc_diag=MULTIPLE_DIAGNOSTICS_IN_ACTION_DIR
    else
        rm -f -- "$_ir_prc_compare_err" 2>/dev/null || :
    fi
    ir_process_raw_compaction_state_write \
        "$_ir_prc_state" "$_ir_prc_bundle_ref" "$_ir_prc_source" "$_ir_prc_members" \
        "$_ir_prc_retained" "$_ir_prc_removed" "$_ir_prc_remove_failures" \
        "$_ir_prc_bundle_bytes" "$_ir_prc_detail" "$_ir_prc_diag" "$_ir_prc_recovery_hex"
    ir_record_output 01_raw/volatile/process_raw_compaction.tsv
    return 0
}

module_core_proc_snapshot() {
    IR_SNAPSHOT_ID="snap_$(ir_now_epoch)_$(ir_monotonic_ns)"
    IR_PROCESS_COUNT=0
    IR_STABLE_PROCESS_COUNT=0
    IR_MAIN_EXE_OBSERVATION_COUNT=0
    IR_CANDIDATE_COUNT=0
    IR_CANDIDATE_DISCOVERED_COUNT=0
    IR_CANDIDATE_BOUNDED=0
    IR_GLOBAL_FD_BOUNDED=0
    IR_NETNS_COUNT=0
    IR_NETNS_BOUNDED=0
    IR_NETNS_SEEN='|'

    printf 'snapshot_id\tboot_id\tpid\tstart_ticks_pre\tstart_ticks_post\tidentity_state\traw_dir_ref\n' \
        > "$IR_ROOT/01_raw/volatile/process_observations.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tfd\tsocket_inode\ttemporal_quality\n' \
        > "$IR_ROOT/01_raw/volatile/socket_fd_observations.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tlocator_kind\tdev\tinode\tsize\tmtime_epoch\tmode_hex\tdeleted\ttemp_path\tmemfd\tidentity_state\ttarget_raw_ref\ttarget_path_hex\n' \
        > "$IR_ROOT/01_raw/volatile/main_executable_observations.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tprovider\tstrength\tobservation_state\ttarget_raw_ref\n' \
        > "$IR_ROOT/01_raw/volatile/main_executable_identity_providers.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tstart_ticks\tidentity_state\tevaluation_state\treason\traw_ref\n' \
        > "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
    : > "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv"
    printf 'snapshot_id\tnetns_inode\trepresentative_process_id\trepresentative_pid\tstate\traw_dir_ref\n' \
        > "$IR_ROOT/01_raw/network/netns_observations.tsv"

    for _ir_proc_dir in /proc/[0-9]*
    do
        if ir_action_time_exceeded || ir_global_time_exceeded; then
            ir_set_action_status BOUNDED_TIME PROC_SNAPSHOT_DEADLINE
            break
        fi
        [ -d "$_ir_proc_dir" ] || continue
        _ir_pid=${_ir_proc_dir##*/}
        ir_is_uint "$_ir_pid" || continue
        IR_PROCESS_COUNT=$((IR_PROCESS_COUNT + 1))
        if [ "$IR_PROCESS_COUNT" -gt "$MAX_PROCESS_COUNT" ]; then
            ir_set_action_status BOUNDED_COUNT PROCESS_COUNT_LIMIT
            break
        fi

        _ir_start_pre=$(ir_proc_start_ticks "$_ir_pid" 2>/dev/null) || continue
        _ir_process_id=$(ir_process_id "$_ir_pid" "$_ir_start_pre")
        _ir_raw_rel="01_raw/volatile/processes/${_ir_pid}_${_ir_start_pre}"
        _ir_raw_dir="$IR_ROOT/$_ir_raw_rel"
        mkdir -p -- "$_ir_raw_dir" || {
            IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
            continue
        }

        for _ir_proc_file in stat status cmdline cgroup loginuid sessionid comm schedstat io limits
        do
            ir_safe_copy_if_readable "/proc/$_ir_pid/$_ir_proc_file" "$_ir_raw_dir/${_ir_proc_file}.raw" || :
        done
        ir_capture_proc_links "$_ir_pid" "$_ir_raw_dir"
        ir_capture_netns_once "$_ir_pid" "$_ir_process_id" "$_ir_raw_dir/link_ns_net.raw" || :

        _ir_target=''
        [ -r "$_ir_raw_dir/link_exe.raw" ] && IFS= read -r _ir_target < "$_ir_raw_dir/link_exe.raw" || :
        _ir_target_hex=$(ir_file_hex "$_ir_raw_dir/link_exe.raw" 2>/dev/null) || _ir_target_hex=UNAVAILABLE
        _ir_deleted=0
        _ir_temp=0
        _ir_memfd=0
        ir_target_is_deleted "$_ir_target" && _ir_deleted=1
        ir_target_is_temp "$_ir_target" && _ir_temp=1
        ir_target_is_memfd "$_ir_target" && _ir_memfd=1

        _ir_exe_dev=UNKNOWN
        _ir_exe_inode=UNKNOWN
        _ir_exe_size=UNKNOWN
        _ir_exe_mtime=UNKNOWN
        _ir_exe_mode=UNKNOWN
        _ir_exe_provider=NONE
        _ir_exe_strength=UNKNOWN
        _ir_exe_observation_state=UNAVAILABLE
        _ir_exe_identity=$(ir_file_identity "/proc/$_ir_pid/exe" 2>/dev/null) || _ir_exe_identity=''
        if [ -n "$_ir_exe_identity" ] && ir_identity_decode "$_ir_exe_identity"; then
            _ir_exe_dev=$(ir_nonempty_or "$IR_IDENTITY_DEV" UNKNOWN)
            _ir_exe_inode=$(ir_nonempty_or "$IR_IDENTITY_INODE" UNKNOWN)
            _ir_exe_size=$(ir_nonempty_or "$IR_IDENTITY_SIZE" UNKNOWN)
            _ir_exe_mtime=$(ir_nonempty_or "$IR_IDENTITY_MTIME" UNKNOWN)
            _ir_exe_mode=$(ir_nonempty_or "$IR_IDENTITY_MODE" UNKNOWN)
            _ir_exe_provider=$IR_IDENTITY_PROVIDER
            _ir_exe_strength=$IR_IDENTITY_STRENGTH
            case $_ir_exe_strength in
                STRONG|CONTENT_STRONG) _ir_exe_observation_state=STRONG_IDENTITY ;;
                WEAK) _ir_exe_observation_state=WEAK_IDENTITY ;;
                *) _ir_exe_observation_state=LOCATOR_ONLY ;;
            esac
        elif [ -n "$_ir_target" ]; then
            # A kernel-provided /proc/PID/exe target is still an executable
            # observation when filesystem metadata tools are absent.  It is a
            # locator-only observation and is explicitly not promoted to a
            # strong inode identity.
            _ir_exe_provider=PROC_EXE_READLINK
            _ir_exe_strength=LOCATOR_ONLY
            _ir_exe_observation_state=LOCATOR_ONLY
        fi

        _ir_map_deleted=0
        _ir_map_memfd=0
        _ir_map_rwx=0
        if [ -r "/proc/$_ir_pid/maps" ]; then
            ir_maps_structural_flags "/proc/$_ir_pid/maps" || :
            _ir_map_deleted=$IR_MAP_DELETED_EXEC
            _ir_map_memfd=$IR_MAP_MEMFD_EXEC
            _ir_map_rwx=$IR_MAP_RWX_ANON
        fi

        _ir_ioc=0
        ir_ioc_match_raw_files "$_ir_raw_dir/cmdline.raw" "$_ir_raw_dir/link_exe.raw" && _ir_ioc=1

        ir_capture_socket_fds_global "$_ir_pid" "$_ir_process_id"
        _ir_start_post=$(ir_proc_start_ticks "$_ir_pid" 2>/dev/null) || _ir_start_post=0
        if [ "$_ir_start_pre" = "$_ir_start_post" ]; then
            _ir_identity=STABLE
            IR_STABLE_PROCESS_COUNT=$((IR_STABLE_PROCESS_COUNT + 1))
        else
            _ir_identity=CHANGED
        fi

        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$IR_SNAPSHOT_ID" "$IR_BOOT_ID_SAFE" "$_ir_pid" "$_ir_start_pre" "$_ir_start_post" \
            "$_ir_identity" "$_ir_raw_rel" >> "$IR_ROOT/01_raw/volatile/process_observations.tsv"

        if [ -n "$_ir_target" ] && [ "$_ir_exe_provider" != NONE ]; then
            IR_MAIN_EXE_OBSERVATION_COUNT=$((IR_MAIN_EXE_OBSERVATION_COUNT + 1))
            printf '%s\t%s\t%s\tPROC_EXE\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_exe_dev" "$_ir_exe_inode" "$_ir_exe_size" \
                "$_ir_exe_mtime" "$_ir_exe_mode" "$_ir_deleted" "$_ir_temp" "$_ir_memfd" "$_ir_identity" \
                "$_ir_raw_rel/link_exe.raw" "$_ir_target_hex" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_observations.tsv"
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_exe_provider" \
                "$_ir_exe_strength" "$_ir_exe_observation_state" "$_ir_raw_rel/link_exe.raw" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_identity_providers.tsv"
            case $_ir_exe_observation_state in
                STRONG_IDENTITY) _ir_exe_eval_reason=PROC_EXE_STRONG_IDENTITY ;;
                WEAK_IDENTITY) _ir_exe_eval_reason=PROC_EXE_WEAK_IDENTITY ;;
                *) _ir_exe_eval_reason=PROC_EXE_LOCATOR_ONLY ;;
            esac
            printf '%s\t%s\t%s\t%s\t%s\tOBSERVED\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_start_pre" "$_ir_identity" \
                "$_ir_exe_eval_reason" "$_ir_raw_rel/link_exe.raw" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
        else
            _ir_eval_reason=DENIED_OR_RACED
            if [ -r "$_ir_raw_dir/status.raw" ]; then
                _ir_proc_state=$(sed -n 's/^State:[[:space:]]*\([A-Za-z]\).*/\1/p' "$_ir_raw_dir/status.raw" 2>/dev/null | head -n 1)
                [ "$_ir_proc_state" = Z ] && _ir_eval_reason=EXPECTED_NONE_ZOMBIE
            fi
            _ir_cmd_bytes=$(ir_file_bytes "$_ir_raw_dir/cmdline.raw" 2>/dev/null) || _ir_cmd_bytes=0
            _ir_ppid=$(sed -n 's/^PPid:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$_ir_raw_dir/status.raw" 2>/dev/null | head -n 1)
            if [ "$_ir_cmd_bytes" -eq 0 ] && { [ "$_ir_pid" = 2 ] || [ "${_ir_ppid:-0}" = 2 ]; }; then
                _ir_eval_reason=EXPECTED_NONE_KERNEL_THREAD
            fi
            case $_ir_eval_reason in EXPECTED_NONE_*) _ir_eval_state=EXPECTED_NONE ;; *) _ir_eval_state=GAP; ir_register_gap PROCESS "$_ir_process_id" MAIN_EXE_UNAVAILABLE INCOMPLETE "$_ir_raw_rel" ;; esac
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_start_pre" "$_ir_identity" \
                "$_ir_eval_state" "$_ir_eval_reason" "$_ir_raw_rel" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
        fi

        _ir_tier=''
        if [ "$_ir_deleted" -eq 1 ] || [ "$_ir_temp" -eq 1 ] || [ "$_ir_memfd" -eq 1 ]; then
            _ir_tier=A
        elif [ "$_ir_map_deleted" -eq 1 ] || [ "$_ir_map_memfd" -eq 1 ] || [ "$_ir_ioc" -eq 1 ]; then
            _ir_tier=B
        elif [ "$_ir_map_rwx" -eq 1 ]; then
            _ir_tier=C
        fi
        if [ -n "$_ir_tier" ] && [ "$_ir_identity" = STABLE ]; then
            ir_append_candidate "$_ir_process_id" "$_ir_pid" "$_ir_start_pre" "$_ir_tier" \
                "$_ir_deleted" "$_ir_temp" "$_ir_memfd" "$_ir_map_deleted" "$_ir_map_memfd" "$_ir_map_rwx" "$_ir_ioc" || :
        fi
    done

    ir_select_candidates || IR_CANDIDATE_BOUNDED=1
    ir_compact_process_raw_tree || :

    ir_record_output 01_raw/volatile/process_observations.tsv
    ir_record_output 01_raw/volatile/socket_fd_observations.tsv
    ir_record_output 01_raw/volatile/main_executable_observations.tsv
    ir_record_output 01_raw/volatile/main_executable_identity_providers.tsv
    ir_record_output 01_raw/volatile/main_executable_evaluations.tsv
    ir_record_output 02_host_advisory/candidate_discoveries.tsv
    ir_record_output 02_host_advisory/candidates.tsv
    ir_record_output 02_host_advisory/candidate_selection.tsv
    ir_record_output 01_raw/network/netns_observations.tsv

    if [ "$IR_PROCESS_COUNT" -eq 0 ]; then
        ir_set_action_status ERROR NO_NUMERIC_PROC_ENTRIES
        return 1
    fi
    _ir_proc_eval_gaps=0
    while IFS="$IR_TAB" read -r _ir_esnap _ir_epid _ir_epn _ir_estart _ir_eidentity _ir_estate _ir_ereason _ir_eref
    do
        [ "$_ir_esnap" = snapshot_id ] && continue
        [ "$_ir_eidentity" = STABLE ] && [ "$_ir_estate" = GAP ] && _ir_proc_eval_gaps=$((_ir_proc_eval_gaps + 1))
    done < "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
    if [ "$_ir_proc_eval_gaps" -gt 0 ]; then
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
        [ -n "$IR_ACTION_STATUS" ] || ir_set_action_status PARTIAL MAIN_EXE_EVALUATION_GAPS
    fi
    if [ -n "$IR_ACTION_STATUS" ]; then
        :
    elif [ "$IR_CANDIDATE_BOUNDED" -eq 1 ] || [ "$IR_GLOBAL_FD_BOUNDED" -eq 1 ] || [ "$IR_NETNS_BOUNDED" -eq 1 ]; then
        ir_set_action_status BOUNDED_COUNT PRIORITY_OR_FD_LIMIT
    fi
    [ -n "$IR_ACTION_STATUS" ] || ir_set_action_status SUCCESS PROC_SNAPSHOT_VALIDATED
    printf 'processes=%s stable=%s main_exe=%s candidates=%s tier_a=%s\n' \
        "$IR_PROCESS_COUNT" "$IR_STABLE_PROCESS_COUNT" "$IR_MAIN_EXE_OBSERVATION_COUNT" \
        "$IR_CANDIDATE_COUNT/$IR_CANDIDATE_DISCOVERED_COUNT" "$IR_TIER_A_COUNT"
    return 0
}
