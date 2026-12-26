#!/usr/bin/env bash
# Deterministic randomized equivalence checks comparing the current miner
# against a baseline checkout (default: git ref origin/main or main) with no
# Python dependency. Uses fixed-seed awk PRNGs across K=2..6, flat binary,
# flat mixed-arity, both predicate modes, and nested fallback.
# Usage: scripts/test-fixed-depth-ordering-equivalence.sh [BASELINE_ROOT]
set -euo pipefail
export LC_ALL=C

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
[[ $# -le 1 ]] || { echo "Usage: $0 [BASELINE_ROOT]" >&2; exit 2; }
baseline_arg=${1-}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/newminer-ordering-equiv.XXXXXX")
trap 'status=$?; if (( status != 0 )); then echo "Failed test artifacts: $scratch" >&2; else rm -rf -- "$scratch"; fi' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
[[ -x $mork_bin ]] || fail "MORK executable not found: $mork_bin"

mkdir "$scratch/current" "$scratch/baseline"
cp "$root"/src/fixed-depth*.metta "$scratch/current/"
if [[ -n $baseline_arg ]]; then
  [[ -f $baseline_arg/src/fixed-depth.metta ]] || fail "missing baseline sources: $baseline_arg/src"
  cp "$baseline_arg"/src/fixed-depth*.metta "$scratch/baseline/"
else
  base_ref=""
  if git -C "$root" rev-parse --verify origin/main >/dev/null 2>&1; then
    base_ref="origin/main"
  elif git -C "$root" rev-parse --verify main >/dev/null 2>&1; then
    base_ref="main"
  else
    fail "provide BASELINE_ROOT (neither origin/main nor main ref found)"
  fi
  for m in fixed-depth fixed-depth-terms fixed-depth-canonical fixed-depth-output \
           fixed-depth-support fixed-depth-wide-canonical fixed-depth-wide; do
    git -C "$root" show "$base_ref:src/$m.metta" > "$scratch/baseline/$m.metta"
  done
fi

# Generate a deterministic random dataset using a pure awk LCG (no Python).
gen_dataset() {
  local seed=$1 mixed=$2 max_facts=$3 max_preds=$4 max_vals=$5 out=$6
  awk -v seed="$seed" -v mixed="$mixed" -v max_facts="$max_facts" \
      -v max_preds="$max_preds" -v max_vals="$max_vals" '
    function next_rand() {
      seed = (seed * 1103515245 + 12345) % 2147483648
      return seed
    }
    function randint(n) { return int(next_rand() % n) }
    BEGIN {
      np = 1 + randint(max_preds)
      nv = 2 + randint(max_vals - 1)
      nf = 2 + randint(max_facts - 1)
      if (nf < 2) nf = 2
      tries = 0
      count = 0
      while (count < nf && tries < nf * 8) {
        tries++
        p = "P" randint(np)
        arity = mixed ? (1 + randint(4)) : 2
        row = "(" p
        for (a = 0; a < arity; a++) row = row " v" randint(nv)
        row = row ")"
        if (!(row in seen)) {
          seen[row] = 1
          rows[++count] = row
        }
      }
      for (i = 1; i <= count; i++) print rows[i]
    }
  ' > "$out"
}

run_case() {
  local label=$1 data=$2 k=$3 support=$4 depth=$5 vp=$6 require_less=${7:-0}
  local facts="$scratch/facts.metta"
  RUST_LOG=error timeout 30 "$mork_bin" convert metta metta '$' '[2] FACT _1' \
    "$data" "$facts" --instrumentation 0 >/dev/null 2>&1 || fail "$label convert failed"

  local cfg="$scratch/params.metta"
  {
    printf '(INPUT MAX-SIZE %s)\n(INPUT MIN-SUPPORT %s)\n(INPUT DEPTH %s)\n' "$k" "$support" "$depth"
    printf '(INPUT ALLOW-VARIABLE-PREDICATES %s)\n' "$vp"
    cat <<'METTA'
(run-fixed-depth)
(exec (fd a000 start)
  (, (DEF fixed-depth-fn $p $t))
  (O (+ (exec (fd a010 start) $p $t))))
METTA
  } > "$cfg"

  local mod_canon=fixed-depth-canonical mod_supp=fixed-depth-support
  if (( k > 3 )); then
    mod_canon=fixed-depth-wide-canonical
    mod_supp=fixed-depth-wide
  fi

  local s
  for s in baseline current; do
    local state="$scratch/$s.state.metta" log="$scratch/$s.log"
    rm -f "$state" "$log"
    RUST_LOG=error timeout 150 "$mork_bin" run "$cfg" "$state" \
      --aux-path "$facts" \
      --aux-path "$scratch/$s/fixed-depth.metta" \
      --aux-path "$scratch/$s/fixed-depth-terms.metta" \
      --aux-path "$scratch/$s/$mod_canon.metta" \
      --aux-path "$scratch/$s/fixed-depth-output.metta" \
      --aux-path "$scratch/$s/$mod_supp.metta" \
      --steps 50000000 --instrumentation 0 >"$log" 2>&1 || fail "$label ($s) timed out or failed"
    rg -Fxq '(fixed-depth-complete)' "$state" || fail "$label ($s) incomplete"
    ! rg -q '(TRACE|ERROR) pure\] err |panicked at' "$log" || fail "$label ($s) evaluation error"
    ! rg -q '^\((exec |fixed-depth-error[ )]|fd-(wc-saved|wc-gt|has-wc|pair-cand|arg-exp|has-bound|arg-list|chk-arg|flat-walk|nested|data-type|small-clause|keep-variable)[ )])' "$state" \
      || fail "$label ($s) leftover work/temp atoms"
    awk '/^\(expanded-conjunct /' "$state" | sort > "$scratch/$s.out"
  done

  diff -u "$scratch/baseline.out" "$scratch/current.out" || fail "$label output mismatch"
  local bseen cseen rows
  bseen=$(awk '/^\(fd-seen / { n++ } END { print n + 0 }' "$scratch/baseline.state.metta")
  cseen=$(awk '/^\(fd-seen / { n++ } END { print n + 0 }' "$scratch/current.state.metta")
  rows=$(wc -l < "$scratch/current.out")
  (( cseen <= bseen )) || fail "$label increased states: $bseen -> $cseen"
  # A baseline that already uses canonical ordering can visit the same
  # wide states. Keep strict reductions against the pre-ordering miner.
  if (( require_less == 1 )) && ! rg -Fxq '(fd-flat-data true)' "$scratch/baseline.state.metta"; then
    (( cseen < bseen )) || fail "$label expected fewer states, got $bseen -> $cseen"
  fi
  TOTAL_CASES=$((TOTAL_CASES + 1))
  if (( rows > 0 )); then NONEMPTY_CASES=$((NONEMPTY_CASES + 1)); fi
  if (( cseen < bseen )); then FEWER_STATE_CASES=$((FEWER_STATE_CASES + 1)); fi
}

TOTAL_CASES=0
NONEMPTY_CASES=0
FEWER_STATE_CASES=0

# Check a fixed ceiling even when the baseline already has both optimizations.
# The original miner visited 90 states here and canonical ordering alone 53.
run_case connected-pairs "$root/tests/fixed-depth-connected.metta" 2 2 5 false
rg -Fxq '(fd-flat-small)' "$scratch/current.state.metta" || fail "connected growth was inactive"
(( $(rg -c '^\(fd-seen ' "$scratch/current.state.metta") <= 29 )) || fail "connected pair pruning regressed"
[[ $(wc -l < "$scratch/current.out") == 10 ]] || fail "expected ten connected pairs"

# 1. Small K=2,3 flat binary (12 deterministic seeded datasets).
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  seed=$((1000 + i * 7919))
  gen_dataset "$seed" 0 9 3 4 "$scratch/ds.metta"
  k=$(( (i % 2) + 2 ))
  s=$(( (i % 3) + 1 ))
  if (( i % 2 == 1 )); then vp=false; else vp=true; fi
  if (( k == 2 )); then
    d=$(( 3 + (i % 3) ))
  elif [[ $vp == false ]]; then
    d=$(( 5 + (i % 2) ))
  else
    d=5
  fi
  run_case "flat-bin-$i-K$k-S$s-D$d-vp$vp" "$scratch/ds.metta" "$k" "$s" "$d" "$vp" 0
done
echo "PASS flat binary K=2,3 ($TOTAL_CASES cases so far)"

# 2. Small K=2,3 flat mixed-arity 1..4 (12 deterministic seeded datasets).
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  seed=$((2000 + i * 6271))
  gen_dataset "$seed" 1 7 3 3 "$scratch/ds.metta"
  k=$(( (i % 2) + 2 ))
  s=$(( (i % 2) + 1 ))
  if (( i % 2 == 1 )); then vp=false; else vp=true; fi
  if (( k == 2 )); then d=$(( 3 + (i % 2) )); else d=5; fi
  run_case "flat-mix-$i-K$k-S$s-D$d-vp$vp" "$scratch/ds.metta" "$k" "$s" "$d" "$vp" 0
done
echo "PASS flat mixed-arity K=2,3 ($TOTAL_CASES cases so far)"

# 3. Wide K=4, 5, 6 flat binary, flat mixed-arity, and unary (for fast vp=true at 2*K).
# Uses compact deterministic fixtures so both baseline and current finish quickly.
# (Full binary/mixed vp=true at D=2*K exceeds 60s in baseline even on 1 fact.)
printf '(P0 v0 v0)\n' > "$scratch/wide-bin.metta"
printf '(P0 v0)\n(P1 v0 v1)\n' > "$scratch/wide-mix.metta"
printf '(P0 v0)\n' > "$scratch/wide-un1.metta"
printf '(A a)\n(B a)\n' > "$scratch/wide-un2.metta"

# K=4: both modes, binary/mixed/unary, depths 2K-1 and 2K.
run_case "wide-bin-K4-D7-vpfalse" "$scratch/wide-bin.metta" 4 1 7 false 0
run_case "wide-bin-K4-D8-vpfalse" "$scratch/wide-bin.metta" 4 1 8 false 1
run_case "wide-bin-K4-D7-vptrue" "$scratch/wide-bin.metta" 4 1 7 true 0
run_case "wide-mix-K4-D7-vpfalse" "$scratch/wide-mix.metta" 4 1 7 false 0
run_case "wide-mix-K4-D8-vpfalse" "$scratch/wide-mix.metta" 4 1 8 false 1
run_case "wide-mix-K4-D7-vptrue" "$scratch/wide-mix.metta" 4 1 7 true 0
run_case "wide-un2-K4-D8-vptrue" "$scratch/wide-un2.metta" 4 1 8 true 1

# K=5: both modes, binary/mixed/unary, depths 2K-1 and 2K.
run_case "wide-bin-K5-D9-vpfalse" "$scratch/wide-bin.metta" 5 1 9 false 0
run_case "wide-bin-K5-D10-vpfalse" "$scratch/wide-bin.metta" 5 1 10 false 1
run_case "wide-mix-K5-D9-vpfalse" "$scratch/wide-mix.metta" 5 1 9 false 0
run_case "wide-mix-K5-D10-vpfalse" "$scratch/wide-mix.metta" 5 1 10 false 1
run_case "wide-un1-K5-D9-vptrue" "$scratch/wide-un1.metta" 5 1 9 true 0
run_case "wide-un1-K5-D10-vptrue" "$scratch/wide-un1.metta" 5 1 10 true 1

# K=6: both modes, binary/mixed/unary, depths 2K-1 (and vp=true at 2K).
run_case "wide-bin-K6-D11-vpfalse" "$scratch/wide-bin.metta" 6 1 11 false 0
run_case "wide-mix-K6-D11-vpfalse" "$scratch/wide-mix.metta" 6 1 11 false 0
run_case "wide-un1-K6-D11-vptrue" "$scratch/wide-un1.metta" 6 1 11 true 0
run_case "wide-un1-K6-D12-vptrue" "$scratch/wide-un1.metta" 6 1 12 true 1
echo "PASS wide K=4,5,6 flat binary, mixed-arity, and unary cases in both predicate modes"

# 4. Nested fallback parity on tests/fixed-nested.metta.
for vp in false true; do
  run_case "nested-K2-D4-vp$vp" "$root/tests/fixed-nested.metta" 2 2 4 "$vp" 0
done
! rg -Fxq '(fd-flat-data true)' "$scratch/current.state.metta" || fail "fixed-nested triggered flat mode"

(( NONEMPTY_CASES > 0 )) || fail "no nonempty test cases"
echo "PASS ordering equivalence: $TOTAL_CASES/$TOTAL_CASES exact matches ($NONEMPTY_CASES nonempty, $FEWER_STATE_CASES reduced states)"
