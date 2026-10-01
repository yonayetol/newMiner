#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mork_bin="${MORK_BIN:-$root/../MORK/target/release/mork}"
case_file="$root/tests/newminer-test.metta"
out_dir="${OUT_DIR:-/tmp/newminer-mm2-tests}"
out_file="$out_dir/newminer.out.metta"

mkdir -p "$out_dir"
"$mork_bin" run "$case_file" "$out_file" \
  --aux-path "$root/../Pattern-miner-mm2/data/ugly-sodaDrinker.metta" \
  --aux-path "$root/src/newminer.metta" \
  --steps 200000 --instrumentation 0 >/dev/null

for expected in \
  '(expanded-conjunct 3 ((Inheritance (var 0) ugly) (Inheritance (var 0) human) (Inheritance (var 0) sodaDrinker)) 4)'; do
  grep -Fx -- "$expected" "$out_file" >/dev/null || {
    echo "missing: $expected" >&2
    echo "output: $out_file" >&2
    exit 1
  }
done
echo "PASS newminer MM2 smoke test"
