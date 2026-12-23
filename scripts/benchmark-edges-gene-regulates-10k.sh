#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mork_bin="${MORK_BIN:-$root/../MORK/target/release/mork}"
data_file="$root/data/edges-gene-regulates-gene-10k.metta"
out_dir="${OUT_DIR:-$root/out/edges-gene-regulates-10k}"
conjunction_dir="${CONJUNCTION_DIR:-$root/data/conjuncts-output}"
supports="${SUPPORTS:-25 50 100 200 400}"

[[ -f "$data_file" ]] || {
  echo "missing local fixture: $data_file" >&2
  exit 1
}
mkdir -p "$out_dir"
mkdir -p "$conjunction_dir"
printf 'miner\tsupport\tstatus\twall_s\tuser_s\tsys_s\tpeak_rss_kib\tseed_support\n' > "$out_dir/results.tsv"

for support in $supports; do
  case_file="$(mktemp)"
  time_file="$(mktemp)"
  sed "s/(INPUT MIN-SUPPORT 50)/(INPUT MIN-SUPPORT $support)/" \
    "$root/experiments/edges-gene-regulates-10k-run.metta" > "$case_file"
  /usr/bin/time -f '%e\t%U\t%S\t%M' -o "$time_file" \
    "$mork_bin" run "$case_file" "$out_dir/newminer-s${support}.out.metta" \
      --aux-path "$data_file" --aux-path "$root/src/newminer.metta" \
      --aux-path "$root/src/generic-topdown.metta" \
      --steps "${STEPS:-1000000}" --instrumentation 0 >/dev/null
  seed_support="$(rg '^\(expanded-conjunct 1 \(\(regulates ' "$out_dir/newminer-s${support}.out.metta" | sed -E 's/.*\) ([0-9]+)\)$/\1/' | head -1 || true)"
  rg '^\(expanded-conjunct ' "$out_dir/newminer-s${support}.out.metta" \
    > "$conjunction_dir/edges-gene-regulates-10k-regulates-support-${support}-size-1.metta" || :
  printf 'newminer\t%s\t0\t%s\t%s\n' "$support" "$(cat "$time_file")" "${seed_support:-0}" >> "$out_dir/results.tsv"
  rm -f "$case_file" "$time_file"
done

column -t -s $'\t' "$out_dir/results.tsv" 2>/dev/null || cat "$out_dir/results.tsv"
