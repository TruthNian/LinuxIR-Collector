from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "posix", "requires POSIX shell tools")
class ContainerLogAcquisitionTests(unittest.TestCase):
    def _run(self, script: str, *, timeout: float = 30) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/bin/sh", "-c", script],
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
        )

    def _fixture_prelude(self, temp: Path) -> str:
        return f'''\
set -eu
. "{ROOT / 'collector/core/common.sh'}"
. "{ROOT / 'collector/modules/logs.sh'}"
. "{ROOT / 'collector/modules/container_evidence.sh'}"
. "{ROOT / 'collector/modules/containers.sh'}"
IR_ROOT="{temp}/case"
mkdir -p "$IR_ROOT/01_raw/containers" "$IR_ROOT/99_diagnostics" "$IR_ROOT/04_operator_context"
date +%s > "$IR_ROOT/04_operator_context/reference_epoch.raw"
PROFILE=quick
DEEP_LOOKBACK_DAYS=30
SENSITIVE=forensic
MAX_LOG_FILE_BYTES=4096
MAX_CONFIG_FILE_BYTES=4096
MAX_PERSISTENCE_TREE_BYTES=1048576
RAW_BUDGET_BYTES=10485760
FINALIZE_RESERVE_BYTES=0
ACTION_TIMEOUT_SEC=10
ir_record_output() {{ :; }}
ir_global_time_exceeded() {{ return 1; }}
ir_action_time_exceeded() {{ return 1; }}
ir_remaining_evidence_budget() {{ IR_EVIDENCE_REMAINING_BYTES=10485760; return 0; }}
ir_run_bounded_command() {{
    _test_out=$3
    _test_err=$4
    shift 4
    "$@" > "$_test_out" 2> "$_test_err"
}}
ir_copy_file_bounded() {{
    cp -- "$1" "$2"
    : > "$5"
    return 0
}}
'''

    def test_current_sources_are_fairly_selected_before_any_rotation(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            pods = temp / "pods"
            for group in ("alpha", "beta", "gamma"):
                stream = pods / f"opaque-{group}" / "stream"
                stream.mkdir(parents=True)
                (stream / "0.log").write_text(f"current-{group}\n", encoding="ascii")
                (stream / "0.log.1").write_text(f"rotated-{group}\n", encoding="ascii")
            script = self._fixture_prelude(temp) + f'''\
ir_container_log_source_limit() {{ printf '3\\n'; }}
ir_container_log_inventory_limit() {{ printf '64\\n'; }}
ir_container_evidence_init
ir_container_adapter_add_and_scan_root TEST_CRI CRI POD_LOGS "{pods}" KUBE_POD_LOGS
ir_container_evidence_schedule
ir_container_evidence_finalize
index="$IR_ROOT/01_raw/containers/log_source_index.tsv"
[ "$(awk -F '\\t' '$8 == "CURRENT" && $16 == "SELECTED_BY_GENERIC_SCHEDULER" {{n++}} END {{print n+0}}' "$index")" -eq 3 ]
[ "$(awk -F '\\t' '$8 == "ROTATED" && $16 == "NOT_SELECTED_SOURCE_COUNT_LIMIT" {{n++}} END {{print n+0}}' "$index")" -eq 3 ]
[ "$(grep -l '^current-' "$IR_ROOT"/01_raw/containers/container_log_*.raw | wc -l)" -eq 3 ]
grep -q '^scheduler[[:space:]]*GENERATION_THEN_STABLE_GROUP_HASH$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
grep -q '^name_or_content_priority[[:space:]]*DISABLED$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_kubernetes_link_and_pod_file_are_deduplicated_by_identity(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            pods = temp / "pods"
            stream = pods / "opaque-workload" / "stream"
            stream.mkdir(parents=True)
            physical = stream / "0.log"
            physical.write_text("single-physical-source\n", encoding="ascii")
            links = temp / "containers"
            links.mkdir()
            (links / "arbitrary_namespace_stream-012345.log").symlink_to(physical)
            script = self._fixture_prelude(temp) + f'''\
ir_container_evidence_init
ir_container_adapter_add_and_scan_root TEST_CRI CRI LINKS "{links}" KUBE_CONTAINER_LINKS
ir_container_adapter_add_and_scan_root TEST_CRI CRI PODS "{pods}" KUBE_POD_LOGS
ir_container_evidence_schedule
ir_container_evidence_finalize
[ "$(grep -l 'single-physical-source' "$IR_ROOT"/01_raw/containers/container_log_*.raw | wc -l)" -eq 1 ]
awk -F '\\t' '$15 == "NOT_ELIGIBLE_DUPLICATE_IDENTITY" {{found=1}} END {{exit !found}}' "$IR_ROOT/01_raw/containers/log_candidate_index.tsv"
grep -q '^duplicate_aliases[[:space:]]*1$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_rotation_heavy_group_cannot_starve_another_root_current_source(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            first = temp / "first"
            first_stream = first / "opaque-one" / "stream"
            first_stream.mkdir(parents=True)
            (first_stream / "0.log").write_text("first-current\n", encoding="ascii")
            for generation in range(1, 11):
                (first_stream / f"0.log.{generation}").write_text(
                    f"first-rotation-{generation}\n", encoding="ascii"
                )
            second = temp / "second"
            second_stream = second / "opaque-two" / "stream"
            second_stream.mkdir(parents=True)
            (second_stream / "0.log").write_text("second-current\n", encoding="ascii")
            script = self._fixture_prelude(temp) + f'''\
ir_container_log_source_limit() {{ printf '2\\n'; }}
ir_container_evidence_init
ir_container_adapter_add_and_scan_root TEST_CRI CRI FIRST "{first}" KUBE_POD_LOGS
ir_container_adapter_add_and_scan_root TEST_CRI CRI SECOND "{second}" KUBE_POD_LOGS
ir_container_evidence_schedule
ir_container_evidence_finalize
[ "$(grep -l -- '-current' "$IR_ROOT"/01_raw/containers/container_log_*.raw | wc -l)" -eq 2 ]
[ "$IR_CONTAINER_LOG_OMITTED_DISCOVERY" -gt 0 ]
grep -q '^coverage_status[[:space:]]*BOUNDED_COUNT$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_custom_docker_root_captures_json_current_and_rotation(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            docker_root = temp / "custom-docker" / "containers"
            container_id = "a" * 64
            container_dir = docker_root / container_id
            container_dir.mkdir(parents=True)
            (container_dir / f"{container_id}-json.log").write_text(
                '{"log":"opaque-current-marker"}\n', encoding="ascii"
            )
            (container_dir / f"{container_id}-json.log.1").write_text(
                '{"log":"opaque-rotated-marker"}\n', encoding="ascii"
            )
            script = self._fixture_prelude(temp) + f'''\
IR_CONTAINER_DOCKER_MAP="{temp}/missing-map.tsv"
ir_container_evidence_init
ir_container_adapter_add_and_scan_root DOCKER_FILES DOCKER CUSTOM "{docker_root}" DOCKER_DATA
ir_container_evidence_schedule
ir_container_evidence_finalize
[ "$(grep -l 'opaque-.*-marker' "$IR_ROOT"/01_raw/containers/container_log_*.raw | wc -l)" -eq 2 ]
[ "$(awk -F '\\t' '$7 == "json-file" && $17 == "SUCCESS" {{n++}} END {{print n+0}}' "$IR_ROOT/01_raw/containers/log_source_index.tsv")" -eq 2 ]
grep -q '^coverage_status[[:space:]]*COMPLETE$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_docker_local_and_podman_file_sources_use_same_engine(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            docker_root = temp / "docker" / "containers"
            docker_stream = docker_root / ("b" * 64) / "local-logs"
            docker_stream.mkdir(parents=True)
            (docker_stream / "container.log").write_bytes(b"local-driver-raw\x00bytes")
            podman_root = temp / "podman" / "overlay-containers"
            podman_stream = podman_root / ("c" * 64) / "userdata"
            podman_stream.mkdir(parents=True)
            (podman_stream / "ctr.log").write_text("podman-file-marker\n", encoding="ascii")
            script = self._fixture_prelude(temp) + f'''\
IR_CONTAINER_DOCKER_MAP="{temp}/missing-docker-map.tsv"
IR_CONTAINER_PODMAN_MAP="{temp}/missing-podman-map.tsv"
ir_container_evidence_init
ir_container_adapter_add_and_scan_root DOCKER_FILES DOCKER CUSTOM "{docker_root}" DOCKER_DATA
ir_container_adapter_add_and_scan_root PODMAN_FILES PODMAN CUSTOM "{podman_root}" PODMAN_STORAGE
ir_container_evidence_schedule
ir_container_evidence_finalize
awk -F '\\t' '$7 == "local" && $8 == "CURRENT" {{local=1}} $7 == "k8s-file" && $8 == "CURRENT" {{podman=1}} END {{exit !(local && podman)}}' "$IR_ROOT/01_raw/containers/log_candidate_index.tsv"
[ "$(awk -F '\\t' '$17 == "SUCCESS" {{n++}} END {{print n+0}}' "$IR_ROOT/01_raw/containers/log_source_index.tsv")" -eq 2 ]
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_unreadable_log_root_is_partial_and_never_empty_success(self) -> None:
        if os.geteuid() == 0:
            self.skipTest("root bypasses fixture directory permissions")
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            current = temp / "containers"
            current.mkdir()
            (current / "arbitrary_stream-012345.log").write_text(
                "unreadable marker\n", encoding="ascii"
            )
            current.chmod(0)
            try:
                script = self._fixture_prelude(temp) + f'''\
ir_container_evidence_init
ir_container_evidence_add_root TEST_CRI CRI LINKS "{current}"
ir_container_evidence_schedule
ir_container_evidence_finalize
awk -F '\\t' '$8 == "DENIED" && $9 == "ROOT_NOT_READABLE" {{found=1}} END {{exit !found}}' "$IR_ROOT/01_raw/containers/log_root_index.tsv"
grep -q '^coverage_status[[:space:]]*PARTIAL$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
[ "$IR_CONTAINER_LOG_FAILED" -eq 1 ]
'''
                result = self._run(script)
            finally:
                current.chmod(0o700)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_per_action_byte_limit_produces_exact_head_tail(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            current = temp / "containers"
            current.mkdir()
            log = current / "arbitrary_stream-012345.log"
            log.write_bytes(b"0123456789ABCDEFGHIJ")
            script = self._fixture_prelude(temp) + f'''\
ir_container_log_total_limit() {{ printf '8\\n'; }}
ir_copy_prefix_bounded() {{ head -c "$3" "$1" > "$2"; : > "$5"; }}
ir_copy_tail_bounded() {{ tail -c "$3" "$1" > "$2"; : > "$5"; }}
ir_container_evidence_init
ir_container_adapter_add_and_scan_root TEST_CRI CRI LINKS "{current}" KUBE_CONTAINER_LINKS
ir_container_evidence_schedule
ir_container_evidence_finalize
[ "$(wc -c < "$IR_ROOT/01_raw/containers/container_log_1.raw.prefix.raw")" -eq 4 ]
[ "$(wc -c < "$IR_ROOT/01_raw/containers/container_log_1.raw.tail.raw")" -eq 4 ]
awk -F '\\t' '$17 == "BOUNDED_BYTES" && $19 == "HEAD_TAIL" && $21 == "SOURCE_EXCEEDS_PER_FILE_LIMIT" {{found=1}} END {{exit !found}}' "$IR_ROOT/01_raw/containers/log_source_index.tsv"
grep -q '^bytes_used[[:space:]]*8$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
grep -q '^coverage_status[[:space:]]*BOUNDED_BYTES$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_inventory_limit_is_explicitly_bounded(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            current = temp / "containers"
            current.mkdir()
            for index in range(5):
                (current / f"opaque-{index}.log").write_text(
                    f"marker-{index}\n", encoding="ascii"
                )
            script = self._fixture_prelude(temp) + f'''\
ir_container_log_source_limit() {{ printf '1\\n'; }}
ir_container_log_inventory_limit() {{ printf '2\\n'; }}
ir_container_evidence_init
ir_container_adapter_add_and_scan_root TEST_CRI CRI LINKS "{current}" KUBE_CONTAINER_LINKS
ir_container_evidence_schedule
ir_container_evidence_finalize
[ "$IR_CONTAINER_LOG_INDEX" -eq 2 ]
[ "$IR_CONTAINER_LOG_DISCOVERY_BOUNDED" -eq 1 ]
grep -q '^coverage_status[[:space:]]*BOUNDED_COUNT$' "$IR_ROOT/01_raw/containers/log_coverage.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_metadata_policy_records_identity_without_log_body(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            current = temp / "containers"
            current.mkdir()
            (current / "opaque-stream.log").write_text("sensitive-body\n", encoding="ascii")
            script = self._fixture_prelude(temp) + f'''\
SENSITIVE=metadata
ir_container_evidence_init
ir_container_adapter_add_and_scan_root TEST_CRI CRI LINKS "{current}" KUBE_CONTAINER_LINKS
ir_container_evidence_schedule
ir_container_evidence_finalize
[ ! -e "$IR_ROOT/01_raw/containers/container_log_1.raw" ]
[ -s "$IR_ROOT/01_raw/containers/container_log_1.raw.identity.raw" ]
awk -F '\\t' '$19 == "METADATA_ONLY_BY_POLICY" && $17 == "SUCCESS" {{found=1}} END {{exit !found}}' "$IR_ROOT/01_raw/containers/log_source_index.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_kubelet_custom_pod_log_root_and_runtime_driver_gaps_are_normalized(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            custom = temp / "custom-pod-logs"
            custom.mkdir()
            config = temp / "kubelet.yaml"
            config.write_text(f'podLogsDir: "{custom}"\n', encoding="utf-8")
            runtime_map = temp / "runtime-map.tsv"
            runtime_map.write_text(
                "a\trunning\t0\tlocal\t/path/a\n"
                "b\trunning\t0\tjournald\t\n"
                "c\trunning\t0\tfluentd\t\n"
                "d\trunning\t0\tnone\t\n",
                encoding="ascii",
            )
            script = self._fixture_prelude(temp) + f'''\
ir_container_evidence_init
[ "$(ir_container_kubelet_pod_logs_dir "{config}")" = "{custom}" ]
ir_container_note_runtime_map_drivers DOCKER "{runtime_map}"
[ "$IR_CONTAINER_ADAPTER_DECLARED_GAPS" -eq 2 ]
awk -F '\\t' '$3 == "PER_CONTAINER_LOCAL_DRIVERS" && $4 == "PRESENT" {{local=1}} $3 == "PER_CONTAINER_JOURNAL_DRIVERS" && $4 == "DELEGATED" {{journal=1}} $3 == "PER_CONTAINER_REMOTE_DRIVERS" && $4 == "UNSUPPORTED" {{remote=1}} $3 == "PER_CONTAINER_DISABLED_DRIVERS" && $4 == "UNAVAILABLE" {{disabled=1}} END {{exit !(local && journal && remote && disabled)}}' "$IR_ROOT/01_raw/containers/adapter_coverage.tsv"
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_runtime_map_template_uses_real_tabs_not_backslash_text(self) -> None:
        with tempfile.TemporaryDirectory() as raw_temp:
            temp = Path(raw_temp)
            fake_bin = temp / "bin"
            fake_bin.mkdir()
            fake_docker = fake_bin / "docker"
            fake_docker.write_text(
                "#!/bin/sh\n"
                "case $1 in\n"
                "  ps) printf '%s\\n' aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa ;;\n"
                "  inspect)\n"
                "    shift\n"
                "    fmt=''\n"
                "    while [ $# -gt 0 ]; do\n"
                "      case $1 in --format) fmt=$2; shift 2 ;; *) shift ;; esac\n"
                "    done\n"
                "    printf '%s' \"$fmt\" > \"$IR_TEST_FORMAT_CAPTURE\"\n"
                "    printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\\trunning\\t0\\tjson-file\\t/var/lib/docker/containers/a/a-json.log\\n'\n"
                "    ;;\n"
                "esac\n",
                encoding="ascii",
            )
            fake_docker.chmod(0o755)
            script = self._fixture_prelude(temp) + f'''\
PATH="{fake_bin}:$PATH"
export PATH
IR_TEST_FORMAT_CAPTURE="{temp}/format.raw"
export IR_TEST_FORMAT_CAPTURE
ir_container_evidence_init
ir_container_capture_runtime_map DOCKER docker "$IR_ROOT/01_raw/containers/map.raw" "$IR_ROOT/01_raw/containers/map.stderr.raw"
awk -F '\\t' 'NF == 5 {{found=1}} END {{exit !found}}' "$IR_ROOT/01_raw/containers/map.raw"
awk -F '\\t' 'NF == 5 {{found=1}} END {{exit !found}}' "$IR_TEST_FORMAT_CAPTURE"
! grep -F '\\t' "$IR_TEST_FORMAT_CAPTURE" >/dev/null
'''
            result = self._run(script)
        self.assertEqual(result.returncode, 0, result.stderr + "\n" + result.stdout)

    def test_collector_contains_no_case_or_component_name_priority(self) -> None:
        source = "\n".join(
            (ROOT / relative).read_text(encoding="utf-8").lower()
            for relative in (
                "collector/modules/container_evidence.sh",
                "collector/modules/containers.sh",
            )
        )
        for forbidden in ("coredns", "core-dns", "kube-dns", "onlyoffice"):
            self.assertNotIn(forbidden, source)
        self.assertNotIn("selected_high_value_component", source)


if __name__ == "__main__":
    unittest.main()
