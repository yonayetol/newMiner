#!/usr/bin/env bash
# Focused canonicalization regression; all generated artifacts stay temporary.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/newminer-canonical-tests.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
RUST_LOG=error timeout 30 "$mork_bin" run "$root/tests/fixed-depth-canonical.metta" "$scratch/state.metta" \
  --aux-path "$root/src/fixed-depth-canonical.metta" --steps 100000 --instrumentation 0 \
  > "$scratch/run.log" 2>&1
if rg -q '(TRACE|ERROR) pure\] err |panicked at' "$scratch/run.log"; then
  cat "$scratch/run.log" >&2
  exit 1
fi
if rg -q '^\((exec |fdc-|fd-canonicalize )' "$scratch/state.metta"; then
  echo 'FAIL: canonicalization left pending work or temporary records' >&2
  exit 1
fi
awk '/^\(EXPECTED-CANONICAL / {sub(/^\(EXPECTED-CANONICAL /, "(fd-canonical "); print}' \
  "$root/tests/fixed-depth-canonical.metta" | LC_ALL=C sort > "$scratch/expected.metta"
awk '/^\(fd-canonical /' "$scratch/state.metta" | LC_ALL=C sort > "$scratch/actual.metta"
diff -u "$scratch/expected.metta" "$scratch/actual.metta"
printf 'PASS MM2 canonicalization: %s exact results, including all triple permutations and alpha-renaming\n' \
  "$(wc -l < "$scratch/actual.metta")"
