module_accounts_baseline() {
    _ir_account_ok=0
    _ir_account_fail=0
    _ir_account_identity_weak=0
    _ir_account_identity_changed=0
    IR_ACCOUNT_BOUNDED=0
    for _ir_pair in \
        'passwd:/etc/passwd' \
        'group:/etc/group' \
        'login_defs:/etc/login.defs' \
        'shells:/etc/shells' \
        'nsswitch:/etc/nsswitch.conf' \
        'pam_common_auth:/etc/pam.d/common-auth' \
        'pam_system_auth:/etc/pam.d/system-auth' \
        'sudoers:/etc/sudoers' \
        'ssh_config:/etc/ssh/ssh_config' \
        'sshd_config:/etc/ssh/sshd_config'
    do
        _ir_name=${_ir_pair%%:*}
        _ir_path=${_ir_pair#*:}
        if ir_capture_bounded_file "$_ir_path" "$IR_ROOT/01_raw/accounts/${_ir_name}.raw" "$MAX_CONFIG_FILE_BYTES"; then
            _ir_rc=0
        else
            _ir_rc=$?
        fi
        case $_ir_rc in
            0|4) [ "$_ir_rc" -eq 0 ] && _ir_account_ok=$((_ir_account_ok + 1)) ;;
            "$IR_CAPTURE_RC_WEAK_IDENTITY")
                _ir_account_ok=$((_ir_account_ok + 1))
                _ir_account_identity_weak=$((_ir_account_identity_weak + 1))
                ;;
            "$IR_CAPTURE_RC_CHANGED_DURING_READ")
                _ir_account_ok=$((_ir_account_ok + 1))
                _ir_account_identity_changed=$((_ir_account_identity_changed + 1))
                ;;
            125)
                _ir_account_ok=$((_ir_account_ok + 1))
                IR_ACCOUNT_BOUNDED=1
                case ${IR_LAST_CAPTURE_IDENTITY_STATE:-NOT_EVALUATED} in
                    WEAKLY_OBSERVED) _ir_account_identity_weak=$((_ir_account_identity_weak + 1)) ;;
                    CHANGED_DURING_READ) _ir_account_identity_changed=$((_ir_account_identity_changed + 1)) ;;
                esac
                ;;
            *) _ir_account_fail=$((_ir_account_fail + 1)) ;;
        esac
    done
    if [ -d /etc/sudoers.d ]; then
        ir_capture_tree_tar /etc/sudoers.d "$IR_ROOT/01_raw/accounts/sudoers_d.tar" "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES"
        _ir_rc=$?
        case $_ir_rc in 0) _ir_account_ok=$((_ir_account_ok + 1)) ;; 124|125) IR_ACCOUNT_BOUNDED=1 ;; *) _ir_account_fail=$((_ir_account_fail + 1)) ;; esac
    fi
    if [ "$_ir_account_ok" -eq 0 ]; then
        ir_set_action_status DENIED NO_ACCOUNT_BASELINE_READABLE
        return 13
    fi
    if [ "$_ir_account_fail" -gt 0 ] || [ "$_ir_account_identity_changed" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_ACCOUNT_SOURCES_FAILED
        return 1
    fi
    if [ "${IR_ACCOUNT_BOUNDED:-0}" -gt 0 ]; then
        if [ "$_ir_account_identity_weak" -gt 0 ]; then
            ir_set_action_status BOUNDED_BYTES ACCOUNT_SOURCE_LIMIT_IDENTITY_DEGRADED
        else
            ir_set_action_status BOUNDED_BYTES ACCOUNT_SOURCE_LIMIT
        fi
    elif [ "$_ir_account_identity_weak" -gt 0 ]; then
        ir_set_action_status SUCCESS ACCOUNT_BASELINE_CAPTURED_IDENTITY_DEGRADED
    else
        ir_set_action_status SUCCESS ACCOUNT_BASELINE_CAPTURED
    fi
    printf 'account_sources=%s failures=%s identity_weak=%s identity_changed=%s\n' \
        "$_ir_account_ok" "$_ir_account_fail" "$_ir_account_identity_weak" \
        "$_ir_account_identity_changed"
    return 0
}

ir_capture_home_anchor() {
    _ir_cha_home=$1
    _ir_cha_root_id=$2
    _ir_cha_rel=$3
    _ir_cha_class=$4
    _ir_cha_source="$_ir_cha_home/$_ir_cha_rel"
    _ir_cha_safe=$(printf '%s' "$_ir_cha_rel" | tr '/.' '__' | tr -cd 'A-Za-z0-9_-')
    [ -n "$_ir_cha_safe" ] || _ir_cha_safe=anchor
    _ir_cha_destination="$IR_ROOT/restricted/accounts/${_ir_cha_root_id}_${_ir_cha_safe}.raw"
    if [ "$_ir_cha_class" = metadata ]; then
        _ir_cha_identity=$(ir_stat_identity "$_ir_cha_source" 2>/dev/null) || return 4
        printf '%s\n' "$_ir_cha_identity" > "${_ir_cha_destination}.identity.raw"
        ir_record_output "${_ir_cha_destination#"$IR_ROOT"/}.identity.raw"
        return 0
    fi
    ir_capture_bounded_file "$_ir_cha_source" "$_ir_cha_destination" "$MAX_CONFIG_FILE_BYTES"
}

ir_capture_home_anchor_accounted() {
    if ir_capture_home_anchor "$@"; then
        _ir_chaa_rc=0
    else
        _ir_chaa_rc=$?
    fi
    case $_ir_chaa_rc in
        0|4) : ;;
        "$IR_CAPTURE_RC_WEAK_IDENTITY")
            _ir_home_anchor_identity_weak=$((_ir_home_anchor_identity_weak + 1))
            ;;
        "$IR_CAPTURE_RC_CHANGED_DURING_READ")
            _ir_home_anchor_identity_changed=$((_ir_home_anchor_identity_changed + 1))
            ;;
        124|125)
            _ir_home_anchor_bounded=$((_ir_home_anchor_bounded + 1))
            case ${IR_LAST_CAPTURE_IDENTITY_STATE:-NOT_EVALUATED} in
                WEAKLY_OBSERVED) _ir_home_anchor_identity_weak=$((_ir_home_anchor_identity_weak + 1)) ;;
                CHANGED_DURING_READ) _ir_home_anchor_identity_changed=$((_ir_home_anchor_identity_changed + 1)) ;;
            esac
            ;;
        *) _ir_home_anchor_fail=$((_ir_home_anchor_fail + 1)) ;;
    esac
    return 0
}

module_home_coverage() {
    printf 'root_id\tsource\tpath_hex\tscope\tstart_epoch\tend_epoch\tstatus\tartifact_ref\n' > "$IR_ROOT/00_case/coverage_by_root.tsv"
    _ir_home_seen='|'
    _ir_home_index=0
    _ir_home_ok=0
    _ir_home_bounded=0
    _ir_home_fail=0
    _ir_home_anchor_bounded=0
    _ir_home_anchor_fail=0
    _ir_home_anchor_identity_weak=0
    _ir_home_anchor_identity_changed=0
    _ir_active_uids="$IR_ROOT/99_diagnostics/active_uids.raw"
    : > "$_ir_active_uids"
    for _ir_status_file in /proc/[0-9]*/status
    do
        [ -r "$_ir_status_file" ] || continue
        while IFS="$IR_TAB " read -r _ir_status_key _ir_status_value _ir_status_rest
        do
            case $_ir_status_key in
                Uid:)
                    ir_is_uint "$_ir_status_value" || break
                    ir_file_contains_line "$_ir_status_value" "$_ir_active_uids" || printf '%s\n' "$_ir_status_value" >> "$_ir_active_uids"
                    break
                    ;;
            esac
        done < "$_ir_status_file"
    done

    _ir_home_input="$IR_ROOT/99_diagnostics/home_roots_input.raw"
    _ir_home_decisions="$IR_ROOT/99_diagnostics/home_scope_decisions.tsv"
    printf 'user\tuid\thome_hex\tshell_hex\tdecision\treason\n' > "$_ir_home_decisions"
    printf 'root:x:0:0:root:/root:/bin/sh\n' > "$_ir_home_input"
    [ -r /etc/passwd ] && cat /etc/passwd >> "$_ir_home_input" 2>/dev/null || :
    while IFS=: read -r _ir_user _ir_pass _ir_uid _ir_gid _ir_gecos _ir_home _ir_shell
    do
        case $_ir_home in /*) ;; *) continue ;; esac
        [ "$_ir_home" != / ] || continue
        [ -d "$_ir_home" ] || continue
        _ir_home_hex=$(ir_path_hex "$_ir_home" 2>/dev/null) || _ir_home_hex=UNAVAILABLE
        _ir_shell_hex=$(ir_path_hex "$_ir_shell" 2>/dev/null) || _ir_shell_hex=UNAVAILABLE
        _ir_home_include=0
        _ir_home_deep=0
        _ir_reason=NONE
        if [ "$_ir_uid" = 0 ] || [ "$_ir_home" = /root ]; then
            _ir_home_include=1
            _ir_home_deep=1
            _ir_reason=ROOT_ACCOUNT
        elif ir_file_contains_line "$_ir_uid" "$_ir_active_uids"; then
            _ir_home_include=1
            _ir_home_deep=1
            _ir_reason=ACTIVE_UID
        else
            case $_ir_home in
                /home/*) _ir_home_include=1; _ir_home_deep=1; _ir_reason=HOME_NAMESPACE ;;
            esac
            if [ "$_ir_home_include" -eq 0 ] && ir_is_uint "$_ir_uid" && [ "$_ir_uid" -ge 1000 ]; then
                case $_ir_shell in
                    */false|*/nologin|'') ;;
                    *) _ir_home_include=1; _ir_home_deep=1; _ir_reason=INTERACTIVE_UID ;;
                esac
            fi
        fi
        if [ "$_ir_home_include" -eq 0 ]; then
            _ir_home_include=1
            _ir_home_deep=0
            _ir_reason=INACTIVE_SERVICE_ACCOUNT
        fi
        # An active service UID does not turn a procfs/sysfs placeholder into
        # a meaningful home directory.  Keep its explicit anchors accounted
        # for, but never recursively walk a dynamic kernel pseudo-filesystem
        # as user-controlled storage.
        if [ "$_ir_home_deep" -eq 1 ] && \
           command -v ir_capture_source_classify >/dev/null 2>&1; then
            ir_capture_source_classify "$_ir_home" || :
            if [ "${IR_CAPTURE_CLASSIFY_CLASS:-UNKNOWN}" = DYNAMIC_PSEUDO ]; then
                _ir_home_deep=0
                _ir_reason="${_ir_reason}_DYNAMIC_PSEUDO_HOME"
            fi
        fi
        case "$_ir_home_seen" in *"|$_ir_home_hex|"*) continue ;; esac
        _ir_home_seen="${_ir_home_seen}${_ir_home_hex}|"
        if [ "$_ir_home_deep" -eq 1 ]; then
            printf '%s\t%s\t%s\t%s\tSELECTED_DEEP\t%s\n' \
                "$_ir_user" "${_ir_uid:-UNKNOWN}" "$_ir_home_hex" "$_ir_shell_hex" "$_ir_reason" \
                >> "$_ir_home_decisions"
        else
            printf '%s\t%s\t%s\t%s\tANCHORS_ONLY\t%s\n' \
                "$_ir_user" "${_ir_uid:-UNKNOWN}" "$_ir_home_hex" "$_ir_shell_hex" \
                "$_ir_reason" >> "$_ir_home_decisions"
        fi
        _ir_home_index=$((_ir_home_index + 1))
        _ir_root_id="home_${_ir_home_index}"
        for _ir_anchor in .ssh/authorized_keys .ssh/authorized_keys2 .ssh/config .ssh/known_hosts .bashrc .profile .bash_profile .zshrc .config/systemd/user .local/share/systemd/user .config/autostart
        do
            if [ -d "$_ir_home/$_ir_anchor" ]; then
                _ir_anchor_safe=$(printf '%s' "$_ir_anchor" | tr '/.' '__' | tr -cd 'A-Za-z0-9_-')
                if [ "$SENSITIVE" = metadata ]; then
                    ir_capture_find_metadata "$_ir_home/$_ir_anchor" "$IR_ROOT/restricted/accounts/${_ir_root_id}_${_ir_anchor_safe}.metadata.nul" "$HOME_ROOT_TIMEOUT_SEC" "$MAX_HOME_METADATA_BYTES" || :
                else
                    ir_capture_tree_tar "$_ir_home/$_ir_anchor" "$IR_ROOT/restricted/accounts/${_ir_root_id}_${_ir_anchor_safe}.tar" "$HOME_ROOT_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" || :
                fi
            else
                if [ "$SENSITIVE" = metadata ]; then
                    ir_capture_home_anchor_accounted "$_ir_home" "$_ir_root_id" "$_ir_anchor" metadata
                else
                    ir_capture_home_anchor_accounted "$_ir_home" "$_ir_root_id" "$_ir_anchor" content
                fi
            fi
        done
        if [ "$SENSITIVE" = forensic ] || [ "$SENSITIVE" = full ]; then
            for _ir_history in .bash_history .ash_history .zsh_history .python_history .mysql_history .psql_history
            do
                ir_capture_home_anchor_accounted "$_ir_home" "$_ir_root_id" "$_ir_history" content
            done
        fi

        _ir_deep=$_ir_home_deep

        _ir_start=$(ir_now_epoch)
        _ir_destination="$IR_ROOT/01_raw/filesystem/${_ir_root_id}_metadata.nul"
        if [ "$_ir_deep" -eq 1 ]; then
            ir_capture_find_metadata "$_ir_home" "$_ir_destination" "$HOME_ROOT_TIMEOUT_SEC" "$MAX_HOME_METADATA_BYTES"
            _ir_rc=$?
            case $_ir_rc in
                0) _ir_status=SUCCESS; _ir_home_ok=$((_ir_home_ok + 1)) ;;
                124) _ir_status=BOUNDED_TIME; _ir_home_bounded=$((_ir_home_bounded + 1)) ;;
                125) _ir_status=BOUNDED_BYTES; _ir_home_bounded=$((_ir_home_bounded + 1)) ;;
                126|127) _ir_status=PARTIAL; _ir_home_fail=$((_ir_home_fail + 1)) ;;
                *) _ir_status=PARTIAL; _ir_home_fail=$((_ir_home_fail + 1)) ;;
            esac
            _ir_scope="HOME_METADATA_${_ir_reason}"
            _ir_ref="01_raw/filesystem/${_ir_root_id}_metadata.nul"
        else
            _ir_status=SUCCESS
            _ir_home_ok=$((_ir_home_ok + 1))
            _ir_scope="HOME_ANCHORS_${_ir_reason}"
            _ir_ref=restricted/accounts
        fi
        _ir_end=$(ir_now_epoch)
        printf '%s\tPASSWD_OR_ROOT\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_root_id" "$_ir_home_hex" "$_ir_scope" "$_ir_start" "$_ir_end" "$_ir_status" "$_ir_ref" \
            >> "$IR_ROOT/00_case/coverage_by_root.tsv"
    done < "$_ir_home_input"

    ir_record_output 00_case/coverage_by_root.tsv
    ir_record_output 99_diagnostics/home_scope_decisions.tsv
    _ir_coverage_rows=0
    while IFS="$IR_TAB" read -r _ir_a _ir_b _ir_c _ir_d _ir_e _ir_f _ir_g _ir_h
    do
        [ "$_ir_a" = root_id ] || _ir_coverage_rows=$((_ir_coverage_rows + 1))
    done < "$IR_ROOT/00_case/coverage_by_root.tsv"
    if [ "$_ir_coverage_rows" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_HOME_DIRECTORY_PRESENT
    elif [ "$_ir_home_fail" -gt 0 ] || [ "$_ir_home_anchor_fail" -gt 0 ] || \
         [ "$_ir_home_anchor_identity_changed" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_HOME_ROOTS_DEGRADED
    elif [ "$_ir_home_bounded" -gt 0 ] || [ "$_ir_home_anchor_bounded" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME HOME_ROOT_BUDGET_REACHED
    elif [ "$_ir_home_anchor_identity_weak" -gt 0 ]; then
        ir_set_action_status SUCCESS HOME_ROOTS_COVERED_IDENTITY_DEGRADED
    else
        ir_set_action_status SUCCESS HOME_ROOTS_COVERED
    fi
    printf 'home_roots=%s anchor_failures=%s anchor_bounded=%s anchor_identity_weak=%s anchor_identity_changed=%s\n' \
        "$_ir_coverage_rows" "$_ir_home_anchor_fail" "$_ir_home_anchor_bounded" \
        "$_ir_home_anchor_identity_weak" "$_ir_home_anchor_identity_changed"
    return 0
}
