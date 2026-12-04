# Reusable Rocq → Lean workflow

The reusable entry point is `.github/workflows/rocq-to-lean.yml`.
Every run step uses PowerShell 7 (`defaults.run.shell: pwsh`) on Linux.
Nix supplies the pinned Rocq/OCaml/Lean toolchain from `vendor/rocq2lean/flake.lock`.
No unpinned translator clone occurs in CI.

## Call from another GitHub Actions workflow

```yaml
jobs:
  migrate:
    uses: ./.github/workflows/rocq-to-lean.yml
    with:
      source_directory: upstream/source/artifact
      source_files: 'RxTCoreECSfull.v;RxTCoreECSdeep.v'
      git_object_format: sha256
      verify_equivalence: true
```

To reuse in a different repository, vendor the translator and supply source files
in `source_directory`, or customize source acquisition. Choose `git_object_format`
`sha1` when using a normal SHA-1 repository.

## Run locally (PowerShell 7)

```powershell
$flake = 'path:' + (Resolve-Path ./vendor/rocq2lean).Path
nix develop --accept-flake-config $flake --command pwsh -NoProfile -File ./tools/translate.ps1 -SourceDirectory upstream/source/artifact -SourceFiles 'RxTCoreECSfull.v;RxTCoreECSdeep.v'
```

The driver is strict by default and rejects unknown references, omitted
declarations, proof holes, and unapproved axioms. The independent equivalence
verification stage still requires ECS-specific correspondence certificates.
The publisher's PDF currently returns HTTP 403, but it is not a logical
prerequisite for reproducing the publicly published source artifact.

## Imported dependency closure

`tools/resolve-dependencies.ps1` repeatedly reads the translator's unresolved kernel globals and invokes the vendored extractor using `--dependency-roots`. It adds the **actual checked Rocq declarations**, not synthesized axioms or manually written equivalences. The process is capped at three rounds and 256 imported roots, saves its manifests and JSON under `migration/dependencies/`, and leaves nonzero unresolved counts visible to the strict Lean gate. Loaded Rocq dependencies are not, by themselves, proof of Rocq–Lean semantic correspondence.
