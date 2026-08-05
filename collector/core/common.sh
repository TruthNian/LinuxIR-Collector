# Common primitives. This file is concatenated into the generated field script.

IR_TAB=$(printf '\t')
IR_NEWLINE='\
'
IR_CARRIAGE_RETURN=$(printf '\r')
IR_ACTION_SEQ=${IR_ACTION_SEQ:-0}
IR_CURRENT_ACTION=${IR_CURRENT_ACTION:-}
IR_CURRENT_ACTION_DIR=${IR_CURRENT_ACTION_DIR:-}
IR_ABORTING=${IR_ABORTING:-0}
IR_SAMPLE_BYTES_USED=${IR_SAMPLE_BYTES_USED:-0}
IR_ACTION_STATUS=${IR_ACTION_STATUS:-}
IR_ACTION_DETAIL=${IR_ACTION_DETAIL:-NONE}
IR_ACTION_OUTPUT_COUNT=${IR_ACTION_OUTPUT_COUNT:-0}
IR_ACTION_OUTPUT_BYTES=${IR_ACTION_OUTPUT_BYTES:-0}
IR_PACKAGE_MUTABLE=${IR_PACKAGE_MUTABLE:-1}
IR_GLOBAL_START_EPOCH=${IR_GLOBAL_START_EPOCH:-0}
IR_GLOBAL_START_MONO_SEC=${IR_GLOBAL_START_MONO_SEC:-0}
IR_GLOBAL_DEADLINE_MONO_SEC=${IR_GLOBAL_DEADLINE_MONO_SEC:-0}
IR_ACTION_DEADLINE_MONO_SEC=${IR_ACTION_DEADLINE_MONO_SEC:-0}
IR_ITEM_DEADLINE_MONO_SEC=${IR_ITEM_DEADLINE_MONO_SEC:-0}
IR_MONOTONIC_DEGRADED=${IR_MONOTONIC_DEGRADED:-0}
IR_SELF_PATH=$0
IR_CAN_REEXEC_ACTION_WORKER=${IR_CAN_REEXEC_ACTION_WORKER:-0}
IR_ACTIVE_ACTION_PID=${IR_ACTIVE_ACTION_PID:-0}
IR_ACTIVE_ACTION_START_TICKS=${IR_ACTIVE_ACTION_START_TICKS:-0}
IR_ACTIVE_ACTION_SESSION_ID=${IR_ACTIVE_ACTION_SESSION_ID:-0}
IR_ACTIVE_ACTION_GROUP=${IR_ACTIVE_ACTION_GROUP:-0}
IR_ACTIVE_ACTION_WATCHDOG_PID=${IR_ACTIVE_ACTION_WATCHDOG_PID:-0}
IR_DISABLE_SETSID=${IR_DISABLE_SETSID:-0}
IR_REQUIREMENT_INDEX_DIR=${IR_REQUIREMENT_INDEX_DIR:-}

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

ir_monotonic_sec() {
    _ir_ms_up=''
    if [ -r /proc/uptime ]; then
        IFS=' ' read -r _ir_ms_up _ir_ms_rest < /proc/uptime || _ir_ms_up=''
    fi
    case "$_ir_ms_up" in
        ''|*[!0-9.]*|.*|*.*.*) return 1 ;;
    esac
    _ir_ms_sec=${_ir_ms_up%%.*}
    ir_is_uint "$_ir_ms_sec" || return 1
    printf '%s\n' "$_ir_ms_sec"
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

ir_deadline_remaining() {
    _ir_dr_deadline=$1
    ir_is_uint "$_ir_dr_deadline" || { printf '0\n'; return 1; }
    [ "$_ir_dr_deadline" -gt 0 ] || { printf '0\n'; return 0; }
    _ir_dr_now=$(ir_monotonic_sec 2>/dev/null) || { IR_MONOTONIC_DEGRADED=1; printf '0\n'; return 1; }
    if [ "$_ir_dr_now" -ge "$_ir_dr_deadline" ]; then
        printf '0\n'
    else
        printf '%s\n' $((_ir_dr_deadline - _ir_dr_now))
    fi
}

ir_remaining_action_seconds() {
    _ir_ras_value=${ACTION_TIMEOUT_SEC:-0}
    if ir_is_uint "${IR_ACTION_DEADLINE_MONO_SEC:-0}" && [ "${IR_ACTION_DEADLINE_MONO_SEC:-0}" -gt 0 ]; then
        _ir_ras_value=$(ir_deadline_remaining "$IR_ACTION_DEADLINE_MONO_SEC") || _ir_ras_value=0
    fi
    if ir_is_uint "${IR_ITEM_DEADLINE_MONO_SEC:-0}" && [ "${IR_ITEM_DEADLINE_MONO_SEC:-0}" -gt 0 ]; then
        _ir_ras_item=$(ir_deadline_remaining "$IR_ITEM_DEADLINE_MONO_SEC") || _ir_ras_item=0
        [ "$_ir_ras_item" -lt "$_ir_ras_value" ] && _ir_ras_value=$_ir_ras_item
    fi
    printf '%s\n' "$_ir_ras_value"
}

ir_effective_timeout_seconds() {
    _ir_ets_requested=$1
    ir_is_uint "$_ir_ets_requested" || { printf '0\n'; return 1; }
    _ir_ets_best=$_ir_ets_requested
    if ir_is_uint "${IR_ACTION_DEADLINE_MONO_SEC:-0}" && [ "${IR_ACTION_DEADLINE_MONO_SEC:-0}" -gt 0 ]; then
        _ir_ets_action=$(ir_deadline_remaining "$IR_ACTION_DEADLINE_MONO_SEC") || _ir_ets_action=0
        [ "$_ir_ets_action" -lt "$_ir_ets_best" ] && _ir_ets_best=$_ir_ets_action
    fi
    if ir_is_uint "${IR_ITEM_DEADLINE_MONO_SEC:-0}" && [ "${IR_ITEM_DEADLINE_MONO_SEC:-0}" -gt 0 ]; then
        _ir_ets_item=$(ir_deadline_remaining "$IR_ITEM_DEADLINE_MONO_SEC") || _ir_ets_item=0
        [ "$_ir_ets_item" -lt "$_ir_ets_best" ] && _ir_ets_best=$_ir_ets_item
    fi
    printf '%s\n' "$_ir_ets_best"
    [ "$_ir_ets_best" -gt 0 ]
}
ir_set_item_deadline() {
    _ir_sid_seconds=$1
    ir_is_uint "$_ir_sid_seconds" || return 1
    _ir_sid_now=$(ir_monotonic_sec 2>/dev/null) || { IR_MONOTONIC_DEGRADED=1; IR_ITEM_DEADLINE_MONO_SEC=0; return 0; }
    IR_ITEM_DEADLINE_MONO_SEC=$((_ir_sid_now + _ir_sid_seconds))
    if ir_is_uint "${IR_ACTION_DEADLINE_MONO_SEC:-0}" && [ "$IR_ACTION_DEADLINE_MONO_SEC" -gt 0 ] && [ "$IR_ITEM_DEADLINE_MONO_SEC" -gt "$IR_ACTION_DEADLINE_MONO_SEC" ]; then
        IR_ITEM_DEADLINE_MONO_SEC=$IR_ACTION_DEADLINE_MONO_SEC
    fi
}

ir_clear_item_deadline() {
    IR_ITEM_DEADLINE_MONO_SEC=0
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

ir_stat_identity_bounded() {
    _ir_sib_path=$1
    _ir_sib_seconds=${2:-${ACTION_TIMEOUT_SEC:-1}}
    if [ -z "${IR_CURRENT_ACTION_DIR:-}" ] || ! command -v ir_run_bounded_command >/dev/null 2>&1; then
        ir_stat_identity "$_ir_sib_path"
        return $?
    fi
    _ir_sib_token="$$.$(ir_monotonic_ns)"
    _ir_sib_out="$IR_CURRENT_ACTION_DIR/stat_identity_${_ir_sib_token}.raw"
    _ir_sib_err="${_ir_sib_out}.stderr.raw"
    if ! command -v stat >/dev/null 2>&1; then
        return 127
    fi
    ir_run_bounded_command "$_ir_sib_seconds" 4096 "$_ir_sib_out" "$_ir_sib_err" \
        stat -Lc '%d:%i:%s:%Y:%f' -- "$_ir_sib_path"
    _ir_sib_rc=$?
    if [ "$_ir_sib_rc" -ne 0 ]; then
        [ ! -s "$_ir_sib_err" ] || cat "$_ir_sib_err" >> "$IR_CURRENT_ACTION_DIR/stderr.raw" 2>/dev/null || :
        rm -f -- "$_ir_sib_out" "$_ir_sib_err" 2>/dev/null || :
        return "$_ir_sib_rc"
    fi
    _ir_sib_value=''
    IFS= read -r _ir_sib_value < "$_ir_sib_out" || _ir_sib_value=''
    rm -f -- "$_ir_sib_out" "$_ir_sib_err" 2>/dev/null || :
    [ -n "$_ir_sib_value" ] || return 1
    printf '%s\n' "$_ir_sib_value"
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

ir_proc_pgid_from_line() {
    _ir_line=$1
    case "$_ir_line" in
        *') '*) _ir_after=${_ir_line##*) } ;;
        *) return 1 ;;
    esac
    # /proc/PID/stat fields after comm start at field 3: state, ppid, pgrp.
    set -- $_ir_after
    [ "$#" -ge 3 ] || return 1
    ir_is_uint "$3" || return 1
    printf '%s\n' "$3"
}

ir_proc_pgid() {
    _ir_pid=$1
    [ -r "/proc/$_ir_pid/stat" ] || return 1
    IFS= read -r _ir_line < "/proc/$_ir_pid/stat" || return 1
    ir_proc_pgid_from_line "$_ir_line"
}

ir_proc_session_from_line() {
    _ir_line=$1
    case "$_ir_line" in
        *') '*) _ir_after=${_ir_line##*) } ;;
        *) return 1 ;;
    esac
    # /proc/PID/stat fields after comm start at field 3: state, ppid, pgrp, session.
    set -- $_ir_after
    [ "$#" -ge 4 ] || return 1
    ir_is_uint "$4" || return 1
    printf '%s\n' "$4"
}

ir_proc_session() {
    _ir_pid=$1
    [ -r "/proc/$_ir_pid/stat" ] || return 1
    IFS= read -r _ir_line < "/proc/$_ir_pid/stat" || return 1
    ir_proc_session_from_line "$_ir_line"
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
    if ir_is_uint "${IR_ACTION_DEADLINE_MONO_SEC:-0}" && [ "${IR_ACTION_DEADLINE_MONO_SEC:-0}" -gt 0 ]; then
        _ir_ate_remaining=$(ir_deadline_remaining "$IR_ACTION_DEADLINE_MONO_SEC") || _ir_ate_remaining=0
        [ "$_ir_ate_remaining" -le 0 ]
        return $?
    fi
    _ir_ate_now=$(ir_now_epoch)
    ir_is_uint "$_ir_ate_now" || return 1
    ir_is_uint "${IR_ACTION_START_EPOCH:-0}" || return 1
    [ "$IR_ACTION_START_EPOCH" -gt 0 ] || return 1
    [ $((_ir_ate_now - IR_ACTION_START_EPOCH)) -ge "${ACTION_TIMEOUT_SEC:-0}" ]
}

ir_global_time_exceeded() {
    if ir_is_uint "${IR_GLOBAL_DEADLINE_MONO_SEC:-0}" && [ "${IR_GLOBAL_DEADLINE_MONO_SEC:-0}" -gt 0 ]; then
        _ir_gte_remaining=$(ir_deadline_remaining "$IR_GLOBAL_DEADLINE_MONO_SEC") || _ir_gte_remaining=0
        [ "$_ir_gte_remaining" -le 0 ]
        return $?
    fi
    _ir_gte_now=$(ir_now_epoch)
    ir_is_uint "$_ir_gte_now" || return 1
    [ "${IR_GLOBAL_START_EPOCH:-0}" -gt 0 ] || return 1
    [ $((_ir_gte_now - IR_GLOBAL_START_EPOCH)) -ge "${GLOBAL_TIMEOUT_SEC:-0}" ]
}

ir_runtime_state_write() {
    _ir_rsw_path=$1
    _ir_rsw_tmp="${_ir_rsw_path}.tmp.$$"
    {
        printf 'name\tvalue\n'
        printf 'state_version\t1\n'
        printf 'IR_TIER_A_COUNT\t%s\n' "${IR_TIER_A_COUNT:-0}"
        printf 'IR_SAMPLE_COMPLETE_COUNT\t%s\n' "${IR_SAMPLE_COMPLETE_COUNT:-0}"
        printf 'IR_SAMPLE_REQUEST_COUNT\t%s\n' "${IR_SAMPLE_REQUEST_COUNT:-0}"
        printf 'IR_SAMPLE_BOUNDED_COUNT\t%s\n' "${IR_SAMPLE_BOUNDED_COUNT:-0}"
        printf 'IR_SAMPLE_INCOMPLETE_COUNT\t%s\n' "${IR_SAMPLE_INCOMPLETE_COUNT:-0}"
        printf 'IR_SAMPLE_BYTES_USED\t%s\n' "${IR_SAMPLE_BYTES_USED:-0}"
        printf 'IR_ADVISORY_FAILED\t%s\n' "${IR_ADVISORY_FAILED:-0}"
        printf 'IR_ADVISORY_PARTIAL\t%s\n' "${IR_ADVISORY_PARTIAL:-0}"
        printf 'IR_PATH_ENCODING_DEGRADED\t%s\n' "${IR_PATH_ENCODING_DEGRADED:-0}"
        printf 'IR_EVIDENCE_GAP_COUNT\t%s\n' "${IR_EVIDENCE_GAP_COUNT:-0}"
        printf 'IR_PRESERVATION_REQUIRED_COUNT\t%s\n' "${IR_PRESERVATION_REQUIRED_COUNT:-0}"
        printf 'IR_PRESERVATION_COMPLETE_COUNT\t%s\n' "${IR_PRESERVATION_COMPLETE_COUNT:-0}"
        printf 'IR_PRESERVATION_BOUNDED_COUNT\t%s\n' "${IR_PRESERVATION_BOUNDED_COUNT:-0}"
        printf 'IR_PRESERVATION_INCOMPLETE_COUNT\t%s\n' "${IR_PRESERVATION_INCOMPLETE_COUNT:-0}"
        printf 'IR_PRESERVATION_UNTERMINATED_COUNT\t%s\n' "${IR_PRESERVATION_UNTERMINATED_COUNT:-0}"
        printf 'IR_TRANSACTION_BOUNDED\t%s\n' "${IR_TRANSACTION_BOUNDED:-0}"
        printf 'IR_GLOBAL_FD_BOUNDED\t%s\n' "${IR_GLOBAL_FD_BOUNDED:-0}"
        printf 'IR_NETNS_BOUNDED\t%s\n' "${IR_NETNS_BOUNDED:-0}"
        printf 'IR_CANDIDATE_BOUNDED\t%s\n' "${IR_CANDIDATE_BOUNDED:-0}"
        printf 'state_end\t1\n'
    } > "$_ir_rsw_tmp" || return 1
    mv -- "$_ir_rsw_tmp" "$_ir_rsw_path"
}

ir_runtime_state_validate() {
    _ir_rsv_path=$1
    [ -r "$_ir_rsv_path" ] || return 1
    _ir_rsv_header=0
    _ir_rsv_version=0
    _ir_rsv_end=0
    _ir_rsv_count=0
    _ir_rsv_seen='|'
    while IFS="$IR_TAB" read -r _ir_rsv_name _ir_rsv_value
    do
        if [ "$_ir_rsv_name" = name ]; then
            [ "$_ir_rsv_value" = value ] || return 1
            [ "$_ir_rsv_header" -eq 0 ] || return 1
            _ir_rsv_header=1
            continue
        fi
        case $_ir_rsv_name in
            state_version)
                [ "$_ir_rsv_value" = 1 ] || return 1
                [ "$_ir_rsv_version" -eq 0 ] || return 1
                _ir_rsv_version=1
                ;;
            state_end)
                [ "$_ir_rsv_value" = 1 ] || return 1
                [ "$_ir_rsv_end" -eq 0 ] || return 1
                _ir_rsv_end=1
                ;;
            IR_TIER_A_COUNT|IR_SAMPLE_COMPLETE_COUNT|IR_SAMPLE_REQUEST_COUNT|IR_SAMPLE_BOUNDED_COUNT|\
            IR_SAMPLE_INCOMPLETE_COUNT|IR_SAMPLE_BYTES_USED|IR_ADVISORY_FAILED|IR_ADVISORY_PARTIAL|\
            IR_PATH_ENCODING_DEGRADED|IR_EVIDENCE_GAP_COUNT|IR_PRESERVATION_REQUIRED_COUNT|\
            IR_PRESERVATION_COMPLETE_COUNT|IR_PRESERVATION_BOUNDED_COUNT|IR_PRESERVATION_INCOMPLETE_COUNT|\
            IR_PRESERVATION_UNTERMINATED_COUNT|IR_TRANSACTION_BOUNDED|IR_GLOBAL_FD_BOUNDED|\
            IR_NETNS_BOUNDED|IR_CANDIDATE_BOUNDED)
                ir_is_uint "$_ir_rsv_value" || return 1
                case $_ir_rsv_seen in *"|$_ir_rsv_name|"*) return 1 ;; esac
                _ir_rsv_seen="${_ir_rsv_seen}${_ir_rsv_name}|"
                _ir_rsv_count=$((_ir_rsv_count + 1))
                ;;
            *) return 1 ;;
        esac
    done < "$_ir_rsv_path"
    [ "$_ir_rsv_header" -eq 1 ] && [ "$_ir_rsv_version" -eq 1 ] && \
        [ "$_ir_rsv_end" -eq 1 ] && [ "$_ir_rsv_count" -eq 19 ]
}

ir_runtime_state_load() {
    _ir_rsl_path=$1
    ir_runtime_state_validate "$_ir_rsl_path" || return 1
    while IFS="$IR_TAB" read -r _ir_rsl_name _ir_rsl_value
    do
        case $_ir_rsl_name in name|state_version|state_end) continue ;; esac
        case $_ir_rsl_name in
            IR_TIER_A_COUNT|IR_SAMPLE_COMPLETE_COUNT|IR_SAMPLE_REQUEST_COUNT|IR_SAMPLE_BOUNDED_COUNT|\
            IR_SAMPLE_INCOMPLETE_COUNT|IR_SAMPLE_BYTES_USED|IR_ADVISORY_FAILED|IR_ADVISORY_PARTIAL|\
            IR_PATH_ENCODING_DEGRADED|IR_EVIDENCE_GAP_COUNT|IR_PRESERVATION_REQUIRED_COUNT|\
            IR_PRESERVATION_COMPLETE_COUNT|IR_PRESERVATION_BOUNDED_COUNT|IR_PRESERVATION_INCOMPLETE_COUNT|\
            IR_PRESERVATION_UNTERMINATED_COUNT|IR_TRANSACTION_BOUNDED|IR_GLOBAL_FD_BOUNDED|\
            IR_NETNS_BOUNDED|IR_CANDIDATE_BOUNDED)
                eval "$_ir_rsl_name=\$_ir_rsl_value"
                ;;
        esac
    done < "$_ir_rsl_path"
}

ir_refresh_sample_budget_from_artifacts() {
    _ir_rsb_total=0
    for _ir_rsb_file in "$IR_ROOT/03_samples/sha256/"*.bin "$IR_ROOT/03_samples/staging/"*
    do
        [ -f "$_ir_rsb_file" ] || continue
        _ir_rsb_size=$(ir_file_bytes "$_ir_rsb_file" 2>/dev/null) || _ir_rsb_size=0
        ir_is_uint "$_ir_rsb_size" || _ir_rsb_size=0
        _ir_rsb_total=$((_ir_rsb_total + _ir_rsb_size))
    done
    IR_SAMPLE_BYTES_USED=$_ir_rsb_total
}

ir_reconcile_runtime_counters_from_ledgers() {
    # Worker processes may be terminated at a hard boundary before publishing
    # their state commit. Append-only evidence ledgers, not uncommitted shell
    # variables, are authoritative in that case.
    IR_TIER_A_COUNT=0
    if [ -r "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv" ]; then
        while IFS="$IR_TAB" read -r _ir_rrc_priority _ir_rrc_candidate _ir_rrc_process \
            _ir_rrc_pid _ir_rrc_start _ir_rrc_tier _ir_rrc_rest
        do
            [ "$_ir_rrc_tier" = A ] && IR_TIER_A_COUNT=$((IR_TIER_A_COUNT + 1))
        done < "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv"
    fi

    IR_SAMPLE_REQUEST_COUNT=0
    if [ -r "$IR_ROOT/00_case/preservation_requirements.tsv" ]; then
        while IFS="$IR_TAB" read -r _ir_rrc_req _ir_rrc_class _ir_rrc_rest
        do
            [ "$_ir_rrc_req" = requirement_id ] && continue
            [ -n "$_ir_rrc_req" ] && IR_SAMPLE_REQUEST_COUNT=$((IR_SAMPLE_REQUEST_COUNT + 1))
        done < "$IR_ROOT/00_case/preservation_requirements.tsv"
    fi

    IR_SAMPLE_COMPLETE_COUNT=0
    IR_SAMPLE_BOUNDED_COUNT=0
    IR_SAMPLE_INCOMPLETE_COUNT=0
    if [ -r "$IR_ROOT/00_case/preservation_results.tsv" ]; then
        while IFS="$IR_TAB" read -r _ir_rrc_req _ir_rrc_attempt _ir_rrc_outcome _ir_rrc_rest
        do
            [ "$_ir_rrc_req" = requirement_id ] && continue
            [ -n "$_ir_rrc_req" ] || continue
            case $_ir_rrc_outcome in
                COMPLETE|EMPTY_VALIDATED) IR_SAMPLE_COMPLETE_COUNT=$((IR_SAMPLE_COMPLETE_COUNT + 1)) ;;
                BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)) ;;
                *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)) ;;
            esac
        done < "$IR_ROOT/00_case/preservation_results.tsv"
    fi

    IR_EVIDENCE_GAP_COUNT=0
    if [ -r "$IR_ROOT/00_case/evidence_gaps.tsv" ]; then
        while IFS="$IR_TAB" read -r _ir_rrc_gap _ir_rrc_rest
        do
            [ "$_ir_rrc_gap" = gap_id ] && continue
            [ -n "$_ir_rrc_gap" ] && IR_EVIDENCE_GAP_COUNT=$((IR_EVIDENCE_GAP_COUNT + 1))
        done < "$IR_ROOT/00_case/evidence_gaps.tsv"
    fi
    ir_refresh_sample_budget_from_artifacts 2>/dev/null || :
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
