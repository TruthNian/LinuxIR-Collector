# Persistence acquisition is object-oriented: every encountered object receives
# an immutable locator, metadata, a selection outcome, and (when selected) its
# own bounded representation.  No threat keywords or product names are used.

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
printf '%s' "$source_path" > "$locator" 2>/dev/null || :
locator_ref="01_raw/persistence/objects/${object_id}.path.raw"
printf '%s\n' "$locator_ref" >> "$artifact_list"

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
if command -v stat >/dev/null 2>&1; then
    identity=$(stat -c '%d:%i:%s:%Y:%f' -- "$source_path" 2>/dev/null) || identity=UNAVAILABLE
fi
size=0
if [ "$identity" != UNAVAILABLE ]; then
    old_ifs=$IFS
    IFS=:
    set -- $identity
    IFS=$old_ifs
    size=${3:-0}
fi
case $size in ''|*[!0-9]*) size=0 ;; esac

decision=INVENTORY_ONLY_NONREGULAR
status=SUCCESS
representation=METADATA_ONLY
artifact_refs=$locator_ref
target_ref=NONE
gap_reason=NONE

if [ "$object_type" = SYMLINK ]; then
    target="$out_dir/${object_id}.symlink_target.raw"
    if command -v readlink >/dev/null 2>&1 && readlink -n -- "$source_path" > "$target" 2>/dev/null; then
        target_ref="01_raw/persistence/objects/${object_id}.symlink_target.raw"
        artifact_refs="${artifact_refs},${target_ref}"
        printf '%s\n' "$target_ref" >> "$artifact_list"
        decision=SELECTED_SYMLINK_TARGET
        representation=SYMLINK_TARGET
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
            if command -v dd >/dev/null 2>&1 && dd if="$source_path" of="$content" bs=1048576 2>/dev/null; then
                content_ref="01_raw/persistence/objects/${object_id}.content.raw"
                artifact_refs="${artifact_refs},${content_ref}"
                printf '%s\n' "$content_ref" >> "$artifact_list"
                source_bytes=$((source_bytes + size))
                global_bytes=$((global_bytes + size))
                source_selected=$((source_selected + 1))
                global_selected=$((global_selected + 1))
            else
                rm -f -- "$content" 2>/dev/null || :
                status=PARTIAL
                representation=INVENTORY_ONLY
                gap_reason=CONTENT_READ_FAILED
                source_omitted=$((source_omitted + 1))
                global_omitted=$((global_omitted + 1))
            fi
        else
            block=1048576
            half=$((max_file_bytes / 2))
            blocks=$(((half + block - 1) / block))
            [ "$blocks" -gt 0 ] || blocks=1
            total_blocks=$(((size + block - 1) / block))
            skip=$((total_blocks - blocks))
            [ "$skip" -ge 0 ] || skip=0
            prefix="$out_dir/${object_id}.prefix.raw"
            tail="$out_dir/${object_id}.tail.raw"
            if command -v dd >/dev/null 2>&1 && \
               dd if="$source_path" of="$prefix" bs="$block" count="$blocks" 2>/dev/null && \
               dd if="$source_path" of="$tail" bs="$block" skip="$skip" count="$blocks" 2>/dev/null; then
                prefix_ref="01_raw/persistence/objects/${object_id}.prefix.raw"
                tail_ref="01_raw/persistence/objects/${object_id}.tail.raw"
                artifact_refs="${artifact_refs},${prefix_ref},${tail_ref}"
                printf '%s\n%s\n' "$prefix_ref" "$tail_ref" >> "$artifact_list"
                actual_prefix=$(wc -c < "$prefix" 2>/dev/null || printf '0')
                actual_tail=$(wc -c < "$tail" 2>/dev/null || printf '0')
                case $actual_prefix in ''|*[!0-9]*) actual_prefix=0 ;; esac
                case $actual_tail in ''|*[!0-9]*) actual_tail=0 ;; esac
                actual=$((actual_prefix + actual_tail))
                source_bytes=$((source_bytes + actual))
                global_bytes=$((global_bytes + actual))
                source_selected=$((source_selected + 1))
                global_selected=$((global_selected + 1))
                status=BOUNDED_BYTES
                gap_reason=SOURCE_EXCEEDS_PER_FILE_LIMIT
            else
                rm -f -- "$prefix" "$tail" 2>/dev/null || :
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
if command -v stat >/dev/null 2>&1; then
    post_identity=$(stat -c '%d:%i:%s:%Y:%f' -- "$source_path" 2>/dev/null) || post_identity=UNAVAILABLE
fi
if [ "$identity" != UNAVAILABLE ] && [ "$post_identity" != "$identity" ]; then
    status=CHANGED_DURING_READ
    gap_reason=SOURCE_IDENTITY_CHANGED
fi

printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$object_id" "$source_id" "$object_type" "$path_hex" "$locator_ref" \
    "$identity" "$post_identity" "$decision" "$status" "$representation" \
    "$target_ref" "$artifact_refs" "$gap_reason" >> "$object_index"

tmp_state="${source_state}.tmp.$$"
printf '%s %s %s %s\n' "$source_count" "$source_bytes" "$source_selected" "$source_omitted" > "$tmp_state" && mv -- "$tmp_state" "$source_state"
tmp_state="${global_state}.tmp.$$"
printf '%s %s %s %s\n' "$global_count" "$global_bytes" "$global_selected" "$global_omitted" > "$tmp_state" && mv -- "$tmp_state" "$global_state"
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
    if command -v stat >/dev/null 2>&1; then
        _ir_ps_identity=$(stat -c '%d:%i:%s:%Y:%f' -- "$_ir_ps_path" 2>/dev/null) || _ir_ps_identity=UNAVAILABLE
    else
        _ir_ps_identity=UNAVAILABLE
    fi
    _ir_ps_locator="$IR_ROOT/01_raw/persistence/${_ir_ps_id}.source_path.raw"
    printf '%s' "$_ir_ps_path" > "$_ir_ps_locator"
    ir_record_output "${_ir_ps_locator#"$IR_ROOT"/}"
    _ir_ps_state="$IR_ROOT/99_diagnostics/${_ir_ps_id}.state.raw"
    printf '0 0 0 0\n' > "$_ir_ps_state"
    _ir_ps_stdout="$IR_ROOT/99_diagnostics/${_ir_ps_id}.enumerator.stdout.raw"
    _ir_ps_stderr="$IR_ROOT/99_diagnostics/${_ir_ps_id}.enumerator.stderr.raw"

    if [ -d "$_ir_ps_path" ]; then
        if command -v find >/dev/null 2>&1 && command -v xargs >/dev/null 2>&1 && \
           find "$_ir_ps_path" -maxdepth 0 -print0 >/dev/null 2>&1 && \
           xargs -0 </dev/null true >/dev/null 2>&1; then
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
                    find "$root" -xdev -print0 | xargs -0 -r -n 1 "$helper" \
                        "$source_id" "$out_dir" "$object_index" "$artifact_list" \
                        "$source_state" "$global_state" "$max_objects" "$source_budget" \
                        "$global_budget" "$max_file" "$sensitive"
                ' sh "$_ir_ps_path" "$_ir_persist_helper" "$_ir_ps_id" \
                "$IR_ROOT/01_raw/persistence/objects" "$_ir_persist_object_index" \
                "$_ir_persist_artifact_list" "$_ir_ps_state" "$_ir_persist_global_state" \
                "$IR_PERSIST_SOURCE_COUNT_LIMIT" "$IR_PERSIST_SOURCE_BYTE_LIMIT" \
                "$MAX_PERSISTENCE_TREE_BYTES" "$MAX_CONFIG_FILE_BYTES" "$SENSITIVE"
            _ir_ps_rc=$?
            _ir_ps_enumerator=FIND_PRINT0_XARGS0
        else
            "$_ir_persist_helper" "$_ir_ps_id" \
                "$IR_ROOT/01_raw/persistence/objects" "$_ir_persist_object_index" \
                "$_ir_persist_artifact_list" "$_ir_ps_state" "$_ir_persist_global_state" \
                "$IR_PERSIST_SOURCE_COUNT_LIMIT" "$IR_PERSIST_SOURCE_BYTE_LIMIT" \
                "$MAX_PERSISTENCE_TREE_BYTES" "$MAX_CONFIG_FILE_BYTES" "$SENSITIVE" "$_ir_ps_path" \
                > "$_ir_ps_stdout" 2> "$_ir_ps_stderr"
            _ir_ps_rc=$?
            _ir_ps_enumerator=ROOT_OBJECT_ONLY_NO_NUL_PIPELINE
            [ "$_ir_ps_rc" -ne 0 ] || _ir_ps_rc=127
        fi
    else
        "$_ir_persist_helper" "$_ir_ps_id" \
            "$IR_ROOT/01_raw/persistence/objects" "$_ir_persist_object_index" \
            "$_ir_persist_artifact_list" "$_ir_ps_state" "$_ir_persist_global_state" \
            "$IR_PERSIST_SOURCE_COUNT_LIMIT" "$IR_PERSIST_SOURCE_BYTE_LIMIT" \
            "$MAX_PERSISTENCE_TREE_BYTES" "$MAX_CONFIG_FILE_BYTES" "$SENSITIVE" "$_ir_ps_path" \
            > "$_ir_ps_stdout" 2> "$_ir_ps_stderr"
        _ir_ps_rc=$?
        _ir_ps_enumerator=EXACT_OBJECT
    fi
    [ -s "$_ir_ps_stdout" ] && ir_record_output "${_ir_ps_stdout#"$IR_ROOT"/}" || :
    [ -s "$_ir_ps_stderr" ] && ir_record_output "${_ir_ps_stderr#"$IR_ROOT"/}" || :
    _ir_ps_count=0 _ir_ps_bytes=0 _ir_ps_selected=0 _ir_ps_omitted=0
    [ ! -r "$_ir_ps_state" ] || IFS=' ' read -r _ir_ps_count _ir_ps_bytes _ir_ps_selected _ir_ps_omitted < "$_ir_ps_state" || :
    case $_ir_ps_count in ''|*[!0-9]*) _ir_ps_count=0 ;; esac
    case $_ir_ps_selected in ''|*[!0-9]*) _ir_ps_selected=0 ;; esac
    case $_ir_ps_omitted in ''|*[!0-9]*) _ir_ps_omitted=0 ;; esac
    case $_ir_ps_rc in
        0)
            if [ "$_ir_ps_omitted" -gt 0 ]; then
                _ir_ps_status=BOUNDED_BYTES
                _ir_ps_gap=OBJECT_OR_BYTE_LIMIT
                _ir_persist_bounded=$((_ir_persist_bounded + 1))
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
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$_ir_ps_id" "$_ir_ps_class" "$_ir_ps_hex" "${_ir_ps_locator#"$IR_ROOT"/}" \
        "$_ir_ps_identity" "$_ir_ps_enumerator" "$_ir_ps_count" "$_ir_ps_selected" \
        "$_ir_ps_omitted" "$_ir_ps_status" "$_ir_ps_gap" "01_raw/persistence/object_index.tsv" \
        >> "$IR_ROOT/01_raw/persistence/source_index.tsv"
}

module_persistence_baseline() {
    ir_persistence_limits
    printf 'source_id\tclass\tsource_path_hex\tlocator_raw_ref\tpre_identity\tenumerator\tdiscovered_objects\tselected_files\tomitted_files\tstatus\tgap_reason\tobject_index_ref\n' \
        > "$IR_ROOT/01_raw/persistence/source_index.tsv"
    _ir_persist_object_index="$IR_ROOT/01_raw/persistence/object_index.tsv"
    printf 'object_id\tsource_id\tobject_type\tpath_hex\tlocator_raw_ref\tpre_identity\tpost_identity\tselection_decision\tstatus\trepresentation\tsymlink_target_ref\tartifact_refs\tgap_reason\n' \
        > "$_ir_persist_object_index"
    _ir_persist_artifact_list="$IR_ROOT/99_diagnostics/persistence_artifact_refs.raw"
    : > "$_ir_persist_artifact_list"
    _ir_persist_global_state="$IR_ROOT/99_diagnostics/persistence_global_state.raw"
    printf '0 0 0 0\n' > "$_ir_persist_global_state"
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

    if [ "$_ir_persist_index" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_PERSISTENCE_SOURCE_PRESENT
    elif [ "$_ir_persist_fail" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_PERSISTENCE_SOURCES_FAILED
    elif [ "$_ir_persist_bounded" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES PERSISTENCE_ACQUISITION_BOUNDED
    else
        ir_set_action_status SUCCESS PERSISTENCE_BASELINE_CAPTURED
    fi
    _ir_persist_global_summary=$(cat "$_ir_persist_global_state" 2>/dev/null || printf '0 0 0 0')
    printf 'sources=%s complete=%s bounded=%s failures=%s global_objects_bytes_selected_omitted=%s\n' \
        "$_ir_persist_index" "$_ir_persist_ok" "$_ir_persist_bounded" \
        "$_ir_persist_fail" "$_ir_persist_global_summary"
    return 0
}
