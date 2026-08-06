# Versioning and reproducibility

Current stable line:

- product release ID: `linux-ir-v0.1.3`;
- stability: `stable`;
- evidence schema, collector API and analyzer API: `15.3`;
- branch/tag: `main` / `v0.1.3`.

The next development changes must start from `main` and use a new development
release ID rather than changing the bytes referred to by `v0.1.3`.

Stable baseline:

- Git tag `v0.1.2` and artifact `collect_linux_ir_universal_0.1.2.sh` are immutable;
- `0.1.2` uses schema/API `15.2`;
- development work must never rewrite the tag or reuse its release ID for different bytes.

`RELEASE` is the authority for product version, artifact name, protocol versions and stability.
`schemas/schema_manifest.json`, analyzer constants, embedded schema and generated release metadata must match it.

## Identity that affects a decision

- Git commit/tag identifies the reviewed source tree.
- `dist/release_manifest.json` records one SHA-256 and byte count for the final generated collector.
- The collector image is hashed when pinning the worker because exact executable bytes affect action isolation.
- Samples and sealed evidence use content Hash where identity, copy integrity or transfer integrity depends on it.

## Deliberate non-requirements

- Do not duplicate the same collector Hash throughout documentation.
- Do not repeatedly hash an unchanged object without a new trust or transfer boundary.
- Do not hash persistence objects merely to optimize alias handling.
- Do not interpret matching Hashes as proof of benign or malicious behavior.

The release manifest is generated, not hand-edited. A release ID must never refer to different collector bytes.
