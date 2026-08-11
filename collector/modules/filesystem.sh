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
