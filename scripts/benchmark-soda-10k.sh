#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mork_bin="${MORK_BIN:-$root/../MORK/target/release/mork}"
data_file="$root/data/ugly-sodaDrinker-10k.metta"
out_dir="${OUT_DIR:-$root/out}"
out_file="$out_dir/soda-10k.out.metta"
min_support="${1:-${MIN_SUPPORT:-200}}"
min_utility="${2:-${MIN_UTILITY:-1}}"
case_file="$(mktemp)"
trap 'rm -f "$case_file"' EXIT

[[ "$min_support" =~ ^[1-9][0-9]*$ && "$min_utility" =~ ^[0-9]+$ ]] || {
  echo 'Usage: benchmark-soda-10k.sh [min-support] [min-utility]' >&2
  exit 2
}
sed -e "s/(INPUT MIN-SUPPORT 200)/(INPUT MIN-SUPPORT $min_support)/" \
    -e "s/(INPUT MIN-UTILITY 1)/(INPUT MIN-UTILITY $min_utility)/" \
    "$root/experiments/soda-10k-run.metta" > "$case_file"

"$root/scripts/generate-soda-10k.sh" "$data_file"
mkdir -p "$out_dir"
start="$(date +%s)"
"$mork_bin" run "$case_file" "$out_file" \
  --aux-path "$data_file" --aux-path "$root/src/newminer.metta" \
  --steps "${STEPS:-1000000}" --instrumentation 0 >/dev/null
elapsed="$(( $(date +%s) - start ))"
patterns="$(rg -c '^\(newminer-compressive ' "$out_file" || true)"
printf 'newminer soda-10k: min-support=%s min-utility=%s; %ss, %s conjunctions, output %s\n' \
  "$min_support" "$min_utility" "$elapsed" "$patterns" "$out_file"
