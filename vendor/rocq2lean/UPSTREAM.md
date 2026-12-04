# Vendored rocq2lean

- Upstream: https://github.com/scidonia/rocq2lean
- Pinned upstream commit: `5322069fe03d921ccd2a3cc340f2cb9907c2be2e` (2026-10-24)
- License: Apache-2.0; retain `LICENSE` and `NOTICE`.
- All upstream source files, tests, and reproducible Nix files are vendored.
- Project-specific modifications live directly in this copy and are tested by `tests/run.sh`.

## Local changes

- Preserve Greek and Cyrillic letters in flattened Rocq identifiers; regression `tests/cases/unicode.v`.
- Do not substitute proof holes or translate unsupported dependencies as unchecked axioms.
