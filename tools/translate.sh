#!/usr/bin/env bash
# Run from the rocq2lean Nix shell. Every unverified or untranslated declaration is a failure.
set -euo pipefail

WORKSPACE="$(cd "$(dirname "$0")/.." && pwd)"
TRANSLATOR="$WORKSPACE/vendor/rocq2lean"
SOURCE="$WORKSPACE/upstream/source"
OUT="$WORKSPACE/migration"
mkdir -p "$OUT/json" "$OUT/logs"
cd "$TRANSLATOR"

dune build --root extractor
lake build rocq2lean
EXTRACT="$TRANSLATOR/extractor/_build/default/bin/main.exe"
TRANSLATE="$TRANSLATOR/.lake/build/bin/rocq2lean"

# The official Makefile compiles full before deep, then the audit-only CheckAxioms.
ARTIFACT_DIR="$SOURCE/artifact"
if [ ! -f "$ARTIFACT_DIR/Makefile" ]; then
  echo "BLOCKED: Official Rocq artifact Makefile was not found." >&2
  exit 2
fi
make -C "$ARTIFACT_DIR" check-no-holes
if ! make -C "$ARTIFACT_DIR" all > "$OUT/logs/rocq-build.log" 2>&1; then
  echo "BLOCKED: Original Rocq development failed to build." >&2
  tail -n 60 "$OUT/logs/rocq-build.log" >&2
  exit 2
fi
if ! make -C "$ARTIFACT_DIR" validate > "$OUT/logs/rocq-kernel.log" 2>&1; then
  echo "BLOCKED: Rocq independent kernel check failed." >&2
  tail -n 60 "$OUT/logs/rocq-kernel.log" >&2
  exit 2
fi

# CheckAxioms contains only Print Assumptions; it is not part of the executable ECS model.
SOURCES=("$ARTIFACT_DIR/RxTCoreECSfull.v" "$ARTIFACT_DIR/RxTCoreECSdeep.v")
for source in "${SOURCES[@]}"; do
  test -s "$source" || { echo "BLOCKED: Missing $source" >&2; exit 2; }
done
printf '%s\n' "${SOURCES[@]}" > "$OUT/sources.txt"

INPUTS=()
FAILED=0
for src in "${SOURCES[@]}"; do
  name="$(basename "$src" .v)"
  out="$OUT/json/$name.json"
  echo "== Extracting $src"
  if ( cd "$ARTIFACT_DIR" && "$EXTRACT" -- "$src" "$out" ) > "$OUT/logs/$name.extract.log" 2>&1; then
    INPUTS+=("$out")
  else
    echo "BLOCKED: Rocq extraction failed for $src" >&2
    tail -n 40 "$OUT/logs/$name.extract.log" >&2
    FAILED=1
  fi
done

if [ "$FAILED" -ne 0 ]; then
  echo "BLOCKED: resolve Rocq version, dependencies, and source compilation before translation." >&2
  exit 3
fi

if [ "${#INPUTS[@]}" -eq 1 ]; then
  "$TRANSLATE" "${INPUTS[0]}" "$OUT/All.lean" > "$OUT/logs/translate.log" 2>&1
else
  "$TRANSLATE" --join "$OUT/All.lean" "${INPUTS[@]}" > "$OUT/logs/translate.log" 2>&1
fi

if ! lake env lean "$OUT/All.lean" > "$OUT/logs/lean.log" 2>&1; then
  echo "BLOCKED: Lean elaboration failed." >&2
  tail -n 70 "$OUT/logs/lean.log" >&2
  exit 4
fi

if grep -nE 'ROCQ2LEAN-UNTRANSLATED|ROCQ2LEAN-ASSUMED|(^|[[:space:]])sorry([[:space:]]|$)|^[[:space:]]*axiom[[:space:]]' "$OUT/All.lean" > "$OUT/logs/unverified-declarations.txt"; then
  echo "BLOCKED: translated source contains unresolved declarations/axioms." >&2
  head -n 60 "$OUT/logs/unverified-declarations.txt" >&2
  exit 5
fi

echo "TRANSLATION CHECK PASSED (not semantic equivalence verification)." | tee "$OUT/translation-status.txt"
