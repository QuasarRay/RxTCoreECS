#!/usr/bin/env bash
# Test only the lf-lean preflight. Never start Docker or clone the external verifier.
set -euo pipefail
repo="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/tools" "$tmp/migration" "$tmp/equivalence/theories/Isomorphisms" "$tmp/equivalence/theories/Checker" "$tmp/bin"
cp "$repo/tools/verify_equivalence.sh" "$tmp/tools/verify_equivalence.sh"
echo '-- fixture only' > "$tmp/migration/All.lean"
for f in Original.v Interface.v; do
  echo '(* fixture only *)' > "$tmp/equivalence/theories/$f"
done
printf 'Cell_iso\n' > "$tmp/equivalence/export_definitions.txt"
printf 'fixture export\n' > "$tmp/equivalence/lean.out"
echo '(* checker fixture *)' > "$tmp/equivalence/theories/Isomorphisms/Cell_iso.v"
echo '(* checker fixture *)' > "$tmp/equivalence/theories/Checker/Cell_iso.v"
printf '#!/bin/sh\necho "Unexpected git call" >&2\nexit 99\n' > "$tmp/bin/git"
chmod +x "$tmp/bin/git"
function must_block {
  local expected="$1"
  local output status
  status=0
  output="$(PATH="$tmp/bin:$PATH" bash "$tmp/tools/verify_equivalence.sh" 2>&1)" || status=$?
  if [ "$status" -eq 0 ] || ! grep -Fq "$expected" <<< "$output"; then
    echo "Expected preflight block containing: $expected" >&2
    printf '%s\n' "$output" >&2
    return 1
  fi
}
must_block 'scores.json'
printf '{' > "$tmp/equivalence/scores.json"
must_block 'Invalid ECS score manifest'
echo '{"Cell_iso": 1.0, "Missing_iso": 1.0}' > "$tmp/equivalence/scores.json"
must_block 'missing Isomorphisms proof/checker module'
echo 'lf-lean certificate preflight tests passed'
