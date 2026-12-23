#!/usr/bin/env bash
# Check the lower bound independently of the full miner; no saved run artifacts.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/newminer-budget-tests.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
RUST_LOG=error timeout 30 "$mork_bin" run "$root/tests/fixed-depth-budget.metta" "$scratch/state.metta" \
  --aux-path "$root/src/fixed-depth.metta" --steps 100000 --instrumentation 0 \
  > "$scratch/run.log" 2>&1
if rg -q '(TRACE|ERROR) pure\] err |panicked at' "$scratch/run.log"; then
  cat "$scratch/run.log" >&2
  exit 1
fi
if rg -q '^\((exec |fdgb )' "$scratch/state.metta"; then
  echo 'FAIL: growth-budget check left pending work or temporary records' >&2
  exit 1
fi
awk '/^\(EXPECTED-GROW / {sub(/^\(EXPECTED-GROW /, "(fd-grow "); print}' \
  "$root/tests/fixed-depth-budget.metta" | LC_ALL=C sort > "$scratch/expected.metta"
awk '/^\(fd-grow /' "$scratch/state.metta" | LC_ALL=C sort > "$scratch/actual.metta"
diff -u "$scratch/expected.metta" "$scratch/actual.metta"
printf 'PASS MM2 growth budget: equality, insufficient depth, graph components, i64 boundary, cleanup\n'
