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
