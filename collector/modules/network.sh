module_core_network_proc() {
    _ir_net_dir="$IR_ROOT/01_raw/network/proc_net"
    mkdir -p -- "$_ir_net_dir" || {
        ir_set_action_status ERROR OUTPUT_DIRECTORY_FAILED
        return 1
    }
    _ir_ok=0
    _ir_denied=0
    for _ir_name in tcp tcp6 udp udp6 raw raw6 unix route ipv6_route arp dev netlink sockstat sockstat6 protocols
    do
        _ir_src="/proc/net/$_ir_name"
        _ir_dst="$_ir_net_dir/proc_net_${_ir_name}.raw"
        if [ -r "$_ir_src" ]; then
            if ir_copy_raw "$_ir_src" "$_ir_dst"; then
                ir_record_output "01_raw/network/proc_net/proc_net_${_ir_name}.raw"
                _ir_ok=$((_ir_ok + 1))
            else
                _ir_denied=$((_ir_denied + 1))
            fi
        fi
    done
    ir_safe_copy_if_readable /etc/resolv.conf "$IR_ROOT/01_raw/network/resolv_conf.raw" || :
    ir_safe_copy_if_readable /etc/hosts "$IR_ROOT/01_raw/network/hosts.raw" || :
    if [ "$_ir_ok" -eq 0 ]; then
        ir_set_action_status DENIED NO_PROC_NET_TABLE_READABLE
        return 13
    fi
    if [ "$_ir_denied" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_PROC_NET_COPY_FAILED
        return 1
    fi
    ir_set_action_status SUCCESS PROC_NET_SNAPSHOT_COMPLETE
    printf 'proc_net_files=%s\n' "$_ir_ok"
    return 0
}

module_network_host_commands() {
    _ir_any=0
    _ir_fail=0
    for _ir_spec in 'ip_link:ip:-details:link:show' 'ip_addr:ip:address:show' 'ip_route:ip:route:show:table:all' 'ip_rule:ip:rule:show' 'ip_neigh:ip:neigh:show' 'ss_all:ss:-H:-a:-n:-p:-e:-m:-i'
    do
        _ir_name=${_ir_spec%%:*}
        _ir_rest=${_ir_spec#*:}
        _ir_cmd=${_ir_rest%%:*}
        _ir_args=${_ir_rest#*:}
        if command -v "$_ir_cmd" >/dev/null 2>&1; then
            _ir_out="$IR_ROOT/01_raw/network/${_ir_name}.raw"
            _ir_err="$IR_ROOT/01_raw/network/${_ir_name}.stderr.raw"
            _ir_oldifs=$IFS
            IFS=:
            set -- $_ir_args
            IFS=$_ir_oldifs
            "$_ir_cmd" "$@" > "$_ir_out" 2> "$_ir_err"
            _ir_rc=$?
            if [ "$_ir_rc" -eq 0 ]; then
                ir_record_output "01_raw/network/${_ir_name}.raw"
                _ir_any=$((_ir_any + 1))
            else
                _ir_fail=$((_ir_fail + 1))
            fi
        fi
    done
    if [ "$_ir_any" -eq 0 ]; then
        ir_set_action_status UNSUPPORTED NO_NETWORK_HOST_TOOL
        return 127
    fi
    if [ "$_ir_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_NETWORK_COMMAND_FAILED
        return 1
    fi
    ir_set_action_status SUCCESS NETWORK_COMMAND_OUTPUT_CAPTURED
    return 0
}

