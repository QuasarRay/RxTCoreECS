# ECS-specific equivalence certificates

The published [lf-lean](https://github.com/theorem-labs/lf-lean) repository is a **Software Foundations benchmark**, not a generic `rocq2lean --verify` command.

The migration workflow fails closed until an independently reviewed Rocq correspondence development exists for **these exact ECS sources**. Do not copy the benchmark's `Original.v` or isomorphism certificates and call the ECS translation verified.

## Required files

- `equivalence/theories/Original.v`: original, successfully checked ECS Rocq declarations, not the Software Foundations sample.
- `equivalence/theories/Interface.v`: complete ECS equivalence obligations, including dependencies.
- `equivalence/theories/Isomorphisms/*.v`: checked ECS-specific isomorphism proofs.
- `equivalence/theories/Checker/*.v`: checker modules that reference every required proof obligation.
- `equivalence/export_definitions.txt`: the ECS Lean declarations selected for export.
- `equivalence/lean.out`: expected `lean4export` output **from the same current Lean translation**, not a benchmark fixture.
- `equivalence/scores.json`: nonempty mapping of proof module names to completed obligations, with a matching `.v` file in both `Isomorphisms/` and `Checker/` for every entry.

`tools/verify_equivalence.sh` uses the public lf-lean checking script with `--error-on-export-diff --no-use-reference-out`. A successful Lean build alone is never reported as semantic verification.

## Known incompatibilities requiring real repair

1. `rocq2lean` supports only a subset of kernel terms and may leave missing definitions, unmapped axioms, universe differences, or proof holes.
2. The lf-lean Docker image pins its own Lean and Rocq environments. Generated Lean and the ECS original must be compatible with that target before proof checking.
3. Proofs of function/type correspondence do not automatically migrate all source proofs or establish that a separately developed ECS implementation refines this model.
4. `lf-lean` verification requires genuinely ECS-specific correspondence proofs; the public project supplies no automated generator for them.
5. The published Zenodo record ID and publisher PDF accessibility are checked by CI, and downloads fail rather than silently substituting other documents.

Until all required proofs check without unsound assumptions, the status remains **NOT VERIFIED**.
