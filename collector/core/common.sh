# Common primitives. This file is concatenated into the generated field script.

IR_TAB=$(printf '\t')
IR_NEWLINE='\
'
IR_CARRIAGE_RETURN=$(printf '\r')
IR_ACTION_SEQ=0
IR_CURRENT_ACTION=''
IR_CURRENT_ACTION_DIR=''
IR_ABORTING=0
IR_SAMPLE_BYTES_USED=0
IR_ACTION_STATUS=''
IR_ACTION_DETAIL='NONE'
IR_ACTION_OUTPUT_COUNT=0
IR_ACTION_OUTPUT_BYTES=0
IR_PACKAGE_MUTABLE=1
IR_GLOBAL_START_EPOCH=0

ir_log() {
    printf '[%s] %s\n' "$(ir_now_iso)" "$*"
}

ir_warn() {
    printf '[%s] WARNING: %s\n' "$(ir_now_iso)" "$*" >&2
}

ir_die() {
    printf '[%s] ERROR: %s\n' "$(ir_now_iso)" "$*" >&2
    exit 2
}

ir_now_epoch() {
    if command -v date >/dev/null 2>&1; then
        date +%s 2>/dev/null && return 0
    fi
    printf '0\n'
}

ir_now_iso() {
    if command -v date >/dev/null 2>&1; then
        date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null && return 0
    fi
    printf 'UNKNOWN_TIME'
}

ir_monotonic_ns() {
    _ir_up='0.0'
    if [ -r /proc/uptime ]; then
        IFS=' ' read -r _ir_up _ir_rest < /proc/uptime || _ir_up='0.0'
    fi
    case "$_ir_up" in
        *.*) _ir_sec=${_ir_up%%.*}; _ir_frac=${_ir_up#*.} ;;
        *) _ir_sec=$_ir_up; _ir_frac=0 ;;
    esac
    _ir_frac=$(printf '%.9s' "${_ir_frac}000000000")
    case "$_ir_sec$_ir_frac" in
        *[!0-9]*) printf '0\n' ;;
        *) printf '%s%s\n' "$_ir_sec" "$_ir_frac" ;;
    esac
}

ir_is_uint() {
    case ${1-} in
        ''|*[!0-9]*) return 1 ;;
        *) return 0 ;;
    esac
}

ir_is_sha256() {
    case ${1-} in
        [0-9a-fA-F][0-9a-fA-F]*) [ ${#1} -eq 64 ] ;;
        *) return 1 ;;
    esac
}

ir_is_safe_id() {
    case ${1-} in
        ''|*[!A-Za-z0-9._-]*) return 1 ;;
        *) return 0 ;;
    esac
}

ir_require_safe_id() {
    ir_is_safe_id "$2" || ir_die "$1 只允许 A-Z、a-z、0-9、点、下划线和短横线"
}

ir_mkdir() {
    [ "$IR_PACKAGE_MUTABLE" -eq 1 ] || ir_die '证据包已经冻结，拒绝继续写入'
    mkdir -p -- "$1" || ir_die "无法创建目录: $1"
}

ir_file_bytes() {
    _ir_fb=$1
    if [ ! -f "$_ir_fb" ]; then
        printf '0\n'
        return 1
    fi
    if command -v wc >/dev/null 2>&1; then
        _ir_n=$(wc -c < "$_ir_fb" 2>/dev/null) || _ir_n=0
        _ir_n=${_ir_n#${_ir_n%%[![:space:]]*}}
        printf '%s\n' "${_ir_n:-0}"
        return 0
    fi
    printf '0\n'
    return 1
}

ir_hash_file() {
    _ir_hf=$1
    if command -v sha256sum >/dev/null 2>&1; then
        set -- $(sha256sum -- "$_ir_hf" 2>/dev/null) || return 1
        ir_is_sha256 "${1-}" || return 1
        printf '%s\n' "$1" | tr 'A-F' 'a-f'
        return 0
    fi
    if command -v openssl >/dev/null 2>&1; then
        _ir_hash=$(openssl dgst -sha256 -r -- "$_ir_hf" 2>/dev/null) || return 1
        set -- $_ir_hash
        ir_is_sha256 "${1-}" || return 1
        printf '%s\n' "$1" | tr 'A-F' 'a-f'
        return 0
    fi
    return 1
}

ir_hash_file_bounded() {
    _ir_hfb_file=$1
    _ir_hfb_seconds=$2
    _ir_hfb_dir=${IR_ROOT:-${TMPDIR:-/tmp}}
    _ir_hfb_out="$_ir_hfb_dir/99_diagnostics/hash_$$.$(ir_monotonic_ns).raw"
    _ir_hfb_err="${_ir_hfb_out}.stderr.raw"
    mkdir -p -- "${_ir_hfb_out%/*}" 2>/dev/null || return 1
    if command -v sha256sum >/dev/null 2>&1; then
        ir_run_bounded_command "$_ir_hfb_seconds" 4096 "$_ir_hfb_out" "$_ir_hfb_err" sha256sum -- "$_ir_hfb_file"
    elif command -v openssl >/dev/null 2>&1; then
        ir_run_bounded_command "$_ir_hfb_seconds" 4096 "$_ir_hfb_out" "$_ir_hfb_err" openssl dgst -sha256 -r -- "$_ir_hfb_file"
    else
        return 127
    fi
    _ir_hfb_rc=$?
    [ "$_ir_hfb_rc" -eq 0 ] || { rm -f -- "$_ir_hfb_out" "$_ir_hfb_err" 2>/dev/null || :; return "$_ir_hfb_rc"; }
    _ir_hfb_hash=''
    IFS=' ' read -r _ir_hfb_hash _ir_hfb_rest < "$_ir_hfb_out" || _ir_hfb_hash=''
    rm -f -- "$_ir_hfb_out" "$_ir_hfb_err" 2>/dev/null || :
    ir_is_sha256 "$_ir_hfb_hash" || return 1
    printf '%s\n' "$_ir_hfb_hash" | tr 'A-F' 'a-f'
}

ir_copy_raw() {
    _ir_src=$1
    _ir_dst=$2
    _ir_parent=${_ir_dst%/*}
    [ "$_ir_parent" = "$_ir_dst" ] || mkdir -p -- "$_ir_parent" || return 1
    _ir_tmp="${_ir_dst}.tmp.$$"
    rm -f -- "$_ir_tmp" 2>/dev/null || :
    if command -v dd >/dev/null 2>&1; then
        dd if="$_ir_src" of="$_ir_tmp" bs=1048576 2>/dev/null || {
            rm -f -- "$_ir_tmp" 2>/dev/null || :
            return 1
        }
    elif command -v cp >/dev/null 2>&1; then
        cp -- "$_ir_src" "$_ir_tmp" 2>/dev/null || {
            rm -f -- "$_ir_tmp" 2>/dev/null || :
            return 1
        }
    else
        return 1
    fi
    mv -- "$_ir_tmp" "$_ir_dst" || {
        rm -f -- "$_ir_tmp" 2>/dev/null || :
        return 1
    }
}

ir_path_hex() {
    if command -v od >/dev/null 2>&1; then
        printf '%s' "$1" | od -An -v -tx1 2>/dev/null | tr -d ' \n'
        return $?
    fi
    return 1
}

ir_bytes_to_shell_path() {
    # mountinfo escapes whitespace and backslash as octal. This decoder handles
    # only those fixed kernel escapes and never evaluates shell syntax.
    _ir_bsp=$1
    _ir_bsp=$(printf '%s' "$_ir_bsp" | sed 's/\\040/ /g; s/\\011/\t/g; s/\\012/\
/g; s/\\134/\\/g' 2>/dev/null) || return 1
    printf '%s\n' "$_ir_bsp"
}

ir_file_hex() {
    if command -v od >/dev/null 2>&1; then
        od -An -v -tx1 -- "$1" 2>/dev/null | tr -d ' \n'
        return $?
    fi
    return 1
}

ir_readlink_raw() {
    _ir_rl_link=$1
    _ir_rl_out=$2
    if command -v readlink >/dev/null 2>&1; then
        if readlink -n -- "$_ir_rl_link" > "$_ir_rl_out" 2>/dev/null; then
            return 0
        fi
        readlink -- "$_ir_rl_link" > "$_ir_rl_out" 2>/dev/null || return $?
        IR_PATH_ENCODING_DEGRADED=1
        return 0
    fi
    return 127
}

ir_stat_identity() {
    _ir_si=$1
    if command -v stat >/dev/null 2>&1; then
        stat -Lc '%d:%i:%s:%Y:%f' -- "$_ir_si" 2>/dev/null
        return $?
    fi
    return 127
}

ir_nonempty_or() {
    if [ -n "${1-}" ]; then
        printf '%s\n' "$1"
    else
        printf '%s\n' "$2"
    fi
}

ir_file_contains_line() {
    _ir_fcl_value=$1
    _ir_fcl_file=$2
    [ -r "$_ir_fcl_file" ] || return 1
    while IFS= read -r _ir_fcl_line || [ -n "$_ir_fcl_line" ]; do
        [ "$_ir_fcl_line" = "$_ir_fcl_value" ] && return 0
    done < "$_ir_fcl_file"
    return 1
}

ir_proc_start_ticks_from_line() {
    _ir_line=$1
    case "$_ir_line" in
        *') '*) _ir_after=${_ir_line##*) } ;;
        *) return 1 ;;
    esac
    set -- $_ir_after
    _ir_i=1
    for _ir_v do
        if [ "$_ir_i" -eq 20 ]; then
            ir_is_uint "$_ir_v" || return 1
            printf '%s\n' "$_ir_v"
            return 0
        fi
        _ir_i=$((_ir_i + 1))
    done
    return 1
}

ir_proc_start_ticks() {
    _ir_pid=$1
    [ -r "/proc/$_ir_pid/stat" ] || return 1
    IFS= read -r _ir_line < "/proc/$_ir_pid/stat" || return 1
    ir_proc_start_ticks_from_line "$_ir_line"
}

ir_safe_copy_if_readable() {
    _ir_sc_src=$1
    _ir_sc_dst=$2
    if [ -r "$_ir_sc_src" ]; then
        if ir_copy_raw "$_ir_sc_src" "$_ir_sc_dst"; then
            ir_record_output "${_ir_sc_dst#"$IR_ROOT"/}"
            return 0
        fi
        return 2
    fi
    return 1
}

ir_record_output() {
    _ir_ro=$1
    IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
    printf '%s\n' "$_ir_ro" >> "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
}

ir_set_action_status() {
    case $1 in
        SUCCESS|EMPTY_VALIDATED|BOUNDED_TIME|BOUNDED_COUNT|BOUNDED_BYTES|PARTIAL|DENIED|UNSUPPORTED|CHANGED_DURING_READ|INTERFERED|ERROR|ABORTED) ;;
        *) ir_die "内部错误：未知动作状态 $1" ;;
    esac
    IR_ACTION_STATUS=$1
    IR_ACTION_DETAIL=${2:-NONE}
    ir_is_safe_id "$IR_ACTION_DETAIL" || IR_ACTION_DETAIL=NON_ASCII_DETAIL_IN_STDERR
}

ir_atomic_write_text() {
    _ir_aw_path=$1
    _ir_aw_text=$2
    _ir_aw_tmp="${_ir_aw_path}.tmp.$$"
    printf '%s' "$_ir_aw_text" > "$_ir_aw_tmp" || return 1
    mv -- "$_ir_aw_tmp" "$_ir_aw_path"
}

ir_tool_available() {
    command -v "$1" >/dev/null 2>&1
}

ir_remaining_sample_budget() {
    printf '%s\n' $((SAMPLE_BUDGET_BYTES - IR_SAMPLE_BYTES_USED))
}

ir_action_time_exceeded() {
    _ir_ate_now=$(ir_now_epoch)
    ir_is_uint "$_ir_ate_now" || return 1
    ir_is_uint "${IR_ACTION_START_EPOCH:-0}" || return 1
    [ "$IR_ACTION_START_EPOCH" -gt 0 ] || return 1
    [ $((_ir_ate_now - IR_ACTION_START_EPOCH)) -ge "$ACTION_TIMEOUT_SEC" ]
}

ir_global_time_exceeded() {
    _ir_gte_now=$(ir_now_epoch)
    ir_is_uint "$_ir_gte_now" || return 1
    [ "${IR_GLOBAL_START_EPOCH:-0}" -gt 0 ] || return 1
    [ $((_ir_gte_now - IR_GLOBAL_START_EPOCH)) -ge "$GLOBAL_TIMEOUT_SEC" ]
}

ir_package_bytes() {
    if command -v du >/dev/null 2>&1 && [ -d "${IR_ROOT-}" ]; then
        _ir_pb_kb=$(du -sk -- "$IR_ROOT" 2>/dev/null) || return 1
        set -- $_ir_pb_kb
        ir_is_uint "${1-}" || return 1
        printf '%s\n' $((${1} * 1024))
        return 0
    fi
    return 1
}
