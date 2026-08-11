#!/bin/sh
# GENERATED FILE - DO NOT EDIT.
# release_id=linux-ir-v0.1.4 product=0.1.4 schema=15.3
IR_RELEASE_ID='linux-ir-v0.1.4'
IR_SCHEMA_VERSION='15.3'
IR_CAN_REEXEC_ACTION_WORKER='1'

# BEGIN collector/core/common.sh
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
        ''|*[!0-9a-fA-F]*) return 1 ;;
        *) [ ${#1} -eq 64 ] ;;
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

# Join a directory and one relative child without depending on the caller's
# working directory.  In particular, joining the filesystem root must produce
# /child rather than //child: find preserves that lexical double slash, which
# can otherwise bypass exact subtree-pruning expressions.
ir_path_join() {
    _ir_pj_base=$1
    _ir_pj_child=$2
    while [ "${_ir_pj_base%/}" != "$_ir_pj_base" ] && [ "$_ir_pj_base" != / ]; do
        _ir_pj_base=${_ir_pj_base%/}
    done
    while [ "${_ir_pj_child#/}" != "$_ir_pj_child" ]; do
        _ir_pj_child=${_ir_pj_child#/}
    done
    case $_ir_pj_base in
        '') printf '%s\n' "$_ir_pj_child" ;;
        /) printf '/%s\n' "$_ir_pj_child" ;;
        *) printf '%s/%s\n' "$_ir_pj_base" "$_ir_pj_child" ;;
    esac
}

ir_existing_absolute_path() {
    _ir_eap_path=$1
    if command -v readlink >/dev/null 2>&1; then
        _ir_eap_resolved=$(readlink -f -- "$_ir_eap_path" 2>/dev/null) || \
            _ir_eap_resolved=$(readlink -f "$_ir_eap_path" 2>/dev/null) || _ir_eap_resolved=''
        if [ -n "$_ir_eap_resolved" ]; then
            printf '%s\n' "$_ir_eap_resolved"
            return 0
        fi
    fi
    if [ -d "$_ir_eap_path" ]; then
        _ir_eap_resolved=$(CDPATH= cd -P -- "$_ir_eap_path" 2>/dev/null && pwd -P) || \
            _ir_eap_resolved=$(CDPATH= cd -P "$_ir_eap_path" 2>/dev/null && pwd -P) || \
            _ir_eap_resolved=''
        if [ -n "$_ir_eap_resolved" ]; then
            printf '%s\n' "$_ir_eap_resolved"
            return 0
        fi
    fi
    case $_ir_eap_path in
        /*) printf '%s\n' "$_ir_eap_path" ;;
        */*)
            _ir_eap_dir=${_ir_eap_path%/*}
            _ir_eap_base=${_ir_eap_path##*/}
            _ir_eap_pwd=$(cd -- "$_ir_eap_dir" 2>/dev/null && pwd -P) || return 1
            printf '%s/%s\n' "$_ir_eap_pwd" "$_ir_eap_base"
            ;;
        *)
            _ir_eap_pwd=$(pwd -P 2>/dev/null) || return 1
            printf '%s/%s\n' "$_ir_eap_pwd" "$_ir_eap_path"
            ;;
    esac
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
        if _ir_n=$(wc -c < "$_ir_fb" 2>/dev/null); then
            _ir_n=${_ir_n#${_ir_n%%[![:space:]]*}}
            if ir_is_uint "$_ir_n"; then
                printf '%s\n' "$_ir_n"
                return 0
            fi
        fi
    fi
    if command -v ls >/dev/null 2>&1; then
        _ir_fb_ls=$(LC_ALL=C ls -Llnid -- "$_ir_fb" 2>/dev/null) || \
            _ir_fb_ls=$(LC_ALL=C ls -Llnid "$_ir_fb" 2>/dev/null) || _ir_fb_ls=''
        if [ -n "$_ir_fb_ls" ]; then
            set -- $_ir_fb_ls
            if [ "$#" -ge 6 ] && ir_is_uint "${6-}"; then
                printf '%s\n' "$6"
                return 0
            fi
        fi
    fi
    if command -v cksum >/dev/null 2>&1; then
        _ir_fb_cksum=$(cksum "$_ir_fb" 2>/dev/null) || _ir_fb_cksum=''
        set -- $_ir_fb_cksum
        if ir_is_uint "${2-}"; then
            printf '%s\n' "$2"
            return 0
        fi
    fi
    printf '0\n'
    return 1
}

ir_hash_file() {
    _ir_hf=$1
    if command -v sha256sum >/dev/null 2>&1; then
        _ir_hf_value=$(sha256sum -- "$_ir_hf" 2>/dev/null) || \
            _ir_hf_value=$(sha256sum "$_ir_hf" 2>/dev/null) || _ir_hf_value=''
        set -- $_ir_hf_value
        _ir_hf_digest=${1-}
        _ir_hf_digest=${_ir_hf_digest#\\}
        if ir_is_sha256 "$_ir_hf_digest"; then
            printf '%s\n' "$_ir_hf_digest" | tr 'A-F' 'a-f'
            return 0
        fi
    fi
    if command -v openssl >/dev/null 2>&1; then
        _ir_hash=$(openssl dgst -sha256 -r -- "$_ir_hf" 2>/dev/null) || \
            _ir_hash=$(openssl dgst -sha256 -r "$_ir_hf" 2>/dev/null) || return 1
        set -- $_ir_hash
        _ir_hf_digest=${1-}
        _ir_hf_digest=${_ir_hf_digest#\\}
        ir_is_sha256 "$_ir_hf_digest" || return 1
        printf '%s\n' "$_ir_hf_digest" | tr 'A-F' 'a-f'
        return 0
    fi
    return 1
}

ir_hash_file_bounded() {
    _ir_hfb_file=$1
    _ir_hfb_seconds=$2
    if [ -n "${IR_HASH_DIAGNOSTIC_DIR:-}" ]; then
        _ir_hfb_dir=$IR_HASH_DIAGNOSTIC_DIR
    else
        _ir_hfb_dir="${IR_ROOT:-${TMPDIR:-/tmp}}/99_diagnostics"
    fi
    _ir_hfb_out="$_ir_hfb_dir/hash_$$.$(ir_monotonic_ns).raw"
    _ir_hfb_err="${_ir_hfb_out}.stderr.raw"
    mkdir -p -- "$_ir_hfb_dir" 2>/dev/null || return 1
    _ir_hfb_rc=127
    if command -v sha256sum >/dev/null 2>&1; then
        if ir_run_bounded_command "$_ir_hfb_seconds" 4096 "$_ir_hfb_out" "$_ir_hfb_err" \
            sha256sum -- "$_ir_hfb_file"; then
            _ir_hfb_rc=0
        else
            _ir_hfb_rc=$?
        fi
        if [ "$_ir_hfb_rc" -ne 0 ] && [ "$_ir_hfb_rc" -ne 124 ] && [ "$_ir_hfb_rc" -ne 125 ]; then
            if ir_run_bounded_command "$_ir_hfb_seconds" 4096 "$_ir_hfb_out" "$_ir_hfb_err" \
                sha256sum "$_ir_hfb_file"; then
                _ir_hfb_rc=0
            else
                _ir_hfb_rc=$?
            fi
        fi
    fi
    if [ "$_ir_hfb_rc" -ne 0 ] && [ "$_ir_hfb_rc" -ne 124 ] && [ "$_ir_hfb_rc" -ne 125 ] && \
       command -v openssl >/dev/null 2>&1; then
        if ir_run_bounded_command "$_ir_hfb_seconds" 4096 "$_ir_hfb_out" "$_ir_hfb_err" \
            openssl dgst -sha256 -r -- "$_ir_hfb_file"; then
            _ir_hfb_rc=0
        else
            _ir_hfb_rc=$?
        fi
        if [ "$_ir_hfb_rc" -ne 0 ] && [ "$_ir_hfb_rc" -ne 124 ] && [ "$_ir_hfb_rc" -ne 125 ]; then
            if ir_run_bounded_command "$_ir_hfb_seconds" 4096 "$_ir_hfb_out" "$_ir_hfb_err" \
                openssl dgst -sha256 -r "$_ir_hfb_file"; then
                _ir_hfb_rc=0
            else
                _ir_hfb_rc=$?
            fi
        fi
    fi
    [ "$_ir_hfb_rc" -ne 127 ] || return 127
    [ "$_ir_hfb_rc" -eq 0 ] || { rm -f -- "$_ir_hfb_out" "$_ir_hfb_err" 2>/dev/null || :; return "$_ir_hfb_rc"; }
    _ir_hfb_hash=''
    IFS=' ' read -r _ir_hfb_hash _ir_hfb_rest < "$_ir_hfb_out" || _ir_hfb_hash=''
    _ir_hfb_hash=${_ir_hfb_hash#\\}
    rm -f -- "$_ir_hfb_out" "$_ir_hfb_err" 2>/dev/null || :
    ir_is_sha256 "$_ir_hfb_hash" || return 1
    printf '%s\n' "$_ir_hfb_hash" | tr 'A-F' 'a-f'
}

ir_copy_raw() {
    _ir_src=$1
    _ir_dst=$2
    _ir_copy_raw_limit=${3:-${IR_COPY_RAW_MAX_BYTES:-1048576}}
    _ir_parent=${_ir_dst%/*}
    [ "$_ir_parent" = "$_ir_dst" ] || mkdir -p -- "$_ir_parent" || return 1
    _ir_tmp="${_ir_dst}.tmp.$$"
    rm -f -- "$_ir_tmp" 2>/dev/null || :
    # Direct dd/cp is retained only for non-evidence destinations or during
    # finalization.  Evidence writes must pass through the same bounded runner
    # as command output; otherwise a pseudo-file or a supplied IOC can bypass
    # the package budget entirely.
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       ir_evidence_path_is_managed "$_ir_dst" && \
       command -v ir_copy_file_bounded >/dev/null 2>&1; then
        ir_is_uint "$_ir_copy_raw_limit" || _ir_copy_raw_limit=1048576
        [ "$_ir_copy_raw_limit" -gt 0 ] || return 125
        _ir_copy_raw_stderr="${_ir_tmp}.stderr.raw"
        if ir_copy_file_bounded "$_ir_src" "$_ir_tmp" \
            "${FILE_ITEM_TIMEOUT_SEC:-30}" "$((_ir_copy_raw_limit + 1))" \
            "$_ir_copy_raw_stderr"; then
            rm -f -- "$_ir_copy_raw_stderr" 2>/dev/null || :
            mv -- "$_ir_tmp" "$_ir_dst" || {
                rm -f -- "$_ir_tmp" 2>/dev/null || :
                return 1
            }
            return 0
        else
            _ir_copy_raw_rc=$?
        fi
        rm -f -- "$_ir_tmp" "$_ir_copy_raw_stderr" 2>/dev/null || :
        return "$_ir_copy_raw_rc"
    fi
    if command -v dd >/dev/null 2>&1; then
        dd if="$_ir_src" of="$_ir_tmp" bs=1048576 2>/dev/null || {
            rm -f -- "$_ir_tmp" 2>/dev/null || :
            return 1
        }
    elif command -v cp >/dev/null 2>&1; then
        cp -- "$_ir_src" "$_ir_tmp" 2>/dev/null || cp "$_ir_src" "$_ir_tmp" 2>/dev/null || {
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

# File identity capability record, version 1:
#   dev:inode:size:mtime_epoch:mode_hex:provider:strength:fingerprint
#
# The first five fields intentionally preserve the original stat tuple so old
# callers can continue parsing size as field three.  Provider and strength are
# mandatory: a fallback observation must never masquerade as a GNU-stat-grade
# filesystem identity.  UNKNOWN is a value, not an implicit success claim.

ir_identity_decode() {
    _ir_id_value=$1
    _ir_id_saved_ifs=$IFS
    IFS=:
    set -- $_ir_id_value
    IFS=$_ir_id_saved_ifs
    [ "$#" -ge 7 ] || return 1
    IR_IDENTITY_DEV=${1:-UNKNOWN}
    IR_IDENTITY_INODE=${2:-UNKNOWN}
    IR_IDENTITY_SIZE=${3:-UNKNOWN}
    IR_IDENTITY_MTIME=${4:-UNKNOWN}
    IR_IDENTITY_MODE=${5:-UNKNOWN}
    IR_IDENTITY_PROVIDER=${6:-UNKNOWN}
    IR_IDENTITY_STRENGTH=${7:-UNKNOWN}
    IR_IDENTITY_FINGERPRINT=${8:-NONE}
    ir_is_safe_id "$IR_IDENTITY_PROVIDER" || return 1
    ir_is_safe_id "$IR_IDENTITY_STRENGTH" || return 1
    return 0
}

ir_identity_stat_tuple() {
    _ir_ist_value=$1
    _ir_ist_saved_ifs=$IFS
    IFS=:
    set -- $_ir_ist_value
    IFS=$_ir_ist_saved_ifs
    [ "$#" -eq 5 ] || return 1
    ir_is_uint "${1-}" || return 1
    ir_is_uint "${2-}" || return 1
    ir_is_uint "${3-}" || return 1
    case ${4-} in
        -*) _ir_ist_mtime=${4#-}; ir_is_uint "$_ir_ist_mtime" || return 1 ;;
        *) ir_is_uint "${4-}" || return 1 ;;
    esac
    case ${5-} in ''|*[!0-9A-Fa-f]*) return 1 ;; esac
    printf '%s:%s:%s:%s:%s:GNU_STAT_FORMAT:STRONG:NONE\n' \
        "$1" "$2" "$3" "$4" "$5"
}

ir_identity_finalize_for_path() {
    _ir_ifp_path=$1
    _ir_ifp_value=$2
    ir_identity_decode "$_ir_ifp_value" || return 1

    # The collector image is a security boundary: action workers must execute
    # the exact bytes pinned at startup.  A before/after content hash is a
    # narrowly scoped integrity check, not a general requirement to hash every
    # source merely because strong metadata is unavailable.
    if [ -n "${IR_SELF_PATH:-}" ] && [ "$_ir_ifp_path" = "$IR_SELF_PATH" ]; then
        _ir_ifp_hash=$(ir_hash_file "$_ir_ifp_path" 2>/dev/null) || _ir_ifp_hash=''
        if ir_is_sha256 "$_ir_ifp_hash"; then
            printf '%s:%s:%s:%s:%s:%s_SHA256:CONTENT_STRONG:%s\n' \
                "$IR_IDENTITY_DEV" "$IR_IDENTITY_INODE" "$IR_IDENTITY_SIZE" \
                "$IR_IDENTITY_MTIME" "$IR_IDENTITY_MODE" "$IR_IDENTITY_PROVIDER" \
                "$_ir_ifp_hash"
            return 0
        fi
        [ "$IR_IDENTITY_STRENGTH" = STRONG ] || return 1
    fi
    printf '%s\n' "$_ir_ifp_value"
}

ir_identity_try_stat() {
    _ir_its_path=$1
    command -v stat >/dev/null 2>&1 || return 127
    _ir_its_raw=$(stat -Lc '%d:%i:%s:%Y:%f' -- "$_ir_its_path" 2>/dev/null) || \
        _ir_its_raw=$(stat -L -c '%d:%i:%s:%Y:%f' "$_ir_its_path" 2>/dev/null) || return 1
    ir_identity_stat_tuple "$_ir_its_raw"
}

ir_identity_try_proc_exe_maps() {
    _ir_ipm_path=$1
    case $_ir_ipm_path in
        /proc/[0-9]*/exe)
            _ir_ipm_pid=${_ir_ipm_path#/proc/}
            _ir_ipm_pid=${_ir_ipm_pid%/exe}
            ;;
        *) return 1 ;;
    esac
    ir_is_uint "$_ir_ipm_pid" || return 1
    [ -r "/proc/$_ir_ipm_pid/maps" ] || return 1
    command -v readlink >/dev/null 2>&1 || return 1
    _ir_ipm_target=$(readlink "$_ir_ipm_path" 2>/dev/null) || return 1
    _ir_ipm_clean=${_ir_ipm_target% (deleted)}
    _ir_ipm_lines=0
    while IFS=' ' read -r _ir_ipm_range _ir_ipm_perms _ir_ipm_offset \
        _ir_ipm_dev _ir_ipm_inode _ir_ipm_label
    do
        _ir_ipm_lines=$((_ir_ipm_lines + 1))
        [ "$_ir_ipm_lines" -le 4096 ] || break
        case $_ir_ipm_perms in *x*) ;; *) continue ;; esac
        ir_is_uint "$_ir_ipm_inode" || continue
        [ "$_ir_ipm_inode" -gt 0 ] || continue
        _ir_ipm_label_clean=${_ir_ipm_label% (deleted)}
        [ "$_ir_ipm_label" = "$_ir_ipm_target" ] || \
            [ "$_ir_ipm_label_clean" = "$_ir_ipm_clean" ] || continue
        _ir_ipm_dev=$(printf '%s' "$_ir_ipm_dev" | tr ':' '_')
        [ -n "$_ir_ipm_dev" ] || _ir_ipm_dev=UNKNOWN
        # /proc/PID/maps provides object coordinates without reading the
        # executable bytes.  Do not run wc over every live executable merely
        # to synthesize a size; bounded sample acquisition can discover the
        # observed byte count when this object is promoted.
        printf '%s:%s:UNKNOWN:UNKNOWN:UNKNOWN:PROC_MAPS_READLINK:WEAK:NONE\n' \
            "$_ir_ipm_dev" "$_ir_ipm_inode"
        return 0
    done < "/proc/$_ir_ipm_pid/maps"
    return 1
}

ir_identity_ls_tuple() {
    _ir_ilt_value=$1
    set -- $_ir_ilt_value
    [ "$#" -ge 6 ] || return 1
    ir_is_uint "${1-}" || return 1
    ir_is_uint "${6-}" || return 1
    case ${2-} in
        [-bcdlps][-rwxStT-][-rwxStT-][-rwxStT-][-rwxStT-][-rwxStT-][-rwxStT-][-rwxStT-][-rwxStT-][-rwxStT-]) ;;
        *) return 1 ;;
    esac
    printf 'UNKNOWN:%s:%s:UNKNOWN:UNKNOWN:LS_LNI:WEAK:NONE\n' "$1" "$6"
}

ir_identity_try_ls() {
    _ir_itl_path=$1
    command -v ls >/dev/null 2>&1 || return 127
    _ir_itl_raw=$(LC_ALL=C ls -Llnid -- "$_ir_itl_path" 2>/dev/null) || \
        _ir_itl_raw=$(LC_ALL=C ls -Llnid "$_ir_itl_path" 2>/dev/null) || return 1
    ir_identity_ls_tuple "$_ir_itl_raw"
}

ir_identity_try_size_only() {
    _ir_iso_path=$1
    if command -v wc >/dev/null 2>&1; then
        _ir_iso_size=$(wc -c < "$_ir_iso_path" 2>/dev/null) || _ir_iso_size=''
        _ir_iso_size=${_ir_iso_size#${_ir_iso_size%%[![:space:]]*}}
        if ir_is_uint "$_ir_iso_size"; then
            printf 'UNKNOWN:UNKNOWN:%s:UNKNOWN:UNKNOWN:WC_C:WEAK:NONE\n' "$_ir_iso_size"
            return 0
        fi
    fi
    if command -v ls >/dev/null 2>&1; then
        _ir_iso_ls=$(LC_ALL=C ls -Llnid -- "$_ir_iso_path" 2>/dev/null) || \
            _ir_iso_ls=$(LC_ALL=C ls -Llnid "$_ir_iso_path" 2>/dev/null) || _ir_iso_ls=''
        set -- $_ir_iso_ls
        if [ "$#" -ge 6 ] && ir_is_uint "${6-}"; then
            printf 'UNKNOWN:UNKNOWN:%s:UNKNOWN:UNKNOWN:LS_SIZE:WEAK:NONE\n' "$6"
            return 0
        fi
    fi
    if command -v cksum >/dev/null 2>&1; then
        _ir_iso_cksum=$(cksum "$_ir_iso_path" 2>/dev/null) || _ir_iso_cksum=''
        set -- $_ir_iso_cksum
        if ir_is_uint "${2-}"; then
            printf 'UNKNOWN:UNKNOWN:%s:UNKNOWN:UNKNOWN:CKSUM_LENGTH:WEAK:NONE\n' "$2"
            return 0
        fi
    fi
    return 1
}

ir_file_identity() {
    _ir_fi_path=$1
    _ir_fi_value=$(ir_identity_try_stat "$_ir_fi_path" 2>/dev/null) || _ir_fi_value=''
    if [ -z "$_ir_fi_value" ]; then
        _ir_fi_value=$(ir_identity_try_proc_exe_maps "$_ir_fi_path" 2>/dev/null) || _ir_fi_value=''
    fi
    if [ -z "$_ir_fi_value" ]; then
        _ir_fi_value=$(ir_identity_try_ls "$_ir_fi_path" 2>/dev/null) || _ir_fi_value=''
    fi
    if [ -z "$_ir_fi_value" ]; then
        _ir_fi_value=$(ir_identity_try_size_only "$_ir_fi_path" 2>/dev/null) || _ir_fi_value=''
    fi
    if [ -z "$_ir_fi_value" ] && [ -r "$_ir_fi_path" ]; then
        _ir_fi_value='UNKNOWN:UNKNOWN:UNKNOWN:UNKNOWN:UNKNOWN:READABLE_ONLY:LOCATOR_ONLY:NONE'
    fi
    [ -n "$_ir_fi_value" ] || return 127
    ir_identity_finalize_for_path "$_ir_fi_path" "$_ir_fi_value"
}

ir_identity_provider_detect() {
    for _ir_ipd_path in /etc/passwd /proc/self/exe
    do
        [ -r "$_ir_ipd_path" ] || continue
        _ir_ipd_value=$(ir_file_identity "$_ir_ipd_path" 2>/dev/null) || continue
        ir_identity_decode "$_ir_ipd_value" || continue
        printf '%s_%s\n' "$IR_IDENTITY_PROVIDER" "$IR_IDENTITY_STRENGTH"
        return 0
    done
    printf 'UNAVAILABLE\n'
    return 127
}

ir_file_identity_bounded() {
    _ir_fib_path=$1
    _ir_fib_seconds=${2:-${ACTION_TIMEOUT_SEC:-1}}
    if [ -z "${IR_CURRENT_ACTION_DIR:-}" ] || ! command -v ir_run_bounded_command >/dev/null 2>&1; then
        ir_file_identity "$_ir_fib_path"
        return $?
    fi
    _ir_fib_token="$$.$(ir_monotonic_ns)"
    _ir_fib_out="$IR_CURRENT_ACTION_DIR/file_identity_${_ir_fib_token}.raw"
    _ir_fib_err="${_ir_fib_out}.stderr.raw"
    _ir_fib_value=''
    _ir_fib_last_rc=127

    if command -v stat >/dev/null 2>&1; then
        if ir_run_bounded_command "$_ir_fib_seconds" 4096 "$_ir_fib_out" "$_ir_fib_err" \
            stat -Lc '%d:%i:%s:%Y:%f' -- "$_ir_fib_path"; then
            _ir_fib_last_rc=0
        else
            _ir_fib_last_rc=$?
        fi
        if [ "$_ir_fib_last_rc" -ne 0 ] && [ "$_ir_fib_last_rc" -ne 124 ] && \
           [ "$_ir_fib_last_rc" -ne 125 ]; then
            if ir_run_bounded_command "$_ir_fib_seconds" 4096 "$_ir_fib_out" "$_ir_fib_err" \
                stat -L -c '%d:%i:%s:%Y:%f' "$_ir_fib_path"; then
                _ir_fib_last_rc=0
            else
                _ir_fib_last_rc=$?
            fi
        fi
        if [ "$_ir_fib_last_rc" -eq 0 ]; then
            IFS= read -r _ir_fib_raw < "$_ir_fib_out" || _ir_fib_raw=''
            _ir_fib_value=$(ir_identity_stat_tuple "$_ir_fib_raw" 2>/dev/null) || _ir_fib_value=''
        fi
    fi
    rm -f -- "$_ir_fib_out" "$_ir_fib_err" 2>/dev/null || :

    if [ -z "$_ir_fib_value" ]; then
        _ir_fib_value=$(ir_identity_try_proc_exe_maps "$_ir_fib_path" 2>/dev/null) || _ir_fib_value=''
    fi
    if [ -z "$_ir_fib_value" ] && command -v ls >/dev/null 2>&1; then
        if ir_run_bounded_command "$_ir_fib_seconds" 16384 "$_ir_fib_out" "$_ir_fib_err" \
            ls -Llnid -- "$_ir_fib_path"; then
            _ir_fib_last_rc=0
        else
            _ir_fib_last_rc=$?
        fi
        if [ "$_ir_fib_last_rc" -ne 0 ] && [ "$_ir_fib_last_rc" -ne 124 ] && \
           [ "$_ir_fib_last_rc" -ne 125 ]; then
            if ir_run_bounded_command "$_ir_fib_seconds" 16384 "$_ir_fib_out" "$_ir_fib_err" \
                ls -Llnid "$_ir_fib_path"; then
                _ir_fib_last_rc=0
            else
                _ir_fib_last_rc=$?
            fi
        fi
        if [ "$_ir_fib_last_rc" -eq 0 ]; then
            IFS= read -r _ir_fib_raw < "$_ir_fib_out" || _ir_fib_raw=''
            _ir_fib_value=$(ir_identity_ls_tuple "$_ir_fib_raw" 2>/dev/null) || _ir_fib_value=''
        fi
        rm -f -- "$_ir_fib_out" "$_ir_fib_err" 2>/dev/null || :
    fi
    if [ -z "$_ir_fib_value" ] && command -v wc >/dev/null 2>&1; then
        if ir_run_bounded_command "$_ir_fib_seconds" 4096 "$_ir_fib_out" "$_ir_fib_err" \
            wc -c "$_ir_fib_path"; then
            _ir_fib_last_rc=0
        else
            _ir_fib_last_rc=$?
        fi
        if [ "$_ir_fib_last_rc" -eq 0 ]; then
            IFS=' ' read -r _ir_fib_size _ir_fib_rest < "$_ir_fib_out" || _ir_fib_size=''
            if ir_is_uint "$_ir_fib_size"; then
                _ir_fib_value="UNKNOWN:UNKNOWN:${_ir_fib_size}:UNKNOWN:UNKNOWN:WC_C:WEAK:NONE"
            fi
        fi
        rm -f -- "$_ir_fib_out" "$_ir_fib_err" 2>/dev/null || :
    fi
    if [ -z "$_ir_fib_value" ] && command -v cksum >/dev/null 2>&1; then
        if ir_run_bounded_command "$_ir_fib_seconds" 4096 "$_ir_fib_out" "$_ir_fib_err" \
            cksum "$_ir_fib_path"; then
            _ir_fib_last_rc=0
        else
            _ir_fib_last_rc=$?
        fi
        if [ "$_ir_fib_last_rc" -eq 0 ]; then
            IFS=' ' read -r _ir_fib_crc _ir_fib_size _ir_fib_rest < "$_ir_fib_out" || _ir_fib_size=''
            if ir_is_uint "$_ir_fib_size"; then
                _ir_fib_value="UNKNOWN:UNKNOWN:${_ir_fib_size}:UNKNOWN:UNKNOWN:CKSUM_LENGTH:WEAK:NONE"
            fi
        fi
        rm -f -- "$_ir_fib_out" "$_ir_fib_err" 2>/dev/null || :
    fi
    if [ -z "$_ir_fib_value" ] && [ -r "$_ir_fib_path" ]; then
        _ir_fib_value='UNKNOWN:UNKNOWN:UNKNOWN:UNKNOWN:UNKNOWN:READABLE_ONLY:LOCATOR_ONLY:NONE'
    fi
    [ -n "$_ir_fib_value" ] || return "$_ir_fib_last_rc"
    ir_identity_finalize_for_path "$_ir_fib_path" "$_ir_fib_value"
}

# Compatibility names retained for modules and third-party wrappers written
# against the 15.2 collector API.  The returned record is now provider-aware.
ir_stat_identity() {
    ir_file_identity "$1"
}

ir_stat_identity_bounded() {
    ir_file_identity_bounded "$1" "${2:-${ACTION_TIMEOUT_SEC:-1}}"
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
    if ! printf '%s\n' "$_ir_ro" >> "$IR_CURRENT_ACTION_DIR/artifact_refs.txt" 2>/dev/null; then
        IR_EVIDENCE_GAP_COUNT=$((${IR_EVIDENCE_GAP_COUNT:-0} + 1))
        IR_ADVISORY_PARTIAL=$((${IR_ADVISORY_PARTIAL:-0} + 1))
        return 1
    fi
    IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
    return 0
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
        _ir_pb_kb=$(du -sk -- "$IR_ROOT" 2>/dev/null) || \
            _ir_pb_kb=$(du -sk "$IR_ROOT" 2>/dev/null) || return 1
        set -- $_ir_pb_kb
        ir_is_uint "${1-}" || return 1
        printf '%s\n' $((${1} * 1024))
        return 0
    fi
    return 1
}

ir_filesystem_available_bytes() {
    _ir_fab_path=$1
    [ -e "$_ir_fab_path" ] || return 1
    if command -v stat >/dev/null 2>&1; then
        _ir_fab_value=$(stat -f -c '%a:%S' -- "$_ir_fab_path" 2>/dev/null) || \
            _ir_fab_value=$(stat -f -c '%a:%S' "$_ir_fab_path" 2>/dev/null) || \
            _ir_fab_value=''
        case $_ir_fab_value in
            *:*)
                _ir_fab_blocks=${_ir_fab_value%%:*}
                _ir_fab_size=${_ir_fab_value#*:}
                if ir_is_uint "$_ir_fab_blocks" && ir_is_uint "$_ir_fab_size" && \
                   [ "$_ir_fab_size" -gt 0 ]; then
                    printf '%s\n' $((_ir_fab_blocks * _ir_fab_size))
                    return 0
                fi
                ;;
        esac
    fi
    if command -v df >/dev/null 2>&1; then
        _ir_fab_output=$(df -Pk -- "$_ir_fab_path" 2>/dev/null) || \
            _ir_fab_output=$(df -Pk "$_ir_fab_path" 2>/dev/null) || \
            _ir_fab_output=''
        _ir_fab_last=''
        while IFS= read -r _ir_fab_line
        do
            [ -n "$_ir_fab_line" ] && _ir_fab_last=$_ir_fab_line
        done <<EOF
$_ir_fab_output
EOF
        set -- $_ir_fab_last
        if [ "$#" -ge 4 ] && ir_is_uint "${4-}"; then
            printf '%s\n' $((${4} * 1024))
            return 0
        fi
    fi
    return 1
}

ir_evidence_allocation_unit_bytes() {
    _ir_eaub_path=$1
    _ir_eaub_value=''
    if command -v stat >/dev/null 2>&1; then
        _ir_eaub_value=$(stat -f -c '%S' -- "$_ir_eaub_path" 2>/dev/null) || \
            _ir_eaub_value=$(stat -f -c '%S' "$_ir_eaub_path" 2>/dev/null) || \
            _ir_eaub_value=''
    fi
    if ir_is_uint "$_ir_eaub_value" && [ "$_ir_eaub_value" -ge 512 ] && \
       [ "$_ir_eaub_value" -le 1048576 ]; then
        printf '%s\n' "$_ir_eaub_value"
        return 0
    fi
    printf '4096\n'
}

ir_evidence_path_is_managed() {
    _ir_epim_path=$1
    [ -n "${IR_ROOT:-}" ] || return 1
    case $_ir_epim_path in
        "$IR_ROOT"|"$IR_ROOT"/*) return 0 ;;
    esac
    return 1
}

ir_remaining_evidence_budget() {
    IR_EVIDENCE_REMAINING_BYTES=0
    IR_EVIDENCE_PACKAGE_BYTES=UNKNOWN
    IR_EVIDENCE_FILESYSTEM_FREE_BYTES=UNKNOWN
    IR_EVIDENCE_BUDGET_STATE=UNAVAILABLE
    ir_is_uint "${RAW_BUDGET_BYTES:-}" || { printf '0\n'; return 1; }
    ir_is_uint "${FINALIZE_RESERVE_BYTES:-}" || { printf '0\n'; return 1; }
    [ -d "${IR_ROOT:-}" ] || { printf '0\n'; return 1; }
    _ir_reb_package=$(ir_package_bytes 2>/dev/null) || { printf '0\n'; return 1; }
    _ir_reb_free=$(ir_filesystem_available_bytes "$IR_ROOT" 2>/dev/null) || {
        IR_EVIDENCE_PACKAGE_BYTES=$_ir_reb_package
        printf '0\n'
        return 1
    }
    ir_is_uint "$_ir_reb_package" && ir_is_uint "$_ir_reb_free" || {
        printf '0\n'
        return 1
    }
    IR_EVIDENCE_PACKAGE_BYTES=$_ir_reb_package
    IR_EVIDENCE_FILESYSTEM_FREE_BYTES=$_ir_reb_free
    if [ "$_ir_reb_package" -ge "$RAW_BUDGET_BYTES" ]; then
        _ir_reb_raw_remaining=0
    else
        _ir_reb_raw_remaining=$((RAW_BUDGET_BYTES - _ir_reb_package))
    fi
    if [ "$_ir_reb_free" -le "$FINALIZE_RESERVE_BYTES" ]; then
        _ir_reb_free_remaining=0
    else
        _ir_reb_free_remaining=$((_ir_reb_free - FINALIZE_RESERVE_BYTES))
    fi
    if [ "$_ir_reb_raw_remaining" -le "$_ir_reb_free_remaining" ]; then
        IR_EVIDENCE_REMAINING_BYTES=$_ir_reb_raw_remaining
    else
        IR_EVIDENCE_REMAINING_BYTES=$_ir_reb_free_remaining
    fi
    if [ "$_ir_reb_raw_remaining" -eq 0 ]; then
        IR_EVIDENCE_BUDGET_STATE=RAW_BUDGET_EXHAUSTED
    elif [ "$_ir_reb_free_remaining" -eq 0 ]; then
        IR_EVIDENCE_BUDGET_STATE=FINALIZE_RESERVE_REACHED
    elif [ "$_ir_reb_raw_remaining" -le "$_ir_reb_free_remaining" ]; then
        IR_EVIDENCE_BUDGET_STATE=AVAILABLE_RAW_LIMITING
    else
        IR_EVIDENCE_BUDGET_STATE=AVAILABLE_FINALIZE_RESERVE_LIMITING
    fi
    printf '%s\n' "$IR_EVIDENCE_REMAINING_BYTES"
    return 0
}

ir_evidence_budget_postwrite_check() {
    IR_EVIDENCE_POSTWRITE_STATE=UNAVAILABLE
    ir_is_uint "${RAW_BUDGET_BYTES:-}" || return 1
    ir_is_uint "${FINALIZE_RESERVE_BYTES:-}" || return 1
    [ -d "${IR_ROOT:-}" ] || return 1
    _ir_ebpc_package=$(ir_package_bytes 2>/dev/null) || return 1
    _ir_ebpc_free=$(ir_filesystem_available_bytes "$IR_ROOT" 2>/dev/null) || return 1
    ir_is_uint "$_ir_ebpc_package" && ir_is_uint "$_ir_ebpc_free" || return 1
    IR_EVIDENCE_PACKAGE_BYTES=$_ir_ebpc_package
    IR_EVIDENCE_FILESYSTEM_FREE_BYTES=$_ir_ebpc_free
    if [ "$_ir_ebpc_package" -gt "$RAW_BUDGET_BYTES" ]; then
        IR_EVIDENCE_POSTWRITE_STATE=RAW_BUDGET_EXCEEDED
        return 1
    fi
    if [ "$_ir_ebpc_free" -lt "$FINALIZE_RESERVE_BYTES" ]; then
        IR_EVIDENCE_POSTWRITE_STATE=FINALIZE_RESERVE_CONSUMED
        return 1
    fi
    IR_EVIDENCE_POSTWRITE_STATE=WITHIN_BUDGET
    return 0
}

# END collector/core/common.sh

# BEGIN collector/core/policy.sh
# Profiles are resource envelopes. Core evidence domains are never disabled.

ir_load_policy() {
    # Diagnostic stderr is evidence-quality context, not an unbounded data
    # channel. Keep one explicit policy value across profiles; stdout and
    # primary evidence retain their separate per-action limits.
    BOUNDED_STDERR_MAX_BYTES=65536
    EVIDENCE_BUDGET_GUARD_UNITS=8
    case $PROFILE in
        quick)
            POLICY_ID=quick-v15.3
            GLOBAL_TIMEOUT_SEC=900
            ACTION_TIMEOUT_SEC=120
            MAX_PROCESS_COUNT=32768
            MAX_NETNS_COUNT=256
            MAX_PRIORITY_PROCESS_COUNT=48
            MAX_GLOBAL_FD_SCAN_PER_PROCESS=4096
            MAX_FD_PER_PRIORITY_PROCESS=2048
            PRIORITY_NET_TABLE_TIMEOUT_SEC=10
            MAX_PRIORITY_NET_TABLE_BYTES=1048576
            MAX_PRIORITY_NET_TRANSACTION_BYTES=4194304
            MAX_PRIORITY_NET_ACTION_BYTES=33554432
            NETWORK_COMMAND_TIMEOUT_SEC=10
            MAX_NETWORK_COMMAND_BYTES=16777216
            MAX_MAPPING_SAMPLES_PER_PROCESS=8
            MAX_SINGLE_SAMPLE_BYTES=268435456
            SAMPLE_BUDGET_BYTES=536870912
            SAMPLE_ITEM_TIMEOUT_SEC=45
            FILE_ITEM_TIMEOUT_SEC=15
            RAW_BUDGET_BYTES=1073741824
            FINALIZE_RESERVE_BYTES=268435456
            FINALIZE_TIMEOUT_SEC=300
            MANIFEST_TIMEOUT_SEC=180
            MAX_MANIFEST_BYTES=67108864
            MAX_ARCHIVE_BYTES=2147483648
            MAX_CONFIG_FILE_BYTES=4194304
            MAX_PERSISTENCE_TREE_BYTES=67108864
            MAX_LOG_FILE_BYTES=8388608
            MAX_HOME_METADATA_BYTES=33554432
            HOME_ROOT_TIMEOUT_SEC=60
            EXEC_MAPPING_SAMPLING=file-backed-deleted-memfd
            FILESYSTEM_ROOT_TIMEOUT_SEC=60
            MAX_FILE_CANDIDATES_PER_ROOT=128
            MAX_FILE_PRESERVES_PER_ROOT=24
            FILE_CANDIDATE_MAX_BYTES=134217728
            NATIVE_JOURNAL_BUDGET_BYTES=134217728
            ;;
        standard)
            POLICY_ID=standard-v15.3
            GLOBAL_TIMEOUT_SEC=3600
            ACTION_TIMEOUT_SEC=300
            MAX_PROCESS_COUNT=65536
            MAX_NETNS_COUNT=1024
            MAX_PRIORITY_PROCESS_COUNT=128
            MAX_GLOBAL_FD_SCAN_PER_PROCESS=8192
            MAX_FD_PER_PRIORITY_PROCESS=8192
            PRIORITY_NET_TABLE_TIMEOUT_SEC=20
            MAX_PRIORITY_NET_TABLE_BYTES=2097152
            MAX_PRIORITY_NET_TRANSACTION_BYTES=8388608
            MAX_PRIORITY_NET_ACTION_BYTES=134217728
            NETWORK_COMMAND_TIMEOUT_SEC=20
            MAX_NETWORK_COMMAND_BYTES=67108864
            MAX_MAPPING_SAMPLES_PER_PROCESS=32
            MAX_SINGLE_SAMPLE_BYTES=1073741824
            SAMPLE_BUDGET_BYTES=4294967296
            SAMPLE_ITEM_TIMEOUT_SEC=120
            FILE_ITEM_TIMEOUT_SEC=45
            RAW_BUDGET_BYTES=8589934592
            FINALIZE_RESERVE_BYTES=1073741824
            FINALIZE_TIMEOUT_SEC=1200
            MANIFEST_TIMEOUT_SEC=600
            MAX_MANIFEST_BYTES=268435456
            MAX_ARCHIVE_BYTES=17179869184
            MAX_CONFIG_FILE_BYTES=16777216
            MAX_PERSISTENCE_TREE_BYTES=268435456
            MAX_LOG_FILE_BYTES=33554432
            MAX_HOME_METADATA_BYTES=268435456
            HOME_ROOT_TIMEOUT_SEC=180
            EXEC_MAPPING_SAMPLING=file-backed-deleted-memfd
            FILESYSTEM_ROOT_TIMEOUT_SEC=180
            MAX_FILE_CANDIDATES_PER_ROOT=512
            MAX_FILE_PRESERVES_PER_ROOT=96
            FILE_CANDIDATE_MAX_BYTES=1073741824
            NATIVE_JOURNAL_BUDGET_BYTES=1073741824
            ;;
        extended)
            POLICY_ID=extended-v15.3
            GLOBAL_TIMEOUT_SEC=10800
            ACTION_TIMEOUT_SEC=900
            MAX_PROCESS_COUNT=131072
            MAX_NETNS_COUNT=4096
            MAX_PRIORITY_PROCESS_COUNT=512
            MAX_GLOBAL_FD_SCAN_PER_PROCESS=32768
            MAX_FD_PER_PRIORITY_PROCESS=32768
            PRIORITY_NET_TABLE_TIMEOUT_SEC=30
            MAX_PRIORITY_NET_TABLE_BYTES=4194304
            MAX_PRIORITY_NET_TRANSACTION_BYTES=16777216
            MAX_PRIORITY_NET_ACTION_BYTES=536870912
            NETWORK_COMMAND_TIMEOUT_SEC=30
            MAX_NETWORK_COMMAND_BYTES=134217728
            MAX_MAPPING_SAMPLES_PER_PROCESS=128
            MAX_SINGLE_SAMPLE_BYTES=4294967296
            SAMPLE_BUDGET_BYTES=17179869184
            SAMPLE_ITEM_TIMEOUT_SEC=300
            FILE_ITEM_TIMEOUT_SEC=90
            RAW_BUDGET_BYTES=34359738368
            FINALIZE_RESERVE_BYTES=2147483648
            FINALIZE_TIMEOUT_SEC=3600
            MANIFEST_TIMEOUT_SEC=1800
            MAX_MANIFEST_BYTES=1073741824
            MAX_ARCHIVE_BYTES=68719476736
            MAX_CONFIG_FILE_BYTES=67108864
            MAX_PERSISTENCE_TREE_BYTES=1073741824
            MAX_LOG_FILE_BYTES=134217728
            MAX_HOME_METADATA_BYTES=536870912
            HOME_ROOT_TIMEOUT_SEC=600
            EXEC_MAPPING_SAMPLING=file-backed-deleted-memfd
            FILESYSTEM_ROOT_TIMEOUT_SEC=600
            MAX_FILE_CANDIDATES_PER_ROOT=2048
            MAX_FILE_PRESERVES_PER_ROOT=384
            FILE_CANDIDATE_MAX_BYTES=4294967296
            NATIVE_JOURNAL_BUDGET_BYTES=4294967296
            ;;
        *) ir_die "未知 profile: $PROFILE" ;;
    esac

    [ -z "${OVERRIDE_GLOBAL_TIMEOUT_SEC-}" ] || GLOBAL_TIMEOUT_SEC=$OVERRIDE_GLOBAL_TIMEOUT_SEC
    [ -z "${OVERRIDE_ACTION_TIMEOUT_SEC-}" ] || ACTION_TIMEOUT_SEC=$OVERRIDE_ACTION_TIMEOUT_SEC
    if [ -n "${OVERRIDE_ROOT_TIMEOUT_SEC-}" ]; then
        HOME_ROOT_TIMEOUT_SEC=$OVERRIDE_ROOT_TIMEOUT_SEC
        FILESYSTEM_ROOT_TIMEOUT_SEC=$OVERRIDE_ROOT_TIMEOUT_SEC
    fi
    [ -z "${OVERRIDE_RAW_BUDGET_BYTES-}" ] || RAW_BUDGET_BYTES=$OVERRIDE_RAW_BUDGET_BYTES
    [ -z "${OVERRIDE_SAMPLE_BUDGET_BYTES-}" ] || SAMPLE_BUDGET_BYTES=$OVERRIDE_SAMPLE_BUDGET_BYTES
}

# END collector/core/policy.sh

# BEGIN collector/core/budget.sh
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

# END collector/core/budget.sh

# BEGIN collector/core/action_runner.sh
# Append-only action journal and explicit terminal-state runner.

ir_event_append() {
    _ir_e_action=$1
    _ir_e_event=$2
    _ir_e_status=$3
    _ir_e_ref=$4
    IR_ACTION_SEQ=$((IR_ACTION_SEQ + 1))
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_ACTION_SEQ" "$_ir_e_action" "$_ir_e_event" \
        "$(ir_now_epoch)" "$(ir_monotonic_ns)" "$_ir_e_status" "$_ir_e_ref" \
        >> "$IR_ACTION_EVENTS"
}

ir_action_begin() {
    IR_CURRENT_ACTION=$1
    _ir_phase=$2
    _ir_impact=$3
    IR_CURRENT_ACTION_PHASE=$_ir_phase
    IR_CURRENT_ACTION_IMPACT=$_ir_impact
    IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/$IR_CURRENT_ACTION"
    mkdir -p -- "$IR_CURRENT_ACTION_DIR" || return 1
    : > "$IR_CURRENT_ACTION_DIR/stdout.raw"
    : > "$IR_CURRENT_ACTION_DIR/stderr.raw"
    : > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
    printf 'action_id\tcontract_version\tphase\timpact\n%s\t1.0\t%s\t%s\n' \
        "$IR_CURRENT_ACTION" "$_ir_phase" "$_ir_impact" \
        > "$IR_CURRENT_ACTION_DIR/request.tsv"
    IR_ACTION_STATUS=''
    IR_ACTION_DETAIL='NONE'
    IR_ACTION_OUTPUT_COUNT=0
    IR_ACTION_OUTPUT_BYTES=0
    IR_ACTION_START_EPOCH=$(ir_now_epoch)
    IR_ACTION_START_MONO=$(ir_monotonic_ns)
    _ir_ab_now_sec=$(ir_monotonic_sec 2>/dev/null) || _ir_ab_now_sec=0
    if [ "$_ir_phase" = PRESEAL_VALIDATION ] && [ "$_ir_ab_now_sec" -gt 0 ]; then
        IR_ACTION_DEADLINE_MONO_SEC=$((_ir_ab_now_sec + ACTION_TIMEOUT_SEC))
    elif [ "${IR_GLOBAL_DEADLINE_MONO_SEC:-0}" -gt 0 ] && [ "$_ir_ab_now_sec" -gt 0 ]; then
        IR_ACTION_DEADLINE_MONO_SEC=$((_ir_ab_now_sec + ACTION_TIMEOUT_SEC))
        [ "$IR_GLOBAL_DEADLINE_MONO_SEC" -lt "$IR_ACTION_DEADLINE_MONO_SEC" ] && IR_ACTION_DEADLINE_MONO_SEC=$IR_GLOBAL_DEADLINE_MONO_SEC
    else
        IR_ACTION_DEADLINE_MONO_SEC=0
    fi
    IR_ITEM_DEADLINE_MONO_SEC=0
    ir_event_append "$IR_CURRENT_ACTION" STARTED RUNNING "01_raw/actions/$IR_CURRENT_ACTION"
}

ir_action_finish() {
    _ir_rc=$1
    IR_ACTION_END_EPOCH=$(ir_now_epoch)
    IR_ACTION_END_MONO=$(ir_monotonic_ns)
    if [ -z "$IR_ACTION_STATUS" ]; then
        if [ "$_ir_rc" -eq 0 ]; then
            IR_ACTION_STATUS=ERROR
            IR_ACTION_DETAIL=MISSING_EXPLICIT_TERMINAL_STATE
        elif [ "$IR_ACTION_OUTPUT_COUNT" -gt 0 ]; then
            IR_ACTION_STATUS=PARTIAL
            IR_ACTION_DETAIL=NONZERO_WITH_PARTIAL_OUTPUT
        else
            IR_ACTION_STATUS=ERROR
            IR_ACTION_DETAIL=NONZERO_WITHOUT_OUTPUT
        fi
    fi
    printf 'action_id\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\tstart_mono_ns\tend_mono_ns\toutput_count\n' \
        > "$IR_CURRENT_ACTION_DIR/status.tsv"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_CURRENT_ACTION" "$IR_ACTION_STATUS" "$IR_ACTION_DETAIL" "$_ir_rc" \
        "$IR_ACTION_START_EPOCH" "$IR_ACTION_END_EPOCH" \
        "$IR_ACTION_START_MONO" "$IR_ACTION_END_MONO" "$IR_ACTION_OUTPUT_COUNT" \
        >> "$IR_CURRENT_ACTION_DIR/status.tsv"
    printf '%s\t1.0\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_CURRENT_ACTION" "$IR_CURRENT_ACTION_PHASE" "$IR_CURRENT_ACTION_IMPACT" \
        "$IR_ACTION_STATUS" "$IR_ACTION_DETAIL" \
        "$_ir_rc" "$IR_ACTION_START_EPOCH" "$IR_ACTION_END_EPOCH" \
        >> "$IR_ACTION_RUNS"
    ir_event_append "$IR_CURRENT_ACTION" FINISHED "$IR_ACTION_STATUS" "01_raw/actions/$IR_CURRENT_ACTION/status.tsv"
    IR_CURRENT_ACTION=''
    IR_CURRENT_ACTION_DIR=''
    IR_CURRENT_ACTION_PHASE=''
    IR_CURRENT_ACTION_IMPACT=''
}

ir_export_action_worker_context() {
    export IR_ROOT IR_PROCESS_RAW_RECOVERY_ROOT IR_ACTION_EVENTS IR_ACTION_RUNS IR_CURRENT_ACTION IR_CURRENT_ACTION_DIR
    export IR_CURRENT_ACTION_PHASE IR_CURRENT_ACTION_IMPACT IR_ACTION_START_EPOCH IR_ACTION_START_MONO
    export IR_ACTION_DEADLINE_MONO_SEC IR_ITEM_DEADLINE_MONO_SEC IR_ACTION_STATUS IR_ACTION_DETAIL
    export IR_ACTION_OUTPUT_COUNT IR_ACTION_OUTPUT_BYTES IR_PACKAGE_MUTABLE
    export IR_EVIDENCE_BUDGET_ENFORCED
    export IR_GLOBAL_START_EPOCH IR_GLOBAL_START_MONO_SEC IR_GLOBAL_DEADLINE_MONO_SEC
    export IR_BOOT_ID IR_BOOT_ID_SAFE IR_SELF_PATH IR_COLLECTOR_SOURCE_PATH IR_RELEASE_ID IR_SCHEMA_VERSION
    export IR_REQUIREMENT_INDEX_DIR
    export PROFILE ASSET_LABEL CASE_ID LOOKBACK_DAYS DEEP_LOOKBACK_DAYS SENSITIVE REFERENCE_EPOCH
    export NO_HOST_ADVISORY NO_ARCHIVE TOOLBOX TOOLBOX_SHA256 PROBE PROBE_SHA256
    export IR_IOC_COUNT IR_OUTPUT_PARENT COLLECTION_ID POLICY_ID
    export GLOBAL_TIMEOUT_SEC ACTION_TIMEOUT_SEC MAX_PROCESS_COUNT MAX_NETNS_COUNT
    export MAX_PRIORITY_PROCESS_COUNT MAX_GLOBAL_FD_SCAN_PER_PROCESS MAX_FD_PER_PRIORITY_PROCESS
    export PRIORITY_NET_TABLE_TIMEOUT_SEC MAX_PRIORITY_NET_TABLE_BYTES
    export MAX_PRIORITY_NET_TRANSACTION_BYTES MAX_PRIORITY_NET_ACTION_BYTES
    export NETWORK_COMMAND_TIMEOUT_SEC MAX_NETWORK_COMMAND_BYTES
    export MAX_MAPPING_SAMPLES_PER_PROCESS MAX_SINGLE_SAMPLE_BYTES SAMPLE_BUDGET_BYTES
    export SAMPLE_ITEM_TIMEOUT_SEC FILE_ITEM_TIMEOUT_SEC RAW_BUDGET_BYTES FINALIZE_RESERVE_BYTES
    export FINALIZE_TIMEOUT_SEC MANIFEST_TIMEOUT_SEC MAX_MANIFEST_BYTES MAX_ARCHIVE_BYTES
    export BOUNDED_STDERR_MAX_BYTES IR_BOUNDED_STDERR_MAX_BYTES EVIDENCE_BUDGET_GUARD_UNITS
    export MAX_CONFIG_FILE_BYTES MAX_PERSISTENCE_TREE_BYTES MAX_LOG_FILE_BYTES
    export MAX_HOME_METADATA_BYTES HOME_ROOT_TIMEOUT_SEC EXEC_MAPPING_SAMPLING
    export FILESYSTEM_ROOT_TIMEOUT_SEC MAX_FILE_CANDIDATES_PER_ROOT MAX_FILE_PRESERVES_PER_ROOT
    export FILE_CANDIDATE_MAX_BYTES NATIVE_JOURNAL_BUDGET_BYTES
    export IR_TIER_A_COUNT IR_SAMPLE_COMPLETE_COUNT IR_SAMPLE_REQUEST_COUNT IR_SAMPLE_BOUNDED_COUNT
    export IR_SAMPLE_INCOMPLETE_COUNT IR_SAMPLE_BYTES_USED IR_ADVISORY_FAILED IR_ADVISORY_PARTIAL
    export IR_PATH_ENCODING_DEGRADED IR_EVIDENCE_GAP_COUNT IR_PRESERVATION_REQUIRED_COUNT
    export IR_PRESERVATION_COMPLETE_COUNT IR_PRESERVATION_BOUNDED_COUNT
    export IR_PRESERVATION_INCOMPLETE_COUNT IR_PRESERVATION_UNTERMINATED_COUNT
    export IR_TRANSACTION_BOUNDED IR_GLOBAL_FD_BOUNDED IR_NETNS_BOUNDED IR_CANDIDATE_BOUNDED
}

ir_internal_action_worker() {
    _ir_iaw_func=$1
    _ir_iaw_result=$2
    _ir_iaw_state=$3
    _ir_iaw_ready=$4
    _ir_iaw_go=$5
    ir_is_safe_id "$_ir_iaw_func" || return 2
    case $_ir_iaw_func in module_*) ;; *) return 2 ;; esac
    trap - HUP INT TERM
    _ir_iaw_pgid=$(ir_proc_pgid "$$" 2>/dev/null) || _ir_iaw_pgid=0
    _ir_iaw_session=$(ir_proc_session "$$" 2>/dev/null) || _ir_iaw_session=0
    _ir_iaw_start=$(ir_proc_start_ticks "$$" 2>/dev/null) || _ir_iaw_start=0
    {
        printf 'pid\tpgid\tsession_id\tstart_ticks\n'
        printf '%s\t%s\t%s\t%s\n' "$$" "$_ir_iaw_pgid" "$_ir_iaw_session" "$_ir_iaw_start"
    } > "${_ir_iaw_ready}.tmp.$$" && mv -- "${_ir_iaw_ready}.tmp.$$" "$_ir_iaw_ready" || return 2
    while [ ! -r "$_ir_iaw_go" ]; do
        _ir_iaw_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_iaw_remaining=0
        [ "$_ir_iaw_remaining" -gt 0 ] || return 124
        sleep 0.05 2>/dev/null || sleep 1
    done
    IFS= read -r _ir_iaw_mode < "$_ir_iaw_go" || return 2
    case $_ir_iaw_mode in
        GROUP) IR_DISABLE_SETSID=1 ;;
        FALLBACK) IR_DISABLE_SETSID=1 ;;
        *) return 2 ;;
    esac
    export IR_DISABLE_SETSID
    set +e
    "$_ir_iaw_func"
    _ir_iaw_rc=$?
    if ! ir_runtime_state_write "$_ir_iaw_state"; then
        printf '%s\n' 'worker runtime state publication failed' >&2
        rm -f -- "$_ir_iaw_result" "${_ir_iaw_result}.tmp.$$" 2>/dev/null || :
        return 1
    fi
    if ! {
        printf 'status\tdetail\texit_code\toutput_count\n'
        printf '%s\t%s\t%s\t%s\n' "${IR_ACTION_STATUS:-}" "${IR_ACTION_DETAIL:-NONE}" \
            "$_ir_iaw_rc" "${IR_ACTION_OUTPUT_COUNT:-0}"
    } > "${_ir_iaw_result}.tmp.$$" || ! mv -- "${_ir_iaw_result}.tmp.$$" "$_ir_iaw_result"; then
        printf '%s\n' 'worker result commit publication failed' >&2
        rm -f -- "${_ir_iaw_result}.tmp.$$" 2>/dev/null || :
        return 1
    fi
    return "$_ir_iaw_rc"
}

ir_action_worker_ready_read() {
    _ir_awrr_path=$1
    [ -r "$_ir_awrr_path" ] || return 1
    IFS="$IR_TAB" read -r _ir_awrr_h1 _ir_awrr_h2 _ir_awrr_h3 _ir_awrr_h4 _ir_awrr_hextra \
        < "$_ir_awrr_path" || return 1
    [ "$_ir_awrr_h1" = pid ] && [ "$_ir_awrr_h2" = pgid ] && \
        [ "$_ir_awrr_h3" = session_id ] && [ "$_ir_awrr_h4" = start_ticks ] && \
        [ -z "$_ir_awrr_hextra" ] || return 1
    _ir_awrr_row=''
    _ir_awrr_seen=0
    while IFS= read -r _ir_awrr_line || [ -n "$_ir_awrr_line" ]; do
        _ir_awrr_seen=$((_ir_awrr_seen + 1))
        [ "$_ir_awrr_seen" -eq 1 ] && continue
        [ -z "$_ir_awrr_line" ] && continue
        [ -z "$_ir_awrr_row" ] || return 1
        _ir_awrr_row=$_ir_awrr_line
    done < "$_ir_awrr_path"
    [ -n "$_ir_awrr_row" ] || return 1
    IFS="$IR_TAB" read -r IR_WORKER_READY_PID IR_WORKER_READY_PGID \
        IR_WORKER_READY_SESSION IR_WORKER_READY_START _ir_awrr_extra <<EOF
$_ir_awrr_row
EOF
    [ -z "$_ir_awrr_extra" ] || return 1
    ir_is_uint "${IR_WORKER_READY_PID:-}" || return 1
    ir_is_uint "${IR_WORKER_READY_PGID:-}" || return 1
    ir_is_uint "${IR_WORKER_READY_SESSION:-}" || return 1
    ir_is_uint "${IR_WORKER_READY_START:-}" || return 1
}

ir_action_worker_result_read() {
    _ir_awr_path=$1
    [ -r "$_ir_awr_path" ] || return 1
    IFS="$IR_TAB" read -r _ir_awr_h1 _ir_awr_h2 _ir_awr_h3 _ir_awr_h4 _ir_awr_hextra \
        < "$_ir_awr_path" || return 1
    [ "$_ir_awr_h1" = status ] && [ "$_ir_awr_h2" = detail ] && \
        [ "$_ir_awr_h3" = exit_code ] && [ "$_ir_awr_h4" = output_count ] && \
        [ -z "$_ir_awr_hextra" ] || return 1
    _ir_awr_row=''
    _ir_awr_extra=''
    _ir_awr_seen=0
    while IFS= read -r _ir_awr_line || [ -n "$_ir_awr_line" ]; do
        _ir_awr_seen=$((_ir_awr_seen + 1))
        [ "$_ir_awr_seen" -eq 1 ] && continue
        [ -z "$_ir_awr_line" ] && continue
        [ -z "$_ir_awr_row" ] || return 1
        _ir_awr_row=$_ir_awr_line
    done < "$_ir_awr_path"
    [ -n "$_ir_awr_row" ] || return 1
    IFS="$IR_TAB" read -r IR_WORKER_STATUS IR_WORKER_DETAIL IR_WORKER_RC \
        IR_WORKER_OUTPUT_COUNT _ir_awr_extra <<EOF
$_ir_awr_row
EOF
    [ -z "$_ir_awr_extra" ] || return 1
    case ${IR_WORKER_STATUS:-} in
        SUCCESS|EMPTY_VALIDATED|BOUNDED_TIME|BOUNDED_COUNT|BOUNDED_BYTES|PARTIAL|DENIED|UNSUPPORTED|CHANGED_DURING_READ|INTERFERED|ERROR|ABORTED) ;;
        *) return 1 ;;
    esac
    ir_is_safe_id "${IR_WORKER_DETAIL:-}" || return 1
    ir_is_uint "${IR_WORKER_RC:-}" || return 1
    ir_is_uint "${IR_WORKER_OUTPUT_COUNT:-}" || return 1
    return 0
}

ir_active_action_identity_matches() {
    _ir_aaim_pid=${IR_ACTIVE_ACTION_PID:-0}
    _ir_aaim_expected=${IR_ACTIVE_ACTION_START_TICKS:-0}
    ir_is_uint "$_ir_aaim_pid" || return 1
    [ "$_ir_aaim_pid" -gt 0 ] || return 1
    _ir_aaim_observed=$(ir_proc_start_ticks "$_ir_aaim_pid" 2>/dev/null) || return 1
    [ "$_ir_aaim_observed" = "$_ir_aaim_expected" ]
}

ir_clear_active_action() {
    IR_ACTIVE_ACTION_PID=0
    IR_ACTIVE_ACTION_START_TICKS=0
    IR_ACTIVE_ACTION_SESSION_ID=0
    IR_ACTIVE_ACTION_GROUP=0
    IR_ACTIVE_ACTION_WATCHDOG_PID=0
}

ir_action_watchdog_sleep_prepare() {
    IR_ACTION_WATCHDOG_SLEEP=''
    _ir_awsp_command=$(command -v sleep 2>/dev/null) || return 126
    [ -n "$_ir_awsp_command" ] || return 126
    "$_ir_awsp_command" 0 </dev/null >/dev/null 2>&1 || return 126
    IR_ACTION_WATCHDOG_SLEEP=$_ir_awsp_command
}

ir_action_watchdog_error_write() {
    _ir_awew_path=$1
    _ir_awew_reason=$2
    _ir_awew_rc=$3
    {
        printf 'reason\texit_code\n'
        printf '%s\t%s\n' "$_ir_awew_reason" "$_ir_awew_rc"
    } > "$_ir_awew_path"
}

ir_terminate_active_action() {
    if ir_active_action_identity_matches; then
        if [ "${IR_ACTIVE_ACTION_GROUP:-0}" -eq 1 ] && \
           [ "${IR_ACTIVE_ACTION_SESSION_ID:-0}" -gt 0 ] && \
           ir_process_group_has_live_members "$IR_ACTIVE_ACTION_PID" "$IR_ACTIVE_ACTION_SESSION_ID"; then
            kill -TERM "-${IR_ACTIVE_ACTION_PID}" 2>/dev/null || :
            sleep 0.05 2>/dev/null || :
            kill -KILL "-${IR_ACTIVE_ACTION_PID}" 2>/dev/null || :
            ir_wait_process_group_quiescent "$IR_ACTIVE_ACTION_PID" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
        else
            _ir_taa_tree=$(ir_process_tree_pids "$IR_ACTIVE_ACTION_PID" 2>/dev/null) || _ir_taa_tree=$IR_ACTIVE_ACTION_PID
            ir_signal_pid_list TERM $_ir_taa_tree
            sleep 0.05 2>/dev/null || :
            ir_signal_pid_list KILL $_ir_taa_tree
        fi
        wait "$IR_ACTIVE_ACTION_PID" 2>/dev/null || :
    fi
    if ir_is_uint "${IR_ACTIVE_ACTION_WATCHDOG_PID:-0}" && [ "$IR_ACTIVE_ACTION_WATCHDOG_PID" -gt 0 ]; then
        kill -TERM "$IR_ACTIVE_ACTION_WATCHDOG_PID" 2>/dev/null || :
        wait "$IR_ACTIVE_ACTION_WATCHDOG_PID" 2>/dev/null || :
    fi
    ir_clear_active_action
}

ir_run_action() {
    _ir_ra_id=$1
    _ir_ra_phase=$2
    _ir_ra_impact=$3
    _ir_ra_func=$4
    ir_log "Action $_ir_ra_id"
    ir_action_begin "$_ir_ra_id" "$_ir_ra_phase" "$_ir_ra_impact" || ir_die "无法开始动作 $_ir_ra_id"
    if ir_global_time_exceeded; then
        ir_set_action_status BOUNDED_TIME GLOBAL_DEADLINE_BEFORE_ACTION
        ir_action_finish 0
        return 0
    fi
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       [ "$_ir_ra_phase" != PRESEAL_VALIDATION ] && \
       [ -s "$IR_ROOT/00_case/evidence_budget_stop.flag" ]; then
        ir_set_action_status BOUNDED_BYTES EVIDENCE_BUDGET_STOPPED_AFTER_VIOLATION
        ir_action_finish 0
        return 0
    fi
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       [ "$_ir_ra_phase" != PRESEAL_VALIDATION ]; then
        if ! ir_remaining_evidence_budget >/dev/null 2>&1; then
            ir_set_action_status PARTIAL EVIDENCE_BUDGET_UNMEASURABLE
            ir_action_finish 1
            return 0
        fi
        if [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
            ir_set_action_status BOUNDED_BYTES "${IR_EVIDENCE_BUDGET_STATE:-RAW_BUDGET_EXHAUSTED}"
            ir_action_finish 0
            return 0
        fi
    fi

    _ir_ra_result="$IR_CURRENT_ACTION_DIR/worker_result.tsv"
    _ir_ra_state="$IR_CURRENT_ACTION_DIR/worker_state.tsv"
    _ir_ra_timeout_flag="$IR_CURRENT_ACTION_DIR/worker_timeout.flag"
    _ir_ra_watchdog_error_flag="$IR_CURRENT_ACTION_DIR/worker_watchdog_error.tsv"
    _ir_ra_ready="$IR_CURRENT_ACTION_DIR/worker_ready.tsv"
    _ir_ra_go="$IR_CURRENT_ACTION_DIR/worker_go.raw"
    rm -f -- "$_ir_ra_result" "$_ir_ra_state" "$_ir_ra_timeout_flag" \
        "$_ir_ra_watchdog_error_flag" "$_ir_ra_ready" "$_ir_ra_go" 2>/dev/null || :
    if ! ir_action_watchdog_sleep_prepare; then
        ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
            SLEEP_PREFLIGHT_FAILED 126 || :
        [ ! -f "$_ir_ra_watchdog_error_flag" ] || \
            ir_record_output "${_ir_ra_watchdog_error_flag#"$IR_ROOT"/}"
        ir_set_action_status ERROR ACTION_WATCHDOG_PREREQUISITE_FAILED
        ir_action_finish 126
        _ir_ra_after_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_after_bytes=UNKNOWN
        printf '%s\t%s\t%s\n' "$_ir_ra_id" "$_ir_ra_after_bytes" "$(ir_now_epoch)" >> "$IR_ROOT/00_case/budget_checkpoints.tsv"
        return 0
    fi
    _ir_ra_sleep_command=$IR_ACTION_WATCHDOG_SLEEP
    _ir_ra_group=0
    _ir_ra_startup_failure=0
    _ir_ra_watchdog_failure=0
    if [ "${IR_CAN_REEXEC_ACTION_WORKER:-0}" -eq 1 ] && [ -r "${IR_SELF_PATH:-}" ] && \
       command -v setsid >/dev/null 2>&1; then
        ir_export_action_worker_context
        IR_INTERNAL_ACTION_WORKER=1 setsid sh "$IR_SELF_PATH" --ir-internal-action-worker \
            "$_ir_ra_func" "$_ir_ra_result" "$_ir_ra_state" "$_ir_ra_ready" "$_ir_ra_go" \
            > "$IR_CURRENT_ACTION_DIR/stdout.raw" 2> "$IR_CURRENT_ACTION_DIR/stderr.raw" &
        _ir_ra_pid=$!
        _ir_ra_group=1
    else
        (
            trap - HUP INT TERM
            set +e
            "$_ir_ra_func"
            _ir_worker_rc=$?
            if ! ir_runtime_state_write "$_ir_ra_state"; then
                printf '%s\n' 'worker runtime state publication failed' >&2
                rm -f -- "$_ir_ra_result" "${_ir_ra_result}.tmp.$$" 2>/dev/null || :
                exit 1
            fi
            if ! {
                printf 'status\tdetail\texit_code\toutput_count\n'
                printf '%s\t%s\t%s\t%s\n' "${IR_ACTION_STATUS:-}" "${IR_ACTION_DETAIL:-NONE}" \
                    "$_ir_worker_rc" "${IR_ACTION_OUTPUT_COUNT:-0}"
            } > "${_ir_ra_result}.tmp.$$" || ! mv -- "${_ir_ra_result}.tmp.$$" "$_ir_ra_result"; then
                printf '%s\n' 'worker result commit publication failed' >&2
                rm -f -- "${_ir_ra_result}.tmp.$$" 2>/dev/null || :
                exit 1
            fi
            exit "$_ir_worker_rc"
        ) > "$IR_CURRENT_ACTION_DIR/stdout.raw" 2> "$IR_CURRENT_ACTION_DIR/stderr.raw" &
        _ir_ra_pid=$!
    fi
    IR_ACTIVE_ACTION_PID=$_ir_ra_pid
    IR_ACTIVE_ACTION_START_TICKS=$(ir_proc_start_ticks "$_ir_ra_pid" 2>/dev/null) || IR_ACTIVE_ACTION_START_TICKS=0
    if [ "$_ir_ra_group" -eq 1 ]; then
        _ir_ra_ready_attempt=0
        while [ ! -r "$_ir_ra_ready" ] && [ "$_ir_ra_ready_attempt" -lt 20 ] && \
              kill -0 "$_ir_ra_pid" 2>/dev/null; do
            _ir_ra_ready_attempt=$((_ir_ra_ready_attempt + 1))
            if ! "$_ir_ra_sleep_command" 0.05 2>/dev/null; then
                _ir_ra_startup_failure=1
                _ir_ra_watchdog_failure=1
                ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
                    SLEEP_RUNTIME_FAILED 126 || :
                break
            fi
        done
        if [ "$_ir_ra_watchdog_failure" -eq 0 ] && \
           ir_action_worker_ready_read "$_ir_ra_ready" && \
           [ "$IR_WORKER_READY_PID" = "$_ir_ra_pid" ] && \
           [ "$IR_WORKER_READY_PGID" = "$_ir_ra_pid" ] && \
           [ "$IR_WORKER_READY_SESSION" = "$_ir_ra_pid" ]; then
            IR_ACTIVE_ACTION_START_TICKS=$IR_WORKER_READY_START
            IR_ACTIVE_ACTION_SESSION_ID=$IR_WORKER_READY_SESSION
            _ir_ra_mode=GROUP
        else
            _ir_ra_startup_failure=1
            _ir_ra_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_tree=$_ir_ra_pid
            ir_signal_pid_list TERM $_ir_ra_tree
            "$_ir_ra_sleep_command" 1 2>/dev/null || :
            ir_signal_pid_list KILL $_ir_ra_tree
        fi
        if [ "$_ir_ra_startup_failure" -eq 0 ]; then
            printf '%s\n' "$_ir_ra_mode" > "${_ir_ra_go}.tmp.$$" && \
                if ! mv -- "${_ir_ra_go}.tmp.$$" "$_ir_ra_go"; then
                    _ir_ra_startup_failure=1
                    _ir_ra_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_tree=$_ir_ra_pid
                    ir_signal_pid_list TERM $_ir_ra_tree
                    "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
                    ir_signal_pid_list KILL $_ir_ra_tree
                fi
        fi
    fi
    IR_ACTIVE_ACTION_GROUP=$_ir_ra_group

    if [ "$_ir_ra_startup_failure" -eq 1 ]; then
        wait "$_ir_ra_pid" 2>/dev/null || :
        ir_clear_active_action
        if [ "$_ir_ra_watchdog_failure" -eq 1 ]; then
            [ ! -f "$_ir_ra_watchdog_error_flag" ] || \
                ir_record_output "${_ir_ra_watchdog_error_flag#"$IR_ROOT"/}"
            ir_set_action_status ERROR ACTION_WATCHDOG_RUNTIME_FAILED
            ir_action_finish 126
        else
            ir_set_action_status ERROR WORKER_READY_TIMEOUT
            ir_action_finish 1
        fi
        _ir_ra_after_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_after_bytes=UNKNOWN
        printf '%s\t%s\t%s\n' "$_ir_ra_id" "$_ir_ra_after_bytes" "$(ir_now_epoch)" >> "$IR_ROOT/00_case/budget_checkpoints.tsv"
        [ "$_ir_ra_watchdog_failure" -eq 1 ] && return 0
        return 1
    fi

    _ir_ra_seconds=$(ir_remaining_action_seconds 2>/dev/null) || _ir_ra_seconds=0
    _ir_ra_watchdog=''
    if [ "$_ir_ra_seconds" -le 0 ]; then
        : > "$_ir_ra_timeout_flag"
        _ir_ra_tree=''
        if [ "$_ir_ra_group" -eq 1 ]; then
            printf 'PGID:%s\n' "$_ir_ra_pid" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
            kill -TERM "-$_ir_ra_pid" 2>/dev/null || :
        else
            _ir_ra_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_tree=$_ir_ra_pid
            printf '%s\n' "$_ir_ra_tree" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
            ir_signal_pid_list TERM $_ir_ra_tree
        fi
        "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
        if [ "$_ir_ra_group" -eq 1 ]; then
            kill -KILL "-$_ir_ra_pid" 2>/dev/null || :
            ir_wait_process_group_quiescent "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
        else
            ir_signal_pid_list KILL $_ir_ra_tree
        fi
        : > "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
        if [ "$_ir_ra_group" -eq 1 ]; then
            kill -0 "-$_ir_ra_pid" 2>/dev/null && printf 'PGID:%s\n' "$_ir_ra_pid" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
        else
            for _ir_ra_survivor in $_ir_ra_tree; do
                kill -0 "$_ir_ra_survivor" 2>/dev/null && printf '%s\n' "$_ir_ra_survivor" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
            done
        fi
    else
        (
            set +e
            _ir_aw_sleep_pid=''
            trap '[ -n "${_ir_aw_sleep_pid:-}" ] && kill "$_ir_aw_sleep_pid" 2>/dev/null || :; exit 0' HUP INT TERM
            "$_ir_ra_sleep_command" "$_ir_ra_seconds" &
            _ir_aw_sleep_pid=$!
            if wait "$_ir_aw_sleep_pid"; then
                _ir_aw_state=TIMEOUT
                _ir_aw_sleep_rc=0
            else
                _ir_aw_sleep_rc=$?
                _ir_aw_state=WATCHDOG_ERROR
                ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
                    SLEEP_RUNTIME_FAILED "$_ir_aw_sleep_rc" || :
            fi
            if { [ "$_ir_ra_group" -eq 1 ] && ir_process_group_has_live_members "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID"; } || \
               { [ "$_ir_ra_group" -ne 1 ] && kill -0 "$_ir_ra_pid" 2>/dev/null; }; then
                [ "$_ir_aw_state" != TIMEOUT ] || : > "$_ir_ra_timeout_flag"
                _ir_aw_tree=''
                if [ "$_ir_ra_group" -eq 1 ]; then
                    printf 'PGID:%s\n' "$_ir_ra_pid" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
                    kill -TERM "-$_ir_ra_pid" 2>/dev/null || :
                else
                    _ir_aw_tree=$(ir_process_tree_pids "$_ir_ra_pid" 2>/dev/null) || _ir_aw_tree=$_ir_ra_pid
                    printf '%s\n' "$_ir_aw_tree" > "$IR_CURRENT_ACTION_DIR/worker_timeout_pids.raw"
                    ir_signal_pid_list TERM $_ir_aw_tree
                fi
                "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
                if [ "$_ir_ra_group" -eq 1 ]; then
                    kill -KILL "-$_ir_ra_pid" 2>/dev/null || :
                    ir_wait_process_group_quiescent "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
                else
                    ir_signal_pid_list KILL $_ir_aw_tree
                fi
                : > "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
                if [ "$_ir_ra_group" -eq 1 ]; then
                    kill -0 "-$_ir_ra_pid" 2>/dev/null && printf 'PGID:%s\n' "$_ir_ra_pid" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
                else
                    for _ir_aw_survivor in $_ir_aw_tree; do
                        kill -0 "$_ir_aw_survivor" 2>/dev/null && printf '%s\n' "$_ir_aw_survivor" >> "$IR_CURRENT_ACTION_DIR/worker_timeout_survivors.raw"
                    done
                fi
            fi
            [ "$_ir_aw_state" != WATCHDOG_ERROR ] || exit 126
            exit 0
        ) </dev/null >/dev/null 2>&1 &
        _ir_ra_watchdog=$!
        IR_ACTIVE_ACTION_WATCHDOG_PID=$_ir_ra_watchdog
    fi
    if wait "$_ir_ra_pid" 2>/dev/null; then
        _ir_ra_rc=0
    else
        _ir_ra_rc=$?
    fi
    _ir_ra_residual_group=0
    if [ "$_ir_ra_group" -eq 1 ] && [ ! -f "$_ir_ra_timeout_flag" ] && \
       [ ! -f "$_ir_ra_watchdog_error_flag" ]; then
        _ir_ra_residual_pids=$(ir_process_group_pids "$_ir_ra_pid" 2>/dev/null) || _ir_ra_residual_pids=''
        if [ -n "$_ir_ra_residual_pids" ]; then
            _ir_ra_residual_group=1
            {
                printf 'pid\tstart_ticks\n'
                for _ir_ra_residual_pid in $_ir_ra_residual_pids; do
                    _ir_ra_residual_start=$(ir_proc_start_ticks "$_ir_ra_residual_pid" 2>/dev/null) || _ir_ra_residual_start=UNKNOWN
                    printf '%s\t%s\n' "$_ir_ra_residual_pid" "$_ir_ra_residual_start"
                done
            } > "$IR_CURRENT_ACTION_DIR/worker_residual_processes.tsv"
            for _ir_ra_residual_pid in $_ir_ra_residual_pids; do
                _ir_ra_residual_session=$(ir_proc_session "$_ir_ra_residual_pid" 2>/dev/null) || continue
                [ "$_ir_ra_residual_session" = "$IR_ACTIVE_ACTION_SESSION_ID" ] || continue
                kill -TERM "$_ir_ra_residual_pid" 2>/dev/null || :
            done
            "$_ir_ra_sleep_command" 0.05 2>/dev/null || :
            for _ir_ra_residual_pid in $_ir_ra_residual_pids; do
                _ir_ra_residual_session=$(ir_proc_session "$_ir_ra_residual_pid" 2>/dev/null) || continue
                [ "$_ir_ra_residual_session" = "$IR_ACTIVE_ACTION_SESSION_ID" ] || continue
                kill -KILL "$_ir_ra_residual_pid" 2>/dev/null || :
            done
            ir_wait_process_group_quiescent "$_ir_ra_pid" "$IR_ACTIVE_ACTION_SESSION_ID" 20 || :
        fi
    fi
    _ir_ra_watchdog_rc=0
    _ir_ra_watchdog_cancelled=0
    if [ -n "${_ir_ra_watchdog:-}" ]; then
        if [ -f "$_ir_ra_timeout_flag" ] || [ -f "$_ir_ra_watchdog_error_flag" ]; then
            # The worker shell can exit on TERM before its descendants. Wait
            # for the watchdog's captured-tree KILL phase to finish.
            :
        else
            _ir_ra_watchdog_cancelled=1
            kill -TERM "$_ir_ra_watchdog" 2>/dev/null || :
        fi
        if wait "$_ir_ra_watchdog" 2>/dev/null; then
            _ir_ra_watchdog_rc=0
        else
            _ir_ra_watchdog_rc=$?
        fi
    fi
    ir_clear_active_action
    if [ -f "$_ir_ra_watchdog_error_flag" ] || \
       { [ "$_ir_ra_watchdog_cancelled" -eq 0 ] && [ "$_ir_ra_watchdog_rc" -ne 0 ]; }; then
        rm -f -- "$_ir_ra_timeout_flag" 2>/dev/null || :
        if [ ! -f "$_ir_ra_watchdog_error_flag" ]; then
            ir_action_watchdog_error_write "$_ir_ra_watchdog_error_flag" \
                WATCHDOG_PROCESS_FAILED "$_ir_ra_watchdog_rc" || :
        fi
        [ ! -f "$_ir_ra_watchdog_error_flag" ] || \
            ir_record_output "${_ir_ra_watchdog_error_flag#"$IR_ROOT"/}"
        IR_ACTION_OUTPUT_COUNT=0
        while IFS= read -r _ir_ra_artifact_ref || [ -n "$_ir_ra_artifact_ref" ]; do
            IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
        done < "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
        ir_set_action_status ERROR ACTION_WATCHDOG_RUNTIME_FAILED
        _ir_ra_rc=126
        ir_reconcile_runtime_counters_from_ledgers
    elif [ -f "$_ir_ra_timeout_flag" ]; then
        rm -f -- "$_ir_ra_timeout_flag" 2>/dev/null || :
        IR_ACTION_OUTPUT_COUNT=0
        while IFS= read -r _ir_ra_artifact_ref || [ -n "$_ir_ra_artifact_ref" ]; do
            IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
        done < "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
        if [ "$_ir_ra_group" -eq 1 ]; then
            ir_set_action_status BOUNDED_TIME ACTION_HARD_DEADLINE
        else
            printf 'timeout_isolation\tPROCESS_TREE_FALLBACK\n' \
                > "$IR_CURRENT_ACTION_DIR/worker_timeout_isolation.tsv"
            ir_record_output "${IR_CURRENT_ACTION_DIR#"$IR_ROOT"/}/worker_timeout_isolation.tsv"
            ir_set_action_status PARTIAL ACTION_TIMEOUT_ISOLATION_DEGRADED
        fi
        _ir_ra_rc=124
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
        ir_reconcile_runtime_counters_from_ledgers
    elif [ -r "$_ir_ra_result" ]; then
        _ir_ra_commit_valid=0
        if [ ! -r "$_ir_ra_state" ]; then
            ir_set_action_status ERROR WORKER_STATE_MISSING
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        elif ! ir_action_worker_result_read "$_ir_ra_result"; then
            ir_set_action_status ERROR WORKER_RESULT_INVALID
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        elif ! ir_runtime_state_validate "$_ir_ra_state"; then
            ir_set_action_status ERROR WORKER_STATE_INVALID
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        elif [ "$IR_WORKER_RC" -ne "$_ir_ra_rc" ]; then
            ir_set_action_status ERROR WORKER_EXIT_MISMATCH
            _ir_ra_rc=1
            ir_reconcile_runtime_counters_from_ledgers
        else
            if ir_runtime_state_load "$_ir_ra_state"; then
                _ir_ra_commit_valid=1
            else
                ir_set_action_status ERROR WORKER_STATE_APPLY_FAILED
                _ir_ra_rc=1
                ir_reconcile_runtime_counters_from_ledgers
            fi
        fi
        if [ "$_ir_ra_commit_valid" -eq 1 ]; then
            IR_ACTION_STATUS=$IR_WORKER_STATUS
            IR_ACTION_DETAIL=$IR_WORKER_DETAIL
            IR_ACTION_OUTPUT_COUNT=$IR_WORKER_OUTPUT_COUNT
            _ir_ra_rc=$IR_WORKER_RC
            if [ "$_ir_ra_residual_group" -eq 1 ]; then
                ir_record_output "${IR_CURRENT_ACTION_DIR#"$IR_ROOT"/}/worker_residual_processes.tsv"
                ir_set_action_status PARTIAL ACTION_RESIDUAL_PROCESSES_TERMINATED
                _ir_ra_rc=1
            fi
        fi
    else
        ir_set_action_status ERROR WORKER_RESULT_MISSING
        _ir_ra_rc=1
        ir_reconcile_runtime_counters_from_ledgers
    fi
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       ! ir_evidence_budget_postwrite_check; then
        _ir_ra_budget_detail=${IR_EVIDENCE_POSTWRITE_STATE:-UNAVAILABLE}
        printf '%s\t%s\n' "$_ir_ra_id" "$_ir_ra_budget_detail" \
            > "$IR_ROOT/00_case/evidence_budget_stop.flag" 2>/dev/null || :
        case $_ir_ra_budget_detail in
            RAW_BUDGET_EXCEEDED|FINALIZE_RESERVE_CONSUMED)
                ir_set_action_status BOUNDED_BYTES EVIDENCE_BUDGET_${_ir_ra_budget_detail}
                [ "$_ir_ra_rc" -eq 124 ] || [ "$_ir_ra_rc" -eq 126 ] || _ir_ra_rc=125
                ;;
            *)
                ir_set_action_status PARTIAL EVIDENCE_BUDGET_UNMEASURABLE
                [ "$_ir_ra_rc" -eq 124 ] || [ "$_ir_ra_rc" -eq 126 ] || _ir_ra_rc=1
                ;;
        esac
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
    fi
    ir_refresh_sample_budget_from_artifacts 2>/dev/null || :
    ir_action_finish "$_ir_ra_rc"
    _ir_ra_after_bytes=$(ir_package_bytes 2>/dev/null) || _ir_ra_after_bytes=UNKNOWN
    printf '%s\t%s\t%s\n' "$_ir_ra_id" "$_ir_ra_after_bytes" "$(ir_now_epoch)" >> "$IR_ROOT/00_case/budget_checkpoints.tsv"
}
ir_abort_handler() {
    _ir_sig=$1
    [ "$IR_ABORTING" -eq 0 ] || exit 130
    IR_ABORTING=1
    ir_terminate_active_action
    if [ -n "$IR_CURRENT_ACTION" ] && [ -n "${IR_ACTION_EVENTS-}" ]; then
        IR_ACTION_STATUS=ABORTED
        IR_ACTION_DETAIL="SIGNAL_${_ir_sig}"
        ir_action_finish 130
    fi
    if [ -n "${IR_ROOT-}" ] && [ -d "${IR_ROOT-}" ]; then
        printf '%s\t%s\t%s\n' "$(ir_now_epoch)" "$(ir_monotonic_ns)" "$_ir_sig" \
            > "$IR_ROOT/99_diagnostics/collector_aborted.tsv" 2>/dev/null || :
    fi
    command -v ir_cleanup_runtime_indexes >/dev/null 2>&1 && ir_cleanup_runtime_indexes
    exit 130
}

# END collector/core/action_runner.sh

# BEGIN collector/core/status.sh
# Package state derivation. States are intentionally independent.

ir_status_count() {
    _ir_sc_status=$1
    _ir_sc_count=0
    if [ -r "$IR_ACTION_RUNS" ]; then
        while IFS="$IR_TAB" read -r _ir_id _ir_ver _ir_phase _ir_impact _ir_status _ir_detail _ir_rc _ir_start _ir_end
        do
            [ "$_ir_status" = "$_ir_sc_status" ] && _ir_sc_count=$((_ir_sc_count + 1))
        done < "$IR_ACTION_RUNS"
    fi
    printf '%s\n' "$_ir_sc_count"
}

ir_impact_state_count() {
    _ir_isc_impact=$1
    _ir_isc_status=$2
    _ir_isc_count=0
    if [ -r "$IR_ACTION_RUNS" ]; then
        while IFS="$IR_TAB" read -r _ir_id _ir_ver _ir_phase _ir_impact _ir_status _ir_detail _ir_rc _ir_start _ir_end
        do
            [ "$_ir_impact" = "$_ir_isc_impact" ] && [ "$_ir_status" = "$_ir_isc_status" ] && \
                _ir_isc_count=$((_ir_isc_count + 1))
        done < "$IR_ACTION_RUNS"
    fi
    printf '%s\n' "$_ir_isc_count"
}

ir_action_state() {
    _ir_as_id=$1
    _ir_as_result=MISSING
    if [ -r "$IR_ACTION_RUNS" ]; then
        while IFS="$IR_TAB" read -r _ir_id _ir_ver _ir_phase _ir_impact _ir_status _ir_detail _ir_rc _ir_start _ir_end
        do
            [ "$_ir_id" = "$_ir_as_id" ] && _ir_as_result=$_ir_status
        done < "$IR_ACTION_RUNS"
    fi
    printf '%s\n' "$_ir_as_result"
}

ir_derive_package_states() {
    _ir_errors=$(ir_status_count ERROR)
    _ir_aborted=$(( $(ir_impact_state_count blocking ABORTED) + $(ir_impact_state_count core-gap ABORTED) ))
    _ir_partial=0
    for _ir_failure_state in PARTIAL DENIED UNSUPPORTED CHANGED_DURING_READ INTERFERED ERROR
    do
        _ir_partial=$((_ir_partial + $(ir_impact_state_count blocking "$_ir_failure_state") + $(ir_impact_state_count core-gap "$_ir_failure_state")))
    done
    _ir_bounded=0
    for _ir_bounded_state in BOUNDED_TIME BOUNDED_COUNT BOUNDED_BYTES
    do
        _ir_bounded=$((_ir_bounded + $(ir_impact_state_count blocking "$_ir_bounded_state") + $(ir_impact_state_count core-gap "$_ir_bounded_state")))
    done

    if [ "$_ir_aborted" -gt 0 ]; then
        ACQUISITION_STATE=ABORTED
    elif [ "$_ir_errors" -gt 0 ]; then
        ACQUISITION_STATE=INCOMPLETE
    elif [ "$_ir_partial" -gt 0 ]; then
        ACQUISITION_STATE=INCOMPLETE
    elif [ "$_ir_bounded" -gt 0 ]; then
        ACQUISITION_STATE=BOUNDED
    else
        ACQUISITION_STATE=COMPLETE
    fi

    _ir_proc_state=$(ir_action_state core_proc_snapshot)
    _ir_net_state=$(ir_action_state core_network_proc)
    case "$_ir_proc_state:$_ir_net_state" in
        SUCCESS:SUCCESS)
        VOLATILE_STATE=COMPLETE
        ;;
        SUCCESS:BOUNDED_*|BOUNDED_*:SUCCESS|BOUNDED_*:BOUNDED_*)
        VOLATILE_STATE=BOUNDED
        [ "$ACQUISITION_STATE" = COMPLETE ] && ACQUISITION_STATE=BOUNDED
        ;;
        *)
        VOLATILE_STATE=INCOMPLETE
        [ "$ACQUISITION_STATE" = COMPLETE ] && ACQUISITION_STATE=INCOMPLETE
        ;;
    esac

    ir_reconcile_preservation_requirements
    if [ -r "$IR_ROOT/00_case/preservation_results_reconciled.tsv" ]; then
        IR_PRESERVATION_REQUIRED_COUNT=0
        IR_PRESERVATION_COMPLETE_COUNT=0
        IR_PRESERVATION_BOUNDED_COUNT=0
        IR_PRESERVATION_INCOMPLETE_COUNT=0
        IR_PRESERVATION_UNTERMINATED_COUNT=0
        while IFS="$IR_TAB" read -r _ir_req _ir_outcome _ir_attempt _ir_artifact _ir_hash _ir_bytes _ir_identity _ir_gap
        do
            [ "$_ir_req" = requirement_id ] && continue
            [ -n "$_ir_req" ] || continue
            IR_PRESERVATION_REQUIRED_COUNT=$((IR_PRESERVATION_REQUIRED_COUNT + 1))
            case $_ir_outcome in
                COMPLETE|EMPTY_VALIDATED) IR_PRESERVATION_COMPLETE_COUNT=$((IR_PRESERVATION_COMPLETE_COUNT + 1)) ;;
                BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) IR_PRESERVATION_BOUNDED_COUNT=$((IR_PRESERVATION_BOUNDED_COUNT + 1)) ;;
                INCOMPLETE|DENIED|UNSUPPORTED|CHANGED|INTERFERED) IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1)) ;;
                *) IR_PRESERVATION_UNTERMINATED_COUNT=$((IR_PRESERVATION_UNTERMINATED_COUNT + 1)); IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1)) ;;
            esac
        done < "$IR_ROOT/00_case/preservation_results_reconciled.tsv"
    fi
    if [ "${IR_PRESERVATION_REQUIRED_COUNT:-0}" -eq 0 ]; then
        SAMPLE_STATE=NOT_REQUESTED
    elif [ "${IR_PRESERVATION_INCOMPLETE_COUNT:-0}" -gt 0 ]; then
        SAMPLE_STATE=INCOMPLETE
    elif [ "${IR_PRESERVATION_BOUNDED_COUNT:-0}" -gt 0 ]; then
        SAMPLE_STATE=BOUNDED
    elif [ "${IR_PRESERVATION_COMPLETE_COUNT:-0}" -eq "${IR_PRESERVATION_REQUIRED_COUNT:-0}" ]; then
        SAMPLE_STATE=COMPLETE
    else
        SAMPLE_STATE=INCOMPLETE
    fi

    # Host advisory state reports what was actually produced.  The legacy
    # --no-host-advisory flag is deliberately unable to suppress candidate
    # promotion or hide advisory failures because both would reduce or
    # misrepresent the acquired evidence.
    if [ "${IR_ADVISORY_FAILED:-0}" -gt 0 ]; then
        HOST_ADVISORY_STATE=FAILED
    elif [ "${IR_ADVISORY_PARTIAL:-0}" -gt 0 ]; then
        HOST_ADVISORY_STATE=PARTIAL
    else
        HOST_ADVISORY_STATE=VALID
    fi

    SEAL_STATE=UNSEALED
    TRANSPORT_STATE=NOT_VERIFIED
    OFFLINE_ANALYSIS_STATE=NOT_RUN

    if [ "$ACQUISITION_STATE" = ABORTED ] || [ "$ACQUISITION_STATE" = INCOMPLETE ] || [ "$SAMPLE_STATE" = INCOMPLETE ]; then
        DISPOSITION=ANALYZE_WITH_GAPS
        IR_FINAL_EXIT_CODE=10
    elif [ "$ACQUISITION_STATE" = BOUNDED ] || [ "$SAMPLE_STATE" = BOUNDED ] || [ "$HOST_ADVISORY_STATE" = PARTIAL ] || [ "$HOST_ADVISORY_STATE" = FAILED ]; then
        DISPOSITION=ANALYZE_WITH_GAPS
        IR_FINAL_EXIT_CODE=10
    else
        DISPOSITION=READY_FOR_ANALYSIS
        IR_FINAL_EXIT_CODE=0
    fi
}

ir_write_integrity_state() {
    ir_derive_package_states
    _ir_state="$IR_ROOT/00_case/evidence_integrity_state.json"
    _ir_error_count=$(ir_status_count ERROR)
    _ir_partial_count=$(ir_status_count PARTIAL)
    _ir_bounded_count=$(( $(ir_status_count BOUNDED_TIME) + $(ir_status_count BOUNDED_COUNT) + $(ir_status_count BOUNDED_BYTES) ))
    cat > "${_ir_state}.tmp.$$" <<EOF
{
  "release_id": "$IR_RELEASE_ID",
  "schema_version": "$IR_SCHEMA_VERSION",
  "policy_id": "$POLICY_ID",
  "collection_id": "$COLLECTION_ID",
  "acquisition_state": "$ACQUISITION_STATE",
  "volatile_state": "$VOLATILE_STATE",
  "sample_state": "$SAMPLE_STATE",
  "host_advisory_state": "$HOST_ADVISORY_STATE",
  "seal_state": "$SEAL_STATE",
  "transport_state": "$TRANSPORT_STATE",
  "offline_analysis_state": "$OFFLINE_ANALYSIS_STATE",
  "disposition": "$DISPOSITION",
  "expected_collector_exit_code": $IR_FINAL_EXIT_CODE,
  "action_summary": {
    "error": $_ir_error_count,
    "partial": $_ir_partial_count,
    "bounded": $_ir_bounded_count
  },
  "sample_summary": {
    "tier_a": ${IR_TIER_A_COUNT:-0},
    "required": ${IR_PRESERVATION_REQUIRED_COUNT:-0},
    "complete": ${IR_PRESERVATION_COMPLETE_COUNT:-0},
    "bounded": ${IR_PRESERVATION_BOUNDED_COUNT:-0},
    "incomplete": ${IR_PRESERVATION_INCOMPLETE_COUNT:-0},
    "unterminated": ${IR_PRESERVATION_UNTERMINATED_COUNT:-0}
  },
  "external_receipt_generated": false,
  "state_semantics": "pre-seal; trusted analyzer determines final seal and transport state"
}
EOF
    mv -- "${_ir_state}.tmp.$$" "$_ir_state" || return 1
    return 0
}

# END collector/core/status.sh

# BEGIN collector/modules/precheck.sh
ir_capture_tool_record() {
    _ir_tool=$1
    _ir_tool_path=$(command -v "$_ir_tool" 2>/dev/null) || _ir_tool_path=''
    if [ -z "$_ir_tool_path" ]; then
        printf '%s\tMISSING\tNONE\tNONE\tUNAVAILABLE\tUNAVAILABLE\n' "$_ir_tool" \
            >> "$IR_ROOT/00_case/tool_inventory.tsv"
        return 1
    fi
    _ir_tool_hex=$(ir_path_hex "$_ir_tool_path" 2>/dev/null) || _ir_tool_hex=UNAVAILABLE
    _ir_tool_identity=$(ir_file_identity "$_ir_tool_path" 2>/dev/null) || _ir_tool_identity=UNAVAILABLE
    _ir_tool_provider=UNAVAILABLE
    _ir_tool_strength=UNAVAILABLE
    if ir_identity_decode "$_ir_tool_identity"; then
        _ir_tool_provider=$IR_IDENTITY_PROVIDER
        _ir_tool_strength=$IR_IDENTITY_STRENGTH
    fi
    _ir_tool_object_id=''
    while IFS="$IR_TAB" read -r _ir_obj_id _ir_obj_provider _ir_obj_strength \
        _ir_obj_identity _ir_obj_path_hex
    do
        [ "$_ir_obj_id" = object_id ] && continue
        [ "$_ir_tool_identity" != UNAVAILABLE ] || continue
        if [ "$_ir_obj_identity" = "$_ir_tool_identity" ]; then
            _ir_tool_object_id=$_ir_obj_id
            break
        fi
    done < "$IR_ROOT/00_case/tool_objects.tsv"
    if [ -z "$_ir_tool_object_id" ]; then
        IR_TOOL_OBJECT_SEQ=$((IR_TOOL_OBJECT_SEQ + 1))
        _ir_tool_object_id=$(printf 'tool-object-%04d' "$IR_TOOL_OBJECT_SEQ")
        printf '%s\t%s\t%s\t%s\t%s\n' "$_ir_tool_object_id" "$_ir_tool_provider" \
            "$_ir_tool_strength" "$_ir_tool_identity" "$_ir_tool_hex" \
            >> "$IR_ROOT/00_case/tool_objects.tsv"
    fi
    # Host tool hashes are intentionally absent: without a trusted baseline
    # they do not support a collection decision.  Identity objects still show
    # aliases such as many BusyBox applets without repeatedly reading the same
    # executable.  Supplied toolbox/probe and evidence manifests remain hashed.
    printf '%s\tPRESENT\t%s\t%s\t%s\t%s\n' "$_ir_tool" "$_ir_tool_hex" \
        "$_ir_tool_object_id" "$_ir_tool_provider" "$_ir_tool_strength" \
        >> "$IR_ROOT/00_case/tool_inventory.tsv"
    return 0
}

ir_record_supplied_component() {
    _ir_rsc_id=$1
    _ir_rsc_path=$2
    _ir_rsc_expected=$3
    [ -n "$_ir_rsc_path" ] || return 0
    _ir_rsc_hex=$(ir_path_hex "$_ir_rsc_path" 2>/dev/null) || _ir_rsc_hex=UNAVAILABLE
    _ir_rsc_observed=$(ir_hash_file "$_ir_rsc_path" 2>/dev/null) || _ir_rsc_observed=UNAVAILABLE
    if [ "$_ir_rsc_observed" = "$_ir_rsc_expected" ]; then
        _ir_rsc_state=HASH_MATCH_HOST_VERIFIER
    else
        _ir_rsc_state=HASH_MISMATCH_OR_UNAVAILABLE
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
    fi
    printf '%s\t%s\t%s\t%s\t%s\tVERIFIED_ONLY_NOT_EXECUTED\n' \
        "$_ir_rsc_id" "$_ir_rsc_state" "$_ir_rsc_hex" "$_ir_rsc_expected" "$_ir_rsc_observed" \
        >> "$IR_ROOT/00_case/supplied_components.tsv"
}

module_precheck_identity() {
    # Evidence labelled as the collector process must name the action worker
    # explicitly.  Passing /proc/self to dd/cp would capture the helper
    # process instead of the collector shell.
    _ir_precheck_proc_root="/proc/$$"
    _ir_uid=UNKNOWN
    if command -v id >/dev/null 2>&1; then
        _ir_uid=$(id -u 2>/dev/null) || _ir_uid=UNKNOWN
        id > "$IR_ROOT/01_raw/kernel/precheck_id.raw" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw" || :
        ir_record_output 01_raw/kernel/precheck_id.raw
    fi

    ir_safe_copy_if_readable "$_ir_precheck_proc_root/status" "$IR_ROOT/01_raw/kernel/collector_self_status.raw" || :
    ir_safe_copy_if_readable "$_ir_precheck_proc_root/cgroup" "$IR_ROOT/01_raw/kernel/collector_self_cgroup.raw" || :
    ir_safe_copy_if_readable "$_ir_precheck_proc_root/mountinfo" "$IR_ROOT/01_raw/kernel/collector_mountinfo.raw" || :
    ir_safe_copy_if_readable /proc/uptime "$IR_ROOT/01_raw/kernel/proc_uptime.raw" || :
    ir_safe_copy_if_readable /proc/sys/kernel/random/boot_id "$IR_ROOT/01_raw/kernel/boot_id.raw" || :
    ir_safe_copy_if_readable /etc/os-release "$IR_ROOT/01_raw/kernel/os_release.raw" || :
    ir_safe_copy_if_readable /proc/version "$IR_ROOT/01_raw/kernel/proc_version.raw" || :
    ir_safe_copy_if_readable /proc/meminfo "$IR_ROOT/01_raw/kernel/proc_meminfo.raw" || :
    ir_safe_copy_if_readable /proc/loadavg "$IR_ROOT/01_raw/kernel/proc_loadavg.raw" || :

    _ir_collector_path=${0-UNKNOWN}
    _ir_collector_hex=$(ir_path_hex "$_ir_collector_path" 2>/dev/null) || _ir_collector_hex=UNAVAILABLE
    if [ -f "$_ir_collector_path" ]; then
        _ir_collector_hash=$(ir_hash_file "$_ir_collector_path" 2>/dev/null) || _ir_collector_hash=UNAVAILABLE
    else
        _ir_collector_hash=UNAVAILABLE
    fi
    printf 'collector_pid\tcollector_ppid\tcollector_path_hex\tcollector_sha256\n%s\t%s\t%s\t%s\n' \
        "$$" "${PPID:-UNKNOWN}" "$_ir_collector_hex" "$_ir_collector_hash" \
        > "$IR_ROOT/00_case/collector_identity.tsv"
    ir_record_output 00_case/collector_identity.tsv

    _ir_clock_now=$(ir_now_epoch)
    _ir_clock_reference=NONE
    _ir_clock_offset=UNKNOWN
    _ir_clock_trust=UNSPECIFIED
    if ir_is_uint "${REFERENCE_EPOCH:-}"; then
        _ir_clock_reference=$REFERENCE_EPOCH
        _ir_clock_offset=$((_ir_clock_now - REFERENCE_EPOCH))
        _ir_clock_abs=$_ir_clock_offset
        [ "$_ir_clock_abs" -ge 0 ] || _ir_clock_abs=$((-_ir_clock_abs))
        if [ "$_ir_clock_abs" -le 300 ]; then
            _ir_clock_trust=TRUSTED_WITHIN_300_SECONDS
        else
            _ir_clock_trust=UNTRUSTED_REFERENCE_SKEW
        fi
    fi
    printf 'clock_id\trealtime_epoch\tmonotonic_ns\ttimezone_raw_ref\treference_epoch\toffset_seconds\ttrust_state\n' > "$IR_ROOT/00_case/clock.tsv"
    if command -v date >/dev/null 2>&1; then
        date '+%Z %z' > "$IR_ROOT/01_raw/kernel/timezone.raw" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw" || :
    else
        : > "$IR_ROOT/01_raw/kernel/timezone.raw"
    fi
    printf 'precheck\t%s\t%s\t%s\t%s\t%s\t%s\n' "$_ir_clock_now" "$(ir_monotonic_ns)" \
        '01_raw/kernel/timezone.raw' "$_ir_clock_reference" "$_ir_clock_offset" "$_ir_clock_trust" \
        >> "$IR_ROOT/00_case/clock.tsv"
    ir_record_output 00_case/clock.tsv

    if [ "$_ir_uid" != 0 ]; then
        ir_set_action_status DENIED ROOT_REQUIRED
        printf 'root_required\n'
        return 13
    fi
    ir_set_action_status SUCCESS IDENTITY_AND_CLOCK_CAPTURED
    printf 'precheck_identity_complete\n'
    return 0
}

module_precheck_capabilities() {
    printf 'tool\tstate\tpath_hex\tobject_id\tidentity_provider\tidentity_strength\n' \
        > "$IR_ROOT/00_case/tool_inventory.tsv"
    printf 'object_id\tidentity_provider\tidentity_strength\tidentity_record\tcanonical_path_hex\n' \
        > "$IR_ROOT/00_case/tool_objects.tsv"
    IR_TOOL_OBJECT_SEQ=0
    _ir_present=0
    _ir_missing=0
    for _ir_tool in sh date id mkdir rm mv cp dd od tr wc du stat readlink find sort xargs tar gzip sha256sum openssl awk sed grep getconf df sync sleep ip ss journalctl systemctl crontab getfacl getcap lsattr setsid
    do
        if ir_capture_tool_record "$_ir_tool"; then
            _ir_present=$((_ir_present + 1))
        else
            _ir_missing=$((_ir_missing + 1))
        fi
    done
    ir_record_output 00_case/tool_inventory.tsv
    ir_record_output 00_case/tool_objects.tsv

    printf 'capability\tstate\tsource\n' > "$IR_ROOT/00_case/capability_matrix.tsv"
    for _ir_node in proc proc_pid proc_net proc_modules proc_mounts sysfs cgroup
    do
        case $_ir_node in
            proc) _ir_path=/proc ;;
            proc_pid) _ir_path=/proc/self/stat ;;
            proc_net) _ir_path=/proc/net/tcp ;;
            proc_modules) _ir_path=/proc/modules ;;
            proc_mounts) _ir_path=/proc/self/mountinfo ;;
            sysfs) _ir_path=/sys ;;
            cgroup) _ir_path=/proc/self/cgroup ;;
        esac
        if [ -r "$_ir_path" ]; then
            printf '%s\tAVAILABLE\tHOST_KERNEL_VIEW\n' "$_ir_node"
        else
            printf '%s\tUNAVAILABLE\tHOST_KERNEL_VIEW\n' "$_ir_node"
        fi
    done >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_identity_state=UNAVAILABLE
    if command -v ir_identity_provider_detect >/dev/null 2>&1; then
        _ir_identity_state=$(ir_identity_provider_detect 2>/dev/null) || _ir_identity_state=UNAVAILABLE
    elif command -v stat >/dev/null 2>&1 && stat -Lc '%d:%i:%s:%Y:%f' -- /proc/self/exe >/dev/null 2>&1; then
        _ir_identity_state=PRIMARY_STAT
    fi
    printf 'file_identity\t%s\tFUNCTION_PROBE\n' "$_ir_identity_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_archive_state=$(ir_probe_archive_backend 2>/dev/null) || _ir_archive_state=UNAVAILABLE
    printf 'archive_gzip\t%s\tFUNCTION_PROBE\n' "$_ir_archive_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_sha256_state=$(ir_sha256_backend_detect /proc/self/stat 10 \
        "$IR_CURRENT_ACTION_DIR/sha256_backend_probe" 2>/dev/null) || _ir_sha256_state=UNAVAILABLE
    printf 'manifest_sha256\t%s\tFUNCTION_PROBE\n' "$_ir_sha256_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_metadata_state=UNAVAILABLE
    if command -v find >/dev/null 2>&1 && find /proc/self -maxdepth 0 -printf '' >/dev/null 2>&1; then
        _ir_metadata_state=GNU_FIND_METADATA
    elif command -v ir_portable_metadata_supported >/dev/null 2>&1 && ir_portable_metadata_supported; then
        _ir_metadata_state=PORTABLE_NUL_METADATA
    elif command -v find >/dev/null 2>&1 && find /proc/self -maxdepth 0 -print0 >/dev/null 2>&1; then
        _ir_metadata_state=PATH_ONLY
    fi
    printf 'metadata_walk\t%s\tFUNCTION_PROBE\n' "$_ir_metadata_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"

    _ir_self_state=$(sed -n 's/^state[[:space:]]*//p' "$IR_ROOT/99_diagnostics/self_image.tsv" 2>/dev/null | head -n 1)
    if [ "$_ir_self_state" = PINNED ] && command -v setsid >/dev/null 2>&1; then
        _ir_isolation_state=PROCESS_GROUP
    else
        _ir_isolation_state=PROCESS_TREE_FALLBACK
    fi
    printf 'action_isolation\t%s\tSELF_IMAGE_AND_SETSID\n' "$_ir_isolation_state" \
        >> "$IR_ROOT/00_case/capability_matrix.tsv"
    ir_record_output 00_case/capability_matrix.tsv
    ir_record_supplied_component toolbox "$TOOLBOX" "$TOOLBOX_SHA256"
    ir_record_supplied_component probe "$PROBE" "$PROBE_SHA256"
    ir_record_output 00_case/supplied_components.tsv

    if [ "$_ir_sha256_state" = UNAVAILABLE ]; then
        ir_set_action_status UNSUPPORTED NO_SHA256_IMPLEMENTATION
        printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
        return 127
    fi
    if [ ! -r /proc/self/stat ] || [ ! -r /proc/net/tcp ]; then
        ir_set_action_status DENIED CORE_PROCFS_UNAVAILABLE
        printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
        return 13
    fi
    _ir_core_gap=0
    _ir_functional_fallback=0
    [ "$_ir_identity_state" != UNAVAILABLE ] || _ir_core_gap=1
    case $_ir_identity_state in *_STRONG) ;; UNAVAILABLE) ;; *) _ir_functional_fallback=1 ;; esac
    [ "$_ir_archive_state" != UNAVAILABLE ] || _ir_core_gap=1
    case $_ir_archive_state in PIPELINE_TAR_GZIP) _ir_functional_fallback=1 ;; esac
    case $_ir_metadata_state in
        GNU_FIND_METADATA) ;;
        PORTABLE_NUL_METADATA) _ir_functional_fallback=1 ;;
        *) _ir_core_gap=1 ;;
    esac
    [ "$_ir_isolation_state" = PROCESS_GROUP ] || _ir_functional_fallback=1
    if [ "$_ir_core_gap" -gt 0 ]; then
        ir_set_action_status PARTIAL CORE_CAPABILITY_FALLBACK_OR_GAP
    elif [ "$_ir_functional_fallback" -gt 0 ]; then
        ir_set_action_status SUCCESS CAPABILITY_MATRIX_RECORDED_WITH_FUNCTIONAL_FALLBACK
    else
        ir_set_action_status SUCCESS CAPABILITY_MATRIX_RECORDED
    fi
    printf 'present=%s missing=%s\n' "$_ir_present" "$_ir_missing"
    return 0
}

module_precheck_space() {
    _ir_space_file="$IR_ROOT/01_raw/kernel/output_space.raw"
    if command -v df >/dev/null 2>&1; then
        df -Pk "$IR_OUTPUT_PARENT" > "$_ir_space_file" 2>> "$IR_CURRENT_ACTION_DIR/stderr.raw"
        _ir_rc=$?
        if [ "$_ir_rc" -eq 0 ]; then
            ir_record_output 01_raw/kernel/output_space.raw
            _ir_last=''
            while IFS= read -r _ir_line; do [ -n "$_ir_line" ] && _ir_last=$_ir_line; done < "$_ir_space_file"
            set -- $_ir_last
            _ir_avail_kb=${4:-0}
            if ir_is_uint "$_ir_avail_kb"; then
                _ir_avail_bytes=$((_ir_avail_kb * 1024))
                if [ "$_ir_avail_bytes" -lt "$FINALIZE_RESERVE_BYTES" ]; then
                    ir_set_action_status DENIED FINALIZE_RESERVE_UNAVAILABLE
                    return 28
                fi
            else
                ir_set_action_status PARTIAL SPACE_PARSE_FAILED
                return 1
            fi
            ir_set_action_status SUCCESS SPACE_RECORDED
            return 0
        fi
    fi
    ir_set_action_status UNSUPPORTED DF_UNAVAILABLE_OR_FAILED
    return 127
}

# END collector/modules/precheck.sh

# BEGIN collector/modules/network.sh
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

# END collector/modules/network.sh

# BEGIN collector/modules/volatile.sh
ir_process_id() {
    printf '%s_%s_%s\n' "$IR_BOOT_ID_SAFE" "$1" "$2"
}

ir_target_is_temp() {
    case $1 in
        /tmp/*|/var/tmp/*|/dev/shm/*|/run/user/*) return 0 ;;
        *) return 1 ;;
    esac
}

ir_target_is_deleted() {
    case $1 in
        *' (deleted)') return 0 ;;
        *) return 1 ;;
    esac
}

ir_target_is_memfd() {
    case $1 in
        *memfd:*|*/memfd:*) return 0 ;;
        *) return 1 ;;
    esac
}

ir_maps_structural_flags() {
    _ir_msf_file=$1
    IR_MAP_DELETED_EXEC=0
    IR_MAP_MEMFD_EXEC=0
    IR_MAP_RWX_ANON=0
    [ -r "$_ir_msf_file" ] || return 1
    while IFS=' ' read -r _ir_msf_addr _ir_msf_perms _ir_msf_offset _ir_msf_dev _ir_msf_inode _ir_msf_label
    do
        case $_ir_msf_perms in *x*) ;; *) continue ;; esac
        case $_ir_msf_label in
            *memfd:*) IR_MAP_MEMFD_EXEC=1 ;;
            *' (deleted)'*) IR_MAP_DELETED_EXEC=1 ;;
        esac
        case $_ir_msf_perms in
            rwx*|*rwx*)
                case $_ir_msf_label in
                    ''|'[heap]'|'[stack]'|'[anon:'*) IR_MAP_RWX_ANON=1 ;;
                esac
                ;;
        esac
    done < "$_ir_msf_file"
    return 0
}

ir_ioc_match_raw_files() {
    [ "${IR_IOC_COUNT:-0}" -gt 0 ] || return 1
    command -v grep >/dev/null 2>&1 || return 1
    grep -aFf "$IR_ROOT/04_operator_context/iocs.txt" "$@" >/dev/null 2>&1
}

ir_capture_proc_links() {
    _ir_cpl_pid=$1
    _ir_cpl_dir=$2
    for _ir_link in exe cwd root ns_mnt ns_pid ns_net ns_user ns_uts ns_ipc ns_cgroup ns_time
    do
        case $_ir_link in
            ns_*) _ir_src="/proc/$_ir_cpl_pid/ns/${_ir_link#ns_}" ;;
            *) _ir_src="/proc/$_ir_cpl_pid/$_ir_link" ;;
        esac
        _ir_dst="$_ir_cpl_dir/link_${_ir_link}.raw"
        if ir_readlink_raw "$_ir_src" "$_ir_dst"; then
            ir_record_output "${_ir_dst#"$IR_ROOT"/}"
        fi
    done
}

ir_capture_socket_fds_global() {
    _ir_sfg_pid=$1
    _ir_sfg_process_id=$2
    _ir_sfg_count=0
    [ -d "/proc/$_ir_sfg_pid/fd" ] || return 0
    for _ir_fd_path in /proc/"$_ir_sfg_pid"/fd/[0-9]*
    do
        [ -L "$_ir_fd_path" ] || continue
        _ir_sfg_count=$((_ir_sfg_count + 1))
        if [ "$_ir_sfg_count" -gt "$MAX_GLOBAL_FD_SCAN_PER_PROCESS" ]; then
            IR_GLOBAL_FD_BOUNDED=1
            break
        fi
        _ir_fd=${_ir_fd_path##*/}
        _ir_sfg_target=$(readlink -- "$_ir_fd_path" 2>/dev/null) || continue
        case $_ir_sfg_target in
            'socket:['*']')
                _ir_sfg_inode=${_ir_sfg_target#socket:[}
                _ir_sfg_inode=${_ir_sfg_inode%]}
                if ir_is_uint "$_ir_sfg_inode"; then
                    printf '%s\t%s\t%s\t%s\t%s\tSAME_PROCESS_PASS\n' \
                        "$IR_SNAPSHOT_ID" "$_ir_sfg_process_id" "$_ir_sfg_pid" "$_ir_fd" "$_ir_sfg_inode" \
                        >> "$IR_ROOT/01_raw/volatile/socket_fd_observations.tsv"
                fi
                ;;
        esac
    done
}

ir_capture_netns_once() {
    _ir_cno_pid=$1
    _ir_cno_process_id=$2
    _ir_cno_link_file=$3
    [ -r "$_ir_cno_link_file" ] || return 0
    _ir_cno_target=''
    IFS= read -r _ir_cno_target < "$_ir_cno_link_file" || return 0
    case $_ir_cno_target in
        'net:['*']')
            _ir_cno_inode=${_ir_cno_target#net:[}
            _ir_cno_inode=${_ir_cno_inode%]}
            ;;
        *) return 0 ;;
    esac
    ir_is_uint "$_ir_cno_inode" || return 0
    case "$IR_NETNS_SEEN" in *"|$_ir_cno_inode|"*) return 0 ;; esac
    IR_NETNS_SEEN="${IR_NETNS_SEEN}${_ir_cno_inode}|"
    IR_NETNS_COUNT=$((IR_NETNS_COUNT + 1))
    if [ "$IR_NETNS_COUNT" -gt "$MAX_NETNS_COUNT" ]; then
        IR_NETNS_BOUNDED=1
        return 1
    fi
    _ir_cno_rel="01_raw/network/netns/${_ir_cno_inode}"
    _ir_cno_dir="$IR_ROOT/$_ir_cno_rel"
    mkdir -p -- "$_ir_cno_dir" || return 1
    _ir_cno_files=0
    for _ir_cno_name in tcp tcp6 udp udp6 raw raw6 unix route ipv6_route arp dev netlink sockstat sockstat6 protocols
    do
        if ir_safe_copy_if_readable "/proc/$_ir_cno_pid/net/$_ir_cno_name" "$_ir_cno_dir/${_ir_cno_name}.raw"; then
            _ir_cno_files=$((_ir_cno_files + 1))
        fi
    done
    if [ "$_ir_cno_files" -gt 0 ]; then
        _ir_cno_state=SUCCESS
    else
        _ir_cno_state=DENIED
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_SNAPSHOT_ID" "$_ir_cno_inode" "$_ir_cno_process_id" "$_ir_cno_pid" "$_ir_cno_state" "$_ir_cno_rel" \
        >> "$IR_ROOT/01_raw/network/netns_observations.tsv"
    return 0
}

ir_append_candidate() {
    _ir_ac_process_id=$1
    _ir_ac_pid=$2
    _ir_ac_start=$3
    _ir_ac_tier=$4
    _ir_ac_deleted=$5
    _ir_ac_temp=$6
    _ir_ac_memfd=$7
    _ir_ac_map_deleted=$8
    _ir_ac_map_memfd=$9
    shift 9
    _ir_ac_map_rwx=$1
    _ir_ac_ioc=$2

    IR_CANDIDATE_DISCOVERED_COUNT=$((IR_CANDIDATE_DISCOVERED_COUNT + 1))
    _ir_candidate_id="cand_${IR_CANDIDATE_DISCOVERED_COUNT}"
    case $_ir_ac_tier in A) _ir_priority=10 ;; B) _ir_priority=20 ;; *) _ir_priority=90 ;; esac
    [ "$_ir_ac_ioc" -eq 0 ] || _ir_priority=15
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_priority" \
        "$_ir_candidate_id" "$_ir_ac_process_id" "$_ir_ac_pid" "$_ir_ac_start" "$_ir_ac_tier" \
        "$_ir_ac_deleted" "$_ir_ac_temp" "$_ir_ac_memfd" "$_ir_ac_map_deleted" \
        "$_ir_ac_map_memfd" "$_ir_ac_map_rwx" "$_ir_ac_ioc" \
        >> "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv"
    [ "$_ir_ac_tier" = A ] && IR_TIER_A_COUNT=$((IR_TIER_A_COUNT + 1))
    return 0
}

ir_select_candidates() {
    _ir_sc_sorted="$IR_ROOT/02_host_advisory/candidate_discoveries.sorted.tsv"
    printf 'candidate_id\tprocess_id\tpid\tstart_ticks\ttier\tmain_deleted\tmain_temp\tmain_memfd\tmap_deleted_exec\tmap_memfd_exec\tmap_rwx_anon\tioc_match\n' \
        > "$IR_ROOT/02_host_advisory/candidates.tsv"
    printf 'candidate_id\tpriority\tselection_state\treason\n' \
        > "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
    command -v sort >/dev/null 2>&1 || {
        IR_CANDIDATE_BOUNDED=1
        ir_register_gap PROCESS candidate_set SORT_UNAVAILABLE UNSUPPORTED 02_host_advisory/candidate_discoveries.tsv
        return 127
    }
    sort -t "$IR_TAB" -k1,1n -k4,4n "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv" > "$_ir_sc_sorted" || return 1
    while IFS="$IR_TAB" read -r _ir_pri _ir_id _ir_process _ir_pid _ir_start _ir_tier _ir_deleted _ir_temp _ir_memfd _ir_map_deleted _ir_map_memfd _ir_map_rwx _ir_ioc
    do
        [ -n "$_ir_id" ] || continue
        if [ "$_ir_tier" = C ]; then
            printf '%s\t%s\tOBSERVE_ONLY\tSINGLE_ANON_RWX\n' "$_ir_id" "$_ir_pri" \
                >> "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
            continue
        fi
        if [ "$IR_CANDIDATE_COUNT" -ge "$MAX_PRIORITY_PROCESS_COUNT" ]; then
            IR_CANDIDATE_BOUNDED=1
            printf '%s\t%s\tBOUNDED_NOT_SELECTED\tPRIORITY_PROCESS_LIMIT\n' "$_ir_id" "$_ir_pri" \
                >> "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
            ir_register_gap PROCESS "$_ir_id" PRIORITY_PROCESS_LIMIT BOUNDED_COUNT 02_host_advisory/candidate_discoveries.tsv
            continue
        fi
        IR_CANDIDATE_COUNT=$((IR_CANDIDATE_COUNT + 1))
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_id" "$_ir_process" "$_ir_pid" "$_ir_start" "$_ir_tier" "$_ir_deleted" "$_ir_temp" \
            "$_ir_memfd" "$_ir_map_deleted" "$_ir_map_memfd" "$_ir_map_rwx" "$_ir_ioc" \
            >> "$IR_ROOT/02_host_advisory/candidates.tsv"
        printf '%s\t%s\tSELECTED\tSTRUCTURAL_PRIORITY\n' "$_ir_id" "$_ir_pri" \
            >> "$IR_ROOT/02_host_advisory/candidate_selection.tsv"
    done < "$_ir_sc_sorted"
    rm -f -- "$_ir_sc_sorted" 2>/dev/null || :
    return 0
}

# The per-process tree is intentionally captured as ordinary files first.  That
# makes every observation independently inspectable while the process is live
# and ensures a failed optimization can never cost evidence.  Once the snapshot
# is complete, the full tree may be sealed into one uncompressed tar to reduce
# inode/directory-entry pressure in the outer evidence package.  Only the three
# loose files used by cross-artifact contracts remain in-package; every other
# original is atomically relocated to an external recovery tree, never deleted.
ir_process_raw_compaction_state_write() {
    _ir_prcs_state=$1
    _ir_prcs_bundle=$2
    _ir_prcs_source=$3
    _ir_prcs_members=$4
    _ir_prcs_retained=$5
    _ir_prcs_removed=$6
    _ir_prcs_remove_failures=$7
    _ir_prcs_bytes=$8
    _ir_prcs_detail=$9
    _ir_prcs_diag=${10}
    _ir_prcs_recovery_hex=${11}
    _ir_prcs_path="$IR_ROOT/01_raw/volatile/process_raw_compaction.tsv"
    {
        printf 'snapshot_id\toptimization_state\tbundle_format\tbundle_ref\tsource_loose_file_count\tbundle_member_file_count\tretained_loose_file_count\trelocated_loose_file_count\trelocation_failure_count\tbundle_bytes\tdetail\tdiagnostic_ref\trecovery_path_hex\n'
        printf '%s\t%s\tTAR_UNCOMPRESSED\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$IR_SNAPSHOT_ID" "$_ir_prcs_state" "$_ir_prcs_bundle" "$_ir_prcs_source" \
            "$_ir_prcs_members" "$_ir_prcs_retained" "$_ir_prcs_removed" \
            "$_ir_prcs_remove_failures" "$_ir_prcs_bytes" \
            "$_ir_prcs_detail" "$_ir_prcs_diag" "$_ir_prcs_recovery_hex"
    } > "$_ir_prcs_path"
}

ir_process_raw_count_loose_files() {
    _ir_prcr_tree=$1
    _ir_prcr_count=0
    for _ir_prcr_dir in "$_ir_prcr_tree"/*
    do
        [ -d "$_ir_prcr_dir" ] || continue
        _ir_prcr_base=${_ir_prcr_dir##*/}
        case $_ir_prcr_base in ''|*[!0-9_]*) continue ;; esac
        for _ir_prcr_path in "$_ir_prcr_dir"/*
        do
            [ -f "$_ir_prcr_path" ] && _ir_prcr_count=$((_ir_prcr_count + 1))
        done
    done
    printf '%s\n' "$_ir_prcr_count"
}

ir_process_raw_count_bundle_file_members() {
    _ir_prcbm_list=$1
    _ir_prcbm_count=0
    [ -r "$_ir_prcbm_list" ] || return 1
    while IFS= read -r _ir_prcbm_member || [ -n "$_ir_prcbm_member" ]
    do
        case $_ir_prcbm_member in
            ./processes/*/*|processes/*/*)
                case $_ir_prcbm_member in */) : ;; *) _ir_prcbm_count=$((_ir_prcbm_count + 1)) ;; esac
                ;;
        esac
    done < "$_ir_prcbm_list"
    printf '%s\n' "$_ir_prcbm_count"
}

ir_process_raw_tree_disk_bytes() {
    _ir_prtd_tree=$1
    command -v du >/dev/null 2>&1 || return 1
    _ir_prtd_value=$(du -sk -- "$_ir_prtd_tree" 2>/dev/null) || \
        _ir_prtd_value=$(du -sk "$_ir_prtd_tree" 2>/dev/null) || return 1
    set -- $_ir_prtd_value
    ir_is_uint "${1-}" || return 1
    printf '%s\n' $((${1} * 1024))
}

ir_process_raw_relocate_redundant_loose_files() {
    _ir_prr_tree=$1
    _ir_prr_survivors=$2
    IR_PROCESS_RAW_REMOVED_COUNT=0
    IR_PROCESS_RAW_REMOVE_FAILURES=0
    _ir_prr_recovery=$3
    : > "$_ir_prr_survivors" || return 1
    mkdir -p -- "$_ir_prr_recovery" || return 1
    for _ir_prr_dir in "$_ir_prr_tree"/*
    do
        [ -d "$_ir_prr_dir" ] || continue
        _ir_prr_base=${_ir_prr_dir##*/}
        case $_ir_prr_base in ''|*[!0-9_]*) continue ;; esac
        _ir_prr_recovery_dir="$_ir_prr_recovery/$_ir_prr_base"
        mkdir -p -- "$_ir_prr_recovery_dir" || return 1
        for _ir_prr_path in "$_ir_prr_dir"/*
        do
            [ -f "$_ir_prr_path" ] || continue
            _ir_prr_name=${_ir_prr_path##*/}
            case $_ir_prr_name in status.raw|cmdline.raw|link_exe.raw) continue ;; esac
            _ir_prr_destination="$_ir_prr_recovery_dir/$_ir_prr_name"
            if [ ! -e "$_ir_prr_destination" ] && \
               mv -- "$_ir_prr_path" "$_ir_prr_destination" 2>/dev/null && \
               [ ! -e "$_ir_prr_path" ] && [ -f "$_ir_prr_destination" ]; then
                IR_PROCESS_RAW_REMOVED_COUNT=$((IR_PROCESS_RAW_REMOVED_COUNT + 1))
            else
                IR_PROCESS_RAW_REMOVE_FAILURES=$((IR_PROCESS_RAW_REMOVE_FAILURES + 1))
                printf '%s\n' "${_ir_prr_path#"$IR_ROOT"/}" >> "$_ir_prr_survivors" || return 1
            fi
        done
    done
}

ir_process_raw_reconcile_artifact_refs() {
    _ir_prar_refs="$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
    _ir_prar_tmp="${_ir_prar_refs}.tmp.$$"
    : > "$_ir_prar_tmp" || return 1
    if [ -r "$_ir_prar_refs" ]; then
        while IFS= read -r _ir_prar_ref || [ -n "$_ir_prar_ref" ]
        do
            [ -n "$_ir_prar_ref" ] || continue
            case $_ir_prar_ref in
                01_raw/volatile/processes/*)
                    _ir_prar_name=${_ir_prar_ref##*/}
                    case $_ir_prar_name in
                        status.raw|cmdline.raw|link_exe.raw) : ;;
                        *) continue ;;
                    esac
                    [ -f "$IR_ROOT/$_ir_prar_ref" ] || continue
                    ;;
            esac
            printf '%s\n' "$_ir_prar_ref" >> "$_ir_prar_tmp" || {
                rm -f -- "$_ir_prar_tmp" 2>/dev/null || :
                return 1
            }
        done < "$_ir_prar_refs"
    fi
    mv -- "$_ir_prar_tmp" "$_ir_prar_refs" || {
        rm -f -- "$_ir_prar_tmp" 2>/dev/null || :
        return 1
    }
    IR_ACTION_OUTPUT_COUNT=0
    while IFS= read -r _ir_prar_ref || [ -n "$_ir_prar_ref" ]
    do
        [ -n "$_ir_prar_ref" ] && IR_ACTION_OUTPUT_COUNT=$((IR_ACTION_OUTPUT_COUNT + 1))
    done < "$_ir_prar_refs"
    return 0
}

ir_compact_process_raw_tree() {
    _ir_prc_tree="$IR_ROOT/01_raw/volatile/processes"
    _ir_prc_parent="$IR_ROOT/01_raw/volatile"
    _ir_prc_bundle_rel=01_raw/volatile/process_raw_full.tar
    _ir_prc_bundle="$IR_ROOT/$_ir_prc_bundle_rel"
    _ir_prc_tmp="${_ir_prc_bundle}.tmp.$$"
    _ir_prc_create_err="$IR_CURRENT_ACTION_DIR/process_raw_bundle_create.stderr.raw"
    _ir_prc_verify_out="$IR_CURRENT_ACTION_DIR/process_raw_bundle_verify.members.raw"
    _ir_prc_verify_err="$IR_CURRENT_ACTION_DIR/process_raw_bundle_verify.stderr.raw"
    _ir_prc_compare_out="$IR_CURRENT_ACTION_DIR/process_raw_bundle_compare.stdout.raw"
    _ir_prc_compare_err="$IR_CURRENT_ACTION_DIR/process_raw_bundle_compare.stderr.raw"
    _ir_prc_survivors="$IR_CURRENT_ACTION_DIR/process_raw_cleanup_survivors.refs.raw"
    _ir_prc_recovery_root=${IR_PROCESS_RAW_RECOVERY_ROOT:-${IR_ROOT}.process_raw_recovery}
    _ir_prc_recovery_tree="$_ir_prc_recovery_root/01_raw/volatile/processes"
    _ir_prc_state=FAILED
    _ir_prc_detail=NOT_ATTEMPTED
    _ir_prc_diag=NONE
    _ir_prc_bundle_ref=NONE
    _ir_prc_bundle_bytes=0
    _ir_prc_temp_bytes=0
    _ir_prc_removed=0
    _ir_prc_remove_failures=0
    _ir_prc_retained=UNKNOWN
    _ir_prc_source=UNKNOWN
    _ir_prc_members=UNKNOWN
    _ir_prc_recovery_hex=NONE
    rm -f -- "$_ir_prc_tmp" "$_ir_prc_create_err" "$_ir_prc_verify_out" \
        "$_ir_prc_verify_err" "$_ir_prc_compare_out" "$_ir_prc_compare_err" \
        "$_ir_prc_survivors" 2>/dev/null || :

    while :
    do
        if [ ! -d "$_ir_prc_tree" ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=PROCESS_RAW_TREE_UNAVAILABLE
            break
        fi
        if ! command -v tar >/dev/null 2>&1; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=TAR_UNAVAILABLE
            break
        fi
        if [ "${NO_ARCHIVE:-0}" -eq 1 ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=DIRECTORY_ONLY_MODE_PRESERVES_LOOSE_FILES
            break
        fi
        if [ -e "$_ir_prc_recovery_root" ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=RECOVERY_PATH_ALREADY_EXISTS
            break
        fi
        _ir_prc_source=$(ir_process_raw_count_loose_files "$_ir_prc_tree" 2>/dev/null) || _ir_prc_source=UNKNOWN
        if ! ir_is_uint "$_ir_prc_source"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=SOURCE_FILE_COUNT_FAILED
            break
        fi
        if [ "$_ir_prc_source" -eq 0 ]; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=NO_PROCESS_RAW_FILES
            break
        fi
        _ir_prc_tree_bytes=$(ir_process_raw_tree_disk_bytes "$_ir_prc_tree" 2>/dev/null) || _ir_prc_tree_bytes=UNKNOWN
        if ! ir_is_uint "$_ir_prc_tree_bytes" || \
           { [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
             ! ir_remaining_evidence_budget >/dev/null 2>&1; }; then
            _ir_prc_state=SKIPPED
            _ir_prc_detail=TEMP_BUNDLE_BUDGET_UNMEASURABLE
            break
        fi
        # The tar limit is derived from the already captured tree rather than
        # reusing the whole-package budget. Allocated source bytes plus one KiB
        # per member safely covers tar headers/alignment; the final +1 avoids
        # treating an exact successful bound as truncation.
        _ir_prc_limit=$((_ir_prc_tree_bytes + (_ir_prc_source * 1024) + 1048576 + 1))
        if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
           [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
            _ir_prc_state=BOUNDED_BYTES
            _ir_prc_detail=TEMP_BUNDLE_WOULD_EXCEED_RAW_BUDGET
            break
        fi
        if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ]; then
            [ "$_ir_prc_limit" -le "$IR_EVIDENCE_REMAINING_BYTES" ] || \
                _ir_prc_limit=$IR_EVIDENCE_REMAINING_BYTES
        fi
        _ir_prc_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_prc_remaining=0
        if [ "$_ir_prc_remaining" -le 6 ]; then
            _ir_prc_state=BOUNDED_TIME
            _ir_prc_detail=INSUFFICIENT_ACTION_TIME
            break
        fi
        _ir_prc_timeout=$((_ir_prc_remaining - 5))
        if ir_run_bounded_command "$_ir_prc_timeout" "$_ir_prc_limit" \
            "$_ir_prc_tmp" "$_ir_prc_create_err" \
            tar -cf - -C "$_ir_prc_parent" ./processes; then
            _ir_prc_create_rc=0
        else
            _ir_prc_create_rc=$?
        fi
        case $_ir_prc_create_rc in
            0) : ;;
            124) _ir_prc_state=BOUNDED_TIME; _ir_prc_detail=TAR_CREATE_TIMEOUT; break ;;
            125) _ir_prc_state=BOUNDED_BYTES; _ir_prc_detail=TAR_CREATE_OUTPUT_LIMIT; break ;;
            *) _ir_prc_state=FAILED; _ir_prc_detail=TAR_CREATE_FAILED; break ;;
        esac
        if [ ! -s "$_ir_prc_tmp" ]; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TAR_CREATE_EMPTY
            break
        fi
        _ir_prc_temp_bytes=$(ir_file_bytes "$_ir_prc_tmp" 2>/dev/null) || _ir_prc_temp_bytes=UNKNOWN
        if ! ir_is_uint "$_ir_prc_temp_bytes"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TEMP_BUNDLE_SIZE_UNMEASURABLE
            break
        fi
        if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
           ! ir_evidence_budget_postwrite_check; then
            _ir_prc_state=BOUNDED_BYTES
            _ir_prc_detail=TEMP_BUNDLE_${IR_EVIDENCE_POSTWRITE_STATE:-BUDGET_VIOLATION}
            break
        fi
        _ir_prc_verify_limit=$((_ir_prc_source * 512 + 1048576 + 1))
        _ir_prc_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_prc_remaining=0
        if [ "$_ir_prc_remaining" -le 4 ]; then
            _ir_prc_state=BOUNDED_TIME
            _ir_prc_detail=VERIFY_TIME_UNAVAILABLE
            break
        fi
        _ir_prc_timeout=$((_ir_prc_remaining - 3))
        if ir_run_bounded_command "$_ir_prc_timeout" "$_ir_prc_verify_limit" \
            "$_ir_prc_verify_out" "$_ir_prc_verify_err" tar -tf "$_ir_prc_tmp"; then
            _ir_prc_verify_rc=0
        else
            _ir_prc_verify_rc=$?
        fi
        case $_ir_prc_verify_rc in
            0) : ;;
            124) _ir_prc_state=BOUNDED_TIME; _ir_prc_detail=TAR_VERIFY_TIMEOUT; break ;;
            125) _ir_prc_state=BOUNDED_BYTES; _ir_prc_detail=TAR_VERIFY_OUTPUT_LIMIT; break ;;
            *) _ir_prc_state=FAILED; _ir_prc_detail=TAR_VERIFY_FAILED; break ;;
        esac
        _ir_prc_members=$(ir_process_raw_count_bundle_file_members "$_ir_prc_verify_out" 2>/dev/null) || _ir_prc_members=UNKNOWN
        if ! ir_is_uint "$_ir_prc_members"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TAR_MEMBER_COUNT_FAILED
            break
        fi
        if [ "$_ir_prc_members" -ne "$_ir_prc_source" ]; then
            _ir_prc_state=FAILED
            _ir_prc_detail=TAR_MEMBER_COUNT_MISMATCH
            break
        fi
        # Listing the archive is not enough to justify deleting originals.
        # A functional tar compare must confirm metadata and payload equality.
        # Implementations without compare support simply keep all loose files.
        _ir_prc_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_prc_remaining=0
        if [ "$_ir_prc_remaining" -le 2 ]; then
            _ir_prc_state=BOUNDED_TIME
            _ir_prc_detail=CONTENT_COMPARE_TIME_UNAVAILABLE
            break
        fi
        _ir_prc_timeout=$((_ir_prc_remaining - 1))
        if ir_run_bounded_command "$_ir_prc_timeout" "$_ir_prc_verify_limit" \
            "$_ir_prc_compare_out" "$_ir_prc_compare_err" \
            tar -df "$_ir_prc_tmp" -C "$_ir_prc_parent" ./processes; then
            _ir_prc_compare_rc=0
        else
            _ir_prc_compare_rc=$?
        fi
        case $_ir_prc_compare_rc in
            0) : ;;
            124) _ir_prc_state=BOUNDED_TIME; _ir_prc_detail=TAR_CONTENT_COMPARE_TIMEOUT; break ;;
            125) _ir_prc_state=BOUNDED_BYTES; _ir_prc_detail=TAR_CONTENT_COMPARE_OUTPUT_LIMIT; break ;;
            *) _ir_prc_state=SKIPPED; _ir_prc_detail=TAR_CONTENT_COMPARE_FAILED_OR_UNSUPPORTED; break ;;
        esac
        if ! mv -- "$_ir_prc_tmp" "$_ir_prc_bundle"; then
            _ir_prc_state=FAILED
            _ir_prc_detail=BUNDLE_PUBLISH_FAILED
            break
        fi
        _ir_prc_bundle_ref=$_ir_prc_bundle_rel
        _ir_prc_bundle_bytes=$_ir_prc_temp_bytes
        ir_record_output "$_ir_prc_bundle_rel"
        if ! ir_process_raw_reconcile_artifact_refs; then
            _ir_prc_state=PARTIAL
            _ir_prc_detail=ARTIFACT_REF_RECONCILIATION_FAILED
            break
        fi
        _ir_prc_recovery_hex=$(ir_path_hex "$_ir_prc_recovery_root" 2>/dev/null) || _ir_prc_recovery_hex=UNAVAILABLE
        if ! ir_process_raw_relocate_redundant_loose_files \
            "$_ir_prc_tree" "$_ir_prc_survivors" "$_ir_prc_recovery_tree"; then
            _ir_prc_state=PARTIAL
            _ir_prc_detail=LOOSE_RELOCATION_LEDGER_FAILED
            break
        fi
        _ir_prc_removed=$IR_PROCESS_RAW_REMOVED_COUNT
        _ir_prc_remove_failures=$IR_PROCESS_RAW_REMOVE_FAILURES
        if [ -s "$_ir_prc_survivors" ]; then
            while IFS= read -r _ir_prc_survivor || [ -n "$_ir_prc_survivor" ]
            do
                [ -n "$_ir_prc_survivor" ] && ir_record_output "$_ir_prc_survivor"
            done < "$_ir_prc_survivors"
            ir_record_output "${_ir_prc_survivors#"$IR_ROOT"/}"
        else
            rm -f -- "$_ir_prc_survivors" 2>/dev/null || :
        fi
        _ir_prc_retained=$(ir_process_raw_count_loose_files "$_ir_prc_tree" 2>/dev/null) || _ir_prc_retained=UNKNOWN
        if ! ir_is_uint "$_ir_prc_retained" || \
           [ $((_ir_prc_removed + _ir_prc_retained)) -ne "$_ir_prc_source" ]; then
            _ir_prc_state=PARTIAL
            _ir_prc_detail=LOOSE_FILE_ACCOUNTING_MISMATCH
        elif [ "$_ir_prc_remove_failures" -eq 0 ]; then
            _ir_prc_state=COMPLETE
            _ir_prc_detail=BUNDLE_VALIDATED_EXTERNAL_RECOVERY_RETAINED
        else
            _ir_prc_state=PARTIAL
            _ir_prc_detail=LOOSE_RELOCATION_PARTIAL
        fi
        break
    done

    rm -f -- "$_ir_prc_tmp" "$_ir_prc_verify_out" 2>/dev/null || :
    if [ -s "$_ir_prc_create_err" ]; then
        _ir_prc_diag=${_ir_prc_create_err#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_diag"
    else
        rm -f -- "$_ir_prc_create_err" 2>/dev/null || :
    fi
    if [ -s "$_ir_prc_verify_err" ]; then
        _ir_prc_verify_diag=${_ir_prc_verify_err#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_verify_diag"
        if [ "$_ir_prc_diag" = NONE ]; then
            _ir_prc_diag=$_ir_prc_verify_diag
        else
            _ir_prc_diag=MULTIPLE_DIAGNOSTICS_IN_ACTION_DIR
        fi
    else
        rm -f -- "$_ir_prc_verify_err" 2>/dev/null || :
    fi
    if [ -s "$_ir_prc_compare_out" ]; then
        _ir_prc_compare_out_diag=${_ir_prc_compare_out#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_compare_out_diag"
        [ "$_ir_prc_diag" = NONE ] && _ir_prc_diag=$_ir_prc_compare_out_diag || _ir_prc_diag=MULTIPLE_DIAGNOSTICS_IN_ACTION_DIR
    else
        rm -f -- "$_ir_prc_compare_out" 2>/dev/null || :
    fi
    if [ -s "$_ir_prc_compare_err" ]; then
        _ir_prc_compare_err_diag=${_ir_prc_compare_err#"$IR_ROOT"/}
        ir_record_output "$_ir_prc_compare_err_diag"
        [ "$_ir_prc_diag" = NONE ] && _ir_prc_diag=$_ir_prc_compare_err_diag || _ir_prc_diag=MULTIPLE_DIAGNOSTICS_IN_ACTION_DIR
    else
        rm -f -- "$_ir_prc_compare_err" 2>/dev/null || :
    fi
    ir_process_raw_compaction_state_write \
        "$_ir_prc_state" "$_ir_prc_bundle_ref" "$_ir_prc_source" "$_ir_prc_members" \
        "$_ir_prc_retained" "$_ir_prc_removed" "$_ir_prc_remove_failures" \
        "$_ir_prc_bundle_bytes" "$_ir_prc_detail" "$_ir_prc_diag" "$_ir_prc_recovery_hex"
    ir_record_output 01_raw/volatile/process_raw_compaction.tsv
    return 0
}

module_core_proc_snapshot() {
    IR_SNAPSHOT_ID="snap_$(ir_now_epoch)_$(ir_monotonic_ns)"
    IR_PROCESS_COUNT=0
    IR_STABLE_PROCESS_COUNT=0
    IR_MAIN_EXE_OBSERVATION_COUNT=0
    IR_CANDIDATE_COUNT=0
    IR_CANDIDATE_DISCOVERED_COUNT=0
    IR_CANDIDATE_BOUNDED=0
    IR_GLOBAL_FD_BOUNDED=0
    IR_NETNS_COUNT=0
    IR_NETNS_BOUNDED=0
    IR_NETNS_SEEN='|'

    printf 'snapshot_id\tboot_id\tpid\tstart_ticks_pre\tstart_ticks_post\tidentity_state\traw_dir_ref\n' \
        > "$IR_ROOT/01_raw/volatile/process_observations.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tfd\tsocket_inode\ttemporal_quality\n' \
        > "$IR_ROOT/01_raw/volatile/socket_fd_observations.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tlocator_kind\tdev\tinode\tsize\tmtime_epoch\tmode_hex\tdeleted\ttemp_path\tmemfd\tidentity_state\ttarget_raw_ref\ttarget_path_hex\n' \
        > "$IR_ROOT/01_raw/volatile/main_executable_observations.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tprovider\tstrength\tobservation_state\ttarget_raw_ref\n' \
        > "$IR_ROOT/01_raw/volatile/main_executable_identity_providers.tsv"
    printf 'snapshot_id\tprocess_id\tpid\tstart_ticks\tidentity_state\tevaluation_state\treason\traw_ref\n' \
        > "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
    : > "$IR_ROOT/02_host_advisory/candidate_discoveries.tsv"
    printf 'snapshot_id\tnetns_inode\trepresentative_process_id\trepresentative_pid\tstate\traw_dir_ref\n' \
        > "$IR_ROOT/01_raw/network/netns_observations.tsv"

    for _ir_proc_dir in /proc/[0-9]*
    do
        if ir_action_time_exceeded || ir_global_time_exceeded; then
            ir_set_action_status BOUNDED_TIME PROC_SNAPSHOT_DEADLINE
            break
        fi
        [ -d "$_ir_proc_dir" ] || continue
        _ir_pid=${_ir_proc_dir##*/}
        ir_is_uint "$_ir_pid" || continue
        IR_PROCESS_COUNT=$((IR_PROCESS_COUNT + 1))
        if [ "$IR_PROCESS_COUNT" -gt "$MAX_PROCESS_COUNT" ]; then
            ir_set_action_status BOUNDED_COUNT PROCESS_COUNT_LIMIT
            break
        fi

        _ir_start_pre=$(ir_proc_start_ticks "$_ir_pid" 2>/dev/null) || continue
        _ir_process_id=$(ir_process_id "$_ir_pid" "$_ir_start_pre")
        _ir_raw_rel="01_raw/volatile/processes/${_ir_pid}_${_ir_start_pre}"
        _ir_raw_dir="$IR_ROOT/$_ir_raw_rel"
        mkdir -p -- "$_ir_raw_dir" || {
            IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
            continue
        }

        for _ir_proc_file in stat status cmdline cgroup loginuid sessionid comm schedstat io limits
        do
            ir_safe_copy_if_readable "/proc/$_ir_pid/$_ir_proc_file" "$_ir_raw_dir/${_ir_proc_file}.raw" || :
        done
        ir_capture_proc_links "$_ir_pid" "$_ir_raw_dir"
        ir_capture_netns_once "$_ir_pid" "$_ir_process_id" "$_ir_raw_dir/link_ns_net.raw" || :

        _ir_target=''
        [ -r "$_ir_raw_dir/link_exe.raw" ] && IFS= read -r _ir_target < "$_ir_raw_dir/link_exe.raw" || :
        _ir_target_hex=$(ir_file_hex "$_ir_raw_dir/link_exe.raw" 2>/dev/null) || _ir_target_hex=UNAVAILABLE
        _ir_deleted=0
        _ir_temp=0
        _ir_memfd=0
        ir_target_is_deleted "$_ir_target" && _ir_deleted=1
        ir_target_is_temp "$_ir_target" && _ir_temp=1
        ir_target_is_memfd "$_ir_target" && _ir_memfd=1

        _ir_exe_dev=UNKNOWN
        _ir_exe_inode=UNKNOWN
        _ir_exe_size=UNKNOWN
        _ir_exe_mtime=UNKNOWN
        _ir_exe_mode=UNKNOWN
        _ir_exe_provider=NONE
        _ir_exe_strength=UNKNOWN
        _ir_exe_observation_state=UNAVAILABLE
        _ir_exe_identity=$(ir_file_identity "/proc/$_ir_pid/exe" 2>/dev/null) || _ir_exe_identity=''
        if [ -n "$_ir_exe_identity" ] && ir_identity_decode "$_ir_exe_identity"; then
            _ir_exe_dev=$(ir_nonempty_or "$IR_IDENTITY_DEV" UNKNOWN)
            _ir_exe_inode=$(ir_nonempty_or "$IR_IDENTITY_INODE" UNKNOWN)
            _ir_exe_size=$(ir_nonempty_or "$IR_IDENTITY_SIZE" UNKNOWN)
            _ir_exe_mtime=$(ir_nonempty_or "$IR_IDENTITY_MTIME" UNKNOWN)
            _ir_exe_mode=$(ir_nonempty_or "$IR_IDENTITY_MODE" UNKNOWN)
            _ir_exe_provider=$IR_IDENTITY_PROVIDER
            _ir_exe_strength=$IR_IDENTITY_STRENGTH
            case $_ir_exe_strength in
                STRONG|CONTENT_STRONG) _ir_exe_observation_state=STRONG_IDENTITY ;;
                WEAK) _ir_exe_observation_state=WEAK_IDENTITY ;;
                *) _ir_exe_observation_state=LOCATOR_ONLY ;;
            esac
        elif [ -n "$_ir_target" ]; then
            # A kernel-provided /proc/PID/exe target is still an executable
            # observation when filesystem metadata tools are absent.  It is a
            # locator-only observation and is explicitly not promoted to a
            # strong inode identity.
            _ir_exe_provider=PROC_EXE_READLINK
            _ir_exe_strength=LOCATOR_ONLY
            _ir_exe_observation_state=LOCATOR_ONLY
        fi

        _ir_map_deleted=0
        _ir_map_memfd=0
        _ir_map_rwx=0
        if [ -r "/proc/$_ir_pid/maps" ]; then
            ir_maps_structural_flags "/proc/$_ir_pid/maps" || :
            _ir_map_deleted=$IR_MAP_DELETED_EXEC
            _ir_map_memfd=$IR_MAP_MEMFD_EXEC
            _ir_map_rwx=$IR_MAP_RWX_ANON
        fi

        _ir_ioc=0
        ir_ioc_match_raw_files "$_ir_raw_dir/cmdline.raw" "$_ir_raw_dir/link_exe.raw" && _ir_ioc=1

        ir_capture_socket_fds_global "$_ir_pid" "$_ir_process_id"
        _ir_start_post=$(ir_proc_start_ticks "$_ir_pid" 2>/dev/null) || _ir_start_post=0
        if [ "$_ir_start_pre" = "$_ir_start_post" ]; then
            _ir_identity=STABLE
            IR_STABLE_PROCESS_COUNT=$((IR_STABLE_PROCESS_COUNT + 1))
        else
            _ir_identity=CHANGED
        fi

        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$IR_SNAPSHOT_ID" "$IR_BOOT_ID_SAFE" "$_ir_pid" "$_ir_start_pre" "$_ir_start_post" \
            "$_ir_identity" "$_ir_raw_rel" >> "$IR_ROOT/01_raw/volatile/process_observations.tsv"

        if [ -n "$_ir_target" ] && [ "$_ir_exe_provider" != NONE ]; then
            IR_MAIN_EXE_OBSERVATION_COUNT=$((IR_MAIN_EXE_OBSERVATION_COUNT + 1))
            printf '%s\t%s\t%s\tPROC_EXE\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_exe_dev" "$_ir_exe_inode" "$_ir_exe_size" \
                "$_ir_exe_mtime" "$_ir_exe_mode" "$_ir_deleted" "$_ir_temp" "$_ir_memfd" "$_ir_identity" \
                "$_ir_raw_rel/link_exe.raw" "$_ir_target_hex" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_observations.tsv"
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_exe_provider" \
                "$_ir_exe_strength" "$_ir_exe_observation_state" "$_ir_raw_rel/link_exe.raw" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_identity_providers.tsv"
            case $_ir_exe_observation_state in
                STRONG_IDENTITY) _ir_exe_eval_reason=PROC_EXE_STRONG_IDENTITY ;;
                WEAK_IDENTITY) _ir_exe_eval_reason=PROC_EXE_WEAK_IDENTITY ;;
                *) _ir_exe_eval_reason=PROC_EXE_LOCATOR_ONLY ;;
            esac
            printf '%s\t%s\t%s\t%s\t%s\tOBSERVED\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_start_pre" "$_ir_identity" \
                "$_ir_exe_eval_reason" "$_ir_raw_rel/link_exe.raw" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
        else
            _ir_eval_reason=DENIED_OR_RACED
            if [ -r "$_ir_raw_dir/status.raw" ]; then
                _ir_proc_state=$(sed -n 's/^State:[[:space:]]*\([A-Za-z]\).*/\1/p' "$_ir_raw_dir/status.raw" 2>/dev/null | head -n 1)
                [ "$_ir_proc_state" = Z ] && _ir_eval_reason=EXPECTED_NONE_ZOMBIE
            fi
            _ir_cmd_bytes=$(ir_file_bytes "$_ir_raw_dir/cmdline.raw" 2>/dev/null) || _ir_cmd_bytes=0
            _ir_ppid=$(sed -n 's/^PPid:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$_ir_raw_dir/status.raw" 2>/dev/null | head -n 1)
            if [ "$_ir_cmd_bytes" -eq 0 ] && { [ "$_ir_pid" = 2 ] || [ "${_ir_ppid:-0}" = 2 ]; }; then
                _ir_eval_reason=EXPECTED_NONE_KERNEL_THREAD
            fi
            case $_ir_eval_reason in EXPECTED_NONE_*) _ir_eval_state=EXPECTED_NONE ;; *) _ir_eval_state=GAP; ir_register_gap PROCESS "$_ir_process_id" MAIN_EXE_UNAVAILABLE INCOMPLETE "$_ir_raw_rel" ;; esac
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
                "$IR_SNAPSHOT_ID" "$_ir_process_id" "$_ir_pid" "$_ir_start_pre" "$_ir_identity" \
                "$_ir_eval_state" "$_ir_eval_reason" "$_ir_raw_rel" \
                >> "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
        fi

        _ir_tier=''
        if [ "$_ir_deleted" -eq 1 ] || [ "$_ir_temp" -eq 1 ] || [ "$_ir_memfd" -eq 1 ]; then
            _ir_tier=A
        elif [ "$_ir_map_deleted" -eq 1 ] || [ "$_ir_map_memfd" -eq 1 ] || [ "$_ir_ioc" -eq 1 ]; then
            _ir_tier=B
        elif [ "$_ir_map_rwx" -eq 1 ]; then
            _ir_tier=C
        fi
        if [ -n "$_ir_tier" ] && [ "$_ir_identity" = STABLE ]; then
            ir_append_candidate "$_ir_process_id" "$_ir_pid" "$_ir_start_pre" "$_ir_tier" \
                "$_ir_deleted" "$_ir_temp" "$_ir_memfd" "$_ir_map_deleted" "$_ir_map_memfd" "$_ir_map_rwx" "$_ir_ioc" || :
        fi
    done

    ir_select_candidates || IR_CANDIDATE_BOUNDED=1
    ir_compact_process_raw_tree || :

    ir_record_output 01_raw/volatile/process_observations.tsv
    ir_record_output 01_raw/volatile/socket_fd_observations.tsv
    ir_record_output 01_raw/volatile/main_executable_observations.tsv
    ir_record_output 01_raw/volatile/main_executable_identity_providers.tsv
    ir_record_output 01_raw/volatile/main_executable_evaluations.tsv
    ir_record_output 02_host_advisory/candidate_discoveries.tsv
    ir_record_output 02_host_advisory/candidates.tsv
    ir_record_output 02_host_advisory/candidate_selection.tsv
    ir_record_output 01_raw/network/netns_observations.tsv

    if [ "$IR_PROCESS_COUNT" -eq 0 ]; then
        ir_set_action_status ERROR NO_NUMERIC_PROC_ENTRIES
        return 1
    fi
    _ir_proc_eval_gaps=0
    while IFS="$IR_TAB" read -r _ir_esnap _ir_epid _ir_epn _ir_estart _ir_eidentity _ir_estate _ir_ereason _ir_eref
    do
        [ "$_ir_esnap" = snapshot_id ] && continue
        [ "$_ir_eidentity" = STABLE ] && [ "$_ir_estate" = GAP ] && _ir_proc_eval_gaps=$((_ir_proc_eval_gaps + 1))
    done < "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
    if [ "$_ir_proc_eval_gaps" -gt 0 ]; then
        IR_ADVISORY_PARTIAL=$((IR_ADVISORY_PARTIAL + 1))
        [ -n "$IR_ACTION_STATUS" ] || ir_set_action_status PARTIAL MAIN_EXE_EVALUATION_GAPS
    fi
    if [ -n "$IR_ACTION_STATUS" ]; then
        :
    elif [ "$IR_CANDIDATE_BOUNDED" -eq 1 ] || [ "$IR_GLOBAL_FD_BOUNDED" -eq 1 ] || [ "$IR_NETNS_BOUNDED" -eq 1 ]; then
        ir_set_action_status BOUNDED_COUNT PRIORITY_OR_FD_LIMIT
    fi
    [ -n "$IR_ACTION_STATUS" ] || ir_set_action_status SUCCESS PROC_SNAPSHOT_VALIDATED
    printf 'processes=%s stable=%s main_exe=%s candidates=%s tier_a=%s\n' \
        "$IR_PROCESS_COUNT" "$IR_STABLE_PROCESS_COUNT" "$IR_MAIN_EXE_OBSERVATION_COUNT" \
        "$IR_CANDIDATE_COUNT/$IR_CANDIDATE_DISCOVERED_COUNT" "$IR_TIER_A_COUNT"
    return 0
}

# END collector/modules/volatile.sh

# BEGIN collector/modules/samples.sh
ir_sample_lifecycle_append() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$1" "$2" "$(ir_now_epoch)" "$(ir_monotonic_ns)" "$3" "$4" "$5" "$6" \
        >> "$IR_ROOT/03_samples/sample_lifecycle.tsv"
}

ir_sample_identity_append() {
    _ir_sia_source=$1
    _ir_sia_pre_provider=$2
    _ir_sia_pre_strength=$3
    _ir_sia_post_provider=$4
    _ir_sia_post_strength=$5
    _ir_sia_state=$6
    _ir_sia_file="$IR_ROOT/03_samples/source_identities.tsv"
    if [ ! -f "$_ir_sia_file" ]; then
        printf 'source_id\tpre_provider\tpre_strength\tpost_provider\tpost_strength\tidentity_state\n' \
            > "$_ir_sia_file" || return 1
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_sia_source" "$_ir_sia_pre_provider" "$_ir_sia_pre_strength" \
        "$_ir_sia_post_provider" "$_ir_sia_post_strength" "$_ir_sia_state" \
        >> "$_ir_sia_file"
}

ir_sample_terminal() {
    _ir_st_source=$1
    _ir_st_process=$2
    _ir_st_kind=$3
    _ir_st_locator_ref=$4
    _ir_st_hash=$5
    _ir_st_bytes=$6
    _ir_st_completeness=$7
    _ir_st_copy_state=$8
    _ir_st_binding=$9
    shift 9
    _ir_st_requirement=$1
    _ir_st_outcome=$2
    _ir_st_artifact=$3
    _ir_st_identity=$4
    _ir_st_gap=$5
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_st_source" "$_ir_st_process" "$_ir_st_kind" "$_ir_st_locator_ref" \
        "$_ir_st_hash" "$_ir_st_bytes" "$_ir_st_completeness" "$_ir_st_copy_state" \
        "$_ir_st_binding" >> "$IR_ROOT/03_samples/sample_sources.tsv"
    ir_record_preservation_result "$_ir_st_requirement" "$_ir_st_source" "$_ir_st_outcome" \
        "$_ir_st_artifact" "$_ir_st_hash" "$_ir_st_bytes" "$_ir_st_identity" "$_ir_st_gap"
}

ir_sample_preserve_staging() {
    _ir_sps_path=$1
    if [ -f "$_ir_sps_path" ]; then
        ir_record_output "${_ir_sps_path#"$IR_ROOT"/}"
        return 0
    fi
    return 1
}

ir_sample_recover_atomic_commit() {
    _ir_src_source=$1
    _ir_src_final=$2
    _ir_src_expected_hash=$3
    _ir_src_expected_bytes=$4
    _ir_src_source_id=$5
    _ir_src_retry="$IR_ROOT/03_samples/staging/${_ir_src_source_id}.recovery.part"
    _ir_src_stderr="${_ir_src_retry}.stderr.raw"
    rm -f -- "$_ir_src_retry" 2>/dev/null || :
    _ir_src_limit=$((_ir_src_expected_bytes + 1048576))
    [ "$_ir_src_limit" -gt 0 ] || _ir_src_limit=1048576
    if ! command -v dd >/dev/null 2>&1; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_DD_UNAVAILABLE
        return 1
    fi
    ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$_ir_src_limit" \
        "$_ir_src_retry" "$_ir_src_stderr" dd if="$_ir_src_source" bs=1048576
    _ir_src_rc=$?
    if [ "$_ir_src_rc" -ne 0 ]; then
        case $_ir_src_rc in
            124) IR_SAMPLE_RECOVERY_GAP=RECOVERY_COPY_TIMEOUT; return 124 ;;
            125) IR_SAMPLE_RECOVERY_GAP=RECOVERY_COPY_OUTPUT_LIMIT; return 125 ;;
            *) IR_SAMPLE_RECOVERY_GAP=RECOVERY_COPY_FAILED; return 1 ;;
        esac
    fi
    _ir_src_bytes=$(ir_file_bytes "$_ir_src_retry" 2>/dev/null) || _ir_src_bytes=0
    if _ir_src_hash=$(ir_hash_file_bounded "$_ir_src_retry" "$ACTION_TIMEOUT_SEC" 2>/dev/null); then
        _ir_src_hash_rc=0
    else
        _ir_src_hash_rc=$?
        _ir_src_hash=''
    fi
    if [ "$_ir_src_hash_rc" -eq 124 ]; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_HASH_TIMEOUT
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 124
    fi
    if [ "$_ir_src_hash_rc" -eq 125 ]; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_HASH_OUTPUT_LIMIT
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 125
    fi
    if [ "$_ir_src_bytes" != "$_ir_src_expected_bytes" ] || [ "$_ir_src_hash" != "$_ir_src_expected_hash" ]; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_CONTENT_MISMATCH
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 1
    fi
    if ! mv -- "$_ir_src_retry" "$_ir_src_final" 2>> "$_ir_src_stderr"; then
        IR_SAMPLE_RECOVERY_GAP=RECOVERY_ATOMIC_RENAME_FAILED
        ir_sample_preserve_staging "$_ir_src_retry" || :
        return 1
    fi
    IR_SAMPLE_RECOVERY_GAP=NONE
    return 0
}

ir_sample_source() {
    _ir_ss_saved_item_deadline=${IR_ITEM_DEADLINE_MONO_SEC:-0}
    _ir_ss_source_id=$1
    _ir_ss_process_id=$2
    _ir_ss_kind=$3
    _ir_ss_locator=$4
    _ir_ss_locator_ref=$5
    _ir_ss_binding_ref=$6
    _ir_ss_requirement=${7:-req_$1}
    _ir_ss_item_cap=${8:-${SAMPLE_ITEM_TIMEOUT_SEC:-0}}
    if ir_is_uint "$_ir_ss_item_cap" && [ "$_ir_ss_item_cap" -gt 0 ]; then
        ir_set_item_deadline "$_ir_ss_item_cap" || :
    else
        IR_ITEM_DEADLINE_MONO_SEC=0
    fi
    if ir_sample_source_inner "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
        "$_ir_ss_locator" "$_ir_ss_locator_ref" "$_ir_ss_binding_ref" "$_ir_ss_requirement"; then
        _ir_ss_wrapper_rc=0
    else
        _ir_ss_wrapper_rc=$?
    fi
    IR_ITEM_DEADLINE_MONO_SEC=$_ir_ss_saved_item_deadline
    return "$_ir_ss_wrapper_rc"
}
ir_sample_source_inner() {
    _ir_ss_source_id=$1
    _ir_ss_process_id=$2
    _ir_ss_kind=$3
    _ir_ss_locator=$4
    _ir_ss_locator_ref=$5
    _ir_ss_binding_ref=$6
    _ir_ss_requirement=${7:-req_sample_$1}
    if ! ir_is_safe_id "$_ir_ss_source_id"; then
        ir_register_gap PRESERVATION INVALID_SAMPLE_SOURCE_ID INVALID_ID INCOMPLETE "$_ir_ss_locator_ref"
        return 2
    fi
    if ! ir_is_safe_id "$_ir_ss_requirement"; then
        ir_register_gap PRESERVATION "$_ir_ss_source_id" INVALID_REQUIREMENT_ID INCOMPLETE "$_ir_ss_locator_ref"
        return 2
    fi
    if ! ir_requirement_exists "$_ir_ss_requirement"; then
        ir_register_requirement "$_ir_ss_requirement" SAMPLE "$_ir_ss_process_id" \
            "$_ir_ss_kind" 10 FULL "$_ir_ss_locator_ref"
        IR_SAMPLE_REQUEST_COUNT=$((IR_SAMPLE_REQUEST_COUNT + 1))
    fi
    # Retained partial and recovery artifacts consume the same finite evidence
    # volume as committed samples. Reconcile from disk before every admission
    # decision so a sequence of failed copies cannot bypass the sample budget.
    ir_refresh_sample_budget_from_artifacts 2>/dev/null || :

    if _ir_ss_pre=$(ir_file_identity_bounded "$_ir_ss_locator" "${SAMPLE_ITEM_TIMEOUT_SEC:-$ACTION_TIMEOUT_SEC}" 2>/dev/null); then
        _ir_ss_pre_rc=0
    else
        _ir_ss_pre_rc=$?
        _ir_ss_pre=''
    fi
    if [ -z "$_ir_ss_pre" ]; then
        case $_ir_ss_pre_rc in
            124) _ir_ss_pre_state=BOUNDED_TIME; _ir_ss_pre_outcome=BOUNDED_TIME; _ir_ss_pre_gap=SOURCE_STAT_TIMEOUT ;;
            125) _ir_ss_pre_state=BOUNDED_BYTES; _ir_ss_pre_outcome=BOUNDED_BYTES; _ir_ss_pre_gap=SOURCE_STAT_OUTPUT_LIMIT ;;
            127) _ir_ss_pre_state=UNSUPPORTED; _ir_ss_pre_outcome=UNSUPPORTED; _ir_ss_pre_gap=IDENTITY_PROVIDER_UNAVAILABLE ;;
            *) _ir_ss_pre_state=DENIED; _ir_ss_pre_outcome=DENIED; _ir_ss_pre_gap=SOURCE_NOT_READABLE ;;
        esac
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_PRECHECK "$_ir_ss_pre_state" "$_ir_ss_locator_ref" NONE 0
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE 0 MISSING "$_ir_ss_pre_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_pre_outcome" NONE NONE "$_ir_ss_pre_gap"
        case $_ir_ss_pre_outcome in
            BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
            *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 13 ;;
        esac
    fi
    if ! ir_identity_decode "$_ir_ss_pre"; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_PRECHECK ERROR "$_ir_ss_locator_ref" NONE 0
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE 0 NONE IDENTITY_PARSE_ERROR "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" INCOMPLETE NONE UNKNOWN SOURCE_IDENTITY_INVALID
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 1
    fi
    _ir_ss_size=$IR_IDENTITY_SIZE
    _ir_ss_pre_provider=$IR_IDENTITY_PROVIDER
    _ir_ss_pre_strength=$IR_IDENTITY_STRENGTH
    if ir_is_uint "$_ir_ss_size"; then
        _ir_ss_size_known=1
        _ir_ss_lifecycle_size=$_ir_ss_size
    else
        _ir_ss_size_known=0
        _ir_ss_lifecycle_size=0
    fi
    ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_PRECHECK PRESENT "$_ir_ss_locator_ref" NONE "$_ir_ss_lifecycle_size"

    _ir_ss_remaining=$(ir_remaining_sample_budget)
    _ir_ss_copy_cap=$MAX_SINGLE_SAMPLE_BYTES
    [ "$_ir_ss_remaining" -lt "$_ir_ss_copy_cap" ] && _ir_ss_copy_cap=$_ir_ss_remaining
    if [ "$_ir_ss_copy_cap" -le 0 ] || \
       { [ "$_ir_ss_size_known" -eq 1 ] && { [ "$_ir_ss_size" -gt "$MAX_SINGLE_SAMPLE_BYTES" ] || [ "$_ir_ss_size" -gt "$_ir_ss_remaining" ]; }; }; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" COPY BOUNDED_BYTES "$_ir_ss_locator_ref" NONE 0
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE 0 NONE BOUNDED_BYTES "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" BOUNDED_BYTES NONE PRECHECKED SAMPLE_OR_GLOBAL_BUDGET
        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
        return 75
    fi

    _ir_ss_stage="$IR_ROOT/03_samples/staging/${_ir_ss_source_id}.part"
    _ir_ss_copy_stderr="${_ir_ss_stage}.stderr.raw"
    rm -f -- "$_ir_ss_stage" 2>/dev/null || :
    _ir_ss_copy_limit=$((_ir_ss_copy_cap + 1))
    [ "$_ir_ss_copy_limit" -gt 0 ] || _ir_ss_copy_limit=1
    if ir_copy_file_bounded "$_ir_ss_locator" "$_ir_ss_stage" "$ACTION_TIMEOUT_SEC" \
        "$_ir_ss_copy_limit" "$_ir_ss_copy_stderr"; then
        _ir_ss_copy_rc=0
    else
        _ir_ss_copy_rc=$?
    fi
    if [ "$_ir_ss_copy_rc" -ne 0 ]; then
        case $_ir_ss_copy_rc in
            124) _ir_ss_copy_state=BOUNDED_TIME; _ir_ss_terminal_outcome=BOUNDED_TIME; _ir_ss_gap=COPY_TIMEOUT ;;
            125) _ir_ss_copy_state=BOUNDED_BYTES; _ir_ss_terminal_outcome=BOUNDED_BYTES; _ir_ss_gap=SOURCE_GREW_OR_LIMIT ;;
            127) _ir_ss_copy_state=UNSUPPORTED; _ir_ss_terminal_outcome=UNSUPPORTED; _ir_ss_gap=COPY_PROVIDER_UNAVAILABLE ;;
            *) _ir_ss_copy_state=COPY_ERROR; _ir_ss_terminal_outcome=INCOMPLETE; _ir_ss_gap=COPY_FAILED ;;
        esac
        _ir_ss_partial_bytes=$(ir_file_bytes "$_ir_ss_stage" 2>/dev/null) || _ir_ss_partial_bytes=0
        if [ "$_ir_ss_partial_bytes" -gt "$_ir_ss_copy_cap" ] && [ "$_ir_ss_copy_cap" -gt 0 ]; then
            _ir_ss_partial_trim="${_ir_ss_stage}.bounded.$$"
            _ir_ss_partial_trim_err="${_ir_ss_partial_trim}.stderr.raw"
            if ir_copy_prefix_bounded "$_ir_ss_stage" "$_ir_ss_partial_trim" \
                "$_ir_ss_copy_cap" "$ACTION_TIMEOUT_SEC" "$_ir_ss_partial_trim_err"; then
                _ir_ss_trimmed_bytes=$(ir_file_bytes "$_ir_ss_partial_trim" 2>/dev/null) || _ir_ss_trimmed_bytes=0
                if [ "$_ir_ss_trimmed_bytes" -le "$_ir_ss_copy_cap" ] && \
                   mv -- "$_ir_ss_partial_trim" "$_ir_ss_stage" 2>/dev/null; then
                    _ir_ss_partial_bytes=$_ir_ss_trimmed_bytes
                else
                    rm -f -- "$_ir_ss_stage" "$_ir_ss_partial_trim" 2>/dev/null || :
                    _ir_ss_partial_bytes=0
                fi
            else
                rm -f -- "$_ir_ss_stage" "$_ir_ss_partial_trim" 2>/dev/null || :
                _ir_ss_partial_bytes=0
            fi
            rm -f -- "$_ir_ss_partial_trim_err" 2>/dev/null || :
        fi
        _ir_ss_partial_ref=NONE
        _ir_ss_partial_level=NONE
        if [ "$_ir_ss_partial_bytes" -gt 0 ] && ir_sample_preserve_staging "$_ir_ss_stage"; then
            _ir_ss_partial_ref=${_ir_ss_stage#"$IR_ROOT"/}
            _ir_ss_partial_level=PARTIAL
        else
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
        fi
        ir_sample_lifecycle_append "$_ir_ss_source_id" COPY "$_ir_ss_copy_state" "$_ir_ss_locator_ref" NONE "$_ir_ss_partial_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE "$_ir_ss_partial_bytes" "$_ir_ss_partial_level" "$_ir_ss_copy_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_terminal_outcome" \
            "$_ir_ss_partial_ref" PRECHECKED "$_ir_ss_gap"
        case $_ir_ss_copy_rc in 124|125) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;; esac
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 1
    fi
    _ir_ss_bytes=$(ir_file_bytes "$_ir_ss_stage")
    _ir_ss_remaining_after_copy=$(ir_remaining_sample_budget)
    [ "$_ir_ss_remaining_after_copy" -lt "$_ir_ss_copy_cap" ] && \
        _ir_ss_copy_cap=$_ir_ss_remaining_after_copy
    if [ "$_ir_ss_bytes" -gt "$_ir_ss_copy_cap" ]; then
        _ir_ss_bounded_stage="${_ir_ss_stage}.bounded.$$"
        _ir_ss_bounded_err="${_ir_ss_bounded_stage}.stderr.raw"
        _ir_ss_bounded_ref=NONE
        if [ "$_ir_ss_copy_cap" -gt 0 ] && command -v dd >/dev/null 2>&1; then
            ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$_ir_ss_copy_cap" \
                "$_ir_ss_bounded_stage" "$_ir_ss_bounded_err" \
                dd if="$_ir_ss_stage" bs=1 count="$_ir_ss_copy_cap"
            _ir_ss_bounded_rc=$?
            _ir_ss_bounded_bytes=$(ir_file_bytes "$_ir_ss_bounded_stage" 2>/dev/null) || _ir_ss_bounded_bytes=0
            if [ "$_ir_ss_bounded_bytes" -gt 0 ] && [ "$_ir_ss_bounded_bytes" -le "$_ir_ss_copy_cap" ]; then
                rm -f -- "$_ir_ss_stage" 2>/dev/null || :
                if mv -- "$_ir_ss_bounded_stage" "$_ir_ss_stage" 2>/dev/null; then
                    _ir_ss_bounded_ref=$_ir_ss_stage
                    _ir_ss_bytes=$(ir_file_bytes "$_ir_ss_stage" 2>/dev/null) || _ir_ss_bytes=0
                else
                    rm -f -- "$_ir_ss_bounded_stage" 2>/dev/null || :
                fi
            else
                rm -f -- "$_ir_ss_bounded_stage" 2>/dev/null || :
            fi
        else
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
        fi
        if [ "$_ir_ss_bounded_ref" = NONE ]; then
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
            _ir_ss_bytes=0
        fi
        rm -f -- "$_ir_ss_stage.stderr.raw" "$_ir_ss_bounded_err" 2>/dev/null || :
        _ir_ss_bounded_artifact=NONE
        _ir_ss_bounded_level=NONE
        if [ "$_ir_ss_bounded_ref" != NONE ] && [ -f "$_ir_ss_bounded_ref" ]; then
            _ir_ss_bounded_artifact=${_ir_ss_bounded_ref#"$IR_ROOT"/}
            _ir_ss_bounded_level=PARTIAL_STAGED
        fi
        [ "$_ir_ss_bounded_artifact" != NONE ] && ir_sample_preserve_staging "$_ir_ss_stage" || :
        ir_sample_lifecycle_append "$_ir_ss_source_id" COPY BOUNDED_BYTES "${_ir_ss_bounded_artifact:-NONE}" NONE "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE "$_ir_ss_bytes" "$_ir_ss_bounded_level" BOUNDED_BYTES "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" BOUNDED_BYTES "${_ir_ss_bounded_artifact:-NONE}" PRECHECKED SOURCE_EXCEEDED_SAMPLE_BUDGET
        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
        return 75
    fi
    _ir_ss_hash=$(ir_hash_file_bounded "$_ir_ss_stage" "$ACTION_TIMEOUT_SEC" 2>/dev/null)
    _ir_ss_hash_rc=$?
    if ! ir_is_sha256 "$_ir_ss_hash"; then
        case $_ir_ss_hash_rc in
            124) _ir_ss_hash_state=BOUNDED_TIME; _ir_ss_hash_outcome=BOUNDED_TIME; _ir_ss_hash_gap=HASH_TIMEOUT ;;
            125) _ir_ss_hash_state=BOUNDED_BYTES; _ir_ss_hash_outcome=BOUNDED_BYTES; _ir_ss_hash_gap=HASH_OUTPUT_LIMIT ;;
            127) _ir_ss_hash_state=UNSUPPORTED; _ir_ss_hash_outcome=UNSUPPORTED; _ir_ss_hash_gap=HASH_TOOL_UNAVAILABLE ;;
            *) _ir_ss_hash_state=ERROR; _ir_ss_hash_outcome=INCOMPLETE; _ir_ss_hash_gap=HASH_FAILED ;;
        esac
        _ir_ss_unverified_ref=NONE
        ir_sample_preserve_staging "$_ir_ss_stage" && _ir_ss_unverified_ref=${_ir_ss_stage#"$IR_ROOT"/}
        ir_sample_lifecycle_append "$_ir_ss_source_id" HASH "$_ir_ss_hash_state" "$_ir_ss_unverified_ref" NONE "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" NONE "$_ir_ss_bytes" COPIED_UNVERIFIED "$_ir_ss_hash_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_hash_outcome" "$_ir_ss_unverified_ref" PRECHECKED "$_ir_ss_hash_gap"
        case $_ir_ss_hash_outcome in
            BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
            *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 1 ;;
        esac
    fi

    _ir_ss_identity_bounded=0
    if _ir_ss_post=$(ir_file_identity_bounded "$_ir_ss_locator" "${SAMPLE_ITEM_TIMEOUT_SEC:-$ACTION_TIMEOUT_SEC}" 2>/dev/null); then
        _ir_ss_post_rc=0
    else
        _ir_ss_post_rc=$?
        _ir_ss_post=''
    fi
    _ir_ss_post_provider=UNAVAILABLE
    _ir_ss_post_strength=UNKNOWN
    if [ -n "$_ir_ss_post" ] && ir_identity_decode "$_ir_ss_post"; then
        _ir_ss_post_provider=$IR_IDENTITY_PROVIDER
        _ir_ss_post_strength=$IR_IDENTITY_STRENGTH
    fi
    if [ "$_ir_ss_post_rc" -eq 124 ] || [ "$_ir_ss_post_rc" -eq 125 ]; then
        _ir_ss_identity=UNKNOWN_BOUNDED
        _ir_ss_identity_bounded=1
        [ "$_ir_ss_post_rc" -eq 124 ] && _ir_ss_identity_bounded_state=BOUNDED_TIME || _ir_ss_identity_bounded_state=BOUNDED_BYTES
    elif [ -z "$_ir_ss_post" ] || [ "$_ir_ss_pre" != "$_ir_ss_post" ]; then
        _ir_ss_identity=CHANGED_DURING_READ
    elif [ "$_ir_ss_pre_strength" = STRONG ] || [ "$_ir_ss_pre_strength" = CONTENT_STRONG ]; then
        _ir_ss_identity=STABLE
    else
        _ir_ss_identity=WEAK_IDENTITY
    fi
    ir_sample_identity_append "$_ir_ss_source_id" "$_ir_ss_pre_provider" "$_ir_ss_pre_strength" \
        "$_ir_ss_post_provider" "$_ir_ss_post_strength" "$_ir_ss_identity" || :

    _ir_ss_final_rel="03_samples/sha256/${_ir_ss_hash}.bin"
    _ir_ss_final="$IR_ROOT/$_ir_ss_final_rel"
    if [ -f "$_ir_ss_final" ]; then
        _ir_ss_existing=$(ir_hash_file_bounded "$_ir_ss_final" "$ACTION_TIMEOUT_SEC" 2>/dev/null)
        _ir_ss_existing_rc=$?
        if [ "$_ir_ss_existing" != "$_ir_ss_hash" ]; then
            _ir_ss_conflict_ref=NONE
            ir_sample_preserve_staging "$_ir_ss_stage" && _ir_ss_conflict_ref=${_ir_ss_stage#"$IR_ROOT"/}
            case $_ir_ss_existing_rc in
                124) _ir_ss_conflict_outcome=BOUNDED_TIME; _ir_ss_conflict_gap=DEDUP_HASH_TIMEOUT ;;
                125) _ir_ss_conflict_outcome=BOUNDED_BYTES; _ir_ss_conflict_gap=DEDUP_HASH_OUTPUT_LIMIT ;;
                *) _ir_ss_conflict_outcome=INTERFERED; _ir_ss_conflict_gap=CONTENT_ADDRESS_CONFLICT ;;
            esac
            ir_sample_lifecycle_append "$_ir_ss_source_id" DEDUP_CONFLICT "$_ir_ss_conflict_outcome" "$_ir_ss_conflict_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
            ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
                "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL_STAGED DEDUP_CONFLICT "$_ir_ss_binding_ref" \
                "$_ir_ss_requirement" "$_ir_ss_conflict_outcome" "$_ir_ss_conflict_ref" "$_ir_ss_identity" "$_ir_ss_conflict_gap"
            case $_ir_ss_conflict_outcome in
                BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
                *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 1 ;;
            esac
        fi
        rm -f -- "$_ir_ss_stage" 2>/dev/null || :
    else
        if ! mv -- "$_ir_ss_stage" "$_ir_ss_final" 2>> "$_ir_ss_copy_stderr"; then
            _ir_ss_rename_ref=NONE
            [ -f "$_ir_ss_stage" ] && _ir_ss_rename_ref=${_ir_ss_stage#"$IR_ROOT"/}
            ir_sample_lifecycle_append "$_ir_ss_source_id" ATOMIC_RENAME ERROR "$_ir_ss_rename_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
            if [ -r "$_ir_ss_stage" ]; then
                _ir_ss_recovery_source=$_ir_ss_stage
            else
                _ir_ss_recovery_source=$_ir_ss_locator
            fi
            IR_SAMPLE_RECOVERY_GAP=RECOVERY_NOT_ATTEMPTED
            ir_sample_recover_atomic_commit "$_ir_ss_recovery_source" "$_ir_ss_final" \
                "$_ir_ss_hash" "$_ir_ss_bytes" "$_ir_ss_source_id"
            _ir_ss_recovery_rc=$?
            if [ "$_ir_ss_recovery_rc" -ne 0 ]; then
                _ir_ss_recovery_ref=NONE
                _ir_ss_recovery_level=NONE
                if [ -f "$_ir_ss_stage" ]; then
                    ir_sample_preserve_staging "$_ir_ss_stage" || :
                    _ir_ss_recovery_ref=${_ir_ss_stage#"$IR_ROOT"/}
                    _ir_ss_recovery_level=FULL_STAGED
                elif ir_sample_preserve_staging "$IR_ROOT/03_samples/staging/${_ir_ss_source_id}.recovery.part"; then
                    _ir_ss_recovery_ref="03_samples/staging/${_ir_ss_source_id}.recovery.part"
                    _ir_ss_recovery_level=PARTIAL_STAGED
                fi
                case $_ir_ss_recovery_rc in
                    124)
                        _ir_ss_recovery_outcome=BOUNDED_TIME
                        _ir_ss_recovery_state=BOUNDED_TIME
                        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
                        ;;
                    125)
                        _ir_ss_recovery_outcome=BOUNDED_BYTES
                        _ir_ss_recovery_state=BOUNDED_BYTES
                        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
                        ;;
                    *)
                        _ir_ss_recovery_outcome=INCOMPLETE
                        _ir_ss_recovery_state=RENAME_ERROR
                        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
                        ;;
                esac
                ir_sample_lifecycle_append "$_ir_ss_source_id" RECOVERY_COMMIT "$_ir_ss_recovery_state" \
                    "$_ir_ss_recovery_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
                ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
                    "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" "$_ir_ss_recovery_level" "$_ir_ss_recovery_state" "$_ir_ss_binding_ref" \
                    "$_ir_ss_requirement" "$_ir_ss_recovery_outcome" "$_ir_ss_recovery_ref" "$_ir_ss_identity" \
                    "${IR_SAMPLE_RECOVERY_GAP:-ATOMIC_RENAME_FAILED}"
                case $_ir_ss_recovery_rc in 124|125) return 75 ;; esac
                return 1
            fi
            rm -f -- "$_ir_ss_stage" 2>/dev/null || :
            ir_sample_lifecycle_append "$_ir_ss_source_id" RECOVERY_COMMIT PRESENT "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
        fi
        IR_SAMPLE_BYTES_USED=$((IR_SAMPLE_BYTES_USED + _ir_ss_bytes))
    fi

    _ir_ss_checkpoint=$(ir_hash_file_bounded "$_ir_ss_final" "$ACTION_TIMEOUT_SEC" 2>/dev/null)
    _ir_ss_checkpoint_rc=$?
    if [ "$_ir_ss_checkpoint" != "$_ir_ss_hash" ]; then
        case $_ir_ss_checkpoint_rc in
            124) _ir_ss_checkpoint_state=BOUNDED_TIME; _ir_ss_checkpoint_outcome=BOUNDED_TIME; _ir_ss_checkpoint_gap=CHECKPOINT_TIMEOUT ;;
            125) _ir_ss_checkpoint_state=BOUNDED_BYTES; _ir_ss_checkpoint_outcome=BOUNDED_BYTES; _ir_ss_checkpoint_gap=CHECKPOINT_OUTPUT_LIMIT ;;
            *) _ir_ss_checkpoint_state=INTERFERED; _ir_ss_checkpoint_outcome=INTERFERED; _ir_ss_checkpoint_gap=CHECKPOINT_HASH_MISMATCH ;;
        esac
        ir_sample_lifecycle_append "$_ir_ss_source_id" IMMEDIATE_CHECKPOINT "$_ir_ss_checkpoint_state" "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL_UNVERIFIED "$_ir_ss_checkpoint_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_checkpoint_outcome" "$_ir_ss_final_rel" "$_ir_ss_identity" "$_ir_ss_checkpoint_gap"
        case $_ir_ss_checkpoint_outcome in
            BOUNDED_*) IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1)); return 75 ;;
            *) IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1)); return 1 ;;
        esac
    fi

    ir_sample_lifecycle_append "$_ir_ss_source_id" IMMEDIATE_CHECKPOINT PRESENT "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
    ir_record_output "$_ir_ss_final_rel"
    if [ "$_ir_ss_identity_bounded" -eq 1 ]; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_RECONCILIATION "$_ir_ss_identity_bounded_state" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL "$_ir_ss_identity_bounded_state" "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" "$_ir_ss_identity_bounded_state" "$_ir_ss_final_rel" UNKNOWN SOURCE_POST_STAT_BOUNDED
        IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
        return 75
    fi
    if [ "$_ir_ss_identity" != STABLE ] && [ "$_ir_ss_identity" != WEAK_IDENTITY ]; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" SOURCE_RECONCILIATION CHANGED_DURING_READ "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL CHANGED_DURING_READ "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" CHANGED "$_ir_ss_final_rel" "$_ir_ss_identity" SOURCE_IDENTITY_CHANGED
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 3
    fi
    if ! printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_ss_binding_ref" "$_ir_ss_process_id" "$_ir_ss_kind" "$_ir_ss_hash" FULL "$_ir_ss_identity" \
        >> "$IR_ROOT/03_samples/content_bindings.tsv"; then
        ir_sample_lifecycle_append "$_ir_ss_source_id" BINDING ERROR "$_ir_ss_final_rel" "$_ir_ss_hash" "$_ir_ss_bytes"
        ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
            "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL BINDING_ERROR "$_ir_ss_binding_ref" \
            "$_ir_ss_requirement" INCOMPLETE "$_ir_ss_final_rel" "$_ir_ss_identity" BINDING_WRITE_FAILED
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + 1))
        return 1
    fi
    ir_sample_terminal "$_ir_ss_source_id" "$_ir_ss_process_id" "$_ir_ss_kind" \
        "$_ir_ss_locator_ref" "$_ir_ss_hash" "$_ir_ss_bytes" FULL "$_ir_ss_identity" "$_ir_ss_binding_ref" \
        "$_ir_ss_requirement" COMPLETE "$_ir_ss_final_rel" "$_ir_ss_identity" NONE
    IR_SAMPLE_COMPLETE_COUNT=$((IR_SAMPLE_COMPLETE_COUNT + 1))
    return 0
}

ir_sample_main_executable() {
    _ir_sme_pid=$1
    _ir_sme_start=$2
    _ir_sme_process_id=$3
    _ir_sme_tx=$4
    _ir_sme_locator_ref="01_raw/volatile/priority_transactions/${_ir_sme_process_id}/${_ir_sme_tx}/link_exe.raw"
    _ir_sme_source_id="exe_${_ir_sme_pid}_${_ir_sme_start}_${_ir_sme_tx}"
    _ir_sme_binding="main_${_ir_sme_process_id}_${_ir_sme_tx}"
    _ir_sme_requirement="req_main_${_ir_sme_process_id}"
    printf '%s\n' "/proc/$_ir_sme_pid/exe" > "$IR_ROOT/03_samples/source_locators/${_ir_sme_source_id}.raw"
    ir_register_requirement "$_ir_sme_requirement" PROCESS_EXECUTABLE "$_ir_sme_process_id" \
        STRUCTURAL_PROCESS_PROMOTION 10 FULL "03_samples/source_locators/${_ir_sme_source_id}.raw"
    ir_sample_source "$_ir_sme_source_id" "$_ir_sme_process_id" MAIN_EXE "/proc/$_ir_sme_pid/exe" \
        "03_samples/source_locators/${_ir_sme_source_id}.raw" "$_ir_sme_binding" "$_ir_sme_requirement"
}

ir_sample_high_risk_mappings() {
    _ir_shm_pid=$1
    _ir_shm_start=$2
    _ir_shm_process_id=$3
    _ir_shm_tx=$4
    _ir_shm_maps=$5
    _ir_shm_count=0
    _ir_shm_rc=0
    [ -r "$_ir_shm_maps" ] || return 0

    while IFS=' ' read -r _ir_range _ir_perms _ir_offset _ir_dev _ir_inode _ir_label_rest
    do
        case $_ir_perms in *x*) ;; *) continue ;; esac
        _ir_map_kind=''
        case $_ir_label_rest in
            *memfd:*) _ir_map_kind=MAPPING_MEMFD ;;
            *' (deleted)'*) _ir_map_kind=MAPPING_DELETED ;;
        esac
        [ -n "$_ir_map_kind" ] || continue
        case $_ir_range in *-*) ;; *) continue ;; esac
        case $_ir_range in *[!0-9A-Fa-f-]*) continue ;; esac
        _ir_shm_count=$((_ir_shm_count + 1))
        _ir_label_hex=$(ir_path_hex "$_ir_label_rest" 2>/dev/null) || _ir_label_hex=UNAVAILABLE
        [ -n "$_ir_label_hex" ] || _ir_label_hex=NONE
        [ -n "$_ir_dev" ] || _ir_dev=UNKNOWN
        [ -n "$_ir_inode" ] || _ir_inode=UNKNOWN
        _ir_map_locator="/proc/$_ir_shm_pid/map_files/$_ir_range"
        _ir_source_id="map_${_ir_shm_pid}_${_ir_shm_start}_${_ir_range}_${_ir_shm_tx}"
        _ir_binding="mapping_${_ir_shm_process_id}_${_ir_range}_${_ir_shm_tx}"
        _ir_requirement="req_map_${_ir_shm_process_id}_${_ir_range}"
        printf '%s\n' "$_ir_map_locator" > "$IR_ROOT/03_samples/source_locators/${_ir_source_id}.raw"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_binding" "$_ir_shm_process_id" "$_ir_range" "$_ir_perms" "$_ir_dev" \
            "$_ir_inode" "$_ir_map_kind" "$_ir_label_hex" \
            "03_samples/source_locators/${_ir_source_id}.raw" \
            >> "$IR_ROOT/01_raw/volatile/mapping_observations.tsv"
        ir_register_requirement "$_ir_requirement" PROCESS_MAPPING "$_ir_shm_process_id" \
            "$_ir_map_kind" 5 FULL "03_samples/source_locators/${_ir_source_id}.raw"
        if [ "$_ir_shm_count" -gt "$MAX_MAPPING_SAMPLES_PER_PROCESS" ]; then
            ir_record_preservation_result "$_ir_requirement" "$_ir_source_id" BOUNDED_COUNT NONE NONE 0 STABLE MAPPING_SAMPLE_LIMIT
            IR_SAMPLE_BOUNDED_COUNT=$((IR_SAMPLE_BOUNDED_COUNT + 1))
            _ir_shm_rc=75
            continue
        fi
        ir_sample_source "$_ir_source_id" "$_ir_shm_process_id" "$_ir_map_kind" "$_ir_map_locator" \
            "03_samples/source_locators/${_ir_source_id}.raw" "$_ir_binding" "$_ir_requirement" || {
            _ir_shm_one_rc=$?
            [ "$_ir_shm_rc" -ne 0 ] || _ir_shm_rc=$_ir_shm_one_rc
        }
    done < "$_ir_shm_maps"
    return "$_ir_shm_rc"
}

module_priority_sample_validation() {
    _ir_seen=0
    _ir_missing=0
    _ir_bad_hash=0
    _ir_bad_size=0
    while IFS="$IR_TAB" read -r _ir_source _ir_process _ir_kind _ir_locator_ref _ir_hash _ir_bytes _ir_complete _ir_copy_state _ir_binding
    do
        [ "$_ir_source" = source_id ] && continue
        [ -n "$_ir_source" ] || continue
        _ir_seen=$((_ir_seen + 1))
        if [ "$_ir_complete" = FULL ] && ir_is_sha256 "$_ir_hash"; then
            _ir_file="$IR_ROOT/03_samples/sha256/${_ir_hash}.bin"
            if [ ! -f "$_ir_file" ]; then
                _ir_missing=$((_ir_missing + 1))
                ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION MISSING "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_bytes"
                continue
            fi
            _ir_actual=$(ir_hash_file_bounded "$_ir_file" "$ACTION_TIMEOUT_SEC" 2>/dev/null) || _ir_actual=''
            if [ "$_ir_actual" != "$_ir_hash" ]; then
                _ir_bad_hash=$((_ir_bad_hash + 1))
                ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION HASH_MISMATCH "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_bytes"
            else
                _ir_actual_bytes=$(ir_file_bytes "$_ir_file" 2>/dev/null) || _ir_actual_bytes=UNKNOWN
                if [ "$_ir_actual_bytes" != "$_ir_bytes" ]; then
                    _ir_bad_size=$((_ir_bad_size + 1))
                    ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION SIZE_MISMATCH "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_actual_bytes"
                else
                    ir_sample_lifecycle_append "$_ir_source" PRESEAL_RECONCILIATION PRESENT "03_samples/sha256/${_ir_hash}.bin" "$_ir_hash" "$_ir_bytes"
                fi
            fi
        fi
    done < "$IR_ROOT/03_samples/sample_sources.tsv"
    if [ "$_ir_missing" -gt 0 ] || [ "$_ir_bad_hash" -gt 0 ] || [ "$_ir_bad_size" -gt 0 ]; then
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + _ir_missing + _ir_bad_hash + _ir_bad_size))
        ir_set_action_status INTERFERED SAMPLE_MISSING_OR_CHANGED_PRESEAL
        return 1
    fi
    if [ "${IR_SAMPLE_INCOMPLETE_COUNT:-0}" -gt 0 ]; then
        ir_set_action_status PARTIAL SAMPLE_SOURCE_FAILURE_RECORDED
        return 1
    fi
    if [ "${IR_SAMPLE_BOUNDED_COUNT:-0}" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES SAMPLE_BUDGET_RECORDED
        return 0
    fi
    if [ "${IR_TIER_A_COUNT:-0}" -gt 0 ] && [ "$_ir_seen" -eq 0 ]; then
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + IR_TIER_A_COUNT))
        ir_set_action_status ERROR TIER_A_WITHOUT_SAMPLE_SOURCE
        return 1
    fi
    if [ "$_ir_seen" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_PRIORITY_SAMPLE_REQUESTED
    else
        ir_set_action_status SUCCESS SAMPLE_RECONCILIATION_VALID
    fi
    ir_record_output 03_samples/sample_sources.tsv
    ir_record_output 03_samples/sample_lifecycle.tsv
    ir_record_output 03_samples/content_bindings.tsv
    ir_record_output 03_samples/source_identities.tsv
    printf 'sources=%s missing=%s bad_hash=%s bad_size=%s\n' "$_ir_seen" "$_ir_missing" "$_ir_bad_hash" "$_ir_bad_size"
    return 0
}

# END collector/modules/samples.sh

# BEGIN collector/modules/transactions.sh
ir_capture_priority_fd_snapshot() {
    _ir_cfps_pid=$1
    _ir_cfps_dir=$2
    _ir_cfps_phase=$3
    _ir_cfps_max=${MAX_FD_PER_PRIORITY_PROCESS:-4096}
    _ir_cfps_snapshot_id="${_ir_cfps_phase}_$(ir_monotonic_ns 2>/dev/null || printf '0')"
    _ir_cfps_index="$_ir_cfps_dir/fd_${_ir_cfps_phase}_index.tsv"
    _ir_cfps_state="$_ir_cfps_dir/fd_snapshots.tsv"
    if [ ! -s "$_ir_cfps_state" ]; then
        printf 'snapshot_id\tphase\tstart_epoch\tstart_monotonic_ns\tend_epoch\tend_monotonic_ns\tobserved_fds\tsocket_fds\tbounded\tsnapshot_state\tread_failures\n' > "$_ir_cfps_state"
    fi
    printf 'snapshot_id\tfd\ttarget_path_hex\ttarget_raw_ref\ttarget_kind\tsocket_inode\n' > "$_ir_cfps_index"
    _ir_cfps_start_epoch=$(ir_now_epoch)
    _ir_cfps_start_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
    _ir_cfps_count=0
    _ir_cfps_socket_count=0
    _ir_cfps_bounded=0
    _ir_cfps_read_failures=0
    _ir_cfps_snapshot_state=SUCCESS
    [ -d "/proc/$_ir_cfps_pid/fd" ] || {
        _ir_cfps_snapshot_state=RACED
        [ -d "/proc/$_ir_cfps_pid" ] && _ir_cfps_snapshot_state=DENIED
        printf '%s\t%s\t%s\t%s\t%s\t%s\t0\t0\t0\t%s\t0\n' \
            "$_ir_cfps_snapshot_id" "$_ir_cfps_phase" "$_ir_cfps_start_epoch" \
            "$_ir_cfps_start_mono" "$_ir_cfps_start_epoch" "$_ir_cfps_start_mono" \
            "$_ir_cfps_snapshot_state" >> "$_ir_cfps_state"
        ir_record_output "${_ir_cfps_index#"$IR_ROOT"/}"
        ir_record_output "${_ir_cfps_state#"$IR_ROOT"/}"
        IR_PRIORITY_FD_SNAPSHOT_ID=$_ir_cfps_snapshot_id
        IR_PRIORITY_FD_SOCKET_COUNT=0
        IR_PRIORITY_FD_BOUNDED=0
        IR_PRIORITY_FD_RESULT=$_ir_cfps_snapshot_state
        IR_PRIORITY_FD_READ_FAILURES=0
        return 0
    }
    for _ir_fd_path in /proc/"$_ir_cfps_pid"/fd/[0-9]*
    do
        [ -L "$_ir_fd_path" ] || continue
        _ir_cfps_count=$((_ir_cfps_count + 1))
        if [ "$_ir_cfps_count" -gt "$_ir_cfps_max" ]; then
            IR_TRANSACTION_BOUNDED=1
            _ir_cfps_bounded=1
            break
        fi
        _ir_fd=${_ir_fd_path##*/}
        _ir_target_file="$_ir_cfps_dir/fd_${_ir_cfps_phase}_${_ir_fd}_target.raw"
        if ! ir_readlink_raw "$_ir_fd_path" "$_ir_target_file"; then
            _ir_cfps_read_failures=$((_ir_cfps_read_failures + 1))
            continue
        fi
        _ir_target=''
        IFS= read -r _ir_target < "$_ir_target_file" || :
        # Hex encoding is only needed for socket targets in the priority
        # transaction.  The raw target remains preserved for every descriptor;
        # skipping redundant external hex conversion for ordinary FDs keeps
        # the network snapshot close to the process identity/sample snapshot.
        _ir_hex=UNAVAILABLE
        _ir_kind=NON_SOCKET
        _ir_inode=NONE
        case $_ir_target in
            'socket:['*']')
                _ir_kind=SOCKET
                _ir_hex=$(ir_file_hex "$_ir_target_file" 2>/dev/null) || _ir_hex=UNAVAILABLE
                _ir_inode=${_ir_target#socket:[}
                _ir_inode=${_ir_inode%]}
                ir_is_uint "$_ir_inode" || _ir_inode=UNKNOWN
                [ "$_ir_inode" = UNKNOWN ] || _ir_cfps_socket_count=$((_ir_cfps_socket_count + 1))
                ;;
        esac
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_cfps_snapshot_id" "$_ir_fd" "$_ir_hex" "${_ir_target_file#"$IR_ROOT"/}" \
            "$_ir_kind" "$_ir_inode" >> "$_ir_cfps_index"
        ir_record_output "${_ir_target_file#"$IR_ROOT"/}"
    done
    _ir_cfps_end_epoch=$(ir_now_epoch)
    _ir_cfps_end_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
    if [ "$_ir_cfps_bounded" -gt 0 ]; then
        _ir_cfps_snapshot_state=BOUNDED_COUNT
    elif [ "$_ir_cfps_read_failures" -gt 0 ]; then
        _ir_cfps_snapshot_state=PARTIAL
    elif [ "$_ir_cfps_count" -eq 0 ]; then
        _ir_cfps_snapshot_state=EMPTY_VALIDATED
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_cfps_snapshot_id" "$_ir_cfps_phase" "$_ir_cfps_start_epoch" "$_ir_cfps_start_mono" \
        "$_ir_cfps_end_epoch" "$_ir_cfps_end_mono" "$_ir_cfps_count" "$_ir_cfps_socket_count" \
        "$_ir_cfps_bounded" "$_ir_cfps_snapshot_state" "$_ir_cfps_read_failures" >> "$_ir_cfps_state"
    ir_record_output "${_ir_cfps_index#"$IR_ROOT"/}"
    ir_record_output "${_ir_cfps_state#"$IR_ROOT"/}"
    IR_PRIORITY_FD_SNAPSHOT_ID=$_ir_cfps_snapshot_id
    IR_PRIORITY_FD_SOCKET_COUNT=$_ir_cfps_socket_count
    IR_PRIORITY_FD_BOUNDED=$_ir_cfps_bounded
    IR_PRIORITY_FD_RESULT=$_ir_cfps_snapshot_state
    IR_PRIORITY_FD_READ_FAILURES=$_ir_cfps_read_failures
    return 0
}

ir_capture_priority_fdinfo_from_index() {
    _ir_cpfi_pid=$1
    _ir_cpfi_dir=$2
    _ir_cpfi_index=$3
    while IFS="$IR_TAB" read -r _ir_snap _ir_fd _ir_hex _ir_ref _ir_kind _ir_inode
    do
        [ "$_ir_snap" = snapshot_id ] && continue
        ir_is_uint "$_ir_fd" || continue
        ir_safe_copy_if_readable "/proc/$_ir_cpfi_pid/fdinfo/$_ir_fd" \
            "$_ir_cpfi_dir/fd_post_${_ir_fd}_info.raw" || :
    done < "$_ir_cpfi_index"
}

ir_capture_priority_network_tables() {
    _ir_cpnt_pid=$1
    _ir_cpnt_dir=$2
    _ir_cpnt_fd_snapshot_id=${3:-UNKNOWN}
    _ir_cpnt_timeout=${PRIORITY_NET_TABLE_TIMEOUT_SEC:-15}
    _ir_cpnt_table_max=${MAX_PRIORITY_NET_TABLE_BYTES:-1048576}
    _ir_cpnt_transaction_max=${MAX_PRIORITY_NET_TRANSACTION_BYTES:-4194304}
    _ir_cpnt_action_max=${MAX_PRIORITY_NET_ACTION_BYTES:-33554432}
    _ir_cpnt_index=$_ir_cpnt_dir/net_index.tsv
    _ir_cpnt_netns=UNKNOWN
    if [ -r "$_ir_cpnt_dir/link_ns_net.raw" ]; then
        _ir_cpnt_netns_target=''
        IFS= read -r _ir_cpnt_netns_target < "$_ir_cpnt_dir/link_ns_net.raw" || :
        case $_ir_cpnt_netns_target in
            'net:['*']')
                _ir_cpnt_netns=${_ir_cpnt_netns_target#net:[}
                _ir_cpnt_netns=${_ir_cpnt_netns%]}
                ;;
        esac
    fi
    printf 'fd_snapshot_id\ttable_name\tnetns_inode\tsource_path\tartifact_ref\tcapture_start_epoch\tcapture_start_monotonic_ns\tcapture_end_epoch\tcapture_end_monotonic_ns\tstatus\tbytes\tlimit_bytes\tstderr_ref\traw_budget_state\n' > "$_ir_cpnt_index"
    _ir_cpnt_table_bytes=0
    _ir_cpnt_time_bound=0
    _ir_cpnt_byte_bound=0
    _ir_cpnt_fail=0
    _ir_cpnt_present=0
    _ir_cpnt_raw_budget_state=NOT_CONFIGURED
    _ir_cpnt_raw_budget_unavailable=0
    _ir_cpnt_raw_remaining=$_ir_cpnt_action_max
    if ir_is_uint "${RAW_BUDGET_BYTES:-}" && [ "${RAW_BUDGET_BYTES:-0}" -gt 0 ]; then
        _ir_cpnt_raw_budget_state=UNAVAILABLE
        if ir_remaining_evidence_budget >/dev/null 2>&1; then
            _ir_cpnt_raw_remaining=${IR_EVIDENCE_REMAINING_BYTES:-0}
            _ir_cpnt_raw_budget_state=ENFORCED
        else
            _ir_cpnt_raw_budget_unavailable=1
        fi
    fi
    for _ir_cpnt_name in tcp tcp6 udp udp6 raw raw6 unix netlink
    do
        _ir_cpnt_start_epoch=$(ir_now_epoch)
        _ir_cpnt_start_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
        _ir_cpnt_src="/proc/$_ir_cpnt_pid/net/$_ir_cpnt_name"
        _ir_cpnt_dst="$_ir_cpnt_dir/net_${_ir_cpnt_name}.raw"
        rm -f -- "$_ir_cpnt_dst" "${_ir_cpnt_dst}.stderr.raw" 2>/dev/null || :
        _ir_cpnt_artifact=NONE
        _ir_cpnt_stderr=NONE
        _ir_cpnt_status=NOT_PRESENT
        _ir_cpnt_bytes=0
        _ir_cpnt_limit=0
        _ir_cpnt_rc=NOT_RUN
        if [ -r "$_ir_cpnt_src" ]; then
            _ir_cpnt_present=$((_ir_cpnt_present + 1))
            _ir_cpnt_remaining_action=$((_ir_cpnt_action_max - ${IR_PRIORITY_NET_BYTES_USED:-0}))
            _ir_cpnt_remaining_tx=$((_ir_cpnt_transaction_max - _ir_cpnt_table_bytes))
            _ir_cpnt_limit=$_ir_cpnt_table_max
            [ "$_ir_cpnt_limit" -le "$_ir_cpnt_remaining_action" ] || _ir_cpnt_limit=$_ir_cpnt_remaining_action
            [ "$_ir_cpnt_limit" -le "$_ir_cpnt_remaining_tx" ] || _ir_cpnt_limit=$_ir_cpnt_remaining_tx
            [ "$_ir_cpnt_limit" -le "$_ir_cpnt_raw_remaining" ] || _ir_cpnt_limit=$_ir_cpnt_raw_remaining
            if [ "$_ir_cpnt_limit" -le 0 ]; then
                _ir_cpnt_status=BOUNDED_BYTES
                _ir_cpnt_byte_bound=$((_ir_cpnt_byte_bound + 1))
            elif command -v dd >/dev/null 2>&1; then
                ir_run_bounded_command "$_ir_cpnt_timeout" "$_ir_cpnt_limit" \
                    "$_ir_cpnt_dst" "${_ir_cpnt_dst}.stderr.raw" dd "if=$_ir_cpnt_src" bs=4096
                _ir_cpnt_rc=$?
            elif command -v cat >/dev/null 2>&1; then
                ir_run_bounded_command "$_ir_cpnt_timeout" "$_ir_cpnt_limit" \
                    "$_ir_cpnt_dst" "${_ir_cpnt_dst}.stderr.raw" cat "$_ir_cpnt_src"
                _ir_cpnt_rc=$?
            else
                _ir_cpnt_rc=127
                _ir_cpnt_status=UNSUPPORTED
                _ir_cpnt_fail=$((_ir_cpnt_fail + 1))
            fi
            if [ -f "$_ir_cpnt_dst" ]; then
                _ir_cpnt_bytes=$(ir_file_bytes "$_ir_cpnt_dst" 2>/dev/null) || _ir_cpnt_bytes=0
                _ir_cpnt_artifact=${_ir_cpnt_dst#"$IR_ROOT"/}
                ir_record_output "$_ir_cpnt_artifact"
                _ir_cpnt_table_bytes=$((_ir_cpnt_table_bytes + _ir_cpnt_bytes))
                IR_PRIORITY_NET_BYTES_USED=$((IR_PRIORITY_NET_BYTES_USED + _ir_cpnt_bytes))
                _ir_cpnt_raw_remaining=$((_ir_cpnt_raw_remaining - _ir_cpnt_bytes))
                [ "$_ir_cpnt_raw_remaining" -gt 0 ] || _ir_cpnt_raw_remaining=0
            fi
            if [ "$_ir_cpnt_rc" != NOT_RUN ]; then
                case $_ir_cpnt_rc in
                    0)
                        if [ ! -f "$_ir_cpnt_dst" ]; then
                            _ir_cpnt_status=READ_FAILED
                            _ir_cpnt_fail=$((_ir_cpnt_fail + 1))
                        elif [ "$_ir_cpnt_bytes" -eq 0 ]; then
                            _ir_cpnt_status=EMPTY_VALIDATED
                        else
                            _ir_cpnt_status=FULL
                        fi
                        ;;
                    124) _ir_cpnt_status=BOUNDED_TIME; _ir_cpnt_time_bound=$((_ir_cpnt_time_bound + 1)) ;;
                    125) _ir_cpnt_status=BOUNDED_BYTES; _ir_cpnt_byte_bound=$((_ir_cpnt_byte_bound + 1)) ;;
                    127)
                        if [ "$_ir_cpnt_status" != UNSUPPORTED ]; then
                            _ir_cpnt_status=UNSUPPORTED
                            _ir_cpnt_fail=$((_ir_cpnt_fail + 1))
                        fi
                        ;;
                    *) _ir_cpnt_status=READ_FAILED; _ir_cpnt_fail=$((_ir_cpnt_fail + 1)) ;;
                esac
            fi
            if [ -s "${_ir_cpnt_dst}.stderr.raw" ]; then
                _ir_cpnt_stderr=${_ir_cpnt_dst#"$IR_ROOT"/}.stderr.raw
                ir_record_output "$_ir_cpnt_stderr"
            fi
        fi
        _ir_cpnt_end_epoch=$(ir_now_epoch)
        _ir_cpnt_end_mono=$(ir_monotonic_ns 2>/dev/null || printf '0')
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_cpnt_fd_snapshot_id" "$_ir_cpnt_name" "$_ir_cpnt_netns" "$_ir_cpnt_src" \
            "$_ir_cpnt_artifact" "$_ir_cpnt_start_epoch" "$_ir_cpnt_start_mono" \
            "$_ir_cpnt_end_epoch" "$_ir_cpnt_end_mono" "$_ir_cpnt_status" \
            "$_ir_cpnt_bytes" "$_ir_cpnt_limit" "$_ir_cpnt_stderr" "$_ir_cpnt_raw_budget_state" \
            >> "$_ir_cpnt_index"
    done
    ir_record_output "${_ir_cpnt_index#"$IR_ROOT"/}"
    if [ "$_ir_cpnt_present" -eq 0 ]; then
        IR_PRIORITY_NET_RESULT=DENIED
    elif [ "$_ir_cpnt_fail" -gt 0 ] || [ "$_ir_cpnt_raw_budget_unavailable" -gt 0 ]; then
        IR_PRIORITY_NET_RESULT=PARTIAL
    elif [ "$_ir_cpnt_time_bound" -gt 0 ]; then
        IR_PRIORITY_NET_RESULT=BOUNDED_TIME
    elif [ "$_ir_cpnt_byte_bound" -gt 0 ]; then
        IR_PRIORITY_NET_RESULT=BOUNDED_BYTES
    else
        IR_PRIORITY_NET_RESULT=SUCCESS
    fi
    return 0
}

ir_capture_priority_transaction() {
    _ir_cpt_process_id=$1
    _ir_cpt_pid=$2
    _ir_cpt_expected_start=$3
    _ir_cpt_tier=$4
    _ir_cpt_tx=$5
    _ir_cpt_ioc=$6
    IR_PRIORITY_NET_RESULT=UNKNOWN
    IR_PRIORITY_FD_PRE_RESULT=UNKNOWN
    IR_PRIORITY_FD_POST_RESULT=UNKNOWN
    _ir_cpt_dir="$IR_ROOT/01_raw/volatile/priority_transactions/$_ir_cpt_process_id/$_ir_cpt_tx"
    mkdir -p -- "$_ir_cpt_dir" || return 1
    _ir_cpt_pre=$(ir_proc_start_ticks "$_ir_cpt_pid" 2>/dev/null) || return 2
    if [ "$_ir_cpt_pre" != "$_ir_cpt_expected_start" ]; then
        printf '%s\t%s\t%s\t%s\t%s\tCHANGED_BEFORE_TRANSACTION\t0\tUNKNOWN\n' \
            "$_ir_cpt_process_id" "$_ir_cpt_pid" "$_ir_cpt_tx" "$_ir_cpt_expected_start" "$_ir_cpt_pre" \
            >> "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
        return 3
    fi

    for _ir_file in stat status cmdline comm cgroup loginuid sessionid maps smaps_rollup schedstat io limits
    do
        ir_safe_copy_if_readable "/proc/$_ir_cpt_pid/$_ir_file" "$_ir_cpt_dir/${_ir_file}.raw" || :
    done
    if [ "$SENSITIVE" = full ] && { [ "$_ir_cpt_tier" = A ] || [ "$_ir_cpt_ioc" = 1 ]; }; then
        ir_safe_copy_if_readable "/proc/$_ir_cpt_pid/environ" "$IR_ROOT/restricted/volatile/${_ir_cpt_process_id}_${_ir_cpt_tx}_environ.raw" || :
    fi
    ir_capture_proc_links "$_ir_cpt_pid" "$_ir_cpt_dir"
    _ir_sample_rc=0
    if [ "$_ir_cpt_tier" = A ] || [ "$_ir_cpt_ioc" = 1 ]; then
        # Preserve the highest-value executable before descriptor and network
        # enumeration can race process exit or cleanup.
        ir_sample_main_executable "$_ir_cpt_pid" "$_ir_cpt_expected_start" "$_ir_cpt_process_id" "$_ir_cpt_tx" || _ir_sample_rc=$?
    fi
    ir_capture_priority_fd_snapshot "$_ir_cpt_pid" "$_ir_cpt_dir" pre
    _ir_cpt_fd_pre_id=${IR_PRIORITY_FD_SNAPSHOT_ID:-UNKNOWN}
    _ir_cpt_fd_pre_result=${IR_PRIORITY_FD_RESULT:-UNKNOWN}
    IR_PRIORITY_FD_PRE_RESULT=$_ir_cpt_fd_pre_result
    ir_capture_priority_network_tables "$_ir_cpt_pid" "$_ir_cpt_dir" "$_ir_cpt_fd_pre_id"
    ir_capture_priority_fd_snapshot "$_ir_cpt_pid" "$_ir_cpt_dir" post
    _ir_cpt_fd_post_result=${IR_PRIORITY_FD_RESULT:-UNKNOWN}
    IR_PRIORITY_FD_POST_RESULT=$_ir_cpt_fd_post_result
    ir_capture_priority_fdinfo_from_index "$_ir_cpt_pid" "$_ir_cpt_dir" "$_ir_cpt_dir/fd_post_index.tsv"
    if ir_readlink_raw "/proc/$_ir_cpt_pid/ns/net" "$_ir_cpt_dir/link_ns_net_post.raw"; then
        ir_record_output "${_ir_cpt_dir#"$IR_ROOT"/}/link_ns_net_post.raw"
        _ir_cpt_net_pre=''
        _ir_cpt_net_post=''
        IFS= read -r _ir_cpt_net_pre < "$_ir_cpt_dir/link_ns_net.raw" || :
        IFS= read -r _ir_cpt_net_post < "$_ir_cpt_dir/link_ns_net_post.raw" || :
        if [ -n "$_ir_cpt_net_pre" ] && [ -n "$_ir_cpt_net_post" ] && [ "$_ir_cpt_net_pre" != "$_ir_cpt_net_post" ]; then
            # Preserve an already observed acquisition failure.  A namespace
            # change upgrades a clean result to CHANGED; when a byte/time bound
            # also occurred, PARTIAL communicates the compound evidence gap and
            # the per-table index retains the exact bound reason.
            case ${IR_PRIORITY_NET_RESULT:-UNKNOWN} in
                SUCCESS) IR_PRIORITY_NET_RESULT=CHANGED_DURING_READ ;;
                BOUNDED_TIME|BOUNDED_BYTES) IR_PRIORITY_NET_RESULT=PARTIAL ;;
                *) : ;;
            esac
        fi
    fi

    ir_sample_high_risk_mappings "$_ir_cpt_pid" "$_ir_cpt_expected_start" "$_ir_cpt_process_id" "$_ir_cpt_tx" "$_ir_cpt_dir/maps.raw" || {
        _ir_mapping_rc=$?
        [ "$_ir_sample_rc" -ne 0 ] || _ir_sample_rc=$_ir_mapping_rc
    }

    _ir_cpt_post=$(ir_proc_start_ticks "$_ir_cpt_pid" 2>/dev/null) || _ir_cpt_post=0
    if [ "$_ir_cpt_pre" = "$_ir_cpt_post" ]; then
        _ir_cpt_identity=STABLE
    else
        _ir_cpt_identity=CHANGED_DURING_READ
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_cpt_process_id" "$_ir_cpt_pid" "$_ir_cpt_tx" "$_ir_cpt_pre" "$_ir_cpt_post" \
        "$_ir_cpt_identity" "$_ir_sample_rc" "${IR_PRIORITY_NET_RESULT:-UNKNOWN}" >> "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
    [ "$_ir_cpt_identity" = STABLE ] || return 3
    [ "${_ir_sample_rc:-0}" -eq 0 ] || {
        [ "$_ir_sample_rc" -eq 75 ] && return 5
        return 4
    }
    return 0
}

ir_account_priority_transaction_result() {
    _ir_aptr_rc=$1
    case $_ir_aptr_rc in
        0) ;;
        3) _ir_tx_changed=$((_ir_tx_changed + 1)) ;;
        5) _ir_tx_bounded=$((_ir_tx_bounded + 1)) ;;
        *) _ir_tx_error=$((_ir_tx_error + 1)) ;;
    esac
    case ${IR_PRIORITY_NET_RESULT:-UNKNOWN} in
        PARTIAL|DENIED|CHANGED_DURING_READ) _ir_tx_network_partial=$((_ir_tx_network_partial + 1)) ;;
        BOUNDED_BYTES) _ir_tx_network_bytes=$((_ir_tx_network_bytes + 1)) ;;
        BOUNDED_TIME) _ir_tx_network_time=$((_ir_tx_network_time + 1)) ;;
        UNKNOWN) _ir_tx_network_unknown=$((_ir_tx_network_unknown + 1)) ;;
    esac
    case ${IR_PRIORITY_FD_PRE_RESULT:-UNKNOWN}:${IR_PRIORITY_FD_POST_RESULT:-UNKNOWN} in
        *PARTIAL*|*DENIED*|*RACED*) _ir_tx_fd_partial=$((_ir_tx_fd_partial + 1)) ;;
        *BOUNDED_COUNT*) _ir_tx_fd_bounded=$((_ir_tx_fd_bounded + 1)) ;;
        *UNKNOWN*) _ir_tx_fd_unknown=$((_ir_tx_fd_unknown + 1)) ;;
    esac
}

module_priority_process_transactions() {
    printf 'process_id\tpid\ttransaction_id\tstart_ticks_pre\tstart_ticks_post\tidentity_state\tsample_result\tnetwork_result\n' \
        > "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
    printf 'mapping_id\tprocess_id\taddress_range\tperms\tdev\tinode\tmapping_kind\tlabel_hex\tlocator_raw_ref\n' \
        > "$IR_ROOT/01_raw/volatile/mapping_observations.tsv"
    printf 'source_id\tprocess_id\tsource_kind\tlocator_raw_ref\tsha256\tbytes\tcompleteness\tcopy_state\tbinding_id\n' \
        > "$IR_ROOT/03_samples/sample_sources.tsv"
    printf 'source_id\tstage\trealtime_epoch\tmonotonic_ns\tstate\tartifact_ref\tsha256\tbytes\n' \
        > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
    printf 'binding_id\tprocess_id\tobject_kind\tsha256\tcompleteness\tidentity_state\n' \
        > "$IR_ROOT/03_samples/content_bindings.tsv"
    printf 'source_id\tpre_provider\tpre_strength\tpost_provider\tpost_strength\tidentity_state\n' \
        > "$IR_ROOT/03_samples/source_identities.tsv"

    _ir_tx_count=0
    _ir_tx_changed=0
    _ir_tx_bounded=0
    _ir_tx_error=0
    _ir_tx_network_partial=0
    _ir_tx_network_bytes=0
    _ir_tx_network_time=0
    _ir_tx_network_unknown=0
    _ir_tx_fd_partial=0
    _ir_tx_fd_bounded=0
    _ir_tx_fd_unknown=0
    IR_PRIORITY_NET_BYTES_USED=0
    while IFS="$IR_TAB" read -r _ir_candidate_id _ir_process_id _ir_pid _ir_start _ir_tier _ir_deleted _ir_temp _ir_memfd _ir_map_deleted _ir_map_memfd _ir_map_rwx _ir_ioc
    do
        [ "$_ir_candidate_id" = candidate_id ] && continue
        [ -n "$_ir_candidate_id" ] || continue
        if ir_action_time_exceeded || ir_global_time_exceeded; then
            ir_set_action_status BOUNDED_TIME PRIORITY_TRANSACTION_DEADLINE
            break
        fi
        _ir_tx_count=$((_ir_tx_count + 1))
        ir_capture_priority_transaction "$_ir_process_id" "$_ir_pid" "$_ir_start" "$_ir_tier" tx1 "$_ir_ioc"
        _ir_rc=$?
        ir_account_priority_transaction_result "$_ir_rc"
    done < "$IR_ROOT/02_host_advisory/candidates.tsv"

    # Give every selected candidate its first transaction before spending a
    # second transaction on Tier-A stability. This keeps early Tier-A entries
    # from consuming the network/sample envelope ahead of later candidates.
    if [ -z "$IR_ACTION_STATUS" ]; then
        while IFS="$IR_TAB" read -r _ir_candidate_id _ir_process_id _ir_pid _ir_start _ir_tier _ir_deleted _ir_temp _ir_memfd _ir_map_deleted _ir_map_memfd _ir_map_rwx _ir_ioc
        do
            [ "$_ir_candidate_id" = candidate_id ] && continue
            [ "$_ir_tier" = A ] || continue
            if ir_action_time_exceeded || ir_global_time_exceeded; then
                ir_set_action_status BOUNDED_TIME PRIORITY_TRANSACTION_DEADLINE
                break
            fi
            _ir_tx_count=$((_ir_tx_count + 1))
            ir_capture_priority_transaction "$_ir_process_id" "$_ir_pid" "$_ir_start" "$_ir_tier" tx2 "$_ir_ioc"
            _ir_rc=$?
            ir_account_priority_transaction_result "$_ir_rc"
        done < "$IR_ROOT/02_host_advisory/candidates.tsv"
    fi

    ir_record_output 02_host_advisory/priority_transactions.tsv
    ir_record_output 01_raw/volatile/mapping_observations.tsv
    ir_record_output 03_samples/sample_sources.tsv
    ir_record_output 03_samples/sample_lifecycle.tsv
    ir_record_output 03_samples/content_bindings.tsv
    ir_record_output 03_samples/source_identities.tsv

    if [ -n "$IR_ACTION_STATUS" ]; then
        :
    elif [ "$_ir_tx_count" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED CANDIDATE_COUNT_ZERO
    elif [ "$_ir_tx_error" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_PRIORITY_TRANSACTIONS_FAILED
    elif [ "$_ir_tx_fd_partial" -gt 0 ] || [ "$_ir_tx_fd_unknown" -gt 0 ]; then
        ir_set_action_status PARTIAL PRIORITY_FD_CAPTURE_FAILED
    elif [ "$_ir_tx_network_partial" -gt 0 ] || [ "$_ir_tx_network_unknown" -gt 0 ]; then
        ir_set_action_status PARTIAL PRIORITY_NETWORK_CAPTURE_FAILED
    elif [ "$_ir_tx_changed" -gt 0 ]; then
        ir_set_action_status CHANGED_DURING_READ PROCESS_IDENTITY_CHANGED
    elif [ "$_ir_tx_bounded" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES PRIORITY_SAMPLE_BOUNDED
    elif [ "$_ir_tx_network_time" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME PRIORITY_NETWORK_BOUNDED
    elif [ "$_ir_tx_network_bytes" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES PRIORITY_NETWORK_BOUNDED
    elif [ "$_ir_tx_fd_bounded" -gt 0 ] || [ "${IR_TRANSACTION_BOUNDED:-0}" -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT FD_LIMIT_REACHED
    else
        ir_set_action_status SUCCESS PRIORITY_TRANSACTIONS_COMPLETE
    fi
    printf 'transactions=%s changed=%s bounded=%s errors=%s network_partial=%s network_time=%s network_bytes=%s network_unknown=%s fd_partial=%s fd_bounded=%s fd_unknown=%s samples=%s\n' \
        "$_ir_tx_count" "$_ir_tx_changed" "$_ir_tx_bounded" "$_ir_tx_error" \
        "$_ir_tx_network_partial" "$_ir_tx_network_time" "$_ir_tx_network_bytes" "$_ir_tx_network_unknown" \
        "$_ir_tx_fd_partial" "$_ir_tx_fd_bounded" "$_ir_tx_fd_unknown" "${IR_SAMPLE_COMPLETE_COUNT:-0}"
    [ "$_ir_tx_error" -eq 0 ] && [ "$_ir_tx_network_partial" -eq 0 ] && [ "$_ir_tx_network_unknown" -eq 0 ] \
        && [ "$_ir_tx_fd_partial" -eq 0 ] && [ "$_ir_tx_fd_unknown" -eq 0 ]
}

# END collector/modules/transactions.sh

# BEGIN collector/modules/kernel.sh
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

# END collector/modules/kernel.sh

# BEGIN collector/modules/accounts.sh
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

# END collector/modules/accounts.sh

# BEGIN collector/modules/persistence.sh
# Persistence acquisition is object-oriented: every encountered object receives
# an immutable locator, metadata, a selection outcome, and (when selected) its
# own bounded representation. Object content is never reused from metadata
# identity alone. Successfully acquired strong source roots may be recorded as
# path aliases and skipped as duplicate namespaces. No threat keywords or
# product names are used.

ir_persistence_limits() {
    case $PROFILE in
        quick)
            IR_PERSIST_SOURCE_TIMEOUT=20
            IR_PERSIST_SOURCE_COUNT_LIMIT=2000
            IR_PERSIST_SOURCE_BYTE_LIMIT=4194304
            ;;
        standard)
            IR_PERSIST_SOURCE_TIMEOUT=45
            IR_PERSIST_SOURCE_COUNT_LIMIT=10000
            IR_PERSIST_SOURCE_BYTE_LIMIT=16777216
            ;;
        extended)
            IR_PERSIST_SOURCE_TIMEOUT=120
            IR_PERSIST_SOURCE_COUNT_LIMIT=40000
            IR_PERSIST_SOURCE_BYTE_LIMIT=67108864
            ;;
        *)
            IR_PERSIST_SOURCE_TIMEOUT=45
            IR_PERSIST_SOURCE_COUNT_LIMIT=10000
            IR_PERSIST_SOURCE_BYTE_LIMIT=16777216
            ;;
    esac
    if ir_is_uint "${PERSISTENCE_SOURCE_TIMEOUT_SEC-}" && [ "$PERSISTENCE_SOURCE_TIMEOUT_SEC" -gt 0 ]; then
        IR_PERSIST_SOURCE_TIMEOUT=$PERSISTENCE_SOURCE_TIMEOUT_SEC
    fi
    if ir_is_uint "${MAX_PERSISTENCE_OBJECTS_PER_SOURCE-}" && [ "$MAX_PERSISTENCE_OBJECTS_PER_SOURCE" -gt 0 ]; then
        IR_PERSIST_SOURCE_COUNT_LIMIT=$MAX_PERSISTENCE_OBJECTS_PER_SOURCE
    fi
    if ir_is_uint "${MAX_PERSISTENCE_BYTES_PER_SOURCE-}" && [ "$MAX_PERSISTENCE_BYTES_PER_SOURCE" -gt 0 ]; then
        IR_PERSIST_SOURCE_BYTE_LIMIT=$MAX_PERSISTENCE_BYTES_PER_SOURCE
    fi
    [ "$IR_PERSIST_SOURCE_BYTE_LIMIT" -le "$MAX_PERSISTENCE_TREE_BYTES" ] || \
        IR_PERSIST_SOURCE_BYTE_LIMIT=$MAX_PERSISTENCE_TREE_BYTES
}

ir_write_persistence_helper() {
    _ir_ph_path=$1
    # This helper is collector code, not host evidence.  It exists only while
    # the action runs, allowing find -print0/xargs -0 to pass arbitrary path
    # bytes safely to a POSIX shell process.
    apply_umask=${IR_UMASK:-077}
    umask "$apply_umask"
    cat > "$_ir_ph_path" <<'IR_PERSISTENCE_HELPER'
#!/bin/sh
set -u
[ "$#" -eq 12 ] || exit 64
source_id=$1
out_dir=$2
object_index=$3
artifact_list=$4
source_state=$5
global_state=$6
max_objects=$7
source_budget=$8
global_budget=$9
shift 9
max_file_bytes=$1
sensitive=$2
source_path=$3

portable_identity() {
    pi_path=$1
    pi_follow=$2
    pi_value=''
    if command -v stat >/dev/null 2>&1; then
        if [ "$pi_follow" = 1 ]; then
            pi_value=$(stat -Lc '%d:%i:%s:%Y:%f' -- "$pi_path" 2>/dev/null) || \
                pi_value=$(stat -L -c '%d:%i:%s:%Y:%f' "$pi_path" 2>/dev/null) || pi_value=''
        else
            pi_value=$(stat -c '%d:%i:%s:%Y:%f' -- "$pi_path" 2>/dev/null) || \
                pi_value=$(stat -c '%d:%i:%s:%Y:%f' "$pi_path" 2>/dev/null) || pi_value=''
        fi
        if [ -n "$pi_value" ]; then
            pi_saved_ifs=$IFS
            IFS=:
            set -- $pi_value
            IFS=$pi_saved_ifs
            if [ "$#" -eq 5 ]; then
                pi_valid=1
                case ${1-} in ''|*[!0-9]*) pi_valid=0 ;; esac
                case ${2-} in ''|*[!0-9]*) pi_valid=0 ;; esac
                case ${3-} in ''|*[!0-9]*) pi_valid=0 ;; esac
                case ${4-} in ''|*[!0-9-]*) pi_valid=0 ;; esac
                case ${5-} in ''|*[!0-9A-Fa-f]*) pi_valid=0 ;; esac
                if [ "$pi_valid" -eq 1 ]; then
                    printf 'GNU_STAT_FORMAT|STRONG|%s:GNU_STAT_FORMAT:STRONG:NONE\n' "$pi_value"
                    return 0
                fi
            fi
        fi
    fi
    pi_line=''
    if command -v ls >/dev/null 2>&1; then
        if [ "$pi_follow" = 1 ]; then
            pi_line=$(LC_ALL=C ls -Llnid -- "$pi_path" 2>/dev/null) || \
                pi_line=$(LC_ALL=C ls -Llnid "$pi_path" 2>/dev/null) || pi_line=''
        else
            pi_line=$(LC_ALL=C ls -lnid -- "$pi_path" 2>/dev/null) || \
                pi_line=$(LC_ALL=C ls -lnid "$pi_path" 2>/dev/null) || pi_line=''
        fi
    fi
    if [ -n "$pi_line" ]; then
        set -- $pi_line
        pi_inode=${1:-UNKNOWN}
        pi_size=${6:-UNKNOWN}
        case $pi_inode:$pi_size in
            *[!0-9:]*) ;;
            *)
                printf 'LS_LNI|WEAK|UNKNOWN:%s:%s:UNKNOWN:UNKNOWN:LS_LNI:WEAK:NONE\n' \
                    "$pi_inode" "$pi_size"
                return 0
                ;;
        esac
    fi
    if [ -f "$pi_path" ] && [ -r "$pi_path" ] && command -v wc >/dev/null 2>&1; then
        pi_size=$(wc -c < "$pi_path" 2>/dev/null) || pi_size=''
        case $pi_size in
            ''|*[!0-9]*) ;;
            *)
                printf 'WC_C|WEAK|UNKNOWN:UNKNOWN:%s:UNKNOWN:UNKNOWN:WC_C:WEAK:NONE\n' "$pi_size"
                return 0
            ;;
        esac
    fi
    if [ -f "$pi_path" ] && [ -r "$pi_path" ] && command -v cksum >/dev/null 2>&1; then
        pi_cksum=$(cksum "$pi_path" 2>/dev/null) || pi_cksum=''
        set -- $pi_cksum
        pi_size=${2:-UNKNOWN}
        case $pi_size in
            ''|*[!0-9]*) ;;
            *)
                printf 'CKSUM_LENGTH|WEAK|UNKNOWN:UNKNOWN:%s:UNKNOWN:UNKNOWN:CKSUM_LENGTH:WEAK:NONE\n' "$pi_size"
                return 0
                ;;
        esac
    fi
    if [ -r "$pi_path" ]; then
        printf 'READABLE_ONLY|LOCATOR_ONLY|UNKNOWN:UNKNOWN:UNKNOWN:UNKNOWN:UNKNOWN:READABLE_ONLY:LOCATOR_ONLY:NONE\n'
        return 0
    fi
    return 1
}

file_bytes() {
    fb_path=$1
    fb_record=$(portable_identity "$fb_path" 1 2>/dev/null) || fb_record=''
    if [ -n "$fb_record" ]; then
        fb_saved_ifs=$IFS
        IFS='|'
        set -- $fb_record
        IFS=$fb_saved_ifs
        fb_identity=${3:-UNAVAILABLE}
        fb_saved_ifs=$IFS
        IFS=:
        set -- $fb_identity
        IFS=$fb_saved_ifs
        fb_size=${3:-UNKNOWN}
        case $fb_size in ''|*[!0-9]*) ;; *) printf '%s\n' "$fb_size"; return 0 ;; esac
    fi
    if command -v wc >/dev/null 2>&1; then
        fb_size=$(wc -c < "$fb_path" 2>/dev/null) || fb_size=''
        case $fb_size in ''|*[!0-9]*) ;; *) printf '%s\n' "$fb_size"; return 0 ;; esac
    fi
    if command -v cksum >/dev/null 2>&1; then
        fb_cksum=$(cksum "$fb_path" 2>/dev/null) || fb_cksum=''
        set -- $fb_cksum
        fb_size=${2:-UNKNOWN}
        case $fb_size in ''|*[!0-9]*) ;; *) printf '%s\n' "$fb_size"; return 0 ;; esac
    fi
    return 1
}

copy_prefix_exact() {
    cpe_source=$1
    cpe_destination=$2
    cpe_bytes=$3
    case $cpe_bytes in ''|*[!0-9]*) return 2 ;; esac
    if [ "$cpe_bytes" -eq 0 ]; then
        : > "$cpe_destination"
        return $?
    fi
    if command -v head >/dev/null 2>&1; then
        if head -c "$cpe_bytes" "$cpe_source" > "$cpe_destination" 2>/dev/null; then
            return 0
        fi
        rm -f "$cpe_destination" 2>/dev/null || :
    fi
    if command -v dd >/dev/null 2>&1; then
        dd if="$cpe_source" of="$cpe_destination" bs="$cpe_bytes" count=1 2>/dev/null
        return $?
    fi
    return 127
}

copy_tail_exact() {
    cte_source=$1
    cte_destination=$2
    cte_size=$3
    cte_bytes=$4
    case $cte_size:$cte_bytes in *[!0-9:]*) return 2 ;; esac
    if [ "$cte_bytes" -eq 0 ]; then
        : > "$cte_destination"
        return $?
    fi
    if command -v tail >/dev/null 2>&1; then
        if tail -c "$cte_bytes" "$cte_source" > "$cte_destination" 2>/dev/null; then
            return 0
        fi
        rm -f "$cte_destination" 2>/dev/null || :
    fi
    if command -v dd >/dev/null 2>&1; then
        cte_skip=$((cte_size - cte_bytes))
        [ "$cte_skip" -ge 0 ] || cte_skip=0
        dd if="$cte_source" of="$cte_destination" bs=1 skip="$cte_skip" count="$cte_bytes" 2>/dev/null
        return $?
    fi
    return 127
}

path_hex=UNAVAILABLE
if command -v od >/dev/null 2>&1; then
    path_hex=$(printf '%s' "$source_path" | od -An -v -tx1 2>/dev/null | tr -d ' \n') || path_hex=UNAVAILABLE
fi

source_count=0
source_bytes=0
source_selected=0
source_omitted=0
if [ -r "$source_state" ]; then
    IFS=' ' read -r source_count source_bytes source_selected source_omitted < "$source_state" || :
fi
global_count=0
global_bytes=0
global_selected=0
global_omitted=0
if [ -r "$global_state" ]; then
    IFS=' ' read -r global_count global_bytes global_selected global_omitted < "$global_state" || :
fi
case $source_count in ''|*[!0-9]*) source_count=0 ;; esac
case $source_bytes in ''|*[!0-9]*) source_bytes=0 ;; esac
case $source_selected in ''|*[!0-9]*) source_selected=0 ;; esac
case $source_omitted in ''|*[!0-9]*) source_omitted=0 ;; esac
case $global_count in ''|*[!0-9]*) global_count=0 ;; esac
case $global_bytes in ''|*[!0-9]*) global_bytes=0 ;; esac
case $global_selected in ''|*[!0-9]*) global_selected=0 ;; esac
case $global_omitted in ''|*[!0-9]*) global_omitted=0 ;; esac

source_count=$((source_count + 1))
global_count=$((global_count + 1))
object_id=$(printf '%s_obj_%08d' "$source_id" "$source_count")
locator="$out_dir/${object_id}.path.raw"
printf '%s' "$source_path" > "$locator" 2>/dev/null || exit 74
locator_ref="01_raw/persistence/objects/${object_id}.path.raw"
printf '%s\n' "$locator_ref" >> "$artifact_list" || exit 74

object_type=OTHER
if [ -L "$source_path" ]; then
    object_type=SYMLINK
elif [ -f "$source_path" ]; then
    object_type=REGULAR_FILE
elif [ -d "$source_path" ]; then
    object_type=DIRECTORY
elif [ -p "$source_path" ]; then
    object_type=FIFO
elif [ -S "$source_path" ] 2>/dev/null; then
    object_type=SOCKET
elif [ -b "$source_path" ]; then
    object_type=BLOCK_DEVICE
elif [ -c "$source_path" ]; then
    object_type=CHAR_DEVICE
fi

identity=UNAVAILABLE
identity_provider=NONE
identity_strength=UNAVAILABLE
identity_record=$(portable_identity "$source_path" 0 2>/dev/null) || identity_record=''
if [ -n "$identity_record" ]; then
    old_ifs=$IFS
    IFS='|'
    set -- $identity_record
    IFS=$old_ifs
    identity_provider=${1:-NONE}
    identity_strength=${2:-UNAVAILABLE}
    identity=${3:-UNAVAILABLE}
fi
size=UNKNOWN
size_known=0
if [ "$identity" != UNAVAILABLE ]; then
    old_ifs=$IFS
    IFS=:
    set -- $identity
    IFS=$old_ifs
    size=${3:-UNKNOWN}
fi
case $size in ''|*[!0-9]*) size=UNKNOWN ;; *) size_known=1 ;; esac

decision=INVENTORY_ONLY_NONREGULAR
status=SUCCESS
representation=METADATA_ONLY
artifact_refs=$locator_ref
target_ref=NONE
gap_reason=NONE

if [ "$object_type" = SYMLINK ]; then
    target="$out_dir/${object_id}.symlink_target.raw"
    symlink_target_state=FAILED
    if command -v readlink >/dev/null 2>&1; then
        if readlink -n -- "$source_path" > "$target" 2>/dev/null || \
           readlink -n "$source_path" > "$target" 2>/dev/null; then
            symlink_target_state=RAW
        elif readlink -- "$source_path" > "$target" 2>/dev/null || \
             readlink "$source_path" > "$target" 2>/dev/null; then
            symlink_target_state=LINE_TERMINATED
        fi
    fi
    if [ "$symlink_target_state" != FAILED ]; then
        target_ref="01_raw/persistence/objects/${object_id}.symlink_target.raw"
        artifact_refs="${artifact_refs},${target_ref}"
        printf '%s\n' "$target_ref" >> "$artifact_list" || exit 74
        decision=SELECTED_SYMLINK_TARGET
        representation=SYMLINK_TARGET
        if [ "$symlink_target_state" = LINE_TERMINATED ]; then
            status=PARTIAL
            representation=SYMLINK_TARGET_LINE_TERMINATED
            gap_reason=READLINK_RAW_MODE_UNAVAILABLE
        fi
    else
        status=PARTIAL
        gap_reason=READLINK_FAILED
    fi
elif [ "$object_type" = REGULAR_FILE ]; then
    decision=SELECTED_CONTENT
    if [ "$sensitive" = metadata ]; then
        decision=NOT_SELECTED_SENSITIVE_METADATA_POLICY
        status=SUCCESS
        representation=METADATA_ONLY_BY_POLICY
        gap_reason=POLICY_METADATA_ONLY
        source_omitted=$((source_omitted + 1))
        global_omitted=$((global_omitted + 1))
    elif [ "$source_count" -gt "$max_objects" ]; then
        decision=NOT_SELECTED_SOURCE_OBJECT_LIMIT
        status=BOUNDED_COUNT
        representation=INVENTORY_ONLY
        gap_reason=SOURCE_OBJECT_LIMIT
        source_omitted=$((source_omitted + 1))
        global_omitted=$((global_omitted + 1))
    elif [ "$size_known" -ne 1 ]; then
        decision=NOT_SELECTED_SIZE_UNAVAILABLE
        status=PARTIAL
        representation=INVENTORY_ONLY
        gap_reason=SAFE_COPY_BOUND_UNAVAILABLE
        source_omitted=$((source_omitted + 1))
        global_omitted=$((global_omitted + 1))
    else
        desired=$size
        representation=COMPLETE
        if [ "$desired" -gt "$max_file_bytes" ]; then
            desired=$max_file_bytes
            representation=HEAD_TAIL
        fi
        if [ $((source_bytes + desired)) -gt "$source_budget" ]; then
            decision=NOT_SELECTED_SOURCE_BYTE_LIMIT
            status=BOUNDED_BYTES
            representation=INVENTORY_ONLY
            gap_reason=SOURCE_BYTE_LIMIT
            source_omitted=$((source_omitted + 1))
            global_omitted=$((global_omitted + 1))
        elif [ $((global_bytes + desired)) -gt "$global_budget" ]; then
            decision=NOT_SELECTED_ACTION_BYTE_LIMIT
            status=BOUNDED_BYTES
            representation=INVENTORY_ONLY
            gap_reason=ACTION_BYTE_LIMIT
            source_omitted=$((source_omitted + 1))
            global_omitted=$((global_omitted + 1))
        elif [ "$representation" = COMPLETE ]; then
            content="$out_dir/${object_id}.content.raw"
            if copy_prefix_exact "$source_path" "$content" "$size"; then
                actual=$(file_bytes "$content" 2>/dev/null) || actual=UNKNOWN
            else
                actual=$(file_bytes "$content" 2>/dev/null) || actual=UNKNOWN
                status=PARTIAL
                representation=PARTIAL_CONTENT
                gap_reason=CONTENT_READ_FAILED
            fi
            case $actual in ''|*[!0-9]*) actual=UNKNOWN ;; esac
            if [ "$actual" != UNKNOWN ]; then
                content_ref="01_raw/persistence/objects/${object_id}.content.raw"
                artifact_refs="${artifact_refs},${content_ref}"
                printf '%s\n' "$content_ref" >> "$artifact_list" || exit 74
                source_bytes=$((source_bytes + actual))
                global_bytes=$((global_bytes + actual))
                source_selected=$((source_selected + 1))
                global_selected=$((global_selected + 1))
                if [ "$actual" -ne "$size" ]; then
                    status=PARTIAL
                    representation=PARTIAL_CONTENT
                    gap_reason=CONTENT_SIZE_MISMATCH
                fi
            else
                rm -f "$content" 2>/dev/null || :
                status=PARTIAL
                representation=INVENTORY_ONLY
                gap_reason=CAPTURED_SIZE_UNAVAILABLE
                source_omitted=$((source_omitted + 1))
                global_omitted=$((global_omitted + 1))
            fi
        else
            prefix_bytes=$((max_file_bytes / 2))
            tail_bytes=$((max_file_bytes - prefix_bytes))
            prefix="$out_dir/${object_id}.prefix.raw"
            tail="$out_dir/${object_id}.tail.raw"
            if copy_prefix_exact "$source_path" "$prefix" "$prefix_bytes" && \
               copy_tail_exact "$source_path" "$tail" "$size" "$tail_bytes"; then
                prefix_ref="01_raw/persistence/objects/${object_id}.prefix.raw"
                tail_ref="01_raw/persistence/objects/${object_id}.tail.raw"
                artifact_refs="${artifact_refs},${prefix_ref},${tail_ref}"
                printf '%s\n%s\n' "$prefix_ref" "$tail_ref" >> "$artifact_list" || exit 74
                actual_prefix=$(file_bytes "$prefix" 2>/dev/null) || actual_prefix=UNKNOWN
                actual_tail=$(file_bytes "$tail" 2>/dev/null) || actual_tail=UNKNOWN
                case $actual_prefix:$actual_tail in
                    *[!0-9:]*) actual=UNKNOWN ;;
                    *) actual=$((actual_prefix + actual_tail)) ;;
                esac
                if [ "$actual" = UNKNOWN ]; then
                    status=PARTIAL
                    representation=PARTIAL_HEAD_TAIL
                    gap_reason=CAPTURED_SIZE_UNAVAILABLE
                    source_omitted=$((source_omitted + 1))
                    global_omitted=$((global_omitted + 1))
                    actual=0
                elif [ "$actual" -ne "$max_file_bytes" ]; then
                    status=PARTIAL
                    representation=PARTIAL_HEAD_TAIL
                    gap_reason=SEGMENT_SIZE_MISMATCH
                    source_omitted=$((source_omitted + 1))
                    global_omitted=$((global_omitted + 1))
                else
                    status=BOUNDED_BYTES
                    gap_reason=SOURCE_EXCEEDS_PER_FILE_LIMIT
                fi
                source_bytes=$((source_bytes + actual))
                global_bytes=$((global_bytes + actual))
                source_selected=$((source_selected + 1))
                global_selected=$((global_selected + 1))
            else
                rm -f "$prefix" "$tail" 2>/dev/null || :
                status=PARTIAL
                representation=INVENTORY_ONLY
                gap_reason=SEGMENT_READ_FAILED
                source_omitted=$((source_omitted + 1))
                global_omitted=$((global_omitted + 1))
            fi
        fi
    fi
fi

post_identity=UNAVAILABLE
post_record=$(portable_identity "$source_path" 0 2>/dev/null) || post_record=''
if [ -n "$post_record" ]; then
    old_ifs=$IFS
    IFS='|'
    set -- $post_record
    IFS=$old_ifs
    post_identity=${3:-UNAVAILABLE}
fi
if [ "$identity" != UNAVAILABLE ]; then
    if [ "$post_identity" = UNAVAILABLE ]; then
        status=PARTIAL
        gap_reason=POST_IDENTITY_UNAVAILABLE
    elif [ "$post_identity" != "$identity" ]; then
        status=CHANGED_DURING_READ
        gap_reason=SOURCE_IDENTITY_CHANGED
    fi
fi
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$object_id" "$source_id" "$object_type" "$path_hex" "$locator_ref" \
    "$identity" "$post_identity" "$identity_provider" "$identity_strength" \
    "$decision" "$status" "$representation" \
    "$target_ref" "$artifact_refs" "$gap_reason" >> "$object_index" || exit 74

tmp_state="${source_state}.tmp.$$"
printf '%s %s %s %s\n' "$source_count" "$source_bytes" "$source_selected" "$source_omitted" > "$tmp_state" && \
    mv "$tmp_state" "$source_state" || exit 74
tmp_state="${global_state}.tmp.$$"
printf '%s %s %s %s\n' "$global_count" "$global_bytes" "$global_selected" "$global_omitted" > "$tmp_state" && \
    mv "$tmp_state" "$global_state" || exit 74
exit 0
IR_PERSISTENCE_HELPER
    chmod 700 "$_ir_ph_path" 2>/dev/null || return 1
}

ir_persistence_collect_source() {
    _ir_ps_path=$1
    _ir_ps_class=$2
    [ -e "$_ir_ps_path" ] || [ -L "$_ir_ps_path" ] || return 0
    _ir_ps_hex=$(ir_path_hex "$_ir_ps_path" 2>/dev/null) || _ir_ps_hex=UNAVAILABLE
    _ir_ps_key=$_ir_ps_hex
    [ "$_ir_ps_key" != UNAVAILABLE ] || _ir_ps_key="UNAVAILABLE_${_ir_persist_index}"
    case "$_ir_persist_seen" in *"|$_ir_ps_key|"*) return 0 ;; esac
    _ir_persist_seen="${_ir_persist_seen}${_ir_ps_key}|"
    _ir_persist_index=$((_ir_persist_index + 1))
    _ir_ps_id="persist_${_ir_persist_index}"
    _ir_ps_identity=$(ir_stat_identity "$_ir_ps_path" 2>/dev/null) || _ir_ps_identity=UNAVAILABLE
    _ir_ps_identity_strength=UNAVAILABLE
    if [ "$_ir_ps_identity" != UNAVAILABLE ] && ir_identity_decode "$_ir_ps_identity"; then
        _ir_ps_identity_strength=$IR_IDENTITY_STRENGTH
    else
        _ir_ps_identity=UNAVAILABLE
    fi
    _ir_ps_locator="$IR_ROOT/01_raw/persistence/${_ir_ps_id}.source_path.raw"
    if ! printf '%s' "$_ir_ps_path" > "$_ir_ps_locator"; then
        _ir_persist_fail=$((_ir_persist_fail + 1))
        return 1
    fi
    ir_record_output "${_ir_ps_locator#"$IR_ROOT"/}"
    _ir_ps_relation=INDEPENDENT_IDENTITY_UNAVAILABLE
    _ir_ps_canonical_id=$_ir_ps_id
    case $_ir_ps_identity_strength in
        STRONG|CONTENT_STRONG)
            _ir_ps_relation=CANONICAL_SOURCE
            while IFS="$IR_TAB" read -r _ir_ps_known_id _ir_ps_known_identity
            do
                [ "$_ir_ps_known_id" != canonical_source_id ] || continue
                if [ "$_ir_ps_known_identity" = "$_ir_ps_identity" ]; then
                    _ir_ps_canonical_id=$_ir_ps_known_id
                    _ir_ps_relation=STRONG_IDENTITY_ALIAS
                    break
                fi
            done < "$_ir_persist_source_identity_index"
            ;;
        WEAK|LOCATOR_ONLY) _ir_ps_relation=INDEPENDENT_WEAK_IDENTITY ;;
    esac
    if [ "$_ir_ps_relation" = STRONG_IDENTITY_ALIAS ]; then
        if ! printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_ps_id" "$_ir_ps_class" "$_ir_ps_hex" "${_ir_ps_locator#"$IR_ROOT"/}" \
            "$_ir_ps_identity" "$_ir_ps_identity_strength" "$_ir_ps_relation" "$_ir_ps_canonical_id" \
            "ALIAS_SOURCE_SKIPPED" 0 0 0 SUCCESS ALIAS_SOURCE_SKIPPED \
            "01_raw/persistence/object_index.tsv" \
            >> "$IR_ROOT/01_raw/persistence/source_index.tsv"; then
            _ir_persist_fail=$((_ir_persist_fail + 1))
            return 1
        fi
        _ir_persist_aliases=$((_ir_persist_aliases + 1))
        _ir_persist_ok=$((_ir_persist_ok + 1))
        return 0
    fi
    _ir_ps_state="$IR_ROOT/99_diagnostics/${_ir_ps_id}.state.raw"
    printf '0 0 0 0\n' > "$_ir_ps_state"
    _ir_ps_stdout="$IR_ROOT/99_diagnostics/${_ir_ps_id}.enumerator.stdout.raw"
    _ir_ps_stderr="$IR_ROOT/99_diagnostics/${_ir_ps_id}.enumerator.stderr.raw"
    _ir_ps_find_status="$IR_ROOT/99_diagnostics/${_ir_ps_id}.find_status.raw"
    _ir_ps_budget_state=AVAILABLE
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" != 1 ]; then
        _ir_ps_global_budget=$MAX_PERSISTENCE_TREE_BYTES
    elif ir_remaining_evidence_budget >/dev/null 2>&1; then
        _ir_ps_global_budget=${IR_EVIDENCE_REMAINING_BYTES:-0}
    else
        _ir_ps_global_budget=0
        _ir_ps_budget_state=UNAVAILABLE
    fi
    _ir_ps_source_budget=$IR_PERSIST_SOURCE_BYTE_LIMIT
    [ "$_ir_ps_source_budget" -le "$_ir_ps_global_budget" ] || \
        _ir_ps_source_budget=$_ir_ps_global_budget

    if [ -d "$_ir_ps_path" ]; then
        if command -v find >/dev/null 2>&1 && command -v xargs >/dev/null 2>&1 && \
           find "$_ir_ps_path" -maxdepth 0 -print0 >/dev/null 2>&1 && \
           printf '' | xargs -0 -r true >/dev/null 2>&1; then
            ir_run_bounded_command "$IR_PERSIST_SOURCE_TIMEOUT" 1048576 "$_ir_ps_stdout" "$_ir_ps_stderr" \
                sh -c '
                    root=$1
                    helper=$2
                    source_id=$3
                    out_dir=$4
                    object_index=$5
                    artifact_list=$6
                    source_state=$7
                    global_state=$8
                    max_objects=$9
                    shift 9
                    source_budget=$1
                    global_budget=$2
                    max_file=$3
                    sensitive=$4
                    find_status=$5
                    { find "$root" -xdev -print0; printf "%s\n" "$?" > "$find_status"; } | \
                        xargs -0 -r -n 1 "$helper" \
                        "$source_id" "$out_dir" "$object_index" "$artifact_list" \
                        "$source_state" "$global_state" "$max_objects" "$source_budget" \
                        "$global_budget" "$max_file" "$sensitive"
                    xargs_rc=$?
                    find_rc=1
                    IFS= read -r find_rc < "$find_status" || find_rc=1
                    case $find_rc in 0) ;; *) exit 126 ;; esac
                    exit "$xargs_rc"
                ' sh "$_ir_ps_path" "$_ir_persist_helper" "$_ir_ps_id" \
                "$IR_ROOT/01_raw/persistence/objects" "$_ir_persist_object_index" \
                "$_ir_persist_artifact_list" "$_ir_ps_state" "$_ir_persist_global_state" \
                "$IR_PERSIST_SOURCE_COUNT_LIMIT" "$_ir_ps_source_budget" \
                "$_ir_ps_global_budget" "$MAX_CONFIG_FILE_BYTES" "$SENSITIVE" \
                "$_ir_ps_find_status"
            _ir_ps_rc=$?
            _ir_ps_enumerator=FIND_PRINT0_XARGS0
        else
            "$_ir_persist_helper" "$_ir_ps_id" \
                "$IR_ROOT/01_raw/persistence/objects" "$_ir_persist_object_index" \
                "$_ir_persist_artifact_list" "$_ir_ps_state" "$_ir_persist_global_state" \
                "$IR_PERSIST_SOURCE_COUNT_LIMIT" "$_ir_ps_source_budget" \
                "$_ir_ps_global_budget" "$MAX_CONFIG_FILE_BYTES" "$SENSITIVE" \
                "$_ir_ps_path" \
                > "$_ir_ps_stdout" 2> "$_ir_ps_stderr"
            _ir_ps_rc=$?
            _ir_ps_enumerator=ROOT_OBJECT_ONLY_NO_NUL_PIPELINE
            [ "$_ir_ps_rc" -ne 0 ] || _ir_ps_rc=127
        fi
    else
        "$_ir_persist_helper" "$_ir_ps_id" \
            "$IR_ROOT/01_raw/persistence/objects" "$_ir_persist_object_index" \
            "$_ir_persist_artifact_list" "$_ir_ps_state" "$_ir_persist_global_state" \
            "$IR_PERSIST_SOURCE_COUNT_LIMIT" "$_ir_ps_source_budget" \
            "$_ir_ps_global_budget" "$MAX_CONFIG_FILE_BYTES" "$SENSITIVE" \
            "$_ir_ps_path" \
            > "$_ir_ps_stdout" 2> "$_ir_ps_stderr"
        _ir_ps_rc=$?
        _ir_ps_enumerator=EXACT_OBJECT
    fi
    rm -f -- "$_ir_ps_find_status" 2>/dev/null || :
    [ -s "$_ir_ps_stdout" ] && ir_record_output "${_ir_ps_stdout#"$IR_ROOT"/}" || :
    [ -s "$_ir_ps_stderr" ] && ir_record_output "${_ir_ps_stderr#"$IR_ROOT"/}" || :
    _ir_ps_count=0 _ir_ps_bytes=0 _ir_ps_selected=0 _ir_ps_omitted=0
    [ ! -r "$_ir_ps_state" ] || IFS=' ' read -r _ir_ps_count _ir_ps_bytes _ir_ps_selected _ir_ps_omitted < "$_ir_ps_state" || :
    case $_ir_ps_count in ''|*[!0-9]*) _ir_ps_count=0 ;; esac
    case $_ir_ps_selected in ''|*[!0-9]*) _ir_ps_selected=0 ;; esac
    case $_ir_ps_omitted in ''|*[!0-9]*) _ir_ps_omitted=0 ;; esac
    _ir_ps_budget_violation=0
    if [ "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" = 1 ] && \
       ! ir_evidence_budget_postwrite_check; then
        _ir_ps_budget_violation=1
    fi
    _ir_ps_identity_degraded=0
    case $_ir_ps_identity_strength in STRONG|CONTENT_STRONG) ;; *) _ir_ps_identity_degraded=1 ;; esac
    _ir_ps_object_partial=0
    _ir_ps_bound_count=0
    _ir_ps_bound_bytes=0
    _ir_ps_policy_omitted=0
    while IFS="$IR_TAB" read -r _ir_obj_id _ir_obj_source _ir_obj_type _ir_obj_path \
        _ir_obj_locator _ir_obj_pre _ir_obj_post _ir_obj_provider _ir_obj_strength \
        _ir_obj_decision _ir_obj_status _ir_obj_rep _ir_obj_target _ir_obj_refs _ir_obj_gap
    do
        [ "$_ir_obj_source" = "$_ir_ps_id" ] || continue
        case $_ir_obj_strength in STRONG|CONTENT_STRONG) ;; *) _ir_ps_identity_degraded=1 ;; esac
        case $_ir_obj_status in
            PARTIAL|CHANGED_DURING_READ) _ir_ps_object_partial=$((_ir_ps_object_partial + 1)) ;;
            BOUNDED_COUNT) _ir_ps_bound_count=$((_ir_ps_bound_count + 1)) ;;
            BOUNDED_BYTES) _ir_ps_bound_bytes=$((_ir_ps_bound_bytes + 1)) ;;
        esac
        [ "$_ir_obj_decision" != NOT_SELECTED_SENSITIVE_METADATA_POLICY ] || \
            _ir_ps_policy_omitted=$((_ir_ps_policy_omitted + 1))
    done < "$_ir_persist_object_index"
    if [ "$_ir_ps_identity_degraded" -gt 0 ]; then
        _ir_persist_identity_degraded=$((_ir_persist_identity_degraded + 1))
    fi
    if [ "$_ir_ps_budget_violation" -eq 1 ]; then
        _ir_ps_status=BOUNDED_BYTES
        _ir_ps_gap=EVIDENCE_BUDGET_${IR_EVIDENCE_POSTWRITE_STATE:-UNAVAILABLE}
        _ir_persist_bounded=$((_ir_persist_bounded + 1))
    elif [ "$_ir_ps_budget_state" = UNAVAILABLE ]; then
        _ir_ps_status=PARTIAL
        _ir_ps_gap=EVIDENCE_BUDGET_UNAVAILABLE
        _ir_persist_fail=$((_ir_persist_fail + 1))
    else
      case $_ir_ps_rc in
        0)
            if [ "$_ir_ps_object_partial" -gt 0 ]; then
                _ir_ps_status=PARTIAL
                if [ "$_ir_ps_identity_degraded" -gt 0 ]; then
                    _ir_ps_gap=OBJECT_CAPTURE_PARTIAL_AND_IDENTITY_DEGRADED
                else
                    _ir_ps_gap=OBJECT_CAPTURE_PARTIAL
                fi
                _ir_persist_fail=$((_ir_persist_fail + 1))
            elif [ "$_ir_ps_bound_bytes" -gt 0 ]; then
                _ir_ps_status=BOUNDED_BYTES
                if [ "$_ir_ps_identity_degraded" -gt 0 ]; then
                    _ir_ps_gap=BYTE_LIMIT_AND_IDENTITY_DEGRADED
                else
                    _ir_ps_gap=OBJECT_OR_BYTE_LIMIT
                fi
                _ir_persist_bounded=$((_ir_persist_bounded + 1))
            elif [ "$_ir_ps_bound_count" -gt 0 ]; then
                _ir_ps_status=BOUNDED_COUNT
                if [ "$_ir_ps_identity_degraded" -gt 0 ]; then
                    _ir_ps_gap=OBJECT_LIMIT_AND_IDENTITY_DEGRADED
                else
                    _ir_ps_gap=OBJECT_LIMIT
                fi
                _ir_persist_bounded=$((_ir_persist_bounded + 1))
            elif [ "$_ir_ps_identity_degraded" -gt 0 ]; then
                _ir_ps_status=SUCCESS
                _ir_ps_gap=IDENTITY_DEGRADED_CONTENT_CAPTURED
                _ir_persist_ok=$((_ir_persist_ok + 1))
            elif [ "$_ir_ps_policy_omitted" -gt 0 ]; then
                _ir_ps_status=SUCCESS
                _ir_ps_gap=POLICY_METADATA_ONLY
                _ir_persist_ok=$((_ir_persist_ok + 1))
            else
                _ir_ps_status=SUCCESS
                _ir_ps_gap=NONE
                _ir_persist_ok=$((_ir_persist_ok + 1))
            fi
            ;;
        124) _ir_ps_status=BOUNDED_TIME; _ir_ps_gap=PER_SOURCE_TIMEOUT; _ir_persist_bounded=$((_ir_persist_bounded + 1)) ;;
        125) _ir_ps_status=BOUNDED_BYTES; _ir_ps_gap=ENUMERATOR_OUTPUT_LIMIT; _ir_persist_bounded=$((_ir_persist_bounded + 1)) ;;
        127) _ir_ps_status=PARTIAL; _ir_ps_gap=NUL_SAFE_RECURSION_UNAVAILABLE; _ir_persist_fail=$((_ir_persist_fail + 1)) ;;
        *) _ir_ps_status=PARTIAL; _ir_ps_gap=ENUMERATION_FAILED; _ir_persist_fail=$((_ir_persist_fail + 1)) ;;
      esac
    fi
    if ! printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_ps_id" "$_ir_ps_class" "$_ir_ps_hex" "${_ir_ps_locator#"$IR_ROOT"/}" \
        "$_ir_ps_identity" "$_ir_ps_identity_strength" "$_ir_ps_relation" "$_ir_ps_canonical_id" \
        "$_ir_ps_enumerator" "$_ir_ps_count" "$_ir_ps_selected" "$_ir_ps_omitted" \
        "$_ir_ps_status" "$_ir_ps_gap" "01_raw/persistence/object_index.tsv" \
        >> "$IR_ROOT/01_raw/persistence/source_index.tsv"; then
        _ir_persist_fail=$((_ir_persist_fail + 1))
        return 1
    fi
    if [ "$_ir_ps_status" = SUCCESS ] && [ "$_ir_ps_relation" = CANONICAL_SOURCE ]; then
        printf '%s\t%s\n' "$_ir_ps_id" "$_ir_ps_identity" \
            >> "$_ir_persist_source_identity_index" 2>/dev/null || :
    fi
}

module_persistence_baseline() {
    ir_persistence_limits
    printf 'source_id\tclass\tsource_path_hex\tlocator_raw_ref\tpre_identity\tidentity_strength\tsource_relation\tcanonical_source_id\tenumerator\tdiscovered_objects\tselected_files\tomitted_files\tstatus\tgap_reason\tobject_index_ref\n' \
        > "$IR_ROOT/01_raw/persistence/source_index.tsv"
    _ir_persist_object_index="$IR_ROOT/01_raw/persistence/object_index.tsv"
    printf 'object_id\tsource_id\tobject_type\tpath_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_provider\tidentity_strength\tselection_decision\tstatus\trepresentation\tsymlink_target_ref\tartifact_refs\tgap_reason\n' \
        > "$_ir_persist_object_index"
    _ir_persist_artifact_list="$IR_ROOT/99_diagnostics/persistence_artifact_refs.raw"
    : > "$_ir_persist_artifact_list"
    _ir_persist_global_state="$IR_ROOT/99_diagnostics/persistence_global_state.raw"
    printf '0 0 0 0\n' > "$_ir_persist_global_state"
    _ir_persist_source_identity_index="$IR_ROOT/99_diagnostics/persistence_source_identity_index.tsv"
    printf 'canonical_source_id\tstrong_source_identity\n' > "$_ir_persist_source_identity_index"
    mkdir -p -- "$IR_ROOT/01_raw/persistence/objects"
    _ir_persist_helper="$IR_ROOT/99_diagnostics/persistence_capture_helper.sh"
    ir_write_persistence_helper "$_ir_persist_helper" || {
        ir_set_action_status ERROR HELPER_CREATION_FAILED
        return 1
    }

    _ir_persist_index=0
    _ir_persist_ok=0
    _ir_persist_fail=0
    _ir_persist_bounded=0
    _ir_persist_identity_degraded=0
    _ir_persist_aliases=0
    _ir_persist_seen='|'
    for _ir_path in \
        /etc/systemd/system /usr/local/lib/systemd/system /usr/local/share/systemd \
        /lib/systemd/system /usr/lib/systemd/system \
        /run/systemd/system /run/systemd/transient \
        /run/systemd/generator /run/systemd/generator.early /run/systemd/generator.late \
        /etc/systemd/system-generators /usr/local/lib/systemd/system-generators \
        /lib/systemd/system-generators /usr/lib/systemd/system-generators \
        /var/lib/systemd/linger /run/user/*/systemd \
        /etc/cron.d /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly \
        /etc/crontab /etc/anacrontab /etc/cron.allow /etc/cron.deny \
        /var/spool/cron /var/spool/cron/crontabs \
        /etc/at.allow /etc/at.deny /var/spool/at /var/spool/atjobs \
        /etc/init.d /etc/rc.local /etc/rc.d /etc/rc?.d /etc/inittab /etc/default \
        /etc/profile /etc/profile.d /etc/environment /etc/environment.d \
        /etc/bash.bashrc /etc/bashrc /etc/zsh /etc/X11/Xsession.d \
        /root/.config/systemd/user /root/.local/share/systemd/user /root/.config/autostart \
        /home/*/.config/systemd/user /home/*/.local/share/systemd/user /home/*/.config/autostart \
        /etc/udev/rules.d /run/udev/rules.d /usr/local/lib/udev/rules.d \
        /lib/udev/rules.d /usr/lib/udev/rules.d \
        /etc/tmpfiles.d /run/tmpfiles.d /usr/local/lib/tmpfiles.d /usr/lib/tmpfiles.d /lib/tmpfiles.d \
        /etc/modules /etc/modules-load.d /run/modules-load.d /usr/local/lib/modules-load.d /usr/lib/modules-load.d \
        /etc/modprobe.d /run/modprobe.d /usr/local/lib/modprobe.d /usr/lib/modprobe.d /lib/modprobe.d \
        /etc/sysctl.conf /etc/sysctl.d /run/sysctl.d /usr/local/lib/sysctl.d /usr/lib/sysctl.d /lib/sysctl.d \
        /etc/ld.so.preload /etc/ld.so.conf /etc/ld.so.conf.d \
        /etc/pam.d /etc/security /etc/polkit-1 \
        /etc/sudoers /etc/sudoers.d /etc/ssh/sshd_config /etc/ssh/sshd_config.d \
        /etc/NetworkManager/dispatcher.d /usr/local/lib/NetworkManager/dispatcher.d \
        /usr/lib/NetworkManager/dispatcher.d /lib/NetworkManager/dispatcher.d \
        /etc/update-motd.d /etc/motd \
        /etc/conf.d /etc/local.d /etc/runlevels \
        /etc/runit /etc/sv /var/service /etc/s6 /etc/s6-overlay/s6-rc.d
    do
        ir_global_time_exceeded && {
            _ir_persist_bounded=$((_ir_persist_bounded + 1))
            break
        }
        ir_persistence_collect_source "$_ir_path" SYSTEM_PERSISTENCE
    done

    while IFS= read -r _ir_persist_ref || [ -n "$_ir_persist_ref" ]
    do
        [ -n "$_ir_persist_ref" ] && ir_record_output "$_ir_persist_ref"
    done < "$_ir_persist_artifact_list"
    rm -f -- "$_ir_persist_helper" 2>/dev/null || :
    ir_record_output 01_raw/persistence/source_index.tsv
    ir_record_output 01_raw/persistence/object_index.tsv
    ir_record_output 99_diagnostics/persistence_global_state.raw
    ir_record_output 99_diagnostics/persistence_source_identity_index.tsv

    if [ "$_ir_persist_index" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_PERSISTENCE_SOURCE_PRESENT
    elif [ "$_ir_persist_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_PERSISTENCE_SOURCES_FAILED
    elif [ "$_ir_persist_bounded" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES PERSISTENCE_ACQUISITION_BOUNDED
    elif [ "$_ir_persist_identity_degraded" -gt 0 ]; then
        ir_set_action_status SUCCESS PERSISTENCE_BASELINE_CAPTURED_IDENTITY_DEGRADED
    else
        ir_set_action_status SUCCESS PERSISTENCE_BASELINE_CAPTURED
    fi
    _ir_persist_global_summary=$(cat "$_ir_persist_global_state" 2>/dev/null || printf '0 0 0 0')
    printf 'sources=%s complete=%s aliases_skipped=%s bounded=%s failures=%s global_objects_bytes_selected_omitted=%s\n' \
        "$_ir_persist_index" "$_ir_persist_ok" "$_ir_persist_aliases" "$_ir_persist_bounded" \
        "$_ir_persist_fail" "$_ir_persist_global_summary"
    return 0
}

# END collector/modules/persistence.sh

# BEGIN collector/modules/logs.sh
# Raw host-log acquisition.  This module deliberately does not grep, decode,
# decompress, or classify log contents.  Its only decisions are bounded
# acquisition decisions that can be audited from source_index.tsv.

ir_logs_source_timeout() {
    if ir_is_uint "${LOG_SOURCE_TIMEOUT_SEC-}" && [ "$LOG_SOURCE_TIMEOUT_SEC" -gt 0 ]; then
        printf '%s\n' "$LOG_SOURCE_TIMEOUT_SEC"
        return 0
    fi
    case $PROFILE in
        quick) printf '15\n' ;;
        standard) printf '30\n' ;;
        extended) printf '60\n' ;;
        *) printf '30\n' ;;
    esac
}

ir_logs_source_limit() {
    if ir_is_uint "${MAX_LOG_SOURCE_COUNT-}" && [ "$MAX_LOG_SOURCE_COUNT" -gt 0 ]; then
        printf '%s\n' "$MAX_LOG_SOURCE_COUNT"
        return 0
    fi
    case $PROFILE in
        quick) printf '256\n' ;;
        standard) printf '1024\n' ;;
        extended) printf '4096\n' ;;
        *) printf '1024\n' ;;
    esac
}

ir_logs_active_source() {
    case $1 in
        /var/log/auth.log|/var/log/secure|/var/log/messages|/var/log/syslog|\
        /var/log/audit/audit.log|/var/log/kern.log|/var/log/cron|/var/log/cron.log|\
        /var/log/maillog|/var/log/mail.log|/var/log/wtmp|/var/log/btmp|\
        /var/log/lastlog|/var/log/faillog|/var/log/tallylog|/var/log/pacct|\
        /var/log/acct|/var/log/ufw.log|/var/log/firewalld|/var/log/dpkg.log|\
        /var/log/apt/history.log|/var/log/apt/term.log|/var/log/dnf.log|\
        /var/log/yum.log|/var/log/cloud-init.log|/var/log/cloud-init-output.log|\
        /var/log/boot.log)
            return 0
            ;;
        /var/log/journal/*/system.journal|/run/log/journal/*/system.journal)
            return 0
            ;;
        /var/log/journal/*/user-*.journal|/run/log/journal/*/user-*.journal)
            _ir_las_base=${1##*/}
            case $_ir_las_base in
                user-*'@'*.journal) return 1 ;;
                user-*.journal) return 0 ;;
            esac
            return 1
            ;;
        *) return 1 ;;
    esac
}

ir_logs_add_ref() {
    _ir_lar_ref=$1
    [ -n "$_ir_lar_ref" ] || return 0
    if [ -z "${IR_LOG_CAPTURE_REFS-}" ]; then
        IR_LOG_CAPTURE_REFS=$_ir_lar_ref
    else
        IR_LOG_CAPTURE_REFS="${IR_LOG_CAPTURE_REFS},${_ir_lar_ref}"
    fi
}

ir_logs_finalize_identity() {
    _ir_lfi_source=$1
    IR_LOG_CAPTURE_ACQUISITION_STATUS=$IR_LOG_CAPTURE_STATUS
    IR_LOG_CAPTURE_POST_IDENTITY=$(ir_stat_identity "$_ir_lfi_source" 2>/dev/null) || \
        IR_LOG_CAPTURE_POST_IDENTITY=UNAVAILABLE
    if [ "$IR_LOG_CAPTURE_POST_IDENTITY" = "$IR_LOG_CAPTURE_IDENTITY" ]; then
        if [ "${_ir_lc_identity_weak:-0}" -eq 1 ]; then
            IR_LOG_CAPTURE_IDENTITY_STATE=WEAKLY_OBSERVED
            if [ "$IR_LOG_CAPTURE_STATUS" = SUCCESS ]; then
                IR_LOG_CAPTURE_GAP=IDENTITY_WEAK_SIZE_ONLY
            fi
        else
            IR_LOG_CAPTURE_IDENTITY_STATE=STRONG_STABLE
        fi
        return 0
    fi

    IR_LOG_CAPTURE_IDENTITY_STATE=CHANGED_DURING_READ
    case $IR_LOG_CAPTURE_ACQUISITION_STATUS in
        SUCCESS) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED ;;
        BOUNDED_BYTES) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED_AFTER_BOUNDED_BYTES ;;
        BOUNDED_TIME) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED_AFTER_BOUNDED_TIME ;;
        *) IR_LOG_CAPTURE_GAP=SOURCE_IDENTITY_CHANGED_AFTER_PARTIAL_READ ;;
    esac
    IR_LOG_CAPTURE_STATUS=CHANGED_DURING_READ
    return 0
}

ir_logs_capture_file() {
    _ir_lc_source=$1
    _ir_lc_destination=$2
    _ir_lc_limit=$3
    _ir_lc_timeout=$4
    IR_LOG_CAPTURE_STATUS=PARTIAL
    IR_LOG_CAPTURE_REPRESENTATION=NONE
    IR_LOG_CAPTURE_REFS=''
    IR_LOG_CAPTURE_IDENTITY=UNKNOWN
    IR_LOG_CAPTURE_POST_IDENTITY=NOT_CAPTURED
    IR_LOG_CAPTURE_IDENTITY_STATE=NOT_EVALUATED
    IR_LOG_CAPTURE_ACQUISITION_STATUS=NOT_RUN
    IR_LOG_CAPTURE_GAP=READ_FAILED
    _ir_lc_identity_weak=0
    _ir_lc_size_known=0

    if [ -L "$_ir_lc_source" ]; then
        if ir_readlink_raw "$_ir_lc_source" "${_ir_lc_destination}.symlink_target.raw"; then
            ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}.symlink_target.raw"
            ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}.symlink_target.raw"
        fi
    fi
    IR_LOG_CAPTURE_IDENTITY=$(ir_stat_identity "$_ir_lc_source" 2>/dev/null) || IR_LOG_CAPTURE_IDENTITY=UNAVAILABLE
    if [ "$IR_LOG_CAPTURE_IDENTITY" != UNAVAILABLE ] && \
       ir_identity_decode "$IR_LOG_CAPTURE_IDENTITY"; then
        _ir_lc_size=$IR_IDENTITY_SIZE
        case $IR_IDENTITY_STRENGTH in STRONG|CONTENT_STRONG) ;; *) _ir_lc_identity_weak=1 ;; esac
    else
        _ir_lc_weak_size=$(ir_file_bytes "$_ir_lc_source" 2>/dev/null) || _ir_lc_weak_size=0
        ir_is_uint "$_ir_lc_weak_size" || _ir_lc_weak_size=0
        IR_LOG_CAPTURE_IDENTITY="UNKNOWN:UNKNOWN:${_ir_lc_weak_size}:UNKNOWN:UNKNOWN:SIZE_ONLY:WEAK:NONE"
        _ir_lc_size=$_ir_lc_weak_size
        IR_LOG_CAPTURE_GAP=IDENTITY_WEAK_SIZE_ONLY
        _ir_lc_identity_weak=1
    fi
    ir_is_uint "$_ir_lc_size" && _ir_lc_size_known=1

    if [ "$SENSITIVE" = metadata ]; then
        printf '%s\n' "$IR_LOG_CAPTURE_IDENTITY" > "${_ir_lc_destination}.identity.raw"
        ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}.identity.raw"
        ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}.identity.raw"
        IR_LOG_CAPTURE_REPRESENTATION=METADATA_ONLY_BY_POLICY
        if [ "$_ir_lc_identity_weak" -eq 1 ]; then
            IR_LOG_CAPTURE_STATUS=PARTIAL
            IR_LOG_CAPTURE_GAP=IDENTITY_WEAK_SIZE_ONLY
        else
            IR_LOG_CAPTURE_STATUS=SUCCESS
            IR_LOG_CAPTURE_GAP=NONE
        fi
        ir_logs_finalize_identity "$_ir_lc_source"
        return 0
    fi

    if [ "$_ir_lc_size_known" -eq 0 ] || [ "$_ir_lc_size" -le "$_ir_lc_limit" ]; then
        _ir_lc_stage="${_ir_lc_destination}.copy.$$"
        _ir_lc_stderr="${_ir_lc_destination}.stderr.raw"
        if ir_copy_file_bounded "$_ir_lc_source" "$_ir_lc_stage" "$_ir_lc_timeout" \
            "$((_ir_lc_limit + 1))" "$_ir_lc_stderr"; then
            _ir_lc_rc=0
        else
            _ir_lc_rc=$?
        fi
        _ir_lc_observed=$(ir_file_bytes "$_ir_lc_stage" 2>/dev/null) || _ir_lc_observed=0
        if [ "$_ir_lc_rc" -eq 0 ] && [ "$_ir_lc_observed" -le "$_ir_lc_limit" ] && \
           mv -- "$_ir_lc_stage" "$_ir_lc_destination"; then
            ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}"
            ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}"
            rm -f -- "$_ir_lc_stderr" 2>/dev/null || :
            IR_LOG_CAPTURE_STATUS=SUCCESS
            IR_LOG_CAPTURE_REPRESENTATION=COMPLETE
            IR_LOG_CAPTURE_GAP=NONE
        else
            _ir_lc_partial="${_ir_lc_destination}.partial.raw"
            _ir_lc_trim_err="${_ir_lc_partial}.trim.stderr.raw"
            if [ "$_ir_lc_observed" -gt "$_ir_lc_limit" ]; then
                if ir_copy_prefix_bounded "$_ir_lc_stage" "$_ir_lc_partial" \
                    "$_ir_lc_limit" "$_ir_lc_timeout" "$_ir_lc_trim_err"; then
                    :
                else
                    rm -f -- "$_ir_lc_partial" 2>/dev/null || :
                fi
            elif [ "$_ir_lc_observed" -gt 0 ]; then
                mv -- "$_ir_lc_stage" "$_ir_lc_partial" 2>/dev/null || :
            fi
            rm -f -- "$_ir_lc_stage" "$_ir_lc_trim_err" 2>/dev/null || :
            if [ -s "$_ir_lc_partial" ]; then
                ir_record_output "${_ir_lc_partial#"$IR_ROOT"/}"
                ir_logs_add_ref "${_ir_lc_partial#"$IR_ROOT"/}"
                IR_LOG_CAPTURE_REPRESENTATION=PARTIAL_STREAM
            else
                IR_LOG_CAPTURE_REPRESENTATION=NONE
            fi
            if [ -s "$_ir_lc_stderr" ]; then
                ir_record_output "${_ir_lc_stderr#"$IR_ROOT"/}"
                ir_logs_add_ref "${_ir_lc_stderr#"$IR_ROOT"/}"
            else
                rm -f -- "$_ir_lc_stderr" 2>/dev/null || :
            fi
            case $_ir_lc_rc in
                124) IR_LOG_CAPTURE_STATUS=BOUNDED_TIME; IR_LOG_CAPTURE_GAP=PER_SOURCE_TIMEOUT ;;
                125) IR_LOG_CAPTURE_STATUS=BOUNDED_BYTES; IR_LOG_CAPTURE_GAP=SOURCE_GREW_OR_OUTPUT_LIMIT ;;
                127) IR_LOG_CAPTURE_STATUS=UNSUPPORTED; IR_LOG_CAPTURE_GAP=COPY_PROVIDER_UNAVAILABLE ;;
                *) IR_LOG_CAPTURE_STATUS=PARTIAL; IR_LOG_CAPTURE_GAP=READ_FAILED ;;
            esac
        fi
    else
        _ir_lc_half=$((_ir_lc_limit / 2))
        [ "$_ir_lc_half" -gt 0 ] || _ir_lc_half=1
        _ir_lc_tail_bytes=$((_ir_lc_limit - _ir_lc_half))
        [ "$_ir_lc_tail_bytes" -gt 0 ] || _ir_lc_tail_bytes=1
        if ir_copy_prefix_bounded "$_ir_lc_source" "${_ir_lc_destination}.prefix.raw" \
            "$_ir_lc_half" "$_ir_lc_timeout" "${_ir_lc_destination}.prefix.stderr.raw"; then
            _ir_lc_prefix_rc=0
            rm -f -- "${_ir_lc_destination}.prefix.stderr.raw" 2>/dev/null || :
        else
            _ir_lc_prefix_rc=$?
        fi
        if ir_copy_tail_bounded "$_ir_lc_source" "${_ir_lc_destination}.tail.raw" \
            "$_ir_lc_tail_bytes" "$_ir_lc_timeout" "${_ir_lc_destination}.tail.stderr.raw"; then
            _ir_lc_tail_rc=0
            rm -f -- "${_ir_lc_destination}.tail.stderr.raw" 2>/dev/null || :
        else
            _ir_lc_tail_rc=$?
        fi
        printf '%s\n' "$IR_LOG_CAPTURE_IDENTITY" > "${_ir_lc_destination}.bounded_identity.raw"
        for _ir_lc_suffix in prefix.raw tail.raw bounded_identity.raw prefix.stderr.raw tail.stderr.raw
        do
            [ -s "${_ir_lc_destination}.${_ir_lc_suffix}" ] || continue
            ir_record_output "${_ir_lc_destination#"$IR_ROOT"/}.${_ir_lc_suffix}"
            ir_logs_add_ref "${_ir_lc_destination#"$IR_ROOT"/}.${_ir_lc_suffix}"
        done
        if [ -s "${_ir_lc_destination}.prefix.raw" ] && [ -s "${_ir_lc_destination}.tail.raw" ]; then
            IR_LOG_CAPTURE_REPRESENTATION=HEAD_TAIL
        elif [ -s "${_ir_lc_destination}.prefix.raw" ]; then
            IR_LOG_CAPTURE_REPRESENTATION=PREFIX_ONLY
        elif [ -s "${_ir_lc_destination}.tail.raw" ]; then
            IR_LOG_CAPTURE_REPRESENTATION=TAIL_ONLY
        else
            IR_LOG_CAPTURE_REPRESENTATION=NONE
        fi
        IR_LOG_CAPTURE_GAP=SOURCE_EXCEEDS_PER_FILE_LIMIT
        if [ "$_ir_lc_prefix_rc" -eq 124 ] || [ "$_ir_lc_tail_rc" -eq 124 ]; then
            IR_LOG_CAPTURE_STATUS=BOUNDED_TIME
            IR_LOG_CAPTURE_GAP=PER_SOURCE_TIMEOUT
        elif [ "$_ir_lc_prefix_rc" -eq 127 ] || [ "$_ir_lc_tail_rc" -eq 127 ]; then
            IR_LOG_CAPTURE_STATUS=PARTIAL
            IR_LOG_CAPTURE_GAP=SEGMENT_PROVIDER_UNAVAILABLE
        elif [ "$_ir_lc_prefix_rc" -ne 0 ] && [ "$_ir_lc_prefix_rc" -ne 125 ] || \
             [ "$_ir_lc_tail_rc" -ne 0 ] && [ "$_ir_lc_tail_rc" -ne 125 ]; then
            IR_LOG_CAPTURE_STATUS=PARTIAL
            IR_LOG_CAPTURE_GAP=SEGMENT_READ_FAILED
        else
            IR_LOG_CAPTURE_STATUS=BOUNDED_BYTES
        fi
    fi

    ir_logs_finalize_identity "$_ir_lc_source"
    return 0
}

ir_logs_consider_source() {
    _ir_ls_path=$1
    _ir_ls_class=$2
    [ -e "$_ir_ls_path" ] || [ -L "$_ir_ls_path" ] || return 0
    _ir_ls_hex=$(ir_path_hex "$_ir_ls_path" 2>/dev/null) || _ir_ls_hex=UNAVAILABLE
    if [ "$_ir_ls_hex" != UNAVAILABLE ] && ir_file_contains_line "$_ir_ls_hex" "$_ir_log_seen"; then
        return 0
    fi
    [ "$_ir_ls_hex" = UNAVAILABLE ] || printf '%s\n' "$_ir_ls_hex" >> "$_ir_log_seen"
    _ir_log_index=$((_ir_log_index + 1))
    _ir_ls_id="log_${_ir_log_index}"
    _ir_ls_locator="$IR_ROOT/01_raw/logs/${_ir_ls_id}.source_path.raw"
    printf '%s' "$_ir_ls_path" > "$_ir_ls_locator"
    ir_record_output "${_ir_ls_locator#"$IR_ROOT"/}"
    _ir_ls_identity=$(ir_stat_identity "$_ir_ls_path" 2>/dev/null) || _ir_ls_identity=UNAVAILABLE
    _ir_ls_pre_identity=$_ir_ls_identity
    _ir_ls_mtime=''
    if [ "$_ir_ls_identity" != UNAVAILABLE ]; then
        _ir_ls_saved_ifs=$IFS
        IFS=:
        set -- $_ir_ls_identity
        IFS=$_ir_ls_saved_ifs
        _ir_ls_mtime=${4-}
    fi
    _ir_ls_decision=SELECTED_WITHIN_DEEP_WINDOW
    if ir_logs_active_source "$_ir_ls_path"; then
        _ir_ls_decision=SELECTED_ACTIVE_SOURCE
    elif ir_is_uint "$_ir_ls_mtime" && [ "$_ir_ls_mtime" -lt "$_ir_log_deep_cutoff" ]; then
        _ir_ls_decision=NOT_SELECTED_OUTSIDE_DEEP_WINDOW
    elif ! ir_is_uint "$_ir_ls_mtime"; then
        _ir_ls_decision=SELECTED_MTIME_UNKNOWN
    fi
    if [ "$_ir_log_index" -gt "$_ir_log_source_limit" ]; then
        _ir_ls_decision=NOT_SELECTED_SOURCE_COUNT_LIMIT
    elif ir_global_time_exceeded || ir_action_time_exceeded; then
        _ir_ls_decision=NOT_SELECTED_TIME_LIMIT
    else
        if ! ir_remaining_evidence_budget >/dev/null 2>&1; then
            _ir_ls_decision=NOT_SELECTED_RAW_BUDGET
        elif [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
            _ir_ls_decision=NOT_SELECTED_RAW_BUDGET
        fi
    fi

    if [ "${_ir_ls_decision#NOT_SELECTED_}" != "$_ir_ls_decision" ]; then
        case $_ir_ls_decision in
            NOT_SELECTED_OUTSIDE_DEEP_WINDOW)
                _ir_ls_status=EMPTY_VALIDATED
                _ir_log_omitted_window=$((_ir_log_omitted_window + 1))
                ;;
            NOT_SELECTED_TIME_LIMIT)
                _ir_ls_status=BOUNDED_TIME
                _ir_log_omitted_time=$((_ir_log_omitted_time + 1))
                ;;
            NOT_SELECTED_RAW_BUDGET)
                _ir_ls_status=BOUNDED_BYTES
                _ir_log_omitted_bytes=$((_ir_log_omitted_bytes + 1))
                ;;
            *)
                _ir_ls_status=BOUNDED_COUNT
                _ir_log_omitted_count=$((_ir_log_omitted_count + 1))
                ;;
        esac
        _ir_ls_rep=INVENTORY_ONLY
        _ir_ls_refs="${_ir_ls_locator#"$IR_ROOT"/}"
        _ir_ls_gap=$_ir_ls_decision
        _ir_ls_post_identity=NOT_CAPTURED
        _ir_ls_identity_state=NOT_EVALUATED
        _ir_ls_acquisition_status=NOT_RUN
        _ir_log_omitted=$((_ir_log_omitted + 1))
    else
        _ir_ls_dest="$IR_ROOT/01_raw/logs/${_ir_ls_id}.raw"
        ir_logs_capture_file "$_ir_ls_path" "$_ir_ls_dest" "$MAX_LOG_FILE_BYTES" "$_ir_log_source_timeout"
        _ir_ls_pre_identity=$IR_LOG_CAPTURE_IDENTITY
        _ir_ls_status=$IR_LOG_CAPTURE_STATUS
        _ir_ls_rep=$IR_LOG_CAPTURE_REPRESENTATION
        _ir_ls_refs=$IR_LOG_CAPTURE_REFS
        _ir_ls_gap=$IR_LOG_CAPTURE_GAP
        _ir_ls_post_identity=$IR_LOG_CAPTURE_POST_IDENTITY
        _ir_ls_identity_state=$IR_LOG_CAPTURE_IDENTITY_STATE
        _ir_ls_acquisition_status=$IR_LOG_CAPTURE_ACQUISITION_STATUS
        case $_ir_ls_identity_state in
            WEAKLY_OBSERVED) _ir_log_identity_degraded=$((_ir_log_identity_degraded + 1)) ;;
            CHANGED_DURING_READ) _ir_log_identity_changed=$((_ir_log_identity_changed + 1)) ;;
        esac
        case $_ir_ls_status in
            SUCCESS)
                _ir_log_ok=$((_ir_log_ok + 1))
                ;;
            BOUNDED_TIME) _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_time=$((_ir_log_bounded_time + 1)) ;;
            BOUNDED_BYTES) _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_bytes=$((_ir_log_bounded_bytes + 1)) ;;
            BOUNDED_COUNT) _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_count=$((_ir_log_bounded_count + 1)) ;;
            *) _ir_log_fail=$((_ir_log_fail + 1)) ;;
        esac
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_ls_id" "$_ir_ls_class" "$_ir_ls_hex" "${_ir_ls_locator#"$IR_ROOT"/}" \
        "$_ir_ls_pre_identity" "$_ir_ls_post_identity" "$_ir_ls_identity_state" \
        "$_ir_ls_decision" "$_ir_ls_status" "$_ir_ls_acquisition_status" "$_ir_ls_rep" \
        "${_ir_ls_refs:-NONE}" "$_ir_ls_gap" "$DEEP_LOOKBACK_DAYS" \
        >> "$IR_ROOT/01_raw/logs/source_index.tsv"
}

module_logs_baseline() {
    printf 'source_id\tclass\tsource_path_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_state\tselection_decision\tstatus\tacquisition_status\trepresentation\tartifact_refs\tgap_reason\tdeep_lookback_days\n' \
        > "$IR_ROOT/01_raw/logs/source_index.tsv"
    _ir_log_seen="$IR_ROOT/99_diagnostics/log_source_seen_hex.raw"
    : > "$_ir_log_seen"
    _ir_log_index=0
    _ir_log_ok=0
    _ir_log_bounded=0
    _ir_log_bounded_time=0
    _ir_log_bounded_bytes=0
    _ir_log_bounded_count=0
    _ir_log_fail=0
    _ir_log_identity_degraded=0
    _ir_log_identity_changed=0
    _ir_log_omitted=0
    _ir_log_omitted_window=0
    _ir_log_omitted_time=0
    _ir_log_omitted_bytes=0
    _ir_log_omitted_count=0
    _ir_log_source_timeout=$(ir_logs_source_timeout)
    _ir_log_source_limit=$(ir_logs_source_limit)
    _ir_log_now=''
    _ir_log_reference_valid=0
    if [ -r "$IR_ROOT/04_operator_context/reference_epoch.raw" ]; then
        IFS= read -r _ir_log_now < "$IR_ROOT/04_operator_context/reference_epoch.raw" || _ir_log_now=''
    fi
    if ir_is_uint "$_ir_log_now"; then
        _ir_log_reference_valid=1
    else
        _ir_log_now=$(ir_now_epoch)
    fi
    ir_is_uint "$_ir_log_now" || _ir_log_now=0
    _ir_log_deep_cutoff=$((_ir_log_now - (DEEP_LOOKBACK_DAYS * 86400)))
    [ "$_ir_log_deep_cutoff" -ge 0 ] || _ir_log_deep_cutoff=0
    _ir_log_lookback_cutoff=$((_ir_log_now - (LOOKBACK_DAYS * 86400)))
    [ "$_ir_log_lookback_cutoff" -ge 0 ] || _ir_log_lookback_cutoff=0

    # Shell pathname expansion preserves each pathname as one argument, so tabs
    # and newlines never enter the control TSV; only path_hex is written there.
    for _ir_log_path in \
        /var/log/auth.log /var/log/auth.log.* /var/log/auth.log-* \
        /var/log/secure /var/log/secure.* /var/log/secure-* \
        /var/log/messages /var/log/messages.* /var/log/messages-* \
        /var/log/syslog /var/log/syslog.* /var/log/syslog-* \
        /var/log/audit/audit.log /var/log/audit/audit.log.* \
        /var/log/kern.log /var/log/kern.log.* \
        /var/log/cron /var/log/cron.* /var/log/cron.log /var/log/cron.log.* \
        /var/log/maillog /var/log/maillog.* /var/log/mail.log /var/log/mail.log.* \
        /var/log/wtmp /var/log/wtmp.* /var/log/btmp /var/log/btmp.* \
        /var/log/lastlog /var/log/faillog /var/log/tallylog \
        /var/log/pacct /var/log/pacct.* /var/log/acct /var/log/acct.* \
        /var/log/ufw.log /var/log/ufw.log.* /var/log/firewalld /var/log/firewalld.* \
        /var/log/dpkg.log /var/log/dpkg.log.* \
        /var/log/apt/history.log /var/log/apt/history.log.* \
        /var/log/apt/term.log /var/log/apt/term.log.* \
        /var/log/dnf.log /var/log/dnf.log.* /var/log/yum.log /var/log/yum.log.* \
        /var/log/cloud-init.log /var/log/cloud-init.log.* \
        /var/log/cloud-init-output.log /var/log/cloud-init-output.log.* \
        /var/log/boot.log /var/log/boot.log.*
    do
        ir_logs_consider_source "$_ir_log_path" LOG_FILE
    done

    for _ir_log_path in /var/log/journal/*/*.journal /var/log/journal/*/*.journal~ \
        /run/log/journal/*/*.journal /run/log/journal/*/*.journal~
    do
        ir_logs_consider_source "$_ir_log_path" NATIVE_JOURNAL_FILE
    done

    # A rendered journal view is supplemental.  Native files above remain the
    # primary raw evidence and are never decompressed or rewritten.
    if command -v journalctl >/dev/null 2>&1 && [ "$SENSITIVE" != metadata ]; then
        _ir_log_index=$((_ir_log_index + 1))
        _ir_journal_id="log_${_ir_log_index}"
        _ir_journal_out="$IR_ROOT/01_raw/logs/journal_lookback.raw"
        _ir_journal_err="$IR_ROOT/01_raw/logs/journal_lookback.stderr.raw"
        if [ "$_ir_log_reference_valid" -eq 1 ]; then
            _ir_journal_since="@$_ir_log_lookback_cutoff"
            _ir_journal_decision=SELECTED_REFERENCE_EPOCH_LOOKBACK
        else
            _ir_journal_since="-${LOOKBACK_DAYS} days"
            _ir_journal_decision=SELECTED_HOST_RELATIVE_LOOKBACK
        fi
        ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" \
            "$_ir_journal_out" "$_ir_journal_err" \
            journalctl --no-pager -o short-iso-precise --since "$_ir_journal_since"
        _ir_journal_rc=$?
        _ir_journal_refs=''
        if [ -f "$_ir_journal_out" ]; then
            ir_record_output 01_raw/logs/journal_lookback.raw
            _ir_journal_refs=01_raw/logs/journal_lookback.raw
        fi
        if [ -s "$_ir_journal_err" ]; then
            ir_record_output 01_raw/logs/journal_lookback.stderr.raw
            [ -z "$_ir_journal_refs" ] || _ir_journal_refs="${_ir_journal_refs},"
            _ir_journal_refs="${_ir_journal_refs}01_raw/logs/journal_lookback.stderr.raw"
        fi
        case $_ir_journal_rc in
            0) _ir_journal_status=SUCCESS; _ir_journal_gap=NONE; _ir_log_ok=$((_ir_log_ok + 1)) ;;
            124) _ir_journal_status=BOUNDED_TIME; _ir_journal_gap=COMMAND_TIMEOUT; _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_time=$((_ir_log_bounded_time + 1)) ;;
            125) _ir_journal_status=BOUNDED_BYTES; _ir_journal_gap=OUTPUT_LIMIT; _ir_log_bounded=$((_ir_log_bounded + 1)); _ir_log_bounded_bytes=$((_ir_log_bounded_bytes + 1)) ;;
            *) _ir_journal_status=PARTIAL; _ir_journal_gap=COMMAND_FAILED; _ir_log_fail=$((_ir_log_fail + 1)) ;;
        esac
        printf '%s\tJOURNALCTL_RENDERED\tNOT_APPLICABLE\tNOT_APPLICABLE\tNOT_APPLICABLE\tNOT_APPLICABLE\tNOT_APPLICABLE\t%s\t%s\t%s\tRENDERED_TEXT\t%s\t%s\t%s\n' \
            "$_ir_journal_id" "$_ir_journal_decision" "$_ir_journal_status" "$_ir_journal_status" "${_ir_journal_refs:-NONE}" \
            "$_ir_journal_gap" "$DEEP_LOOKBACK_DAYS" >> "$IR_ROOT/01_raw/logs/source_index.tsv"

        ir_run_bounded_command 30 "$MAX_LOG_FILE_BYTES" \
            "$IR_ROOT/01_raw/logs/journal_list_boots.raw" \
            "$IR_ROOT/01_raw/logs/journal_list_boots.stderr.raw" \
            journalctl --list-boots --no-pager
        [ -f "$IR_ROOT/01_raw/logs/journal_list_boots.raw" ] && ir_record_output 01_raw/logs/journal_list_boots.raw || :
        [ -s "$IR_ROOT/01_raw/logs/journal_list_boots.stderr.raw" ] && ir_record_output 01_raw/logs/journal_list_boots.stderr.raw || :
        ir_run_bounded_command 30 "$MAX_LOG_FILE_BYTES" \
            "$IR_ROOT/01_raw/logs/journal_disk_usage.raw" \
            "$IR_ROOT/01_raw/logs/journal_disk_usage.stderr.raw" \
            journalctl --disk-usage
        [ -f "$IR_ROOT/01_raw/logs/journal_disk_usage.raw" ] && ir_record_output 01_raw/logs/journal_disk_usage.raw || :
        [ -s "$IR_ROOT/01_raw/logs/journal_disk_usage.stderr.raw" ] && ir_record_output 01_raw/logs/journal_disk_usage.stderr.raw || :
    fi

    ir_record_output 01_raw/logs/source_index.tsv
    if [ "$_ir_log_index" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_LOG_SOURCE_PRESENT
    elif [ "$_ir_log_identity_changed" -gt 0 ]; then
        ir_set_action_status PARTIAL LOG_SOURCE_IDENTITY_CHANGED
    elif [ "$_ir_log_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_LOG_SOURCES_FAILED
    elif [ $((_ir_log_bounded_time + _ir_log_omitted_time)) -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME LOG_ACQUISITION_TIME_BOUND
    elif [ $((_ir_log_bounded_bytes + _ir_log_omitted_bytes)) -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES LOG_ACQUISITION_BYTE_BOUND
    elif [ $((_ir_log_bounded_count + _ir_log_omitted_count)) -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT LOG_ACQUISITION_COUNT_BOUND
    elif [ "$_ir_log_omitted_window" -gt 0 ]; then
        ir_set_action_status SUCCESS LOG_BASELINE_CAPTURED_POLICY_FILTERED
    elif [ "$_ir_log_identity_degraded" -gt 0 ]; then
        ir_set_action_status SUCCESS LOG_BASELINE_CAPTURED_IDENTITY_DEGRADED
    else
        ir_set_action_status SUCCESS LOG_BASELINE_CAPTURED
    fi
    printf 'log_sources=%s complete=%s identity_degraded=%s identity_changed=%s bounded=%s omitted=%s policy_omitted_window=%s bounded_time=%s bounded_bytes=%s bounded_count=%s failures=%s deep_lookback_days=%s\n' \
        "$_ir_log_index" "$_ir_log_ok" "$_ir_log_identity_degraded" "$_ir_log_identity_changed" \
        "$_ir_log_bounded" "$_ir_log_omitted" \
        "$_ir_log_omitted_window" "$((_ir_log_bounded_time + _ir_log_omitted_time))" \
        "$((_ir_log_bounded_bytes + _ir_log_omitted_bytes))" \
        "$((_ir_log_bounded_count + _ir_log_omitted_count))" \
        "$_ir_log_fail" "$DEEP_LOOKBACK_DAYS"
    return 0
}

# END collector/modules/logs.sh

# BEGIN collector/modules/filesystem.sh
# Mount-aware, resource-bounded filesystem coverage.  This module captures
# broad metadata only on the system filesystem.  Large local data mounts,
# remote mounts, and virtual mounts receive inventory plus small, fixed-depth
# targeted metadata so capacity cannot turn into an unbounded traversal.

ir_filesystem_policy() {
    case $PROFILE in
        quick)
            IR_FS_SYSTEM_TIMEOUT=90
            IR_FS_SYSTEM_BYTES=67108864
            IR_FS_TARGET_TIMEOUT=15
            IR_FS_TARGET_BYTES=8388608
            IR_FS_MOUNT_COUNT_LIMIT=256
            IR_FS_CANDIDATE_TIMEOUT=30
            IR_FS_CANDIDATE_BYTES=16777216
            IR_FS_CANDIDATE_COUNT_PER_ROOT=64
            ;;
        standard)
            IR_FS_SYSTEM_TIMEOUT=300
            IR_FS_SYSTEM_BYTES=536870912
            IR_FS_TARGET_TIMEOUT=30
            IR_FS_TARGET_BYTES=33554432
            IR_FS_MOUNT_COUNT_LIMIT=1024
            IR_FS_CANDIDATE_TIMEOUT=90
            IR_FS_CANDIDATE_BYTES=67108864
            IR_FS_CANDIDATE_COUNT_PER_ROOT=256
            ;;
        extended)
            IR_FS_SYSTEM_TIMEOUT=900
            IR_FS_SYSTEM_BYTES=2147483648
            IR_FS_TARGET_TIMEOUT=90
            IR_FS_TARGET_BYTES=134217728
            IR_FS_MOUNT_COUNT_LIMIT=4096
            IR_FS_CANDIDATE_TIMEOUT=300
            IR_FS_CANDIDATE_BYTES=268435456
            IR_FS_CANDIDATE_COUNT_PER_ROOT=1024
            ;;
        *)
            IR_FS_SYSTEM_TIMEOUT=300
            IR_FS_SYSTEM_BYTES=536870912
            IR_FS_TARGET_TIMEOUT=30
            IR_FS_TARGET_BYTES=33554432
            IR_FS_MOUNT_COUNT_LIMIT=1024
            IR_FS_CANDIDATE_TIMEOUT=90
            IR_FS_CANDIDATE_BYTES=67108864
            IR_FS_CANDIDATE_COUNT_PER_ROOT=256
            ;;
    esac
    # The public --per-root-timeout option is loaded into
    # FILESYSTEM_ROOT_TIMEOUT_SEC.  Apply that common ceiling to both broad
    # system-root and targeted data-root metadata walks before honoring any
    # more specific internal override.
    if ir_is_uint "${FILESYSTEM_ROOT_TIMEOUT_SEC-}" && \
       [ "$FILESYSTEM_ROOT_TIMEOUT_SEC" -gt 0 ]; then
        IR_FS_SYSTEM_TIMEOUT=$FILESYSTEM_ROOT_TIMEOUT_SEC
        IR_FS_TARGET_TIMEOUT=$FILESYSTEM_ROOT_TIMEOUT_SEC
    fi
    if ir_is_uint "${FILESYSTEM_SYSTEM_ROOT_TIMEOUT_SEC-}" && [ "$FILESYSTEM_SYSTEM_ROOT_TIMEOUT_SEC" -gt 0 ]; then
        IR_FS_SYSTEM_TIMEOUT=$FILESYSTEM_SYSTEM_ROOT_TIMEOUT_SEC
    fi
    if ir_is_uint "${MAX_FILESYSTEM_SYSTEM_METADATA_BYTES-}" && [ "$MAX_FILESYSTEM_SYSTEM_METADATA_BYTES" -gt 0 ]; then
        IR_FS_SYSTEM_BYTES=$MAX_FILESYSTEM_SYSTEM_METADATA_BYTES
    fi
    if ir_is_uint "${FILESYSTEM_TARGET_ROOT_TIMEOUT_SEC-}" && [ "$FILESYSTEM_TARGET_ROOT_TIMEOUT_SEC" -gt 0 ]; then
        IR_FS_TARGET_TIMEOUT=$FILESYSTEM_TARGET_ROOT_TIMEOUT_SEC
    fi
    if ir_is_uint "${MAX_FILESYSTEM_TARGET_METADATA_BYTES-}" && [ "$MAX_FILESYSTEM_TARGET_METADATA_BYTES" -gt 0 ]; then
        IR_FS_TARGET_BYTES=$MAX_FILESYSTEM_TARGET_METADATA_BYTES
    fi
    if ir_is_uint "${MAX_FILESYSTEM_MOUNTS-}" && [ "$MAX_FILESYSTEM_MOUNTS" -gt 0 ]; then
        IR_FS_MOUNT_COUNT_LIMIT=$MAX_FILESYSTEM_MOUNTS
    fi
    if ir_is_uint "${FILESYSTEM_CANDIDATE_TIMEOUT_SEC-}" && [ "$FILESYSTEM_CANDIDATE_TIMEOUT_SEC" -gt 0 ]; then
        IR_FS_CANDIDATE_TIMEOUT=$FILESYSTEM_CANDIDATE_TIMEOUT_SEC
    fi
    if ir_is_uint "${MAX_FILESYSTEM_CANDIDATE_DISCOVERY_BYTES-}" && [ "$MAX_FILESYSTEM_CANDIDATE_DISCOVERY_BYTES" -gt 0 ]; then
        IR_FS_CANDIDATE_BYTES=$MAX_FILESYSTEM_CANDIDATE_DISCOVERY_BYTES
    fi
    if ir_is_uint "${MAX_FILESYSTEM_CANDIDATES_PER_ROOT-}" && [ "$MAX_FILESYSTEM_CANDIDATES_PER_ROOT" -gt 0 ]; then
        IR_FS_CANDIDATE_COUNT_PER_ROOT=$MAX_FILESYSTEM_CANDIDATES_PER_ROOT
    elif ir_is_uint "${MAX_FILE_CANDIDATES_PER_ROOT-}" && [ "$MAX_FILE_CANDIDATES_PER_ROOT" -gt 0 ]; then
        IR_FS_CANDIDATE_COUNT_PER_ROOT=$MAX_FILE_CANDIDATES_PER_ROOT
    fi
}

ir_write_filesystem_candidate_helper() {
    _ir_fch_path=$1
    cat > "$_ir_fch_path" <<'IR_FILESYSTEM_CANDIDATE_HELPER'
#!/bin/sh
set -u
root_id=$1
reason=$2
priority=$3
requested_level=$4
candidate_dir=$5
candidate_index=$6
root_state=$7
max_count=$8
provenance_roots=$9
provenance_locator_dir=${10}
provenance_state=${11}
provenance_runtime_dir=${12}
scan_root=${13}
ir_root=${14}
shift 14
source_path=$1

# A previous LinuxIR output is derived evidence.  It may be ignored only when
# its control plane and complete manifest are internally consistent; otherwise
# the normal candidate path below is used (fail-open).
fch_hex() {
    command -v od >/dev/null 2>&1 || return 1
    printf '%s' "$1" | od -An -v -tx1 2>/dev/null | tr -d ' \n'
}
fch_json() {
    command -v sed >/dev/null 2>&1 || return 127
    sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$2" 2>/dev/null | sed -n '1p'
}
fch_manifest_digest() {
    fch_manifest_value=''
    while IFS=' ' read -r fch_hash fch_path fch_extra || [ -n "${fch_hash-}${fch_path-}" ]; do
        [ "$fch_path" = "$2" ] || continue
        fch_manifest_value=$fch_hash
        break
    done < "$1"
    case $fch_manifest_value in
        ''|*[!0123456789abcdefABCDEF]*) return 1 ;;
    esac
    [ "${#fch_manifest_value}" -eq 64 ] || return 1
    printf '%s\n' "$fch_manifest_value" | tr 'A-F' 'a-f'
}
fch_root_identity() {
    stat -Lc '%d:%i:%s:%Y:%f:%u' -- "$1" 2>/dev/null || stat -L -c '%d:%i:%s:%Y:%f:%u' "$1" 2>/dev/null
}
fch_validate_package() {
    fch_pkg=$1
    fch_reason=UNVERIFIED_STRUCTURE
    fch_pre=$(fch_root_identity "$fch_pkg" 2>/dev/null) || { fch_reason=ROOT_IDENTITY_UNAVAILABLE; return 1; }
    fch_euid=$(id -u 2>/dev/null) || { fch_reason=EUID_UNAVAILABLE; return 127; }
    fch_owner=${fch_pre##*:}
    case $fch_owner in ''|*[!0-9]*) fch_reason=ROOT_OWNER_UNAVAILABLE; return 1 ;; esac
    [ "$fch_owner" = "$fch_euid" ] || { fch_reason=ROOT_OWNER_MISMATCH; return 1; }
    [ -d "$fch_pkg" ] && [ ! -L "$fch_pkg" ] || { fch_reason=ROOT_NOT_DIRECTORY; return 1; }
    for fch_marker in README.txt SHA256SUMS 00_case/schema_manifest.json 00_case/collector_identity.tsv 00_case/evidence_integrity_state.json analyzer_requirements/required_release.json 99_diagnostics/self_image.tsv 99_diagnostics/collector_self_pinned.sh; do
        [ -f "$fch_pkg/$fch_marker" ] && [ ! -L "$fch_pkg/$fch_marker" ] && [ -r "$fch_pkg/$fch_marker" ] || { fch_reason=MISSING_CONTROL_FILE; return 1; }
    done
    command -v sha256sum >/dev/null 2>&1 || { fch_reason=SHA256SUM_UNAVAILABLE; return 127; }
    command -v awk >/dev/null 2>&1 || { fch_reason=AWK_UNAVAILABLE; return 127; }
    (find "$fch_pkg" -maxdepth 0 -perm -0022 -print -quit 2>/dev/null | grep -q .) && { fch_reason=ROOT_DAC_WEAK; return 1; }
    [ "$(sed -n '1p' "$fch_pkg/README.txt" 2>/dev/null)" = 'Linux IR evidence package' ] || { fch_reason=README_MISMATCH; return 1; }
    [ "$(fch_json schema_id "$fch_pkg/00_case/schema_manifest.json")" = linux-ir-evidence ] || { fch_reason=SCHEMA_ID_MISMATCH; return 1; }
    fch_release=$(fch_json release_id "$fch_pkg/00_case/schema_manifest.json")
    fch_schema=$(fch_json schema_version "$fch_pkg/00_case/schema_manifest.json")
    [ -n "$fch_release" ] && [ "$fch_release" = "$(fch_json release_id "$fch_pkg/analyzer_requirements/required_release.json")" ] && [ "$fch_release" = "$(fch_json release_id "$fch_pkg/00_case/evidence_integrity_state.json")" ] || { fch_reason=RELEASE_MISMATCH; return 1; }
    [ -n "$fch_schema" ] && [ "$fch_schema" = "$(fch_json schema_version "$fch_pkg/analyzer_requirements/required_release.json")" ] && [ "$fch_schema" = "$(fch_json schema_version "$fch_pkg/00_case/evidence_integrity_state.json")" ] || { fch_reason=SCHEMA_VERSION_MISMATCH; return 1; }
    fch_tab=$(printf '\t')
    grep -F -x "state${fch_tab}PINNED" "$fch_pkg/99_diagnostics/self_image.tsv" >/dev/null 2>&1 || { fch_reason=SELF_IMAGE_NOT_PINNED; return 1; }
    grep -F -x "destination_ref${fch_tab}99_diagnostics/collector_self_pinned.sh" "$fch_pkg/99_diagnostics/self_image.tsv" >/dev/null 2>&1 || { fch_reason=SELF_IMAGE_TARGET_MISMATCH; return 1; }
    exec 3< "$fch_pkg/00_case/collector_identity.tsv" || { fch_reason=IDENTITY_UNREADABLE; return 1; }
    IFS= read -r fch_header <&3 || { exec 3<&-; fch_reason=IDENTITY_HEADER_MISSING; return 1; }
    IFS="$fch_tab" read -r fch_pid fch_ppid fch_path fch_collector fch_extra <&3 || { exec 3<&-; fch_reason=IDENTITY_ROW_MISSING; return 1; }
    exec 3<&-
    [ "$fch_header" = "collector_pid${fch_tab}collector_ppid${fch_tab}collector_path_hex${fch_tab}collector_sha256" ] || { fch_reason=IDENTITY_HEADER_INVALID; return 1; }
    case $fch_collector in ''|*[!0123456789abcdefABCDEF]*) fch_reason=IDENTITY_HASH_INVALID; return 1 ;; esac
    [ "${#fch_collector}" -eq 64 ] || { fch_reason=IDENTITY_HASH_INVALID; return 1; }
    [ "$(fch_manifest_digest "$fch_pkg/SHA256SUMS" './99_diagnostics/collector_self_pinned.sh')" = "$(printf '%s' "$fch_collector" | tr 'A-F' 'a-f')" ] || { fch_reason=PINNED_IMAGE_NOT_MANIFESTED; return 1; }
    fch_manifest_count=$(awk 'NF != 2 || length($1) != 64 || $1 ~ /[^0-9a-fA-F]/ || $2 !~ /^\.\// || $2 ~ /(^|\/)\.\.(\/|$)/ || $2 ~ /\/\// || $2 ~ /[^A-Za-z0-9_.\/-]/ || seen[$2]++ { bad=1; next } { count++ } END { if (bad || count < 1) exit 1; print count }' "$fch_pkg/SHA256SUMS" 2>/dev/null) || { fch_reason=MANIFEST_FORMAT_INVALID; return 1; }
    fch_count_file="$provenance_runtime_dir/count.$$"
    fch_special_file="$provenance_runtime_dir/special.$$"
    (cd "$fch_pkg" && find . -type f ! -path './SHA256SUMS' -exec sh -c 'for fch_item do printf x; done' sh {} +) > "$fch_count_file" 2>/dev/null || { rm -f -- "$fch_count_file" "$fch_special_file" 2>/dev/null || :; fch_reason=FILE_INVENTORY_FAILED; return 1; }
    (cd "$fch_pkg" && find . ! -type d ! -type f -print -quit) > "$fch_special_file" 2>/dev/null || { rm -f -- "$fch_count_file" "$fch_special_file" 2>/dev/null || :; fch_reason=SPECIAL_ENTRY_PRESENT; return 1; }
    fch_actual_count=$(wc -c < "$fch_count_file" 2>/dev/null | tr -d '[:space:]') || fch_actual_count=0
    [ -n "$fch_actual_count" ] || fch_actual_count=0
    [ ! -s "$fch_special_file" ] 2>/dev/null || { rm -f -- "$fch_count_file" "$fch_special_file" 2>/dev/null || :; fch_reason=SPECIAL_ENTRY_PRESENT; return 1; }
    rm -f -- "$fch_count_file" "$fch_special_file" 2>/dev/null || :
    [ "$fch_actual_count" = "$fch_manifest_count" ] || { fch_reason=MANIFEST_FILE_SET_MISMATCH; return 1; }
    (cd "$fch_pkg" && sha256sum -c SHA256SUMS >/dev/null 2>&1) || { fch_reason=MANIFEST_CONTENT_MISMATCH; return 1; }
    fch_post=$(fch_root_identity "$fch_pkg" 2>/dev/null) || { fch_reason=ROOT_IDENTITY_UNAVAILABLE_POST; return 1; }
    [ "$fch_pre" = "$fch_post" ] || { fch_reason=ROOT_CHANGED_DURING_VALIDATION; return 1; }
    FCH_PACKAGE_PRE=$fch_pre
    FCH_PACKAGE_POST=$fch_post
    FCH_PACKAGE_RELEASE=$fch_release
    FCH_PACKAGE_SCHEMA=$fch_schema
    FCH_PACKAGE_COLLECTOR=$(printf '%s' "$fch_collector" | tr 'A-F' 'a-f')
    FCH_PACKAGE_REASON=CONTROL_PLANE_AND_MANIFEST_VERIFIED
    return 0
}
fch_cached_package() {
    FCH_CACHED_ID=''
    FCH_CACHED_STATUS=''
    FCH_CACHED_HEX=''
    FCH_CACHED_LEN=0
    fch_cached_rejected=0
    [ -r "$provenance_roots" ] || return 1
    fch_source_hex=$1
    [ "$fch_source_hex" != UNAVAILABLE ] || return 1
    fch_tab=$(printf '\t')
    while IFS="$fch_tab" read -r fch_id fch_mount fch_hex fch_locator fch_status fch_rest; do
        [ "$fch_id" = container_id ] && continue
        case $fch_source_hex in
            "$fch_hex"|"$fch_hex"2f*)
                fch_len=${#fch_hex}
                if [ "$fch_status" = VERIFIED ]; then
                    fch_cached_identity=${fch_rest##*"$fch_tab"}
                    fch_cached_root=''
                    [ -r "$provenance_locator_dir/${fch_id}.path.raw" ] && IFS= read -r fch_cached_root < "$provenance_locator_dir/${fch_id}.path.raw" || :
                    fch_current_identity=''
                    [ -n "$fch_cached_root" ] && fch_current_identity=$(fch_root_identity "$fch_cached_root" 2>/dev/null) || :
                    if [ -n "$fch_cached_identity" ] && [ "$fch_current_identity" = "$fch_cached_identity" ]; then
                        if [ "$fch_len" -ge "$FCH_CACHED_LEN" ]; then
                            FCH_CACHED_ID=$fch_id
                            FCH_CACHED_STATUS=VERIFIED
                            FCH_CACHED_HEX=$fch_hex
                            FCH_CACHED_LEN=$fch_len
                        fi
                    else
                        fch_cached_rejected=1
                    fi
                else
                    fch_cached_rejected=1
                fi
                ;;
        esac
    done < "$provenance_roots"
    [ -n "$FCH_CACHED_ID" ] && return 0
    if [ "$fch_cached_rejected" -eq 1 ]; then
        FCH_CACHED_STATUS=REJECTED
        return 0
    fi
    return 1
}
fch_register_package() {
    fch_pkg=$1
    fch_status=$2
    fch_reason=$3
    fch_hex=$(fch_hex "$fch_pkg" 2>/dev/null) || return 1
    [ -n "$fch_hex" ] || return 1
    # The root path identity is the stable registration key.  Using it rather
    # than a mutable counter prevents a failed state-file update from causing
    # a later registration to overwrite an earlier locator.
    fch_id="prior_${fch_hex}"
    fch_locator="$provenance_locator_dir/${fch_id}.path.raw"
    fch_locator_tmp="${fch_locator}.tmp.$$"
    if ! printf '%s' "$fch_pkg" > "$fch_locator_tmp" 2>/dev/null || ! mv -- "$fch_locator_tmp" "$fch_locator" 2>/dev/null; then
        rm -f -- "$fch_locator_tmp" 2>/dev/null || :
        return 1
    fi
    fch_locator_ref="01_raw/filesystem/prior_evidence_locators/${fch_id}.path.raw"
    fch_row=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$fch_id" "$root_id" "$fch_hex" "$fch_locator_ref" "$fch_status" "$fch_reason" \
        "${FCH_PACKAGE_RELEASE-UNKNOWN}" "${FCH_PACKAGE_SCHEMA-UNKNOWN}" "${FCH_PACKAGE_COLLECTOR-UNKNOWN}" \
        "${FCH_PACKAGE_POST-UNKNOWN}") || {
        rm -f -- "$fch_locator" 2>/dev/null || :
        return 1
    }
    fch_ledger_tmp="${provenance_roots}.tmp.$$"
    if ! cat "$provenance_roots" > "$fch_ledger_tmp" 2>/dev/null || \
       ! printf '%s\n' "$fch_row" >> "$fch_ledger_tmp" 2>/dev/null; then
        rm -f -- "$fch_ledger_tmp" "$fch_locator" 2>/dev/null || :
        return 1
    fi
    if ! mv -- "$fch_ledger_tmp" "$provenance_roots" 2>/dev/null; then
        rm -f -- "$fch_ledger_tmp" "$fch_locator" 2>/dev/null || :
        return 1
    fi
    # This counter is diagnostic only; the ledger and locator above are the
    # authoritative registration.  A failure here must not turn a recorded
    # decision into an un-audited suppression.
    fch_next=0
    [ -r "$provenance_state" ] && IFS=' ' read -r fch_next < "$provenance_state" || :
    case $fch_next in ''|*[!0-9]*) fch_next=0 ;; esac
    fch_next=$((fch_next + 1))
    printf '%s\n' "$fch_next" > "${provenance_state}.tmp.$$" 2>/dev/null && \
        mv -- "${provenance_state}.tmp.$$" "$provenance_state" 2>/dev/null || \
        rm -f -- "${provenance_state}.tmp.$$" 2>/dev/null || :
    return 0
}
fch_find_package() {
    fch_source=$1
    fch_source_hex=$2
    FCH_PACKAGE_STATUS=''
    if fch_cached_package "$fch_source_hex"; then
        FCH_PACKAGE_STATUS=$FCH_CACHED_STATUS
        return 0
    fi
    fch_parent=${fch_source%/*}
    [ -n "$fch_parent" ] || fch_parent=/
    while :; do
        if [ -f "$fch_parent/SHA256SUMS" ] && [ -f "$fch_parent/00_case/collector_identity.tsv" ]; then
            FCH_PACKAGE_PRE=UNKNOWN
            FCH_PACKAGE_POST=UNKNOWN
            FCH_PACKAGE_RELEASE=UNKNOWN
            FCH_PACKAGE_SCHEMA=UNKNOWN
            FCH_PACKAGE_COLLECTOR=UNKNOWN
            if fch_validate_package "$fch_parent"; then
                if fch_register_package "$fch_parent" VERIFIED "$FCH_PACKAGE_REASON"; then
                    FCH_PACKAGE_STATUS=VERIFIED
                    return 0
                fi
                FCH_PACKAGE_STATUS=REGISTRATION_FAILED
                return 1
            else
                fch_register_package "$fch_parent" REJECTED "${fch_reason-UNVERIFIED_STRUCTURE}" || :
            fi
        fi
        { [ "$fch_parent" = "$scan_root" ] || [ "$fch_parent" = / ]; } && break
        fch_next=${fch_parent%/*}
        [ -n "$fch_next" ] || fch_next=/
        [ "$fch_next" != "$fch_parent" ] || break
        fch_parent=$fch_next
    done
    return 1
}
fch_process() {
 source_path=$1
 case $source_path in
     "$ir_root"|"$ir_root"/*) return 0 ;;
 esac
 [ "${IR_COLLECTOR_SOURCE_PATH-}" != "$source_path" ] || return 0
 [ "${IR_SELF_PATH-}" != "$source_path" ] || return 0
 fch_current_reason=$reason
 fch_current_priority=$priority
 source_hex=UNAVAILABLE
 source_hex=$(fch_hex "$source_path" 2>/dev/null) || source_hex=UNAVAILABLE
 if [ "$source_hex" != UNAVAILABLE ] && fch_find_package "$source_path" "$source_hex" && [ "$FCH_PACKAGE_STATUS" = VERIFIED ]; then
     count=0
     omitted=0
     suppressed=0
     [ -r "$root_state" ] && IFS=' ' read -r count omitted suppressed < "$root_state" || :
     case $count in ''|*[!0-9]*) count=0 ;; esac
     case $omitted in ''|*[!0-9]*) omitted=0 ;; esac
     case $suppressed in ''|*[!0-9]*) suppressed=0 ;; esac
     suppressed=$((suppressed + 1))
     tmp="${root_state}.tmp.$$"
     if printf '%s %s %s\n' "$count" "$omitted" "$suppressed" > "$tmp" 2>/dev/null && mv -- "$tmp" "$root_state" 2>/dev/null; then
         return 0
     fi
     rm -f -- "$tmp" 2>/dev/null || :
     # If the suppression audit cannot be committed, fail open and continue
     # through ordinary candidate discovery for this path.
 fi
if [ "$fch_current_reason" = TRANSIENT_CONTENT_PROBE ]; then
    command -v dd >/dev/null 2>&1 || return 0
    command -v od >/dev/null 2>&1 || return 0
    header_hex=$(dd if="$source_path" bs=4 count=1 2>/dev/null | od -An -v -tx1 2>/dev/null | tr -d ' \n') || return 0
    case $header_hex in
        7f454c46*) fch_current_reason=ELF_IN_TRANSIENT_STORAGE; fch_current_priority=10 ;;
        2321*) fch_current_reason=SCRIPT_IN_TRANSIENT_STORAGE; fch_current_priority=20 ;;
        *) return 0 ;;
    esac
fi
count=0
omitted=0
suppressed=0
if [ -r "$root_state" ]; then
    IFS=' ' read -r count omitted suppressed < "$root_state" || :
fi
case $count in ''|*[!0-9]*) count=0 ;; esac
case $omitted in ''|*[!0-9]*) omitted=0 ;; esac
case $suppressed in ''|*[!0-9]*) suppressed=0 ;; esac
if [ "$count" -ge "$max_count" ]; then
    omitted=$((omitted + 1))
    tmp="${root_state}.tmp.$$"
    printf '%s %s %s\n' "$count" "$omitted" "$suppressed" > "$tmp" && mv -- "$tmp" "$root_state"
    return 0
fi
count=$((count + 1))
candidate_id=$(printf '%s_candidate_%08d' "$root_id" "$count")
locator="$candidate_dir/${candidate_id}.path.raw"
if ! printf '%s' "$source_path" > "$locator" 2>/dev/null; then
    omitted=$((omitted + 1))
    tmp="${root_state}.tmp.$$"
    printf '%s %s %s\n' "$count" "$omitted" "$suppressed" > "$tmp" && mv -- "$tmp" "$root_state"
    return 1
fi
path_hex=$source_hex
locator_ref="01_raw/filesystem/candidate_locators/${candidate_id}.path.raw"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$candidate_id" "$root_id" HOST_FILESYSTEM "$fch_current_reason" "$fch_current_priority" \
    "$path_hex" "$locator_ref" "$requested_level" >> "$candidate_index"
tmp="${root_state}.tmp.$$"
printf '%s %s %s\n' "$count" "$omitted" "$suppressed" > "$tmp" && mv -- "$tmp" "$root_state"
return 0
}
helper_rc=0
for source_path do
    fch_process "$source_path" || helper_rc=1
done
exit "$helper_rc"
IR_FILESYSTEM_CANDIDATE_HELPER
    chmod 700 "$_ir_fch_path" 2>/dev/null || return 1
}

ir_filesystem_discover_candidates() {
    _ir_fdc_root_id=$1
    _ir_fdc_class=$2
    _ir_fdc_mountpoint=$3
    _ir_fdc_recovery=${IR_PROCESS_RAW_RECOVERY_ROOT:-${IR_ROOT}.process_raw_recovery}
    _ir_fdc_provenance_roots="$IR_ROOT/99_diagnostics/prior_evidence_roots.tsv"
    _ir_fdc_provenance_locator_dir="$IR_ROOT/01_raw/filesystem/prior_evidence_locators"
    _ir_fdc_provenance_state="$IR_ROOT/99_diagnostics/prior_evidence_state.raw"
    _ir_fdc_provenance_runtime="$IR_ROOT/99_diagnostics/prior_evidence_runtime"
    [ -r "$_ir_fdc_provenance_roots" ] || printf 'container_id\tmount_root_id\troot_path_hex\tlocator_raw_ref\tstatus\treason\trelease_id\tschema_version\tcollector_sha256\troot_identity\n' > "$_ir_fdc_provenance_roots"
    [ -r "$_ir_fdc_provenance_state" ] || printf '0\n' > "$_ir_fdc_provenance_state"
    mkdir -p -- "$_ir_fdc_provenance_locator_dir" "$_ir_fdc_provenance_runtime"
    _ir_fdc_state="$IR_ROOT/99_diagnostics/${_ir_fdc_root_id}_candidate_state.raw"
    printf '0 0 0\n' > "$_ir_fdc_state"
    _ir_fdc_out="$IR_ROOT/99_diagnostics/${_ir_fdc_root_id}_candidate_discovery.stdout.raw"
    _ir_fdc_err="$IR_ROOT/99_diagnostics/${_ir_fdc_root_id}_candidate_discovery.stderr.raw"
    IR_FS_CANDIDATE_STATUS=EMPTY_VALIDATED
    IR_FS_CANDIDATE_GAP=NONE
    IR_FS_CANDIDATE_DISCOVERED=0
    IR_FS_CANDIDATE_OMITTED=0
    IR_FS_CANDIDATE_SUPPRESSED=0
    case $_ir_fdc_class in
        SYSTEM|LOCAL_DATA|UNKNOWN|TRANSIENT) ;;
        *)
            IR_FS_CANDIDATE_GAP=CLASS_INVENTORY_ONLY
            return 0
            ;;
    esac
    if ! command -v find >/dev/null 2>&1 || ! command -v xargs >/dev/null 2>&1 || \
       ! find "$_ir_fdc_mountpoint" -maxdepth 0 -print0 >/dev/null 2>&1 || \
       ! xargs -0 </dev/null true >/dev/null 2>&1; then
        IR_FS_CANDIDATE_STATUS=UNSUPPORTED
        IR_FS_CANDIDATE_GAP=NUL_SAFE_PIPELINE_UNAVAILABLE
        return 127
    fi

    # Only structural evidence predicates are used.  There are no IOC names,
    # malware keywords, product paths, or host-specific exceptions here.
    # The system root pass prunes bulk data and pseudo trees because those are
    # covered as their own mounts or by the home module.
    case $_ir_fdc_class in
        SYSTEM)
            _ir_fdc_scope=SYSTEM_EVIDENCE_AREAS
            if [ "$_ir_fdc_mountpoint" = / ]; then
                _ir_fdc_tmp=/tmp
                _ir_fdc_vartmp=/var/tmp
                _ir_fdc_shm=/dev/shm
                _ir_fdc_proc=/proc
                _ir_fdc_sys=/sys
                _ir_fdc_dev=/dev
                _ir_fdc_run=/run
                _ir_fdc_home=/home
                _ir_fdc_varlib=/var/lib
                _ir_fdc_varcache=/var/cache
            else
                _ir_fdc_tmp=$(ir_path_join "$_ir_fdc_mountpoint" tmp)
                _ir_fdc_vartmp=$(ir_path_join "$_ir_fdc_mountpoint" var/tmp)
                _ir_fdc_shm=$(ir_path_join "$_ir_fdc_mountpoint" dev/shm)
                _ir_fdc_proc=$(ir_path_join "$_ir_fdc_mountpoint" proc)
                _ir_fdc_sys=$(ir_path_join "$_ir_fdc_mountpoint" sys)
                _ir_fdc_dev=$(ir_path_join "$_ir_fdc_mountpoint" dev)
                _ir_fdc_run=$(ir_path_join "$_ir_fdc_mountpoint" run)
                _ir_fdc_home=$(ir_path_join "$_ir_fdc_mountpoint" home)
                _ir_fdc_varlib=$(ir_path_join "$_ir_fdc_mountpoint" var/lib)
                _ir_fdc_varcache=$(ir_path_join "$_ir_fdc_mountpoint" var/cache)
            fi
            ir_run_bounded_command "$IR_FS_CANDIDATE_TIMEOUT" "$IR_FS_CANDIDATE_BYTES" \
                "$_ir_fdc_out" "$_ir_fdc_err" sh -c '
                    root=$1; helper=$2; root_id=$3; candidate_dir=$4; index=$5; state=$6; max_count=$7; ir_root=$8; recovery=$9; prov_roots=${10}; prov_locator=${11}; prov_state=${12}; prov_runtime=${13}
                    shift 13
                    tmp=$1; vartmp=$2; shm=$3; proc=$4; sys=$5; dev=$6; run=$7; home=$8; varlib=$9
                    shift 9
                    varcache=$1
                    # Volatile executable storage is searched first so a large
                    # normal set-id baseline cannot consume the candidate cap.
                    find "$tmp" "$vartmp" "$shm" "$run" -xdev \
                        \( -path "$ir_root" -o -path "$ir_root/*" -o \
                           -path "$recovery" -o -path "$recovery/*" \) -prune -o \
                        -type f \
                        \( -perm -0100 -o -perm -0010 -o -perm -0001 \) -print0 2>/dev/null | \
                        xargs -0 -r -n 64 "$helper" "$root_id" EXECUTABLE_IN_TRANSIENT_STORAGE 10 FULL "$candidate_dir" "$index" "$state" "$max_count" "$prov_roots" "$prov_locator" "$prov_state" "$prov_runtime" "$root" "$ir_root"
                    find "$tmp" "$vartmp" "$shm" "$run" -xdev \
                        \( -path "$ir_root" -o -path "$ir_root/*" -o \
                           -path "$recovery" -o -path "$recovery/*" \) -prune -o \
                        -type f ! \( -perm -0100 -o -perm -0010 -o -perm -0001 \) -print0 2>/dev/null | \
                        xargs -0 -r -n 64 "$helper" "$root_id" TRANSIENT_CONTENT_PROBE 20 FULL "$candidate_dir" "$index" "$state" "$max_count" "$prov_roots" "$prov_locator" "$prov_state" "$prov_runtime" "$root" "$ir_root"
                    find "$root" -xdev \
                        \( -path "$ir_root" -o -path "$ir_root/*" -o \
                           -path "$recovery" -o -path "$recovery/*" -o \
                           -path "$proc" -o -path "$proc/*" -o \
                           -path "$sys" -o -path "$sys/*" -o \
                           -path "$dev" -o -path "$dev/*" -o \
                           -path "$run" -o -path "$run/*" -o \
                           -path "$home" -o -path "$home/*" -o \
                           -path "$varlib" -o -path "$varlib/*" -o \
                           -path "$varcache" -o -path "$varcache/*" -o \
                           -path "$tmp" -o -path "$tmp/*" -o \
                           -path "$vartmp" -o -path "$vartmp/*" -o \
                           -path "$shm" -o -path "$shm/*" \) -prune -o \
                        -type f \( -perm -4000 -o -perm -2000 \) -print0 | \
                         xargs -0 -r -n 64 "$helper" "$root_id" SETID_REGULAR_FILE 80 FULL "$candidate_dir" "$index" "$state" "$max_count" "$prov_roots" "$prov_locator" "$prov_state" "$prov_runtime" "$root" "$ir_root"
                ' sh "$_ir_fdc_mountpoint" "$_ir_fs_candidate_helper" "$_ir_fdc_root_id" \
                 "$IR_ROOT/01_raw/filesystem/candidate_locators" "$_ir_fs_candidate_index" \
                 "$_ir_fdc_state" "$IR_FS_CANDIDATE_COUNT_PER_ROOT" "$IR_ROOT" \
                 "$_ir_fdc_recovery" "$_ir_fdc_provenance_roots" "$_ir_fdc_provenance_locator_dir" \
                 "$_ir_fdc_provenance_state" "$_ir_fdc_provenance_runtime" \
                 "$_ir_fdc_tmp" "$_ir_fdc_vartmp" "$_ir_fdc_shm" \
                "$_ir_fdc_proc" "$_ir_fdc_sys" "$_ir_fdc_dev" "$_ir_fdc_run" \
                "$_ir_fdc_home" "$_ir_fdc_varlib" "$_ir_fdc_varcache"
            _ir_fdc_rc=$?
            ;;
        LOCAL_DATA|UNKNOWN)
            _ir_fdc_scope=SHALLOW_STRUCTURAL_CANDIDATES
            ir_run_bounded_command "$IR_FS_CANDIDATE_TIMEOUT" "$IR_FS_CANDIDATE_BYTES" \
                "$_ir_fdc_out" "$_ir_fdc_err" sh -c '
                    root=$1; helper=$2; root_id=$3; candidate_dir=$4; index=$5; state=$6; max_count=$7; ir_root=$8; recovery=$9; prov_roots=${10}; prov_locator=${11}; prov_state=${12}; prov_runtime=${13}
                    find "$root" -xdev -maxdepth 4 \
                        \( -path "$ir_root" -o -path "$ir_root/*" -o \
                           -path "$recovery" -o -path "$recovery/*" \) -prune -o \
                        -type f \( \( -perm -4000 -o -perm -2000 \) -o \
                        \( \( -perm -0100 -o -perm -0010 -o -perm -0001 \) -a -perm -0002 \) \) \
                        -print0 | xargs -0 -r -n 64 "$helper" "$root_id" \
                         SETID_OR_WORLD_WRITABLE_EXECUTABLE 30 FULL "$candidate_dir" "$index" "$state" "$max_count" "$prov_roots" "$prov_locator" "$prov_state" "$prov_runtime" "$root" "$ir_root"
                ' sh "$_ir_fdc_mountpoint" "$_ir_fs_candidate_helper" "$_ir_fdc_root_id" \
                "$IR_ROOT/01_raw/filesystem/candidate_locators" "$_ir_fs_candidate_index" \
                 "$_ir_fdc_state" "$IR_FS_CANDIDATE_COUNT_PER_ROOT" "$IR_ROOT" \
                 "$_ir_fdc_recovery" "$_ir_fdc_provenance_roots" "$_ir_fdc_provenance_locator_dir" \
                 "$_ir_fdc_provenance_state" "$_ir_fdc_provenance_runtime"
            _ir_fdc_rc=$?
            ;;
        TRANSIENT)
            _ir_fdc_scope=TRANSIENT_STRUCTURAL_CANDIDATES
            ir_run_bounded_command "$IR_FS_CANDIDATE_TIMEOUT" "$IR_FS_CANDIDATE_BYTES" \
                "$_ir_fdc_out" "$_ir_fdc_err" sh -c '
                    root=$1; helper=$2; root_id=$3; candidate_dir=$4; index=$5; state=$6; max_count=$7; ir_root=$8; recovery=$9; prov_roots=${10}; prov_locator=${11}; prov_state=${12}; prov_runtime=${13}
                    find "$root" -xdev \
                        \( -path "$ir_root" -o -path "$ir_root/*" -o \
                           -path "$recovery" -o -path "$recovery/*" \) -prune -o \
                        -type f \( -perm -0100 -o -perm -0010 -o -perm -0001 \) -print0 2>/dev/null | \
                        xargs -0 -r -n 64 "$helper" "$root_id" EXECUTABLE_IN_TRANSIENT_STORAGE 10 FULL "$candidate_dir" "$index" "$state" "$max_count" "$prov_roots" "$prov_locator" "$prov_state" "$prov_runtime" "$root" "$ir_root"
                    find "$root" -xdev \
                        \( -path "$ir_root" -o -path "$ir_root/*" -o \
                           -path "$recovery" -o -path "$recovery/*" \) -prune -o \
                        -type f ! \( -perm -0100 -o -perm -0010 -o -perm -0001 \) -print0 2>/dev/null | \
                        xargs -0 -r -n 64 "$helper" "$root_id" TRANSIENT_CONTENT_PROBE 20 FULL "$candidate_dir" "$index" "$state" "$max_count" "$prov_roots" "$prov_locator" "$prov_state" "$prov_runtime" "$root" "$ir_root"
                ' sh "$_ir_fdc_mountpoint" "$_ir_fs_candidate_helper" "$_ir_fdc_root_id" \
                "$IR_ROOT/01_raw/filesystem/candidate_locators" "$_ir_fs_candidate_index" \
                 "$_ir_fdc_state" "$IR_FS_CANDIDATE_COUNT_PER_ROOT" "$IR_ROOT" \
                 "$_ir_fdc_recovery" "$_ir_fdc_provenance_roots" "$_ir_fdc_provenance_locator_dir" \
                 "$_ir_fdc_provenance_state" "$_ir_fdc_provenance_runtime"
            _ir_fdc_rc=$?
            ;;
    esac
    [ -s "$_ir_fdc_out" ] && ir_record_output "${_ir_fdc_out#"$IR_ROOT"/}" || :
    [ -s "$_ir_fdc_err" ] && ir_record_output "${_ir_fdc_err#"$IR_ROOT"/}" || :
    IFS=' ' read -r IR_FS_CANDIDATE_DISCOVERED IR_FS_CANDIDATE_OMITTED IR_FS_CANDIDATE_SUPPRESSED < "$_ir_fdc_state" || :
    case $IR_FS_CANDIDATE_DISCOVERED in ''|*[!0-9]*) IR_FS_CANDIDATE_DISCOVERED=0 ;; esac
    case $IR_FS_CANDIDATE_OMITTED in ''|*[!0-9]*) IR_FS_CANDIDATE_OMITTED=0 ;; esac
    case $IR_FS_CANDIDATE_SUPPRESSED in ''|*[!0-9]*) IR_FS_CANDIDATE_SUPPRESSED=0 ;; esac
    case $_ir_fdc_rc in
        0)
            if [ "$IR_FS_CANDIDATE_OMITTED" -gt 0 ]; then
                IR_FS_CANDIDATE_STATUS=BOUNDED_COUNT
                IR_FS_CANDIDATE_GAP=PER_ROOT_CANDIDATE_LIMIT
            elif [ "$IR_FS_CANDIDATE_DISCOVERED" -gt 0 ]; then
                IR_FS_CANDIDATE_STATUS=SUCCESS
            else
                IR_FS_CANDIDATE_STATUS=EMPTY_VALIDATED
            fi
            ;;
        124) IR_FS_CANDIDATE_STATUS=BOUNDED_TIME; IR_FS_CANDIDATE_GAP=DISCOVERY_TIMEOUT ;;
        125) IR_FS_CANDIDATE_STATUS=BOUNDED_BYTES; IR_FS_CANDIDATE_GAP=DISCOVERY_OUTPUT_LIMIT ;;
        *) IR_FS_CANDIDATE_STATUS=PARTIAL; IR_FS_CANDIDATE_GAP=DISCOVERY_FAILED ;;
    esac
    return 0
}

ir_mount_classify() {
    _ir_mc_fstype=$1
    _ir_mc_mountpoint=$2
    _ir_mc_source=$3
    case $_ir_mc_fstype in
        proc|procfs|sysfs|devtmpfs|devpts|cgroup|cgroup2|pstore|securityfs|selinuxfs|\
        debugfs|tracefs|configfs|fusectl|mqueue|hugetlbfs|efivarfs|\
        binfmt_misc|autofs|nsfs|bpf|rpc_pipefs)
            printf 'VIRTUAL\n'; return 0 ;;
        nfs|nfs4|cifs|smb3|sshfs|fuse.sshfs|9p|afs|ceph|glusterfs|davfs|\
        davfs2|lustre|ocfs2|gfs2)
            printf 'REMOTE\n'; return 0 ;;
    esac
    case $_ir_mc_source in
        *:/*|//*|sshfs#*) printf 'REMOTE\n'; return 0 ;;
    esac
    case $_ir_mc_fstype:$_ir_mc_mountpoint in
        tmpfs:/tmp|tmpfs:/tmp/*|tmpfs:/var/tmp|tmpfs:/var/tmp/*|tmpfs:/dev/shm|tmpfs:/dev/shm/*|\
        tmpfs:/run|tmpfs:/run/*|ramfs:/tmp|ramfs:/tmp/*|ramfs:/var/tmp|ramfs:/var/tmp/*|\
        ramfs:/dev/shm|ramfs:/dev/shm/*|ramfs:/run|ramfs:/run/*)
            printf 'TRANSIENT\n'; return 0 ;;
        tmpfs:*|ramfs:*) printf 'VIRTUAL\n'; return 0 ;;
    esac
    [ "$_ir_mc_mountpoint" != / ] || { printf 'SYSTEM\n'; return 0; }
    case $_ir_mc_fstype in
        ext2|ext3|ext4|xfs|btrfs|zfs|jfs|reiserfs|reiser4|f2fs|bcachefs|nilfs2|\
        vfat|exfat|ntfs|ntfs3|fuseblk|overlay|aufs)
            case $_ir_mc_mountpoint in
                /|/boot|/boot/*|/usr|/usr/*|/var|/var/*|/etc|/etc/*|\
                /opt|/opt/*|/srv|/srv/*|/root|/root/*|/home|/home/*|\
                /tmp|/tmp/*|/usr/local|/usr/local/*)
                    printf 'SYSTEM\n'
                    ;;
                *) printf 'LOCAL_DATA\n' ;;
            esac
            return 0
            ;;
    esac
    printf 'UNKNOWN\n'
}

ir_filesystem_read_mountinfo() {
    _ir_mr_line=$1
    _ir_mr_pre=${_ir_mr_line%% - *}
    [ "$_ir_mr_pre" != "$_ir_mr_line" ] || return 1
    _ir_mr_post=${_ir_mr_line#* - }
    set -- $_ir_mr_pre
    [ "$#" -ge 6 ] || return 1
    IR_MI_MOUNT_ID=$1
    IR_MI_PARENT_ID=$2
    IR_MI_MAJOR_MINOR=$3
    IR_MI_ROOT_ESCAPED=$4
    IR_MI_MOUNTPOINT_ESCAPED=$5
    IR_MI_MOUNT_OPTIONS=$6
    set -- $_ir_mr_post
    [ "$#" -ge 3 ] || return 1
    IR_MI_FSTYPE=$1
    IR_MI_SOURCE_ESCAPED=$2
    IR_MI_SUPER_OPTIONS=$3
    IR_MI_MOUNTPOINT=$(ir_bytes_to_shell_path "$IR_MI_MOUNTPOINT_ESCAPED" 2>/dev/null) || return 1
    IR_MI_ROOT=$(ir_bytes_to_shell_path "$IR_MI_ROOT_ESCAPED" 2>/dev/null) || return 1
    IR_MI_SOURCE=$(ir_bytes_to_shell_path "$IR_MI_SOURCE_ESCAPED" 2>/dev/null) || IR_MI_SOURCE=$IR_MI_SOURCE_ESCAPED
    return 0
}

ir_filesystem_capture_mountinfo_raw() {
    _ir_fmi_ref=01_raw/filesystem/proc_self_mountinfo.raw
    if ir_copy_raw "/proc/$$/mountinfo" "$IR_ROOT/$_ir_fmi_ref"; then
        ir_record_output "$_ir_fmi_ref"
        return 0
    fi
    return 1
}

ir_filesystem_targeted_metadata() {
    _ir_ft_root=$1
    _ir_ft_destination=$2
    _ir_ft_timeout=$3
    _ir_ft_bytes=$4
    ir_capture_find_metadata "$_ir_ft_root" "$_ir_ft_destination" \
        "$_ir_ft_timeout" "$_ir_ft_bytes" 2
}

ir_scan_filesystem_root() {
    _ir_sfr_class=$1
    _ir_sfr_hex=$2
    _ir_sfr_fstype=$3
    _ir_sfr_key=$4
    _ir_sfr_mountpoint=$5
    _ir_sfr_source_hex=$6
    _ir_root_index=$((_ir_root_index + 1))
    _ir_root_id="fs_${_ir_root_index}"
    _ir_locator="$IR_ROOT/01_raw/filesystem/${_ir_root_id}.mountpoint.raw"
    printf '%s' "$_ir_sfr_mountpoint" > "$_ir_locator"
    ir_record_output "${_ir_locator#"$IR_ROOT"/}"
    _ir_start=$(ir_now_epoch)
    _ir_destination="$IR_ROOT/01_raw/filesystem/${_ir_root_id}_metadata.nul"

    case $_ir_sfr_class in
        SYSTEM)
            _ir_strategy=BROAD_METADATA_XDEV
            ir_capture_find_metadata "$_ir_sfr_mountpoint" "$_ir_destination" \
                "$IR_FS_SYSTEM_TIMEOUT" "$IR_FS_SYSTEM_BYTES"
            _ir_rc=$?
            ;;
        LOCAL_DATA|UNKNOWN)
            _ir_strategy=TARGETED_METADATA_DEPTH_2
            ir_filesystem_targeted_metadata "$_ir_sfr_mountpoint" "$_ir_destination" \
                "$IR_FS_TARGET_TIMEOUT" "$IR_FS_TARGET_BYTES"
            _ir_rc=$?
            ;;
        REMOTE)
            _ir_strategy=INVENTORY_ONLY_REMOTE
            _ir_rc=128
            ;;
        TRANSIENT)
            _ir_strategy=TRANSIENT_METADATA_DEPTH_2
            ir_filesystem_targeted_metadata "$_ir_sfr_mountpoint" "$_ir_destination" \
                "$IR_FS_TARGET_TIMEOUT" "$IR_FS_TARGET_BYTES"
            _ir_rc=$?
            ;;
        VIRTUAL)
            _ir_strategy=INVENTORY_ONLY_VIRTUAL
            _ir_rc=128
            ;;
        *)
            _ir_strategy=INVENTORY_ONLY_UNKNOWN_CLASS
            _ir_rc=128
            ;;
    esac
    ir_filesystem_discover_candidates "$_ir_root_id" "$_ir_sfr_class" "$_ir_sfr_mountpoint" || :
    case $IR_FS_CANDIDATE_STATUS in
        BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) _ir_root_bounded=$((_ir_root_bounded + 1)) ;;
        PARTIAL|UNSUPPORTED) _ir_root_fail=$((_ir_root_fail + 1)) ;;
    esac
    _ir_end=$(ir_now_epoch)
    case $_ir_rc in
        0) _ir_status=SUCCESS; _ir_gap=NONE; _ir_root_ok=$((_ir_root_ok + 1)) ;;
        124) _ir_status=BOUNDED_TIME; _ir_gap=PER_ROOT_TIMEOUT; _ir_root_bounded=$((_ir_root_bounded + 1)) ;;
        125) _ir_status=BOUNDED_BYTES; _ir_gap=PER_ROOT_OUTPUT_LIMIT; _ir_root_bounded=$((_ir_root_bounded + 1)) ;;
        126) _ir_status=PARTIAL; _ir_gap=PATH_ONLY_METADATA_DEGRADED; _ir_root_fail=$((_ir_root_fail + 1)) ;;
        127) _ir_status=UNSUPPORTED; _ir_gap=FIND_UNAVAILABLE; _ir_root_fail=$((_ir_root_fail + 1)) ;;
        128) _ir_status=EMPTY_VALIDATED; _ir_gap=$_ir_strategy; _ir_root_inventory=$((_ir_root_inventory + 1)) ;;
        *) _ir_status=PARTIAL; _ir_gap=SCAN_FAILED; _ir_root_fail=$((_ir_root_fail + 1)) ;;
    esac
    _ir_artifact_ref=NONE
    [ ! -f "$_ir_destination" ] || _ir_artifact_ref="${_ir_destination#"$IR_ROOT"/}"
    printf '%s\tMOUNTINFO\t%s\tFILESYSTEM_%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_root_id" "$_ir_sfr_hex" "$_ir_sfr_class" "$_ir_start" "$_ir_end" \
        "$_ir_status" "$_ir_artifact_ref" >> "$IR_ROOT/00_case/coverage_by_root.tsv"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_root_id" "$_ir_sfr_class" "$_ir_sfr_hex" \
        "${_ir_locator#"$IR_ROOT"/}" "$_ir_sfr_fstype" "$_ir_sfr_source_hex" \
        "$_ir_sfr_key" "$_ir_strategy" "$_ir_start" "$_ir_end" "$_ir_status" \
        "$_ir_gap" "$_ir_artifact_ref" "$IR_FS_CANDIDATE_DISCOVERED" \
        "$IR_FS_CANDIDATE_OMITTED" "${IR_FS_CANDIDATE_STATUS}:${IR_FS_CANDIDATE_GAP}:suppressed=${IR_FS_CANDIDATE_SUPPRESSED}" >> "$_ir_mount_index"
}

module_filesystem_roots() {
    ir_filesystem_policy
    _ir_mount_index="$IR_ROOT/99_diagnostics/local_mount_roots.tsv"
    printf 'root_id\tclass\tpath_hex\tlocator_raw_ref\tfstype\tsource_hex\tmount_key\tstrategy\tstart_epoch\tend_epoch\tstatus\tgap_reason\tartifact_ref\tcandidates_discovered\tcandidates_omitted\tcandidate_state\n' \
        > "$_ir_mount_index"
    _ir_fs_candidate_index="$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
    printf 'candidate_id\troot_id\towner_id\treason\tpriority\tpath_hex\tlocator_raw_ref\trequested_level\n' \
        > "$_ir_fs_candidate_index"
    mkdir -p -- "$IR_ROOT/01_raw/filesystem/candidate_locators"
    _ir_fs_candidate_helper="$IR_ROOT/99_diagnostics/filesystem_candidate_helper.sh"
    ir_write_filesystem_candidate_helper "$_ir_fs_candidate_helper" || {
        ir_set_action_status ERROR HELPER_CREATION_FAILED
        return 1
    }
    _ir_seen='|'
    _ir_root_index=0
    _ir_root_ok=0
    _ir_root_bounded=0
    _ir_root_fail=0
    _ir_root_inventory=0
    _ir_mount_omitted=0

    if [ -r "/proc/$$/mountinfo" ]; then
        ir_filesystem_capture_mountinfo_raw || _ir_root_fail=$((_ir_root_fail + 1))
        while IFS= read -r _ir_mount_line || [ -n "$_ir_mount_line" ]
        do
            ir_filesystem_read_mountinfo "$_ir_mount_line" || {
                _ir_root_fail=$((_ir_root_fail + 1))
                continue
            }
            _ir_hex=$(ir_path_hex "$IR_MI_MOUNTPOINT" 2>/dev/null) || _ir_hex=UNAVAILABLE
            _ir_source_hex=$(ir_path_hex "$IR_MI_SOURCE" 2>/dev/null) || _ir_source_hex=UNAVAILABLE
            _ir_mount_key=$(ir_path_hex "${IR_MI_MAJOR_MINOR}:${IR_MI_ROOT}" 2>/dev/null) || _ir_mount_key=$_ir_hex
            case "$_ir_seen" in *"|$_ir_mount_key|"*) continue ;; esac
            _ir_seen="${_ir_seen}${_ir_mount_key}|"
            if [ "$((_ir_root_index + 1))" -gt "$IR_FS_MOUNT_COUNT_LIMIT" ]; then
                _ir_mount_omitted=$((_ir_mount_omitted + 1))
                continue
            fi
            [ -d "$IR_MI_MOUNTPOINT" ] || continue
            _ir_class=$(ir_mount_classify "$IR_MI_FSTYPE" "$IR_MI_MOUNTPOINT" "$IR_MI_SOURCE")
            ir_scan_filesystem_root "$_ir_class" "$_ir_hex" "$IR_MI_FSTYPE" \
                "$_ir_mount_key" "$IR_MI_MOUNTPOINT" "$_ir_source_hex"
            ir_global_time_exceeded && {
                _ir_mount_omitted=$((_ir_mount_omitted + 1))
                break
            }
        done < "/proc/$$/mountinfo"
    fi

    if [ "$_ir_root_index" -eq 0 ] && [ -d / ]; then
        _ir_hex=$(ir_path_hex / 2>/dev/null || printf UNAVAILABLE)
        ir_scan_filesystem_root SYSTEM "$_ir_hex" UNKNOWN ROOT_FALLBACK / UNAVAILABLE
    fi
    if [ "$_ir_mount_omitted" -gt 0 ]; then
        printf '%s\tOMITTED_MOUNTS\tNOT_APPLICABLE\tNONE\tUNKNOWN\tUNAVAILABLE\tNONE\tINVENTORY_LIMIT\t%s\t%s\tBOUNDED_COUNT\tMOUNT_COUNT_OR_DEADLINE_LIMIT\t01_raw/filesystem/proc_self_mountinfo.raw\t0\t%s\tNOT_RUN:MOUNT_NOT_EXPANDED\n' \
            "fs_omitted_summary" "$(ir_now_epoch)" "$(ir_now_epoch)" "$_ir_mount_omitted" \
            >> "$_ir_mount_index"
    fi
    ir_record_output 99_diagnostics/local_mount_roots.tsv
    ir_record_output 01_raw/filesystem/file_candidates.tsv
    while IFS="$IR_TAB" read -r _ir_fc_id _ir_fc_root _ir_fc_owner _ir_fc_reason _ir_fc_priority _ir_fc_hex _ir_fc_locator _ir_fc_level
    do
        [ "$_ir_fc_id" = candidate_id ] && continue
        [ -n "$_ir_fc_locator" ] && ir_record_output "$_ir_fc_locator"
    done < "$_ir_fs_candidate_index"
    ir_record_output 99_diagnostics/prior_evidence_roots.tsv
    ir_record_output 99_diagnostics/prior_evidence_state.raw
    while IFS="$IR_TAB" read -r _ir_pe_id _ir_pe_mount _ir_pe_hex _ir_pe_locator _ir_pe_status _ir_pe_rest
    do
        [ "$_ir_pe_id" = container_id ] && continue
        [ -n "$_ir_pe_locator" ] && ir_record_output "$_ir_pe_locator"
    done < "$_ir_fdc_provenance_roots"
    rm -rf -- "$_ir_fdc_provenance_runtime" 2>/dev/null || :
    rm -f -- "$_ir_fs_candidate_helper" 2>/dev/null || :
    ir_record_output 00_case/coverage_by_root.tsv
    if [ "$_ir_root_index" -eq 0 ]; then
        ir_set_action_status UNSUPPORTED NO_MOUNT_ROOT_IDENTIFIED
        return 127
    fi
    if [ "$_ir_root_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_FILESYSTEM_ROOTS_FAILED
    elif [ "$_ir_root_bounded" -gt 0 ] || [ "$_ir_mount_omitted" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME FILESYSTEM_ROOT_BUDGET_REACHED
    else
        ir_set_action_status SUCCESS FILESYSTEM_ROOTS_COVERED
    fi
    printf 'filesystem_roots=%s complete=%s bounded=%s inventory_only=%s omitted_mounts=%s failures=%s\n' \
        "$_ir_root_index" "$_ir_root_ok" "$_ir_root_bounded" \
        "$_ir_root_inventory" "$_ir_mount_omitted" "$_ir_root_fail"
    return 0
}

# END collector/modules/filesystem.sh

# BEGIN collector/modules/file_preservation.sh
# Evidence-directed filesystem preservation.
#
# This module intentionally performs no threat scoring. Upstream acquisition
# modules append structurally justified, bounded candidates to
# 01_raw/filesystem/file_candidates.tsv. This module applies a deterministic
# priority/fairness policy and reuses the content-addressed sample lifecycle.

ir_register_gap() {
    _ir_rg_domain=$1
    _ir_rg_object=$2
    _ir_rg_reason=$3
    _ir_rg_status=$4
    _ir_rg_ref=${5:-NONE}
    IR_EVIDENCE_GAP_COUNT=$((IR_EVIDENCE_GAP_COUNT + 1))
    printf 'gap_%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$IR_EVIDENCE_GAP_COUNT" "$_ir_rg_domain" "$_ir_rg_object" \
        "$_ir_rg_reason" "$_ir_rg_status" "$_ir_rg_ref" \
        >> "$IR_ROOT/00_case/evidence_gaps.tsv"
}

ir_requirement_exists() {
    _ir_re_id=$1
    if [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && [ -d "$IR_REQUIREMENT_INDEX_DIR/$_ir_re_id" ]; then
        return 0
    fi
    [ -r "$IR_ROOT/00_case/preservation_requirements.tsv" ] || return 1
    while IFS="$IR_TAB" read -r _ir_re_req _ir_re_rest
    do
        [ "$_ir_re_req" = "$_ir_re_id" ] && return 0
    done < "$IR_ROOT/00_case/preservation_requirements.tsv"
    return 1
}

ir_register_requirement() {
    _ir_rr_id=$1
    _ir_rr_class=$2
    _ir_rr_owner=$3
    _ir_rr_reason=$4
    _ir_rr_priority=$5
    _ir_rr_level=$6
    _ir_rr_locator=$7
    ir_is_safe_id "$_ir_rr_id" || return 2
    if [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && [ -d "$IR_REQUIREMENT_INDEX_DIR" ]; then
        if ! mkdir "$IR_REQUIREMENT_INDEX_DIR/$_ir_rr_id" 2>/dev/null; then
            return 0
        fi
    elif ir_requirement_exists "$_ir_rr_id"; then
        return 0
    fi
    if ! printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_rr_id" "$_ir_rr_class" "$_ir_rr_owner" "$_ir_rr_reason" \
        "$_ir_rr_priority" "$_ir_rr_level" "$_ir_rr_locator" \
        >> "$IR_ROOT/00_case/preservation_requirements.tsv"; then
        [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && rmdir "$IR_REQUIREMENT_INDEX_DIR/$_ir_rr_id" 2>/dev/null || :
        return 1
    fi
    IR_PRESERVATION_REQUIRED_COUNT=$((IR_PRESERVATION_REQUIRED_COUNT + 1))
}

ir_record_preservation_result() {
    _ir_rpr_req=$1
    _ir_rpr_attempt=$2
    _ir_rpr_outcome=$3
    _ir_rpr_artifact=$4
    _ir_rpr_hash=$5
    _ir_rpr_bytes=$6
    _ir_rpr_identity=$7
    _ir_rpr_gap=$8
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_rpr_req" "$_ir_rpr_attempt" "$_ir_rpr_outcome" "$_ir_rpr_artifact" \
        "$_ir_rpr_hash" "$_ir_rpr_bytes" "$_ir_rpr_identity" "$_ir_rpr_gap" \
        >> "$IR_ROOT/00_case/preservation_results.tsv"
    case $_ir_rpr_outcome in
        COMPLETE|EMPTY_VALIDATED) ;;
        *) ir_register_gap PRESERVATION "$_ir_rpr_attempt" "${_ir_rpr_gap:-PRESERVATION_RESULT_NONCOMPLETE}" \
            "$_ir_rpr_outcome" 00_case/preservation_results.tsv ;;
    esac
}

ir_preserve_regular_file_requirement() {
    _ir_prf_req=$1
    _ir_prf_owner=$2
    _ir_prf_kind=$3
    _ir_prf_path=$4
    _ir_prf_locator_ref=$5
    _ir_prf_attempt=$6
    ir_sample_source "file_${_ir_prf_attempt}" "$_ir_prf_owner" "$_ir_prf_kind" \
        "$_ir_prf_path" "$_ir_prf_locator_ref" "binding_${_ir_prf_attempt}" "$_ir_prf_req" \
        "${FILE_ITEM_TIMEOUT_SEC:-${SAMPLE_ITEM_TIMEOUT_SEC:-0}}"
}

ir_requirement_latest_outcome() {
    _ir_rlo_req=$1
    _ir_rlo_value=''
    while IFS="$IR_TAB" read -r _ir_rlo_row_req _ir_rlo_attempt _ir_rlo_outcome _ir_rlo_rest
    do
        [ "$_ir_rlo_row_req" = "$_ir_rlo_req" ] && _ir_rlo_value=$_ir_rlo_outcome
    done < "$IR_ROOT/00_case/preservation_results.tsv"
    [ -n "$_ir_rlo_value" ] || return 1
    printf '%s\n' "$_ir_rlo_value"
}

ir_build_file_preservation_plan_fallback() {
    _ir_bfpf_input=$1
    _ir_bfpf_output=$2
    printf 'schedule_rank\tcandidate_id\troot_id\towner_id\treason\tpriority\tpath_hex\tlocator_raw_ref\trequested_level\troot_ordinal\n' \
        > "$_ir_bfpf_output"
    _ir_bfpf_rank=0
    IR_FILE_PLAN_MALFORMED_COUNT=0
    while IFS="$IR_TAB" read -r _ir_bfpf_id _ir_bfpf_root _ir_bfpf_owner _ir_bfpf_reason _ir_bfpf_priority _ir_bfpf_hex _ir_bfpf_locator _ir_bfpf_level _ir_bfpf_extra
    do
        [ "$_ir_bfpf_id" = candidate_id ] && continue
        [ -n "$_ir_bfpf_id" ] || continue
        if [ -z "$_ir_bfpf_root" ] || [ -z "$_ir_bfpf_owner" ] || [ -z "$_ir_bfpf_reason" ] || \
           [ -z "$_ir_bfpf_priority" ] || [ -z "$_ir_bfpf_hex" ] || [ -z "$_ir_bfpf_locator" ] || \
           [ -z "$_ir_bfpf_level" ] || [ -n "$_ir_bfpf_extra" ]; then
            IR_FILE_PLAN_MALFORMED_COUNT=$((IR_FILE_PLAN_MALFORMED_COUNT + 1))
            continue
        fi
        _ir_bfpf_rank=$((_ir_bfpf_rank + 1))
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_bfpf_rank" "$_ir_bfpf_id" "$_ir_bfpf_root" "$_ir_bfpf_owner" \
            "$_ir_bfpf_reason" "$_ir_bfpf_priority" "$_ir_bfpf_hex" "$_ir_bfpf_locator" \
            "$_ir_bfpf_level" "$_ir_bfpf_rank" >> "$_ir_bfpf_output"
    done < "$_ir_bfpf_input"
}

ir_build_file_preservation_plan() {
    _ir_bfp_input=$1
    _ir_bfp_output=$2
    _ir_bfp_temp="${_ir_bfp_output}.tmp.$$"
    _ir_bfp_stderr="${_ir_bfp_output}.stderr.raw"
    _ir_bfp_work="$IR_ROOT/99_diagnostics/file_plan_work.$$"
    _ir_bfp_input_count=0
    while IFS="$IR_TAB" read -r _ir_bfp_count_id _ir_bfp_count_rest
    do
        [ "$_ir_bfp_count_id" = candidate_id ] && continue
        [ -n "$_ir_bfp_count_id" ] && _ir_bfp_input_count=$((_ir_bfp_input_count + 1))
    done < "$_ir_bfp_input"
    if command -v awk >/dev/null 2>&1 && command -v sort >/dev/null 2>&1; then
        mkdir -p -- "$_ir_bfp_work" || return 1
        if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" \
            "$_ir_bfp_temp" "$_ir_bfp_stderr" sh -c '
                tab=$1; input=$2; work=$3
                printf "schedule_rank%scandidate_id%sroot_id%sowner_id%sreason%spriority%spath_hex%slocator_raw_ref%srequested_level%sroot_ordinal\\n" \
                    "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab" "$tab"
                awk -F "$tab" "NR > 1 { if (NF != 8) exit 2; print }" "$input" > "$work/eligible" || exit 1
                sort -t "$tab" -k5,5n -k2,2 -k1,1 "$work/eligible" > "$work/sorted" || exit 1
                awk -F "$tab" -v OFS="$tab" '\''
                    {
                        key = ($6 != "" && $6 != "UNAVAILABLE") ? $6 : $7
                        if (seen[key]++) next
                        ordinal[$5 SUBSEP $2]++
                        print $5, ordinal[$5 SUBSEP $2], $2, $0
                    }
                '\'' "$work/sorted" > "$work/ranked" || exit 1
                sort -t "$tab" -k1,1n -k2,2n -k3,3 -k4,4 "$work/ranked" > "$work/ordered" || exit 1
                awk -F "$tab" -v OFS="$tab" '\''
                    { rank++; print rank, $4, $5, $6, $7, $8, $9, $10, $11, $2 }
                '\'' "$work/ordered" || exit 1
            ' sh "$IR_TAB" "$_ir_bfp_input" "$_ir_bfp_work"; then
            _ir_bfp_rc=0
        else
            _ir_bfp_rc=$?
        fi
        if [ "$_ir_bfp_rc" -eq 0 ] && [ -s "$_ir_bfp_temp" ]; then
            _ir_bfp_output_count=0
            while IFS="$IR_TAB" read -r _ir_bfp_rank _ir_bfp_rest
            do
                [ "$_ir_bfp_rank" = schedule_rank ] && continue
                ir_is_uint "$_ir_bfp_rank" && _ir_bfp_output_count=$((_ir_bfp_output_count + 1))
            done < "$_ir_bfp_temp"
            if [ "$_ir_bfp_input_count" -eq 0 ] || [ "$_ir_bfp_output_count" -gt 0 ]; then
                mv -- "$_ir_bfp_temp" "$_ir_bfp_output" || return 1
                rm -rf -- "$_ir_bfp_work" 2>/dev/null || :
                IR_FILE_PLAN_DEGRADED=0
                IR_FILE_PLAN_MALFORMED_COUNT=0
                return 0
            fi
        fi
    fi
    rm -f -- "$_ir_bfp_temp" 2>/dev/null || :
    rm -rf -- "$_ir_bfp_work" 2>/dev/null || :
    IR_FILE_PLAN_DEGRADED=1
    ir_build_file_preservation_plan_fallback "$_ir_bfp_input" "$_ir_bfp_output"
}
ir_requirement_has_terminal() {
    _ir_rht_id=$1
    [ -r "$IR_ROOT/00_case/preservation_results.tsv" ] || return 1
    while IFS="$IR_TAB" read -r _ir_rht_req _ir_rht_attempt _ir_rht_outcome _ir_rht_rest
    do
        [ "$_ir_rht_req" = "$_ir_rht_id" ] || continue
        case $_ir_rht_outcome in
            COMPLETE|EMPTY_VALIDATED|BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT|INCOMPLETE|DENIED|UNSUPPORTED|CHANGED|INTERFERED) return 0 ;;
        esac
    done < "$IR_ROOT/00_case/preservation_results.tsv"
    return 1
}

ir_reconcile_preservation_requirements() {
    IR_PRESERVATION_REQUIRED_COUNT=0
    IR_PRESERVATION_COMPLETE_COUNT=0
    IR_PRESERVATION_BOUNDED_COUNT=0
    IR_PRESERVATION_INCOMPLETE_COUNT=0
    IR_PRESERVATION_UNTERMINATED_COUNT=0
    while IFS="$IR_TAB" read -r _ir_pr_req _ir_pr_class _ir_pr_owner _ir_pr_reason _ir_pr_priority _ir_pr_level _ir_pr_locator
    do
        [ "$_ir_pr_req" = requirement_id ] && continue
        [ -n "$_ir_pr_req" ] || continue
        IR_PRESERVATION_REQUIRED_COUNT=$((IR_PRESERVATION_REQUIRED_COUNT + 1))
        _ir_pr_complete=0
        _ir_pr_bounded=0
        _ir_pr_incomplete=0
        _ir_pr_terminal=0
        while IFS="$IR_TAB" read -r _ir_res_req _ir_res_attempt _ir_res_outcome _ir_res_artifact _ir_res_hash _ir_res_bytes _ir_res_identity _ir_res_gap
        do
            [ "$_ir_res_req" = "$_ir_pr_req" ] || continue
            _ir_pr_terminal=1
            case $_ir_res_outcome in
                COMPLETE|EMPTY_VALIDATED) _ir_pr_complete=1 ;;
                BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) _ir_pr_bounded=1 ;;
                *) _ir_pr_incomplete=1 ;;
            esac
        done < "$IR_ROOT/00_case/preservation_results.tsv"
        if [ "$_ir_pr_complete" -eq 1 ]; then
            IR_PRESERVATION_COMPLETE_COUNT=$((IR_PRESERVATION_COMPLETE_COUNT + 1))
        elif [ "$_ir_pr_incomplete" -eq 1 ]; then
            IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1))
        elif [ "$_ir_pr_bounded" -eq 1 ]; then
            IR_PRESERVATION_BOUNDED_COUNT=$((IR_PRESERVATION_BOUNDED_COUNT + 1))
        else
            IR_PRESERVATION_UNTERMINATED_COUNT=$((IR_PRESERVATION_UNTERMINATED_COUNT + 1))
            IR_PRESERVATION_INCOMPLETE_COUNT=$((IR_PRESERVATION_INCOMPLETE_COUNT + 1))
            ir_register_gap PRESERVATION "$_ir_pr_req" NO_TERMINAL_RESULT INCOMPLETE "$_ir_pr_locator"
        fi
    done < "$IR_ROOT/00_case/preservation_requirements.tsv"
}

module_evidence_file_preservation() {
    _ir_efp_candidates="$IR_ROOT/01_raw/filesystem/file_candidates.tsv"
    if [ ! -r "$_ir_efp_candidates" ]; then
        ir_set_action_status EMPTY_VALIDATED NO_FILE_CANDIDATE_LEDGER
        return 0
    fi
    _ir_efp_plan="$IR_ROOT/01_raw/filesystem/file_preservation_schedule.tsv"
    ir_build_file_preservation_plan "$_ir_efp_candidates" "$_ir_efp_plan" || {
        ir_set_action_status ERROR FILE_PRESERVATION_PLAN_FAILED
        return 1
    }
    _ir_efp_malformed=${IR_FILE_PLAN_MALFORMED_COUNT:-0}
    if [ "$_ir_efp_malformed" -gt 0 ]; then
        ir_register_gap FILE_PLAN file_candidates MALFORMED_CANDIDATE_ROWS PARTIAL \
            01_raw/filesystem/file_candidates.tsv
    fi
    _ir_efp_seen=0
    _ir_efp_attempted=0
    _ir_efp_complete=0
    _ir_efp_bounded_time=0
    _ir_efp_bounded_count=0
    _ir_efp_bounded_bytes=0
    _ir_efp_failed=0
    _ir_efp_root_state_dir="$IR_ROOT/99_diagnostics/file_preservation_roots"
    mkdir -p -- "$_ir_efp_root_state_dir"
    _ir_efp_outcome_index="$IR_ROOT/01_raw/filesystem/file_candidate_outcomes.tsv"
    printf 'candidate_id\troot_id\tselection_outcome\tstatus\trequirement_id\tlocator_raw_ref\tgap_reason\n' \
        > "$_ir_efp_outcome_index"
    while IFS="$IR_TAB" read -r _ir_fc_rank _ir_fc_id _ir_fc_root _ir_fc_owner _ir_fc_reason _ir_fc_priority _ir_fc_path_hex _ir_fc_locator_ref _ir_fc_requested _ir_fc_root_ordinal
    do
        [ "$_ir_fc_rank" = schedule_rank ] && continue
        [ -n "$_ir_fc_id" ] || continue
        _ir_efp_seen=$((_ir_efp_seen + 1))
        _ir_req="req_file_${_ir_fc_id}"
        _ir_attempt="file_${_ir_fc_id}"
        ir_register_requirement "$_ir_req" FILE "$_ir_fc_owner" "$_ir_fc_reason" \
            "$_ir_fc_priority" "${_ir_fc_requested:-FULL}" "$_ir_fc_locator_ref"

        _ir_efp_root_state="$_ir_efp_root_state_dir/${_ir_fc_root}.state.raw"
        _ir_efp_root_attempted=0
        if [ -r "$_ir_efp_root_state" ]; then
            IFS=' ' read -r _ir_efp_root_attempted < "$_ir_efp_root_state" || _ir_efp_root_attempted=0
        fi
        case $_ir_efp_root_attempted in ''|*[!0-9]*) _ir_efp_root_attempted=0 ;; esac

        _ir_efp_remaining=$(ir_remaining_action_seconds 2>/dev/null) || _ir_efp_remaining=0
        if [ "$_ir_efp_remaining" -le 2 ]; then
            _ir_efp_bounded_time=$((_ir_efp_bounded_time + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" BOUNDED_TIME NONE NONE 0 NOT_STARTED ACTION_DEADLINE
            printf '%s\t%s\tOMITTED_DEADLINE\tBOUNDED_TIME\t%s\t%s\tACTION_DEADLINE\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi
        if [ "$_ir_efp_root_attempted" -ge "$MAX_FILE_PRESERVES_PER_ROOT" ]; then
            _ir_efp_bounded_count=$((_ir_efp_bounded_count + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" BOUNDED_COUNT NONE NONE 0 NOT_STARTED FAIR_QUOTA
            printf '%s\t%s\tOMITTED_FAIR_QUOTA\tBOUNDED_COUNT\t%s\t%s\tFAIR_QUOTA\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi
        if [ ! -r "$IR_ROOT/$_ir_fc_locator_ref" ]; then
            _ir_efp_failed=$((_ir_efp_failed + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" INCOMPLETE NONE NONE 0 UNKNOWN LOCATOR_UNREADABLE
            printf '%s\t%s\tOMITTED_LOCATOR_UNREADABLE\tPARTIAL\t%s\t%s\tLOCATOR_UNREADABLE\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi
        _ir_fc_path=$(cat "$IR_ROOT/$_ir_fc_locator_ref" 2>/dev/null && printf '.'); _ir_fc_locator_rc=$?
        _ir_fc_path=${_ir_fc_path%.}
        if [ "$_ir_fc_locator_rc" -ne 0 ]; then
            _ir_efp_failed=$((_ir_efp_failed + 1))
            ir_record_preservation_result "$_ir_req" "$_ir_attempt" INCOMPLETE NONE NONE 0 UNKNOWN LOCATOR_READ_FAILED
            printf '%s\t%s\tOMITTED_LOCATOR_READ_FAILED\tPARTIAL\t%s\t%s\tLOCATOR_READ_FAILED\n' \
                "$_ir_fc_id" "$_ir_fc_root" "$_ir_req" "$_ir_fc_locator_ref" >> "$_ir_efp_outcome_index"
            continue
        fi

        _ir_efp_attempted=$((_ir_efp_attempted + 1))
        _ir_efp_root_attempted=$((_ir_efp_root_attempted + 1))
        printf '%s\n' "$_ir_efp_root_attempted" > "$_ir_efp_root_state"
        _ir_efp_rc=0
        ir_preserve_regular_file_requirement "$_ir_req" "$_ir_fc_owner" FILESYSTEM_CANDIDATE \
            "$_ir_fc_path" "$_ir_fc_locator_ref" "$_ir_fc_id" || _ir_efp_rc=$?
        _ir_efp_terminal=$(ir_requirement_latest_outcome "$_ir_req" 2>/dev/null) || _ir_efp_terminal=INCOMPLETE
        case $_ir_efp_terminal in
            COMPLETE|EMPTY_VALIDATED)
                _ir_efp_complete=$((_ir_efp_complete + 1)); _ir_efp_status=SUCCESS; _ir_efp_gap=NONE ;;
            BOUNDED_TIME)
                _ir_efp_bounded_time=$((_ir_efp_bounded_time + 1)); _ir_efp_status=BOUNDED_TIME; _ir_efp_gap=ITEM_DEADLINE ;;
            BOUNDED_COUNT)
                _ir_efp_bounded_count=$((_ir_efp_bounded_count + 1)); _ir_efp_status=BOUNDED_COUNT; _ir_efp_gap=ITEM_COUNT_LIMIT ;;
            BOUNDED_BYTES)
                _ir_efp_bounded_bytes=$((_ir_efp_bounded_bytes + 1)); _ir_efp_status=BOUNDED_BYTES; _ir_efp_gap=ITEM_BYTE_LIMIT ;;
            *)
                _ir_efp_failed=$((_ir_efp_failed + 1)); _ir_efp_status=PARTIAL; _ir_efp_gap=PRESERVATION_ATTEMPT_FAILED ;;
        esac
        printf '%s\t%s\tPRESERVATION_ATTEMPTED\t%s\t%s\t%s\t%s\n' \
            "$_ir_fc_id" "$_ir_fc_root" "$_ir_efp_status" "$_ir_req" "$_ir_fc_locator_ref" \
            "$_ir_efp_gap" >> "$_ir_efp_outcome_index"
    done < "$_ir_efp_plan"
    ir_record_output 00_case/preservation_requirements.tsv
    ir_record_output 00_case/preservation_results.tsv
    ir_record_output 00_case/evidence_gaps.tsv
    ir_record_output 01_raw/filesystem/file_preservation_schedule.tsv
    ir_record_output 01_raw/filesystem/file_candidate_outcomes.tsv
    [ ! -s "${_ir_efp_plan}.stderr.raw" ] || ir_record_output 01_raw/filesystem/file_preservation_schedule.tsv.stderr.raw
    if [ "$_ir_efp_malformed" -gt 0 ]; then
        ir_set_action_status PARTIAL FILE_CANDIDATE_LEDGER_MALFORMED
    elif [ "$_ir_efp_failed" -gt 0 ]; then
        ir_set_action_status PARTIAL FILE_PRESERVATION_FAILURES
    elif [ "$_ir_efp_bounded_time" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME FILE_PRESERVATION_DEADLINE
    elif [ "$_ir_efp_bounded_bytes" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES FILE_PRESERVATION_BYTE_LIMIT
    elif [ "$_ir_efp_bounded_count" -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT FILE_PRESERVATION_QUOTA
    elif [ "$_ir_efp_seen" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_SELECTED_FILE_CANDIDATE
    elif [ "${IR_FILE_PLAN_DEGRADED:-0}" -eq 1 ]; then
        ir_set_action_status PARTIAL FILE_PRESERVATION_PLAN_DEGRADED
    else
        ir_set_action_status SUCCESS FILE_PRESERVATION_COMPLETE
    fi
    printf 'candidates=%s attempted=%s complete=%s bounded_time=%s bounded_count=%s bounded_bytes=%s failures=%s plan_degraded=%s malformed=%s\n' \
        "$_ir_efp_seen" "$_ir_efp_attempted" "$_ir_efp_complete" "$_ir_efp_bounded_time" \
        "$_ir_efp_bounded_count" "$_ir_efp_bounded_bytes" "$_ir_efp_failed" "${IR_FILE_PLAN_DEGRADED:-0}" \
        "$_ir_efp_malformed"
    [ "$_ir_efp_failed" -eq 0 ] && [ "$_ir_efp_malformed" -eq 0 ]
}

# END collector/modules/file_preservation.sh

# BEGIN collector/modules/container_evidence.sh
# Generic, node-local container evidence engine.  Runtime adapters submit
# normalized file candidates; this module performs name-independent scheduling,
# bounded raw acquisition, and coverage accounting.

ir_container_log_source_limit() {
    case $PROFILE in
        quick) printf '64\n' ;;
        standard) printf '256\n' ;;
        extended) printf '1024\n' ;;
        *) printf '256\n' ;;
    esac
}

ir_container_log_inventory_limit() {
    _ir_cil_selected=$(ir_container_log_source_limit)
    printf '%s\n' $((_ir_cil_selected * 32))
}

ir_container_log_root_inventory_limit() {
    _ir_cril_selected=$(ir_container_log_source_limit)
    printf '%s\n' $((_ir_cril_selected * 8))
}

ir_container_rotation_per_group_limit() {
    case $PROFILE in
        quick) printf '3\n' ;;
        standard) printf '8\n' ;;
        extended) printf '16\n' ;;
        *) printf '8\n' ;;
    esac
}

ir_container_log_total_limit() {
    case $PROFILE in
        quick) printf '134217728\n' ;;
        standard) printf '1073741824\n' ;;
        extended) printf '4294967296\n' ;;
        *) printf '1073741824\n' ;;
    esac
}

ir_container_discovery_output_limit() {
    case $PROFILE in
        quick) printf '2097152\n' ;;
        standard) printf '8388608\n' ;;
        extended) printf '33554432\n' ;;
        *) printf '8388608\n' ;;
    esac
}

ir_container_add_artifact_bytes() {
    _ir_cab_refs=$1
    [ -n "$_ir_cab_refs" ] && [ "$_ir_cab_refs" != NONE ] || return 0
    _ir_cab_oldifs=$IFS
    IFS=,
    set -- $_ir_cab_refs
    IFS=$_ir_cab_oldifs
    for _ir_cab_ref
    do
        case $_ir_cab_ref in
            *.identity.raw|*.bounded_identity.raw|*.identity.tsv|*.symlink_target.raw|*.stderr.raw)
                continue
                ;;
        esac
        [ -f "$IR_ROOT/$_ir_cab_ref" ] || continue
        _ir_cab_bytes=$(ir_file_bytes "$IR_ROOT/$_ir_cab_ref" 2>/dev/null) || _ir_cab_bytes=0
        ir_is_uint "$_ir_cab_bytes" || _ir_cab_bytes=0
        IR_CONTAINER_LOG_BYTES_USED=$((IR_CONTAINER_LOG_BYTES_USED + _ir_cab_bytes))
    done
}

ir_container_value_seen() {
    _ir_cvs_value=$1
    _ir_cvs_file=$2
    [ -r "$_ir_cvs_file" ] || return 1
    if command -v grep >/dev/null 2>&1; then
        grep -F -x -q "$_ir_cvs_value" "$_ir_cvs_file" 2>/dev/null
        return $?
    fi
    ir_file_contains_line "$_ir_cvs_value" "$_ir_cvs_file"
}

ir_container_group_key() {
    _ir_cgk_group=$1
    if command -v cksum >/dev/null 2>&1; then
        set -- $(printf '%s' "$_ir_cgk_group" | cksum 2>/dev/null)
        if ir_is_uint "${1-}" && ir_is_uint "${2-}"; then
            printf '%010u_%010u\n' "$1" "$2"
            return 0
        fi
    fi
    ir_path_hex "$_ir_cgk_group" 2>/dev/null || printf 'UNAVAILABLE\n'
}

ir_container_safe_absolute_path() {
    case $1 in
        /*) ;;
        *) return 1 ;;
    esac
    case $1 in
        *"$IR_TAB"*|*"$IR_NEWLINE"*|*"$IR_CARRIAGE_RETURN"*|*/../*|*/..)
            return 1
            ;;
    esac
    return 0
}

ir_container_evidence_note_adapter() {
    _ir_cna_adapter=$1
    _ir_cna_runtime=$2
    _ir_cna_capability=$3
    _ir_cna_status=$4
    _ir_cna_refs=$5
    _ir_cna_gap=$6
    _ir_cna_impact=${7:-0}
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_cna_adapter" "$_ir_cna_runtime" "$_ir_cna_capability" \
        "$_ir_cna_status" "$_ir_cna_refs" "$_ir_cna_gap" \
        >> "$IR_CONTAINER_ADAPTER_INDEX"
    if [ "$_ir_cna_impact" -eq 1 ]; then
        IR_CONTAINER_ADAPTER_DECLARED_GAPS=$((IR_CONTAINER_ADAPTER_DECLARED_GAPS + 1))
    fi
}

ir_container_evidence_init() {
    IR_CONTAINER_ROOT_INDEX="$IR_ROOT/01_raw/containers/log_root_index.tsv"
    IR_CONTAINER_CANDIDATE_INDEX="$IR_ROOT/01_raw/containers/log_candidate_index.tsv"
    IR_CONTAINER_SOURCE_INDEX="$IR_ROOT/01_raw/containers/log_source_index.tsv"
    IR_CONTAINER_ADAPTER_INDEX="$IR_ROOT/01_raw/containers/adapter_coverage.tsv"
    IR_CONTAINER_COVERAGE_INDEX="$IR_ROOT/01_raw/containers/log_coverage.tsv"
    IR_CONTAINER_PATH_SEEN="$IR_ROOT/99_diagnostics/container_log_path_seen_hex.raw"
    IR_CONTAINER_IDENTITY_SEEN="$IR_ROOT/99_diagnostics/container_log_identity_seen.raw"
    IR_CONTAINER_ROOT_SEEN="$IR_ROOT/99_diagnostics/container_log_root_seen_hex.raw"
    IR_CONTAINER_ROOT_MAP="$IR_ROOT/99_diagnostics/container_log_root_map.tsv"
    IR_CONTAINER_CANDIDATE_QUEUE="$IR_ROOT/99_diagnostics/container_log_candidate_queue.tsv"
    IR_CONTAINER_SORTED_QUEUE="$IR_ROOT/99_diagnostics/container_log_candidate_queue.sorted.tsv"

    printf 'root_id\tadapter\truntime\troot_kind\troot_path_hex\tlocator_raw_ref\troot_identity\tdiscovery_state\tgap_reason\n' \
        > "$IR_CONTAINER_ROOT_INDEX"
    printf 'candidate_id\troot_id\tadapter\truntime\tsource_class\tstate\tlog_driver\tgeneration\tgeneration_rank\tgroup_key\tsource_path_hex\tlocator_raw_ref\tpre_identity\tmtime_epoch\teligibility\n' \
        > "$IR_CONTAINER_CANDIDATE_INDEX"
    printf 'candidate_id\troot_id\tadapter\truntime\tsource_class\tstate\tlog_driver\tgeneration\tgeneration_rank\tgroup_key\tsource_path_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tidentity_state\tselection_decision\tstatus\tacquisition_status\trepresentation\tartifact_refs\tgap_reason\tdeep_lookback_days\n' \
        > "$IR_CONTAINER_SOURCE_INDEX"
    printf 'adapter\truntime\tcapability\tstatus\tartifact_refs\tgap_reason\n' \
        > "$IR_CONTAINER_ADAPTER_INDEX"
    : > "$IR_CONTAINER_PATH_SEEN"
    : > "$IR_CONTAINER_IDENTITY_SEEN"
    : > "$IR_CONTAINER_ROOT_SEEN"
    : > "$IR_CONTAINER_ROOT_MAP"
    : > "$IR_CONTAINER_CANDIDATE_QUEUE"

    IR_CONTAINER_LOG_ROOT_COUNT=0
    IR_CONTAINER_LOG_INDEX=0
    IR_CONTAINER_LOG_ELIGIBLE=0
    IR_CONTAINER_LOG_SELECTED=0
    IR_CONTAINER_LOG_CAPTURED=0
    IR_CONTAINER_LOG_FAILED=0
    IR_CONTAINER_LOG_BOUNDED_TIME=0
    IR_CONTAINER_LOG_BOUNDED_BYTES=0
    IR_CONTAINER_LOG_BOUNDED_COUNT=0
    IR_CONTAINER_LOG_IDENTITY_WEAK=0
    IR_CONTAINER_LOG_IDENTITY_CHANGED=0
    IR_CONTAINER_LOG_OMITTED=0
    IR_CONTAINER_LOG_OMITTED_WINDOW=0
    IR_CONTAINER_LOG_OMITTED_DISCOVERY=0
    IR_CONTAINER_LOG_DUPLICATE_ALIASES=0
    IR_CONTAINER_LOG_BYTES_USED=0
    IR_CONTAINER_LOG_DISCOVERY_BOUNDED=0
    IR_CONTAINER_LOG_INVENTORY_EXHAUSTED=0
    IR_CONTAINER_LOG_DISCOVERY_TIME=0
    IR_CONTAINER_LOG_DISCOVERY_BYTES=0
    IR_CONTAINER_ADAPTER_DECLARED_GAPS=0
    IR_CONTAINER_LOG_COVERAGE_STATUS=UNKNOWN
    IR_CONTAINER_LOG_COVERAGE_GAP=NOT_FINALIZED
    IR_CONTAINER_LOG_SOURCE_LIMIT=$(ir_container_log_source_limit)
    IR_CONTAINER_LOG_INVENTORY_LIMIT=$(ir_container_log_inventory_limit)
    IR_CONTAINER_LOG_TOTAL_LIMIT=$(ir_container_log_total_limit)
    IR_CONTAINER_LOG_SOURCE_TIMEOUT=$(ir_logs_source_timeout)

    _ir_cei_now=''
    if [ -r "$IR_ROOT/04_operator_context/reference_epoch.raw" ]; then
        IFS= read -r _ir_cei_now < "$IR_ROOT/04_operator_context/reference_epoch.raw" || _ir_cei_now=''
    fi
    ir_is_uint "$_ir_cei_now" || _ir_cei_now=$(ir_now_epoch)
    ir_is_uint "$_ir_cei_now" || _ir_cei_now=0
    IR_CONTAINER_LOG_DEEP_CUTOFF=$((_ir_cei_now - (DEEP_LOOKBACK_DAYS * 86400)))
    [ "$IR_CONTAINER_LOG_DEEP_CUTOFF" -ge 0 ] || IR_CONTAINER_LOG_DEEP_CUTOFF=0
}

ir_container_evidence_add_root() {
    _ir_car_adapter=$1
    _ir_car_runtime=$2
    _ir_car_kind=$3
    _ir_car_path=$4
    IR_CONTAINER_LAST_ROOT_ID=''
    [ -d "$_ir_car_path" ] || return 0
    if ! ir_container_safe_absolute_path "$_ir_car_path"; then
        ir_container_evidence_note_adapter "$_ir_car_adapter" "$_ir_car_runtime" \
            "ROOT_$_ir_car_kind" PARTIAL NONE INVALID_ROOT_PATH 1
        return 1
    fi
    _ir_car_hex=$(ir_path_hex "$_ir_car_path" 2>/dev/null) || _ir_car_hex=UNAVAILABLE
    if [ "$_ir_car_hex" != UNAVAILABLE ] && \
       ir_container_value_seen "$_ir_car_hex" "$IR_CONTAINER_ROOT_SEEN"; then
        return 0
    fi
    [ "$_ir_car_hex" = UNAVAILABLE ] || printf '%s\n' "$_ir_car_hex" >> "$IR_CONTAINER_ROOT_SEEN"
    IR_CONTAINER_LOG_ROOT_COUNT=$((IR_CONTAINER_LOG_ROOT_COUNT + 1))
    IR_CONTAINER_LAST_ROOT_ID="container_root_${IR_CONTAINER_LOG_ROOT_COUNT}"
    _ir_car_locator="$IR_ROOT/01_raw/containers/${IR_CONTAINER_LAST_ROOT_ID}.source_path.raw"
    printf '%s' "$_ir_car_path" > "$_ir_car_locator"
    ir_record_output "${_ir_car_locator#"$IR_ROOT"/}"
    _ir_car_identity=$(ir_stat_identity "$_ir_car_path" 2>/dev/null) || _ir_car_identity=UNAVAILABLE
    if [ ! -r "$_ir_car_path" ] || [ ! -x "$_ir_car_path" ]; then
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\tDENIED\tROOT_NOT_READABLE\n' \
            "$IR_CONTAINER_LAST_ROOT_ID" "$_ir_car_adapter" "$_ir_car_runtime" \
            "$_ir_car_kind" "$_ir_car_hex" "${_ir_car_locator#"$IR_ROOT"/}" \
            "$_ir_car_identity" >> "$IR_CONTAINER_ROOT_INDEX"
        IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1))
        ir_container_evidence_note_adapter "$_ir_car_adapter" "$_ir_car_runtime" \
            "ROOT_$_ir_car_kind" PARTIAL "${_ir_car_locator#"$IR_ROOT"/}" ROOT_NOT_READABLE 1
        IR_CONTAINER_LAST_ROOT_ID=''
        return 0
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\tPRESENT\tNONE\n' \
        "$IR_CONTAINER_LAST_ROOT_ID" "$_ir_car_adapter" "$_ir_car_runtime" \
        "$_ir_car_kind" "$_ir_car_hex" "${_ir_car_locator#"$IR_ROOT"/}" \
        "$_ir_car_identity" >> "$IR_CONTAINER_ROOT_INDEX"
    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$IR_CONTAINER_LAST_ROOT_ID" "$_ir_car_adapter" "$_ir_car_runtime" \
        "$_ir_car_kind" "$_ir_car_path" >> "$IR_CONTAINER_ROOT_MAP"
    return 0
}

ir_container_evidence_record_unselected() {
    _ir_cru_candidate=$1
    _ir_cru_root=$2
    _ir_cru_adapter=$3
    _ir_cru_runtime=$4
    _ir_cru_class=$5
    _ir_cru_state=$6
    _ir_cru_driver=$7
    _ir_cru_generation=$8
    _ir_cru_rank=$9
    shift 9
    _ir_cru_group=$1
    _ir_cru_hex=$2
    _ir_cru_locator=$3
    _ir_cru_identity=$4
    _ir_cru_decision=$5
    _ir_cru_status=$6
    _ir_cru_gap=$7
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\tNOT_CAPTURED\tNOT_EVALUATED\t%s\t%s\tNOT_RUN\tINVENTORY_ONLY\tNONE\t%s\t%s\n' \
        "$_ir_cru_candidate" "$_ir_cru_root" "$_ir_cru_adapter" "$_ir_cru_runtime" \
        "$_ir_cru_class" "$_ir_cru_state" "$_ir_cru_driver" "$_ir_cru_generation" \
        "$_ir_cru_rank" "$_ir_cru_group" "$_ir_cru_hex" "$_ir_cru_locator" \
        "$_ir_cru_identity" "$_ir_cru_decision" "$_ir_cru_status" "$_ir_cru_gap" \
        "$DEEP_LOOKBACK_DAYS" >> "$IR_CONTAINER_SOURCE_INDEX"
}

ir_container_evidence_register_file() {
    _ir_crf_adapter=$1
    _ir_crf_runtime=$2
    _ir_crf_root=$3
    _ir_crf_class=$4
    _ir_crf_group_ref=$5
    _ir_crf_state=$6
    _ir_crf_driver=$7
    _ir_crf_generation=$8
    _ir_crf_rank=$9
    shift 9
    _ir_crf_path=$1
    [ -e "$_ir_crf_path" ] || [ -L "$_ir_crf_path" ] || return 0

    if [ "$IR_CONTAINER_LOG_INDEX" -ge "$IR_CONTAINER_LOG_INVENTORY_LIMIT" ]; then
        IR_CONTAINER_LOG_DISCOVERY_BOUNDED=1
        IR_CONTAINER_LOG_INVENTORY_EXHAUSTED=1
        IR_CONTAINER_LOG_OMITTED_DISCOVERY=$((IR_CONTAINER_LOG_OMITTED_DISCOVERY + 1))
        return 0
    fi
    _ir_crf_hex=$(ir_path_hex "$_ir_crf_path" 2>/dev/null) || _ir_crf_hex=UNAVAILABLE
    if [ "$_ir_crf_hex" != UNAVAILABLE ] && \
       ir_container_value_seen "$_ir_crf_hex" "$IR_CONTAINER_PATH_SEEN"; then
        return 0
    fi
    [ "$_ir_crf_hex" = UNAVAILABLE ] || printf '%s\n' "$_ir_crf_hex" >> "$IR_CONTAINER_PATH_SEEN"

    IR_CONTAINER_LOG_INDEX=$((IR_CONTAINER_LOG_INDEX + 1))
    _ir_crf_id="container_log_${IR_CONTAINER_LOG_INDEX}"
    _ir_crf_locator="$IR_ROOT/01_raw/containers/${_ir_crf_id}.source_path.raw"
    printf '%s' "$_ir_crf_path" > "$_ir_crf_locator"
    ir_record_output "${_ir_crf_locator#"$IR_ROOT"/}"
    _ir_crf_identity=$(ir_stat_identity "$_ir_crf_path" 2>/dev/null) || _ir_crf_identity=UNAVAILABLE
    _ir_crf_mtime=''
    if [ "$_ir_crf_identity" != UNAVAILABLE ] && ir_identity_decode "$_ir_crf_identity"; then
        _ir_crf_mtime=$IR_IDENTITY_MTIME
    fi
    _ir_crf_group=$(ir_container_group_key "$_ir_crf_group_ref")
    ir_is_uint "$_ir_crf_rank" || _ir_crf_rank=999999
    _ir_crf_eligibility=ELIGIBLE

    if ! ir_container_safe_absolute_path "$_ir_crf_path"; then
        _ir_crf_eligibility=NOT_ELIGIBLE_UNSAFE_PATH
    elif [ "$_ir_crf_identity" != UNAVAILABLE ] && \
         ir_container_value_seen "$_ir_crf_identity" "$IR_CONTAINER_IDENTITY_SEEN"; then
        _ir_crf_eligibility=NOT_ELIGIBLE_DUPLICATE_IDENTITY
    elif [ "$_ir_crf_generation" = ROTATED ] && ir_is_uint "$_ir_crf_mtime" && \
         [ "$_ir_crf_mtime" -lt "$IR_CONTAINER_LOG_DEEP_CUTOFF" ]; then
        _ir_crf_eligibility=NOT_ELIGIBLE_OUTSIDE_DEEP_WINDOW
    fi
    if [ "$_ir_crf_identity" != UNAVAILABLE ] && \
       [ "$_ir_crf_eligibility" != NOT_ELIGIBLE_DUPLICATE_IDENTITY ]; then
        printf '%s\n' "$_ir_crf_identity" >> "$IR_CONTAINER_IDENTITY_SEEN"
    fi

    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
        "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
        "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
        "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" "${_ir_crf_mtime:-UNKNOWN}" \
        "$_ir_crf_eligibility" >> "$IR_CONTAINER_CANDIDATE_INDEX"

    case $_ir_crf_eligibility in
        NOT_ELIGIBLE_DUPLICATE_IDENTITY)
            IR_CONTAINER_LOG_DUPLICATE_ALIASES=$((IR_CONTAINER_LOG_DUPLICATE_ALIASES + 1))
            ir_container_evidence_record_unselected \
                "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
                "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
                "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
                "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" \
                NOT_SELECTED_DUPLICATE_IDENTITY EMPTY_VALIDATED DUPLICATE_PHYSICAL_SOURCE
            return 0
            ;;
        NOT_ELIGIBLE_OUTSIDE_DEEP_WINDOW)
            IR_CONTAINER_LOG_OMITTED_WINDOW=$((IR_CONTAINER_LOG_OMITTED_WINDOW + 1))
            ir_container_evidence_record_unselected \
                "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
                "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
                "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
                "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" \
                NOT_SELECTED_OUTSIDE_DEEP_WINDOW EMPTY_VALIDATED OUTSIDE_DEEP_WINDOW
            return 0
            ;;
        NOT_ELIGIBLE_*)
            IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1))
            ir_container_evidence_record_unselected \
                "$_ir_crf_id" "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" \
                "$_ir_crf_class" "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" \
                "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_hex" \
                "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_identity" \
                NOT_SELECTED_UNSAFE_PATH PARTIAL UNSAFE_SOURCE_PATH
            return 0
            ;;
    esac

    IR_CONTAINER_LOG_ELIGIBLE=$((IR_CONTAINER_LOG_ELIGIBLE + 1))
    case $_ir_crf_generation:$_ir_crf_state in
        CURRENT:FAILED|CURRENT:RESTARTED) _ir_crf_tier=0 ;;
        CURRENT:*) _ir_crf_tier=10 ;;
        ROTATED:*)
            if ir_is_uint "$_ir_crf_mtime"; then _ir_crf_tier=20; else _ir_crf_tier=30; fi
            ;;
        *) _ir_crf_tier=40 ;;
    esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_crf_tier" "$_ir_crf_rank" "$_ir_crf_group" "$_ir_crf_id" \
        "$_ir_crf_root" "$_ir_crf_adapter" "$_ir_crf_runtime" "$_ir_crf_class" \
        "$_ir_crf_state" "$_ir_crf_driver" "$_ir_crf_generation" "$_ir_crf_hex" \
        "${_ir_crf_locator#"$IR_ROOT"/}" "$_ir_crf_path" \
        >> "$IR_CONTAINER_CANDIDATE_QUEUE"
}

ir_container_evidence_schedule() {
    if command -v sort >/dev/null 2>&1; then
        if ! LC_ALL=C sort -t "$IR_TAB" -k1,1n -k2,2n -k3,3 \
            "$IR_CONTAINER_CANDIDATE_QUEUE" > "$IR_CONTAINER_SORTED_QUEUE" 2>/dev/null; then
            cp "$IR_CONTAINER_CANDIDATE_QUEUE" "$IR_CONTAINER_SORTED_QUEUE"
            ir_container_evidence_note_adapter ENGINE GENERIC FAIR_SCHEDULER \
                PARTIAL NONE SORT_FAILED_STABLE_INSERTION_ORDER 1
        fi
    else
        cp "$IR_CONTAINER_CANDIDATE_QUEUE" "$IR_CONTAINER_SORTED_QUEUE"
        ir_container_evidence_note_adapter ENGINE GENERIC FAIR_SCHEDULER PARTIAL NONE SORT_UNAVAILABLE 1
    fi

    while IFS="$IR_TAB" read -r _ir_ces_tier _ir_ces_rank _ir_ces_group \
        _ir_ces_id _ir_ces_root _ir_ces_adapter _ir_ces_runtime _ir_ces_class \
        _ir_ces_state _ir_ces_driver _ir_ces_generation _ir_ces_hex \
        _ir_ces_locator _ir_ces_path
    do
        [ -n "$_ir_ces_id" ] || continue
        _ir_ces_identity=$(ir_stat_identity "$_ir_ces_path" 2>/dev/null) || _ir_ces_identity=UNAVAILABLE
        _ir_ces_decision=SELECTED_BY_GENERIC_SCHEDULER
        if [ "$IR_CONTAINER_LOG_SELECTED" -ge "$IR_CONTAINER_LOG_SOURCE_LIMIT" ]; then
            _ir_ces_decision=NOT_SELECTED_SOURCE_COUNT_LIMIT
        elif ir_global_time_exceeded || ir_action_time_exceeded; then
            _ir_ces_decision=NOT_SELECTED_TIME_LIMIT
        else
            _ir_ces_remaining=$((IR_CONTAINER_LOG_TOTAL_LIMIT - IR_CONTAINER_LOG_BYTES_USED))
            if [ "$_ir_ces_remaining" -lt 2 ]; then
                _ir_ces_decision=NOT_SELECTED_ACTION_BYTE_LIMIT
            elif ! ir_remaining_evidence_budget >/dev/null 2>&1 || \
                 [ "${IR_EVIDENCE_REMAINING_BYTES:-0}" -le 0 ]; then
                _ir_ces_decision=NOT_SELECTED_RAW_BUDGET
            fi
        fi

        case $_ir_ces_decision in
            NOT_SELECTED_TIME_LIMIT)
                _ir_ces_status=BOUNDED_TIME
                IR_CONTAINER_LOG_BOUNDED_TIME=$((IR_CONTAINER_LOG_BOUNDED_TIME + 1))
                ;;
            NOT_SELECTED_ACTION_BYTE_LIMIT|NOT_SELECTED_RAW_BUDGET)
                _ir_ces_status=BOUNDED_BYTES
                IR_CONTAINER_LOG_BOUNDED_BYTES=$((IR_CONTAINER_LOG_BOUNDED_BYTES + 1))
                ;;
            NOT_SELECTED_SOURCE_COUNT_LIMIT)
                _ir_ces_status=BOUNDED_COUNT
                IR_CONTAINER_LOG_BOUNDED_COUNT=$((IR_CONTAINER_LOG_BOUNDED_COUNT + 1))
                ;;
            *) _ir_ces_status='' ;;
        esac
        if [ -n "$_ir_ces_status" ]; then
            IR_CONTAINER_LOG_OMITTED=$((IR_CONTAINER_LOG_OMITTED + 1))
            ir_container_evidence_record_unselected \
                "$_ir_ces_id" "$_ir_ces_root" "$_ir_ces_adapter" "$_ir_ces_runtime" \
                "$_ir_ces_class" "$_ir_ces_state" "$_ir_ces_driver" "$_ir_ces_generation" \
                "$_ir_ces_rank" "$_ir_ces_group" "$_ir_ces_hex" "$_ir_ces_locator" \
                "$_ir_ces_identity" "$_ir_ces_decision" "$_ir_ces_status" "$_ir_ces_decision"
            continue
        fi

        _ir_ces_remaining=$((IR_CONTAINER_LOG_TOTAL_LIMIT - IR_CONTAINER_LOG_BYTES_USED))
        _ir_ces_limit=$MAX_LOG_FILE_BYTES
        [ "$_ir_ces_limit" -le "$_ir_ces_remaining" ] || _ir_ces_limit=$_ir_ces_remaining
        IR_CONTAINER_LOG_SELECTED=$((IR_CONTAINER_LOG_SELECTED + 1))
        _ir_ces_dest="$IR_ROOT/01_raw/containers/${_ir_ces_id}.raw"
        ir_logs_capture_file "$_ir_ces_path" "$_ir_ces_dest" \
            "$_ir_ces_limit" "$IR_CONTAINER_LOG_SOURCE_TIMEOUT"
        _ir_ces_pre=$IR_LOG_CAPTURE_IDENTITY
        _ir_ces_post=$IR_LOG_CAPTURE_POST_IDENTITY
        _ir_ces_identity_state=$IR_LOG_CAPTURE_IDENTITY_STATE
        _ir_ces_status=$IR_LOG_CAPTURE_STATUS
        _ir_ces_acquisition=$IR_LOG_CAPTURE_ACQUISITION_STATUS
        _ir_ces_rep=$IR_LOG_CAPTURE_REPRESENTATION
        _ir_ces_refs=${IR_LOG_CAPTURE_REFS:-NONE}
        _ir_ces_gap=$IR_LOG_CAPTURE_GAP
        ir_container_add_artifact_bytes "$_ir_ces_refs"
        case $_ir_ces_identity_state in
            WEAKLY_OBSERVED) IR_CONTAINER_LOG_IDENTITY_WEAK=$((IR_CONTAINER_LOG_IDENTITY_WEAK + 1)) ;;
            CHANGED_DURING_READ) IR_CONTAINER_LOG_IDENTITY_CHANGED=$((IR_CONTAINER_LOG_IDENTITY_CHANGED + 1)) ;;
        esac
        case $_ir_ces_status in
            SUCCESS) IR_CONTAINER_LOG_CAPTURED=$((IR_CONTAINER_LOG_CAPTURED + 1)) ;;
            BOUNDED_TIME) IR_CONTAINER_LOG_BOUNDED_TIME=$((IR_CONTAINER_LOG_BOUNDED_TIME + 1)) ;;
            BOUNDED_BYTES) IR_CONTAINER_LOG_BOUNDED_BYTES=$((IR_CONTAINER_LOG_BOUNDED_BYTES + 1)) ;;
            *) IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1)) ;;
        esac
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_ces_id" "$_ir_ces_root" "$_ir_ces_adapter" "$_ir_ces_runtime" \
            "$_ir_ces_class" "$_ir_ces_state" "$_ir_ces_driver" "$_ir_ces_generation" \
            "$_ir_ces_rank" "$_ir_ces_group" "$_ir_ces_hex" "$_ir_ces_locator" \
            "$_ir_ces_pre" "$_ir_ces_post" "$_ir_ces_identity_state" "$_ir_ces_decision" \
            "$_ir_ces_status" "$_ir_ces_acquisition" "$_ir_ces_rep" "${_ir_ces_refs:-NONE}" \
            "$_ir_ces_gap" "$DEEP_LOOKBACK_DAYS" >> "$IR_CONTAINER_SOURCE_INDEX"
    done < "$IR_CONTAINER_SORTED_QUEUE"
}

ir_container_evidence_finalize() {
    _ir_cef_coverage=COMPLETE
    _ir_cef_gap=NONE
    if [ "$IR_CONTAINER_LOG_FAILED" -gt 0 ] || [ "$IR_CONTAINER_LOG_IDENTITY_CHANGED" -gt 0 ]; then
        _ir_cef_coverage=PARTIAL
        _ir_cef_gap=SOURCE_OR_ROOT_DEGRADED
    elif [ "$IR_CONTAINER_LOG_DISCOVERY_TIME" -gt 0 ] || \
         [ "$IR_CONTAINER_LOG_BOUNDED_TIME" -gt 0 ]; then
        _ir_cef_coverage=BOUNDED_TIME
        _ir_cef_gap=DISCOVERY_OR_SOURCE_TIME_LIMIT
    elif [ "$IR_CONTAINER_LOG_DISCOVERY_BYTES" -gt 0 ] || \
         [ "$IR_CONTAINER_LOG_BOUNDED_BYTES" -gt 0 ]; then
        _ir_cef_coverage=BOUNDED_BYTES
        _ir_cef_gap=DISCOVERY_OR_SOURCE_BYTE_LIMIT
    elif [ "$IR_CONTAINER_LOG_DISCOVERY_BOUNDED" -gt 0 ] || \
         [ "$IR_CONTAINER_LOG_BOUNDED_COUNT" -gt 0 ]; then
        _ir_cef_coverage=BOUNDED_COUNT
        _ir_cef_gap=SOURCE_OR_INVENTORY_COUNT_LIMIT
    elif [ "$IR_CONTAINER_ADAPTER_DECLARED_GAPS" -gt 0 ]; then
        _ir_cef_coverage=COMPLETE_WITH_DECLARED_GAPS
        _ir_cef_gap=ADAPTER_CAPABILITY_GAPS
    elif [ "$IR_CONTAINER_LOG_ROOT_COUNT" -eq 0 ]; then
        _ir_cef_coverage=EMPTY_VALIDATED
        _ir_cef_gap=NO_LOCAL_CONTAINER_LOG_ROOT
    fi
    IR_CONTAINER_LOG_COVERAGE_STATUS=$_ir_cef_coverage
    IR_CONTAINER_LOG_COVERAGE_GAP=$_ir_cef_gap
    {
        printf 'field\tvalue\n'
        printf 'coverage_status\t%s\n' "$_ir_cef_coverage"
        printf 'gap_reason\t%s\n' "$_ir_cef_gap"
        printf 'roots\t%s\n' "$IR_CONTAINER_LOG_ROOT_COUNT"
        printf 'inventoried_sources\t%s\n' "$IR_CONTAINER_LOG_INDEX"
        printf 'eligible_sources\t%s\n' "$IR_CONTAINER_LOG_ELIGIBLE"
        printf 'selected_sources\t%s\n' "$IR_CONTAINER_LOG_SELECTED"
        printf 'captured_sources\t%s\n' "$IR_CONTAINER_LOG_CAPTURED"
        printf 'failed_sources\t%s\n' "$IR_CONTAINER_LOG_FAILED"
        printf 'omitted_sources\t%s\n' "$IR_CONTAINER_LOG_OMITTED"
        printf 'outside_window_sources\t%s\n' "$IR_CONTAINER_LOG_OMITTED_WINDOW"
        printf 'discovery_omitted_sources\t%s\n' "$IR_CONTAINER_LOG_OMITTED_DISCOVERY"
        printf 'duplicate_aliases\t%s\n' "$IR_CONTAINER_LOG_DUPLICATE_ALIASES"
        printf 'adapter_declared_gaps\t%s\n' "$IR_CONTAINER_ADAPTER_DECLARED_GAPS"
        printf 'payload_bytes_used\t%s\n' "$IR_CONTAINER_LOG_BYTES_USED"
        printf 'bytes_used\t%s\n' "$IR_CONTAINER_LOG_BYTES_USED"
        printf 'source_limit\t%s\n' "$IR_CONTAINER_LOG_SOURCE_LIMIT"
        printf 'inventory_limit\t%s\n' "$IR_CONTAINER_LOG_INVENTORY_LIMIT"
        printf 'byte_limit\t%s\n' "$IR_CONTAINER_LOG_TOTAL_LIMIT"
        printf 'scheduler\tGENERATION_THEN_STABLE_GROUP_HASH\n'
        printf 'name_or_content_priority\tDISABLED\n'
    } > "$IR_CONTAINER_COVERAGE_INDEX"
    ir_record_output 01_raw/containers/log_root_index.tsv
    ir_record_output 01_raw/containers/log_candidate_index.tsv
    ir_record_output 01_raw/containers/log_source_index.tsv
    ir_record_output 01_raw/containers/adapter_coverage.tsv
    ir_record_output 01_raw/containers/log_coverage.tsv
}

# END collector/modules/container_evidence.sh

# BEGIN collector/modules/containers.sh
# Runtime and orchestration adapters for the generic container evidence engine.
# Adapters discover local sources and metadata; they never rank names or inspect
# log contents.

ir_container_generation_rank() {
    _ir_cgr_base=${1##*/}
    case $_ir_cgr_base in
        *.log) printf '0\n'; return 0 ;;
    esac
    _ir_cgr_suffix=${_ir_cgr_base#*.log}
    _ir_cgr_suffix=${_ir_cgr_suffix#.}
    _ir_cgr_suffix=${_ir_cgr_suffix#-}
    if command -v sed >/dev/null 2>&1; then
        _ir_cgr_rank=$(printf '%s' "$_ir_cgr_suffix" | sed 's/[^0-9].*$//' 2>/dev/null)
    else
        _ir_cgr_rank=''
    fi
    ir_is_uint "$_ir_cgr_rank" || _ir_cgr_rank=999999
    printf '%s\n' "$_ir_cgr_rank"
}

ir_container_adapter_state_from_runtime() {
    case $1 in
        running|paused) printf 'ACTIVE\n' ;;
        restarting) printf 'RESTARTED\n' ;;
        dead) printf 'FAILED\n' ;;
        exited|created|configured|stopped) printf 'STOPPED\n' ;;
        *) printf 'UNKNOWN\n' ;;
    esac
}

ir_container_adapter_lookup_runtime() {
    _ir_cal_runtime=$1
    _ir_cal_id=$2
    IR_CONTAINER_ADAPTER_STATE=UNKNOWN
    IR_CONTAINER_ADAPTER_DRIVER=unknown
    case $_ir_cal_runtime in
        DOCKER) _ir_cal_map=${IR_CONTAINER_DOCKER_MAP:-} ;;
        PODMAN) _ir_cal_map=${IR_CONTAINER_PODMAN_MAP:-} ;;
        *) _ir_cal_map='' ;;
    esac
    [ -r "$_ir_cal_map" ] || return 0
    while IFS="$IR_TAB" read -r _ir_cal_row_id _ir_cal_status _ir_cal_restarts \
        _ir_cal_driver _ir_cal_log_path
    do
        [ "$_ir_cal_row_id" = "$_ir_cal_id" ] || continue
        IR_CONTAINER_ADAPTER_STATE=$(ir_container_adapter_state_from_runtime "$_ir_cal_status")
        if ir_is_uint "$_ir_cal_restarts" && [ "$_ir_cal_restarts" -gt 0 ]; then
            IR_CONTAINER_ADAPTER_STATE=RESTARTED
        fi
        case $_ir_cal_driver in ''|'<no value>'|null) ;; *) IR_CONTAINER_ADAPTER_DRIVER=$_ir_cal_driver ;; esac
        return 0
    done < "$_ir_cal_map"
}

ir_container_adapter_find_root() {
    _ir_caf_adapter=$1
    _ir_caf_runtime=$2
    _ir_caf_root_id=$3
    _ir_caf_root=$4
    _ir_caf_layout=$5
    [ -n "$_ir_caf_root_id" ] || return 0
    _ir_caf_list="$IR_ROOT/99_diagnostics/${_ir_caf_root_id}.discovered_paths.raw"
    _ir_caf_err="$IR_ROOT/01_raw/containers/${_ir_caf_root_id}.discovery.stderr.raw"
    _ir_caf_cap=$(ir_container_discovery_output_limit)
    _ir_caf_root_limit=$(ir_container_log_root_inventory_limit)
    _ir_caf_rotation_limit=$(ir_container_rotation_per_group_limit)
    _ir_caf_root_start=$IR_CONTAINER_LOG_INDEX
    _ir_caf_root_bounded=0
    _ir_caf_rotation_seen="$IR_ROOT/99_diagnostics/${_ir_caf_root_id}.rotation_group_seen.raw"
    : > "$_ir_caf_rotation_seen"
    if ! command -v find >/dev/null 2>&1; then
        ir_container_evidence_note_adapter "$_ir_caf_adapter" "$_ir_caf_runtime" \
            "DISCOVERY_$_ir_caf_layout" UNSUPPORTED NONE FIND_UNAVAILABLE 1
        IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1))
        return 0
    fi
    if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$_ir_caf_cap" \
        "$_ir_caf_list" "$_ir_caf_err" \
        find "$_ir_caf_root" '(' -type f -o -type l ')' -print; then
        _ir_caf_rc=0
    else
        _ir_caf_rc=$?
    fi
    [ ! -s "$_ir_caf_err" ] || ir_record_output "${_ir_caf_err#"$IR_ROOT"/}"

    if [ -r "$_ir_caf_list" ]; then
        for _ir_caf_pass in CURRENT ROTATED
        do
        while IFS= read -r _ir_caf_path
        do
            [ "$IR_CONTAINER_LOG_INVENTORY_EXHAUSTED" -eq 0 ] || break
            _ir_caf_generation=''
            _ir_caf_class=''
            _ir_caf_driver=unknown
            _ir_caf_group=${_ir_caf_path%/*}
            _ir_caf_state=UNKNOWN
            case $_ir_caf_layout:$_ir_caf_path in
                KUBE_CONTAINER_LINKS:*.log)
                    _ir_caf_generation=CURRENT
                    _ir_caf_class=CRI_CURRENT
                    _ir_caf_driver=cri-file
                    _ir_caf_group=${_ir_caf_path%.log}
                    ;;
                KUBE_POD_LOGS:*.log)
                    _ir_caf_generation=CURRENT
                    _ir_caf_class=CRI_CURRENT
                    _ir_caf_driver=cri-file
                    ;;
                KUBE_POD_LOGS:*.log.*|KUBE_POD_LOGS:*.log-*)
                    _ir_caf_generation=ROTATED
                    _ir_caf_class=CRI_ROTATED
                    _ir_caf_driver=cri-file
                    ;;
                DOCKER_DATA:*/local-logs/container.log)
                    _ir_caf_generation=CURRENT
                    _ir_caf_class=DOCKER_LOCAL_CURRENT
                    _ir_caf_driver=local
                    _ir_caf_container=${_ir_caf_path%/local-logs/*}
                    _ir_caf_group=$_ir_caf_container
                    _ir_caf_id=${_ir_caf_container##*/}
                    ir_container_adapter_lookup_runtime DOCKER "$_ir_caf_id"
                    _ir_caf_state=$IR_CONTAINER_ADAPTER_STATE
                    ;;
                DOCKER_DATA:*/local-logs/container.log.*|DOCKER_DATA:*/local-logs/container.log-*)
                    _ir_caf_generation=ROTATED
                    _ir_caf_class=DOCKER_LOCAL_ROTATED
                    _ir_caf_driver=local
                    _ir_caf_container=${_ir_caf_path%/local-logs/*}
                    _ir_caf_group=$_ir_caf_container
                    _ir_caf_id=${_ir_caf_container##*/}
                    ir_container_adapter_lookup_runtime DOCKER "$_ir_caf_id"
                    _ir_caf_state=$IR_CONTAINER_ADAPTER_STATE
                    ;;
                DOCKER_DATA:*-json.log)
                    _ir_caf_generation=CURRENT
                    _ir_caf_class=DOCKER_JSON_CURRENT
                    _ir_caf_driver=json-file
                    _ir_caf_id=${_ir_caf_group##*/}
                    ir_container_adapter_lookup_runtime DOCKER "$_ir_caf_id"
                    _ir_caf_state=$IR_CONTAINER_ADAPTER_STATE
                    ;;
                DOCKER_DATA:*-json.log.*|DOCKER_DATA:*-json.log-*)
                    _ir_caf_generation=ROTATED
                    _ir_caf_class=DOCKER_JSON_ROTATED
                    _ir_caf_driver=json-file
                    _ir_caf_id=${_ir_caf_group##*/}
                    ir_container_adapter_lookup_runtime DOCKER "$_ir_caf_id"
                    _ir_caf_state=$IR_CONTAINER_ADAPTER_STATE
                    ;;
                PODMAN_STORAGE:*/userdata/ctr.log)
                    _ir_caf_generation=CURRENT
                    _ir_caf_class=PODMAN_K8S_FILE_CURRENT
                    _ir_caf_driver=k8s-file
                    _ir_caf_container=${_ir_caf_path%/userdata/*}
                    _ir_caf_group=$_ir_caf_container
                    _ir_caf_id=${_ir_caf_container##*/}
                    ir_container_adapter_lookup_runtime PODMAN "$_ir_caf_id"
                    _ir_caf_state=$IR_CONTAINER_ADAPTER_STATE
                    ;;
                PODMAN_STORAGE:*/userdata/ctr.log.*|PODMAN_STORAGE:*/userdata/ctr.log-*)
                    _ir_caf_generation=ROTATED
                    _ir_caf_class=PODMAN_K8S_FILE_ROTATED
                    _ir_caf_driver=k8s-file
                    _ir_caf_container=${_ir_caf_path%/userdata/*}
                    _ir_caf_group=$_ir_caf_container
                    _ir_caf_id=${_ir_caf_container##*/}
                    ir_container_adapter_lookup_runtime PODMAN "$_ir_caf_id"
                    _ir_caf_state=$IR_CONTAINER_ADAPTER_STATE
                    ;;
            esac
            [ -n "$_ir_caf_generation" ] || continue
            [ "$_ir_caf_generation" = "$_ir_caf_pass" ] || continue
            if [ $((IR_CONTAINER_LOG_INDEX - _ir_caf_root_start)) -ge "$_ir_caf_root_limit" ]; then
                IR_CONTAINER_LOG_DISCOVERY_BOUNDED=1
                IR_CONTAINER_LOG_OMITTED_DISCOVERY=$((IR_CONTAINER_LOG_OMITTED_DISCOVERY + 1))
                _ir_caf_root_bounded=1
                break
            fi
            if [ "$_ir_caf_generation" = ROTATED ]; then
                _ir_caf_group_key=$(ir_container_group_key "$_ir_caf_group")
                if command -v grep >/dev/null 2>&1; then
                    _ir_caf_group_count=$(grep -F -x -c "$_ir_caf_group_key" \
                        "$_ir_caf_rotation_seen" 2>/dev/null) || _ir_caf_group_count=0
                else
                    _ir_caf_group_count=0
                fi
                ir_is_uint "$_ir_caf_group_count" || _ir_caf_group_count=0
                if [ "$_ir_caf_group_count" -ge "$_ir_caf_rotation_limit" ]; then
                    IR_CONTAINER_LOG_DISCOVERY_BOUNDED=1
                    IR_CONTAINER_LOG_OMITTED_DISCOVERY=$((IR_CONTAINER_LOG_OMITTED_DISCOVERY + 1))
                    _ir_caf_root_bounded=1
                    continue
                fi
                printf '%s\n' "$_ir_caf_group_key" >> "$_ir_caf_rotation_seen"
            fi
            _ir_caf_rank=$(ir_container_generation_rank "$_ir_caf_path")
            ir_container_evidence_register_file \
                "$_ir_caf_adapter" "$_ir_caf_runtime" "$_ir_caf_root_id" \
                "$_ir_caf_class" "$_ir_caf_group" "$_ir_caf_state" "$_ir_caf_driver" \
                "$_ir_caf_generation" "$_ir_caf_rank" "$_ir_caf_path"
        done < "$_ir_caf_list"
        [ "$IR_CONTAINER_LOG_INVENTORY_EXHAUSTED" -eq 0 ] || break
        done
    fi
    if [ "$IR_CONTAINER_LOG_INVENTORY_EXHAUSTED" -eq 1 ]; then
        _ir_caf_root_bounded=2
    fi
    rm -f -- "$_ir_caf_list" "$_ir_caf_rotation_seen" 2>/dev/null || :

    case $_ir_caf_rc in
        0)
            if [ "$_ir_caf_root_bounded" -eq 2 ]; then
                ir_container_evidence_note_adapter "$_ir_caf_adapter" "$_ir_caf_runtime" \
                    "DISCOVERY_$_ir_caf_layout" BOUNDED_COUNT NONE GLOBAL_CANDIDATE_LIMIT 1
            elif [ "$_ir_caf_root_bounded" -eq 1 ]; then
                ir_container_evidence_note_adapter "$_ir_caf_adapter" "$_ir_caf_runtime" \
                    "DISCOVERY_$_ir_caf_layout" BOUNDED_COUNT NONE ROOT_CANDIDATE_QUOTA 1
            else
                ir_container_evidence_note_adapter "$_ir_caf_adapter" "$_ir_caf_runtime" \
                    "DISCOVERY_$_ir_caf_layout" SUCCESS NONE NONE 0
            fi
            ;;
        124)
            IR_CONTAINER_LOG_DISCOVERY_TIME=$((IR_CONTAINER_LOG_DISCOVERY_TIME + 1))
            ir_container_evidence_note_adapter "$_ir_caf_adapter" "$_ir_caf_runtime" \
                "DISCOVERY_$_ir_caf_layout" BOUNDED_TIME \
                "${_ir_caf_err#"$IR_ROOT"/}" DIRECTORY_DISCOVERY_TIMEOUT 1
            ;;
        125)
            IR_CONTAINER_LOG_DISCOVERY_BYTES=$((IR_CONTAINER_LOG_DISCOVERY_BYTES + 1))
            ir_container_evidence_note_adapter "$_ir_caf_adapter" "$_ir_caf_runtime" \
                "DISCOVERY_$_ir_caf_layout" BOUNDED_BYTES \
                "${_ir_caf_err#"$IR_ROOT"/}" DIRECTORY_LIST_OUTPUT_LIMIT 1
            ;;
        *)
            IR_CONTAINER_LOG_FAILED=$((IR_CONTAINER_LOG_FAILED + 1))
            ir_container_evidence_note_adapter "$_ir_caf_adapter" "$_ir_caf_runtime" \
                "DISCOVERY_$_ir_caf_layout" PARTIAL \
                "${_ir_caf_err#"$IR_ROOT"/}" DIRECTORY_DISCOVERY_FAILED 1
            ;;
    esac
}

ir_container_adapter_add_and_scan_root() {
    _ir_cas_adapter=$1
    _ir_cas_runtime=$2
    _ir_cas_kind=$3
    _ir_cas_path=$4
    _ir_cas_layout=$5
    IR_CONTAINER_ADAPTER_ROOT_ADDED=0
    ir_container_evidence_add_root "$_ir_cas_adapter" "$_ir_cas_runtime" \
        "$_ir_cas_kind" "$_ir_cas_path" || :
    _ir_cas_root_id=$IR_CONTAINER_LAST_ROOT_ID
    if [ -n "$_ir_cas_root_id" ]; then
        IR_CONTAINER_ADAPTER_ROOT_ADDED=1
        ir_container_adapter_find_root "$_ir_cas_adapter" "$_ir_cas_runtime" \
            "$_ir_cas_root_id" "$_ir_cas_path" "$_ir_cas_layout"
    fi
}

ir_container_kubelet_pod_logs_dir() {
    _ir_ckp_config=$1
    [ -r "$_ir_ckp_config" ] || return 1
    command -v sed >/dev/null 2>&1 || return 1
    _ir_ckp_value=$(sed -n 's/^[[:space:]]*podLogsDir:[[:space:]]*//p' \
        "$_ir_ckp_config" 2>/dev/null | sed -n '1p')
    _ir_ckp_value=${_ir_ckp_value%"$IR_CARRIAGE_RETURN"}
    _ir_ckp_value=$(printf '%s' "$_ir_ckp_value" | sed 's/[[:space:]]*$//' 2>/dev/null)
    case $_ir_ckp_value in
        \"*\") _ir_ckp_value=${_ir_ckp_value#\"}; _ir_ckp_value=${_ir_ckp_value%\"} ;;
        \'*\') _ir_ckp_value=${_ir_ckp_value#\'}; _ir_ckp_value=${_ir_ckp_value%\'} ;;
    esac
    ir_container_safe_absolute_path "$_ir_ckp_value" || return 1
    printf '%s\n' "$_ir_ckp_value"
}

ir_container_prepare_kubernetes() {
    _ir_cpk_detected=0
    if [ -d /var/log/containers ] || [ -d /var/log/pods ] || \
       [ -r /var/lib/kubelet/config.yaml ] || [ -d /etc/kubernetes ] || \
       command -v crictl >/dev/null 2>&1 || command -v kubelet >/dev/null 2>&1; then
        _ir_cpk_detected=1
    fi
    _ir_cpk_before=$IR_CONTAINER_LOG_ROOT_COUNT
    ir_container_adapter_add_and_scan_root KUBERNETES_CRI CRI \
        CONTAINER_LINKS /var/log/containers KUBE_CONTAINER_LINKS
    ir_container_adapter_add_and_scan_root KUBERNETES_CRI CRI \
        POD_LOGS /var/log/pods KUBE_POD_LOGS
    _ir_cpk_custom=$(ir_container_kubelet_pod_logs_dir /var/lib/kubelet/config.yaml 2>/dev/null) || \
        _ir_cpk_custom=''
    if [ -n "$_ir_cpk_custom" ] && [ "$_ir_cpk_custom" != /var/log/pods ]; then
        ir_container_adapter_add_and_scan_root KUBERNETES_CRI CRI \
            CUSTOM_POD_LOGS "$_ir_cpk_custom" KUBE_POD_LOGS
    fi
    _ir_cpk_added=$((IR_CONTAINER_LOG_ROOT_COUNT - _ir_cpk_before))
    if [ "$_ir_cpk_added" -gt 0 ]; then
        ir_container_evidence_note_adapter KUBERNETES_CRI CRI WORKLOAD_FILE_LOGS PRESENT NONE NONE 0
    elif [ "$_ir_cpk_detected" -eq 1 ]; then
        ir_container_evidence_note_adapter KUBERNETES_CRI CRI WORKLOAD_FILE_LOGS \
            UNAVAILABLE NONE NO_READABLE_POD_LOG_ROOT 1
    else
        ir_container_evidence_note_adapter KUBERNETES_CRI CRI RUNTIME_DETECTION \
            ABSENT NONE NOT_DETECTED 0
    fi
    IR_CONTAINER_KUBERNETES_DETECTED=$_ir_cpk_detected
}

ir_container_capture_runtime_map() {
    _ir_ccm_runtime=$1
    _ir_ccm_command=$2
    _ir_ccm_output=$3
    _ir_ccm_stderr=$4
    if [ "$_ir_ccm_runtime" = DOCKER ]; then
        _ir_ccm_script='tab=$(printf "\t"); docker ps -aq --no-trunc | ( failed=0; while IFS= read -r id; do case $id in ""|*[!0-9a-f]*) continue ;; esac; docker inspect --format "{{.Id}}${tab}{{.State.Status}}${tab}{{.RestartCount}}${tab}{{.HostConfig.LogConfig.Type}}${tab}{{.LogPath}}" "$id" || failed=1; done; exit "$failed" )'
    else
        _ir_ccm_script='tab=$(printf "\t"); podman ps -aq --no-trunc | ( failed=0; while IFS= read -r id; do case $id in ""|*[!0-9a-f]*) continue ;; esac; podman inspect --type container --format "{{.Id}}${tab}{{.State.Status}}${tab}{{.RestartCount}}${tab}{{.HostConfig.LogConfig.Type}}${tab}{{.LogPath}}" "$id" || failed=1; done; exit "$failed" )'
    fi
    if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" \
        "$_ir_ccm_output" "$_ir_ccm_stderr" sh -c "$_ir_ccm_script"; then
        _ir_ccm_rc=0
    else
        _ir_ccm_rc=$?
    fi
    [ ! -s "$_ir_ccm_output" ] || ir_record_output "${_ir_ccm_output#"$IR_ROOT"/}"
    [ ! -s "$_ir_ccm_stderr" ] || ir_record_output "${_ir_ccm_stderr#"$IR_ROOT"/}"
    case $_ir_ccm_rc in
        0) ir_container_evidence_note_adapter "${_ir_ccm_runtime}_CLI" "$_ir_ccm_runtime" \
                PER_CONTAINER_LOG_MAP SUCCESS "${_ir_ccm_output#"$IR_ROOT"/}" NONE 0 ;;
        124) ir_container_evidence_note_adapter "${_ir_ccm_runtime}_CLI" "$_ir_ccm_runtime" \
                PER_CONTAINER_LOG_MAP BOUNDED_TIME "${_ir_ccm_output#"$IR_ROOT"/}" COMMAND_TIMEOUT 1 ;;
        125) ir_container_evidence_note_adapter "${_ir_ccm_runtime}_CLI" "$_ir_ccm_runtime" \
                PER_CONTAINER_LOG_MAP BOUNDED_BYTES "${_ir_ccm_output#"$IR_ROOT"/}" OUTPUT_LIMIT 1 ;;
        *) ir_container_evidence_note_adapter "${_ir_ccm_runtime}_CLI" "$_ir_ccm_runtime" \
                PER_CONTAINER_LOG_MAP PARTIAL "${_ir_ccm_stderr#"$IR_ROOT"/}" COMMAND_FAILED 1 ;;
    esac
}

ir_container_note_runtime_map_drivers() {
    _ir_cnmd_runtime=$1
    _ir_cnmd_map=$2
    [ -r "$_ir_cnmd_map" ] || return 0
    _ir_cnmd_local=0
    _ir_cnmd_journal=0
    _ir_cnmd_disabled=0
    _ir_cnmd_remote=0
    _ir_cnmd_unknown=0
    while IFS="$IR_TAB" read -r _ir_cnmd_id _ir_cnmd_state _ir_cnmd_restarts \
        _ir_cnmd_driver _ir_cnmd_path
    do
        case $_ir_cnmd_id in ''|*[!0-9a-f]*) continue ;; esac
        case $_ir_cnmd_driver in
            json-file|local|k8s-file) _ir_cnmd_local=$((_ir_cnmd_local + 1)) ;;
            journald) _ir_cnmd_journal=$((_ir_cnmd_journal + 1)) ;;
            none) _ir_cnmd_disabled=$((_ir_cnmd_disabled + 1)) ;;
            ''|'<no value>'|null) _ir_cnmd_unknown=$((_ir_cnmd_unknown + 1)) ;;
            *) _ir_cnmd_remote=$((_ir_cnmd_remote + 1)) ;;
        esac
    done < "$_ir_cnmd_map"
    _ir_cnmd_ref=${_ir_cnmd_map#"$IR_ROOT"/}
    [ "$_ir_cnmd_local" -eq 0 ] || \
        ir_container_evidence_note_adapter "${_ir_cnmd_runtime}_CLI" "$_ir_cnmd_runtime" \
            PER_CONTAINER_LOCAL_DRIVERS PRESENT "$_ir_cnmd_ref" NONE 0
    [ "$_ir_cnmd_journal" -eq 0 ] || \
        ir_container_evidence_note_adapter "${_ir_cnmd_runtime}_CLI" "$_ir_cnmd_runtime" \
            PER_CONTAINER_JOURNAL_DRIVERS DELEGATED "$_ir_cnmd_ref" HOST_JOURNAL_MODULE 0
    [ "$_ir_cnmd_disabled" -eq 0 ] || \
        ir_container_evidence_note_adapter "${_ir_cnmd_runtime}_CLI" "$_ir_cnmd_runtime" \
            PER_CONTAINER_DISABLED_DRIVERS UNAVAILABLE "$_ir_cnmd_ref" LOGGING_DISABLED 1
    [ "$_ir_cnmd_remote" -eq 0 ] || \
        ir_container_evidence_note_adapter "${_ir_cnmd_runtime}_CLI" "$_ir_cnmd_runtime" \
            PER_CONTAINER_REMOTE_DRIVERS UNSUPPORTED "$_ir_cnmd_ref" REMOTE_OR_PLUGIN_CONTENT_NOT_LOCAL 1
    [ "$_ir_cnmd_unknown" -eq 0 ] || \
        ir_container_evidence_note_adapter "${_ir_cnmd_runtime}_CLI" "$_ir_cnmd_runtime" \
            PER_CONTAINER_UNKNOWN_DRIVERS PARTIAL "$_ir_cnmd_ref" DRIVER_METADATA_UNAVAILABLE 1
}

ir_container_add_docker_data_root() {
    _ir_cdr_data_root=$1
    _ir_cdr_source=$2
    _ir_cdr_data_root=${_ir_cdr_data_root%"$IR_CARRIAGE_RETURN"}
    ir_container_safe_absolute_path "$_ir_cdr_data_root" || return 0
    [ "$_ir_cdr_data_root" != / ] || return 0
    ir_container_adapter_add_and_scan_root DOCKER_FILES DOCKER \
        "$_ir_cdr_source" "${_ir_cdr_data_root%/}/containers" DOCKER_DATA
}

ir_container_prepare_docker() {
    _ir_cpd_detected=0
    [ -d /var/lib/docker/containers ] && _ir_cpd_detected=1
    [ -d /opt/docker/containers ] && _ir_cpd_detected=1
    command -v docker >/dev/null 2>&1 && _ir_cpd_detected=1
    IR_CONTAINER_DOCKER_MAP="$IR_ROOT/01_raw/containers/docker_log_map.raw"
    if command -v docker >/dev/null 2>&1; then
        ir_container_capture_runtime_map DOCKER docker "$IR_CONTAINER_DOCKER_MAP" \
            "$IR_ROOT/01_raw/containers/docker_log_map.stderr.raw"
        ir_container_note_runtime_map_drivers DOCKER "$IR_CONTAINER_DOCKER_MAP"
        _ir_cpd_root_raw="$IR_ROOT/01_raw/containers/docker_root_dir.raw"
        _ir_cpd_root_err="$IR_ROOT/01_raw/containers/docker_root_dir.stderr.raw"
        if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_CONFIG_FILE_BYTES" \
            "$_ir_cpd_root_raw" "$_ir_cpd_root_err" docker info --format '{{.DockerRootDir}}'; then
            _ir_cpd_root_rc=0
        else
            _ir_cpd_root_rc=$?
        fi
        [ ! -s "$_ir_cpd_root_raw" ] || ir_record_output "${_ir_cpd_root_raw#"$IR_ROOT"/}"
        [ ! -s "$_ir_cpd_root_err" ] || ir_record_output "${_ir_cpd_root_err#"$IR_ROOT"/}"
        _ir_cpd_driver_raw="$IR_ROOT/01_raw/containers/docker_logging_driver.raw"
        _ir_cpd_driver_err="$IR_ROOT/01_raw/containers/docker_logging_driver.stderr.raw"
        if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_CONFIG_FILE_BYTES" \
            "$_ir_cpd_driver_raw" "$_ir_cpd_driver_err" docker info --format '{{.LoggingDriver}}'; then
            _ir_cpd_driver_rc=0
        else
            _ir_cpd_driver_rc=$?
        fi
        [ ! -s "$_ir_cpd_driver_raw" ] || ir_record_output "${_ir_cpd_driver_raw#"$IR_ROOT"/}"
        [ ! -s "$_ir_cpd_driver_err" ] || ir_record_output "${_ir_cpd_driver_err#"$IR_ROOT"/}"
    else
        _ir_cpd_root_rc=127
        _ir_cpd_driver_rc=127
    fi

    _ir_cpd_before=$IR_CONTAINER_LOG_ROOT_COUNT
    ir_container_add_docker_data_root /var/lib/docker DEFAULT_DATA_ROOT
    ir_container_add_docker_data_root /opt/docker COMMON_ALTERNATE_DATA_ROOT
    if [ "${_ir_cpd_root_rc:-127}" -eq 0 ] && [ -r "${_ir_cpd_root_raw:-}" ]; then
        IFS= read -r _ir_cpd_root < "$_ir_cpd_root_raw" || _ir_cpd_root=''
        ir_container_add_docker_data_root "$_ir_cpd_root" DISCOVERED_DATA_ROOT
        ir_container_evidence_note_adapter DOCKER_CLI DOCKER DATA_ROOT_DISCOVERY \
            SUCCESS "${_ir_cpd_root_raw#"$IR_ROOT"/}" NONE 0
    elif [ "$_ir_cpd_detected" -eq 1 ]; then
        ir_container_evidence_note_adapter DOCKER_CLI DOCKER DATA_ROOT_DISCOVERY \
            PARTIAL NONE DOCKER_ROOT_DIR_DISCOVERY_FAILED 1
    fi
    _ir_cpd_added=$((IR_CONTAINER_LOG_ROOT_COUNT - _ir_cpd_before))
    if [ "$_ir_cpd_added" -gt 0 ]; then
        ir_container_evidence_note_adapter DOCKER_FILES DOCKER LOCAL_FILE_LOGS PRESENT NONE NONE 0
    elif [ "$_ir_cpd_detected" -eq 1 ]; then
        ir_container_evidence_note_adapter DOCKER_FILES DOCKER LOCAL_FILE_LOGS \
            UNAVAILABLE NONE NO_READABLE_DOCKER_LOG_ROOT 1
    else
        ir_container_evidence_note_adapter DOCKER_FILES DOCKER RUNTIME_DETECTION ABSENT NONE NOT_DETECTED 0
    fi
    if [ "${_ir_cpd_driver_rc:-127}" -eq 0 ] && [ -r "${_ir_cpd_driver_raw:-}" ]; then
        IFS= read -r _ir_cpd_driver < "$_ir_cpd_driver_raw" || _ir_cpd_driver=unknown
        _ir_cpd_driver=${_ir_cpd_driver%"$IR_CARRIAGE_RETURN"}
        case $_ir_cpd_driver in
            json-file|local)
                ir_container_evidence_note_adapter DOCKER_CLI DOCKER DEFAULT_LOG_DRIVER \
                    LOCAL_FILE "${_ir_cpd_driver_raw#"$IR_ROOT"/}" NONE 0
                ;;
            journald)
                ir_container_evidence_note_adapter DOCKER_CLI DOCKER DEFAULT_LOG_DRIVER \
                    DELEGATED "${_ir_cpd_driver_raw#"$IR_ROOT"/}" HOST_JOURNAL_MODULE 0
                ;;
            none)
                ir_container_evidence_note_adapter DOCKER_CLI DOCKER DEFAULT_LOG_DRIVER \
                    UNAVAILABLE "${_ir_cpd_driver_raw#"$IR_ROOT"/}" LOGGING_DISABLED 1
                ;;
            *)
                ir_container_evidence_note_adapter DOCKER_CLI DOCKER DEFAULT_LOG_DRIVER \
                    UNSUPPORTED "${_ir_cpd_driver_raw#"$IR_ROOT"/}" REMOTE_OR_PLUGIN_DRIVER_LOCAL_CONTENT_UNAVAILABLE 1
                ;;
        esac
    elif [ "$_ir_cpd_detected" -eq 1 ]; then
        ir_container_evidence_note_adapter DOCKER_CLI DOCKER DEFAULT_LOG_DRIVER \
            PARTIAL NONE DRIVER_DISCOVERY_FAILED 1
    fi
    IR_CONTAINER_DOCKER_DETECTED=$_ir_cpd_detected
}

ir_container_add_podman_graph_root() {
    _ir_cpgr_graph_root=$1
    _ir_cpgr_source=$2
    _ir_cpgr_graph_root=${_ir_cpgr_graph_root%"$IR_CARRIAGE_RETURN"}
    ir_container_safe_absolute_path "$_ir_cpgr_graph_root" || return 0
    [ "$_ir_cpgr_graph_root" != / ] || return 0
    ir_container_adapter_add_and_scan_root PODMAN_FILES PODMAN \
        "$_ir_cpgr_source" "${_ir_cpgr_graph_root%/}/overlay-containers" PODMAN_STORAGE
}

ir_container_prepare_podman() {
    _ir_cpp_detected=0
    [ -d /var/lib/containers/storage/overlay-containers ] && _ir_cpp_detected=1
    command -v podman >/dev/null 2>&1 && _ir_cpp_detected=1
    IR_CONTAINER_PODMAN_MAP="$IR_ROOT/01_raw/containers/podman_log_map.raw"
    if command -v podman >/dev/null 2>&1; then
        ir_container_capture_runtime_map PODMAN podman "$IR_CONTAINER_PODMAN_MAP" \
            "$IR_ROOT/01_raw/containers/podman_log_map.stderr.raw"
        ir_container_note_runtime_map_drivers PODMAN "$IR_CONTAINER_PODMAN_MAP"
        _ir_cpp_root_raw="$IR_ROOT/01_raw/containers/podman_graph_root.raw"
        _ir_cpp_root_err="$IR_ROOT/01_raw/containers/podman_graph_root.stderr.raw"
        if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_CONFIG_FILE_BYTES" \
            "$_ir_cpp_root_raw" "$_ir_cpp_root_err" podman info --format '{{.Store.GraphRoot}}'; then
            _ir_cpp_root_rc=0
        else
            _ir_cpp_root_rc=$?
        fi
        [ ! -s "$_ir_cpp_root_raw" ] || ir_record_output "${_ir_cpp_root_raw#"$IR_ROOT"/}"
        [ ! -s "$_ir_cpp_root_err" ] || ir_record_output "${_ir_cpp_root_err#"$IR_ROOT"/}"
    else
        _ir_cpp_root_rc=127
    fi
    _ir_cpp_before=$IR_CONTAINER_LOG_ROOT_COUNT
    ir_container_add_podman_graph_root /var/lib/containers/storage DEFAULT_ROOTFUL_GRAPH_ROOT
    if [ "${_ir_cpp_root_rc:-127}" -eq 0 ] && [ -r "${_ir_cpp_root_raw:-}" ]; then
        IFS= read -r _ir_cpp_root < "$_ir_cpp_root_raw" || _ir_cpp_root=''
        ir_container_add_podman_graph_root "$_ir_cpp_root" DISCOVERED_GRAPH_ROOT
        ir_container_evidence_note_adapter PODMAN_CLI PODMAN GRAPH_ROOT_DISCOVERY \
            SUCCESS "${_ir_cpp_root_raw#"$IR_ROOT"/}" NONE 0
    elif [ "$_ir_cpp_detected" -eq 1 ]; then
        ir_container_evidence_note_adapter PODMAN_CLI PODMAN GRAPH_ROOT_DISCOVERY \
            PARTIAL NONE GRAPH_ROOT_DISCOVERY_FAILED 1
    fi
    _ir_cpp_added=$((IR_CONTAINER_LOG_ROOT_COUNT - _ir_cpp_before))
    if [ "$_ir_cpp_added" -gt 0 ]; then
        ir_container_evidence_note_adapter PODMAN_FILES PODMAN LOCAL_FILE_LOGS PRESENT NONE NONE 0
    elif [ "$_ir_cpp_detected" -eq 1 ]; then
        ir_container_evidence_note_adapter PODMAN_FILES PODMAN LOCAL_FILE_LOGS \
            UNAVAILABLE NONE NO_READABLE_PODMAN_LOG_ROOT 1
    else
        ir_container_evidence_note_adapter PODMAN_FILES PODMAN RUNTIME_DETECTION ABSENT NONE NOT_DETECTED 0
    fi
    if [ "$_ir_cpp_detected" -eq 1 ]; then
        ir_container_evidence_note_adapter PODMAN_FILES PODMAN ROOTLESS_OTHER_USERS \
            UNAVAILABLE NONE ROOTLESS_CONTEXT_NOT_ENUMERATED 1
    fi
    IR_CONTAINER_PODMAN_DETECTED=$_ir_cpp_detected
}

ir_container_note_host_journal_coverage() {
    _ir_cjh_detected=$(( ${IR_CONTAINER_KUBERNETES_DETECTED:-0} + \
        ${IR_CONTAINER_DOCKER_DETECTED:-0} + ${IR_CONTAINER_PODMAN_DETECTED:-0} ))
    [ "$_ir_cjh_detected" -gt 0 ] || return 0
    if [ -s "$IR_ROOT/01_raw/logs/journal_lookback.raw" ]; then
        ir_container_evidence_note_adapter HOST_LOGS JOURNAL RUNTIME_AND_DRIVER_JOURNAL \
            DELEGATED 01_raw/logs/journal_lookback.raw HOST_LOG_MODULE_RENDERED_TEXT 0
    elif [ "$SENSITIVE" = metadata ]; then
        ir_container_evidence_note_adapter HOST_LOGS JOURNAL RUNTIME_AND_DRIVER_JOURNAL \
            POLICY_OMITTED NONE METADATA_POLICY 0
    elif ! command -v journalctl >/dev/null 2>&1; then
        ir_container_evidence_note_adapter HOST_LOGS JOURNAL RUNTIME_AND_DRIVER_JOURNAL \
            UNAVAILABLE NONE JOURNALCTL_UNAVAILABLE 1
    else
        ir_container_evidence_note_adapter HOST_LOGS JOURNAL RUNTIME_AND_DRIVER_JOURNAL \
            PARTIAL NONE HOST_LOG_MODULE_ARTIFACT_MISSING 1
    fi
}

module_container_baseline() {
    _ir_container_any=0
    _ir_container_ok=0
    _ir_container_fail=0
    _ir_container_bounded_time=0
    _ir_container_bounded_bytes=0
    _ir_container_identity_weak=0
    _ir_container_identity_changed=0
    _ir_container_inventory_fail=0
    _ir_container_inventory_bounded_time=0
    _ir_container_inventory_bounded_bytes=0
    ir_container_evidence_init
    _ir_container_inventory_index="$IR_ROOT/01_raw/containers/runtime_command_coverage.tsv"
    printf 'source_id\tcommand\tstatus\texit_code\tartifact_refs\tgap_reason\n' \
        > "$_ir_container_inventory_index"

    for _ir_pair in \
        'docker_ps:docker:ps:-a:--no-trunc' \
        'docker_info:docker:info' \
        'podman_ps:podman:ps:-a:--no-trunc' \
        'podman_info:podman:info' \
        'ctr_containers:ctr:containers:list' \
        'ctr_k8s_containers:ctr:-n:k8s.io:containers:list' \
        'crictl_ps:crictl:ps:-a' \
        'crictl_ps_json:crictl:ps:-a:-o:json' \
        'crictl_pods_json:crictl:pods:-o:json' \
        'crictl_info:crictl:info' \
        'crio_status_info:crio:status:info' \
        'lxc_list:lxc-ls:--fancy'
    do
        _ir_name=${_ir_pair%%:*}
        _ir_rest=${_ir_pair#*:}
        _ir_cmd=${_ir_rest%%:*}
        _ir_args=${_ir_rest#*:}
        command -v "$_ir_cmd" >/dev/null 2>&1 || continue
        _ir_container_any=$((_ir_container_any + 1))
        _ir_oldifs=$IFS
        IFS=:
        set -- $_ir_args
        IFS=$_ir_oldifs
        _ir_out="$IR_ROOT/01_raw/containers/${_ir_name}.raw"
        _ir_err="$IR_ROOT/01_raw/containers/${_ir_name}.stderr.raw"
        if ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" \
            "$_ir_out" "$_ir_err" "$_ir_cmd" "$@"; then
            _ir_rc=0
        else
            _ir_rc=$?
        fi
        _ir_inventory_refs=''
        if [ -s "$_ir_out" ]; then
            ir_record_output "${_ir_out#"$IR_ROOT"/}"
            _ir_inventory_refs=${_ir_out#"$IR_ROOT"/}
        fi
        if [ -s "$_ir_err" ]; then
            ir_record_output "${_ir_err#"$IR_ROOT"/}"
            [ -z "$_ir_inventory_refs" ] || _ir_inventory_refs="${_ir_inventory_refs},"
            _ir_inventory_refs="${_ir_inventory_refs}${_ir_err#"$IR_ROOT"/}"
        fi
        case $_ir_rc in
            0)
                _ir_inventory_status=SUCCESS
                _ir_inventory_gap=NONE
                _ir_container_ok=$((_ir_container_ok + 1))
                ;;
            124)
                _ir_inventory_status=BOUNDED_TIME
                _ir_inventory_gap=COMMAND_TIMEOUT
                _ir_container_inventory_bounded_time=$((_ir_container_inventory_bounded_time + 1))
                ;;
            125)
                _ir_inventory_status=BOUNDED_BYTES
                _ir_inventory_gap=OUTPUT_LIMIT
                _ir_container_inventory_bounded_bytes=$((_ir_container_inventory_bounded_bytes + 1))
                ;;
            *)
                _ir_inventory_status=PARTIAL
                _ir_inventory_gap=COMMAND_FAILED
                _ir_container_inventory_fail=$((_ir_container_inventory_fail + 1))
                ;;
        esac
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_name" "$_ir_cmd" "$_ir_inventory_status" "$_ir_rc" \
            "${_ir_inventory_refs:-NONE}" "$_ir_inventory_gap" \
            >> "$_ir_container_inventory_index"
    done
    ir_record_output 01_raw/containers/runtime_command_coverage.tsv

    ir_container_prepare_kubernetes
    ir_container_prepare_docker
    ir_container_prepare_podman
    ir_container_note_host_journal_coverage
    ir_container_evidence_schedule
    ir_container_evidence_finalize

    for _ir_path in \
        /etc/docker /etc/containerd /etc/crio /etc/containers /etc/cni/net.d \
        /var/lib/kubelet/config.yaml /etc/kubernetes/manifests
    do
        [ -e "$_ir_path" ] || continue
        _ir_container_any=$((_ir_container_any + 1))
        _ir_safe=$(printf '%s' "$_ir_path" | tr '/.' '__' | tr -cd 'A-Za-z0-9_-')
        if [ -d "$_ir_path" ]; then
            _ir_container_identity_applicable=0
            if ir_capture_tree_tar "$_ir_path" "$IR_ROOT/01_raw/containers/${_ir_safe}.tar" \
                "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES"; then
                _ir_container_rc=0
            else
                _ir_container_rc=$?
            fi
        else
            _ir_container_identity_applicable=1
            if ir_capture_bounded_file "$_ir_path" "$IR_ROOT/01_raw/containers/${_ir_safe}.raw" \
                "$MAX_CONFIG_FILE_BYTES"; then
                _ir_container_rc=0
            else
                _ir_container_rc=$?
            fi
        fi
        case $_ir_container_rc in
            0) _ir_container_ok=$((_ir_container_ok + 1)) ;;
            "$IR_CAPTURE_RC_WEAK_IDENTITY")
                _ir_container_ok=$((_ir_container_ok + 1))
                _ir_container_identity_weak=$((_ir_container_identity_weak + 1))
                ;;
            "$IR_CAPTURE_RC_CHANGED_DURING_READ")
                _ir_container_ok=$((_ir_container_ok + 1))
                _ir_container_identity_changed=$((_ir_container_identity_changed + 1))
                ;;
            124) _ir_container_bounded_time=$((_ir_container_bounded_time + 1)) ;;
            125)
                _ir_container_bounded_bytes=$((_ir_container_bounded_bytes + 1))
                if [ "$_ir_container_identity_applicable" -eq 1 ]; then
                    case ${IR_LAST_CAPTURE_IDENTITY_STATE:-NOT_EVALUATED} in
                        WEAKLY_OBSERVED) _ir_container_identity_weak=$((_ir_container_identity_weak + 1)) ;;
                        CHANGED_DURING_READ) _ir_container_identity_changed=$((_ir_container_identity_changed + 1)) ;;
                    esac
                fi
                ;;
            *) _ir_container_fail=$((_ir_container_fail + 1)) ;;
        esac
    done

    _ir_container_any=$((_ir_container_any + IR_CONTAINER_LOG_ROOT_COUNT))
    _ir_container_fail=$((_ir_container_fail + IR_CONTAINER_LOG_FAILED))
    _ir_container_bounded_time=$((_ir_container_bounded_time + IR_CONTAINER_LOG_BOUNDED_TIME + IR_CONTAINER_LOG_DISCOVERY_TIME))
    _ir_container_bounded_bytes=$((_ir_container_bounded_bytes + IR_CONTAINER_LOG_BOUNDED_BYTES + IR_CONTAINER_LOG_DISCOVERY_BYTES))
    _ir_container_identity_weak=$((_ir_container_identity_weak + IR_CONTAINER_LOG_IDENTITY_WEAK))
    _ir_container_identity_changed=$((_ir_container_identity_changed + IR_CONTAINER_LOG_IDENTITY_CHANGED))
    _ir_container_inventory_degraded=$((_ir_container_inventory_fail + \
        _ir_container_inventory_bounded_time + _ir_container_inventory_bounded_bytes))
    _ir_container_logs_complete=0
    case ${IR_CONTAINER_LOG_COVERAGE_STATUS:-UNKNOWN} in
        COMPLETE|COMPLETE_WITH_DECLARED_GAPS)
            [ "$IR_CONTAINER_LOG_CAPTURED" -gt 0 ] && _ir_container_logs_complete=1
            ;;
    esac
    if [ "$_ir_container_any" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_CONTAINER_RUNTIME_OBSERVED
    elif [ "$_ir_container_fail" -gt 0 ] || [ "$_ir_container_identity_changed" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_CONTAINER_SOURCES_DEGRADED
    elif [ "$_ir_container_bounded_time" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME CONTAINER_ACQUISITION_TIME_BOUND
    elif [ "$_ir_container_bounded_bytes" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES CONTAINER_ACQUISITION_BYTE_BOUND
    elif [ "$IR_CONTAINER_LOG_DISCOVERY_BOUNDED" -gt 0 ] || \
         [ "$IR_CONTAINER_LOG_BOUNDED_COUNT" -gt 0 ]; then
        ir_set_action_status BOUNDED_COUNT CONTAINER_ACQUISITION_COUNT_BOUND
    elif [ "$_ir_container_inventory_degraded" -gt 0 ] && \
         [ "$_ir_container_logs_complete" -eq 1 ]; then
        ir_set_action_status SUCCESS CONTAINER_BASELINE_AND_LOGS_CAPTURED_WITH_RUNTIME_INVENTORY_GAPS
    elif [ "$_ir_container_inventory_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL RUNTIME_INVENTORY_DEGRADED
    elif [ "$_ir_container_inventory_bounded_time" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME RUNTIME_INVENTORY_TIME_BOUND
    elif [ "$_ir_container_inventory_bounded_bytes" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES RUNTIME_INVENTORY_BYTE_BOUND
    elif [ "$_ir_container_identity_weak" -gt 0 ]; then
        ir_set_action_status SUCCESS CONTAINER_BASELINE_CAPTURED_IDENTITY_DEGRADED
    elif [ "$IR_CONTAINER_ADAPTER_DECLARED_GAPS" -gt 0 ]; then
        ir_set_action_status SUCCESS CONTAINER_BASELINE_CAPTURED_WITH_DECLARED_GAPS
    elif [ "$IR_CONTAINER_LOG_ROOT_COUNT" -gt 0 ] && [ "$IR_CONTAINER_LOG_INDEX" -gt 0 ]; then
        ir_set_action_status SUCCESS CONTAINER_BASELINE_AND_LOGS_CAPTURED
    elif [ "$IR_CONTAINER_LOG_ROOT_COUNT" -gt 0 ]; then
        ir_set_action_status SUCCESS CONTAINER_BASELINE_CAPTURED_LOG_ROOTS_EMPTY
    else
        ir_set_action_status SUCCESS CONTAINER_BASELINE_CAPTURED
    fi
    printf 'container_sources=%s captured=%s failures=%s bounded_time=%s bounded_bytes=%s identity_weak=%s identity_changed=%s inventory_failures=%s inventory_bounded_time=%s inventory_bounded_bytes=%s log_coverage=%s log_roots=%s log_inventoried=%s log_eligible=%s log_selected=%s log_captured=%s log_omitted=%s log_bytes=%s adapter_gaps=%s scheduler=generation_then_stable_group_hash\n' \
        "$_ir_container_any" "$_ir_container_ok" "$_ir_container_fail" \
        "$_ir_container_bounded_time" "$_ir_container_bounded_bytes" \
        "$_ir_container_identity_weak" "$_ir_container_identity_changed" \
        "$_ir_container_inventory_fail" "$_ir_container_inventory_bounded_time" \
        "$_ir_container_inventory_bounded_bytes" "${IR_CONTAINER_LOG_COVERAGE_STATUS:-UNKNOWN}" \
        "$IR_CONTAINER_LOG_ROOT_COUNT" "$IR_CONTAINER_LOG_INDEX" "$IR_CONTAINER_LOG_ELIGIBLE" \
        "$IR_CONTAINER_LOG_SELECTED" "$IR_CONTAINER_LOG_CAPTURED" "$IR_CONTAINER_LOG_OMITTED" \
        "$IR_CONTAINER_LOG_BYTES_USED" "$IR_CONTAINER_ADAPTER_DECLARED_GAPS"
    return 0
}

# END collector/modules/containers.sh

# BEGIN collector/modules/finalize.sh
ir_write_embedded_schema() {
    cat > "$IR_ROOT/00_case/schema_manifest.json" <<EOF
{
  "schema_id": "linux-ir-evidence",
  "schema_version": "$IR_SCHEMA_VERSION",
  "release_id": "$IR_RELEASE_ID",
  "object_id_algorithms": {
    "collection_id": "collection-id-v1",
    "process_id": "boot-id+pid+start-ticks-v1",
    "content_id": "sha256-v1"
  },
  "control_encoding": "ASCII TSV with enumerated fields only; empty fields forbidden; NONE/UNKNOWN are explicit sentinels",
  "arbitrary_path_encoding": "NUL stream plus lowercase path_hex",
  "raw_encoding": "unchanged bytes",
  "process_raw_bundle_format": "uncompressed tar generated by the host tar implementation with member root ./processes; loose status.raw, cmdline.raw and link_exe.raw remain direct references, while other loose originals are retained in the declared external recovery path until trusted verification",
  "metadata_stream_formats": {
    "FULL_METADATA": "NUL fields: type,mode_numeric,uid,gid,size,mtime_fractional,device,inode,path",
    "PORTABLE_METADATA_V1": "NUL fields: type_symbol,mode_symbolic,uid,gid,size,UNKNOWN_mtime,UNKNOWN_device,inode,path,provider,strength",
    "PATH_ONLY": "NUL-terminated paths; explicitly degraded"
  },
  "tables": {
    "clock": "1.0",
    "action_events": "1.0",
    "action_runs": "1.0",
    "process_observations": "1.0",
    "process_raw_compaction": "1.2",
    "main_executable_observations": "1.0",
    "main_executable_identity_providers": "1.0",
    "main_executable_evaluations": "1.0",
    "priority_transactions": "1.0",
    "priority_transaction_network": "1.0",
    "priority_transaction_fd": "1.0",
    "mapping_observations": "1.0",
    "sample_sources": "1.0",
    "sample_lifecycle": "1.0",
    "sample_source_identities": "1.0",
    "coverage_roots": "1.0",
    "network_command_index": "1.0",
    "kernel_command_index": "1.0",
    "home_scope_decisions": "1.0",
    "persistence_sources": "2.0",
    "persistence_objects": "2.0",
    "preservation_requirements": "1.0",
    "preservation_results": "1.0",
    "evidence_gaps": "1.0",
    "file_preservation_schedule": "1.0"
  },
  "analyzer_compatibility": {"minimum": "15.0", "maximum_major": 15}
}
EOF
    cat > "$IR_ROOT/analyzer_requirements/required_release.json" <<EOF
{
  "release_id": "$IR_RELEASE_ID",
  "schema_version": "$IR_SCHEMA_VERSION",
  "trusted_analyzer_minimum": "15.0",
  "package_code_execution_allowed": false
}
EOF
    cp -- "$IR_ROOT/00_case/schema_manifest.json" "$IR_ROOT/analyzer_requirements/schema_manifest.json" 2>/dev/null || \
        ir_copy_raw "$IR_ROOT/00_case/schema_manifest.json" "$IR_ROOT/analyzer_requirements/schema_manifest.json" || return 1
}

ir_validate_preseal_action_registry() {
    _ir_vpar_missing=0
    for _ir_vpar_action in \
        precheck_identity precheck_capabilities precheck_space \
        core_network_proc network_host_commands core_proc_snapshot \
        priority_process_transactions kernel_baseline accounts_baseline \
        persistence_baseline logs_baseline home_coverage filesystem_roots \
        evidence_file_preservation container_baseline priority_sample_validation
    do
        _ir_vpar_state=$(ir_action_state "$_ir_vpar_action")
        if [ "$_ir_vpar_state" = MISSING ]; then
            _ir_vpar_missing=$((_ir_vpar_missing + 1))
            printf 'MISSING_REQUIRED_PRESEAL_ACTION\t%s\n' "$_ir_vpar_action" \
                >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done
    [ "$_ir_vpar_missing" -eq 0 ]
}

ir_validate_preseal_priority_transaction_contract() {
    # The transaction tables are a cross-artifact contract, not a best-effort
    # log.  Validate them before the manifest is sealed so an incomplete
    # network/fd relationship is reported as a gap instead of silently
    # appearing complete to the workstation analyzer.
    _ir_pt_bad=0
    _ir_pt_tx="$IR_ROOT/02_host_advisory/priority_transactions.tsv"
    [ -f "$_ir_pt_tx" ] || {
        printf 'MISSING_PRIORITY_TRANSACTIONS_TABLE\n' >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        IR_PRIORITY_TX_CONTRACT_BAD=1
        return 1
    }
    _ir_pt_header=$(sed -n '1p' "$_ir_pt_tx" 2>/dev/null || printf '')
    _ir_pt_expected='process_id	pid	transaction_id	start_ticks_pre	start_ticks_post	identity_state	sample_result	network_result'
    [ "$_ir_pt_header" = "$_ir_pt_expected" ] || {
        printf 'INVALID_PRIORITY_TRANSACTIONS_HEADER\n' >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        _ir_pt_bad=$((_ir_pt_bad + 1))
    }
    while IFS="$IR_TAB" read -r _ir_pt_process _ir_pt_pid _ir_pt_txid _ir_pt_pre _ir_pt_post _ir_pt_identity _ir_pt_sample _ir_pt_network
    do
        [ "$_ir_pt_process" = process_id ] && continue
        [ -n "$_ir_pt_process" ] || continue
        case $_ir_pt_process in *[!A-Za-z0-9._-]*|'')
            printf 'INVALID_PRIORITY_TRANSACTION_PROCESS_ID\t%s\n' "$_ir_pt_process" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue ;;
        esac
        case $_ir_pt_txid in tx1|tx2) : ;; *)
            printf 'INVALID_PRIORITY_TRANSACTION_ID\t%s\t%s\n' "$_ir_pt_process" "$_ir_pt_txid" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue ;;
        esac
        case $_ir_pt_identity in STABLE|CHANGED_DURING_READ) : ;; CHANGED_BEFORE_TRANSACTION) continue ;; *)
            printf 'INVALID_PRIORITY_TRANSACTION_IDENTITY\t%s\t%s\n' "$_ir_pt_process" "$_ir_pt_identity" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue ;;
        esac
        _ir_pt_dir="$IR_ROOT/01_raw/volatile/priority_transactions/$_ir_pt_process/$_ir_pt_txid"
        for _ir_pt_required in link_ns_net.raw fd_pre_index.tsv fd_post_index.tsv fd_snapshots.tsv net_index.tsv
        do
            if [ ! -f "$_ir_pt_dir/$_ir_pt_required" ]; then
                printf 'MISSING_PRIORITY_TRANSACTION_ARTIFACT\t%s\t%s\n' "$_ir_pt_process" "$_ir_pt_required" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            fi
        done
        for _ir_pt_phase in pre post
        do
            _ir_pt_fd="$_ir_pt_dir/fd_${_ir_pt_phase}_index.tsv"
            [ -f "$_ir_pt_fd" ] || continue
            _ir_pt_fd_header=$(sed -n '1p' "$_ir_pt_fd" 2>/dev/null || printf '')
            _ir_pt_fd_expected='snapshot_id	fd	target_path_hex	target_raw_ref	target_kind	socket_inode'
            [ "$_ir_pt_fd_header" = "$_ir_pt_fd_expected" ] || {
                printf 'INVALID_PRIORITY_FD_INDEX_HEADER\t%s\n' "$_ir_pt_fd" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
                continue
            }
            while IFS="$IR_TAB" read -r _ir_fd_snap _ir_fd_num _ir_fd_hex _ir_fd_ref _ir_fd_kind _ir_fd_inode
            do
                [ "$_ir_fd_snap" = snapshot_id ] && continue
                [ -n "$_ir_fd_num" ] || continue
                case $_ir_fd_num in *[!0-9]*)
                    printf 'INVALID_PRIORITY_FD_NUMBER\t%s\n' "$_ir_pt_fd" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
                esac
                if [ "$_ir_fd_ref" = NONE ] || [ ! -f "$IR_ROOT/$_ir_fd_ref" ]; then
                    printf 'MISSING_PRIORITY_FD_TARGET\t%s\t%s\n' "$_ir_pt_fd" "$_ir_fd_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    _ir_pt_bad=$((_ir_pt_bad + 1))
                fi
                case $_ir_fd_kind in SOCKET|NON_SOCKET) : ;; *)
                    printf 'INVALID_PRIORITY_FD_KIND\t%s\t%s\n' "$_ir_pt_fd" "$_ir_fd_kind" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
                esac
            done < "$_ir_pt_fd"
        done
        _ir_pt_snap="$_ir_pt_dir/fd_snapshots.tsv"
        if [ -f "$_ir_pt_snap" ]; then
            _ir_pt_snap_header=$(sed -n '1p' "$_ir_pt_snap" 2>/dev/null || printf '')
            _ir_pt_snap_expected=$(printf 'snapshot_id\tphase\tstart_epoch\tstart_monotonic_ns\tend_epoch\tend_monotonic_ns\tobserved_fds\tsocket_fds\tbounded\tsnapshot_state\tread_failures')
            [ "$_ir_pt_snap_header" = "$_ir_pt_snap_expected" ] || {
                printf 'INVALID_PRIORITY_FD_SNAPSHOT_HEADER\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            }
            while IFS="$IR_TAB" read -r _ir_snap_id _ir_snap_phase _ir_snap_se _ir_snap_sm _ir_snap_ee _ir_snap_em _ir_snap_count _ir_snap_sockets _ir_snap_bounded _ir_snap_state _ir_snap_failures
            do
                [ "$_ir_snap_id" = snapshot_id ] && continue
                case $_ir_snap_phase in pre|post) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_PHASE\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
                case $_ir_snap_state in SUCCESS|EMPTY_VALIDATED|DENIED|RACED|PARTIAL|BOUNDED_COUNT) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_STATE\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
                case $_ir_snap_failures in *[!0-9]*|'') _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_FAILURE_COUNT\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
                case $_ir_snap_bounded in 0|1) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_FD_SNAPSHOT_BOUND\t%s\n' "$_ir_pt_snap" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            done < "$_ir_pt_snap"
        fi
        _ir_pt_net="$_ir_pt_dir/net_index.tsv"
        [ -f "$_ir_pt_net" ] || continue
        _ir_pt_net_header=$(sed -n '1p' "$_ir_pt_net" 2>/dev/null || printf '')
        _ir_pt_net_expected='fd_snapshot_id	table_name	netns_inode	source_path	artifact_ref	capture_start_epoch	capture_start_monotonic_ns	capture_end_epoch	capture_end_monotonic_ns	status	bytes	limit_bytes	stderr_ref	raw_budget_state'
        [ "$_ir_pt_net_header" = "$_ir_pt_net_expected" ] || {
            printf 'INVALID_PRIORITY_NETWORK_INDEX_HEADER\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            _ir_pt_bad=$((_ir_pt_bad + 1)); continue
        }
        _ir_pt_net_rows=0
        _ir_pt_seen_tcp=0; _ir_pt_seen_tcp6=0; _ir_pt_seen_udp=0; _ir_pt_seen_udp6=0
        _ir_pt_seen_raw=0; _ir_pt_seen_raw6=0; _ir_pt_seen_unix=0; _ir_pt_seen_netlink=0
        while IFS="$IR_TAB" read -r _ir_net_snap _ir_net_name _ir_netns _ir_net_src _ir_net_ref _ir_net_se _ir_net_sm _ir_net_ee _ir_net_em _ir_net_status _ir_net_bytes _ir_net_limit _ir_net_err _ir_net_budget
        do
            [ "$_ir_net_snap" = fd_snapshot_id ] && continue
            [ -n "$_ir_net_name" ] || continue
            _ir_pt_net_rows=$((_ir_pt_net_rows + 1))
            case $_ir_net_name in tcp|tcp6|udp|udp6|raw|raw6|unix|netlink) : ;; *)
                printf 'INVALID_PRIORITY_NETWORK_TABLE\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_name" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
            esac
            case $_ir_net_name in
                tcp) _ir_pt_seen_tcp=$((_ir_pt_seen_tcp + 1)) ;;
                tcp6) _ir_pt_seen_tcp6=$((_ir_pt_seen_tcp6 + 1)) ;;
                udp) _ir_pt_seen_udp=$((_ir_pt_seen_udp + 1)) ;;
                udp6) _ir_pt_seen_udp6=$((_ir_pt_seen_udp6 + 1)) ;;
                raw) _ir_pt_seen_raw=$((_ir_pt_seen_raw + 1)) ;;
                raw6) _ir_pt_seen_raw6=$((_ir_pt_seen_raw6 + 1)) ;;
                unix) _ir_pt_seen_unix=$((_ir_pt_seen_unix + 1)) ;;
                netlink) _ir_pt_seen_netlink=$((_ir_pt_seen_netlink + 1)) ;;
            esac
            case $_ir_net_status in NOT_PRESENT|FULL|EMPTY_VALIDATED|BOUNDED_TIME|BOUNDED_BYTES|READ_FAILED|UNSUPPORTED) : ;; *)
                printf 'INVALID_PRIORITY_NETWORK_STATUS\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_status" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1)) ;;
            esac
            case $_ir_net_bytes in *[!0-9]*|'') _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_BYTES\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            case $_ir_net_limit in *[!0-9]*|'') _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_LIMIT\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            case $_ir_net_budget in NOT_CONFIGURED|UNAVAILABLE|ENFORCED) : ;; *) _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_BUDGET_STATE\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv" ;; esac
            case $_ir_net_status in
                FULL)
                    if [ "$_ir_net_ref" = NONE ] || [ "$_ir_net_bytes" = 0 ]; then
                        _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_FULL_SEMANTICS\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    fi ;;
                EMPTY_VALIDATED)
                    if [ "$_ir_net_ref" = NONE ] || [ "$_ir_net_bytes" != 0 ]; then
                        _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_EMPTY_SEMANTICS\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    fi ;;
                NOT_PRESENT)
                    if [ "$_ir_net_ref" != NONE ] || [ "$_ir_net_bytes" != 0 ]; then
                        _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INVALID_PRIORITY_NETWORK_NOT_PRESENT_SEMANTICS\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                    fi ;;
            esac
            if [ "$_ir_net_ref" != NONE ] && [ ! -f "$IR_ROOT/$_ir_net_ref" ]; then
                printf 'MISSING_PRIORITY_NETWORK_ARTIFACT\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            fi
            if [ "$_ir_net_err" != NONE ] && [ ! -f "$IR_ROOT/$_ir_net_err" ]; then
                printf 'MISSING_PRIORITY_NETWORK_STDERR\t%s\t%s\n' "$_ir_pt_net" "$_ir_net_err" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                _ir_pt_bad=$((_ir_pt_bad + 1))
            fi
        done < "$_ir_pt_net"
        if [ "$_ir_pt_net_rows" -ne 8 ] || [ "$_ir_pt_seen_tcp" -ne 1 ] || [ "$_ir_pt_seen_tcp6" -ne 1 ] || [ "$_ir_pt_seen_udp" -ne 1 ] || [ "$_ir_pt_seen_udp6" -ne 1 ] || [ "$_ir_pt_seen_raw" -ne 1 ] || [ "$_ir_pt_seen_raw6" -ne 1 ] || [ "$_ir_pt_seen_unix" -ne 1 ] || [ "$_ir_pt_seen_netlink" -ne 1 ]; then
            _ir_pt_bad=$((_ir_pt_bad + 1)); printf 'INCOMPLETE_PRIORITY_NETWORK_TABLE_SET\t%s\n' "$_ir_pt_net" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$_ir_pt_tx"
    IR_PRIORITY_TX_CONTRACT_BAD=$_ir_pt_bad
    [ "$_ir_pt_bad" -eq 0 ]
}

module_preseal_validation() {
    _ir_missing_process_refs=0
    _ir_missing_main_exe_refs=0
    _ir_missing_sample_refs=0
    _ir_semantic_failures=0
    _ir_stable=0
    _ir_main=0
    _ir_hashed_bindings=0
    _ir_full_samples=0
    _ir_stable_full_samples=0
    _ir_process_eval_missing=0
    _ir_process_eval_duplicate=0
    _ir_process_eval_gap=0
    _ir_requirement_unterminated=0
    _ir_requirement_bad_ref=0
    _ir_requirement_duplicate=0
    _ir_result_duplicate=0
    _ir_result_unknown_requirement=0
    _ir_bad_sample_hash=0
    _ir_bad_sample_size=0
    _ir_required_action_missing=0
    _ir_priority_tx_contract_bad=0
    ir_validate_preseal_action_registry || _ir_required_action_missing=1
    ir_validate_preseal_priority_transaction_contract || _ir_priority_tx_contract_bad=1
    _ir_result_keys="$IR_ROOT/99_diagnostics/preservation_result_keys.tsv"
    : > "$_ir_result_keys"

    while IFS="$IR_TAB" read -r _ir_snapshot _ir_boot _ir_pid _ir_pre _ir_post _ir_state _ir_ref
    do
        [ "$_ir_snapshot" = snapshot_id ] && continue
        [ "$_ir_state" = STABLE ] && _ir_stable=$((_ir_stable + 1))
        if [ ! -d "$IR_ROOT/$_ir_ref" ]; then
            _ir_missing_process_refs=$((_ir_missing_process_refs + 1))
            printf 'MISSING_PROCESS_RAW_REF\t%s\n' "$_ir_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/01_raw/volatile/process_observations.tsv"

    while IFS="$IR_TAB" read -r _ir_psnap _ir_pboot _ir_ppid _ir_ppre _ir_ppost _ir_pstate _ir_pref
    do
        [ "$_ir_psnap" = snapshot_id ] && continue
        [ "$_ir_pstate" = STABLE ] || continue
        _ir_eval_found=0
        _ir_eval_state=NONE
        while IFS="$IR_TAB" read -r _ir_esnap _ir_eprocess _ir_epid _ir_estart _ir_eidentity _ir_estate _ir_ereason _ir_eref
        do
            [ "$_ir_esnap" = snapshot_id ] && continue
            if [ "$_ir_eprocess" = "${_ir_pboot}_${_ir_ppid}_${_ir_ppre}" ] && [ "$_ir_epid" = "$_ir_ppid" ] && [ "$_ir_estart" = "$_ir_ppre" ]; then
                _ir_eval_found=$((_ir_eval_found + 1))
                _ir_eval_state=$_ir_estate
            fi
        done < "$IR_ROOT/01_raw/volatile/main_executable_evaluations.tsv"
        if [ "$_ir_eval_found" -eq 0 ]; then
            _ir_process_eval_missing=$((_ir_process_eval_missing + 1))
            printf 'MISSING_MAIN_EXE_EVALUATION\t%s:%s\n' "$_ir_ppid" "$_ir_ppre" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        elif [ "$_ir_eval_found" -gt 1 ]; then
            _ir_process_eval_duplicate=$((_ir_process_eval_duplicate + 1))
            printf 'DUPLICATE_MAIN_EXE_EVALUATION\t%s:%s\n' "$_ir_ppid" "$_ir_ppre" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        elif [ "$_ir_eval_state" = GAP ]; then
            _ir_process_eval_gap=$((_ir_process_eval_gap + 1))
            printf 'GAP_MAIN_EXE_EVALUATION\t%s:%s\n' "$_ir_ppid" "$_ir_ppre" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/01_raw/volatile/process_observations.tsv"

    while IFS="$IR_TAB" read -r _ir_snapshot _ir_process _ir_pid _ir_kind _ir_dev _ir_inode _ir_size _ir_mtime _ir_mode _ir_deleted _ir_temp _ir_memfd _ir_state _ir_ref _ir_hex
    do
        [ "$_ir_snapshot" = snapshot_id ] && continue
        _ir_main=$((_ir_main + 1))
        if [ ! -f "$IR_ROOT/$_ir_ref" ]; then
            _ir_missing_main_exe_refs=$((_ir_missing_main_exe_refs + 1))
            printf 'MISSING_MAIN_EXE_TARGET_REF\t%s\n' "$_ir_ref" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/01_raw/volatile/main_executable_observations.tsv"

    while IFS="$IR_TAB" read -r _ir_binding _ir_process _ir_kind _ir_hash _ir_complete _ir_identity
    do
        [ "$_ir_binding" = binding_id ] && continue
        if [ "$_ir_complete" = FULL ] && ir_is_sha256 "$_ir_hash"; then
            _ir_hashed_bindings=$((_ir_hashed_bindings + 1))
            if [ ! -f "$IR_ROOT/03_samples/sha256/${_ir_hash}.bin" ]; then
                _ir_missing_sample_refs=$((_ir_missing_sample_refs + 1))
                printf 'MISSING_SAMPLE_REF\t%s\n' "$_ir_hash" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            fi
        fi
    done < "$IR_ROOT/03_samples/content_bindings.tsv"

    while IFS="$IR_TAB" read -r _ir_source _ir_process _ir_kind _ir_locator _ir_hash _ir_bytes _ir_complete _ir_state _ir_binding
    do
        [ "$_ir_source" = source_id ] && continue
        if [ "$_ir_complete" = FULL ]; then
            _ir_full_samples=$((_ir_full_samples + 1))
            [ "$_ir_state" = STABLE ] && _ir_stable_full_samples=$((_ir_stable_full_samples + 1))
            _ir_sample_path="$IR_ROOT/03_samples/sha256/${_ir_hash}.bin"
            if [ -f "$_ir_sample_path" ]; then
                _ir_sample_actual_hash=$(ir_hash_file_bounded "$_ir_sample_path" "$ACTION_TIMEOUT_SEC" 2>/dev/null) || _ir_sample_actual_hash=''
                if [ "$_ir_sample_actual_hash" != "$_ir_hash" ]; then
                    _ir_bad_sample_hash=$((_ir_bad_sample_hash + 1))
                    printf 'SAMPLE_SOURCE_HASH_MISMATCH\t%s\n' "$_ir_source" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                fi
                _ir_sample_actual_bytes=$(ir_file_bytes "$_ir_sample_path" 2>/dev/null) || _ir_sample_actual_bytes=UNKNOWN
                if [ "$_ir_sample_actual_bytes" != "$_ir_bytes" ]; then
                    _ir_bad_sample_size=$((_ir_bad_sample_size + 1))
                    printf 'SAMPLE_SOURCE_SIZE_MISMATCH\t%s\n' "$_ir_source" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
                fi
            fi
        fi
    done < "$IR_ROOT/03_samples/sample_sources.tsv"

    ir_reconcile_preservation_requirements
    _ir_requirement_unterminated=${IR_PRESERVATION_UNTERMINATED_COUNT:-0}
    _ir_reconciled_req="$IR_ROOT/00_case/preservation_results_reconciled.tsv"
    printf 'requirement_id\tterminal_outcome\tselected_attempt\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n' > "$_ir_reconciled_req"
    while IFS="$IR_TAB" read -r _ir_req_id _ir_req_class _ir_req_owner _ir_req_reason _ir_req_priority _ir_req_level _ir_req_locator
    do
        [ "$_ir_req_id" = requirement_id ] && continue
        [ -n "$_ir_req_id" ] || continue
        _ir_req_occurrences=0
        while IFS="$IR_TAB" read -r _ir_req2 _ir_class2 _ir_owner2 _ir_reason2 _ir_priority2 _ir_level2 _ir_locator2
        do
            [ "$_ir_req2" = "$_ir_req_id" ] && _ir_req_occurrences=$((_ir_req_occurrences + 1))
        done < "$IR_ROOT/00_case/preservation_requirements.tsv"
        [ "$_ir_req_occurrences" -eq 1 ] || _ir_requirement_duplicate=$((_ir_requirement_duplicate + 1))
        _ir_best_rank=99
        _ir_best_outcome=INCOMPLETE
        _ir_best_attempt=NONE
        _ir_best_artifact=NONE
        _ir_best_hash=NONE
        _ir_best_bytes=0
        _ir_best_identity=NONE
        _ir_best_gap=NO_TERMINAL_RESULT
        _ir_result_count=0
        while IFS="$IR_TAB" read -r _ir_res_req _ir_res_attempt _ir_res_outcome _ir_res_artifact _ir_res_hash _ir_res_bytes _ir_res_identity _ir_res_gap
        do
            [ "$_ir_res_req" = "$_ir_req_id" ] || continue
            _ir_result_count=$((_ir_result_count + 1))
            case $_ir_res_outcome in
                COMPLETE|EMPTY_VALIDATED) _ir_rank=1 ;;
                BOUNDED_TIME|BOUNDED_BYTES|BOUNDED_COUNT) _ir_rank=2 ;;
                *) _ir_rank=3 ;;
            esac
            if [ "$_ir_rank" -lt "$_ir_best_rank" ]; then
                _ir_best_rank=$_ir_rank
                _ir_best_outcome=$_ir_res_outcome
                _ir_best_attempt=$_ir_res_attempt
                _ir_best_artifact=$_ir_res_artifact
                _ir_best_hash=$_ir_res_hash
                _ir_best_bytes=$_ir_res_bytes
                _ir_best_identity=$_ir_res_identity
                _ir_best_gap=$_ir_res_gap
            fi
        done < "$IR_ROOT/00_case/preservation_results.tsv"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$_ir_req_id" "$_ir_best_outcome" "$_ir_best_attempt" "$_ir_best_artifact" \
            "$_ir_best_hash" "$_ir_best_bytes" "$_ir_best_identity" "$_ir_best_gap" \
            >> "$_ir_reconciled_req"
    done < "$IR_ROOT/00_case/preservation_requirements.tsv"
    while IFS="$IR_TAB" read -r _ir_res_req _ir_res_attempt _ir_res_outcome _ir_res_artifact _ir_res_hash _ir_res_bytes _ir_res_identity _ir_res_gap
    do
        [ "$_ir_res_req" = requirement_id ] && continue
        ir_requirement_exists "$_ir_res_req" || _ir_result_unknown_requirement=$((_ir_result_unknown_requirement + 1))
        # A requirement may legitimately have several attempts (for example,
        # two process transactions observing the same executable).  The
        # uniqueness contract is therefore the pair
        # (requirement_id, attempt_id), not requirement_id alone.
        _ir_result_key_seen=0
        while IFS="$IR_TAB" read -r _ir_seen_req _ir_seen_attempt
        do
            [ "$_ir_seen_req" = "$_ir_res_req" ] || continue
            [ "$_ir_seen_attempt" = "$_ir_res_attempt" ] || continue
            _ir_result_key_seen=1
            break
        done < "$_ir_result_keys"
        if [ "$_ir_result_key_seen" -eq 1 ]; then
            _ir_result_duplicate=$((_ir_result_duplicate + 1))
            printf 'DUPLICATE_PRESERVATION_RESULT\t%s\t%s\n' \
                "$_ir_res_req" "$_ir_res_attempt" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        else
            printf '%s\t%s\n' "$_ir_res_req" "$_ir_res_attempt" >> "$_ir_result_keys"
        fi
    done < "$IR_ROOT/00_case/preservation_results.tsv"
    while IFS="$IR_TAB" read -r _ir_req _ir_attempt _ir_outcome _ir_artifact _ir_hash _ir_bytes _ir_identity _ir_gap
    do
        [ "$_ir_req" = requirement_id ] && continue
        [ "$_ir_outcome" = COMPLETE ] || continue
        [ "$_ir_artifact" != NONE ] || { _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1)); continue; }
        if [ ! -f "$IR_ROOT/$_ir_artifact" ]; then
            _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
            printf 'MISSING_PRESERVATION_ARTIFACT\t%s\t%s\n' "$_ir_req" "$_ir_artifact" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            continue
        fi
        if ir_is_sha256 "$_ir_hash"; then
            _ir_actual_req_hash=$(ir_hash_file_bounded "$IR_ROOT/$_ir_artifact" "$ACTION_TIMEOUT_SEC" 2>/dev/null) || _ir_actual_req_hash=''
            if [ "$_ir_actual_req_hash" != "$_ir_hash" ]; then
                _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
                printf 'PRESERVATION_HASH_MISMATCH\t%s\t%s\n' "$_ir_req" "$_ir_artifact" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
            fi
        else
            _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
        fi
        _ir_actual_req_bytes=$(ir_file_bytes "$IR_ROOT/$_ir_artifact" 2>/dev/null) || _ir_actual_req_bytes=UNKNOWN
        if [ "$_ir_actual_req_bytes" != "$_ir_bytes" ]; then
            _ir_requirement_bad_ref=$((_ir_requirement_bad_ref + 1))
            printf 'PRESERVATION_SIZE_MISMATCH\t%s\t%s\n' "$_ir_req" "$_ir_artifact" >> "$IR_ROOT/99_diagnostics/preseal_failures.tsv"
        fi
    done < "$IR_ROOT/00_case/preservation_results.tsv"

    if [ "$_ir_process_eval_missing" -gt 0 ] || [ "$_ir_process_eval_duplicate" -gt 0 ] || [ "$_ir_process_eval_gap" -gt 0 ]; then
        _ir_semantic_failures=$((_ir_semantic_failures + 1))
        IR_ADVISORY_FAILED=$((IR_ADVISORY_FAILED + 1))
        printf 'stable_process_main_executable_evaluation_failed\n' >&2
    fi
    if [ "$_ir_stable_full_samples" -gt 0 ] && [ "$_ir_hashed_bindings" -eq 0 ]; then
        _ir_semantic_failures=$((_ir_semantic_failures + 1))
        IR_ADVISORY_FAILED=$((IR_ADVISORY_FAILED + 1))
        printf 'full_samples_without_content_binding\n' >&2
    fi
    if [ "${IR_TIER_A_COUNT:-0}" -gt 0 ] && [ "$_ir_full_samples" -eq 0 ] && [ "${IR_SAMPLE_BOUNDED_COUNT:-0}" -eq 0 ]; then
        _ir_semantic_failures=$((_ir_semantic_failures + 1))
        IR_SAMPLE_INCOMPLETE_COUNT=$((IR_SAMPLE_INCOMPLETE_COUNT + IR_TIER_A_COUNT))
        printf 'tier_a_without_full_or_bounded_sample\n' >&2
    fi

    printf 'invariant\tresult\tobserved\n' > "$IR_ROOT/00_case/preseal_invariants.tsv"
    _ir_process_invariant=PASS
    [ $((_ir_process_eval_missing + _ir_process_eval_duplicate + _ir_process_eval_gap)) -eq 0 ] || _ir_process_invariant=FAIL
    _ir_sample_invariant=PASS
    [ "$_ir_stable_full_samples" -eq 0 ] || [ "$_ir_hashed_bindings" -gt 0 ] || _ir_sample_invariant=FAIL
    printf 'stable_process_has_main_executable\t%s\tstable=%s_main=%s\n' \
        "$_ir_process_invariant" "$_ir_stable" "$_ir_main" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'full_sample_has_content_binding\t%s\tfull=%s_bindings=%s\n' \
        "$_ir_sample_invariant" "$_ir_stable_full_samples" "$_ir_hashed_bindings" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'artifact_refs_exist\t%s\tmissing_process=%s_missing_main=%s_missing_sample=%s\n' \
        "$([ $((_ir_missing_process_refs + _ir_missing_main_exe_refs + _ir_missing_sample_refs)) -eq 0 ] && printf PASS || printf FAIL)" \
        "$_ir_missing_process_refs" "$_ir_missing_main_exe_refs" "$_ir_missing_sample_refs" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'stable_process_has_one_evaluation\t%s\tmissing=%s_duplicate=%s_gap=%s\n' \
        "$([ $((_ir_process_eval_missing + _ir_process_eval_duplicate + _ir_process_eval_gap)) -eq 0 ] && printf PASS || printf FAIL)" \
        "$_ir_process_eval_missing" "$_ir_process_eval_duplicate" "$_ir_process_eval_gap" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'preservation_requirements_terminal\t%s\trequired=%s_unterminated=%s_bad_ref=%s_duplicate_req=%s_duplicate_result=%s_unknown_result=%s\n' \
        "$([ $((_ir_requirement_unterminated + _ir_requirement_bad_ref + _ir_requirement_duplicate + _ir_result_duplicate + _ir_result_unknown_requirement)) -eq 0 ] && printf PASS || printf FAIL)" \
        "${IR_PRESERVATION_REQUIRED_COUNT:-0}" "$_ir_requirement_unterminated" "$_ir_requirement_bad_ref" \
        "$_ir_requirement_duplicate" "$_ir_result_duplicate" "$_ir_result_unknown_requirement" \
        >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    printf 'priority_transaction_contract	%s	bad=%s\n' \
        "$([ "${_ir_priority_tx_contract_bad:-0}" -eq 0 ] && printf PASS || printf FAIL)" \
        "${_ir_priority_tx_contract_bad:-0}" >> "$IR_ROOT/00_case/preseal_invariants.tsv"
    ir_record_output 00_case/preseal_invariants.tsv
    ir_record_output 00_case/preservation_results_reconciled.tsv
    _ir_failure_total=$((_ir_missing_process_refs + _ir_missing_main_exe_refs + _ir_missing_sample_refs + _ir_bad_sample_hash + _ir_bad_sample_size + _ir_semantic_failures + _ir_process_eval_missing + _ir_process_eval_duplicate + _ir_process_eval_gap + _ir_requirement_unterminated + _ir_requirement_bad_ref + _ir_requirement_duplicate + _ir_result_duplicate + _ir_result_unknown_requirement + _ir_required_action_missing + _ir_priority_tx_contract_bad))
    if [ "$_ir_failure_total" -gt 0 ]; then
        ir_set_action_status ERROR CROSS_ARTIFACT_INVARIANT_FAILED
        return 1
    fi
    ir_set_action_status SUCCESS CROSS_ARTIFACT_INVARIANTS_VALID
    printf 'stable=%s main=%s full_samples=%s bindings=%s\n' \
        "$_ir_stable" "$_ir_main" "$_ir_full_samples" "$_ir_hashed_bindings"
    return 0
}

ir_write_readme() {
    cat > "$IR_ROOT/README.txt" <<EOF
Linux IR evidence package

release_id: $IR_RELEASE_ID
schema_version: $IR_SCHEMA_VERSION
collection_id: $COLLECTION_ID
case_id: $CASE_ID
asset_label: $ASSET_LABEL
profile: $PROFILE

Trust boundary:
- Files under 01_raw and 03_samples are evidence bytes, not programs to execute.
- Do not execute any binary, script, Python file or ELF found in this package.
- Verify with the trusted workstation analyzer from the matching release bundle.
- evidence_integrity_state.json is the pre-seal host view. The trusted analyzer
  determines final seal_state and transport_state.

Expected commands on the workstation:
  python ir_analyze.py verify <archive.tar.gz> --receipt <archive.receipt.json>
  python ir_analyze.py analyze <archive.tar.gz> --output <new_analysis_directory>
EOF
}

ir_sha256_backend_detect() {
    _ir_sbd_probe=${1:-/proc/self/stat}
    _ir_sbd_seconds=${2:-10}
    _ir_sbd_diag=${3:-${TMPDIR:-/tmp}/ir_sha256_probe.$$}
    [ -r "$_ir_sbd_probe" ] || return 4
    for _ir_sbd_backend in SHA256SUM_DASHDASH SHA256SUM_PLAIN \
        OPENSSL_DASHDASH OPENSSL_PLAIN
    do
        case $_ir_sbd_backend in
            SHA256SUM_*) command -v sha256sum >/dev/null 2>&1 || continue ;;
            OPENSSL_*) command -v openssl >/dev/null 2>&1 || continue ;;
        esac
        _ir_sbd_out="${_ir_sbd_diag}.stdout.raw"
        _ir_sbd_err="${_ir_sbd_diag}.stderr.raw"
        rm -f -- "$_ir_sbd_out" "$_ir_sbd_err" 2>/dev/null || :
        case $_ir_sbd_backend in
            SHA256SUM_DASHDASH)
                if ir_run_bounded_command "$_ir_sbd_seconds" 4096 \
                    "$_ir_sbd_out" "$_ir_sbd_err" sha256sum -- "$_ir_sbd_probe"; then
                    _ir_sbd_rc=0
                else
                    _ir_sbd_rc=$?
                fi ;;
            SHA256SUM_PLAIN)
                if ir_run_bounded_command "$_ir_sbd_seconds" 4096 \
                    "$_ir_sbd_out" "$_ir_sbd_err" sha256sum "$_ir_sbd_probe"; then
                    _ir_sbd_rc=0
                else
                    _ir_sbd_rc=$?
                fi ;;
            OPENSSL_DASHDASH)
                if ir_run_bounded_command "$_ir_sbd_seconds" 4096 \
                    "$_ir_sbd_out" "$_ir_sbd_err" \
                    openssl dgst -sha256 -r -- "$_ir_sbd_probe"; then
                    _ir_sbd_rc=0
                else
                    _ir_sbd_rc=$?
                fi ;;
            OPENSSL_PLAIN)
                if ir_run_bounded_command "$_ir_sbd_seconds" 4096 \
                    "$_ir_sbd_out" "$_ir_sbd_err" \
                    openssl dgst -sha256 -r "$_ir_sbd_probe"; then
                    _ir_sbd_rc=0
                else
                    _ir_sbd_rc=$?
                fi ;;
        esac
        _ir_sbd_hash=''
        [ "$_ir_sbd_rc" -ne 0 ] || \
            IFS=' ' read -r _ir_sbd_hash _ir_sbd_rest < "$_ir_sbd_out" || _ir_sbd_hash=''
        # GNU sha256sum and OpenSSL may prefix the digest with a backslash
        # when the input path needs filename escaping.  The prefix describes
        # the rendered filename, not the digest bytes.
        _ir_sbd_hash=${_ir_sbd_hash#\\}
        if [ "$_ir_sbd_rc" -eq 0 ] && ir_is_sha256 "$_ir_sbd_hash"; then
            rm -f -- "$_ir_sbd_out" "$_ir_sbd_err" 2>/dev/null || :
            printf '%s\n' "$_ir_sbd_backend"
            return 0
        fi
    done
    return 127
}

ir_write_manifest_helper() {
    _ir_wmh_path=$1
    cat > "$_ir_wmh_path" <<'EOF'
#!/bin/sh
set -f
LC_ALL=C
export LC_ALL
mh_backend=$1
mh_scratch=$2
shift 2
mh_nl='
'
for mh_path
do
    mh_record="$mh_scratch/hash.$$"
    rm -f -- "$mh_record" 2>/dev/null || :
    (
        ulimit -f 8 2>/dev/null || exit 126
        case $mh_backend in
            SHA256SUM_DASHDASH) exec sha256sum -- "$mh_path" ;;
            SHA256SUM_PLAIN) exec sha256sum "$mh_path" ;;
            OPENSSL_DASHDASH) exec openssl dgst -sha256 -r -- "$mh_path" ;;
            OPENSSL_PLAIN) exec openssl dgst -sha256 -r "$mh_path" ;;
            *) exit 127 ;;
        esac
    ) > "$mh_record" 2>/dev/null || exit $?
    mh_hash=''
    IFS=' ' read -r mh_hash mh_rest < "$mh_record" || mh_hash=''
    rm -f -- "$mh_record" 2>/dev/null || :
    # Hash utilities use a leading backslash to signal an escaped filename.
    # We generate the GNU-compatible filename field ourselves below, so only
    # the 64 hexadecimal digest is retained here.
    mh_hash=${mh_hash#\\}
    case $mh_hash in ''|*[!0-9a-fA-F]*) exit 65 ;; esac
    [ "${#mh_hash}" -eq 64 ] || exit 65
    mh_remaining=$mh_path
    mh_name=''
    mh_escape=0
    while [ -n "$mh_remaining" ]
    do
        mh_char=${mh_remaining%"${mh_remaining#?}"}
        mh_remaining=${mh_remaining#?}
        case $mh_char in
            \\) mh_name="${mh_name}\\\\"; mh_escape=1 ;;
            "$mh_nl") mh_name="${mh_name}\\n"; mh_escape=1 ;;
            *) mh_name="${mh_name}${mh_char}" ;;
        esac
    done
    if [ "$mh_escape" -eq 1 ]; then
        printf '\\%s  %s\n' "$mh_hash" "$mh_name"
    else
        printf '%s  %s\n' "$mh_hash" "$mh_name"
    fi
done
EOF
    chmod 700 "$_ir_wmh_path" 2>/dev/null || return 1
}

ir_publish_file_bounded() {
    _ir_pfb_stage=$1
    _ir_pfb_destination=$2
    _ir_pfb_seconds=$3
    _ir_pfb_diag=$4
    [ -e "$_ir_pfb_stage" ] || return 4
    [ ! -e "$_ir_pfb_destination" ] || return 17
    if ir_run_bounded_command "$_ir_pfb_seconds" 65536 \
        "${_ir_pfb_diag}.stdout.raw" "${_ir_pfb_diag}.stderr.raw" \
        mv -- "$_ir_pfb_stage" "$_ir_pfb_destination"; then
        _ir_pfb_rc=0
    else
        _ir_pfb_rc=$?
    fi
    if [ "$_ir_pfb_rc" -eq 0 ] && [ -e "$_ir_pfb_destination" ] && \
       [ ! -e "$_ir_pfb_stage" ]; then
        rm -f -- "${_ir_pfb_diag}.stdout.raw" "${_ir_pfb_diag}.stderr.raw" 2>/dev/null || :
        return 0
    fi
    [ "$_ir_pfb_rc" -ne 0 ] && return "$_ir_pfb_rc"
    return 1
}

ir_generate_manifest() {
    _ir_manifest_tmp="$IR_ROOT/SHA256SUMS.tmp.$$"
    _ir_manifest_diag="$IR_OUTPUT_PARENT/.${IR_ROOT##*/}.manifest.$$"
    _ir_manifest_helper="${_ir_manifest_diag}.helper.sh"
    _ir_manifest_scratch="${_ir_manifest_diag}.scratch"
    _ir_manifest_seconds=${MANIFEST_TIMEOUT_SEC:-300}
    _ir_manifest_limit=${MAX_MANIFEST_BYTES:-268435456}
    ir_is_uint "$_ir_manifest_seconds" || return 2
    ir_is_uint "$_ir_manifest_limit" || return 2
    [ "$_ir_manifest_seconds" -gt 0 ] && [ "$_ir_manifest_limit" -gt 0 ] || return 2
    command -v find >/dev/null 2>&1 || return 127
    mkdir -p -- "$_ir_manifest_scratch" || return 1
    rm -f -- "$_ir_manifest_tmp" "$IR_ROOT/SHA256SUMS" 2>/dev/null || :
    _ir_manifest_probe="$IR_ROOT/00_case/evidence_integrity_state.json"
    [ -r "$_ir_manifest_probe" ] || _ir_manifest_probe=/proc/self/stat
    _ir_manifest_backend=$(ir_sha256_backend_detect "$_ir_manifest_probe" 10 \
        "${_ir_manifest_diag}.hash_probe" 2>/dev/null) || _ir_manifest_backend=UNAVAILABLE
    if [ "$_ir_manifest_backend" = UNAVAILABLE ] || \
       ! ir_write_manifest_helper "$_ir_manifest_helper"; then
        rm -f -- "$_ir_manifest_helper" 2>/dev/null || :
        rmdir -- "$_ir_manifest_scratch" 2>/dev/null || :
        return 127
    fi
    if (
        cd -- "$IR_ROOT" || exit 1
        if find . -prune -exec sh -c 'exit 0' sh '{}' + >/dev/null 2>&1; then
            ir_run_bounded_command "$_ir_manifest_seconds" "$_ir_manifest_limit" \
                "$_ir_manifest_tmp" "${_ir_manifest_diag}.stderr.raw" \
                find . -type f ! -name SHA256SUMS ! -name 'SHA256SUMS.tmp.*' \
                    -exec "$_ir_manifest_helper" "$_ir_manifest_backend" \
                    "$_ir_manifest_scratch" '{}' +
        else
            ir_run_bounded_command "$_ir_manifest_seconds" "$_ir_manifest_limit" \
                "$_ir_manifest_tmp" "${_ir_manifest_diag}.stderr.raw" \
                find . -type f ! -name SHA256SUMS ! -name 'SHA256SUMS.tmp.*' \
                    -exec "$_ir_manifest_helper" "$_ir_manifest_backend" \
                    "$_ir_manifest_scratch" '{}' \;
        fi
    ); then
        _ir_manifest_rc=0
    else
        _ir_manifest_rc=$?
    fi
    rm -f -- "$_ir_manifest_helper" "$_ir_manifest_scratch"/hash.* 2>/dev/null || :
    rmdir -- "$_ir_manifest_scratch" 2>/dev/null || :
    _ir_manifest_bytes=$(ir_file_bytes "$_ir_manifest_tmp" 2>/dev/null) || _ir_manifest_bytes=0
    if [ "$_ir_manifest_rc" -ne 0 ] || [ "$_ir_manifest_bytes" -le 0 ] || \
       [ "$_ir_manifest_bytes" -gt "$_ir_manifest_limit" ]; then
        rm -f -- "$_ir_manifest_tmp" 2>/dev/null || :
        printf 'manifest diagnostics: %s\n' "${_ir_manifest_diag}.stderr.raw" >&2
        [ "$_ir_manifest_rc" -ne 0 ] && return "$_ir_manifest_rc"
        return 1
    fi
    if ! ir_publish_file_bounded "$_ir_manifest_tmp" "$IR_ROOT/SHA256SUMS" 30 \
        "${_ir_manifest_diag}.publish"; then
        printf 'manifest publish diagnostics: %s.publish.stderr.raw\n' \
            "$_ir_manifest_diag" >&2
        return 1
    fi
    rm -f -- "${_ir_manifest_diag}.stderr.raw" \
        "${_ir_manifest_diag}.hash_probe.stdout.raw" \
        "${_ir_manifest_diag}.hash_probe.stderr.raw" 2>/dev/null || :
    IR_PACKAGE_MUTABLE=0
    return 0
}

ir_capability_state() {
    _ir_cs_wanted=$1
    _ir_cs_file="$IR_ROOT/00_case/capability_matrix.tsv"
    [ -r "$_ir_cs_file" ] || return 1
    while IFS="$IR_TAB" read -r _ir_cs_name _ir_cs_state _ir_cs_source
    do
        [ "$_ir_cs_name" = "$_ir_cs_wanted" ] || continue
        printf '%s\n' "$_ir_cs_state"
        return 0
    done < "$_ir_cs_file"
    return 1
}

ir_archive_direct_create() {
    _ir_adc_parent=$1
    _ir_adc_base=$2
    _ir_adc_output=$3
    _ir_adc_stderr=$4
    _ir_adc_seconds=${5:-${FINALIZE_TIMEOUT_SEC:-300}}
    _ir_adc_limit=${6:-${MAX_ARCHIVE_BYTES:-2147483648}}
    _ir_adc_tmp="${_ir_adc_output}.tmp.$$"
    ir_is_uint "$_ir_adc_seconds" || return 2
    ir_is_uint "$_ir_adc_limit" || return 2
    [ "$_ir_adc_seconds" -gt 0 ] && [ "$_ir_adc_limit" -gt 0 ] || return 2
    [ ! -e "$_ir_adc_output" ] || return 17
    rm -f -- "$_ir_adc_tmp" 2>/dev/null || :
    if ir_run_bounded_command "$_ir_adc_seconds" $((_ir_adc_limit + 1)) \
        "$_ir_adc_tmp" "$_ir_adc_stderr" sh -c '
            cd -- "$1" || exit 1
            exec tar -czf - "$2"
        ' sh "$_ir_adc_parent" "$_ir_adc_base"; then
        _ir_adc_rc=0
    else
        _ir_adc_rc=$?
    fi
    _ir_adc_bytes=$(ir_file_bytes "$_ir_adc_tmp" 2>/dev/null) || _ir_adc_bytes=0
    if [ "$_ir_adc_rc" -ne 0 ] || [ "$_ir_adc_bytes" -le 0 ] || \
       [ "$_ir_adc_bytes" -gt "$_ir_adc_limit" ]; then
        rm -f -- "$_ir_adc_tmp" 2>/dev/null || :
        [ "$_ir_adc_rc" -ne 0 ] && return "$_ir_adc_rc"
        return 125
    fi
    if ir_validate_gzip_archive "$_ir_adc_tmp" "$_ir_adc_seconds" \
        "${_ir_adc_stderr}.validate"; then
        _ir_adc_rc=0
    else
        _ir_adc_rc=$?
        rm -f -- "$_ir_adc_tmp" 2>/dev/null || :
        return "$_ir_adc_rc"
    fi
    if ir_publish_file_bounded "$_ir_adc_tmp" "$_ir_adc_output" 30 \
        "${_ir_adc_stderr}.publish"; then
        return 0
    fi
    return 1
}

ir_archive_pipeline_create() {
    _ir_apc_parent=$1
    _ir_apc_base=$2
    _ir_apc_output=$3
    _ir_apc_diag_prefix=$4
    _ir_apc_seconds=${5:-${FINALIZE_TIMEOUT_SEC:-300}}
    _ir_apc_limit=${6:-${MAX_ARCHIVE_BYTES:-2147483648}}
    _ir_apc_tmp="${_ir_apc_output}.tmp.$$"
    _ir_apc_tar_status="${_ir_apc_diag_prefix}.tar_status.raw"
    _ir_apc_tar_stderr="${_ir_apc_diag_prefix}.tar.stderr.raw"
    _ir_apc_gzip_stderr="${_ir_apc_diag_prefix}.gzip.stderr.raw"
    _ir_apc_combined_stderr="${_ir_apc_diag_prefix}.combined.stderr.raw"
    ir_is_uint "$_ir_apc_seconds" || return 2
    ir_is_uint "$_ir_apc_limit" || return 2
    [ "$_ir_apc_seconds" -gt 0 ] && [ "$_ir_apc_limit" -gt 0 ] || return 2
    [ ! -e "$_ir_apc_output" ] || return 17
    rm -f -- "$_ir_apc_tmp" "$_ir_apc_tar_status" \
        "$_ir_apc_tar_stderr" "$_ir_apc_gzip_stderr" \
        "$_ir_apc_combined_stderr" 2>/dev/null || :
    if ir_run_bounded_command "$_ir_apc_seconds" $((_ir_apc_limit + 1)) \
        "$_ir_apc_tmp" "$_ir_apc_combined_stderr" sh -c '
            parent=$1
            base=$2
            status_file=$3
            cd -- "$parent" || exit 125
            {
                tar -cf - "$base"
                printf "%s\n" "$?" > "$status_file"
            } | gzip -c
            gzip_rc=$?
            tar_rc=125
            if [ -r "$status_file" ]; then
                IFS= read -r tar_rc < "$status_file" || tar_rc=125
            fi
            case $tar_rc in ""|*[!0-9]*) tar_rc=125 ;; esac
            [ "$tar_rc" -eq 0 ] || exit "$tar_rc"
            exit "$gzip_rc"
        ' sh "$_ir_apc_parent" "$_ir_apc_base" "$_ir_apc_tar_status"; then
        _ir_apc_pipeline_rc=0
    else
        _ir_apc_pipeline_rc=$?
    fi
    _ir_apc_tar_rc=125
    if [ -r "$_ir_apc_tar_status" ]; then
        IFS= read -r _ir_apc_tar_rc < "$_ir_apc_tar_status" || _ir_apc_tar_rc=125
    fi
    case $_ir_apc_tar_rc in ''|*[!0-9]*) _ir_apc_tar_rc=125 ;; esac
    _ir_apc_bytes=$(ir_file_bytes "$_ir_apc_tmp" 2>/dev/null) || _ir_apc_bytes=0
    if [ "$_ir_apc_pipeline_rc" -ne 0 ] || [ "$_ir_apc_tar_rc" -ne 0 ] || \
       [ "$_ir_apc_bytes" -le 0 ] || [ "$_ir_apc_bytes" -gt "$_ir_apc_limit" ]; then
        rm -f -- "$_ir_apc_tmp" 2>/dev/null || :
        [ "$_ir_apc_tar_rc" -ne 0 ] && return "$_ir_apc_tar_rc"
        [ "$_ir_apc_pipeline_rc" -ne 0 ] && return "$_ir_apc_pipeline_rc"
        return 125
    fi
    if ir_validate_gzip_archive "$_ir_apc_tmp" "$_ir_apc_seconds" \
        "${_ir_apc_diag_prefix}.validate"; then
        _ir_apc_pipeline_rc=0
    else
        _ir_apc_pipeline_rc=$?
        rm -f -- "$_ir_apc_tmp" 2>/dev/null || :
        return "$_ir_apc_pipeline_rc"
    fi
    if ir_publish_file_bounded "$_ir_apc_tmp" "$_ir_apc_output" 30 \
        "${_ir_apc_diag_prefix}.publish"; then
        rm -f -- "$_ir_apc_tar_status" "$_ir_apc_tar_stderr" \
            "$_ir_apc_gzip_stderr" "$_ir_apc_combined_stderr" 2>/dev/null || :
        return 0
    fi
    return 1
}

ir_validate_gzip_archive() {
    _ir_vga_archive=$1
    _ir_vga_seconds=$2
    _ir_vga_diag=$3
    command -v gzip >/dev/null 2>&1 || return 127
    ir_run_bounded_command "$_ir_vga_seconds" 1048576 \
        "${_ir_vga_diag}.stdout.raw" "${_ir_vga_diag}.stderr.raw" \
        gzip -t "$_ir_vga_archive"
    _ir_vga_rc=$?
    if [ "$_ir_vga_rc" -eq 0 ]; then
        rm -f -- "${_ir_vga_diag}.stdout.raw" "${_ir_vga_diag}.stderr.raw" 2>/dev/null || :
    fi
    return "$_ir_vga_rc"
}

ir_archive_effective_limit() {
    _ir_ael_parent=$1
    _ir_ael_base=$2
    _ir_ael_diag=$3
    _ir_ael_cap=${MAX_ARCHIVE_BYTES:-2147483648}
    ir_is_uint "$_ir_ael_cap" || return 2
    [ "$_ir_ael_cap" -gt 0 ] || return 2
    _ir_ael_limit=$_ir_ael_cap
    if command -v du >/dev/null 2>&1 && \
       ir_run_bounded_command 30 4096 "${_ir_ael_diag}.du.stdout.raw" \
           "${_ir_ael_diag}.du.stderr.raw" du -sk "$_ir_ael_parent/$_ir_ael_base"; then
        _ir_ael_last=''
        while IFS= read -r _ir_ael_line
        do
            [ -n "$_ir_ael_line" ] && _ir_ael_last=$_ir_ael_line
        done < "${_ir_ael_diag}.du.stdout.raw"
        set -- $_ir_ael_last
        _ir_ael_kb=${1:-0}
        if ir_is_uint "$_ir_ael_kb"; then
            # Collector-created package files are non-sparse.  Twice allocated
            # bytes plus 16 MiB safely covers tar headers and gzip expansion,
            # while the profile cap remains the absolute ceiling.
            _ir_ael_dynamic=$((_ir_ael_kb * 2048 + 16777216))
            [ "$_ir_ael_dynamic" -lt "$_ir_ael_limit" ] && _ir_ael_limit=$_ir_ael_dynamic
        fi
    fi
    rm -f -- "${_ir_ael_diag}.du.stdout.raw" "${_ir_ael_diag}.du.stderr.raw" 2>/dev/null || :
    command -v df >/dev/null 2>&1 || return 127
    if ir_run_bounded_command 30 4096 "${_ir_ael_diag}.df.stdout.raw" \
        "${_ir_ael_diag}.df.stderr.raw" df -Pk "$_ir_ael_parent"; then
        _ir_ael_df_rc=0
    else
        _ir_ael_df_rc=$?
        return "$_ir_ael_df_rc"
    fi
    _ir_ael_last=''
    while IFS= read -r _ir_ael_line
    do
        [ -n "$_ir_ael_line" ] && _ir_ael_last=$_ir_ael_line
    done < "${_ir_ael_diag}.df.stdout.raw"
    set -- $_ir_ael_last
    _ir_ael_available_kb=${4:-UNKNOWN}
    ir_is_uint "$_ir_ael_available_kb" || return 65
    _ir_ael_available=$((_ir_ael_available_kb * 1024))
    _ir_ael_required=$((_ir_ael_limit + 1048576))
    if [ "$_ir_ael_available" -lt "$_ir_ael_required" ]; then
        printf 'available_bytes=%s required_bytes=%s archive_limit=%s\n' \
            "$_ir_ael_available" "$_ir_ael_required" "$_ir_ael_limit" \
            > "${_ir_ael_diag}.space_failure.raw"
        return 28
    fi
    rm -f -- "${_ir_ael_diag}.df.stdout.raw" "${_ir_ael_diag}.df.stderr.raw" 2>/dev/null || :
    printf '%s\n' "$_ir_ael_limit"
}

ir_probe_archive_backend() {
    command -v tar >/dev/null 2>&1 || { printf 'UNAVAILABLE\n'; return 127; }
    command -v gzip >/dev/null 2>&1 || { printf 'UNAVAILABLE\n'; return 127; }
    _ir_pab_parent=${IR_CURRENT_ACTION_DIR:-${TMPDIR:-/tmp}}
    _ir_pab_root="$_ir_pab_parent/archive_backend_probe.$$"
    _ir_pab_input="$_ir_pab_root/input"
    rm -rf -- "$_ir_pab_root" 2>/dev/null || :
    mkdir -p -- "$_ir_pab_input" || { printf 'UNAVAILABLE\n'; return 1; }
    printf 'probe\n' > "$_ir_pab_input/payload.raw" || { printf 'UNAVAILABLE\n'; return 1; }
    if ir_archive_direct_create "$_ir_pab_root" input "$_ir_pab_root/direct.tar.gz" \
        "$_ir_pab_root/direct.stderr.raw" 30 16777216; then
        printf 'DIRECT_TAR_GZIP\n'
        rm -rf -- "$_ir_pab_root" 2>/dev/null || :
        return 0
    fi
    if ir_archive_pipeline_create "$_ir_pab_root" input "$_ir_pab_root/pipeline.tar.gz" \
        "$_ir_pab_root/pipeline" 30 16777216; then
        printf 'PIPELINE_TAR_GZIP\n'
        rm -rf -- "$_ir_pab_root" 2>/dev/null || :
        return 0
    fi
    printf 'UNAVAILABLE\n'
    rm -rf -- "$_ir_pab_root" 2>/dev/null || :
    return 127
}

ir_create_archive_and_receipt() {
    _ir_base=${IR_ROOT##*/}
    _ir_archive="$IR_OUTPUT_PARENT/${_ir_base}.tar.gz"
    _ir_receipt="${_ir_archive}.receipt.json"
    _ir_hash_file="${_ir_archive}.sha256"
    _ir_finalize_seconds=${FINALIZE_TIMEOUT_SEC:-300}
    _ir_finalize_hash_seconds=${MANIFEST_TIMEOUT_SEC:-300}
    ir_is_uint "$_ir_finalize_seconds" || return 2
    ir_is_uint "$_ir_finalize_hash_seconds" || return 2
    [ ! -e "$_ir_archive" ] || { printf 'archive already exists: %s\n' "$_ir_archive" >&2; return 17; }
    [ ! -e "$_ir_receipt" ] || { printf 'receipt already exists: %s\n' "$_ir_receipt" >&2; return 17; }
    [ ! -e "$_ir_hash_file" ] || { printf 'hash sidecar already exists: %s\n' "$_ir_hash_file" >&2; return 17; }
    _ir_archive_backend=$(ir_capability_state archive_gzip 2>/dev/null) || _ir_archive_backend=''
    if [ -z "$_ir_archive_backend" ]; then
        _ir_archive_backend=$(ir_probe_archive_backend 2>/dev/null) || _ir_archive_backend=UNAVAILABLE
    fi
    # The package is already sealed at this point. Archive diagnostics must
    # stay outside IR_ROOT or they would create unmanifested evidence members.
    _ir_archive_diag="$IR_OUTPUT_PARENT/.${_ir_base}.archive.$$"
    if _ir_archive_limit=$(ir_archive_effective_limit "$IR_OUTPUT_PARENT" "$_ir_base" \
        "$_ir_archive_diag"); then
        :
    else
        _ir_archive_limit_rc=$?
        printf 'archive space/bound diagnostics prefix: %s\n' "$_ir_archive_diag" >&2
        return "$_ir_archive_limit_rc"
    fi
    case $_ir_archive_backend in
        DIRECT_TAR_GZIP)
            if ! ir_archive_direct_create "$IR_OUTPUT_PARENT" "$_ir_base" "$_ir_archive" \
                "${_ir_archive_diag}.tar.stderr.raw" "$_ir_finalize_seconds" \
                "$_ir_archive_limit"; then
                printf 'archive diagnostics: %s\n' "${_ir_archive_diag}.tar.stderr.raw" >&2
                return 1
            fi
            ;;
        PIPELINE_TAR_GZIP)
            if ! ir_archive_pipeline_create "$IR_OUTPUT_PARENT" "$_ir_base" "$_ir_archive" \
                "$_ir_archive_diag" "$_ir_finalize_seconds" "$_ir_archive_limit"; then
                printf 'archive diagnostics prefix: %s\n' "$_ir_archive_diag" >&2
                return 1
            fi
            ;;
        *)
            printf 'tar/gzip archive backend unavailable; directory evidence remains at %s\n' "$IR_ROOT" >&2
            return 127
            ;;
    esac
    rm -f -- "${_ir_archive_diag}.tar_status.raw" \
        "${_ir_archive_diag}.tar.stderr.raw" \
        "${_ir_archive_diag}.gzip.stderr.raw" \
        "${_ir_archive_diag}.combined.stderr.raw" \
        "${_ir_archive_diag}.space_failure.raw" 2>/dev/null || :
    _ir_archive_bytes=$(ir_file_bytes "$_ir_archive" 2>/dev/null) || _ir_archive_bytes=0
    if ! ir_is_uint "$_ir_archive_bytes" || [ "$_ir_archive_bytes" -le 0 ] || \
       [ "$_ir_archive_bytes" -gt "$_ir_archive_limit" ]; then
        printf 'published archive violates byte boundary: bytes=%s limit=%s\n' \
            "$_ir_archive_bytes" "$_ir_archive_limit" >&2
        return 125
    fi
    _ir_hash_diag="$IR_OUTPUT_PARENT/.${_ir_base}.final_hash.$$"
    IR_HASH_DIAGNOSTIC_DIR=$IR_OUTPUT_PARENT
    if _ir_archive_hash=$(ir_hash_file_bounded "$_ir_archive" "$_ir_finalize_hash_seconds" \
        2>/dev/null); then
        :
    else
        unset IR_HASH_DIAGNOSTIC_DIR
        printf 'archive hash failed; directory evidence remains at %s\n' "$IR_ROOT" >&2
        return 1
    fi
    if _ir_state_hash=$(ir_hash_file_bounded \
        "$IR_ROOT/00_case/evidence_integrity_state.json" 30 2>/dev/null); then
        :
    else
        _ir_state_hash=UNAVAILABLE
    fi
    unset IR_HASH_DIAGNOSTIC_DIR
    _ir_receipt_reference=null
    ir_is_uint "${REFERENCE_EPOCH:-}" && _ir_receipt_reference=$REFERENCE_EPOCH
    _ir_receipt_clock_trust=UNSPECIFIED
    if [ -r "$IR_ROOT/00_case/clock.tsv" ]; then
        while IFS="$IR_TAB" read -r _ir_rc_id _ir_rc_realtime _ir_rc_mono _ir_rc_tz \
            _ir_rc_ref _ir_rc_offset _ir_rc_trust
        do
            [ "$_ir_rc_id" = clock_id ] && continue
            [ -n "$_ir_rc_trust" ] && _ir_receipt_clock_trust=$_ir_rc_trust
        done < "$IR_ROOT/00_case/clock.tsv"
    fi
    _ir_hash_stage="${_ir_hash_file}.tmp.$$"
    _ir_receipt_stage="${_ir_receipt}.tmp.$$"
    rm -f -- "$_ir_hash_stage" "$_ir_receipt_stage" 2>/dev/null || :
    printf '%s  %s\n' "$_ir_archive_hash" "${_ir_archive##*/}" > "$_ir_hash_stage" || return 1
    cat > "$_ir_receipt_stage" <<EOF
{
  "release_id": "$IR_RELEASE_ID",
  "schema_version": "$IR_SCHEMA_VERSION",
  "collection_id": "$COLLECTION_ID",
  "archive_name": "${_ir_archive##*/}",
  "archive_sha256": "$_ir_archive_hash",
  "archive_bytes": $_ir_archive_bytes,
  "reference_epoch": $_ir_receipt_reference,
  "host_clock_trust": "$_ir_receipt_clock_trust",
  "preseal_state_sha256": "$_ir_state_hash",
  "collector_exit_code": $IR_FINAL_EXIT_CODE,
  "preseal_disposition": "$DISPOSITION",
  "acquisition_state": "$ACQUISITION_STATE",
  "sample_state": "$SAMPLE_STATE",
  "seal_state": "PENDING_TRUSTED_ANALYZER",
  "generated_epoch": $(ir_now_epoch)
}
EOF
    if ! ir_publish_file_bounded "$_ir_hash_stage" "$_ir_hash_file" 30 \
        "${_ir_archive_diag}.hash_publish"; then
        printf 'archive hash sidecar publish failed: %s\n' "$_ir_hash_stage" >&2
        return 1
    fi
    if ! ir_publish_file_bounded "$_ir_receipt_stage" "$_ir_receipt" 30 \
        "${_ir_archive_diag}.receipt_publish"; then
        printf 'archive receipt publish failed: %s\n' "$_ir_receipt_stage" >&2
        return 1
    fi
    IR_ARCHIVE_PATH=$_ir_archive
    IR_RECEIPT_PATH=$_ir_receipt
    IR_ARCHIVE_HASH_PATH=$_ir_hash_file
    return 0
}

# END collector/modules/finalize.sh

# BEGIN collector/main.sh
ir_usage() {
    cat <<'EOF'
Usage:
  sudo sh collect_linux_ir_universal_VERSION.sh [options] OUTPUT_DIRECTORY

Required:
  --asset-label ID              Asset label; safe characters only
  --case-id ID                  Case identifier; safe characters only

Profiles (resource envelopes, not feature switches):
  --profile quick|standard|extended       Default: standard

Time and scope:
  --lookback-days N             Default: 30
  --deep-lookback-days N        Default: 180
  --alert-time TEXT             Operator context only; saved as raw bytes
  --reference-epoch N           Trusted controller UNIX time at launch
  --global-timeout N            Seconds
  --action-timeout N            Seconds per bounded action
  --per-root-timeout N          Seconds per filesystem/home root

Evidence budgets:
  --raw-budget-mb N
  --sample-budget-mb N
  --sensitive metadata|forensic|full      Default: forensic

IOC context (optional; structural discovery still runs without IOC):
  --ioc VALUE                   May be repeated
  --ioc-file FILE               Text file, one IOC per line

Trust/degraded operation:
  --toolbox PATH --toolbox-sha256 HASH    Verify/record only; never auto-executed
  --probe PATH --probe-sha256 HASH        Verify/record only; never auto-executed
  --no-host-advisory            Deprecated compatibility flag; acquisition remains unchanged
  --no-archive                  Leave an unarchived directory with an internal manifest
  -h, --help
EOF
}

ir_defaults() {
    PROFILE=standard
    ASSET_LABEL=''
    CASE_ID=''
    LOOKBACK_DAYS=30
    DEEP_LOOKBACK_DAYS=180
    SENSITIVE=forensic
    ALERT_TIME=''
    REFERENCE_EPOCH=''
    IOC_FILE=''
    IOC_VALUES_FILE=''
    NO_HOST_ADVISORY=0
    NO_ARCHIVE=0
    TOOLBOX=''
    TOOLBOX_SHA256=''
    PROBE=''
    PROBE_SHA256=''
    OVERRIDE_GLOBAL_TIMEOUT_SEC=''
    OVERRIDE_ACTION_TIMEOUT_SEC=''
    OVERRIDE_ROOT_TIMEOUT_SEC=''
    OVERRIDE_RAW_BUDGET_BYTES=''
    OVERRIDE_SAMPLE_BUDGET_BYTES=''
}

ir_pin_collector_self_image() {
    _ir_pci_source=${IR_SELF_PATH:-}
    _ir_pci_dest="$IR_ROOT/99_diagnostics/collector_self_pinned.sh"
    _ir_pci_tmp="${_ir_pci_dest}.tmp.$$"
    _ir_pci_pre=$(ir_stat_identity "$_ir_pci_source" 2>/dev/null) || _ir_pci_pre=''
    if [ -z "$_ir_pci_pre" ] || [ ! -r "$_ir_pci_source" ] || \
       ! ir_identity_decode "$_ir_pci_pre"; then
        IR_CAN_REEXEC_ACTION_WORKER=0
        printf 'state\tDEGRADED\nreason\tSELF_SOURCE_OR_IDENTITY_UNAVAILABLE\n' \
            > "$IR_ROOT/99_diagnostics/self_image.tsv"
        return 0
    fi
    _ir_pci_declared_bytes=$IR_IDENTITY_SIZE
    _ir_pci_source_hash=$IR_IDENTITY_FINGERPRINT
    if ir_is_uint "$_ir_pci_declared_bytes"; then
        _ir_pci_copy_limit=$((_ir_pci_declared_bytes + 1))
    else
        _ir_pci_copy_limit=67108864
    fi
    _ir_pci_stderr="$IR_ROOT/99_diagnostics/self_image.stderr.raw"
    if ! ir_copy_file_bounded "$_ir_pci_source" "$_ir_pci_tmp" 10 \
        "$_ir_pci_copy_limit" "$_ir_pci_stderr"; then
        rm -f -- "$_ir_pci_tmp" 2>/dev/null || :
        IR_CAN_REEXEC_ACTION_WORKER=0
        printf 'state\tDEGRADED\nreason\tSELF_IMAGE_COPY_FAILED\n' \
            > "$IR_ROOT/99_diagnostics/self_image.tsv"
        return 0
    fi
    rm -f -- "$_ir_pci_stderr" 2>/dev/null || :
    _ir_pci_post=$(ir_stat_identity "$_ir_pci_source" 2>/dev/null) || _ir_pci_post=''
    _ir_pci_src_bytes=$(ir_file_bytes "$_ir_pci_source" 2>/dev/null) || _ir_pci_src_bytes=0
    _ir_pci_dst_bytes=$(ir_file_bytes "$_ir_pci_tmp" 2>/dev/null) || _ir_pci_dst_bytes=0
    _ir_pci_dst_hash=$(ir_hash_file "$_ir_pci_tmp" 2>/dev/null) || _ir_pci_dst_hash=''
    if [ "$_ir_pci_pre" != "$_ir_pci_post" ] || [ "$_ir_pci_src_bytes" != "$_ir_pci_dst_bytes" ] || \
       ! ir_is_sha256 "$_ir_pci_source_hash" || [ "$_ir_pci_source_hash" != "$_ir_pci_dst_hash" ] || \
       ! mv -- "$_ir_pci_tmp" "$_ir_pci_dest"; then
        rm -f -- "$_ir_pci_tmp" "$_ir_pci_dest" 2>/dev/null || :
        IR_CAN_REEXEC_ACTION_WORKER=0
        printf 'state\tDEGRADED\nreason\tSELF_SOURCE_CHANGED_OR_PIN_COMMIT_FAILED\n' \
            > "$IR_ROOT/99_diagnostics/self_image.tsv"
        return 0
    fi
    IR_SELF_PATH=$_ir_pci_dest
    IR_CAN_REEXEC_ACTION_WORKER=1
    printf 'state\tPINNED\nsource_ref\t%s\nsource_identity\t%s\ndestination_ref\t%s\nbytes\t%s\n' \
        "$_ir_pci_source" "$_ir_pci_pre" "${_ir_pci_dest#"$IR_ROOT"/}" "$_ir_pci_dst_bytes" \
        > "$IR_ROOT/99_diagnostics/self_image.tsv"
}

ir_reset_top_level_internal_state() {
    IR_ACTION_SEQ=0
    IR_CURRENT_ACTION=''
    IR_CURRENT_ACTION_DIR=''
    IR_ABORTING=0
    IR_SAMPLE_BYTES_USED=0
    IR_ACTION_STATUS=''
    IR_ACTION_DETAIL=NONE
    IR_ACTION_OUTPUT_COUNT=0
    IR_ACTION_OUTPUT_BYTES=0
    IR_PACKAGE_MUTABLE=1
    IR_GLOBAL_START_EPOCH=0
    IR_GLOBAL_START_MONO_SEC=0
    IR_GLOBAL_DEADLINE_MONO_SEC=0
    IR_ACTION_DEADLINE_MONO_SEC=0
    IR_ITEM_DEADLINE_MONO_SEC=0
    IR_MONOTONIC_DEGRADED=0
    IR_SELF_PATH=$0
    if [ -z "${IR_COLLECTOR_SOURCE_PATH:-}" ]; then
        IR_COLLECTOR_SOURCE_PATH=$(ir_existing_absolute_path "$0" 2>/dev/null) || \
            IR_COLLECTOR_SOURCE_PATH=$0
    fi
    IR_ACTIVE_ACTION_PID=0
    IR_ACTIVE_ACTION_START_TICKS=0
    IR_ACTIVE_ACTION_SESSION_ID=0
    IR_ACTIVE_ACTION_GROUP=0
    IR_ACTIVE_ACTION_WATCHDOG_PID=0
    IR_DISABLE_SETSID=0
    IR_REQUIREMENT_INDEX_DIR=''
}

ir_cleanup_runtime_indexes() {
    if [ -n "${IR_REQUIREMENT_INDEX_DIR:-}" ] && [ -d "$IR_REQUIREMENT_INDEX_DIR" ]; then
        rm -rf -- "$IR_REQUIREMENT_INDEX_DIR" 2>/dev/null || :
    fi
    IR_REQUIREMENT_INDEX_DIR=''
}

ir_parse_args() {
    _ir_ioc_seq=0
    _ir_arg_tmp_base=${TMPDIR:-/tmp}/linux_ir_v15_args_$$
    IOC_VALUES_FILE="${_ir_arg_tmp_base}.iocs"
    : > "$IOC_VALUES_FILE" || ir_die '无法创建临时 IOC 参数文件'
    while [ "$#" -gt 0 ]; do
        case $1 in
            --profile) [ "$#" -ge 2 ] || ir_die '--profile 缺少值'; PROFILE=$2; shift 2 ;;
            --asset-label) [ "$#" -ge 2 ] || ir_die '--asset-label 缺少值'; ASSET_LABEL=$2; shift 2 ;;
            --case-id) [ "$#" -ge 2 ] || ir_die '--case-id 缺少值'; CASE_ID=$2; shift 2 ;;
            --lookback-days) [ "$#" -ge 2 ] || ir_die '--lookback-days 缺少值'; LOOKBACK_DAYS=$2; shift 2 ;;
            --deep-lookback-days) [ "$#" -ge 2 ] || ir_die '--deep-lookback-days 缺少值'; DEEP_LOOKBACK_DAYS=$2; shift 2 ;;
            --sensitive) [ "$#" -ge 2 ] || ir_die '--sensitive 缺少值'; SENSITIVE=$2; shift 2 ;;
            --alert-time) [ "$#" -ge 2 ] || ir_die '--alert-time 缺少值'; ALERT_TIME=$2; shift 2 ;;
            --reference-epoch) [ "$#" -ge 2 ] || ir_die '--reference-epoch 缺少值'; REFERENCE_EPOCH=$2; shift 2 ;;
            --ioc)
                [ "$#" -ge 2 ] || ir_die '--ioc 缺少值'
                [ -n "$2" ] || ir_die '--ioc 不允许空值'
                [ ${#2} -le 4096 ] || ir_die '单个 IOC 超过 4096 字节'
                case $2 in *"$IR_NEWLINE"*|*"$IR_CARRIAGE_RETURN"*) ir_die '--ioc 不允许换行，请改用 --ioc-file' ;; esac
                printf '%s\n' "$2" >> "$IOC_VALUES_FILE"
                _ir_ioc_seq=$((_ir_ioc_seq + 1))
                shift 2
                ;;
            --ioc-file) [ "$#" -ge 2 ] || ir_die '--ioc-file 缺少值'; IOC_FILE=$2; shift 2 ;;
            --global-timeout) [ "$#" -ge 2 ] || ir_die '--global-timeout 缺少值'; OVERRIDE_GLOBAL_TIMEOUT_SEC=$2; shift 2 ;;
            --action-timeout) [ "$#" -ge 2 ] || ir_die '--action-timeout 缺少值'; OVERRIDE_ACTION_TIMEOUT_SEC=$2; shift 2 ;;
            --per-root-timeout) [ "$#" -ge 2 ] || ir_die '--per-root-timeout 缺少值'; OVERRIDE_ROOT_TIMEOUT_SEC=$2; shift 2 ;;
            --raw-budget-mb) [ "$#" -ge 2 ] || ir_die '--raw-budget-mb 缺少值'; OVERRIDE_RAW_BUDGET_BYTES=$2; shift 2 ;;
            --sample-budget-mb) [ "$#" -ge 2 ] || ir_die '--sample-budget-mb 缺少值'; OVERRIDE_SAMPLE_BUDGET_BYTES=$2; shift 2 ;;
            --toolbox) [ "$#" -ge 2 ] || ir_die '--toolbox 缺少值'; TOOLBOX=$2; shift 2 ;;
            --toolbox-sha256) [ "$#" -ge 2 ] || ir_die '--toolbox-sha256 缺少值'; TOOLBOX_SHA256=$2; shift 2 ;;
            --probe) [ "$#" -ge 2 ] || ir_die '--probe 缺少值'; PROBE=$2; shift 2 ;;
            --probe-sha256) [ "$#" -ge 2 ] || ir_die '--probe-sha256 缺少值'; PROBE_SHA256=$2; shift 2 ;;
            --no-host-advisory) NO_HOST_ADVISORY=1; shift ;;
            --no-archive) NO_ARCHIVE=1; shift ;;
            -h|--help) ir_usage; rm -f -- "$IOC_VALUES_FILE" 2>/dev/null || :; exit 0 ;;
            --) shift; break ;;
            -*) ir_die "未知选项: $1" ;;
            *) break ;;
        esac
    done
    [ "$#" -eq 1 ] || ir_die '必须且只能提供一个输出目录'
    IR_OUTPUT_PARENT=$1
}

ir_validate_args() {
    [ -n "$ASSET_LABEL" ] || ir_die '必须提供 --asset-label'
    [ -n "$CASE_ID" ] || ir_die '必须提供 --case-id'
    ir_require_safe_id asset_label "$ASSET_LABEL"
    ir_require_safe_id case_id "$CASE_ID"
    case $PROFILE in quick|standard|extended) ;; *) ir_die 'profile 必须是 quick、standard 或 extended' ;; esac
    case $SENSITIVE in metadata|forensic|full) ;; *) ir_die 'sensitive 必须是 metadata、forensic 或 full' ;; esac
    for _ir_num in "$LOOKBACK_DAYS" "$DEEP_LOOKBACK_DAYS"
    do
        ir_is_uint "$_ir_num" || ir_die 'lookback 必须为非负整数'
    done
    [ -z "$REFERENCE_EPOCH" ] || ir_is_uint "$REFERENCE_EPOCH" || ir_die '--reference-epoch 必须是非负 UNIX 秒数'
    [ "$DEEP_LOOKBACK_DAYS" -ge "$LOOKBACK_DAYS" ] || ir_die '--deep-lookback-days 必须大于或等于 --lookback-days'
    for _ir_num in "$OVERRIDE_GLOBAL_TIMEOUT_SEC" "$OVERRIDE_ACTION_TIMEOUT_SEC" "$OVERRIDE_ROOT_TIMEOUT_SEC" "$OVERRIDE_RAW_BUDGET_BYTES" "$OVERRIDE_SAMPLE_BUDGET_BYTES"
    do
        [ -z "$_ir_num" ] || ir_is_uint "$_ir_num" || ir_die '时间与预算覆盖值必须为非负整数'
    done
    for _ir_num in "$OVERRIDE_GLOBAL_TIMEOUT_SEC" "$OVERRIDE_ACTION_TIMEOUT_SEC" "$OVERRIDE_ROOT_TIMEOUT_SEC"
    do
        [ -z "$_ir_num" ] || [ "$_ir_num" -gt 0 ] || ir_die '时间覆盖值必须为正整数'
    done
    [ -z "$OVERRIDE_RAW_BUDGET_BYTES" ] || OVERRIDE_RAW_BUDGET_BYTES=$((OVERRIDE_RAW_BUDGET_BYTES * 1048576))
    [ -z "$OVERRIDE_SAMPLE_BUDGET_BYTES" ] || OVERRIDE_SAMPLE_BUDGET_BYTES=$((OVERRIDE_SAMPLE_BUDGET_BYTES * 1048576))
    [ -z "$TOOLBOX_SHA256" ] || ir_is_sha256 "$TOOLBOX_SHA256" || ir_die 'toolbox SHA-256 格式错误'
    [ -z "$PROBE_SHA256" ] || ir_is_sha256 "$PROBE_SHA256" || ir_die 'probe SHA-256 格式错误'
    if [ -n "$TOOLBOX" ] || [ -n "$TOOLBOX_SHA256" ]; then
        [ -n "$TOOLBOX" ] && [ -n "$TOOLBOX_SHA256" ] || ir_die 'toolbox 路径与 SHA-256 必须同时提供'
        [ -r "$TOOLBOX" ] && [ -f "$TOOLBOX" ] || ir_die 'toolbox 必须是可读普通文件'
    fi
    if [ -n "$PROBE" ] || [ -n "$PROBE_SHA256" ]; then
        [ -n "$PROBE" ] && [ -n "$PROBE_SHA256" ] || ir_die 'probe 路径与 SHA-256 必须同时提供'
        [ -r "$PROBE" ] && [ -f "$PROBE" ] || ir_die 'probe 必须是可读普通文件'
    fi
    if [ "$NO_HOST_ADVISORY" -eq 1 ]; then
        ir_warn '--no-host-advisory 已弃用；为避免证据遗漏，候选晋级和采集不会被关闭'
    fi
    [ -d "$IR_OUTPUT_PARENT" ] || ir_die "输出父目录不存在: $IR_OUTPUT_PARENT"
    [ -w "$IR_OUTPUT_PARENT" ] || ir_die "输出父目录不可写: $IR_OUTPUT_PARENT"
    _ir_output_parent_absolute=$(ir_existing_absolute_path "$IR_OUTPUT_PARENT" 2>/dev/null) || \
        ir_die "无法解析输出父目录: $IR_OUTPUT_PARENT"
    [ -d "$_ir_output_parent_absolute" ] || ir_die "解析后的输出父目录不存在: $_ir_output_parent_absolute"
    [ -w "$_ir_output_parent_absolute" ] || ir_die "解析后的输出父目录不可写: $_ir_output_parent_absolute"
    IR_OUTPUT_PARENT=$_ir_output_parent_absolute
    if [ -n "$IOC_FILE" ]; then
        [ -r "$IOC_FILE" ] || ir_die "IOC 文件不可读: $IOC_FILE"
        _ir_ioc_file_bytes=$(ir_file_bytes "$IOC_FILE")
        [ "$_ir_ioc_file_bytes" -le 4194304 ] || ir_die 'IOC 文件超过 4 MiB 上限'
    fi
}

ir_initialize_package() {
    IR_GLOBAL_START_EPOCH=$(ir_now_epoch)
    IR_GLOBAL_START_MONO_SEC=$(ir_monotonic_sec 2>/dev/null) || { IR_GLOBAL_START_MONO_SEC=0; IR_MONOTONIC_DEGRADED=1; }
    if [ "$IR_GLOBAL_START_MONO_SEC" -gt 0 ]; then
        IR_GLOBAL_DEADLINE_MONO_SEC=$((IR_GLOBAL_START_MONO_SEC + GLOBAL_TIMEOUT_SEC))
    else
        IR_GLOBAL_DEADLINE_MONO_SEC=0
    fi
    if ir_is_uint "${REFERENCE_EPOCH:-}"; then
        _ir_stamp=$(date -u -d "@$REFERENCE_EPOCH" '+%Y%m%d_%H%M%S' 2>/dev/null) || \
            _ir_stamp="ref${REFERENCE_EPOCH}"
    else
        _ir_stamp=$(date '+%Y%m%d_%H%M%S' 2>/dev/null || printf '%s' "$IR_GLOBAL_START_EPOCH")
    fi
    COLLECTION_ID="ir_linux_${ASSET_LABEL}_${_ir_stamp}"
    IR_ROOT=$(ir_path_join "$IR_OUTPUT_PARENT" "$COLLECTION_ID")
    IR_PROCESS_RAW_RECOVERY_ROOT=$(ir_path_join "$IR_OUTPUT_PARENT" ".linux-ir-recovery-$COLLECTION_ID")
    [ ! -e "$IR_ROOT" ] || ir_die "拒绝覆盖现有路径: $IR_ROOT"
    [ ! -e "$IR_PROCESS_RAW_RECOVERY_ROOT" ] || ir_die "拒绝覆盖现有回退路径: $IR_PROCESS_RAW_RECOVERY_ROOT"
    mkdir -p -- \
        "$IR_ROOT/00_case" \
        "$IR_ROOT/01_raw/actions" \
        "$IR_ROOT/01_raw/volatile/processes" \
        "$IR_ROOT/01_raw/volatile/priority_transactions" \
        "$IR_ROOT/01_raw/network/proc_net" \
        "$IR_ROOT/01_raw/kernel" \
        "$IR_ROOT/01_raw/accounts" \
        "$IR_ROOT/01_raw/persistence" \
        "$IR_ROOT/01_raw/logs" \
        "$IR_ROOT/01_raw/filesystem" \
        "$IR_ROOT/01_raw/filesystem/candidate_sources" \
        "$IR_ROOT/01_raw/containers" \
        "$IR_ROOT/02_host_advisory" \
        "$IR_ROOT/03_samples/sha256" \
        "$IR_ROOT/03_samples/staging" \
        "$IR_ROOT/03_samples/source_locators" \
        "$IR_ROOT/04_operator_context" \
        "$IR_ROOT/analyzer_requirements" \
        "$IR_ROOT/restricted/volatile" \
        "$IR_ROOT/restricted/accounts" \
        "$IR_ROOT/restricted/logs" \
        "$IR_ROOT/99_diagnostics" || ir_die '无法创建证据包目录'

    IR_REQUIREMENT_INDEX_DIR="${TMPDIR:-/tmp}/linux_ir_v15_reqidx_${COLLECTION_ID}_$$"
    mkdir -p -- "$IR_REQUIREMENT_INDEX_DIR" || IR_REQUIREMENT_INDEX_DIR=''

    IR_ACTION_EVENTS="$IR_ROOT/00_case/action_events.tsv"
    IR_ACTION_RUNS="$IR_ROOT/00_case/action_runs.tsv"
    printf 'event_seq\taction_id\tevent\trealtime_epoch\tmonotonic_ns\tstatus\tartifact_ref\n' > "$IR_ACTION_EVENTS"
    printf 'action_id\tcontract_version\tphase\timpact\tstatus\tdetail\texit_code\tstart_epoch\tend_epoch\n' > "$IR_ACTION_RUNS"

    IR_BOOT_ID='unknown-boot'
    if [ -r /proc/sys/kernel/random/boot_id ]; then
        IFS= read -r IR_BOOT_ID < /proc/sys/kernel/random/boot_id || IR_BOOT_ID='unknown-boot'
    fi
    IR_BOOT_ID_SAFE=$(printf '%s' "$IR_BOOT_ID" | tr -cd 'A-Za-z0-9._-')
    [ -n "$IR_BOOT_ID_SAFE" ] || IR_BOOT_ID_SAFE=unknown-boot

    : > "$IR_ROOT/04_operator_context/iocs.txt"
    while IFS= read -r _ir_line || [ -n "$_ir_line" ]; do
        [ -n "$_ir_line" ] && printf '%s\n' "$_ir_line" >> "$IR_ROOT/04_operator_context/iocs.txt"
    done < "$IOC_VALUES_FILE"
    if [ -n "$IOC_FILE" ]; then
        ir_copy_raw "$IOC_FILE" "$IR_ROOT/04_operator_context/iocs_supplied.raw" 4194304 || \
            ir_die '复制 IOC 文件失败'
        while IFS= read -r _ir_line || [ -n "$_ir_line" ]; do
            # IOC lists are commonly prepared on Windows. Preserve the
            # supplied file byte-for-byte above, but normalize one terminal
            # CR so CRLF lines match Linux evidence.
            case $_ir_line in
                *"$IR_CARRIAGE_RETURN")
                    _ir_line=${_ir_line%"$IR_CARRIAGE_RETURN"}
                    ;;
            esac
            [ -n "$_ir_line" ] && printf '%s\n' "$_ir_line" >> "$IR_ROOT/04_operator_context/iocs.txt"
        done < "$IOC_FILE"
    fi
    rm -f -- "$IOC_VALUES_FILE" 2>/dev/null || :
    IR_IOC_COUNT=0
    while IFS= read -r _ir_line || [ -n "$_ir_line" ]; do
        [ -n "$_ir_line" ] && IR_IOC_COUNT=$((IR_IOC_COUNT + 1))
    done < "$IR_ROOT/04_operator_context/iocs.txt"
    printf '%s' "$ALERT_TIME" > "$IR_ROOT/04_operator_context/alert_time.raw"
    printf '%s' "$REFERENCE_EPOCH" > "$IR_ROOT/04_operator_context/reference_epoch.raw"
    printf 'action_id\tpackage_bytes\trealtime_epoch\n' > "$IR_ROOT/00_case/budget_checkpoints.tsv"
    printf 'requirement_id\tobject_class\towner_id\treason\tpriority\trequested_level\tlocator_ref\n' \
        > "$IR_ROOT/00_case/preservation_requirements.tsv"
    printf 'requirement_id\tattempt_id\toutcome\tartifact_ref\tsha256\tbytes\tidentity_state\tgap_reason\n' \
        > "$IR_ROOT/00_case/preservation_results.tsv"
    printf 'gap_id\tdomain\tobject_id\treason\tstatus\tdetail_ref\n' \
        > "$IR_ROOT/00_case/evidence_gaps.tsv"

    printf 'key\tvalue\n' > "$IR_ROOT/00_case/invocation.tsv"
    printf 'asset_label\t%s\ncase_id\t%s\nprofile\t%s\nlookback_days\t%s\ndeep_lookback_days\t%s\nsensitive\t%s\nioc_count\t%s\nlegacy_no_host_advisory_requested\t%s\nalert_time_ref\t04_operator_context/alert_time.raw\nreference_epoch_ref\t04_operator_context/reference_epoch.raw\n' \
        "$ASSET_LABEL" "$CASE_ID" "$PROFILE" "$LOOKBACK_DAYS" "$DEEP_LOOKBACK_DAYS" "$SENSITIVE" "$IR_IOC_COUNT" "$NO_HOST_ADVISORY" \
        >> "$IR_ROOT/00_case/invocation.tsv"
    printf 'key\tvalue\npolicy_id\t%s\nglobal_timeout_sec\t%s\naction_timeout_sec\t%s\nmax_process_count\t%s\nmax_priority_process_count\t%s\nmax_single_sample_bytes\t%s\nsample_budget_bytes\t%s\nsample_item_timeout_sec\t%s\nfile_item_timeout_sec\t%s\nraw_budget_bytes\t%s\nexec_mapping_sampling\t%s\nfilesystem_root_timeout_sec\t%s\nmax_file_candidates_per_root\t%s\nmax_file_preserves_per_root\t%s\n' \
        "$POLICY_ID" "$GLOBAL_TIMEOUT_SEC" "$ACTION_TIMEOUT_SEC" "$MAX_PROCESS_COUNT" \
        "$MAX_PRIORITY_PROCESS_COUNT" "$MAX_SINGLE_SAMPLE_BYTES" "$SAMPLE_BUDGET_BYTES" \
        "$SAMPLE_ITEM_TIMEOUT_SEC" "$FILE_ITEM_TIMEOUT_SEC" "$RAW_BUDGET_BYTES" \
        "$EXEC_MAPPING_SAMPLING" "$FILESYSTEM_ROOT_TIMEOUT_SEC" \
        "$MAX_FILE_CANDIDATES_PER_ROOT" "$MAX_FILE_PRESERVES_PER_ROOT" \
        > "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'priority_net_table_timeout_sec\t%s\nmax_priority_net_table_bytes\t%s\nmax_priority_net_transaction_bytes\t%s\nmax_priority_net_action_bytes\t%s\n' \
        "$PRIORITY_NET_TABLE_TIMEOUT_SEC" "$MAX_PRIORITY_NET_TABLE_BYTES" \
        "$MAX_PRIORITY_NET_TRANSACTION_BYTES" "$MAX_PRIORITY_NET_ACTION_BYTES" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'network_command_timeout_sec\t%s\nmax_network_command_bytes\t%s\n' \
        "$NETWORK_COMMAND_TIMEOUT_SEC" "$MAX_NETWORK_COMMAND_BYTES" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'bounded_stderr_max_bytes\t%s\n' "$BOUNDED_STDERR_MAX_BYTES" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'evidence_budget_guard_units\t%s\n' "$EVIDENCE_BUDGET_GUARD_UNITS" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'evidence_budget_enforced\t%s\n' "${IR_EVIDENCE_BUDGET_ENFORCED:-0}" \
        >> "$IR_ROOT/00_case/effective_policy.tsv"
    printf 'component_id\tstate\tpath_hex\texpected_sha256\tobserved_sha256\tusage\n' > "$IR_ROOT/00_case/supplied_components.tsv"
    ir_write_embedded_schema || ir_die '写入 schema 失败'
}

ir_main() {
    ir_reset_top_level_internal_state
    umask 077
    LC_ALL=C
    export LC_ALL
    ir_defaults
    ir_parse_args "$@"
    ir_validate_args
    ir_load_policy
    # Evidence-producing actions share one package/space budget.  Finalization
    # is deliberately outside this gate because it needs the reserved free
    # space to create the manifest and archive.
    IR_EVIDENCE_BUDGET_ENFORCED=1
    export IR_EVIDENCE_BUDGET_ENFORCED
    ir_initialize_package
    ir_pin_collector_self_image
    trap 'ir_abort_handler HUP' HUP
    trap 'ir_abort_handler INT' INT
    trap 'ir_abort_handler TERM' TERM

    IR_TIER_A_COUNT=0
    IR_SAMPLE_COMPLETE_COUNT=0
    IR_SAMPLE_REQUEST_COUNT=0
    IR_SAMPLE_BOUNDED_COUNT=0
    IR_SAMPLE_INCOMPLETE_COUNT=0
    IR_ADVISORY_FAILED=0
    IR_ADVISORY_PARTIAL=0
    IR_PATH_ENCODING_DEGRADED=0
    IR_PRESERVATION_REQUIRED_COUNT=0
    IR_PRESERVATION_COMPLETE_COUNT=0
    IR_PRESERVATION_BOUNDED_COUNT=0
    IR_PRESERVATION_INCOMPLETE_COUNT=0
    IR_EVIDENCE_GAP_COUNT=0
    IR_TRANSACTION_BOUNDED=0
    IR_GLOBAL_FD_BOUNDED=0
    IR_NETNS_BOUNDED=0
    IR_CANDIDATE_BOUNDED=0

    ir_run_action precheck_identity PRECHECK blocking module_precheck_identity
    ir_run_action precheck_capabilities PRECHECK core-gap module_precheck_capabilities
    ir_run_action precheck_space PRECHECK blocking module_precheck_space
    ir_run_action core_network_proc CORE_VOLATILE core-gap module_core_network_proc
    ir_run_action network_host_commands CORE_VOLATILE supplemental-gap module_network_host_commands
    ir_run_action core_proc_snapshot CORE_VOLATILE blocking module_core_proc_snapshot
    ir_run_action priority_process_transactions PRIORITY_PRESERVATION core-gap module_priority_process_transactions
    ir_run_action kernel_baseline BASELINE_COVERAGE core-gap module_kernel_baseline
    ir_run_action accounts_baseline BASELINE_COVERAGE core-gap module_accounts_baseline
    ir_run_action persistence_baseline BASELINE_COVERAGE core-gap module_persistence_baseline
    ir_run_action logs_baseline BASELINE_COVERAGE core-gap module_logs_baseline
    ir_run_action home_coverage BASELINE_COVERAGE core-gap module_home_coverage
    ir_run_action filesystem_roots BASELINE_COVERAGE core-gap module_filesystem_roots
    ir_run_action evidence_file_preservation PRIORITY_PRESERVATION core-gap module_evidence_file_preservation
    ir_run_action container_baseline BASELINE_COVERAGE supplemental-gap module_container_baseline
    ir_run_action priority_sample_validation PRESEAL_VALIDATION sample-blocking module_priority_sample_validation
    ir_run_action preseal_validation PRESEAL_VALIDATION blocking module_preseal_validation

    # Finalization is a separate, explicitly bounded phase.  The previous
    # action deadline must never leak into manifest/archive commands, and the
    # phase must never become unbounded merely because action execution ended.
    IR_EVIDENCE_BUDGET_ENFORCED=0
    export IR_EVIDENCE_BUDGET_ENFORCED
    _ir_finalize_now=$(ir_monotonic_sec 2>/dev/null) || ir_die '无法建立封存阶段单调时钟边界'
    IR_ACTION_DEADLINE_MONO_SEC=$((_ir_finalize_now + FINALIZE_TIMEOUT_SEC))
    IR_ITEM_DEADLINE_MONO_SEC=0
    ir_write_readme || ir_die '写入 README 失败'
    ir_write_integrity_state || ir_die '写入包内状态失败'
    if ! ir_generate_manifest; then
        ir_die 'manifest 生成失败；保留未封装目录供人工检查'
    fi

    if [ "$NO_ARCHIVE" -eq 1 ]; then
        ir_log "目录证据已生成: $IR_ROOT"
        ir_log "包内 manifest: $IR_ROOT/SHA256SUMS"
        ir_log "请在工作站使用可信分析器 verify 该目录"
        ir_log "Collector exit code: 20 (DIRECTORY_ONLY_UNSEALED)"
        ir_cleanup_runtime_indexes
        return 20
    fi

    if ir_create_archive_and_receipt; then
        ir_log "Archive: $IR_ARCHIVE_PATH"
        ir_log "Receipt: $IR_RECEIPT_PATH"
        ir_log "SHA-256: $IR_ARCHIVE_HASH_PATH"
        ir_log "Pre-seal disposition: $DISPOSITION"
        ir_log "Collector exit code: $IR_FINAL_EXIT_CODE"
        if [ -d "$IR_PROCESS_RAW_RECOVERY_ROOT" ]; then
            ir_warn "进程松散原始证据回退副本仍保留在: $IR_PROCESS_RAW_RECOVERY_ROOT"
            ir_warn "仅在可信工作站 verify 归档通过后人工清理该目录"
        fi
        _ir_main_final_rc=$IR_FINAL_EXIT_CODE
        ir_cleanup_runtime_indexes
        return "$_ir_main_final_rc"
    fi
    ir_warn "归档失败；目录证据和内部 manifest 仍保留在 $IR_ROOT"
    [ ! -d "$IR_PROCESS_RAW_RECOVERY_ROOT" ] || \
        ir_warn "包外进程原始证据回退目录: $IR_PROCESS_RAW_RECOVERY_ROOT"
    ir_cleanup_runtime_indexes
    return 20
}

if [ "${IR_INTERNAL_ACTION_WORKER:-0}" = 1 ] && [ "${1:-}" = --ir-internal-action-worker ]; then
    shift
    ir_internal_action_worker "$@"
    exit $?
fi

ir_main "$@"
exit $?

# END collector/main.sh
