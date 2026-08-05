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
        _ir_stat_identity=$(ir_stat_identity "/proc/$_ir_pid/exe" 2>/dev/null) || _ir_stat_identity=''
        if [ -n "$_ir_stat_identity" ]; then
            _ir_saved_ifs=$IFS
            IFS=:
            set -- $_ir_stat_identity
            IFS=$_ir_saved_ifs
            _ir_exe_dev=$(ir_nonempty_or "${1-}" UNKNOWN)
            _ir_exe_inode=$(ir_nonempty_or "${2-}" UNKNOWN)
            _ir_exe_size=$(ir_nonempty_or "${3-}" UNKNOWN)
            _ir_exe_mtime=$(ir_nonempty_or "${4-}" UNKNOWN)
            _ir_exe_mode=$(ir_nonempty_or "${5-}" UNKNOWN)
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

        if [ -n "$_ir_target" ] && [ "$_ir_exe_inode" != UNKNOWN ]; then
            IR_MAIN_EXE_OBSERVATION_COUNT=$((IR_MAIN_EXE_OBSERVATION_COUNT + 1))
            printf '%s\t%s\t%s\tPROC_EXE\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_exe_dev" "$_ir_exe_inode" "$_ir_exe_size" \
                "$_ir_exe_mtime" "$_ir_exe_mode" "$_ir_deleted" "$_ir_temp" "$_ir_memfd" "$_ir_identity" \
                "$_ir_raw_rel/link_exe.raw" "$_ir_target_hex" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_observations.tsv"
            printf '%s\t%s\t%s\t%s\t%s\tOBSERVED\tPROC_EXE_READABLE\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_start_pre" "$_ir_identity" \
                "$_ir_raw_rel/link_exe.raw" >> "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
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

    ir_record_output 01_raw/volatile/process_observations.tsv
    ir_record_output 01_raw/volatile/socket_fd_observations.tsv
    ir_record_output 01_raw/volatile/main_executable_observations.tsv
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
