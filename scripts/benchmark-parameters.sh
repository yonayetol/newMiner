#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out_dir="${OUT_DIR:-$root/out/parameter-benchmarks}"
mkdir -p "$out_dir"
printf 'min_support\tmin_utility\twall_s\tconjunctions\n' > "$out_dir/results.tsv"

for support in 50 200 400; do
  run_dir="$out_dir/support-$support"
  mkdir -p "$run_dir"
  start="$(date +%s)"
  OUT_DIR="$run_dir" "$root/scripts/benchmark-soda-10k.sh" "$support" 1 > "$run_dir/run.log"
  elapsed="$(( $(date +%s) - start ))"
  count="$(rg -c '^\(newminer-compressive ' "$run_dir/soda-10k.out.metta" || true)"
  printf '%s\t1\t%s\t%s\n' "$support" "$elapsed" "$count" >> "$out_dir/results.tsv"
done

column -t -s $'\t' "$out_dir/results.tsv" 2>/dev/null || cat "$out_dir/results.tsv"
