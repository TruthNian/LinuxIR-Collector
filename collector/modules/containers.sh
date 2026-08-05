module_container_baseline() {
    _ir_container_any=0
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
        _ir_oldifs=$IFS
        IFS=:
        set -- $_ir_args
        IFS=$_ir_oldifs
        _ir_out="$IR_ROOT/01_raw/containers/${_ir_name}.raw"
        _ir_err="$IR_ROOT/01_raw/containers/${_ir_name}.stderr.raw"
        ir_run_bounded_command "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" "$_ir_out" "$_ir_err" "$_ir_cmd" "$@"
        _ir_rc=$?
        if [ "$_ir_rc" -eq 0 ] || [ "$_ir_rc" -eq 124 ] || [ "$_ir_rc" -eq 125 ]; then
            [ -s "$_ir_out" ] && ir_record_output "${_ir_out#"$IR_ROOT"/}"
            _ir_container_any=$((_ir_container_any + 1))
        fi
    done
    for _ir_path in /etc/docker /etc/containerd /etc/crio /var/lib/kubelet/config.yaml /etc/kubernetes/manifests
    do
        [ -e "$_ir_path" ] || continue
        _ir_container_any=$((_ir_container_any + 1))
        _ir_safe=$(printf '%s' "$_ir_path" | tr '/.' '__' | tr -cd 'A-Za-z0-9_-')
        if [ -d "$_ir_path" ]; then
            ir_capture_tree_tar "$_ir_path" "$IR_ROOT/01_raw/containers/${_ir_safe}.tar" "$ACTION_TIMEOUT_SEC" "$MAX_PERSISTENCE_TREE_BYTES" || :
        else
            ir_capture_bounded_file "$_ir_path" "$IR_ROOT/01_raw/containers/${_ir_safe}.raw" "$MAX_CONFIG_FILE_BYTES" || :
        fi
    done
    if [ "$_ir_container_any" -eq 0 ]; then
        ir_set_action_status EMPTY_VALIDATED NO_CONTAINER_RUNTIME_OBSERVED
    else
        ir_set_action_status SUCCESS CONTAINER_BASELINE_CAPTURED
    fi
    printf 'container_sources=%s\n' "$_ir_container_any"
    return 0
}

