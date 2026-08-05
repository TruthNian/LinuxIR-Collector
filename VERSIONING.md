# Versioning and reproducibility

Product releases and evidence-protocol versions are independent:

- current product release: `linux-ir-v0.1.2` / Git tag `v0.1.2`;
- stability: `stable`;
- evidence schema, collector API and analyzer API: `15.2`.

`RELEASE` is the single authority for the product release, artifact name, protocol versions and stability. Analyzer constants, embedded schema and generated build metadata must match it. Active policy identifiers retain the `v15.2` protocol suffix.

## Identity that affects a decision

- The Git commit and annotated tag identify the reviewed source tree.
- `dist/release_manifest.json` records one SHA-256 and byte count for the final generated collector. This answers whether two deployed scripts are byte-for-byte the same release artifact.
- Evidence-package metadata records the exact collection command. The executed collector must be retained with the case or be retrievable from the controlled release store.
- Samples and sealed evidence use content hashes where identity, deduplication, cross-host correlation or copy integrity depends on them.

## Deliberate non-requirements

- Do not manually duplicate the same collector hash across documentation.
- Do not repeatedly hash the same unchanged object without a new trust or transfer boundary.
- Do not require separate source-tree, analyzer and schema hashes when the immutable Git commit/tag already identifies those bytes.
- Do not interpret a matching hash as proof that content is benign or malicious.

The release manifest is generated, not hand-edited. The same release ID must never refer to different collector bytes.
