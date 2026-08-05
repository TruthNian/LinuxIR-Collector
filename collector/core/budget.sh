# Bounded external-command execution. Evidence actions remain sequential; only a
# watchdog helper runs concurrently to enforce the declared deadline.

ir_run_bounded_command() {
    _ir_bc_seconds=$1
    _ir_bc_max_bytes=$2
    _ir_bc_stdout=$3
    _ir_bc_stderr=$4
    shift 4
    _ir_bc_timeout_flag="${_ir_bc_stdout}.timeout.$$"
    _ir_bc_block_size=512
    _ir_bc_blocks=$(((_ir_bc_max_bytes + _ir_bc_block_size - 1) / _ir_bc_block_size))
    [ "$_ir_bc_blocks" -gt 0 ] || _ir_bc_blocks=1
    rm -f -- "$_ir_bc_timeout_flag" 2>/dev/null || :

    _ir_bc_group=0
    if command -v setsid >/dev/null 2>&1; then
        setsid sh -c '
            blocks=$1
            shift
            trap "exit 125" XFSZ 2>/dev/null || :
            ulimit -f "$blocks" 2>/dev/null || :
            exec "$@"
        ' sh "$_ir_bc_blocks" "$@" > "$_ir_bc_stdout" 2> "$_ir_bc_stderr" &
        _ir_bc_group=1
    else
        (
            trap 'exit 125' XFSZ 2>/dev/null || :
            ulimit -f "$_ir_bc_blocks" 2>/dev/null || :
            "$@"
        ) > "$_ir_bc_stdout" 2> "$_ir_bc_stderr" &
    fi
    _ir_bc_pid=$!

    if command -v sleep >/dev/null 2>&1 && [ "$_ir_bc_seconds" -gt 0 ]; then
        (
            sleep "$_ir_bc_seconds"
            if kill -0 "$_ir_bc_pid" 2>/dev/null; then
                : > "$_ir_bc_timeout_flag"
                if [ "$_ir_bc_group" -eq 1 ]; then
                    kill -TERM "-$_ir_bc_pid" 2>/dev/null || kill -TERM "$_ir_bc_pid" 2>/dev/null || :
                else
                    kill -TERM "$_ir_bc_pid" 2>/dev/null || :
                fi
                sleep 2
                if [ "$_ir_bc_group" -eq 1 ]; then
                    kill -KILL "-$_ir_bc_pid" 2>/dev/null || kill -KILL "$_ir_bc_pid" 2>/dev/null || :
                else
                    kill -KILL "$_ir_bc_pid" 2>/dev/null || :
                fi
            fi
        ) &
        _ir_bc_watchdog=$!
    else
        _ir_bc_watchdog=''
    fi

    wait "$_ir_bc_pid" 2>/dev/null
    _ir_bc_rc=$?
    if [ -n "$_ir_bc_watchdog" ]; then
        kill "$_ir_bc_watchdog" 2>/dev/null || :
        wait "$_ir_bc_watchdog" 2>/dev/null || :
    fi
    if [ -f "$_ir_bc_timeout_flag" ]; then
        rm -f -- "$_ir_bc_timeout_flag" 2>/dev/null || :
        return 124
    fi
    _ir_bc_observed=$(ir_file_bytes "$_ir_bc_stdout")
    if [ "$_ir_bc_rc" -eq 125 ] || [ "$_ir_bc_observed" -ge "$_ir_bc_max_bytes" ]; then
        return 125
    fi
    return "$_ir_bc_rc"
}

ir_capture_small_file() {
    _ir_csf_source=$1
    _ir_csf_destination=$2
    _ir_csf_max_bytes=$3
    [ -e "$_ir_csf_source" ] || return 4
    if [ -L "$_ir_csf_source" ]; then
        ir_readlink_raw "$_ir_csf_source" "${_ir_csf_destination}.symlink.raw" || return 1
        ir_record_output "${_ir_csf_destination#"$IR_ROOT"/}.symlink.raw"
        return 0
    fi
    [ -f "$_ir_csf_source" ] || return 4
    _ir_csf_identity=$(ir_stat_identity "$_ir_csf_source" 2>/dev/null) || return 1
    _ir_csf_saved_ifs=$IFS
    IFS=:
    set -- $_ir_csf_identity
    IFS=$_ir_csf_saved_ifs
    _ir_csf_size=${3:-0}
    ir_is_uint "$_ir_csf_size" || return 1
    if [ "$_ir_csf_size" -gt "$_ir_csf_max_bytes" ]; then
        printf '%s\n' "$_ir_csf_identity" > "${_ir_csf_destination}.oversize_identity.raw"
        ir_record_output "${_ir_csf_destination#"$IR_ROOT"/}.oversize_identity.raw"
        return 125
    fi
    ir_copy_raw "$_ir_csf_source" "$_ir_csf_destination" || return 1
    ir_record_output "${_ir_csf_destination#"$IR_ROOT"/}"
    return 0
}

ir_capture_bounded_file() {
    _ir_cbf_source=$1
    _ir_cbf_destination=$2
    _ir_cbf_max_bytes=$3
    [ -e "$_ir_cbf_source" ] || return 4
    if [ -L "$_ir_cbf_source" ]; then
        ir_readlink_raw "$_ir_cbf_source" "${_ir_cbf_destination}.symlink.raw" || return 1
        ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.symlink.raw"
        return 0
    fi
    [ -f "$_ir_cbf_source" ] || return 4
    _ir_cbf_identity=$(ir_stat_identity "$_ir_cbf_source" 2>/dev/null) || return 1
    _ir_cbf_saved_ifs=$IFS
    IFS=:
    set -- $_ir_cbf_identity
    IFS=$_ir_cbf_saved_ifs
    _ir_cbf_size=${3:-0}
    ir_is_uint "$_ir_cbf_size" || return 1
    if [ "$_ir_cbf_size" -le "$_ir_cbf_max_bytes" ]; then
        ir_copy_raw "$_ir_cbf_source" "$_ir_cbf_destination" || return 1
        ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}"
        return 0
    fi
    command -v dd >/dev/null 2>&1 || return 127
    _ir_cbf_block=1048576
    _ir_cbf_half=$((_ir_cbf_max_bytes / 2))
    _ir_cbf_blocks=$(((_ir_cbf_half + _ir_cbf_block - 1) / _ir_cbf_block))
    [ "$_ir_cbf_blocks" -gt 0 ] || _ir_cbf_blocks=1
    _ir_cbf_total_blocks=$(((_ir_cbf_size + _ir_cbf_block - 1) / _ir_cbf_block))
    _ir_cbf_skip=$((_ir_cbf_total_blocks - _ir_cbf_blocks))
    [ "$_ir_cbf_skip" -ge 0 ] || _ir_cbf_skip=0
    dd if="$_ir_cbf_source" of="${_ir_cbf_destination}.prefix.raw" bs="$_ir_cbf_block" count="$_ir_cbf_blocks" 2>/dev/null || return 1
    dd if="$_ir_cbf_source" of="${_ir_cbf_destination}.tail.raw" bs="$_ir_cbf_block" skip="$_ir_cbf_skip" 2>/dev/null || return 1
    printf '%s\n' "$_ir_cbf_identity" > "${_ir_cbf_destination}.bounded_identity.raw"
    ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.prefix.raw"
    ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.tail.raw"
    ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.bounded_identity.raw"
    return 125
}

ir_capture_tree_tar() {
    _ir_ctt_source=$1
    _ir_ctt_destination=$2
    _ir_ctt_seconds=$3
    _ir_ctt_max_bytes=$4
    [ -e "$_ir_ctt_source" ] || return 4
    command -v tar >/dev/null 2>&1 || return 127
    _ir_ctt_parent=${_ir_ctt_source%/*}
    _ir_ctt_base=${_ir_ctt_source##*/}
    [ -n "$_ir_ctt_parent" ] || _ir_ctt_parent=/
    ir_run_bounded_command "$_ir_ctt_seconds" "$_ir_ctt_max_bytes" "$_ir_ctt_destination" \
        "${_ir_ctt_destination}.stderr.raw" tar -cf - -C "$_ir_ctt_parent" "./$_ir_ctt_base"
    _ir_ctt_rc=$?
    [ -s "$_ir_ctt_destination" ] && ir_record_output "${_ir_ctt_destination#"$IR_ROOT"/}"
    return "$_ir_ctt_rc"
}

ir_capture_find_metadata() {
    _ir_cfm_root=$1
    _ir_cfm_destination=$2
    _ir_cfm_seconds=$3
    _ir_cfm_max_bytes=$4
    [ -d "$_ir_cfm_root" ] || return 4
    command -v find >/dev/null 2>&1 || return 127
    if find "$_ir_cfm_root" -maxdepth 0 -printf '' >/dev/null 2>&1; then
        ir_run_bounded_command "$_ir_cfm_seconds" "$_ir_cfm_max_bytes" "$_ir_cfm_destination" \
            "${_ir_cfm_destination}.stderr.raw" find "$_ir_cfm_root" -xdev \
            \( -path "$IR_ROOT" -o -path "$IR_ROOT/*" \) -prune -o \
            -printf '%y\0%m\0%U\0%G\0%s\0%T@\0%D\0%i\0%p\0'
        _ir_cfm_mode=FULL_METADATA
    else
        ir_run_bounded_command "$_ir_cfm_seconds" "$_ir_cfm_max_bytes" "$_ir_cfm_destination" \
            "${_ir_cfm_destination}.stderr.raw" find "$_ir_cfm_root" -xdev \
            \( -path "$IR_ROOT" -o -path "$IR_ROOT/*" \) -prune -o -print0
        _ir_cfm_mode=PATH_ONLY
    fi
    _ir_cfm_rc=$?
    [ -s "$_ir_cfm_destination" ] && ir_record_output "${_ir_cfm_destination#"$IR_ROOT"/}"
    printf '%s\n' "$_ir_cfm_mode" > "${_ir_cfm_destination}.mode.raw"
    ir_record_output "${_ir_cfm_destination#"$IR_ROOT"/}.mode.raw"
    [ "$_ir_cfm_rc" -eq 0 ] && [ "$_ir_cfm_mode" = PATH_ONLY ] && return 126
    return "$_ir_cfm_rc"
}
