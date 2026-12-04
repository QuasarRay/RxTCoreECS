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
  "$CERT/lean.out" \
  "$CERT/scores.json"; do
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

# The upstream verifier selects obligations from scores.json. Without it,
# verification can silently skip all ECS-specific proof/checker modules.
# Validate the set against actual checked source files before cloning lf-lean.
python3 - "$CERT/scores.json" "$CERT/theories" <<'PY'
import json
import pathlib
import re
import sys

manifest = pathlib.Path(sys.argv[1])
theories = pathlib.Path(sys.argv[2])
try:
    scores = json.loads(manifest.read_text())
    if not isinstance(scores, dict) or not scores:
        raise ValueError("expected a nonempty object mapping obligation names to 1.0")
    for name, score in scores.items():
        if not isinstance(name, str) or re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name) is None:
            raise ValueError(f"invalid proof module name: {name!r}")
        if type(score) not in (int, float) or score != 1:
            raise ValueError(f"{name}: obligation must be marked 1.0 only after proof checking")
        for family in ("Isomorphisms", "Checker"):
            if not (theories / family / (name + ".v")).is_file():
                raise ValueError(f"{name}: missing {family} proof/checker module")
except (OSError, ValueError, json.JSONDecodeError) as error:
    print(f"BLOCKED: Invalid ECS score manifest: {error}", file=sys.stderr)
    sys.exit(5)
PY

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
cp "$CERT/scores.json" "$RESULT/scores.json"
cp "$CERT/theories/Isomorphisms/"*.v "$RESULT/theories/Isomorphisms/"
cp "$CERT/theories/Checker/"*.v "$RESULT/theories/Checker/"
mkdir -p "$WORKSPACE/migration/logs"
cd "$TARGET"
# Never substitute the bundled reference Lean export: verify the current translation.
./scripts/verify.sh --error-on-export-diff --no-use-reference-out result-ecs \
  | tee "$WORKSPACE/migration/logs/lf-lean.log"
echo "lf-lean verifier exited successfully; review axiom dependencies and ECS correspondence."
