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

ir_network_capture_variant() {
    _ir_ncv_name=$1
    _ir_ncv_variant=$2
    shift 2
    _ir_ncv_out="$IR_ROOT/01_raw/network/${_ir_ncv_name}.raw"
    _ir_ncv_tmp="$IR_ROOT/01_raw/network/${_ir_ncv_name}.${_ir_ncv_variant}.tmp.$$"
    _ir_ncv_err="$IR_ROOT/01_raw/network/${_ir_ncv_name}.${_ir_ncv_variant}.stderr.raw"
    rm -f -- "$_ir_ncv_tmp" "$_ir_ncv_err" 2>/dev/null || :
    _ir_ncv_timeout=${NETWORK_COMMAND_TIMEOUT_SEC:-${ACTION_TIMEOUT_SEC:-30}}
    _ir_ncv_max_bytes=${MAX_NETWORK_COMMAND_BYTES:-16777216}
    if ir_run_bounded_command "$_ir_ncv_timeout" "$_ir_ncv_max_bytes" \
        "$_ir_ncv_tmp" "$_ir_ncv_err" "$@"; then
        _ir_ncv_rc=0
    else
        _ir_ncv_rc=$?
    fi
    _ir_ncv_err_ref=NONE
    if [ -s "$_ir_ncv_err" ]; then
        _ir_ncv_err_ref="01_raw/network/${_ir_ncv_name}.${_ir_ncv_variant}.stderr.raw"
        ir_record_output "$_ir_ncv_err_ref"
    else
        rm -f -- "$_ir_ncv_err" 2>/dev/null || :
    fi
    if [ "$_ir_ncv_rc" -eq 0 ] && mv -- "$_ir_ncv_tmp" "$_ir_ncv_out"; then
        ir_record_output "01_raw/network/${_ir_ncv_name}.raw"
        printf '%s\t%s\tSUCCESS\t0\t%s\t%s\n' \
            "$_ir_ncv_name" "$_ir_ncv_variant" "01_raw/network/${_ir_ncv_name}.raw" \
            "$_ir_ncv_err_ref" >> "$IR_ROOT/01_raw/network/command_index.tsv"
        return 0
    fi
    _ir_ncv_partial_ref=NONE
    if [ -s "$_ir_ncv_tmp" ]; then
        _ir_ncv_partial="$IR_ROOT/01_raw/network/${_ir_ncv_name}.${_ir_ncv_variant}.partial.raw"
        if mv -- "$_ir_ncv_tmp" "$_ir_ncv_partial"; then
            _ir_ncv_partial_ref="01_raw/network/${_ir_ncv_name}.${_ir_ncv_variant}.partial.raw"
            ir_record_output "$_ir_ncv_partial_ref"
        fi
    fi
    rm -f -- "$_ir_ncv_tmp" 2>/dev/null || :
    case $_ir_ncv_rc in
        124) _ir_ncv_state=BOUNDED_TIME ;;
        125) _ir_ncv_state=BOUNDED_BYTES ;;
        *) _ir_ncv_state=FAILED ;;
    esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_ncv_name" "$_ir_ncv_variant" "$_ir_ncv_state" "$_ir_ncv_rc" \
        "$_ir_ncv_partial_ref" "$_ir_ncv_err_ref" \
        >> "$IR_ROOT/01_raw/network/command_index.tsv"
    return "$_ir_ncv_rc"
}

module_network_host_commands() {
    _ir_any=0
    _ir_fail=0
    _ir_attempted=0
    _ir_fallback=0
    printf 'command_id\tvariant\tstatus\texit_code\toutput_ref\tstderr_ref\n' \
        > "$IR_ROOT/01_raw/network/command_index.tsv"
    if command -v ip >/dev/null 2>&1; then
        _ir_attempted=$((_ir_attempted + 5))
        if ir_network_capture_variant ip_link DETAILS ip -details link show; then
            _ir_any=$((_ir_any + 1))
        elif ir_network_capture_variant ip_link BASIC ip link show; then
            _ir_any=$((_ir_any + 1)); _ir_fallback=1
        else
            _ir_fail=$((_ir_fail + 1))
        fi
        if ir_network_capture_variant ip_addr BASIC ip address show; then _ir_any=$((_ir_any + 1)); else _ir_fail=$((_ir_fail + 1)); fi
        if ir_network_capture_variant ip_route ALL_TABLES ip route show table all; then
            _ir_any=$((_ir_any + 1))
        elif ir_network_capture_variant ip_route BASIC ip route show; then
            _ir_any=$((_ir_any + 1)); _ir_fallback=1
        else
            _ir_fail=$((_ir_fail + 1))
        fi
        if ir_network_capture_variant ip_rule SHOW ip rule show; then
            _ir_any=$((_ir_any + 1))
        elif ir_network_capture_variant ip_rule LIST ip rule list; then
            _ir_any=$((_ir_any + 1)); _ir_fallback=1
        else
            _ir_fail=$((_ir_fail + 1))
        fi
        if ir_network_capture_variant ip_neigh SHOW ip neigh show; then _ir_any=$((_ir_any + 1)); else _ir_fail=$((_ir_fail + 1)); fi
    fi
    if command -v ss >/dev/null 2>&1; then
        _ir_attempted=$((_ir_attempted + 1))
        if ir_network_capture_variant ss_all FULL ss -H -a -n -p -e -m -i; then
            _ir_any=$((_ir_any + 1))
        elif ir_network_capture_variant ss_all BASIC ss -a -n -p; then
            _ir_any=$((_ir_any + 1)); _ir_fallback=1
        elif ir_network_capture_variant ss_all MINIMAL ss -a -n; then
            _ir_any=$((_ir_any + 1)); _ir_fallback=1
        else
            _ir_fail=$((_ir_fail + 1))
        fi
    fi
    ir_record_output 01_raw/network/command_index.tsv
    if [ "$_ir_attempted" -eq 0 ]; then
        ir_set_action_status UNSUPPORTED NO_NETWORK_HOST_TOOL
        return 127
    fi
    if [ "$_ir_any" -eq 0 ]; then
        ir_set_action_status PARTIAL NETWORK_TOOLS_PRESENT_BUT_UNUSABLE
        return 1
    fi
    if [ "$_ir_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_NETWORK_COMMAND_FAILED
        return 1
    fi
    if [ "$_ir_fallback" -gt 0 ]; then
        ir_set_action_status SUCCESS NETWORK_COMMAND_OUTPUT_CAPTURED_WITH_FALLBACK
    else
        ir_set_action_status SUCCESS NETWORK_COMMAND_OUTPUT_CAPTURED
    fi
    return 0
}
