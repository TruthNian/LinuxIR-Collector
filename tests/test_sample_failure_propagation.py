from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires Linux /proc")
class SampleFailurePropagationTests(unittest.TestCase):
    def test_no_candidate_run_still_initializes_declared_sample_identity_table(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/modules/transactions.sh'}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/volatile" \
    "$IR_ROOT/02_host_advisory" "$IR_ROOT/03_samples"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
printf 'candidate_id\tprocess_id\tpid\tstart_ticks\ttier\tmain_deleted\tmain_temp\tmain_memfd\tmap_deleted_exec\tmap_memfd_exec\tmap_rwx_anon\tioc_match\n' \
    > "$IR_ROOT/02_host_advisory/candidates.tsv"
IR_ACTION_STATUS=''
IR_ACTION_DETAIL=NONE
IR_ACTION_OUTPUT_COUNT=0
IR_TRANSACTION_BOUNDED=0
IR_SAMPLE_COMPLETE_COUNT=0
module_priority_process_transactions
[ "$IR_ACTION_STATUS" = EMPTY_VALIDATED ]
expected='source_id\tpre_provider\tpre_strength\tpost_provider\tpost_strength\tidentity_state'
[ "$(head -n 1 "$IR_ROOT/03_samples/source_identities.tsv")" = "$(printf "$expected")" ]
grep -qx '03_samples/source_identities.tsv' "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=10,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_retained_staging_files_consume_sample_budget(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging"
dd if=/dev/zero of="$IR_ROOT/03_samples/staging/failed.part" bs=1 count=90 2>/dev/null
SAMPLE_BUDGET_BYTES=100
IR_SAMPLE_BYTES_USED=0
ir_refresh_sample_budget_from_artifacts
[ "$IR_SAMPLE_BYTES_USED" -eq 90 ]
[ "$(ir_remaining_sample_budget)" -eq 10 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=5,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_source_growth_cannot_commit_beyond_sample_budget(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/samples.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions/test" \
    "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging" "$IR_ROOT/03_samples/source_locators" \
    "$IR_ROOT/99_diagnostics"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
: > "$IR_CURRENT_ACTION_DIR/stderr.raw"
printf 'requirement_id\\tobject_class\\towner_id\\treason\\tpriority\\trequested_level\\tlocator_ref\\n' > "$IR_ROOT/00_case/preservation_requirements.tsv"
printf 'requirement_id\\tattempt_id\\toutcome\\tartifact_ref\\tsha256\\tbytes\\tidentity_state\\tgap_reason\\n' > "$IR_ROOT/00_case/preservation_results.tsv"
printf 'gap_id\\tdomain\\tobject_id\\treason\\tstatus\\tdetail_ref\\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
printf 'source_id\\tprocess_id\\tsource_kind\\tlocator_raw_ref\\tsha256\\tbytes\\tcompleteness\\tcopy_state\\tbinding_id\\n' > "$IR_ROOT/03_samples/sample_sources.tsv"
printf 'source_id\\tstage\\trealtime_epoch\\tmonotonic_ns\\tstate\\tartifact_ref\\tsha256\\tbytes\\n' > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
printf 'binding_id\\tprocess_id\\tobject_kind\\tsha256\\tcompleteness\\tidentity_state\\n' > "$IR_ROOT/03_samples/content_bindings.tsv"
printf 'tiny\\n' > "$IR_ROOT/source.bin"
printf '%s' "$IR_ROOT/source.bin" > "$IR_ROOT/03_samples/source_locators/source.raw"
ACTION_TIMEOUT_SEC=20
SAMPLE_ITEM_TIMEOUT_SEC=10
MAX_SINGLE_SAMPLE_BYTES=100
SAMPLE_BUDGET_BYTES=100
IR_SAMPLE_BYTES_USED=0
IR_SAMPLE_REQUEST_COUNT=0
IR_SAMPLE_COMPLETE_COUNT=0
IR_SAMPLE_BOUNDED_COUNT=0
IR_SAMPLE_INCOMPLETE_COUNT=0
IR_PRESERVATION_REQUIRED_COUNT=0
IR_EVIDENCE_GAP_COUNT=0
IR_ACTION_OUTPUT_COUNT=0
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 20))
ir_run_bounded_command() {{
    out=$3
    err=$4
    shift 4
    if [ "${{1:-}}" = stat ]; then
        "$@" > "$out" 2> "$err"
        return $?
    fi
    case $out in
        *.bounded.*) dd if=/dev/zero of="$out" bs=1 count=100 2>/dev/null ;;
        *) dd if=/dev/zero of="$out" bs=1 count=150 2>/dev/null ;;
    esac
    : > "$err"
    return 0
}}
if ir_sample_source growth_case process_1 MAIN_EXE "$IR_ROOT/source.bin" \
    03_samples/source_locators/source.raw binding_growth req_growth 10; then rc=0; else rc=$?; fi
[ "$rc" -eq 75 ]
[ ! -e "$IR_ROOT/03_samples/sha256/"*.bin ] || [ "$(find "$IR_ROOT/03_samples/sha256" -type f | wc -l)" -eq 0 ]
[ "$(find "$IR_ROOT/03_samples/staging" -type f -name '*.part' -printf '%s\\n' | awk '{{s += $1}} END {{print s + 0}}')" -le 100 ]
awk -F '\\t' '$1 == "req_growth" && $3 == "BOUNDED_BYTES" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/00_case/preservation_results.tsv"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=10, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_atomic_rename_loss_recovers_from_stable_source(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/samples.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions/test" \
    "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging" "$IR_ROOT/03_samples/source_locators" \
    "$IR_ROOT/99_diagnostics"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
printf 'requirement_id\\tobject_class\\towner_id\\treason\\tpriority\\trequested_level\\tlocator_ref\\n' > "$IR_ROOT/00_case/preservation_requirements.tsv"
printf 'requirement_id\\tattempt_id\\toutcome\\tartifact_ref\\tsha256\\tbytes\\tidentity_state\\tgap_reason\\n' > "$IR_ROOT/00_case/preservation_results.tsv"
printf 'gap_id\\tdomain\\tobject_id\\treason\\tstatus\\tdetail_ref\\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
printf 'source_id\\tprocess_id\\tsource_kind\\tlocator_raw_ref\\tsha256\\tbytes\\tcompleteness\\tcopy_state\\tbinding_id\\n' > "$IR_ROOT/03_samples/sample_sources.tsv"
printf 'source_id\\tstage\\trealtime_epoch\\tmonotonic_ns\\tstate\\tartifact_ref\\tsha256\\tbytes\\n' > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
printf 'binding_id\\tprocess_id\\tobject_kind\\tsha256\\tcompleteness\\tidentity_state\\n' > "$IR_ROOT/03_samples/content_bindings.tsv"
printf 'recoverable sample\\n' > "$IR_ROOT/source.bin"
printf '%s' "$IR_ROOT/source.bin" > "$IR_ROOT/03_samples/source_locators/source.raw"
ACTION_TIMEOUT_SEC=20
SAMPLE_ITEM_TIMEOUT_SEC=10
MAX_SINGLE_SAMPLE_BYTES=1048576
SAMPLE_BUDGET_BYTES=1048576
IR_SAMPLE_BYTES_USED=0
IR_SAMPLE_REQUEST_COUNT=0
IR_SAMPLE_COMPLETE_COUNT=0
IR_SAMPLE_BOUNDED_COUNT=0
IR_SAMPLE_INCOMPLETE_COUNT=0
IR_PRESERVATION_REQUIRED_COUNT=0
IR_EVIDENCE_GAP_COUNT=0
IR_ACTION_OUTPUT_COUNT=0
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 20))
mv() {{
    if [ "${{1:-}}" = -- ] && [ "${{2:-}}" = "$IR_ROOT/03_samples/staging/recovery_case.part" ] && \
       [ ! -e "$IR_ROOT/rename_fault.once" ]; then
        : > "$IR_ROOT/rename_fault.once"
        rm -f -- "$2"
        return 1
    fi
    command mv "$@"
}}
ir_sample_source recovery_case process_1 MAIN_EXE "$IR_ROOT/source.bin" \
    03_samples/source_locators/source.raw binding_recovery req_recovery 10
awk -F '\\t' '$1 == "req_recovery" && $3 == "COMPLETE" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/00_case/preservation_results.tsv"
awk -F '\\t' '$1 == "recovery_case" && $2 == "RECOVERY_COMMIT" && $5 == "PRESENT" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/03_samples/sample_lifecycle.tsv"
[ "$(find "$IR_ROOT/03_samples/sha256" -type f -name '*.bin' | wc -l)" -eq 1 ]
[ "$(find "$IR_ROOT/03_samples/staging" -type f -name '*.part' | wc -l)" -eq 0 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=10,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_stable_transaction_reports_sample_failure_and_gap(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/volatile.sh"}"
. "{ROOT / "collector/modules/samples.sh"}"
. "{ROOT / "collector/modules/transactions.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions/test" \
    "$IR_ROOT/01_raw/volatile/priority_transactions" "$IR_ROOT/02_host_advisory" \
    "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging" "$IR_ROOT/03_samples/source_locators" \
    "$IR_ROOT/restricted/volatile" "$IR_ROOT/99_diagnostics"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
printf 'requirement_id\\tobject_class\\towner_id\\treason\\tpriority\\trequested_level\\tlocator_ref\\n' > "$IR_ROOT/00_case/preservation_requirements.tsv"
printf 'requirement_id\\tattempt_id\\toutcome\\tartifact_ref\\tsha256\\tbytes\\tidentity_state\\tgap_reason\\n' > "$IR_ROOT/00_case/preservation_results.tsv"
printf 'gap_id\\tdomain\\tobject_id\\treason\\tstatus\\tdetail_ref\\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
printf 'process_id\\tpid\\ttransaction_id\\tstart_ticks_pre\\tstart_ticks_post\\tidentity_state\\tsample_result\\tnetwork_result\\n' > "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
printf 'source_id\\tprocess_id\\tsource_kind\\tlocator_raw_ref\\tsha256\\tbytes\\tcompleteness\\tcopy_state\\tbinding_id\\n' > "$IR_ROOT/03_samples/sample_sources.tsv"
printf 'source_id\\tstage\\trealtime_epoch\\tmonotonic_ns\\tstate\\tartifact_ref\\tsha256\\tbytes\\n' > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
printf 'binding_id\\tprocess_id\\tobject_kind\\tsha256\\tcompleteness\\tidentity_state\\n' > "$IR_ROOT/03_samples/content_bindings.tsv"
printf 'mapping_id\\tprocess_id\\taddress_range\\tperms\\tdev\\tinode\\tmapping_kind\\tlabel_hex\\tlocator_raw_ref\\n' > "$IR_ROOT/01_raw/volatile/mapping_observations.tsv"
ACTION_TIMEOUT_SEC=30
SAMPLE_ITEM_TIMEOUT_SEC=10
MAX_SINGLE_SAMPLE_BYTES=1073741824
SAMPLE_BUDGET_BYTES=1073741824
MAX_FD_PER_PRIORITY_PROCESS=32
MAX_MAPPING_SAMPLES_PER_PROCESS=8
SENSITIVE=metadata
IR_SAMPLE_BYTES_USED=0
IR_SAMPLE_REQUEST_COUNT=0
IR_SAMPLE_COMPLETE_COUNT=0
IR_SAMPLE_BOUNDED_COUNT=0
IR_SAMPLE_INCOMPLETE_COUNT=0
IR_PRESERVATION_REQUIRED_COUNT=0
IR_EVIDENCE_GAP_COUNT=0
IR_ACTION_OUTPUT_COUNT=0
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 30))
# Deterministic fault injection: the source remains stable but the copy step
# fails. All higher-level accounting must still report the failure.
ir_run_bounded_command() {{
    out=$3
    err=$4
    shift 4
    if [ "${{1:-}}" = stat ]; then
        "$@" > "$out" 2> "$err"
        return $?
    fi
    : > "$out"
    : > "$err"
    return 1
}}
pid=$$
start=$(ir_proc_start_ticks "$pid")
process_id="test_${{pid}}_${{start}}"
if ir_capture_priority_transaction "$process_id" "$pid" "$start" A tx1 0; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 4 ]
awk -F '\\t' -v id="$process_id" '$1 == id && $6 == "STABLE" && $7 != "0" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/02_host_advisory/priority_transactions.tsv"
awk -F '\\t' '$3 == "INCOMPLETE" && $8 == "COPY_FAILED" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/00_case/preservation_results.tsv"
awk -F '\\t' '$2 == "PRESERVATION" && $4 == "COPY_FAILED" && $5 == "INCOMPLETE" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/00_case/evidence_gaps.tsv"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=10,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_priority_transaction_captures_same_process_network_tables(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/volatile.sh"}"
. "{ROOT / "collector/modules/transactions.sh"}"
IR_ROOT="{temp}/case"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_CURRENT_ACTION_DIR" "$IR_ROOT/01_raw/volatile/priority_transactions/test"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
ACTION_TIMEOUT_SEC=10
IR_ACTION_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
IR_GLOBAL_DEADLINE_MONO_SEC=$(( $(ir_monotonic_sec) + 10 ))
MAX_PRIORITY_NET_TABLE_BYTES=1048576
MAX_PRIORITY_NET_TRANSACTION_BYTES=4194304
MAX_PRIORITY_NET_ACTION_BYTES=8388608
PRIORITY_NET_TABLE_TIMEOUT_SEC=5
IR_PRIORITY_NET_BYTES_USED=0
dir="$IR_ROOT/01_raw/volatile/priority_transactions/test/tx1"
mkdir -p "$dir"
ir_capture_proc_links "$$" "$dir"
ir_capture_priority_network_tables "$$" "$dir" pre_test
awk -F '\\t' '$2 == "tcp" && $10 == "FULL" && $5 != "NONE" {{found=1}} END {{exit !found}}' "$dir/net_index.tsv"
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script], text=True, capture_output=True, timeout=15, check=False
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_failed_recovery_retains_original_verified_stage(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            script = f'''\
set -eu
. "{ROOT / "collector/core/common.sh"}"
. "{ROOT / "collector/core/budget.sh"}"
. "{ROOT / "collector/modules/samples.sh"}"
. "{ROOT / "collector/modules/file_preservation.sh"}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/00_case" "$IR_ROOT/01_raw/actions/test" \
    "$IR_ROOT/03_samples/sha256" "$IR_ROOT/03_samples/staging" "$IR_ROOT/03_samples/source_locators" \
    "$IR_ROOT/99_diagnostics"
IR_CURRENT_ACTION_DIR="$IR_ROOT/01_raw/actions/test"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
printf 'requirement_id\\tobject_class\\towner_id\\treason\\tpriority\\trequested_level\\tlocator_ref\\n' > "$IR_ROOT/00_case/preservation_requirements.tsv"
printf 'requirement_id\\tattempt_id\\toutcome\\tartifact_ref\\tsha256\\tbytes\\tidentity_state\\tgap_reason\\n' > "$IR_ROOT/00_case/preservation_results.tsv"
printf 'gap_id\\tdomain\\tobject_id\\treason\\tstatus\\tdetail_ref\\n' > "$IR_ROOT/00_case/evidence_gaps.tsv"
printf 'source_id\\tprocess_id\\tsource_kind\\tlocator_raw_ref\\tsha256\\tbytes\\tcompleteness\\tcopy_state\\tbinding_id\\n' > "$IR_ROOT/03_samples/sample_sources.tsv"
printf 'source_id\\tstage\\trealtime_epoch\\tmonotonic_ns\\tstate\\tartifact_ref\\tsha256\\tbytes\\n' > "$IR_ROOT/03_samples/sample_lifecycle.tsv"
printf 'binding_id\\tprocess_id\\tobject_kind\\tsha256\\tcompleteness\\tidentity_state\\n' > "$IR_ROOT/03_samples/content_bindings.tsv"
printf 'verified stage survives failed recovery\\n' > "$IR_ROOT/source.bin"
printf '%s' "$IR_ROOT/source.bin" > "$IR_ROOT/03_samples/source_locators/source.raw"
ACTION_TIMEOUT_SEC=20
SAMPLE_ITEM_TIMEOUT_SEC=10
MAX_SINGLE_SAMPLE_BYTES=1048576
SAMPLE_BUDGET_BYTES=1048576
IR_SAMPLE_BYTES_USED=0
IR_SAMPLE_REQUEST_COUNT=0
IR_SAMPLE_COMPLETE_COUNT=0
IR_SAMPLE_BOUNDED_COUNT=0
IR_SAMPLE_INCOMPLETE_COUNT=0
IR_PRESERVATION_REQUIRED_COUNT=0
IR_EVIDENCE_GAP_COUNT=0
IR_ACTION_OUTPUT_COUNT=0
now=$(ir_monotonic_sec)
IR_ACTION_DEADLINE_MONO_SEC=$((now + 20))
mv() {{
    if [ "${{1:-}}" = -- ] && [ "${{2:-}}" = "$IR_ROOT/03_samples/staging/recovery_case.part" ] && \
       [ "${{3:-}}" = "$IR_ROOT/03_samples/sha256/$(sha256sum "$IR_ROOT/source.bin" | awk '{{print $1}}').bin" ]; then
        return 1
    fi
    command mv "$@"
}}
ir_sample_recover_atomic_commit() {{ IR_SAMPLE_RECOVERY_GAP=RECOVERY_FORCED_FAILURE; return 1; }}
if ir_sample_source recovery_case process_1 MAIN_EXE "$IR_ROOT/source.bin" \
    03_samples/source_locators/source.raw binding_recovery req_recovery 10; then
    rc=0
else
    rc=$?
fi
[ "$rc" -eq 1 ]
[ -f "$IR_ROOT/03_samples/staging/recovery_case.part" ]
awk -F '\\t' '$1 == "req_recovery" && $3 == "INCOMPLETE" && $4 == "03_samples/staging/recovery_case.part" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/00_case/preservation_results.tsv"
awk -F '\\t' '$1 == "recovery_case" && $7 == "FULL_STAGED" {{found=1}} END {{exit !found}}' \
    "$IR_ROOT/03_samples/sample_sources.tsv"
ir_refresh_sample_budget_from_artifacts
[ "$IR_SAMPLE_BYTES_USED" -gt 0 ]
'''
            result = subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=10,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)


if __name__ == "__main__":
    unittest.main()
