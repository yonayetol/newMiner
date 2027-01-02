#!/usr/bin/env bash
# The shell validates arguments and invokes MORK; all mining is in MM2 rules.
set -euo pipefail
export LC_ALL=C

usage() {
  echo 'Usage: run-fixed-depth-mm2.sh DATA SIZE SUPPORT DEPTH ALLOW_VARIABLE_PREDICATES OUTPUT' >&2
  echo 'DEPTH is required: a nonnegative integer ceiling on specialization steps.' >&2
  echo 'ALLOW_VARIABLE_PREDICATES is required: true or false.' >&2
  echo 'MM2_SINGLE_CLAUSE_COUNTER=hybrid (default) or stream (size 1 only).' >&2
}

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

if [[ $# != 6 ]]; then
  usage
  exit 2
fi

data=$1
size=$2
support=$3
depth=$4
allow_variable_predicates=$5
output=$6
# MORK's 63-element query includes one conjunction head.
[[ $size =~ ^[1-9][0-9]?$ ]] && (( size <= 62 )) || fail 'size must be between 1 and 62'
[[ $support =~ ^[1-9][0-9]*$ ]] || fail 'support must be a positive integer'
[[ $depth =~ ^(0|[1-9][0-9]*)$ ]] || fail 'depth must be a nonnegative integer'
[[ $allow_variable_predicates == true || $allow_variable_predicates == false ]] || fail 'allow-variable-predicates must be true or false'
single_clause_counter=${MM2_SINGLE_CLAUSE_COUNTER:-hybrid}
[[ $single_clause_counter == hybrid || $single_clause_counter == stream ]] \
  || fail 'MM2_SINGLE_CLAUSE_COUNTER must be hybrid or stream'
if [[ $single_clause_counter == stream ]] && (( size != 1 )); then
  fail 'MM2_SINGLE_CLAUSE_COUNTER=stream requires size 1'
fi

# MM2 uses signed 64-bit arithmetic for numeric parameters. Compare equal-width
# decimal strings to reject overflow before opening the input dataset.
for parameter in support depth; do
  value=${!parameter}
  if (( ${#value} > 19 )) || { (( ${#value} == 19 )) && [[ $value > 9223372036854775807 ]]; }; then
    fail "$parameter exceeds the supported integer range"
  fi
done

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
timeout_seconds=${MM2_TIMEOUT_SECONDS:-120}
max_steps=${MM2_MAX_STEPS:-10000000}
[[ $timeout_seconds =~ ^[1-9][0-9]*$ ]] || fail 'MM2_TIMEOUT_SECONDS must be a positive integer'
[[ $max_steps =~ ^[1-9][0-9]*$ ]] || fail 'MM2_MAX_STEPS must be a positive integer'
[[ -x $mork_bin ]] || fail "MORK executable not found: $mork_bin"
[[ -x /usr/bin/time ]] || fail '/usr/bin/time is required for run metrics'
[[ -f $data && -r $data ]] || fail "dataset is not readable: $data"
metrics=${output%.metta}.metrics.tsv
[[ ! -e $output && ! -L $output ]] || fail "output already exists: $output"
[[ ! -e $metrics && ! -L $metrics ]] || fail "metrics already exist: $metrics"
mkdir -p -- "$(dirname "$output")"
run_dir=$(mktemp -d "${TMPDIR:-/tmp}/newminer-mm2.XXXXXX")
published_output=false
published_metrics=false
committed=false
cleanup() {
  if [[ $committed != true ]]; then
    if [[ $published_output == true ]]; then rm -f -- "$output"; fi
    if [[ $published_metrics == true ]]; then rm -f -- "$metrics"; fi
  fi
  rm -rf -- "$run_dir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
modules=(fixed-depth-canonical fixed-depth-support)
if (( size > 3 )); then
  modules=(fixed-depth-wide-canonical fixed-depth-wide)
fi
started_at=$EPOCHREALTIME

# convert's arguments use MORK's prefix expression syntax. Every complete
# source expression becomes FACT data, so multiline facts and comments work,
# and an input expression can never become an executable mining rule.
if ! RUST_LOG=error /usr/bin/time -q -f '%e\t%U\t%S\t%M' -o "$run_dir/prepare.time" \
  timeout "$timeout_seconds" "$mork_bin" convert metta metta \
  '$' '[2] FACT _1' "$data" "$run_dir/facts.metta" --instrumentation 0 \
  >"$run_dir/prepare.log" 2>&1; then
  fail "could not read raw facts: $data"
fi

{
  printf '(INPUT MAX-SIZE %s)\n(INPUT MIN-SUPPORT %s)\n(INPUT DEPTH %s)\n' "$size" "$support" "$depth"
  printf '(INPUT ALLOW-VARIABLE-PREDICATES %s)\n' "$allow_variable_predicates"
  if [[ $single_clause_counter == stream ]]; then
    printf '(fds-single-clause-counter stream)\n'
  fi

  cat <<'METTA'
(run-fixed-depth)
(exec (fd a000 start)
  (, (DEF fixed-depth-fn $p $t))
  (O (+ (exec (fd a010 start) $p $t))))
METTA
} >"$run_dir/parameters.metta"

status=0
RUST_LOG=error /usr/bin/time -q -f '%e\t%U\t%S\t%M' -o "$run_dir/search.time" \
  timeout "$timeout_seconds" "$mork_bin" run \
  "$run_dir/parameters.metta" "$run_dir/state.metta" \
  --aux-path "$run_dir/facts.metta" \
  --aux-path "$root/src/fixed-depth.metta" \
  --aux-path "$root/src/fixed-depth-terms.metta" \
  --aux-path "$root/src/${modules[0]}.metta" \
  --aux-path "$root/src/fixed-depth-output.metta" \
  --aux-path "$root/src/${modules[1]}.metta" \
  --steps "$max_steps" --instrumentation 0 \
  >"$run_dir/run.log" 2>&1 || status=$?

if (( status != 0 )); then
  fail "MM2 search incomplete (exit $status)"
fi
if rg -q '(TRACE|ERROR) pure\] err |panicked at' "$run_dir/run.log"; then
  fail 'MM2 evaluation failed'
fi
if rg -q '^\(exec ' "$run_dir/state.metta"; then
  fail "MM2 search incomplete (pending work; step limit $max_steps)"
fi
if rg -Fxq '(fixed-depth-error variable-limit)' "$run_dir/state.metta"; then
  fail 'specialization requires more than 64 MM2 variables'
fi
if rg -q '^\(fixed-depth-error([ )])' "$run_dir/state.metta"; then
  fail 'MM2 rejected the input or configuration'
fi
if ! rg -q '^\(fixed-depth-complete\)$' "$run_dir/state.metta"; then
  fail "MM2 search incomplete (no completion marker; step limit $max_steps)"
fi

# Serialization only: these are the exact conjunction records emitted by MM2.
# No grouping, support computation, or pattern generation occurs in this step.
awk -v counts="$run_dir/counts.tsv" '
  /^\(expanded-conjunct / { print; conjunctions++ }
  /^\(fd-seen / { states++; if ($2 > maximum) maximum = $2 }
  /^\(FACT / { facts++ }
  END { printf "%d\t%d\t%d\t%d\n", conjunctions, states, maximum, facts > counts }
' "$run_dir/state.metta" >"$run_dir/conjunctions.metta"
IFS=$'\t' read -r conjunctions states reached facts < "$run_dir/counts.tsv"

# MORK reports actual executed rules, distinct from specialization depth and
# the configured step ceiling. Never substitute that ceiling for a measurement.
awk '
  /^executing [0-9]+ steps took [0-9]+ ms \(unifications [0-9]+, writes [0-9]+, transitions [0-9]+(, max unify [0-9]+)?\)$/ {
    gsub(/[(),]/, "")
    printf "execution_steps\t%s\nexecution_seconds\t%.3f\nunifications\t%s\nwrites\t%s\ntransitions\t%s\n", $2, $5 / 1000, $8, $10, $12
    if (NF == 15) printf "max_unify_iterations\t%s\n", $15
    found++
  }
  END { if (found != 1) exit 1 }
' "$run_dir/run.log" > "$run_dir/execution.tsv" || fail 'MM2 execution metrics are missing or ambiguous'
IFS=$'\t' read -r prepare_wall prepare_user prepare_system prepare_rss < "$run_dir/prepare.time"
IFS=$'\t' read -r search_wall search_user search_system search_rss < "$run_dir/search.time"
wall=$(awk -v start="$started_at" -v end="$EPOCHREALTIME" 'BEGIN { printf "%.3f", end - start }')
{
  printf 'metric\tvalue\nstatus\tcomplete\n'
  printf 'dataset\t%s\nsize\t%s\nminimum_support\t%s\ndepth\t%s\nallow_variable_predicates\t%s\n' \
    "$data" "$size" "$support" "$depth" "$allow_variable_predicates"
  printf 'timeout_seconds\t%s\nmax_steps\t%s\n' "$timeout_seconds" "$max_steps"
  if (( size > 3 )); then
    printf 'support_counter\tcount-factorized\nsingle_clause_counter\tcount-factorized\n'
    printf 'factorized_minimum_facts\t0\nfactorized_minimum_component_clauses\t1\n'
    printf 'support_clause_order\tconnected-minimum-support\n'
  elif [[ $single_clause_counter == stream ]]; then
    printf 'support_counter\tcount-fast\nsingle_clause_counter\tcount-fast\n'
    printf 'factorized_minimum_facts\t128\nfactorized_minimum_component_clauses\t1\n'
    printf 'support_clause_order\tconnected-minimum-support\n'
  else
    printf 'support_counter\thybrid\n'
    printf 'single_clause_counter\thybrid\n'
    printf 'factorized_minimum_facts\t128\nfactorized_minimum_component_clauses\t1\n'
    printf 'support_clause_order\tconnected-minimum-support\n'
  fi
  printf 'depth_budget_pruning\ttrue\ndepth_budget_tight_domains\ttrue\nwhole_clause_shape_cache\ttrue\n'
  printf 'input_facts\t%s\nconjunctions\t%s\nevaluated_states\t%s\nmaximum_depth_reached\t%s\n' \
    "$facts" "$conjunctions" "$states" "$reached"
  printf 'wall_seconds\t%s\nsearch_wall_seconds\t%s\nconversion_wall_seconds\t%s\n' "$wall" "$search_wall" "$prepare_wall"
  cat "$run_dir/execution.tsv"
  awk -v pu="$prepare_user" -v ps="$prepare_system" -v pr="$prepare_rss" \
      -v su="$search_user" -v ss="$search_system" -v sr="$search_rss" 'BEGIN {
    printf "user_cpu_seconds\t%.2f\nsystem_cpu_seconds\t%.2f\npeak_rss_kib\t%d\n", pu+su, ps+ss, (pr>sr?pr:sr)
  }'
  printf 'resource_scope\tconversion_and_search\n'
} > "$run_dir/metrics.tsv"

# Publish only the two final files. Roll back our own publication if either
# destination appears concurrently; all intermediate files stay temporary.
mv -nT -- "$run_dir/metrics.tsv" "$metrics"
[[ ! -e $run_dir/metrics.tsv ]] || fail "metrics appeared during the run: $metrics"
published_metrics=true
mv -nT -- "$run_dir/conjunctions.metta" "$output"
[[ ! -e $run_dir/conjunctions.metta ]] || fail "output appeared during the run: $output"
published_output=true
committed=true
printf 'Conjunctions: %s\nMetrics: %s\n' "$output" "$metrics"
