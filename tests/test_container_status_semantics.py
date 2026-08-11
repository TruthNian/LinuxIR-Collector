from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class ContainerStatusSemanticsTests(unittest.TestCase):
    def _run_case(self, complete_logs: bool) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            source = (ROOT / "collector/modules/containers.sh").read_text(encoding="utf-8")
            original = (
                "    for _ir_path in \\\n"
                "        /etc/docker /etc/containerd /etc/crio /etc/containers /etc/cni/net.d \\\n"
                "        /var/lib/kubelet/config.yaml /etc/kubernetes/manifests\n"
            )
            self.assertIn(original, source)
            source = source.replace(original, '    for _ir_path in "$IR_TEST_CONTAINER_CONFIG"\n', 1)
            module = temp / "containers-fixture.sh"
            module.write_text(source, encoding="utf-8")
            config = temp / "container-config"
            config.mkdir()
            fake_bin = temp / "bin"
            fake_bin.mkdir()
            fake_crictl = fake_bin / "crictl"
            fake_crictl.write_text("#!/bin/sh\nexit 1\n", encoding="ascii")
            fake_crictl.chmod(0o700)
            case = temp / "case"
            complete = "1" if complete_logs else "0"
            script = f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/core/budget.sh'}"
. "{ROOT / 'collector/modules/container_evidence.sh'}"
. "{module}"
PATH="{fake_bin}:$PATH"
export PATH
IR_ROOT="{case}"
IR_TEST_CONTAINER_CONFIG="{config}"
IR_CURRENT_ACTION_DIR="$IR_ROOT/action"
mkdir -p "$IR_ROOT/01_raw/containers" "$IR_ROOT/01_raw/logs" "$IR_ROOT/04_operator_context" "$IR_ROOT/99_diagnostics" "$IR_CURRENT_ACTION_DIR"
: > "$IR_CURRENT_ACTION_DIR/artifact_refs.txt"
: > "$IR_ROOT/04_operator_context/reference_epoch.raw"
PROFILE=quick
DEEP_LOOKBACK_DAYS=30
SENSITIVE=forensic
ACTION_TIMEOUT_SEC=5
MAX_CONFIG_FILE_BYTES=4096
MAX_PERSISTENCE_TREE_BYTES=4096
MAX_LOG_FILE_BYTES=4096
IR_ACTION_OUTPUT_COUNT=0
ir_record_output() {{ :; }}
ir_set_action_status() {{ IR_ACTION_STATUS=$1; IR_ACTION_DETAIL=$2; }}
ir_logs_source_timeout() {{ printf '5\n'; }}
ir_capture_tree_tar() {{ return 0; }}
ir_capture_bounded_file() {{ IR_LAST_CAPTURE_IDENTITY_STATE=STRONGLY_OBSERVED; return 0; }}
ir_run_bounded_command() {{
    if [ "$5" = crictl ]; then
        printf 'generic runtime command failure\n' > "$4"
        return 1
    fi
    return 0
}}
ir_container_prepare_kubernetes() {{
    IR_CONTAINER_KUBERNETES_DETECTED=1
    if [ "{complete}" -eq 1 ]; then
        IR_CONTAINER_LOG_ROOT_COUNT=1
        IR_CONTAINER_LOG_INDEX=1
        IR_CONTAINER_LOG_ELIGIBLE=1
        IR_CONTAINER_LOG_SELECTED=1
        IR_CONTAINER_LOG_CAPTURED=1
        IR_CONTAINER_LOG_FAILED=0
        IR_CONTAINER_LOG_OMITTED=0
    fi
}}
ir_container_prepare_docker() {{ IR_CONTAINER_DOCKER_DETECTED=0; }}
ir_container_prepare_podman() {{ IR_CONTAINER_PODMAN_DETECTED=0; }}
ir_container_note_host_journal_coverage() {{ :; }}
ir_container_evidence_schedule() {{ :; }}
ir_container_evidence_finalize() {{
    if [ "{complete}" -eq 1 ]; then
        IR_CONTAINER_LOG_COVERAGE_STATUS=COMPLETE
        IR_CONTAINER_LOG_COVERAGE_GAP=NONE
    else
        IR_CONTAINER_LOG_COVERAGE_STATUS=EMPTY_VALIDATED
        IR_CONTAINER_LOG_COVERAGE_GAP=NO_LOCAL_CONTAINER_LOG_ROOT
    fi
}}
module_container_baseline
if [ "{complete}" -eq 1 ]; then
    [ "$IR_ACTION_STATUS" = SUCCESS ]
    [ "$IR_ACTION_DETAIL" = CONTAINER_BASELINE_AND_LOGS_CAPTURED_WITH_RUNTIME_INVENTORY_GAPS ]
else
    [ "$IR_ACTION_STATUS" = PARTIAL ]
    [ "$IR_ACTION_DETAIL" = RUNTIME_INVENTORY_DEGRADED ]
fi
[ "$(awk -F '\t' '$3 == "PARTIAL" {{count++}} END {{print count+0}}' "$IR_ROOT/01_raw/containers/runtime_command_coverage.tsv")" -eq 4 ]
'''
            return subprocess.run(
                ["/bin/sh", "-c", script],
                text=True,
                capture_output=True,
                timeout=20,
                check=False,
            )

    def test_complete_file_logs_demote_runtime_inventory_failures_to_success_detail(self) -> None:
        result = self._run_case(complete_logs=True)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_runtime_inventory_failure_remains_partial_without_complete_logs(self) -> None:
        result = self._run_case(complete_logs=False)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)
