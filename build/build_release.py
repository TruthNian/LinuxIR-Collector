#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "dist" / "release_manifest.json"
ORDER = [
    "collector/core/common.sh",
    "collector/core/policy.sh",
    "collector/core/budget.sh",
    "collector/core/action_runner.sh",
    "collector/core/status.sh",
    "collector/modules/precheck.sh",
    "collector/modules/network.sh",
    "collector/modules/volatile.sh",
    "collector/modules/samples.sh",
    "collector/modules/transactions.sh",
    "collector/modules/kernel.sh",
    "collector/modules/accounts.sh",
    "collector/modules/persistence.sh",
    "collector/modules/logs.sh",
    "collector/modules/filesystem.sh",
    "collector/modules/file_preservation.sh",
    "collector/modules/container_evidence.sh",
    "collector/modules/containers.sh",
    "collector/modules/finalize.sh",
    "collector/main.sh",
]


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> int:
    release = dict(
        line.split("=", 1)
        for line in (ROOT / "RELEASE").read_text(encoding="utf-8").splitlines()
        if line and not line.startswith("#")
    )
    artifact_name = release["artifact_name"]
    if Path(artifact_name).name != artifact_name or not artifact_name.endswith(".sh"):
        raise ValueError("artifact_name must be a plain .sh filename")
    output = ROOT / "dist" / artifact_name
    source_records = []
    body = [
        "#!/bin/sh\n",
        "# GENERATED FILE - DO NOT EDIT.\n",
        f"# release_id={release['release_id']} product={release['product_version']} schema={release['schema_version']}\n",
        f"IR_RELEASE_ID='{release['release_id']}'\n",
        f"IR_SCHEMA_VERSION='{release['schema_version']}'\n",
        "IR_CAN_REEXEC_ACTION_WORKER='1'\n",
    ]
    for relative in ORDER:
        path = ROOT / relative
        data = path.read_bytes().replace(b"\r\n", b"\n")
        # The immutable Git tag identifies source-module bytes. Hash only the
        # final deployed collector, where byte identity changes a decision.
        source_records.append({"path": relative, "bytes": len(data)})
        text = data.decode("utf-8")
        if text.startswith("#!"):
            text = text.split("\n", 1)[1]
        body.extend([f"\n# BEGIN {relative}\n", text, f"\n# END {relative}\n"])
    payload = "".join(body).encode("utf-8")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(payload)
    try:
        os.chmod(output, 0o755)
    except OSError:
        pass
    manifest = {
        "release_id": release["release_id"],
        "product_version": release["product_version"],
        "stability": release["stability"],
        "schema_version": release["schema_version"],
        "collector_api": release["collector_api"],
        "analyzer_api": release["analyzer_api"],
        "collector": {
            "path": output.name,
            "sha256": sha256(payload),
            "bytes": len(payload),
            "source_order": source_records,
        },
        "trusted_analyzer_entrypoint": "analyzer/ir_analyze.py",
        "build_environment_required": "Python standard library only",
    }
    MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(output)
    print(manifest["collector"]["sha256"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
