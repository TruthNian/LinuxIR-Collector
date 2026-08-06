# Changelog

## 0.1.3 - 2026-08-06

Stable acquisition-first release for portable Linux incident response.

- Added provider-aware strong/weak/locator-only file identity with no-`stat` fallbacks.
- Preserved process executables, logs, persistence files and samples on BusyBox-class systems.
- Added functional tar/gzip, metadata, network-command and action-isolation probes.
- Added trusted reference time, clock-skew evidence and reference-based package/log windows.
- Added mount roles for rootfs, transient tmpfs and virtual filesystems.
- Added `.ash_history`, tab-safe active UID parsing and auditable home-scope decisions.
- Made log and persistence HEAD/TAIL acquisition obey exact byte limits.
- Deduplicated only successfully captured strong-identity persistence source aliases; object content is never reused solely from metadata.
- Added analyzer warnings for clock skew, weak main-executable identities and weak-identity samples.
- Propagated source identity changes through account, kernel, container and log acquisition instead of reporting changed files as clean successes.
- Validated process raw bundles before publication and retained the displaced loose originals in an external recovery tree until trusted workstation verification succeeds.
- Bounded manifest and archive finalization, added a functional OpenSSL SHA-256 fallback and preserved GNU-compatible manifest escaping for unusual filenames.
- Made the evidence budget an active acquisition boundary: bounded commands and raw copies clamp to both remaining package budget and filesystem space above the finalization reserve, persistence/process compaction receive the same remaining envelope, and post-action violations stop further evidence expansion instead of being reported as success.
- Made action watchdogs fail closed when `sleep` is missing, replaced or fails after validation, with process-tree/process-group cleanup and explicit `ERROR/126` evidence.
- Raised the trusted analyzer's finite archive/member limits to cover the collector's public extended envelope, including the inner process bundle, while retaining path, size, member-count and compression-ratio defenses.
- Removed repeated host-tool hashing; tool inventory now records provider-aware object identity while cryptographic hashes remain at sample, seal and transfer trust boundaries.
- Fixed the public per-root timeout so it reaches both home and filesystem metadata walks.
- Deprecated `--no-host-advisory` as a non-reducing compatibility flag; it can no longer hide actual advisory state or suppress evidence acquisition.
- Normalized CRLF IOC lists for matching while retaining the operator-supplied file byte-for-byte.
- Prevented repeat collections from recursively re-preserving complete prior LinuxIR evidence packages: a directory-independent control-plane, manifest, file-set, owner and identity check records verified derived roots and fails open for forged or changed packages.
- Made historical-evidence suppression fail open when provenance registration or suppression-state publication cannot be committed; a package is suppressible only after an auditable ledger decision exists.
- Batched filesystem candidate helper arguments to reduce process-launch overhead on large transient trees while preserving NUL-safe path handling and per-root quotas.
- Validated on openEuler 22.03 and Buildroot 2019.02 / BusyBox 1.29.3.

Product release `0.1.3` retains evidence schema and collector/analyzer API version `15.3`.

## 0.1.2 - 2026-08-05

First formal stable baseline of the acquisition-first Linux incident-response collector.

- Preserves volatile process, network, FD, executable and mapped-file evidence with bounded transactions.
- Discovers and preserves structurally suspicious files without requiring a matching IOC.
- Covers accounts, persistence, logs, home directories, local data mounts, containers and kernel state under explicit budgets.
- Records requirement, attempt, terminal result and evidence-gap state.
- Adds trusted offline archive validation, normalized analysis output and safe sample export.

Product release `0.1.2` retains evidence schema and collector/analyzer API version `15.2`.
