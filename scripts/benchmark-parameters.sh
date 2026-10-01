#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out_dir="${OUT_DIR:-$root/out/parameter-benchmarks}"
supports="${SUPPORTS:-25 50 100 200 400}"
max_size="${MAX_SIZE:-3}"
mkdir -p "$out_dir"
printf 'min_support\twall_s\tconjunctions\n' > "$out_dir/results.tsv"

for support in $supports; do
  run_dir="$out_dir/support-$support"
  mkdir -p "$run_dir"
  start="$(date +%s)"
  OUT_DIR="$run_dir" "$root/scripts/benchmark-soda-10k.sh" "$support" "$max_size" > "$run_dir/run.log"
  elapsed="$(( $(date +%s) - start ))"
  count="$(rg -c '^\(expanded-conjunct ' "$run_dir/soda-10k.out.metta" || true)"
  printf '%s\t%s\t%s\n' "$support" "$elapsed" "$count" >> "$out_dir/results.tsv"
done

column -t -s $'\t' "$out_dir/results.tsv" 2>/dev/null || cat "$out_dir/results.tsv"
