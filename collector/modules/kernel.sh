module_kernel_baseline() {
    # /proc/self is resolved independently by each external helper.  A
    # pre-read stat, the copy process and the post-read stat would therefore
    # observe three different pseudo-files.  Pin observer-relative procfs
    # evidence to this action worker before handing the path to helpers.
    _ir_kernel_proc_root="/proc/$$"
    _ir_kernel_core_ok=0
    _ir_kernel_core_fail=0
    _ir_kernel_core_bounded=0
    _ir_kernel_core_identity_weak=0
    _ir_kernel_core_identity_changed=0
    _ir_kernel_supp_ok=0
    _ir_kernel_supp_fail=0
    _ir_kernel_supp_bounded=0
    for _ir_pair in \
        'modules:/proc/modules' \
        'cmdline:/proc/cmdline' \
        "mounts:${_ir_kernel_proc_root}/mountinfo" \
        'filesystems:/proc/filesystems' \
        'misc:/proc/misc' \
        'interrupts:/proc/interrupts' \
        'sysrq:/proc/sys/kernel/sysrq' \
        'tainted:/proc/sys/kernel/tainted' \
        'kptr_restrict:/proc/sys/kernel/kptr_restrict' \
        'dmesg_restrict:/proc/sys/kernel/dmesg_restrict' \
        'perf_event_paranoid:/proc/sys/kernel/perf_event_paranoid' \
        'unprivileged_bpf_disabled:/proc/sys/kernel/unprivileged_bpf_disabled' \
        'lsm:/sys/kernel/security/lsm' \
        'lockdown:/sys/kernel/security/lockdown'
    do
        _ir_name=${_ir_pair%%:*}
        _ir_path=${_ir_pair#*:}
        if ir_capture_bounded_file "$_ir_path" "$IR_ROOT/01_raw/kernel/${_ir_name}.raw" "$MAX_CONFIG_FILE_BYTES"; then
            _ir_rc=0
        else
            _ir_rc=$?
        fi
        case $_ir_rc in
            0) _ir_kernel_core_ok=$((_ir_kernel_core_ok + 1)) ;;
            4) ;;
            "$IR_CAPTURE_RC_WEAK_IDENTITY")
                _ir_kernel_core_ok=$((_ir_kernel_core_ok + 1))
                _ir_kernel_core_identity_weak=$((_ir_kernel_core_identity_weak + 1))
                ;;
            "$IR_CAPTURE_RC_CHANGED_DURING_READ")
                _ir_kernel_core_ok=$((_ir_kernel_core_ok + 1))
                _ir_kernel_core_identity_changed=$((_ir_kernel_core_identity_changed + 1))
                ;;
            125)
                _ir_kernel_core_ok=$((_ir_kernel_core_ok + 1))
                _ir_kernel_core_bounded=1
                case ${IR_LAST_CAPTURE_IDENTITY_STATE:-NOT_EVALUATED} in
                    WEAKLY_OBSERVED) _ir_kernel_core_identity_weak=$((_ir_kernel_core_identity_weak + 1)) ;;
                    CHANGED_DURING_READ) _ir_kernel_core_identity_changed=$((_ir_kernel_core_identity_changed + 1)) ;;
                esac
                ;;
            *) _ir_kernel_core_fail=$((_ir_kernel_core_fail + 1)) ;;
        esac
    done
    printf 'command_id\tstatus\texit_code\toutput_ref\tstderr_ref\n' \
        > "$IR_ROOT/01_raw/kernel/command_index.tsv"
    for _ir_cmd in lsmod bpftool tc nft iptables ip6tables ipset
    do
        command -v "$_ir_cmd" >/dev/null 2>&1 || continue
        _ir_out="$IR_ROOT/01_raw/kernel/host_${_ir_cmd}.raw"
        _ir_err="$IR_ROOT/01_raw/kernel/host_${_ir_cmd}.stderr.raw"
        case $_ir_cmd in
            bpftool) set -- bpftool prog show ;;
            tc) set -- tc filter show ;;
            nft) set -- nft list ruleset ;;
            iptables) set -- iptables-save ;;
            ip6tables) set -- ip6tables-save ;;
            ipset) set -- ipset save ;;
            *) set -- "$_ir_cmd" ;;
        esac
        if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" \
            "$_ir_out" "$_ir_err" "$@"; then
            _ir_rc=0
        else
            _ir_rc=$?
        fi
        _ir_out_ref=NONE
        _ir_err_ref=NONE
        [ ! -f "$_ir_out" ] || { _ir_out_ref=${_ir_out#"$IR_ROOT"/}; ir_record_output "$_ir_out_ref"; }
        [ ! -s "$_ir_err" ] || { _ir_err_ref=${_ir_err#"$IR_ROOT"/}; ir_record_output "$_ir_err_ref"; }
        case $_ir_rc in
            0) _ir_cmd_state=SUCCESS; _ir_kernel_supp_ok=$((_ir_kernel_supp_ok + 1)) ;;
            124|125) _ir_cmd_state=BOUNDED; _ir_kernel_supp_bounded=1; _ir_kernel_supp_fail=$((_ir_kernel_supp_fail + 1)) ;;
            *) _ir_cmd_state=UNAVAILABLE; _ir_kernel_supp_fail=$((_ir_kernel_supp_fail + 1)) ;;
        esac
        printf '%s\t%s\t%s\t%s\t%s\n' "$_ir_cmd" "$_ir_cmd_state" "$_ir_rc" \
            "$_ir_out_ref" "$_ir_err_ref" >> "$IR_ROOT/01_raw/kernel/command_index.tsv"
    done
    ir_record_output 01_raw/kernel/command_index.tsv
    if [ "$_ir_kernel_core_ok" -eq 0 ]; then
        ir_set_action_status DENIED NO_KERNEL_BASELINE_READABLE
        return 13
    fi
    if [ "$_ir_kernel_core_fail" -gt 0 ] || [ "$_ir_kernel_core_identity_changed" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_KERNEL_SOURCES_FAILED
        return 1
    fi
    if [ "$_ir_kernel_core_bounded" -gt 0 ]; then
        if [ "$_ir_kernel_core_identity_weak" -gt 0 ]; then
            ir_set_action_status BOUNDED_BYTES KERNEL_OUTPUT_LIMIT_IDENTITY_DEGRADED
        else
            ir_set_action_status BOUNDED_BYTES KERNEL_OUTPUT_LIMIT
        fi
    else
        if [ "$_ir_kernel_core_identity_weak" -gt 0 ]; then
            ir_set_action_status SUCCESS KERNEL_CORE_CAPTURED_IDENTITY_DEGRADED
        elif [ "$_ir_kernel_supp_bounded" -gt 0 ]; then
            ir_set_action_status SUCCESS KERNEL_CORE_CAPTURED_SUPPLEMENTAL_BOUNDED
        elif [ "$_ir_kernel_supp_fail" -gt 0 ]; then
            ir_set_action_status SUCCESS KERNEL_CORE_CAPTURED_SUPPLEMENTAL_UNAVAILABLE
        else
            ir_set_action_status SUCCESS KERNEL_BASELINE_CAPTURED
        fi
    fi
    printf 'kernel_core=%s core_failures=%s core_bounded=%s core_identity_weak=%s core_identity_changed=%s supplemental=%s supplemental_failures=%s supplemental_bounded=%s\n' \
        "$_ir_kernel_core_ok" "$_ir_kernel_core_fail" "$_ir_kernel_core_bounded" \
        "$_ir_kernel_core_identity_weak" "$_ir_kernel_core_identity_changed" \
        "$_ir_kernel_supp_ok" "$_ir_kernel_supp_fail" "$_ir_kernel_supp_bounded"
    return 0
}
