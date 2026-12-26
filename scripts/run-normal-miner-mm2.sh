#!/usr/bin/env bash
# Run Pattern-miner-mm2's integrated frequent miner and emit the same compact
# conjunction + metrics pair as the fixed-depth launcher.
set -euo pipefail

if (($# != 5)); then
  echo 'Usage: run-normal-miner-mm2.sh DATA ROOT_PATTERN MIN_SUPPORT MAX_SIZE OUTPUT' >&2
  exit 2
fi

data=$1
root_pattern=$2
support=$3
size=$4
output=$5
[[ $support =~ ^[1-9][0-9]*$ ]] || { echo 'MIN_SUPPORT must be a positive integer' >&2; exit 2; }
[[ $size =~ ^[1-3]$ ]] || { echo 'MAX_SIZE must be from 1 to 3' >&2; exit 2; }
[[ -f $data && -r $data ]] || { echo "Dataset not readable: $data" >&2; exit 2; }
[[ ! -e $output && ! -L $output ]] || { echo "Output already exists: $output" >&2; exit 2; }

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
normal_root=$(cd "$root/../Pattern-miner-mm2" && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
timeout_seconds=${MM2_TIMEOUT_SECONDS:-900}
max_steps=${MM2_MAX_STEPS:-10000000}
[[ -x $mork_bin ]] || { echo "MORK executable not found: $mork_bin" >&2; exit 2; }
[[ $timeout_seconds =~ ^[1-9][0-9]*$ ]] || { echo 'MM2_TIMEOUT_SECONDS must be positive' >&2; exit 2; }
[[ $max_steps =~ ^[1-9][0-9]*$ ]] || { echo 'MM2_MAX_STEPS must be positive' >&2; exit 2; }

metrics=${output%.metta}.metrics.tsv
[[ ! -e $metrics && ! -L $metrics ]] || { echo "Metrics already exist: $metrics" >&2; exit 2; }
mkdir -p -- "$(dirname "$output")"
run_dir=$(mktemp -d "${TMPDIR:-/tmp}/normal-miner-mm2.XXXXXX")
published_output=false
published_metrics=false
committed=false
cleanup() {
  if [[ $committed != true ]]; then
    [[ $published_output != true ]] || rm -f -- "$output"
    [[ $published_metrics != true ]] || rm -f -- "$metrics"
  fi
  rm -rf -- "$run_dir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if ! RUST_LOG=off /usr/bin/time -q -f '%e\t%U\t%S\t%M' -o "$run_dir/prepare.time" \
  timeout "$timeout_seconds" "$mork_bin" convert metta metta \
  '$' '[2] FACT _1' "$data" "$run_dir/facts.metta" --instrumentation 0 \
  >"$run_dir/prepare.log" 2>&1; then
  echo "Could not wrap dataset as FACT data: $data" >&2
  exit 1
fi

{
  printf '(INPUT DB normal-miner-benchmark)\n(INPUT MIN-SUPPORT %s)\n(INPUT MAX-SIZE %s)\n(INPUT SUPPORT-MODE cached)\n' "$support" "$size"
  printf '(run-frequent-pattern-miner normal-miner-benchmark %s)\n' "$root_pattern"
  cat <<'METTA'
(exec (freq f001 benchmark-entry)
  (, (run-frequent-pattern-miner normal-miner-benchmark @@ROOT_PATTERN@@)
     (DEF frequent-pattern-miner-fn $miner-p $miner-t))
  (O (+ (exec (freq f002 benchmark-run) $miner-p $miner-t))))
METTA
} | awk -v pattern="$root_pattern" '{gsub(/@@ROOT_PATTERN@@/, pattern); print}' >"$run_dir/parameters.metta"

status=0
RUST_LOG=off /usr/bin/time -q -f '%e\t%U\t%S\t%M' -o "$run_dir/search.time" \
  timeout "$timeout_seconds" "$mork_bin" run \
  "$run_dir/parameters.metta" "$run_dir/state.metta" \
  --aux-path "$data" \
  --aux-path "$run_dir/facts.metta" \
  --aux-path "$normal_root/src/common-utils/utils.metta" \
  --aux-path "$normal_root/src/freq/components/candidate-patterns.metta" \
  --aux-path "$normal_root/src/freq/components/iterative-miner.metta" \
  --aux-path "$normal_root/src/freq/components/conjunction-expansion-triplet.metta" \
  --aux-path "$normal_root/src/freq/frequent-pattern-miner.metta" \
  --steps "$max_steps" --instrumentation 0 \
  >"$run_dir/run.log" 2>&1 || status=$?

if (( status != 0 )); then
  echo "Normal miner failed (exit $status)" >&2
  tail -30 "$run_dir/run.log" >&2
  exit "$status"
fi
if rg -q 'panicked at' "$run_dir/run.log"; then
  tail -30 "$run_dir/run.log" >&2
  echo 'Normal miner evaluation failed' >&2
  exit 1
fi
if rg -q '^\(exec ' "$run_dir/state.metta"; then
  echo "Normal miner left pending work (step limit $max_steps)" >&2
  exit 1
fi

awk -v max_size="$size" -v counts="$run_dir/counts.tsv" '
  /^\(expanded-conjunct / && $2 == max_size { print; count++ }
  /^\(FACT / { facts++ }
  END { printf "%d\t%d\n", count, facts > counts }
' "$run_dir/state.metta" >"$run_dir/conjunctions.metta"
IFS=$'\t' read -r conjunctions facts < "$run_dir/counts.tsv"

awk '
  /^executing [0-9]+ steps took [0-9]+ ms \(unifications [0-9]+, writes [0-9]+, transitions [0-9]+(, max unify [0-9]+)?\)$/ {
    gsub(/[(),]/, "")
    printf "execution_steps\t%s\nexecution_seconds\t%.3f\nunifications\t%s\nwrites\t%s\ntransitions\t%s\n", $2, $5 / 1000, $8, $10, $12
    found++
  }
  END { if (found != 1) exit 1 }
' "$run_dir/run.log" >"$run_dir/execution.tsv" || { echo 'MORK execution metrics missing' >&2; exit 1; }
IFS=$'\t' read -r prepare_wall prepare_user prepare_system prepare_rss < "$run_dir/prepare.time"
IFS=$'\t' read -r search_wall search_user search_system search_rss < "$run_dir/search.time"
wall=$(awk -v preparation="$prepare_wall" -v search="$search_wall" 'BEGIN {printf "%.3f", preparation + search}')
{
  printf 'metric\tvalue\nstatus\tcomplete\n'
  printf 'miner\tPattern-miner-mm2-integrated\ndataset\t%s\nroot_pattern\t%s\n' "$data" "$root_pattern"
  printf 'predicate_variable_mode\tfalse\nminimum_support\t%s\nmax_size\t%s\n' "$support" "$size"
  printf 'timeout_seconds\t%s\nmax_steps\t%s\ninput_facts\t%s\nconjunctions\t%s\n' \
    "$timeout_seconds" "$max_steps" "$facts" "$conjunctions"
  printf 'counter\tnormal-frequent-support\nwall_seconds\t%s\nsearch_wall_seconds\t%s\nconversion_wall_seconds\t%s\n' \
    "$wall" "$search_wall" "$prepare_wall"
  cat "$run_dir/execution.tsv"
  awk -v pu="$prepare_user" -v ps="$prepare_system" -v pr="$prepare_rss" \
      -v su="$search_user" -v ss="$search_system" -v sr="$search_rss" 'BEGIN {
    printf "user_cpu_seconds\t%.2f\nsystem_cpu_seconds\t%.2f\npeak_rss_kib\t%d\n", pu+su, ps+ss, (pr>sr?pr:sr)
  }'
  printf 'resource_scope\tconversion_and_search\n'
} >"$run_dir/metrics.tsv"

mv -nT -- "$run_dir/conjunctions.metta" "$output"
[[ ! -e $run_dir/conjunctions.metta ]] || { echo "Output appeared during run: $output" >&2; exit 1; }
published_output=true
mv -nT -- "$run_dir/metrics.tsv" "$metrics"
[[ ! -e $run_dir/metrics.tsv ]] || { echo "Metrics appeared during run: $metrics" >&2; exit 1; }
published_metrics=true
committed=true
printf 'Conjunctions: %s\nMetrics: %s\n' "$output" "$metrics"
