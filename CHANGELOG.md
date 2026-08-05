# Changelog

## 0.1.2 - 2026-08-05

First formal stable baseline of the acquisition-first Linux incident-response collector.

- Preserves volatile process, network, FD, executable and mapped-file evidence with bounded transactions.
- Discovers and preserves structurally suspicious files without requiring a matching IOC.
- Covers accounts, persistence, logs, home directories, local data mounts, containers and kernel state under explicit time, count and byte budgets.
- Records requirement, attempt, terminal result and evidence-gap state instead of treating exit code or empty output as proof of success.
- Adds trusted offline archive validation, normalized analysis output and safe sample export.
- Validated on real Ubuntu hosts, including a large data disk, a compromised deleted executable, and both IOC-free and `--ioc-file` collection paths.

Product release `0.1.2` retains evidence schema and collector/analyzer API version `15.2`.
