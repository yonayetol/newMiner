#!/usr/bin/env bash
# Requires updated MORK: quotes, fresh helper variables, and buffered sinks.
set -euo pipefail
export LC_ALL=C
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/newminer-mork-compat-tests.XXXXXX")
trap 'status=$?; if (( status != 0 )); then echo "Failed test artifacts: $scratch" >&2; else rm -rf -- "$scratch"; fi' EXIT
RUST_LOG=error timeout 30 "$mork_bin" run "$root/tests/mork-compatibility.metta" \
  "$scratch/state.metta" --steps 100 --instrumentation 0 > "$scratch/run.log" 2>&1
if rg -q '(TRACE|ERROR) pure\] err |panicked at' "$scratch/run.log"; then
  cat "$scratch/run.log" >&2
  exit 1
fi
if rg -q '^\(exec ' "$scratch/state.metta"; then
  echo 'FAIL: compatibility fixture left pending work' >&2
  exit 1
fi
# Compare the serialized variable identities, not merely unifiable patterns.
awk '/^\(EXPECTED-COMPAT / {sub(/^\(EXPECTED-COMPAT /, "(compat-result "); print}' \
  "$scratch/state.metta" | sort > "$scratch/expected.metta"
awk '/^\(compat-result /' "$scratch/state.metta" | sort > "$scratch/actual.metta"
diff -u "$scratch/expected.metta" "$scratch/actual.metta"
printf 'PASS MORK compatibility: fresh and quoted variables, multiple quotes, buffered sink order\n'
