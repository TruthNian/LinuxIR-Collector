# Versioning and reproducibility

The collector, analyzer, schema, and build output must describe one immutable build.

Every release build must record:

- release/tag;
- source-tree SHA-256;
- Git commit;
- collector SHA-256 and byte count;
- analyzer and schema hashes;
- build tool/runtime versions;
- the exact command line used for collection.

The exact executed collector must be retained with each evidence package or in a controlled artifact store. A release name alone is not sufficient: the same release name must never identify multiple different script bytes.

Current migration baseline:

- `RELEASE`: `linux-ir-v15.2.0-dev.1`;
- current generated collector: SHA-256 `0f6a9e082fe7b93a52ca766e65402f16d7d031c4b034b0a4457bb7efb40bb216`;
- stability: candidate, not stable.

Release metadata, analyzer constants and active policy identifiers must match `RELEASE`; duplicated inactive policy files are not permitted.
