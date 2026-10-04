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
  --aux-path "$root/src/generic-topdown.metta" \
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

generic_out_file="$out_dir/generic-nested.out.metta"
"$mork_bin" run "$root/tests/generic-nested-test.metta" "$generic_out_file" \
  --aux-path "$root/src/newminer.metta" \
  --aux-path "$root/src/generic-topdown.metta" \
  --steps 200000 --instrumentation 0 >/dev/null

generic_expected='(expanded-conjunct 2 ((Owns (var 0) (Cup tea)) (Likes (var 0) (Recipe tea (With soda)))) 2)'
grep -Fx -- "$generic_expected" "$generic_out_file" >/dev/null || {
  echo "missing generic nested result: $generic_expected" >&2
  echo "output: $generic_out_file" >&2
  exit 1
}
for rejected in 'database fixed-regulation GTRD' '(Likes (var 0) tea) (Likes (var 0) tea)' '(Envelope (Payload (var 0)))'; do
  if grep -F '(expanded-conjunct' "$generic_out_file" | grep -F -- "$rejected" >/dev/null; then
    echo "unexpected generic candidate after normalization: $rejected" >&2
    exit 1
  fi
done
echo "PASS generic nested MM2 test"

generic_root_out_file="$out_dir/generic-root.out.metta"
"$mork_bin" run "$root/tests/generic-root-test.metta" "$generic_root_out_file" \
  --aux-path "$root/src/newminer.metta" \
  --aux-path "$root/src/generic-topdown.metta" \
  --aux-path "$root/src/generic-generator.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/components/candidate-patterns.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/components/iterative-miner.metta" \
  --steps 200000 --instrumentation 0 >/dev/null

generic_root_expected='(expanded-conjunct 1 ((Likes (var 0) (var 1))) 2)'
grep -Fx -- "$generic_root_expected" "$generic_root_out_file" >/dev/null || {
  echo "missing generic root result: $generic_root_expected" >&2
  echo "output: $generic_root_out_file" >&2
  exit 1
}
echo "PASS generic root nested test"

generic_regulates_out_file="$out_dir/generic-regulates.out.metta"
"$mork_bin" run "$root/tests/generic-regulates-test.metta" "$generic_regulates_out_file" \
  --aux-path "$root/src/newminer.metta" \
  --aux-path "$root/src/generic-topdown.metta" \
  --aux-path "$root/src/generic-generator.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/components/candidate-patterns.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/components/iterative-miner.metta" \
  --steps 200000 --instrumentation 0 >/dev/null
generic_regulates_expected='(expanded-conjunct 1 ((regulates (var 0) (var 1))) 2)'
grep -Fx -- "$generic_regulates_expected" "$generic_regulates_out_file" >/dev/null || {
  echo "missing nested regulates abstraction: $generic_regulates_expected" >&2
  echo "output: $generic_regulates_out_file" >&2
  exit 1
}
echo "PASS generic nested regulates abstraction test"
