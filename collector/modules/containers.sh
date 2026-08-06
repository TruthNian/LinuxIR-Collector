module_container_baseline() {
    _ir_container_any=0
    _ir_container_ok=0
    _ir_container_fail=0
    _ir_container_bounded_time=0
    _ir_container_bounded_bytes=0
    _ir_container_identity_weak=0
    _ir_container_identity_changed=0
    for _ir_pair in \
        'docker_ps:docker:ps:-a:--no-trunc' \
        'docker_info:docker:info' \
        'podman_ps:podman:ps:-a:--no-trunc' \
        'podman_info:podman:info' \
        'ctr_containers:ctr:containers:list' \
        'crictl_ps:crictl:ps:-a' \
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
        [ ! -s "$_ir_out" ] || ir_record_output "${_ir_out#"$IR_ROOT"/}"
        case $_ir_rc in
            0) _ir_container_ok=$((_ir_container_ok + 1)) ;;
            124) _ir_container_bounded_time=$((_ir_container_bounded_time + 1)) ;;
            125) _ir_container_bounded_bytes=$((_ir_container_bounded_bytes + 1)) ;;
            *) _ir_container_fail=$((_ir_container_fail + 1)) ;;
        esac
    done
    for _ir_path in /etc/docker /etc/containerd /etc/crio /var/lib/kubelet/config.yaml /etc/kubernetes/manifests
    do
        [ -e "$_ir_path" ] || continue
        _ir_container_any=$((_ir_container_any + 1))
        _ir_safe=$(printf '%s' "$_ir_path" | tr '/.' '__' | tr -cd 'A-Za-z0-9_-')
        if [ -d "$_ir_path" ]; then
            _ir_container_identity_applicable=0
            if ir_capture_tree_tar "$_ir_path" "$IR_ROOT/01_raw/containers/${_ir_safe}.tar" "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES"; then
                _ir_container_rc=0
            else
                _ir_container_rc=$?
            fi
        else
            _ir_container_identity_applicable=1
            if ir_capture_bounded_file "$_ir_path" "$IR_ROOT/01_raw/containers/${_ir_safe}.raw" "$MAX_CONFIG_FILE_BYTES"; then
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
    if [ "$_ir_container_any" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_CONTAINER_RUNTIME_OBSERVED
    elif [ "$_ir_container_fail" -gt 0 ] || [ "$_ir_container_identity_changed" -gt 0 ]; then
        ir_set_action_status PARTIAL SOME_CONTAINER_SOURCES_DEGRADED
    elif [ "$_ir_container_bounded_time" -gt 0 ]; then
        ir_set_action_status BOUNDED_TIME CONTAINER_ACQUISITION_TIME_BOUND
    elif [ "$_ir_container_bounded_bytes" -gt 0 ]; then
        ir_set_action_status BOUNDED_BYTES CONTAINER_ACQUISITION_BYTE_BOUND
    elif [ "$_ir_container_identity_weak" -gt 0 ]; then
        ir_set_action_status SUCCESS CONTAINER_BASELINE_CAPTURED_IDENTITY_DEGRADED
    else
        ir_set_action_status SUCCESS CONTAINER_BASELINE_CAPTURED
    fi
    printf 'container_sources=%s captured=%s failures=%s bounded_time=%s bounded_bytes=%s identity_weak=%s identity_changed=%s\n' \
        "$_ir_container_any" "$_ir_container_ok" "$_ir_container_fail" \
        "$_ir_container_bounded_time" "$_ir_container_bounded_bytes" \
        "$_ir_container_identity_weak" "$_ir_container_identity_changed"
    return 0
}
