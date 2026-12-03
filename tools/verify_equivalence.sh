#!/usr/bin/env bash
# An lf-lean result is valid only when ECS-specific Rocq isomorphism proofs compile.
set -euo pipefail

WORKSPACE="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="$WORKSPACE/vendor/lf-lean"
CERT="$WORKSPACE/equivalence"
TRANSLATION="$WORKSPACE/migration/All.lean"
RESULT="$TARGET/results/result-ecs"

if [ ! -s "$TRANSLATION" ]; then
  echo "BLOCKED: No generated Lean translation to verify." >&2
  exit 2
fi
# Do not use the published Software Foundations benchmark's original theory or certificates.
for file in \
  "$CERT/theories/Original.v" \
  "$CERT/theories/Interface.v" \
  "$CERT/export_definitions.txt" \
  "$CERT/lean.out"; do
  if [ ! -s "$file" ]; then
    echo "BLOCKED: Missing ECS-specific lf-lean evidence: $file" >&2
    exit 3
  fi
done
if ! find "$CERT/theories/Isomorphisms" -name '*.v' -type f -print -quit | grep -q .; then
  echo "BLOCKED: Missing ECS-specific isomorphism proofs." >&2
  exit 4
fi
if ! find "$CERT/theories/Checker" -name '*.v' -type f -print -quit | grep -q .; then
  echo "BLOCKED: Missing ECS-specific checker modules." >&2
  exit 4
fi

if grep -R -nE '\bAdmitted\.|\badmit\b|Axiom proof_admitted' "$CERT/theories"; then
  echo "BLOCKED: Unproved assertions in ECS equivalence checker." >&2
  exit 5
fi

git clone --depth 1 https://github.com/theorem-labs/lf-lean.git "$TARGET"
cp "$CERT/theories/Original.v" "$TARGET/theories/Original.v"
cp "$CERT/theories/Interface.v" "$TARGET/theories/Interface.v"
cp -R "$CERT/theories/Isomorphisms/." "$TARGET/theories/Isomorphisms/"
mkdir -p "$RESULT/theories/Isomorphisms" "$RESULT/theories/Checker"
cp "$TRANSLATION" "$RESULT/solution.lean"
cp "$CERT/lean.out" "$RESULT/lean.out"
cp "$CERT/export_definitions.txt" "$RESULT/export_definitions.txt"
cp "$CERT/theories/Isomorphisms/"*.v "$RESULT/theories/Isomorphisms/"
cp "$CERT/theories/Checker/"*.v "$RESULT/theories/Checker/"
mkdir -p "$WORKSPACE/migration/logs"
cd "$TARGET"
# Never substitute the bundled reference Lean export: verify the current translation.
./scripts/verify.sh --error-on-export-diff --no-use-reference-out result-ecs \
  | tee "$WORKSPACE/migration/logs/lf-lean.log"
echo "lf-lean verifier exited successfully; review axiom dependencies and ECS correspondence."
