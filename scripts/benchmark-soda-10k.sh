#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mork_bin="${MORK_BIN:-$root/../MORK/target/release/mork}"
data_file="$root/data/ugly-sodaDrinker-10k.metta"
out_dir="${OUT_DIR:-$root/out}"
conjunction_dir="${CONJUNCTION_DIR:-$root/data/conjuncts-output}"
out_file="$out_dir/soda-10k.out.metta"
min_support="${1:-${MIN_SUPPORT:-200}}"
max_size="${2:-${MAX_SIZE:-3}}"
case_file="$(mktemp)"
trap 'rm -f "$case_file"' EXIT

[[ "$min_support" =~ ^[1-9][0-9]*$ && "$max_size" =~ ^[23]$ ]] || {
  echo 'Usage: benchmark-soda-10k.sh [min-support] [max-size: 2|3]' >&2
  exit 2
}
sed -e "s/(INPUT MIN-SUPPORT 200)/(INPUT MIN-SUPPORT $min_support)/" \
    -e "s/(INPUT MAX-SIZE 3)/(INPUT MAX-SIZE $max_size)/" \
    "$root/experiments/soda-10k-run.metta" > "$case_file"

"$root/scripts/generate-soda-10k.sh" "$data_file"
mkdir -p "$out_dir"
mkdir -p "$conjunction_dir"
start="$(date +%s)"
"$mork_bin" run "$case_file" "$out_file" \
  --aux-path "$data_file" --aux-path "$root/src/newminer.metta" \
  --aux-path "$root/src/generic-topdown.metta" \
  --steps "${STEPS:-1000000}" --instrumentation 0 >/dev/null
elapsed="$(( $(date +%s) - start ))"
patterns="$(rg -c '^\(expanded-conjunct ' "$out_file" || true)"
conjunction_file="$conjunction_dir/soda-10k-support-${min_support}-size-${max_size}.metta"
rg '^\(expanded-conjunct ' "$out_file" > "$conjunction_file" || :
printf 'newminer soda-10k: min-support=%s max-size=%s; %ss, %s conjunctions, output %s\n' \
  "$min_support" "$max_size" "$elapsed" "$patterns" "$conjunction_file"
