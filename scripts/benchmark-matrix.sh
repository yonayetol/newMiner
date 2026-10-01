#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mork_bin="${MORK_BIN:-$root/../MORK/target/release/mork}"
data_file="$root/data/ugly-sodaDrinker-10k.metta"
out_dir="${OUT_DIR:-$root/out/matrix}"
timeout_seconds="${TIMEOUT_SECONDS:-120}"
supports="${SUPPORTS:-100 50}"
max_sizes="${MAX_SIZES:-2 3}"
mkdir -p "$out_dir"
"$root/scripts/generate-soda-10k.sh" "$data_file" >/dev/null
printf 'miner\tmin_support\tmax_size\tstatus\twall_s\tuser_s\tsys_s\tpeak_rss_kib\tresults\n' > "$out_dir/results.tsv"

run_one() {
  local miner="$1" support="$2" max_size="$3" case_file time_file out_file status results
  case_file="$(mktemp)"
  time_file="$out_dir/$miner-s$support-k$max_size.time"
  out_file="$out_dir/$miner-s$support-k$max_size.out.metta"
  if [[ "$miner" == newminer ]]; then
    sed -e "s/(INPUT MIN-SUPPORT 200)/(INPUT MIN-SUPPORT $support)/" \
        -e "s/(INPUT MAX-SIZE 3)/(INPUT MAX-SIZE $max_size)/" \
        "$root/experiments/soda-10k-run.metta" > "$case_file"
    set +e
    /usr/bin/time -f '%e\t%U\t%S\t%M' -o "$time_file" \
      timeout "${timeout_seconds}s" "$mork_bin" run "$case_file" "$out_file" \
      --aux-path "$data_file" --aux-path "$root/src/newminer.metta" \
      --aux-path "$root/src/generic-topdown.metta" \
      --steps 1000000 --instrumentation 0 >/dev/null
    status="$?"
    set -e
    results="$(rg -c '^\(expanded-conjunct ' "$out_file" 2>/dev/null || true)"
  else
    sed -e "s/(INPUT MIN-SUPPORT 200)/(INPUT MIN-SUPPORT $support)/" \
        -e "s/(INPUT MAX-SIZE 3)/(INPUT MAX-SIZE $max_size)/" \
        "$root/experiments/freq-miner-soda-10k-run.metta" > "$case_file"
    set +e
    /usr/bin/time -f '%e\t%U\t%S\t%M' -o "$time_file" \
      timeout "${timeout_seconds}s" "$mork_bin" run "$case_file" "$out_file" \
      --aux-path "$data_file" \
      --aux-path "$root/../Pattern-miner-mm2/src/common-utils/utils.metta" \
      --aux-path "$root/../Pattern-miner-mm2/src/freq/components/candidate-patterns.metta" \
      --aux-path "$root/../Pattern-miner-mm2/src/freq/components/iterative-miner.metta" \
      --aux-path "$root/../Pattern-miner-mm2/src/freq/components/conjunction-expansion-triplet.metta" \
      --aux-path "$root/../Pattern-miner-mm2/src/freq/frequent-pattern-miner.metta" \
      --steps 1000000 --instrumentation 0 >/dev/null
    status="$?"
    set -e
    results="$(rg -c '^\(expanded-conjunct ' "$out_file" 2>/dev/null || true)"
  fi
  rm -f "$case_file"
  if [[ -f "$time_file" ]]; then
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$miner" "$support" "$max_size" "$status" "$(cat "$time_file")" "${results:-0}" >> "$out_dir/results.tsv"
  else
    printf '%s\t%s\t%s\t%s\tNA\tNA\tNA\tNA\t%s\n' "$miner" "$support" "$max_size" "$status" "${results:-0}" >> "$out_dir/results.tsv"
  fi
}

for support in $supports; do
  for max_size in $max_sizes; do
    echo "RUN newminer support=$support size=$max_size"
    run_one newminer "$support" "$max_size"
    echo "RUN freq-miner support=$support size=$max_size"
    run_one freq-miner "$support" "$max_size"
  done
done

column -t -s $'\t' "$out_dir/results.tsv" 2>/dev/null || cat "$out_dir/results.tsv"
