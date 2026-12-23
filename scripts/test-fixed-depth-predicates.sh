#!/usr/bin/env bash
# End-to-end MM2 checks: conjunctions, compact metrics, and test-owned states.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
runner=$root/scripts/run-fixed-depth-mm2.sh
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
test_dir=$(mktemp -d "${TMPDIR:-/tmp}/newminer-predicate-tests.XXXXXX")
trap 'status=$?; if (( status != 0 )); then echo "Failed test artifacts: $test_dir" >&2; else rm -rf -- "$test_dir"; fi' EXIT
mkdir "$test_dir/output" "$test_dir/tmp" "$test_dir/failures"
expected_output_files=0

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

expect_row() {
  rg -Fxq -- "$2" "$1" || fail "missing row in $1: $2"
}

expect_count() {
  [[ $(wc -l < "$1") == "$2" ]] || fail "expected $2 conjunctions in $1"
}

expect_metrics() {
  local metrics=$1 output=$2 data=$3 size=$4 support=$5 depth=$6 allow=$7
  awk -F '\t' '
    NR == 1 {if ($0 != "metric\tvalue") exit 1; next}
    NF != 2 || seen[$1]++ {exit 1}
    {values[$1] = $2}
    END {
      split("conjunctions evaluated_states maximum_depth_reached execution_steps peak_rss_kib", integers, " ")
      for (i in integers) if (values[integers[i]] !~ /^[0-9]+$/) exit 1
      split("wall_seconds search_wall_seconds user_cpu_seconds system_cpu_seconds", times, " ")
      for (i in times) if (values[times[i]] !~ /^[0-9]+([.][0-9]+)?$/) exit 1
      if (values["execution_steps"] <= 0 || values["evaluated_states"] <= 0 ||
          values["peak_rss_kib"] <= 0 || values["wall_seconds"] < values["search_wall_seconds"]) exit 1
    }
  ' "$metrics" || fail "invalid resource measurements: $metrics"
  expect_row "$metrics" $'status\tcomplete'
  expect_row "$metrics" $'support_counter\thybrid'
  expect_row "$metrics" $'single_clause_counter\thybrid'
  expect_row "$metrics" $'factorized_minimum_facts\t128'
  expect_row "$metrics" $'factorized_minimum_component_clauses\t1'
  expect_row "$metrics" $'support_clause_order\tconnected-minimum-support'
  expect_row "$metrics" "$(printf 'dataset\t%s' "$data")"
  expect_row "$metrics" "$(printf 'size\t%s' "$size")"
  expect_row "$metrics" "$(printf 'minimum_support\t%s' "$support")"
  expect_row "$metrics" "$(printf 'depth\t%s' "$depth")"
  expect_row "$metrics" "$(printf 'allow_variable_predicates\t%s' "$allow")"
  expect_row "$metrics" "$(printf 'conjunctions\t%s' "$(wc -l < "$output")")"
  awk -F '\t' -v cap="$depth" '$1 == "maximum_depth_reached" {if ($2 > cap) exit 1}' \
    "$metrics" || fail 'search exceeded the requested ceiling'
  expect_row "$metrics" "$(printf 'timeout_seconds\t%s' "${MM2_TIMEOUT_SECONDS:-120}")"
  expect_row "$metrics" "$(printf 'max_steps\t%s' "${MM2_MAX_STEPS:-10000000}")"
}

expect_clean_temp() {
  [[ -z $(find "$test_dir/tmp" -mindepth 1 -print -quit) ]] || fail 'temporary mining files were left behind'
}

run_case() {
  local name=$1 data=$2 size=$3 support=$4 depth=$5 allow=$6
  local output="$test_dir/output/$name${7-.metta}" metrics="$test_dir/output/$name.metrics.tsv"
  TMPDIR="$test_dir/tmp" "$runner" "$data" "$size" "$support" "$depth" "$allow" "$output" \
    >"$test_dir/$name.log" 2>&1 || { cat "$test_dir/$name.log" >&2; fail "$name did not complete"; }
  [[ -f $output && -f $metrics ]] || fail "$name did not publish both output files"
  expected_output_files=$((expected_output_files + 2))
  [[ $(find "$test_dir/output" -mindepth 1 | wc -l) == "$expected_output_files" ]] || fail "$name published extra files"
  expect_clean_temp
  expect_metrics "$metrics" "$output" "$data" "$size" "$support" "$depth" "$allow"
  awk -v output_only=1 -v grounded="$([[ $allow == false ]] && echo 1 || echo 0)" \
    -f "$root/tests/check-fixed-depth-state.awk" "$output"
}

fixture=$root/tests/fixed-depth-predicates.metta
for allow in true false; do
  run_case "root-$allow" "$fixture" 1 1 0 "$allow"
  expect_count "$test_dir/output/root-$allow.metta" 0
done

# At depth 1, variable mode groups by expression arity exactly as before.
run_case variable-shapes "$fixture" 1 1 1 true
expect_count "$test_dir/output/variable-shapes.metta" 4
expect_row "$test_dir/output/variable-shapes.metta" '(expanded-conjunct 1 (((var 0))) 1)'
expect_row "$test_dir/output/variable-shapes.metta" '(expanded-conjunct 1 (((var 0) (var 1))) 5)'
expect_row "$test_dir/output/variable-shapes.metta" '(expanded-conjunct 1 (((var 0) (var 1) (var 2))) 7)'
expect_row "$test_dir/output/variable-shapes.metta" '(expanded-conjunct 1 (((var 0) (var 1) (var 2) (var 3))) 2)'

# Grounding the predicate happens in the same step as clause construction.
# Compound heads stay intact; their internal symbols are never generalized.
run_case grounded-shapes "$fixture" 1 1 1 false
expect_count "$test_dir/output/grounded-shapes.metta" 7
for row in \
  '(expanded-conjunct 1 ((Likes (var 0) (var 1))) 3)' \
  '(expanded-conjunct 1 ((Owns (var 0) (var 1))) 2)' \
  '(expanded-conjunct 1 ((Active (var 0))) 2)' \
  '(expanded-conjunct 1 ((Visits (var 0) (var 1) (var 2))) 2)' \
  '(expanded-conjunct 1 ((Envelope (var 0))) 2)' \
  '(expanded-conjunct 1 ((Empty (var 0))) 1)' \
  '(expanded-conjunct 1 (((Relation likes) (var 0) (var 1))) 2)'; do
  expect_row "$test_dir/output/grounded-shapes.metta" "$row"
done

# Nested shapes also get concrete heads. Empty expressions must complete
# without a car/cdr error, and all earlier rows/supports remain present.
run_case grounded-nested "$fixture" 1 1 2 false
expect_row "$test_dir/output/grounded-nested.metta" '(expanded-conjunct 1 ((Envelope (Payload (var 0)))) 2)'
while IFS= read -r row; do
  expect_row "$test_dir/output/grounded-nested.metta" "$row"
done < "$test_dir/output/grounded-shapes.metta"

# Two concrete clause shapes plus one variable identification are depth 3.
# The supports count actual fact assignments, including repeated witnesses.
pair_fixture=$root/tests/fixed-depth-predicate-pairs.metta
run_case pair-before-join "$pair_fixture" 2 1 2 false
expect_count "$test_dir/output/pair-before-join.metta" 0
run_case pair-joined "$pair_fixture" 2 1 3 false
expect_count "$test_dir/output/pair-joined.metta" 5
for row in \
  '(expanded-conjunct 2 ((Likes (var 0) (var 1)) (Likes (var 0) (var 2))) 5)' \
  '(expanded-conjunct 2 ((Likes (var 0) (var 1)) (Likes (var 2) (var 1))) 5)' \
  '(expanded-conjunct 2 ((Owns (var 0) (var 1)) (Owns (var 0) (var 2))) 2)' \
  '(expanded-conjunct 2 ((Owns (var 0) (var 1)) (Owns (var 2) (var 1))) 4)' \
  '(expanded-conjunct 2 ((Owns (var 0) (var 1)) (Likes (var 0) (var 2))) 3)'; do
  expect_row "$test_dir/output/pair-joined.metta" "$row"
done

# The new mode still honors the raw-data support threshold during search.
run_case pair-threshold "$pair_fixture" 2 4 3 false
expect_count "$test_dir/output/pair-threshold.metta" 3
while IFS= read -r row; do
  expect_row "$test_dir/output/pair-joined.metta" "$row"
done < "$test_dir/output/pair-threshold.metta"

# A caller may use a filename without the optional .metta suffix.
run_case no-suffix "$fixture" 1 1 1 false ''
cmp "$test_dir/output/no-suffix" "$test_dir/output/grounded-shapes.metta" || fail 'output suffix changed conjunctions'

# Check internal search states through a direct, test-owned MORK invocation.
# The production launcher must never retain or publish these states.
check_search_states() {
  local name=$1 data=$2 size=$3 support=$4 depth=$5 allow=$6
  RUST_LOG=error timeout 30 "$mork_bin" convert metta metta '$' '[2] FACT _1' \
    "$data" "$test_dir/$name-facts.metta" --instrumentation 0 >"$test_dir/$name-prepare.log" 2>&1
  {
    printf '(INPUT MAX-SIZE %s)\n(INPUT MIN-SUPPORT %s)\n(INPUT DEPTH %s)\n' "$size" "$support" "$depth"
    printf '(INPUT ALLOW-VARIABLE-PREDICATES %s)\n' "$allow"
    cat <<'METTA'
(run-fixed-depth)
(exec (fd a000 start)
  (, (DEF fixed-depth-fn $p $t))
  (O (+ (exec (fd a010 start) $p $t))))
METTA
  } >"$test_dir/$name-config.metta"
  MM2_FACTORIZED_TRACE=1 RUST_LOG=error timeout 30 "$mork_bin" run "$test_dir/$name-config.metta" "$test_dir/$name-state.metta" \
    --aux-path "$test_dir/$name-facts.metta" \
    --aux-path "$root/src/fixed-depth.metta" \
    --aux-path "$root/src/fixed-depth-terms.metta" \
    --aux-path "$root/src/fixed-depth-canonical.metta" \
    --aux-path "$root/src/fixed-depth-output.metta" \
    --aux-path "$root/src/fixed-depth-support.metta" \
    --steps 100000 --instrumentation 0 >"$test_dir/$name-state.log" 2>&1
  awk -v cap="$depth" -v grounded="$([[ $allow == false ]] && echo 1 || echo 0)" \
    -f "$root/tests/check-fixed-depth-state.awk" "$test_dir/$name-state.metta"
  expect_row "$test_dir/$name-state.metta" '(fixed-depth-complete)'
  # These tiny fixtures should use indexed counting. The support suite checks
  # the factorized route on larger multiplicative queries separately.
  if rg -q '^count-factorized finish:' "$test_dir/$name-state.log"; then
    fail 'tiny fixture used factorized full-space scans'
  fi
  awk '/^\(expanded-conjunct /' "$test_dir/$name-state.metta" >"$test_dir/$name-extracted.metta"
  cmp "$test_dir/$name-extracted.metta" "$test_dir/output/$name.metta" || fail 'compact output changed MM2 conjunctions'
  expect_row "$test_dir/output/$name.metrics.tsv" \
    "$(awk '/^\(fd-seen / {n++} END {printf "evaluated_states\t%d", n}' "$test_dir/$name-state.metta")"
}
check_search_states grounded-nested "$fixture" 1 1 2 false
check_search_states pair-joined "$pair_fixture" 2 1 3 false

# Real nested invalid inputs exercise the fused validation call.
printf '%s\n' '(R (X (var 0)))' > "$test_dir/reserved.metta"
printf '%s\n' '(R (X $a $a))' > "$test_dir/native.metta"
for invalid in reserved native; do
  if TMPDIR="$test_dir/tmp" "$runner" "$test_dir/$invalid.metta" 1 1 1 false \
      "$test_dir/failures/$invalid.metta" >"$test_dir/$invalid.log" 2>&1; then
    fail "runner accepted $invalid variable in input"
  fi
  rg -Fq 'MM2 rejected the input or configuration' "$test_dir/$invalid.log" \
    || fail "unexpected failure for $invalid input"
  expect_clean_temp
done

# Reject missing/invalid flags before publishing either result file.
if "$runner" "$fixture" 1 1 1 "$test_dir/missing.metta" >"$test_dir/missing.log" 2>&1; then
  fail 'runner accepted a missing predicate flag'
fi
[[ ! -e $test_dir/missing.metta && ! -e $test_dir/missing.metrics.tsv && ! -e $test_dir/missing.metta.run ]] || fail 'missing flag created output'
for bad in yes True 0; do
  if "$runner" "$fixture" 1 1 1 "$bad" "$test_dir/invalid-$bad.metta" \
    >"$test_dir/invalid-$bad.log" 2>&1; then
    fail "runner accepted invalid predicate flag $bad"
  fi
  [[ ! -e $test_dir/invalid-$bad.metta && ! -e $test_dir/invalid-$bad.metrics.tsv && ! -e $test_dir/invalid-$bad.metta.run ]] || fail 'invalid flag created output'
done

# Incomplete/error states must never be mistaken for valid empty output.
cat >"$test_dir/fake-mork" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if [[ $1 == convert ]]; then
  printf '(FACT (Likes ana tea))\n' >"$7"
else
  case "$MM2_FAKE_STATE" in
    non-ground) printf '(fixed-depth-error non-ground-data)\n' >"$3" ;;
    pending) printf '(exec (unfinished) (, ) (O))\n' >"$3" ;;
    evaluation) printf '(fixed-depth-complete)\n' >"$3"; printf 'ERROR pure] err unexpected-input\n' >&2 ;;
  esac
fi
SH
chmod +x "$test_dir/fake-mork"
for failure in non-ground pending evaluation; do
  if TMPDIR="$test_dir/tmp" MORK_BIN="$test_dir/fake-mork" MM2_FAKE_STATE="$failure" \
    "$runner" "$fixture" 1 1 1 false "$test_dir/failures/$failure.metta" \
    >"$test_dir/fake-$failure.log" 2>&1; then
    fail "runner published failed $failure state"
  fi
  [[ -z $(find "$test_dir/failures" -mindepth 1 -print -quit) ]] || fail "$failure created result artifacts"
  expect_clean_temp
done
if TMPDIR="$test_dir/tmp" MM2_MAX_STEPS=1 "$runner" "$fixture" 1 1 1 false "$test_dir/failures/step-limit.metta" \
  >"$test_dir/step-limit.log" 2>&1; then
  fail 'runner accepted a real unfinished step-limited search'
fi
[[ -z $(find "$test_dir/failures" -mindepth 1 -print -quit) ]] || fail 'step limit created result artifacts'
expect_clean_temp

# A depth sweep keeps only the two useful files per completed depth.
TMPDIR="$test_dir/tmp" "$root/scripts/benchmark-depth-mm2.sh" "$pair_fixture" 2 1 false "$test_dir/benchmark" 2 3 \
  >"$test_dir/benchmark.log" 2>&1 || { cat "$test_dir/benchmark.log" >&2; fail 'compact benchmark failed'; }
[[ $(find "$test_dir/benchmark" -mindepth 1 | wc -l) == 4 ]] || fail 'benchmark retained extra artifacts'
for depth in 2 3; do
  expect_metrics "$test_dir/benchmark/depth-$depth.metrics.tsv" "$test_dir/benchmark/depth-$depth.metta" \
    "$pair_fixture" 2 1 "$depth" false
done
cmp "$test_dir/benchmark/depth-3.metta" "$test_dir/output/pair-joined.metta" || fail 'benchmark changed conjunctions'
expect_clean_temp

# MM2 itself requires a valid mode, even when callers bypass the shell runner.
for mode in missing invalid; do
  {
    printf '(INPUT MAX-SIZE 1)\n(INPUT MIN-SUPPORT 1)\n(INPUT DEPTH 1)\n'
    if [[ $mode == invalid ]]; then printf '(INPUT ALLOW-VARIABLE-PREDICATES yes)\n'; fi
    cat <<'METTA'
(FACT (Likes ana tea))
(run-fixed-depth)
(exec (fd a000 start)
  (, (DEF fixed-depth-fn $p $t))
  (O (+ (exec (fd a010 start) $p $t))))
METTA
  } >"$test_dir/raw-$mode.metta"
  RUST_LOG=error timeout 30 "$mork_bin" run "$test_dir/raw-$mode.metta" "$test_dir/raw-$mode-state.metta" \
    --aux-path "$root/src/fixed-depth.metta" \
    --aux-path "$root/src/fixed-depth-terms.metta" \
    --aux-path "$root/src/fixed-depth-canonical.metta" \
    --aux-path "$root/src/fixed-depth-output.metta" \
    --aux-path "$root/src/fixed-depth-support.metta" \
    --steps 100000 --instrumentation 0 >"$test_dir/raw-$mode.log" 2>&1
  expect_row "$test_dir/raw-$mode-state.metta" '(fixed-depth-error invalid-or-missing-input)'
  if rg -q '^\((fd-seen|expanded-conjunct|fixed-depth-complete)[ )]' "$test_dir/raw-$mode-state.metta"; then
    fail "MM2 started mining with $mode predicate mode"
  fi
done

printf 'PASS MM2 predicate modes: exact conjunctions, supports, depth ceilings, compact metrics, and failure cleanup\n'
