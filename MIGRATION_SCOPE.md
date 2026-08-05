# Linux IR Collector repository scope

This repository is the source-only engineering home for the Linux incident-response collector.

Included:

- collector source modules;
- the offline analyzer source;
- schemas and action contracts;
- build/release source;
- small test source files and fixtures;
- README and release metadata.

Excluded by design:

- incident archives and raw host evidence;
- malware samples and rootfs copies;
- authentication/history logs;
- student/asset ownership information;
- private keys, tokens, passwords, and internal reports;
- generated test output and large fixture packages.

Evidence is linked by case ID, archive SHA-256, and an external controlled-storage reference. It is not stored in this repository.

This repository was created from the `linux_ir_v15` working tree on 2026-08-05. The source tree still contains historical v15.0 artifacts; those are tracked as migration findings and must be cleaned before a stable release.
