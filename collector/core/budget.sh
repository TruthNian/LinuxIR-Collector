# Bounded external-command execution. Evidence actions remain sequential; only a
# watchdog helper runs concurrently to enforce the declared deadline.
#
# The watchdog is a process tree. A background `sleep` must not inherit a
# command-substitution pipe: otherwise killing only the watchdog shell leaves
# the pipe open until the sleep expires, turning a fast hash into a full
# action-timeout wait. The implementation below detaches watchdog stdio and
# cleans up the child sleep with a process-group kill or a termination trap.

ir_process_tree_pids() {
    _ir_kpt_root=$1
    ir_is_uint "$_ir_kpt_root" || return 1
    _ir_kpt_queue=$_ir_kpt_root
    _ir_kpt_seen='|'
    _ir_kpt_list=''
    _ir_kpt_count=0
    while [ -n "$_ir_kpt_queue" ] && [ "$_ir_kpt_count" -lt 65536 ]
    do
        set -- $_ir_kpt_queue
        _ir_kpt_current=$1
        shift
        _ir_kpt_queue=$*
        case $_ir_kpt_seen in *"|$_ir_kpt_current|"*) continue ;; esac
        _ir_kpt_seen="${_ir_kpt_seen}${_ir_kpt_current}|"
        _ir_kpt_list="${_ir_kpt_list} ${_ir_kpt_current}"
        _ir_kpt_count=$((_ir_kpt_count + 1))
        _ir_kpt_children=''
        if [ -r "/proc/$_ir_kpt_current/task/$_ir_kpt_current/children" ]; then
            IFS=' ' read -r _ir_kpt_children < "/proc/$_ir_kpt_current/task/$_ir_kpt_current/children" || :
        fi
        for _ir_kpt_child in $_ir_kpt_children
        do
            ir_is_uint "$_ir_kpt_child" || continue
            case $_ir_kpt_seen in *"|$_ir_kpt_child|"*) ;; *) _ir_kpt_queue="$_ir_kpt_queue $_ir_kpt_child" ;; esac
        done
    done
    _ir_kpt_reverse=''
    for _ir_kpt_pid in $_ir_kpt_list
    do
        _ir_kpt_reverse="$_ir_kpt_pid $_ir_kpt_reverse"
    done
    printf '%s\n' "$_ir_kpt_reverse"
}

ir_signal_pid_list() {
    _ir_spl_signal=$1
    shift
    for _ir_spl_pid in "$@"
    do
        ir_is_uint "$_ir_spl_pid" || continue
        kill -"$_ir_spl_signal" "$_ir_spl_pid" 2>/dev/null || :
    done
}

ir_process_group_pids() {
    _ir_pgp_group=$1
    ir_is_uint "$_ir_pgp_group" || return 1
    for _ir_pgp_dir in /proc/[0-9]*
    do
        [ -d "$_ir_pgp_dir" ] || continue
        _ir_pgp_pid=${_ir_pgp_dir#/proc/}
        _ir_pgp_observed=$(ir_proc_pgid "$_ir_pgp_pid" 2>/dev/null) || continue
        [ "$_ir_pgp_observed" = "$_ir_pgp_group" ] && printf '%s\n' "$_ir_pgp_pid"
    done
}

ir_process_group_has_live_members() {
    _ir_pgh_group=$1
    _ir_pgh_session=${2:-}
    for _ir_pgh_pid in $(ir_process_group_pids "$_ir_pgh_group" 2>/dev/null)
    do
        [ -r "/proc/$_ir_pgh_pid/stat" ] || continue
        IFS= read -r _ir_pgh_line < "/proc/$_ir_pgh_pid/stat" || continue
        case $_ir_pgh_line in *') '*) _ir_pgh_after=${_ir_pgh_line##*) } ;; *) continue ;; esac
        set -- $_ir_pgh_after
        if [ -n "$_ir_pgh_session" ] && [ "${4:-}" != "$_ir_pgh_session" ]; then
            continue
        fi
        case ${1:-} in Z|X) ;; *) return 0 ;; esac
    done
    return 1
}

ir_wait_process_group_quiescent() {
    _ir_wpg_group=$1
    _ir_wpg_session=${2:-}
    _ir_wpg_attempts=${3:-20}
    _ir_wpg_count=0
    while ir_process_group_has_live_members "$_ir_wpg_group" "$_ir_wpg_session" && \
          [ "$_ir_wpg_count" -lt "$_ir_wpg_attempts" ]; do
        _ir_wpg_count=$((_ir_wpg_count + 1))
        sleep 0.05 2>/dev/null || return 1
    done
    ! ir_process_group_has_live_members "$_ir_wpg_group" "$_ir_wpg_session"
}

ir_kill_process_tree() {
    _ir_kpt_root=$1
    _ir_kpt_signal=${2:-TERM}
    _ir_kpt_pids=$(ir_process_tree_pids "$_ir_kpt_root" 2>/dev/null) || _ir_kpt_pids=$_ir_kpt_root
    # Descendants are signalled before their parents so waiting shells get a
    # chance to reap children instead of leaving avoidable zombies behind.
    ir_signal_pid_list "$_ir_kpt_signal" $_ir_kpt_pids
}

ir_run_bounded_command() {
    _ir_bc_requested_seconds=$1
    _ir_bc_max_bytes=$2
    _ir_bc_stdout=$3
    _ir_bc_stderr=$4
    shift 4
    _ir_bc_seconds=$(ir_effective_timeout_seconds "$_ir_bc_requested_seconds" 2>/dev/null) || return 124
    [ "$_ir_bc_seconds" -gt 0 ] || return 124
    # Avoid delayed watchdogs reusing a flag path after a PID/path collision.
    _ir_bc_timeout_flag="${_ir_bc_stdout}.timeout.$$.${RANDOM:-0}.$(ir_monotonic_ns)"
    _ir_bc_block_size=512
    _ir_bc_blocks=$(((_ir_bc_max_bytes + _ir_bc_block_size - 1) / _ir_bc_block_size))
    [ "$_ir_bc_blocks" -gt 0 ] || _ir_bc_blocks=1
    rm -f -- "$_ir_bc_timeout_flag" 2>/dev/null || :

    _ir_bc_group=0
    if [ "${IR_DISABLE_SETSID:-0}" != 1 ] && command -v setsid >/dev/null 2>&1; then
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

    if command -v sleep >/dev/null 2>&1; then
        (
            _ir_wd_sleep_pid=''
            trap '[ -n "${_ir_wd_sleep_pid:-}" ] && kill "$_ir_wd_sleep_pid" 2>/dev/null || :; exit 0' HUP INT TERM
            sleep "$_ir_bc_seconds" &
            _ir_wd_sleep_pid=$!
            wait "$_ir_wd_sleep_pid" || exit 0
            if kill -0 "$_ir_bc_pid" 2>/dev/null; then
                : > "$_ir_bc_timeout_flag"
                if [ "$_ir_bc_group" -eq 1 ]; then
                    kill -TERM "-$_ir_bc_pid" 2>/dev/null || ir_kill_process_tree "$_ir_bc_pid" TERM
                else
                    _ir_wd_tree=$(ir_process_tree_pids "$_ir_bc_pid" 2>/dev/null) || _ir_wd_tree=$_ir_bc_pid
                    ir_signal_pid_list TERM $_ir_wd_tree
                fi
                sleep 0.05 2>/dev/null || :
                if [ "$_ir_bc_group" -eq 1 ]; then
                    kill -KILL "-$_ir_bc_pid" 2>/dev/null || ir_kill_process_tree "$_ir_bc_pid" KILL
                    ir_wait_process_group_quiescent "$_ir_bc_pid" '' 20 || :
                else
                    ir_signal_pid_list KILL $_ir_wd_tree
                fi
            fi
        ) </dev/null >/dev/null 2>&1 &
        _ir_bc_watchdog=$!
    else
        _ir_bc_watchdog=''
    fi

    if wait "$_ir_bc_pid" 2>/dev/null; then
        _ir_bc_rc=0
    else
        _ir_bc_rc=$?
    fi
    if [ -n "${_ir_bc_watchdog:-}" ]; then
        if [ -f "$_ir_bc_timeout_flag" ]; then
            # The target may exit on TERM before its descendants. Let the
            # watchdog finish the captured-tree KILL phase before returning.
            :
        else
            kill -TERM "$_ir_bc_watchdog" 2>/dev/null || :
        fi
        wait "$_ir_bc_watchdog" 2>/dev/null || :
    fi
    if [ -f "$_ir_bc_timeout_flag" ]; then
        rm -f -- "$_ir_bc_timeout_flag" 2>/dev/null || :
        if [ "$_ir_bc_group" -ne 1 ]; then
            printf '%s\n' 'TIMEOUT_ISOLATION=PROCESS_TREE_FALLBACK' >> "$_ir_bc_stderr" 2>/dev/null || :
        fi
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
