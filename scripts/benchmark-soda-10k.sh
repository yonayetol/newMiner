#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mork_bin="${MORK_BIN:-$root/../MORK/target/release/mork}"
data_file="$root/data/ugly-sodaDrinker-10k.metta"
out_dir="${OUT_DIR:-$root/out}"
out_file="$out_dir/soda-10k.out.metta"

"$root/scripts/generate-soda-10k.sh" "$data_file"
mkdir -p "$out_dir"
start="$(date +%s)"
"$mork_bin" run "$root/experiments/soda-10k-run.metta" "$out_file" \
  --aux-path "$data_file" --aux-path "$root/src/newminer.metta" \
  --steps "${STEPS:-1000000}" --instrumentation 0 >/dev/null
elapsed="$(( $(date +%s) - start ))"
patterns="$(grep -Fc -- '(newminer-compressive' "$out_file" || true)"
printf 'newminer soda-10k: %ss, %s compressive candidates, output %s\n' "$elapsed" "$patterns" "$out_file"
