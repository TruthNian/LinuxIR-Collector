module_kernel_baseline() {
    _ir_kernel_ok=0
    _ir_kernel_fail=0
    for _ir_pair in \
        'modules:/proc/modules' \
        'cmdline:/proc/cmdline' \
        'mounts:/proc/self/mountinfo' \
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
        ir_capture_bounded_file "$_ir_path" "$IR_ROOT/01_raw/kernel/${_ir_name}.raw" "$MAX_CONFIG_FILE_BYTES"
        _ir_rc=$?
        case $_ir_rc in
            0) _ir_kernel_ok=$((_ir_kernel_ok + 1)) ;;
            4) ;;
            125) _ir_kernel_ok=$((_ir_kernel_ok + 1)); IR_KERNEL_BOUNDED=1 ;;
            *) _ir_kernel_fail=$((_ir_kernel_fail + 1)) ;;
        esac
    done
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
        ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" "$_ir_out" "$_ir_err" "$@"
        _ir_rc=$?
        case $_ir_rc in
            0) ir_record_output "${_ir_out#"$IR_ROOT"/}"; _ir_kernel_ok=$((_ir_kernel_ok + 1)) ;;
            124|125) [ -s "$_ir_out" ] && ir_record_output "${_ir_out#"$IR_ROOT"/}"; IR_KERNEL_BOUNDED=1 ;;
            *) _ir_kernel_fail=$((_ir_kernel_fail + 1)) ;;
        esac
    done
    if [ "$_ir_kernel_ok" -eq 0 ]; then
        ir_set_action_status DENIED NO_KERNEL_BASELINE_READABLE
        return 13
    fi
    if [ "$_ir_kernel_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_KERNEL_SOURCES_FAILED
        return 1
    fi
    if [ "${IR_KERNEL_BOUNDED:-0}" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES KERNEL_OUTPUT_LIMIT
    else
        ir_set_action_status SUCCESS KERNEL_BASELINE_CAPTURED
    fi
    printf 'kernel_sources=%s failures=%s\n' "$_ir_kernel_ok" "$_ir_kernel_fail"
    return 0
}

