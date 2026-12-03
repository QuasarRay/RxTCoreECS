# RxTCoreECS migration workbench

This repository is the target for an experimental **Rocq → Lean 4** migration of the RxTCoreECS research artifact.

- Upstream article: https://doi.org/10.1145/3839467
- Upstream source record (to be verified by CI): https://zenodo.org/records/21942004
- Translator: https://github.com/scidonia/rocq2lean
- Equivalence-verification framework: https://github.com/theorem-labs/lf-lean

**Verification status: NOT VERIFIED.** Lean elaboration is not evidence that the Lean declarations are equivalent to the original Rocq semantics. The CI must fail until real ECS-specific isomorphism/checker proofs have been supplied and independently checked.

Migration automation and diagnostics will live on a development branch. No proof axioms, `sorry`, or unproved semantic mappings may be silently accepted as successful verification.
