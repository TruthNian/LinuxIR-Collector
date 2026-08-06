# Bounded external-command execution. Evidence actions remain sequential; only a
# watchdog helper runs concurrently to enforce the declared deadline.
#
# The watchdog is a process tree. A background `sleep` must not inherit a
# command-substitution pipe: otherwise killing only the watchdog shell leaves
# the pipe open until the sleep expires, turning a fast hash into a full
# action-timeout wait. The implementation below detaches watchdog stdio and
# cleans up the child sleep with a process-group kill or a termination trap.

# Successful acquisition has three identity-quality outcomes.  Zero is
# reserved for a strong identity that remained stable across the read.  A weak
# identity still preserves useful bytes but must be propagated to the caller;
# an observed identity change is never reported as success.
IR_CAPTURE_RC_WEAK_IDENTITY=${IR_CAPTURE_RC_WEAK_IDENTITY:-10}
IR_CAPTURE_RC_CHANGED_DURING_READ=${IR_CAPTURE_RC_CHANGED_DURING_READ:-11}
IR_LAST_CAPTURE_IDENTITY_STATE=${IR_LAST_CAPTURE_IDENTITY_STATE:-NOT_EVALUATED}
IR_LAST_CAPTURE_IDENTITY_SIDECAR_REF=${IR_LAST_CAPTURE_IDENTITY_SIDECAR_REF:-NONE}
IR_LAST_CAPTURE_LOGICAL_SOURCE=${IR_LAST_CAPTURE_LOGICAL_SOURCE:-NONE}
IR_LAST_CAPTURE_READ_SOURCE=${IR_LAST_CAPTURE_READ_SOURCE:-NONE}
IR_LAST_CAPTURE_SOURCE_CLASS=${IR_LAST_CAPTURE_SOURCE_CLASS:-UNKNOWN}
IR_LAST_CAPTURE_SOURCE_FSTYPE=${IR_LAST_CAPTURE_SOURCE_FSTYPE:-UNKNOWN}
IR_LAST_CAPTURE_SOURCE_CLASS_PROVIDER=${IR_LAST_CAPTURE_SOURCE_CLASS_PROVIDER:-UNKNOWN}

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

ir_append_bounded_diagnostic() {
    _ir_abd_path=$1
    _ir_abd_max_bytes=$2
    _ir_abd_line=$3
    ir_is_uint "$_ir_abd_max_bytes" || return 1
    _ir_abd_current=$(ir_file_bytes "$_ir_abd_path" 2>/dev/null) || _ir_abd_current=0
    ir_is_uint "$_ir_abd_current" || return 1
    # All internally generated boundary diagnostics are ASCII. With LC_ALL=C,
    # POSIX ${#var} therefore measures the exact byte count written by printf.
    _ir_abd_line_bytes=$(LC_ALL=C; export LC_ALL; printf '%s' "${#_ir_abd_line}")
    ir_is_uint "$_ir_abd_line_bytes" || return 1
    _ir_abd_line_bytes=$((_ir_abd_line_bytes + 1))
    [ "$_ir_abd_current" -le "$_ir_abd_max_bytes" ] || return 1
    [ "$_ir_abd_line_bytes" -le $((_ir_abd_max_bytes - _ir_abd_current)) ] || return 1
    printf '%s\n' "$_ir_abd_line" >> "$_ir_abd_path" 2>/dev/null
}

ir_evidence_allocated_bytes() {
    _ir_eab_value=$1
    _ir_eab_unit=$2
    ir_is_uint "$_ir_eab_value" || return 1
    ir_is_uint "$_ir_eab_unit" || return 1
    [ "$_ir_eab_unit" -gt 0 ] || return 1
    [ "$_ir_eab_value" -gt 0 ] || _ir_eab_value=1
    printf '%s\n' $(( ((_ir_eab_value + _ir_eab_unit - 1) / _ir_eab_unit) * _ir_eab_unit ))
}

ir_run_bounded_command() {
    _ir_bc_requested_seconds=$1
    _ir_bc_max_bytes=$2
    _ir_bc_requested_max_bytes=$_ir_bc_max_bytes
    _ir_bc_stdout=$3
    _ir_bc_stderr=$4
    shift 4
    IR_LAST_BOUNDED_STDERR_STATE=NOT_RUN
    IR_LAST_BOUNDED_BUDGET_STATE=NOT_ENFORCED
    IR_LAST_BOUNDED_REQUESTED_BYTES=$_ir_bc_requested_max_bytes
    IR_LAST_BOUNDED_EFFECTIVE_BYTES=$_ir_bc_requested_max_bytes
    ir_is_uint "$_ir_bc_max_bytes" || return 2
    [ "$_ir_bc_max_bytes" -gt 0 ] || return 2
    _ir_bc_stderr_max_bytes=${IR_BOUNDED_STDERR_MAX_BYTES:-${BOUNDED_STDERR_MAX_BYTES:-65536}}
    ir_is_uint "$_ir_bc_stderr_max_bytes" || return 2
    [ "$_ir_bc_stderr_max_bytes" -gt 0 ] || return 2
    _ir_bc_stderr_marker=IR_STDERR_TRUNCATED=YES
    _ir_bc_stderr_marker_bytes=$((${#_ir_bc_stderr_marker} + 2))
    _ir_bc_stderr_marker_sidecar="${_ir_bc_stderr}.truncated"
    [ "$#" -gt 0 ] || return 2
    _ir_bc_seconds=$(ir_effective_timeout_seconds "$_ir_bc_requested_seconds" 2>/dev/null) || return 124
    [ "$_ir_bc_seconds" -gt 0 ] || return 124

    # When either destination is inside the evidence package, reserve a small
    # allocation-granule guard for temporary flags, truncation sidecars and
    # the action's control ledgers.  The guard is deliberately conservative:
    # POSIX shell redirections have no aggregate filesystem quota, so every
    # bounded command must budget the worst allocation rather than only its
    # logical byte count.
    _ir_bc_budget_active=0
    _ir_bc_stdout_managed=0
    _ir_bc_stderr_managed=0
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ]; then
        ir_evidence_path_is_managed "$_ir_bc_stdout" && _ir_bc_stdout_managed=1 || :
        ir_evidence_path_is_managed "$_ir_bc_stderr" && _ir_bc_stderr_managed=1 || :
        ir_evidence_path_is_managed "$_ir_bc_stderr_marker_sidecar" && _ir_bc_stderr_managed=1 || :
        if [ "$_ir_bc_stdout_managed" -eq 1 ] || [ "$_ir_bc_stderr_managed" -eq 1 ]; then
            _ir_bc_budget_active=1
            if ! ir_remaining_evidence_budget >/dev/null 2>&1; then
                IR_LAST_BOUNDED_BUDGET_STATE=UNAVAILABLE
                return 125
            fi
            _ir_bc_remaining=$IR_EVIDENCE_REMAINING_BYTES
            _ir_bc_unit=$(ir_evidence_allocation_unit_bytes "$IR_ROOT")
            ir_is_uint "$_ir_bc_unit" || _ir_bc_unit=4096
            _ir_bc_guard_units=${IR_EVIDENCE_BUDGET_GUARD_UNITS:-8}
            ir_is_uint "$_ir_bc_guard_units" || _ir_bc_guard_units=8
            [ "$_ir_bc_guard_units" -gt 0 ] || _ir_bc_guard_units=1
            _ir_bc_guard=$((_ir_bc_unit * _ir_bc_guard_units))
            [ "$_ir_bc_remaining" -gt "$_ir_bc_guard" ] || {
                IR_LAST_BOUNDED_BUDGET_STATE=$IR_EVIDENCE_BUDGET_STATE
                return 125
            }
            _ir_bc_payload=$((_ir_bc_remaining - _ir_bc_guard))
            _ir_bc_stdout_cap=$_ir_bc_max_bytes
            _ir_bc_stderr_cap=$_ir_bc_stderr_max_bytes
            if [ "$_ir_bc_stdout_managed" -eq 1 ]; then
                # Diagnostics are intentionally secondary to stdout evidence.
                if [ "$_ir_bc_stderr_managed" -eq 1 ]; then
                    [ "$_ir_bc_stderr_cap" -le 65536 ] || _ir_bc_stderr_cap=65536
                    _ir_bc_stderr_alloc=$(ir_evidence_allocated_bytes "$_ir_bc_stderr_cap" "$_ir_bc_unit")
                    while [ "$_ir_bc_stderr_alloc" -ge "$_ir_bc_payload" ] && [ "$_ir_bc_stderr_cap" -gt 1 ]; do
                        _ir_bc_stderr_cap=$((_ir_bc_stderr_cap / 2))
                        [ "$_ir_bc_stderr_cap" -gt 0 ] || _ir_bc_stderr_cap=1
                        _ir_bc_stderr_alloc=$(ir_evidence_allocated_bytes "$_ir_bc_stderr_cap" "$_ir_bc_unit")
                    done
                    _ir_bc_stdout_payload=$((_ir_bc_payload - _ir_bc_stderr_alloc))
                else
                    _ir_bc_stdout_payload=$_ir_bc_payload
                fi
                # Use whole allocation units; rounding a logical cap upward
                # would let the filesystem allocate beyond the admitted
                # package budget even though RLIMIT_FSIZE was obeyed.
                _ir_bc_stdout_alloc=$(( (_ir_bc_stdout_payload / _ir_bc_unit) * _ir_bc_unit ))
                _ir_bc_stdout_cap=$_ir_bc_stdout_alloc
                [ "$_ir_bc_stdout_cap" -le "$_ir_bc_max_bytes" ] || _ir_bc_stdout_cap=$_ir_bc_max_bytes
                [ "$_ir_bc_stdout_cap" -gt 0 ] || {
                    IR_LAST_BOUNDED_BUDGET_STATE=$IR_EVIDENCE_BUDGET_STATE
                    return 125
                }
            fi
            if [ "$_ir_bc_stderr_managed" -eq 1 ]; then
                [ "$_ir_bc_stderr_cap" -le "$_ir_bc_payload" ] || _ir_bc_stderr_cap=$_ir_bc_payload
                [ "$_ir_bc_stderr_cap" -gt 0 ] || _ir_bc_stderr_cap=1
            fi
            _ir_bc_max_bytes=$_ir_bc_stdout_cap
            _ir_bc_stderr_max_bytes=$_ir_bc_stderr_cap
            IR_LAST_BOUNDED_REQUESTED_BYTES=$_ir_bc_requested_max_bytes
            IR_LAST_BOUNDED_EFFECTIVE_BYTES=$_ir_bc_max_bytes
            IR_LAST_BOUNDED_BUDGET_STATE=ENFORCED
        fi
    fi
    # A bounded runner must fail closed.  Running the target without a working
    # timer or without an enforceable file-size limit would make "bounded" a
    # misleading label and can exhaust the evidence filesystem during IR.
    command -v sleep >/dev/null 2>&1 || return 126
    sleep 0 </dev/null >/dev/null 2>&1 || return 126
    # stderr cannot share stdout's RLIMIT_FSIZE: a harmless diagnostic (dd is
    # the common case) may be larger than a deliberately tiny evidence limit,
    # while a hostile command must not grow diagnostics without bound. A pipe
    # drainer below preserves an exact prefix and discards the remainder.
    command -v dd >/dev/null 2>&1 || return 126
    # Avoid delayed watchdogs reusing a flag path after a PID/path collision.
    _ir_bc_timeout_flag="${_ir_bc_stdout}.timeout.$$.${RANDOM:-0}.$(ir_monotonic_ns)"
    _ir_bc_watchdog_error_flag="${_ir_bc_timeout_flag}.watchdog_error"
    _ir_bc_target_status="${_ir_bc_timeout_flag}.target_status"
    _ir_bc_stderr_overflow="${_ir_bc_timeout_flag}.stderr_overflow"
    _ir_bc_stderr_marker_written="${_ir_bc_timeout_flag}.stderr_marker_written"
    _ir_bc_block_size=512
    _ir_bc_blocks=$(((_ir_bc_max_bytes + _ir_bc_block_size - 1) / _ir_bc_block_size))
    [ "$_ir_bc_blocks" -gt 0 ] || _ir_bc_blocks=1
    _ir_bc_stderr_blocks=$(((_ir_bc_stderr_max_bytes + _ir_bc_block_size - 1) / _ir_bc_block_size))
    [ "$_ir_bc_stderr_blocks" -gt 0 ] || _ir_bc_stderr_blocks=1
    # Verify the effective limit, not only the builtin's exit status.  Some
    # shells return success when a lower inherited hard limit prevents the
    # requested value; that lower value is safe and is accepted explicitly.
    _ir_bc_effective_blocks=$(
        ulimit -f "$_ir_bc_blocks" 2>/dev/null || exit 126
        ulimit -f 2>/dev/null || exit 126
    ) || return 126
    ir_is_uint "$_ir_bc_effective_blocks" || return 126
    [ "$_ir_bc_effective_blocks" -le "$_ir_bc_blocks" ] || return 126
    _ir_bc_effective_stderr_blocks=$(
        ulimit -f "$_ir_bc_stderr_blocks" 2>/dev/null || exit 126
        ulimit -f 2>/dev/null || exit 126
    ) || return 126
    ir_is_uint "$_ir_bc_effective_stderr_blocks" || return 126
    [ "$_ir_bc_effective_stderr_blocks" -le "$_ir_bc_stderr_blocks" ] || return 126
    rm -f -- "$_ir_bc_timeout_flag" "$_ir_bc_watchdog_error_flag" \
        "$_ir_bc_target_status" "$_ir_bc_stderr_overflow" \
        "$_ir_bc_stderr_marker_written" "$_ir_bc_stderr_marker_sidecar" \
        2>/dev/null || :

    # stdout remains protected by RLIMIT_FSIZE. stderr is an anonymous pipe
    # consumed by a sibling which saves at most the independent diagnostic cap,
    # probes one extra byte to record truncation, and drains the rest. Draining
    # is essential: closing the pipe at the cap would SIGPIPE the target and
    # corrupt its true exit status. A sidecar preserves that status because
    # POSIX shells do not provide pipefail.
    _ir_bc_runner='
        blocks=$1
        stdout_path=$2
        stderr_path=$3
        status_path=$4
        overflow_path=$5
        stderr_max=$6
        stderr_blocks=$7
        stderr_marker=$8
        marker_bytes=$9
        marker_sidecar=${10}
        marker_written=${11}
        shift 11
        (
            trap "exit 125" XFSZ 2>/dev/null || :
            if ! ulimit -f "$blocks" 2>/dev/null; then
                printf "%s\n" 126 > "$status_path" 2>/dev/null || exit 126
                exit 0
            fi
            effective=$(ulimit -f 2>/dev/null) || {
                printf "%s\n" 126 > "$status_path" 2>/dev/null || exit 126
                exit 0
            }
            case $effective in
                ""|*[!0-9]*) target_rc=126 ;;
                *)
                    if [ "$effective" -le "$blocks" ]; then
                        if "$@" > "$stdout_path"; then
                            target_rc=0
                        else
                            target_rc=$?
                        fi
                    else
                        target_rc=126
                    fi
                    ;;
            esac
            printf "%s\n" "$target_rc" > "$status_path" 2>/dev/null || exit 126
            exit 0
        ) 2>&1 | (
            drain_rc=0
            trap "exit 126" XFSZ 2>/dev/null || :
            if ! ulimit -f "$stderr_blocks" 2>/dev/null; then
                exit 126
            fi
            drain_effective=$(ulimit -f 2>/dev/null) || exit 126
            case $drain_effective in ""|*[!0-9]*) exit 126 ;; esac
            [ "$drain_effective" -le "$stderr_blocks" ] || exit 126
            capture_max=$stderr_max
            inline_marker=0
            if [ "$stderr_max" -ge "$marker_bytes" ]; then
                capture_max=$((stderr_max - marker_bytes))
                inline_marker=1
            fi
            if [ "$capture_max" -gt 0 ]; then
                command dd bs=1 count="$capture_max" of="$stderr_path" 2>/dev/null || drain_rc=126
            else
                : > "$stderr_path" 2>/dev/null || drain_rc=126
            fi
            command dd bs=1 count=1 of="$overflow_path" 2>/dev/null || drain_rc=126
            if [ -s "$overflow_path" ]; then
                # Always publish a fixed-size sidecar. Callers often discard a
                # successful command stderr file, so an inline marker alone
                # would not make diagnostic truncation persist in the package.
                printf "%s\n" "$stderr_marker" > "$marker_sidecar" \
                    2>/dev/null || drain_rc=126
                if [ "$inline_marker" -eq 1 ]; then
                    if printf "\n%s\n" "$stderr_marker" >> "$stderr_path" 2>/dev/null; then
                        : > "$marker_written" 2>/dev/null || :
                    else
                        drain_rc=126
                    fi
                fi
            fi
            command dd bs=65536 of=/dev/null 2>/dev/null || drain_rc=126
            exit "$drain_rc"
        )
        drain_rc=$?
        [ "$drain_rc" -eq 0 ] || exit 126
        [ -r "$status_path" ] || exit 126
        IFS= read -r target_rc < "$status_path" || exit 126
        case $target_rc in ""|*[!0-9]*) exit 126 ;; esac
        [ "$target_rc" -le 255 ] || exit 126
        exit "$target_rc"
    '

    _ir_bc_group=0
    if [ "${IR_DISABLE_SETSID:-0}" != 1 ] && command -v setsid >/dev/null 2>&1; then
        setsid sh -c "$_ir_bc_runner" sh "$_ir_bc_blocks" "$_ir_bc_stdout" \
            "$_ir_bc_stderr" "$_ir_bc_target_status" "$_ir_bc_stderr_overflow" \
            "$_ir_bc_stderr_max_bytes" "$_ir_bc_stderr_blocks" \
            "$_ir_bc_stderr_marker" "$_ir_bc_stderr_marker_bytes" \
            "$_ir_bc_stderr_marker_sidecar" "$_ir_bc_stderr_marker_written" \
            "$@" </dev/null >/dev/null 2>/dev/null &
        _ir_bc_group=1
    else
        sh -c "$_ir_bc_runner" sh "$_ir_bc_blocks" "$_ir_bc_stdout" \
            "$_ir_bc_stderr" "$_ir_bc_target_status" "$_ir_bc_stderr_overflow" \
            "$_ir_bc_stderr_max_bytes" "$_ir_bc_stderr_blocks" \
            "$_ir_bc_stderr_marker" "$_ir_bc_stderr_marker_bytes" \
            "$_ir_bc_stderr_marker_sidecar" "$_ir_bc_stderr_marker_written" \
            "$@" </dev/null >/dev/null 2>/dev/null &
    fi
    _ir_bc_pid=$!

    (
        _ir_wd_sleep_pid=''
        trap '[ -n "${_ir_wd_sleep_pid:-}" ] && kill "$_ir_wd_sleep_pid" 2>/dev/null || :; exit 0' HUP INT TERM
        sleep "$_ir_bc_seconds" &
        _ir_wd_sleep_pid=$!
        if wait "$_ir_wd_sleep_pid"; then
            _ir_wd_state=TIMEOUT
        else
            _ir_wd_state=WATCHDOG_ERROR
            : > "$_ir_bc_watchdog_error_flag"
        fi
        if kill -0 "$_ir_bc_pid" 2>/dev/null; then
            [ "$_ir_wd_state" != TIMEOUT ] || : > "$_ir_bc_timeout_flag"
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

    if wait "$_ir_bc_pid" 2>/dev/null; then
        _ir_bc_rc=0
    else
        _ir_bc_rc=$?
    fi
    if [ -f "$_ir_bc_timeout_flag" ] || [ -f "$_ir_bc_watchdog_error_flag" ]; then
        # The target may exit on TERM before its descendants. Let the watchdog
        # finish the captured-tree KILL phase before returning.
        :
    else
        kill -TERM "$_ir_bc_watchdog" 2>/dev/null || :
    fi
    wait "$_ir_bc_watchdog" 2>/dev/null || :
    if [ -s "$_ir_bc_stderr_overflow" ]; then
        IR_LAST_BOUNDED_STDERR_STATE=TRUNCATED
        if [ ! -f "$_ir_bc_stderr_marker_written" ] && \
           [ ! -f "$_ir_bc_stderr_marker_sidecar" ]; then
            # A timeout may kill the drainer between detecting overflow and
            # publishing its marker. Keep that state visible without changing
            # the already captured target return classification.
            printf '%s\n' "$_ir_bc_stderr_marker" > "$_ir_bc_stderr_marker_sidecar" \
                2>/dev/null || IR_LAST_BOUNDED_STDERR_STATE=TRUNCATED_UNMARKED
        fi
        case $_ir_bc_stderr_marker_sidecar in
            "$IR_ROOT"/*)
                if [ -n "${IR_CURRENT_ACTION_DIR:-}" ] && \
                   [ -f "$IR_CURRENT_ACTION_DIR/artifact_refs.txt" ] && \
                   command -v ir_record_output >/dev/null 2>&1; then
                    ir_record_output "${_ir_bc_stderr_marker_sidecar#"$IR_ROOT"/}" || :
                fi
                ;;
        esac
    else
        IR_LAST_BOUNDED_STDERR_STATE=COMPLETE
    fi
    rm -f -- "$_ir_bc_target_status" "$_ir_bc_stderr_overflow" \
        "$_ir_bc_stderr_marker_written" 2>/dev/null || :
    _ir_bc_budget_violation=0
    if [ "$_ir_bc_budget_active" -eq 1 ]; then
        if ir_evidence_budget_postwrite_check; then
            IR_LAST_BOUNDED_BUDGET_STATE=WITHIN_BUDGET
        else
            _ir_bc_budget_violation=1
            IR_LAST_BOUNDED_BUDGET_STATE=${IR_EVIDENCE_POSTWRITE_STATE:-UNAVAILABLE}
        fi
    fi
    if [ -f "$_ir_bc_watchdog_error_flag" ]; then
        rm -f -- "$_ir_bc_timeout_flag" "$_ir_bc_watchdog_error_flag" 2>/dev/null || :
        ir_append_bounded_diagnostic "$_ir_bc_stderr" "$_ir_bc_stderr_max_bytes" \
            'BOUNDARY_SETUP=WATCHDOG_FAILED' || :
        return 126
    fi
    if [ -f "$_ir_bc_timeout_flag" ]; then
        rm -f -- "$_ir_bc_timeout_flag" "$_ir_bc_watchdog_error_flag" 2>/dev/null || :
        if [ "$_ir_bc_group" -ne 1 ]; then
            ir_append_bounded_diagnostic "$_ir_bc_stderr" "$_ir_bc_stderr_max_bytes" \
                'TIMEOUT_ISOLATION=PROCESS_TREE_FALLBACK' || :
        fi
        return 124
    fi
    rm -f -- "$_ir_bc_watchdog_error_flag" 2>/dev/null || :
    _ir_bc_stdout_bytes=$(ir_file_bytes "$_ir_bc_stdout" 2>/dev/null) || _ir_bc_stdout_bytes=0
    if [ "$_ir_bc_rc" -eq 125 ] || \
       [ "$_ir_bc_stdout_bytes" -ge "$_ir_bc_max_bytes" ]; then
        return 125
    fi
    [ "$_ir_bc_budget_violation" -eq 0 ] || return 125
    return "$_ir_bc_rc"
}

ir_copy_file_bounded() {
    _ir_cfb_source=$1
    _ir_cfb_destination=$2
    _ir_cfb_seconds=$3
    _ir_cfb_max_bytes=$4
    _ir_cfb_stderr=$5
    IR_LAST_COPY_PROVIDER=NONE
    if command -v dd >/dev/null 2>&1; then
        IR_LAST_COPY_PROVIDER=DD
        ir_run_bounded_command "$_ir_cfb_seconds" "$_ir_cfb_max_bytes" \
            "$_ir_cfb_destination" "$_ir_cfb_stderr" \
            dd "if=$_ir_cfb_source" bs=1048576
        return $?
    fi
    if command -v cat >/dev/null 2>&1; then
        IR_LAST_COPY_PROVIDER=CAT
        ir_run_bounded_command "$_ir_cfb_seconds" "$_ir_cfb_max_bytes" \
            "$_ir_cfb_destination" "$_ir_cfb_stderr" cat "$_ir_cfb_source"
        return $?
    fi
    return 127
}

ir_copy_prefix_bounded() {
    _ir_cpb_source=$1
    _ir_cpb_destination=$2
    _ir_cpb_bytes=$3
    _ir_cpb_seconds=$4
    _ir_cpb_stderr=$5
    ir_is_uint "$_ir_cpb_bytes" || return 2
    [ "$_ir_cpb_bytes" -gt 0 ] || return 2
    _ir_cpb_output_limit=$((_ir_cpb_bytes + 1))
    if command -v head >/dev/null 2>&1 && head -c 0 /dev/null >/dev/null 2>&1; then
        IR_LAST_COPY_PROVIDER=HEAD_C
        ir_run_bounded_command "$_ir_cpb_seconds" "$_ir_cpb_output_limit" \
            "$_ir_cpb_destination" "$_ir_cpb_stderr" \
            head -c "$_ir_cpb_bytes" "$_ir_cpb_source"
        return $?
    fi
    if command -v dd >/dev/null 2>&1; then
        IR_LAST_COPY_PROVIDER=DD_BYTE_PREFIX
        ir_run_bounded_command "$_ir_cpb_seconds" "$_ir_cpb_output_limit" \
            "$_ir_cpb_destination" "$_ir_cpb_stderr" \
            dd "if=$_ir_cpb_source" bs=1 "count=$_ir_cpb_bytes"
        return $?
    fi
    return 127
}

ir_copy_tail_bounded() {
    _ir_ctb_source=$1
    _ir_ctb_destination=$2
    _ir_ctb_bytes=$3
    _ir_ctb_seconds=$4
    _ir_ctb_stderr=$5
    ir_is_uint "$_ir_ctb_bytes" || return 2
    [ "$_ir_ctb_bytes" -gt 0 ] || return 2
    _ir_ctb_output_limit=$((_ir_ctb_bytes + 1))
    if command -v tail >/dev/null 2>&1 && tail -c 0 /dev/null >/dev/null 2>&1; then
        IR_LAST_COPY_PROVIDER=TAIL_C
        ir_run_bounded_command "$_ir_ctb_seconds" "$_ir_ctb_output_limit" \
            "$_ir_ctb_destination" "$_ir_ctb_stderr" \
            tail -c "$_ir_ctb_bytes" "$_ir_ctb_source"
        return $?
    fi
    return 127
}

ir_capture_source_statfs() {
    _ir_css_path=$1
    command -v stat >/dev/null 2>&1 || return 127
    _ir_css_value=$(LC_ALL=C stat -L -f -c '%T' -- "$_ir_css_path" 2>/dev/null) || \
        _ir_css_value=$(LC_ALL=C stat -L -f -c '%T' "$_ir_css_path" 2>/dev/null) || \
        _ir_css_value=$(LC_ALL=C stat -f -c '%T' "$_ir_css_path" 2>/dev/null) || return 1
    ir_is_safe_id "$_ir_css_value" || return 1
    printf '%s\n' "$_ir_css_value"
}

ir_capture_source_classify() {
    _ir_csc_path=$1
    IR_CAPTURE_CLASSIFY_CLASS=STRICT_REGULAR
    IR_CAPTURE_CLASSIFY_FSTYPE=UNKNOWN
    IR_CAPTURE_CLASSIFY_PROVIDER=DEFAULT
    case $_ir_csc_path in
        /proc/*|/sys/*)
            _ir_csc_fstype=$(ir_capture_source_statfs "$_ir_csc_path" 2>/dev/null) || \
                _ir_csc_fstype=UNKNOWN
            if [ "$_ir_csc_fstype" != UNKNOWN ]; then
                IR_CAPTURE_CLASSIFY_FSTYPE=$_ir_csc_fstype
                IR_CAPTURE_CLASSIFY_PROVIDER=STATFS
                case $_ir_csc_fstype in
                    proc|procfs|sysfs|securityfs|selinuxfs|cgroup|cgroup2|debugfs|tracefs|configfs|pstore|efivarfs|bpf|mqueue|devpts|fusectl)
                        IR_CAPTURE_CLASSIFY_CLASS=DYNAMIC_PSEUDO
                        ;;
                esac
                return 0
            fi
            # Without statfs, prefer an explicitly weak snapshot for kernel
            # pseudo-files.  Paths that traverse procfs magic links into a
            # regular filesystem stay strict rather than being weakened only
            # because their lexical path begins with /proc.
            case $_ir_csc_path in
                /proc/[0-9]*/root/*|/proc/[0-9]*/cwd/*|/proc/[0-9]*/fd/*/*)
                    IR_CAPTURE_CLASSIFY_PROVIDER=PATH_ESCAPE_FALLBACK
                    ;;
                *)
                    IR_CAPTURE_CLASSIFY_CLASS=DYNAMIC_PSEUDO
                    IR_CAPTURE_CLASSIFY_PROVIDER=PATH_FALLBACK
                    ;;
            esac
            ;;
    esac
}

ir_capture_source_plan() {
    _ir_csp_logical=$1
    _ir_csp_read=$_ir_csp_logical
    case $_ir_csp_logical in
        /proc/self) _ir_csp_read="/proc/$$" ;;
        /proc/self/*) _ir_csp_read="/proc/$$/${_ir_csp_logical#/proc/self/}" ;;
    esac
    ir_capture_source_classify "$_ir_csp_read" || return 1
    IR_LAST_CAPTURE_LOGICAL_SOURCE=$_ir_csp_logical
    IR_LAST_CAPTURE_READ_SOURCE=$_ir_csp_read
    IR_LAST_CAPTURE_SOURCE_CLASS=$IR_CAPTURE_CLASSIFY_CLASS
    IR_LAST_CAPTURE_SOURCE_FSTYPE=$IR_CAPTURE_CLASSIFY_FSTYPE
    IR_LAST_CAPTURE_SOURCE_CLASS_PROVIDER=$IR_CAPTURE_CLASSIFY_PROVIDER
}

ir_capture_pre_identity() {
    _ir_cpi_source=$1
    if _ir_cpi_identity=$(ir_file_identity "$_ir_cpi_source" 2>/dev/null); then
        ir_identity_decode "$_ir_cpi_identity" || return 1
        IR_CAPTURE_PRE_IDENTITY=$_ir_cpi_identity
        IR_CAPTURE_PRE_SIZE=$IR_IDENTITY_SIZE
        return 0
    fi
    [ "$IR_LAST_CAPTURE_SOURCE_CLASS" = DYNAMIC_PSEUDO ] || return 1
    IR_CAPTURE_PRE_IDENTITY=UNAVAILABLE
    IR_CAPTURE_PRE_SIZE=UNKNOWN
    return 0
}

ir_capture_identity_reset() {
    IR_LAST_CAPTURE_IDENTITY_STATE=NOT_EVALUATED
    IR_LAST_CAPTURE_IDENTITY_SIDECAR_REF=NONE
    IR_LAST_CAPTURE_PRE_STRENGTH=UNKNOWN
    IR_LAST_CAPTURE_POST_STRENGTH=UNKNOWN
    IR_LAST_CAPTURE_LOGICAL_SOURCE=NONE
    IR_LAST_CAPTURE_READ_SOURCE=NONE
    IR_LAST_CAPTURE_SOURCE_CLASS=UNKNOWN
    IR_LAST_CAPTURE_SOURCE_FSTYPE=UNKNOWN
    IR_LAST_CAPTURE_SOURCE_CLASS_PROVIDER=UNKNOWN
}

ir_capture_dynamic_identity_sidecar() {
    _ir_cds_destination=$1
    _ir_cds_pre=$2
    _ir_cds_post=$3
    _ir_cds_initial_class=$IR_LAST_CAPTURE_SOURCE_CLASS
    _ir_cds_initial_fstype=$IR_LAST_CAPTURE_SOURCE_FSTYPE
    _ir_cds_initial_provider=$IR_LAST_CAPTURE_SOURCE_CLASS_PROVIDER
    _ir_cds_pre_provider=UNAVAILABLE
    _ir_cds_pre_strength=UNKNOWN
    _ir_cds_post_provider=UNAVAILABLE
    _ir_cds_post_strength=UNKNOWN
    if [ "$_ir_cds_pre" != UNAVAILABLE ] && ir_identity_decode "$_ir_cds_pre"; then
        _ir_cds_pre_provider=$IR_IDENTITY_PROVIDER
        _ir_cds_pre_strength=$IR_IDENTITY_STRENGTH
    fi
    if [ "$_ir_cds_post" != UNAVAILABLE ] && ir_identity_decode "$_ir_cds_post"; then
        _ir_cds_post_provider=$IR_IDENTITY_PROVIDER
        _ir_cds_post_strength=$IR_IDENTITY_STRENGTH
    fi
    IR_LAST_CAPTURE_PRE_STRENGTH=$_ir_cds_pre_strength
    IR_LAST_CAPTURE_POST_STRENGTH=$_ir_cds_post_strength

    ir_capture_source_classify "$IR_LAST_CAPTURE_READ_SOURCE" || :
    _ir_cds_post_class=${IR_CAPTURE_CLASSIFY_CLASS:-UNKNOWN}
    _ir_cds_post_fstype=${IR_CAPTURE_CLASSIFY_FSTYPE:-UNKNOWN}
    _ir_cds_post_class_provider=${IR_CAPTURE_CLASSIFY_PROVIDER:-UNKNOWN}
    _ir_cds_state=WEAKLY_OBSERVED
    _ir_cds_change_reason=NONE
    if [ "$_ir_cds_pre" != UNAVAILABLE ] && [ "$_ir_cds_post" = UNAVAILABLE ]; then
        _ir_cds_state=CHANGED_DURING_READ
        _ir_cds_change_reason=SOURCE_DISAPPEARED
    elif [ "$_ir_cds_initial_fstype" != UNKNOWN ] && \
         [ "$_ir_cds_post_fstype" != UNKNOWN ] && \
         [ "$_ir_cds_initial_fstype" != "$_ir_cds_post_fstype" ]; then
        _ir_cds_state=CHANGED_DURING_READ
        _ir_cds_change_reason=SOURCE_FILESYSTEM_CHANGED
    elif [ "$_ir_cds_initial_class" = DYNAMIC_PSEUDO ] && \
         [ "$_ir_cds_post_class" = STRICT_REGULAR ] && \
         [ "$_ir_cds_post_class_provider" = STATFS ]; then
        _ir_cds_state=CHANGED_DURING_READ
        _ir_cds_change_reason=SOURCE_CLASS_CHANGED
    fi
    IR_LAST_CAPTURE_IDENTITY_STATE=$_ir_cds_state
    _ir_cds_logical_hex=$(ir_path_hex "$IR_LAST_CAPTURE_LOGICAL_SOURCE" 2>/dev/null) || \
        _ir_cds_logical_hex=UNAVAILABLE
    _ir_cds_read_hex=$(ir_path_hex "$IR_LAST_CAPTURE_READ_SOURCE" 2>/dev/null) || \
        _ir_cds_read_hex=UNAVAILABLE
    {
        printf 'field\tvalue\n'
        printf 'identity_state\t%s\n' "$_ir_cds_state"
        printf 'capture_policy\tDYNAMIC_SNAPSHOT\n'
        printf 'source_class\tDYNAMIC_PSEUDO\n'
        printf 'source_fstype\t%s\n' "$_ir_cds_initial_fstype"
        printf 'source_class_provider\t%s\n' "$_ir_cds_initial_provider"
        printf 'post_source_class\t%s\n' "$_ir_cds_post_class"
        printf 'post_source_fstype\t%s\n' "$_ir_cds_post_fstype"
        printf 'post_source_class_provider\t%s\n' "$_ir_cds_post_class_provider"
        printf 'logical_source_hex\t%s\n' "$_ir_cds_logical_hex"
        printf 'read_source_hex\t%s\n' "$_ir_cds_read_hex"
        printf 'effective_strength\tWEAK\n'
        printf 'change_reason\t%s\n' "$_ir_cds_change_reason"
        printf 'pre_provider\t%s\n' "$_ir_cds_pre_provider"
        printf 'pre_strength\t%s\n' "$_ir_cds_pre_strength"
        printf 'post_provider\t%s\n' "$_ir_cds_post_provider"
        printf 'post_strength\t%s\n' "$_ir_cds_post_strength"
        printf 'pre_identity\t%s\n' "$_ir_cds_pre"
        printf 'post_identity\t%s\n' "$_ir_cds_post"
    } > "${_ir_cds_destination}.identity.tsv" || return 1
    IR_LAST_CAPTURE_IDENTITY_SIDECAR_REF="${_ir_cds_destination#"$IR_ROOT"/}.identity.tsv"
    ir_record_output "$IR_LAST_CAPTURE_IDENTITY_SIDECAR_REF" || return 1
    [ "$_ir_cds_state" != CHANGED_DURING_READ ] || \
        return "$IR_CAPTURE_RC_CHANGED_DURING_READ"
    return "$IR_CAPTURE_RC_WEAK_IDENTITY"
}

ir_capture_identity_sidecar() {
    _ir_cis_destination=$1
    _ir_cis_pre=$2
    _ir_cis_post=$3
    ir_identity_decode "$_ir_cis_pre" || return 1
    _ir_cis_pre_provider=$IR_IDENTITY_PROVIDER
    _ir_cis_pre_strength=$IR_IDENTITY_STRENGTH
    IR_LAST_CAPTURE_PRE_STRENGTH=$_ir_cis_pre_strength
    if ir_identity_decode "$_ir_cis_post"; then
        _ir_cis_post_provider=$IR_IDENTITY_PROVIDER
        _ir_cis_post_strength=$IR_IDENTITY_STRENGTH
    else
        _ir_cis_post_provider=UNAVAILABLE
        _ir_cis_post_strength=UNKNOWN
    fi
    IR_LAST_CAPTURE_POST_STRENGTH=$_ir_cis_post_strength
    if [ "$_ir_cis_pre" = "$_ir_cis_post" ]; then
        case $_ir_cis_pre_strength in
            STRONG|CONTENT_STRONG) _ir_cis_state=STRONG_STABLE ;;
            *) _ir_cis_state=WEAKLY_OBSERVED ;;
        esac
    else
        _ir_cis_state=CHANGED_DURING_READ
    fi
    IR_LAST_CAPTURE_IDENTITY_STATE=$_ir_cis_state
    case $_ir_cis_state in STRONG_STABLE) return 0 ;; esac
    {
        printf 'field\tvalue\n'
        printf 'identity_state\t%s\n' "$_ir_cis_state"
        printf 'pre_provider\t%s\n' "$_ir_cis_pre_provider"
        printf 'pre_strength\t%s\n' "$_ir_cis_pre_strength"
        printf 'post_provider\t%s\n' "$_ir_cis_post_provider"
        printf 'post_strength\t%s\n' "$_ir_cis_post_strength"
        printf 'pre_identity\t%s\n' "$_ir_cis_pre"
        printf 'post_identity\t%s\n' "$_ir_cis_post"
    } > "${_ir_cis_destination}.identity.tsv" || return 1
    IR_LAST_CAPTURE_IDENTITY_SIDECAR_REF="${_ir_cis_destination#"$IR_ROOT"/}.identity.tsv"
    ir_record_output "$IR_LAST_CAPTURE_IDENTITY_SIDECAR_REF" || return 1
    case $_ir_cis_state in
        WEAKLY_OBSERVED) return "$IR_CAPTURE_RC_WEAK_IDENTITY" ;;
        CHANGED_DURING_READ) return "$IR_CAPTURE_RC_CHANGED_DURING_READ" ;;
    esac
    return 1
}

ir_capture_identity_after_read() {
    _ir_ciar_source=$1
    _ir_ciar_destination=$2
    _ir_ciar_pre=$3
    _ir_ciar_post=$(ir_file_identity "$_ir_ciar_source" 2>/dev/null) || _ir_ciar_post=UNAVAILABLE
    if [ "$IR_LAST_CAPTURE_SOURCE_CLASS" = DYNAMIC_PSEUDO ]; then
        ir_capture_dynamic_identity_sidecar "$_ir_ciar_destination" "$_ir_ciar_pre" "$_ir_ciar_post"
        return $?
    fi
    ir_capture_identity_sidecar "$_ir_ciar_destination" "$_ir_ciar_pre" "$_ir_ciar_post"
}

ir_capture_small_file() {
    _ir_csf_source=$1
    _ir_csf_destination=$2
    _ir_csf_max_bytes=$3
    ir_capture_identity_reset
    ir_capture_source_plan "$_ir_csf_source" || return 1
    _ir_csf_source=$IR_LAST_CAPTURE_READ_SOURCE
    [ -e "$_ir_csf_source" ] || return 4
    if [ -L "$_ir_csf_source" ]; then
        IR_LAST_CAPTURE_IDENTITY_STATE=NOT_APPLICABLE_SYMLINK
        ir_readlink_raw "$_ir_csf_source" "${_ir_csf_destination}.symlink.raw" || return 1
        ir_record_output "${_ir_csf_destination#"$IR_ROOT"/}.symlink.raw"
        return 0
    fi
    [ -f "$_ir_csf_source" ] || return 4
    ir_capture_pre_identity "$_ir_csf_source" || return 1
    _ir_csf_identity=$IR_CAPTURE_PRE_IDENTITY
    _ir_csf_size=$IR_CAPTURE_PRE_SIZE
    if ir_is_uint "$_ir_csf_size" && [ "$_ir_csf_size" -gt "$_ir_csf_max_bytes" ]; then
        IR_LAST_CAPTURE_IDENTITY_STATE=PRE_READ_ONLY
        printf '%s\n' "$_ir_csf_identity" > "${_ir_csf_destination}.oversize_identity.raw"
        ir_record_output "${_ir_csf_destination#"$IR_ROOT"/}.oversize_identity.raw"
        return 125
    fi
    _ir_csf_stage="${_ir_csf_destination}.copy.$$"
    _ir_csf_stderr="${_ir_csf_stage}.stderr.raw"
    _ir_csf_limit=$((_ir_csf_max_bytes + 1))
    if ir_copy_file_bounded "$_ir_csf_source" "$_ir_csf_stage" \
        "${ACTION_TIMEOUT_SEC:-30}" "$_ir_csf_limit" "$_ir_csf_stderr"; then
        _ir_csf_rc=0
    else
        _ir_csf_rc=$?
    fi
    _ir_csf_observed=$(ir_file_bytes "$_ir_csf_stage" 2>/dev/null) || _ir_csf_observed=0
    if [ "$_ir_csf_rc" -eq 125 ] || [ "$_ir_csf_observed" -gt "$_ir_csf_max_bytes" ]; then
        rm -f -- "$_ir_csf_stage" "$_ir_csf_stderr" 2>/dev/null || :
        printf '%s\n' "$_ir_csf_identity" > "${_ir_csf_destination}.oversize_identity.raw"
        ir_record_output "${_ir_csf_destination#"$IR_ROOT"/}.oversize_identity.raw"
        return 125
    fi
    if [ "$_ir_csf_rc" -ne 0 ]; then
        rm -f -- "$_ir_csf_stage" "$_ir_csf_stderr" 2>/dev/null || :
        return "$_ir_csf_rc"
    fi
    if ! mv -- "$_ir_csf_stage" "$_ir_csf_destination"; then
        rm -f -- "$_ir_csf_stage" "$_ir_csf_stderr" 2>/dev/null || :
        return 1
    fi
    rm -f -- "$_ir_csf_stderr" 2>/dev/null || :
    ir_record_output "${_ir_csf_destination#"$IR_ROOT"/}"
    if ir_capture_identity_after_read "$_ir_csf_source" "$_ir_csf_destination" "$_ir_csf_identity"; then
        _ir_csf_identity_rc=0
    else
        _ir_csf_identity_rc=$?
    fi
    return "$_ir_csf_identity_rc"
}

ir_capture_bounded_file() {
    _ir_cbf_source=$1
    _ir_cbf_destination=$2
    _ir_cbf_max_bytes=$3
    ir_capture_identity_reset
    ir_capture_source_plan "$_ir_cbf_source" || return 1
    _ir_cbf_source=$IR_LAST_CAPTURE_READ_SOURCE
    [ -e "$_ir_cbf_source" ] || return 4
    if [ -L "$_ir_cbf_source" ]; then
        IR_LAST_CAPTURE_IDENTITY_STATE=NOT_APPLICABLE_SYMLINK
        ir_readlink_raw "$_ir_cbf_source" "${_ir_cbf_destination}.symlink.raw" || return 1
        ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.symlink.raw"
        return 0
    fi
    [ -f "$_ir_cbf_source" ] || return 4
    ir_capture_pre_identity "$_ir_cbf_source" || return 1
    _ir_cbf_identity=$IR_CAPTURE_PRE_IDENTITY
    _ir_cbf_size=$IR_CAPTURE_PRE_SIZE
    if ! ir_is_uint "$_ir_cbf_size" || [ "$_ir_cbf_size" -le "$_ir_cbf_max_bytes" ]; then
        _ir_cbf_stage="${_ir_cbf_destination}.copy.$$"
        _ir_cbf_stderr="${_ir_cbf_stage}.stderr.raw"
        _ir_cbf_limit=$((_ir_cbf_max_bytes + 1))
        if ir_copy_file_bounded "$_ir_cbf_source" "$_ir_cbf_stage" \
            "${ACTION_TIMEOUT_SEC:-30}" "$_ir_cbf_limit" "$_ir_cbf_stderr"; then
            _ir_cbf_rc=0
        else
            _ir_cbf_rc=$?
        fi
        _ir_cbf_observed=$(ir_file_bytes "$_ir_cbf_stage" 2>/dev/null) || _ir_cbf_observed=0
        if [ "$_ir_cbf_rc" -eq 125 ] || [ "$_ir_cbf_observed" -gt "$_ir_cbf_max_bytes" ]; then
            rm -f -- "$_ir_cbf_stderr" 2>/dev/null || :
            _ir_cbf_prefix="${_ir_cbf_destination}.prefix.raw"
            _ir_cbf_prefix_err="${_ir_cbf_prefix}.stderr.raw"
            if [ -f "$_ir_cbf_stage" ] && [ "$_ir_cbf_max_bytes" -gt 0 ] && \
               ir_copy_prefix_bounded "$_ir_cbf_stage" "$_ir_cbf_prefix" \
                   "$_ir_cbf_max_bytes" "${ACTION_TIMEOUT_SEC:-30}" "$_ir_cbf_prefix_err"; then
                rm -f -- "$_ir_cbf_stage" 2>/dev/null || :
            else
                rm -f -- "$_ir_cbf_stage" "$_ir_cbf_prefix" 2>/dev/null || :
            fi
            rm -f -- "$_ir_cbf_prefix_err" 2>/dev/null || :
            printf '%s\n' "$_ir_cbf_identity" > "${_ir_cbf_destination}.bounded_identity.raw"
            [ ! -f "$_ir_cbf_prefix" ] || \
                ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.prefix.raw"
            ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.bounded_identity.raw"
            if ir_capture_identity_after_read "$_ir_cbf_source" "$_ir_cbf_destination" "$_ir_cbf_identity"; then
                _ir_cbf_identity_rc=0
            else
                _ir_cbf_identity_rc=$?
            fi
            [ "$_ir_cbf_identity_rc" -ne 1 ] || return 1
            return 125
        fi
        if [ "$_ir_cbf_rc" -ne 0 ]; then
            rm -f -- "$_ir_cbf_stage" "$_ir_cbf_stderr" 2>/dev/null || :
            return "$_ir_cbf_rc"
        fi
        if ! mv -- "$_ir_cbf_stage" "$_ir_cbf_destination"; then
            rm -f -- "$_ir_cbf_stage" "$_ir_cbf_stderr" 2>/dev/null || :
            return 1
        fi
        rm -f -- "$_ir_cbf_stderr" 2>/dev/null || :
        ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}"
        if ir_capture_identity_after_read "$_ir_cbf_source" "$_ir_cbf_destination" "$_ir_cbf_identity"; then
            _ir_cbf_identity_rc=0
        else
            _ir_cbf_identity_rc=$?
        fi
        return "$_ir_cbf_identity_rc"
    fi
    _ir_cbf_half=$((_ir_cbf_max_bytes / 2))
    [ "$_ir_cbf_half" -gt 0 ] || _ir_cbf_half=1
    _ir_cbf_tail_bytes=$((_ir_cbf_max_bytes - _ir_cbf_half))
    [ "$_ir_cbf_tail_bytes" -gt 0 ] || _ir_cbf_tail_bytes=1
    _ir_cbf_prefix="${_ir_cbf_destination}.prefix.raw"
    _ir_cbf_tail="${_ir_cbf_destination}.tail.raw"
    _ir_cbf_prefix_err="${_ir_cbf_prefix}.stderr.raw"
    _ir_cbf_tail_err="${_ir_cbf_tail}.stderr.raw"
    if ir_copy_prefix_bounded "$_ir_cbf_source" "$_ir_cbf_prefix" "$_ir_cbf_half" \
        "${ACTION_TIMEOUT_SEC:-30}" "$_ir_cbf_prefix_err"; then
        _ir_cbf_prefix_rc=0
        rm -f -- "$_ir_cbf_prefix_err" 2>/dev/null || :
    else
        _ir_cbf_prefix_rc=$?
    fi
    if ir_copy_tail_bounded "$_ir_cbf_source" "$_ir_cbf_tail" "$_ir_cbf_tail_bytes" \
        "${ACTION_TIMEOUT_SEC:-30}" "$_ir_cbf_tail_err"; then
        _ir_cbf_tail_rc=0
        rm -f -- "$_ir_cbf_tail_err" 2>/dev/null || :
    else
        _ir_cbf_tail_rc=$?
    fi
    printf '%s\n' "$_ir_cbf_identity" > "${_ir_cbf_destination}.bounded_identity.raw"
    [ ! -s "$_ir_cbf_prefix" ] || ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.prefix.raw"
    [ ! -s "$_ir_cbf_tail" ] || ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.tail.raw"
    [ ! -s "$_ir_cbf_prefix_err" ] || ir_record_output "${_ir_cbf_prefix_err#"$IR_ROOT"/}"
    [ ! -s "$_ir_cbf_tail_err" ] || ir_record_output "${_ir_cbf_tail_err#"$IR_ROOT"/}"
    ir_record_output "${_ir_cbf_destination#"$IR_ROOT"/}.bounded_identity.raw"
    if ir_capture_identity_after_read "$_ir_cbf_source" "$_ir_cbf_destination" "$_ir_cbf_identity"; then
        _ir_cbf_identity_rc=0
    else
        _ir_cbf_identity_rc=$?
    fi
    [ "$_ir_cbf_identity_rc" -ne 1 ] || return 1
    if [ "$_ir_cbf_prefix_rc" -ne 0 ] && [ "$_ir_cbf_tail_rc" -ne 0 ]; then
        [ "$_ir_cbf_prefix_rc" -eq 127 ] && [ "$_ir_cbf_tail_rc" -eq 127 ] && return 127
        return 1
    fi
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

ir_portable_metadata_supported() {
    command -v find >/dev/null 2>&1 || return 1
    command -v ls >/dev/null 2>&1 || return 1
    _ir_pms_probe=${IR_CURRENT_ACTION_DIR:-/tmp}/portable_metadata_probe.$$
    rm -f -- "$_ir_pms_probe" 2>/dev/null || :
    if find /proc/self -maxdepth 0 -exec sh -c 'printf x' sh '{}' + \
        > "$_ir_pms_probe" 2>/dev/null && [ -s "$_ir_pms_probe" ]; then
        rm -f -- "$_ir_pms_probe" 2>/dev/null || :
        return 0
    fi
    rm -f -- "$_ir_pms_probe" 2>/dev/null || :
    if find /proc/self -maxdepth 0 -exec sh -c 'printf x' sh '{}' \; \
        > "$_ir_pms_probe" 2>/dev/null && [ -s "$_ir_pms_probe" ]; then
        rm -f -- "$_ir_pms_probe" 2>/dev/null || :
        return 0
    fi
    rm -f -- "$_ir_pms_probe" 2>/dev/null || :
    return 1
}

ir_write_portable_metadata_helper() {
    _ir_wpmh_path=$1
    cat > "$_ir_wpmh_path" <<'EOF'
#!/bin/sh
set -f
LC_ALL=C
export LC_ALL
for pm_path
do
    pm_line=$(ls -lndi -- "$pm_path" 2>/dev/null) || \
        pm_line=$(ls -lndi "$pm_path" 2>/dev/null) || continue
    set -- $pm_line
    [ "$#" -ge 6 ] || continue
    pm_inode=$1
    pm_mode=$2
    pm_uid=$4
    pm_gid=$5
    pm_size=$6
    case $pm_inode in ''|*[!0-9]*) pm_inode=UNKNOWN ;; esac
    case $pm_uid in ''|*[!0-9]*) pm_uid=UNKNOWN ;; esac
    case $pm_gid in ''|*[!0-9]*) pm_gid=UNKNOWN ;; esac
    case $pm_size in ''|*[!0-9]*) pm_size=UNKNOWN ;; esac
    pm_type=${pm_mode%"${pm_mode#?}"}
    printf '%s\0%s\0%s\0%s\0%s\0UNKNOWN\0UNKNOWN\0%s\0%s\0LS_LNDI\0WEAK\0' \
        "$pm_type" "$pm_mode" "$pm_uid" "$pm_gid" "$pm_size" "$pm_inode" "$pm_path"
done
EOF
    chmod 700 "$_ir_wpmh_path" 2>/dev/null || return 1
}

ir_capture_find_metadata() {
    _ir_cfm_root=$1
    _ir_cfm_destination=$2
    _ir_cfm_seconds=$3
    _ir_cfm_max_bytes=$4
    _ir_cfm_depth=${5:-ALL}
    [ -d "$_ir_cfm_root" ] || return 4
    command -v find >/dev/null 2>&1 || return 127
    case $_ir_cfm_depth in ALL) ;; ''|*[!0-9]*) return 2 ;; esac
    set -- find "$_ir_cfm_root" -xdev
    [ "$_ir_cfm_depth" = ALL ] || set -- "$@" -maxdepth "$_ir_cfm_depth"
    if [ -n "${IR_PROCESS_RAW_RECOVERY_ROOT:-}" ]; then
        set -- "$@" \( \
            \( -path "$IR_ROOT" -o -path "$IR_ROOT/*" \) -o \
            \( -path "$IR_PROCESS_RAW_RECOVERY_ROOT" -o \
                -path "$IR_PROCESS_RAW_RECOVERY_ROOT/*" \) \
        \) -prune -o
    else
        set -- "$@" \( -path "$IR_ROOT" -o -path "$IR_ROOT/*" \) -prune -o
    fi
    if find "$_ir_cfm_root" -maxdepth 0 -printf '' >/dev/null 2>&1; then
        if ir_run_bounded_command "$_ir_cfm_seconds" "$_ir_cfm_max_bytes" \
            "$_ir_cfm_destination" "${_ir_cfm_destination}.stderr.raw" "$@" \
            -printf '%y\0%m\0%U\0%G\0%s\0%T@\0%D\0%i\0%p\0'; then
            _ir_cfm_rc=0
        else
            _ir_cfm_rc=$?
        fi
        if [ "$_ir_cfm_depth" = ALL ]; then
            _ir_cfm_mode=FULL_METADATA
        else
            _ir_cfm_mode="TARGETED_FULL_METADATA_DEPTH_${_ir_cfm_depth}"
        fi
    elif ir_portable_metadata_supported; then
        _ir_cfm_helper="$IR_CURRENT_ACTION_DIR/portable_metadata_helper.sh"
        ir_write_portable_metadata_helper "$_ir_cfm_helper" || return 1
        if find "$_ir_cfm_root" -maxdepth 0 -exec sh -c 'printf x' sh '{}' + \
            >/dev/null 2>&1; then
            if ir_run_bounded_command "$_ir_cfm_seconds" "$_ir_cfm_max_bytes" \
                "$_ir_cfm_destination" "${_ir_cfm_destination}.stderr.raw" "$@" \
                -exec "$_ir_cfm_helper" '{}' +; then
                _ir_cfm_rc=0
            else
                _ir_cfm_rc=$?
            fi
        else
            if ir_run_bounded_command "$_ir_cfm_seconds" "$_ir_cfm_max_bytes" \
                "$_ir_cfm_destination" "${_ir_cfm_destination}.stderr.raw" "$@" \
                -exec "$_ir_cfm_helper" '{}' \;; then
                _ir_cfm_rc=0
            else
                _ir_cfm_rc=$?
            fi
        fi
        if [ "$_ir_cfm_depth" = ALL ]; then
            _ir_cfm_mode=PORTABLE_METADATA_V1
        else
            _ir_cfm_mode="TARGETED_PORTABLE_METADATA_V1_DEPTH_${_ir_cfm_depth}"
        fi
    else
        if ir_run_bounded_command "$_ir_cfm_seconds" "$_ir_cfm_max_bytes" \
            "$_ir_cfm_destination" "${_ir_cfm_destination}.stderr.raw" "$@" -print0; then
            _ir_cfm_rc=0
        else
            _ir_cfm_rc=$?
        fi
        if [ "$_ir_cfm_depth" = ALL ]; then
            _ir_cfm_mode=PATH_ONLY
        else
            _ir_cfm_mode="TARGETED_PATH_ONLY_DEPTH_${_ir_cfm_depth}"
        fi
    fi
    [ -s "$_ir_cfm_destination" ] && ir_record_output "${_ir_cfm_destination#"$IR_ROOT"/}"
    printf '%s\n' "$_ir_cfm_mode" > "${_ir_cfm_destination}.mode.raw"
    ir_record_output "${_ir_cfm_destination#"$IR_ROOT"/}.mode.raw"
    if [ "$_ir_cfm_rc" -eq 0 ]; then
        case $_ir_cfm_mode in PATH_ONLY|TARGETED_PATH_ONLY_DEPTH_*) return 126 ;; esac
    fi
    return "$_ir_cfm_rc"
}
