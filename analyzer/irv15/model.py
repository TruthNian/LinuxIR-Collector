from __future__ import annotations

import csv
import hashlib
import io
import json
import sqlite3
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable

from .archive import ArchiveSafetyError, EvidenceSource, parse_gnu_sha256sums, sha256_path


@dataclass
class ValidationResult:
    source: str
    format: str = "unknown"
    schema_version: str = "unknown"
    release_id: str = "unknown"
    archive_sha256: str | None = None
    manifest_present: bool = False
    manifest_valid: bool = False
    seal_state: str = "UNSEALED"
    transport_state: str = "NOT_VERIFIED"
    offline_analysis_state: str = "NOT_RUN"
    disposition: str = "REJECT_OR_MANUAL_SALVAGE"
    acquisition_state: str = "UNKNOWN"
    volatile_state: str = "UNKNOWN"
    sample_state: str = "UNKNOWN"
    host_advisory_state: str = "UNKNOWN"
    counts: dict[str, int] = field(default_factory=dict)
    issues: list[dict[str, str]] = field(default_factory=list)

    def add(self, severity: str, code: str, message: str, domain: str = "analysis") -> None:
        self.issues.append({"severity": severity, "code": code, "message": message, "domain": domain})

    @property
    def has_errors(self) -> bool:
        return any(item["severity"] == "ERROR" for item in self.issues)

    @property
    def unsafe_for_analysis(self) -> bool:
        return any(
            item["severity"] == "ERROR" and item.get("domain") in {"archive", "schema", "seal", "transport"}
            for item in self.issues
        )

    def as_dict(self) -> dict:
        return {
            "source": self.source,
            "format": self.format,
            "schema_version": self.schema_version,
            "release_id": self.release_id,
            "archive_sha256": self.archive_sha256,
            "manifest_present": self.manifest_present,
            "manifest_valid": self.manifest_valid,
            "seal_state": self.seal_state,
            "transport_state": self.transport_state,
            "offline_analysis_state": self.offline_analysis_state,
            "disposition": self.disposition,
            "acquisition_state": self.acquisition_state,
            "volatile_state": self.volatile_state,
            "sample_state": self.sample_state,
            "host_advisory_state": self.host_advisory_state,
            "counts": self.counts,
            "issues": self.issues,
        }


def _dict_rows(source: EvidenceSource, relative: str) -> list[dict[str, str]]:
    if not source.exists(relative):
        return []
    text = source.read_text(relative)
    return list(csv.DictReader(io.StringIO(text), delimiter="\t"))


def _validate_control_rows(
    result: ValidationResult,
    relative: str,
    rows: list[dict[str, str]],
    required_fields: set[str],
) -> None:
    for index, row in enumerate(rows, start=2):
        if None in row:
            result.add("ERROR", "CONTROL_TSV_EXTRA_COLUMNS", f"{relative}:{index}", "seal")
        missing_columns = sorted(required_fields - set(row))
        if missing_columns:
            result.add(
                "ERROR", "CONTROL_TSV_REQUIRED_COLUMNS_MISSING",
                f"{relative}:{','.join(missing_columns)}", "schema",
            )
            return
        for field in required_fields:
            if row.get(field) in (None, ""):
                result.add("ERROR", "CONTROL_TSV_EMPTY_FIELD", f"{relative}:{index}:{field}", "seal")


def _row_count(source: EvidenceSource, relative: str) -> int:
    return len(_dict_rows(source, relative))


def identify_format(source: EvidenceSource) -> str:
    if source.exists("00_case/schema_manifest.json"):
        return "v15"
    if source.exists("00_meta/process_executable_handles.tsv"):
        return "v14"
    return "unknown"


def validate_manifest(source: EvidenceSource, result: ValidationResult) -> None:
    if not source.exists("SHA256SUMS"):
        result.add("ERROR", "MANIFEST_MISSING", "SHA256SUMS is absent", "seal")
        return
    result.manifest_present = True
    try:
        records = parse_gnu_sha256sums(source.read_bytes("SHA256SUMS"))
    except (ArchiveSafetyError, UnicodeError) as exc:
        result.add("ERROR", "MANIFEST_PARSE_FAILED", str(exc), "seal")
        return
    seen: set[str] = set()
    failures = 0
    for expected, name in records:
        if name == "SHA256SUMS":
            result.add("ERROR", "MANIFEST_SELF_REFERENCE", "SHA256SUMS must not hash itself", "seal")
            failures += 1
            continue
        if name in seen:
            result.add("ERROR", "MANIFEST_DUPLICATE_MEMBER", name, "seal")
            failures += 1
            continue
        seen.add(name)
        if not source.exists(name):
            result.add("ERROR", "MANIFEST_MEMBER_MISSING", name, "seal")
            failures += 1
            continue
        actual = source.sha256(name)
        if actual != expected:
            result.add("ERROR", "MANIFEST_HASH_MISMATCH", name, "seal")
            failures += 1
    package_files = {
        name[len(source.inspection.root_prefix) + 1 :] if source.inspection.root_prefix else name
        for name in source.names()
        if not name.endswith("/SHA256SUMS") and name != "SHA256SUMS"
    }
    unlisted = sorted(package_files - seen)
    if unlisted:
        for name in unlisted[:20]:
            result.add("ERROR", "UNMANIFESTED_MEMBER", name, "seal")
        if len(unlisted) > 20:
            result.add("ERROR", "UNMANIFESTED_MEMBER_MORE", str(len(unlisted) - 20), "seal")
        failures += len(unlisted)
    result.counts["manifest_records"] = len(records)
    result.manifest_valid = failures == 0


def validate_v15(source: EvidenceSource, result: ValidationResult) -> None:
    result.format = "v15"
    try:
        schema = json.loads(source.read_text("00_case/schema_manifest.json"))
        result.schema_version = str(schema.get("schema_version", "unknown"))
        result.release_id = str(schema.get("release_id", "unknown"))
    except Exception as exc:
        result.add("ERROR", "SCHEMA_INVALID", str(exc), "schema")
        return
    try:
        major = int(result.schema_version.split(".", 1)[0])
    except ValueError:
        result.add("ERROR", "SCHEMA_VERSION_INVALID", result.schema_version, "schema")
        return
    if major != 15:
        result.add("ERROR", "SCHEMA_MAJOR_UNSUPPORTED", result.schema_version, "schema")

    processes = _dict_rows(source, "01_raw/volatile/process_observations.tsv")
    main_exes = _dict_rows(source, "01_raw/volatile/main_executable_observations.tsv")
    main_evaluations = _dict_rows(source, "01_raw/volatile/main_executable_evaluations.tsv")
    candidates = _dict_rows(source, "02_host_advisory/candidates.tsv")
    samples = _dict_rows(source, "03_samples/sample_sources.tsv")
    bindings = _dict_rows(source, "03_samples/content_bindings.tsv")
    requirements = _dict_rows(source, "00_case/preservation_requirements.tsv")
    preservation_results = _dict_rows(source, "00_case/preservation_results.tsv")
    reconciled_results = _dict_rows(source, "00_case/preservation_results_reconciled.tsv")
    actions = _dict_rows(source, "00_case/action_runs.tsv")
    _validate_control_rows(
        result,
        "01_raw/volatile/main_executable_evaluations.tsv",
        main_evaluations,
        {"snapshot_id", "process_id", "pid", "start_ticks", "identity_state", "evaluation_state", "reason", "raw_ref"},
    )
    _validate_control_rows(
        result,
        "01_raw/volatile/process_observations.tsv",
        processes,
        {"snapshot_id", "boot_id", "pid", "start_ticks_pre", "start_ticks_post", "identity_state", "raw_dir_ref"},
    )
    _validate_control_rows(
        result,
        "00_case/preservation_requirements.tsv",
        requirements,
        {"requirement_id", "object_class", "owner_id", "reason", "priority", "requested_level", "locator_ref"},
    )
    _validate_control_rows(
        result,
        "00_case/preservation_results.tsv",
        preservation_results,
        {"requirement_id", "attempt_id", "outcome", "artifact_ref", "sha256", "bytes", "identity_state", "gap_reason"},
    )
    if source.exists("00_case/preservation_results_reconciled.tsv"):
        _validate_control_rows(
            result,
            "00_case/preservation_results_reconciled.tsv",
            reconciled_results,
            {"requirement_id", "terminal_outcome", "selected_attempt", "artifact_ref", "sha256", "bytes", "identity_state", "gap_reason"},
        )
    _validate_control_rows(
        result,
        "01_raw/volatile/main_executable_observations.tsv",
        main_exes,
        {"snapshot_id", "process_id", "pid", "locator_kind", "dev", "inode", "size", "mtime_epoch", "mode_hex", "deleted", "temp_path", "memfd", "identity_state", "target_raw_ref", "target_path_hex"},
    )
    _validate_control_rows(
        result,
        "02_host_advisory/candidates.tsv",
        candidates,
        {"candidate_id", "process_id", "pid", "start_ticks", "tier", "main_deleted", "main_temp", "main_memfd", "map_deleted_exec", "map_memfd_exec", "map_rwx_anon", "ioc_match"},
    )
    _validate_control_rows(
        result,
        "03_samples/sample_sources.tsv",
        samples,
        {"source_id", "process_id", "source_kind", "locator_raw_ref", "sha256", "bytes", "completeness", "copy_state", "binding_id"},
    )
    _validate_control_rows(
        result,
        "03_samples/content_bindings.tsv",
        bindings,
        {"binding_id", "process_id", "object_kind", "sha256", "completeness", "identity_state"},
    )
    _validate_control_rows(
        result,
        "00_case/action_runs.tsv",
        actions,
        {"action_id", "contract_version", "phase", "impact", "status", "detail", "exit_code", "start_epoch", "end_epoch"},
    )
    result.counts.update(
        processes=len(processes),
        main_executables=len(main_exes),
        main_executable_evaluations=len(main_evaluations),
        candidates=len(candidates),
        samples=len(samples),
        content_bindings=len(bindings),
        preservation_requirements=len(requirements),
        preservation_results=len(preservation_results),
        reconciled_preservation_results=len(reconciled_results),
        actions=len(actions),
    )

    stable = [row for row in processes if row.get("identity_state") == "STABLE"]

    process_ids = {
        f"{row.get('boot_id', '')}_{row.get('pid', '')}_{row.get('start_ticks_pre', '')}"
        for row in processes
        if row.get("identity_state") == "STABLE"
    }
    evaluations_by_process: dict[str, list[dict[str, str]]] = {}
    for row in main_evaluations:
        evaluations_by_process.setdefault(row.get("process_id", ""), []).append(row)
    for process_id in sorted(process_ids):
        evaluations = evaluations_by_process.get(process_id, [])
        if len(evaluations) != 1:
            result.add("ERROR", "INV_STABLE_PROCESS_MAIN_EXE_EVALUATION_COUNT", f"{process_id}:{len(evaluations)}")
            continue
        evaluation = evaluations[0]
        if evaluation.get("identity_state") != "STABLE":
            result.add("ERROR", "INV_STABLE_PROCESS_EVALUATION_IDENTITY", process_id)
        if evaluation.get("evaluation_state") == "GAP":
            result.add("ERROR", "INV_STABLE_PROCESS_MAIN_EXE_GAP", process_id)
        raw_ref = evaluation.get("raw_ref", "")
        if not raw_ref or not (source.exists(raw_ref) or source.has_prefix(raw_ref)):
            result.add("ERROR", "INV_MAIN_EXE_EVALUATION_RAW_REF_MISSING", raw_ref or process_id, "seal")
    for row in main_exes:
        if row.get("process_id") not in process_ids:
            result.add("ERROR", "INV_MAIN_EXE_UNKNOWN_PROCESS", row.get("process_id", ""))
        raw_ref = row.get("target_raw_ref", "")
        if not raw_ref or not source.exists(raw_ref):
            result.add("ERROR", "INV_MAIN_EXE_RAW_REF_MISSING", raw_ref, "seal")
    for row in processes:
        raw_ref = row.get("raw_dir_ref", "")
        if not raw_ref or not source.has_prefix(raw_ref):
            result.add("ERROR", "INV_PROCESS_RAW_REF_MISSING", raw_ref or row.get("pid", ""), "seal")

    valid_hashes: set[str] = set()
    full_samples = 0
    stable_sample_bindings: dict[str, tuple[str, str, str]] = {}
    for row in samples:
        digest = row.get("sha256", "").lower()
        if row.get("completeness") != "FULL":
            continue
        full_samples += 1
        if len(digest) != 64 or any(ch not in "0123456789abcdef" for ch in digest):
            result.add("ERROR", "INV_FULL_SAMPLE_WITHOUT_SHA256", row.get("source_id", ""))
            continue
        relative = f"03_samples/sha256/{digest}.bin"
        if not source.exists(relative):
            result.add("ERROR", "INV_SAMPLE_MEMBER_MISSING", relative, "seal")
            continue
        if source.sha256(relative) != digest:
            result.add("ERROR", "INV_SAMPLE_CONTENT_HASH_MISMATCH", relative, "seal")
            continue
        try:
            declared_bytes = int(row.get("bytes", ""))
        except ValueError:
            result.add("ERROR", "INV_FULL_SAMPLE_BYTES_INVALID", row.get("source_id", ""))
            continue
        if source.size(relative) != declared_bytes:
            result.add("ERROR", "INV_SAMPLE_CONTENT_SIZE_MISMATCH", row.get("source_id", ""), "seal")
            continue
        valid_hashes.add(digest)
        if row.get("copy_state") == "STABLE":
            binding_id = row.get("binding_id", "")
            if not binding_id:
                result.add("ERROR", "INV_STABLE_FULL_SAMPLE_WITHOUT_BINDING_ID", row.get("source_id", ""))
            else:
                stable_sample_bindings[binding_id] = (row.get("process_id", ""), row.get("source_kind", ""), digest)
        elif row.get("copy_state") in {"CHANGED_DURING_READ", "INTERFERED"}:
            result.add("ERROR", "INV_SAMPLE_SOURCE_BINDING_UNSTABLE", row.get("source_id", ""))
    result.counts["valid_full_samples"] = len(valid_hashes)

    binding_ids: set[str] = set()
    binding_rows: dict[str, dict[str, str]] = {}
    for row in bindings:
        binding_id = row.get("binding_id", "")
        if binding_id in binding_ids:
            result.add("ERROR", "INV_DUPLICATE_BINDING_ID", binding_id)
        binding_ids.add(binding_id)
        binding_rows[binding_id] = row
        digest = row.get("sha256", "").lower()
        if row.get("completeness") == "FULL" and digest not in valid_hashes:
            result.add("ERROR", "INV_BINDING_WITHOUT_CONTENT", binding_id)
        if row.get("process_id") not in process_ids:
            result.add("ERROR", "INV_BINDING_UNKNOWN_PROCESS", binding_id)
    for binding_id, expected in stable_sample_bindings.items():
        row = binding_rows.get(binding_id)
        if row is None:
            result.add("ERROR", "INV_STABLE_FULL_SAMPLE_BINDING_MISSING", binding_id)
            continue
        observed = (row.get("process_id", ""), row.get("object_kind", ""), row.get("sha256", "").lower())
        if observed != expected:
            result.add("ERROR", "INV_STABLE_FULL_SAMPLE_BINDING_MISMATCH", binding_id)

    requirement_rows: dict[str, list[dict[str, str]]] = {}
    for row in requirements:
        requirement_rows.setdefault(row.get("requirement_id", ""), []).append(row)
    for requirement_id, rows in requirement_rows.items():
        if not requirement_id or len(rows) != 1:
            result.add("ERROR", "INV_PRESERVATION_REQUIREMENT_DUPLICATE", f"{requirement_id}:{len(rows)}")

    terminal_outcomes = {
        "COMPLETE", "EMPTY_VALIDATED", "BOUNDED_TIME", "BOUNDED_BYTES", "BOUNDED_COUNT",
        "INCOMPLETE", "DENIED", "UNSUPPORTED", "CHANGED", "INTERFERED",
    }
    results_by_requirement: dict[str, list[dict[str, str]]] = {}
    for row in preservation_results:
        requirement_id = row.get("requirement_id", "")
        results_by_requirement.setdefault(requirement_id, []).append(row)
        if requirement_id not in requirement_rows:
            result.add("ERROR", "INV_PRESERVATION_RESULT_UNKNOWN_REQUIREMENT", requirement_id)
        if row.get("outcome") not in terminal_outcomes:
            result.add("ERROR", "INV_PRESERVATION_RESULT_TERMINAL_STATE", f"{requirement_id}:{row.get('outcome', '')}")

    effective_results = reconciled_results if reconciled_results else preservation_results
    effective_by_requirement: dict[str, list[dict[str, str]]] = {}
    outcome_field = "terminal_outcome" if reconciled_results else "outcome"
    for row in effective_results:
        requirement_id = row.get("requirement_id", "")
        effective_by_requirement.setdefault(requirement_id, []).append(row)
        if reconciled_results and requirement_id not in requirement_rows:
            result.add("ERROR", "INV_RECONCILED_RESULT_UNKNOWN_REQUIREMENT", requirement_id)
    preservation_incomplete = False
    preservation_bounded = False
    for requirement_id in sorted(requirement_rows):
        rows = effective_by_requirement.get(requirement_id, [])
        if len(rows) != 1:
            result.add("ERROR", "INV_PRESERVATION_REQUIREMENT_TERMINAL_COUNT", f"{requirement_id}:{len(rows)}")
            preservation_incomplete = True
            continue
        row = rows[0]
        outcome = row.get(outcome_field, "")
        if outcome == "COMPLETE":
            artifact = row.get("artifact_ref", "")
            digest = row.get("sha256", "").lower()
            if artifact in {"", "NONE"} or not source.exists(artifact):
                result.add("ERROR", "INV_COMPLETE_RESULT_ARTIFACT_MISSING", f"{requirement_id}:{artifact}", "seal")
                preservation_incomplete = True
                continue
            if len(digest) != 64 or any(ch not in "0123456789abcdef" for ch in digest):
                result.add("ERROR", "INV_COMPLETE_RESULT_SHA256_INVALID", requirement_id)
                preservation_incomplete = True
                continue
            try:
                declared_bytes = int(row.get("bytes", ""))
            except ValueError:
                result.add("ERROR", "INV_COMPLETE_RESULT_BYTES_INVALID", requirement_id)
                preservation_incomplete = True
                continue
            if source.sha256(artifact) != digest:
                result.add("ERROR", "INV_COMPLETE_RESULT_HASH_MISMATCH", requirement_id, "seal")
                preservation_incomplete = True
            if source.size(artifact) != declared_bytes:
                result.add("ERROR", "INV_COMPLETE_RESULT_SIZE_MISMATCH", requirement_id, "seal")
                preservation_incomplete = True
        elif outcome in {"BOUNDED_TIME", "BOUNDED_BYTES", "BOUNDED_COUNT"}:
            preservation_bounded = True
        elif outcome == "EMPTY_VALIDATED":
            pass
        else:
            preservation_incomplete = True

    tier_a = [row for row in candidates if row.get("tier") == "A"]
    if tier_a and full_samples == 0:
        result.add("ERROR", "INV_TIER_A_WITHOUT_SAMPLE", str(len(tier_a)))

    allowed_states = {
        "SUCCESS", "EMPTY_VALIDATED", "BOUNDED_TIME", "BOUNDED_COUNT", "BOUNDED_BYTES",
        "PARTIAL", "DENIED", "UNSUPPORTED", "CHANGED_DURING_READ", "INTERFERED", "ERROR", "ABORTED",
    }
    for row in actions:
        status = row.get("status", "")
        if status not in allowed_states:
            result.add("ERROR", "INV_ACTION_TERMINAL_STATE", f"{row.get('action_id', '')}:{status}")

    action_states = {row.get("action_id", ""): row.get("status", "") for row in actions}
    sample_actions = {"priority_process_transactions", "priority_sample_validation"}
    failure_states = {"PARTIAL", "DENIED", "UNSUPPORTED", "CHANGED_DURING_READ", "INTERFERED", "ERROR", "ABORTED"}
    bounded_states = {"BOUNDED_TIME", "BOUNDED_COUNT", "BOUNDED_BYTES"}
    core_rows = [row for row in actions if row.get("impact") in {"blocking", "core-gap"}]
    core_statuses = [row.get("status", "MISSING") for row in core_rows]
    mandatory_actions = {
        "precheck_identity", "precheck_capabilities", "core_network_proc", "core_proc_snapshot",
        "priority_process_transactions", "kernel_baseline", "accounts_baseline", "persistence_baseline",
        "logs_baseline", "home_coverage", "filesystem_roots", "evidence_file_preservation",
        "priority_sample_validation", "preseal_validation",
    }
    missing_mandatory = sorted(mandatory_actions - set(action_states))
    for action_id in missing_mandatory:
        result.add("ERROR", "INV_MANDATORY_ACTION_MISSING", action_id)
    if missing_mandatory or any(status in failure_states or status == "MISSING" for status in core_statuses):
        result.acquisition_state = "INCOMPLETE"
    elif any(status in bounded_states for status in core_statuses):
        result.acquisition_state = "BOUNDED"
    else:
        result.acquisition_state = "COMPLETE"
    volatile_statuses = [action_states.get("core_proc_snapshot", "MISSING"), action_states.get("core_network_proc", "MISSING")]
    if all(status == "SUCCESS" for status in volatile_statuses):
        result.volatile_state = "COMPLETE"
    elif all(status == "SUCCESS" or status in bounded_states for status in volatile_statuses) and any(
        status in bounded_states for status in volatile_statuses
    ):
        result.volatile_state = "BOUNDED"
    else:
        result.volatile_state = "INCOMPLETE"
    sample_statuses = [action_states.get(name, "MISSING") for name in sample_actions]
    sample_rows_incomplete = any(
        row.get("copy_state") in {
            "MISSING", "DENIED", "COPY_ERROR", "INTERFERED", "CHANGED_DURING_READ", "ERROR"
        }
        or row.get("completeness") not in {"FULL", "NONE"}
        for row in samples
    )
    sample_rows_bounded = any(
        row.get("copy_state") in {"BOUNDED_BYTES", "BOUNDED_TIME", "BOUNDED_COUNT"}
        for row in samples
    )
    if preservation_incomplete or sample_rows_incomplete or any(status in failure_states or status == "MISSING" for status in sample_statuses):
        result.sample_state = "INCOMPLETE"
    elif preservation_bounded or sample_rows_bounded or any(status in bounded_states for status in sample_statuses):
        result.sample_state = "BOUNDED"
    elif requirements:
        result.sample_state = "COMPLETE"
    else:
        result.sample_state = "NOT_REQUESTED"

    if source.exists("00_case/action_events.tsv"):
        events = _dict_rows(source, "00_case/action_events.tsv")
        final_by_action = {row.get("action_id", "") for row in events if row.get("event") == "FINISHED"}
        started = {row.get("action_id", "") for row in events if row.get("event") == "STARTED"}
        for action_id in sorted(started - final_by_action):
            result.add("ERROR", "INV_ACTION_ABORTED_UNCLOSED", action_id)

    if source.exists("00_case/evidence_integrity_state.json"):
        try:
            state = json.loads(source.read_text("00_case/evidence_integrity_state.json"))
            result.counts["declared_tier_a"] = int(state.get("sample_summary", {}).get("tier_a", 0))
        except Exception as exc:
            result.add("ERROR", "INTEGRITY_STATE_INVALID", str(exc))
    else:
            result.add("ERROR", "INTEGRITY_STATE_MISSING", "00_case/evidence_integrity_state.json", "seal")
    result.host_advisory_state = "FAILED" if any(
        item["severity"] == "ERROR" and item.get("domain") == "analysis" for item in result.issues
    ) else "VALID"


def validate_v14(source: EvidenceSource, result: ValidationResult) -> None:
    result.format = "v14-compat"
    result.schema_version = "14.x"
    handles = _dict_rows(source, "00_meta/process_executable_handles.tsv")
    executable_objects = _dict_rows(source, "00_meta/objects/executables.tsv")
    bindings = _dict_rows(source, "00_meta/process_executable_bindings.tsv")
    active = _dict_rows(source, "07_integrity/active_executables.tsv")
    stable_hashed = [
        row for row in handles
        if row.get("identity_stable") == "1"
        and len(row.get("sha256", "")) == 64
    ]
    object_keys = {
        (row.get("dev", ""), row.get("inode", ""), row.get("size", ""), row.get("sha256", "").lower())
        for row in stable_hashed
    }
    result.counts.update(
        raw_executable_handles=len(handles),
        stable_hashed_handles=len(stable_hashed),
        recoverable_content_objects=len(object_keys),
        declared_executable_objects=len(executable_objects),
        declared_process_bindings=len(bindings),
        declared_active_executables=len(active),
    )
    if stable_hashed and not executable_objects:
        result.add(
            "ERROR",
            "V14_SILENT_EXECUTABLE_DERIVATION_FAILURE",
            f"{len(stable_hashed)} stable hashed handles and {len(object_keys)} recoverable objects, but declared object table is empty",
        )
    if stable_hashed and not bindings:
        result.add(
            "ERROR",
            "V14_SILENT_BINDING_DERIVATION_FAILURE",
            "stable hashed executable handles exist but process binding table is empty",
        )
    if handles and not active:
        result.add(
            "WARNING",
            "V14_ACTIVE_EXECUTABLE_SUMMARY_EMPTY",
            "raw executable handles exist but active executable summary is empty",
        )
    result.acquisition_state = "UNKNOWN"
    result.volatile_state = "UNKNOWN"
    result.sample_state = "UNKNOWN"
    result.host_advisory_state = "FAILED" if result.has_errors else "PARTIAL"


def verify_source(path: Path, receipt: Path | None = None) -> ValidationResult:
    result = ValidationResult(source=str(path))
    if path.is_file():
        result.archive_sha256 = sha256_path(path)
    with EvidenceSource(path) as source:
        result.issues.extend(source.inspection.issues)
        result.counts["archive_members"] = source.inspection.member_count
        result.counts["archive_regular_files"] = source.inspection.regular_file_count
        result.counts["archive_links_ignored"] = source.inspection.link_count
        for code, count in sorted(source.inspection.link_target_classes.items()):
            result.counts[f"archive_link_{code.lower()}"] = count
        fmt = identify_format(source)
        if fmt == "v15":
            validate_v15(source, result)
        elif fmt == "v14":
            validate_v14(source, result)
        else:
            result.add("ERROR", "UNKNOWN_EVIDENCE_FORMAT", "no supported schema marker found", "schema")
        validate_manifest(source, result)

    if receipt is not None:
        try:
            data = json.loads(receipt.read_text(encoding="utf-8"))
            expected = str(data.get("archive_sha256", "")).lower()
            if result.archive_sha256 and expected == result.archive_sha256:
                result.transport_state = "VERIFIED"
            else:
                result.transport_state = "INVALID"
                result.add("ERROR", "RECEIPT_HASH_MISMATCH", str(receipt), "transport")
        except Exception as exc:
            result.transport_state = "INVALID"
            result.add("ERROR", "RECEIPT_INVALID", str(exc), "transport")

    if path.is_dir():
        result.seal_state = "UNSEALED" if result.manifest_valid and not result.unsafe_for_analysis else "INVALID"
    else:
        result.seal_state = "SEALED" if result.manifest_valid and not result.unsafe_for_analysis else "INVALID"
    analysis_errors = any(item["severity"] == "ERROR" and item.get("domain") == "analysis" for item in result.issues)
    if result.unsafe_for_analysis or result.transport_state == "INVALID":
        result.disposition = "REJECT_OR_MANUAL_SALVAGE"
        result.offline_analysis_state = "FAILED"
    elif path.is_dir():
        result.disposition = "DIRECTORY_ONLY_UNSEALED"
        result.offline_analysis_state = "PARTIAL" if analysis_errors else "VALID"
    elif analysis_errors or result.acquisition_state in {"INCOMPLETE", "ABORTED"} or result.sample_state == "INCOMPLETE" or result.host_advisory_state == "FAILED":
        result.disposition = "ANALYZE_WITH_GAPS"
        result.offline_analysis_state = "PARTIAL"
    else:
        result.disposition = "READY_FOR_ANALYSIS"
        result.offline_analysis_state = "VALID"
    return result


def initialize_sqlite(path: Path) -> sqlite3.Connection:
    connection = sqlite3.connect(path)
    connection.executescript(
        """
        PRAGMA foreign_keys=ON;
        CREATE TABLE collections(
          collection_key INTEGER PRIMARY KEY,
          source TEXT NOT NULL,
          format TEXT NOT NULL,
          schema_version TEXT NOT NULL,
          release_id TEXT NOT NULL,
          seal_state TEXT NOT NULL,
          transport_state TEXT NOT NULL
        );
        CREATE TABLE processes(
          process_id TEXT PRIMARY KEY,
          snapshot_id TEXT,
          boot_id TEXT,
          pid INTEGER,
          start_ticks INTEGER,
          identity_state TEXT,
          raw_ref TEXT
        );
        CREATE TABLE content_objects(
          sha256 TEXT PRIMARY KEY,
          bytes INTEGER,
          completeness TEXT NOT NULL,
          package_ref TEXT
        );
        CREATE TABLE executable_bindings(
          binding_id TEXT PRIMARY KEY,
          process_id TEXT NOT NULL,
          object_kind TEXT NOT NULL,
          sha256 TEXT,
          identity_state TEXT,
          FOREIGN KEY(process_id) REFERENCES processes(process_id),
          FOREIGN KEY(sha256) REFERENCES content_objects(sha256)
        );
        CREATE TABLE validation_issues(
          issue_id INTEGER PRIMARY KEY,
          severity TEXT NOT NULL,
          code TEXT NOT NULL,
          message TEXT NOT NULL
        );
        """
    )
    return connection


def analyze_to_directory(source_path: Path, output: Path, result: ValidationResult) -> None:
    output.mkdir(parents=True, exist_ok=False)
    (output / "reports").mkdir()
    (output / "normalized").mkdir()
    (output / "validation.json").write_text(
        json.dumps(result.as_dict(), ensure_ascii=False, indent=2), encoding="utf-8"
    )
    db = initialize_sqlite(output / "case.sqlite")
    db.execute(
        "INSERT INTO collections(source,format,schema_version,release_id,seal_state,transport_state) VALUES(?,?,?,?,?,?)",
        (str(source_path), result.format, result.schema_version, result.release_id, result.seal_state, result.transport_state),
    )
    for issue in result.issues:
        db.execute(
            "INSERT INTO validation_issues(severity,code,message) VALUES(?,?,?)",
            (issue["severity"], issue["code"], issue["message"]),
        )

    with EvidenceSource(source_path) as source:
        if result.format == "v15":
            for row in _dict_rows(source, "01_raw/volatile/process_observations.tsv"):
                process_id = f"{row.get('boot_id', '')}_{row.get('pid', '')}_{row.get('start_ticks_pre', '')}"
                db.execute(
                    "INSERT OR IGNORE INTO processes VALUES(?,?,?,?,?,?,?)",
                    (
                        process_id,
                        row.get("snapshot_id"),
                        row.get("boot_id"),
                        int(row.get("pid") or 0),
                        int(row.get("start_ticks_pre") or 0),
                        row.get("identity_state"),
                        row.get("raw_dir_ref"),
                    ),
                )
            samples = _dict_rows(source, "03_samples/sample_sources.tsv")
            for row in samples:
                digest = row.get("sha256", "").lower()
                if row.get("completeness") == "FULL" and len(digest) == 64:
                    db.execute(
                        "INSERT OR IGNORE INTO content_objects VALUES(?,?,?,?)",
                        (digest, int(row.get("bytes") or 0), "FULL", f"03_samples/sha256/{digest}.bin"),
                    )
            for row in _dict_rows(source, "03_samples/content_bindings.tsv"):
                db.execute(
                    "INSERT OR IGNORE INTO executable_bindings VALUES(?,?,?,?,?)",
                    (
                        row.get("binding_id"), row.get("process_id"), row.get("object_kind"),
                        row.get("sha256") or None, row.get("identity_state"),
                    ),
                )
        elif result.format == "v14-compat":
            for row in _dict_rows(source, "00_meta/process_executable_handles.tsv"):
                process_id = row.get("process_id", "")
                if not process_id:
                    continue
                db.execute(
                    "INSERT OR IGNORE INTO processes VALUES(?,?,?,?,?,?,?)",
                    (
                        process_id, row.get("snapshot_id"), row.get("boot_id"), int(row.get("pid") or 0),
                        int(row.get("start_ticks") or 0), "STABLE" if row.get("identity_stable") == "1" else "CHANGED",
                        row.get("evidence"),
                    ),
                )
                digest = row.get("sha256", "").lower()
                if len(digest) == 64:
                    db.execute(
                        "INSERT OR IGNORE INTO content_objects VALUES(?,?,?,?)",
                        (digest, int(row.get("size") or 0), "FULL_HASH_OBSERVED", row.get("sample_destination")),
                    )
                    binding_id = hashlib.sha256(
                        f"{process_id}\0{row.get('snapshot_id','')}\0{digest}".encode()
                    ).hexdigest()
                    db.execute(
                        "INSERT OR IGNORE INTO executable_bindings VALUES(?,?,?,?,?)",
                        (binding_id, process_id, "MAIN_EXE", digest, "STABLE"),
                    )
    db.commit()
    db.close()

    lines = [
        "# Linux IR 离线分析摘要",
        "",
        f"- 证据源：`{source_path}`",
        f"- 格式：`{result.format}`",
        f"- seal：`{result.seal_state}`",
        f"- disposition：`{result.disposition}`",
        f"- acquisition：`{result.acquisition_state}`",
        f"- samples：`{result.sample_state}`",
        f"- host advisory：`{result.host_advisory_state}`",
        f"- 错误数：`{sum(i['severity']=='ERROR' for i in result.issues)}`",
        f"- 警告数：`{sum(i['severity']=='WARNING' for i in result.issues)}`",
        "",
        "## 关键计数",
        "",
    ]
    lines.extend(f"- {key}: `{value}`" for key, value in sorted(result.counts.items()))
    if result.issues:
        lines += ["", "## 验证问题", ""]
        lines.extend(f"- [{item['severity']}] {item['code']}: {item['message']}" for item in result.issues)
    (output / "reports" / "summary.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
