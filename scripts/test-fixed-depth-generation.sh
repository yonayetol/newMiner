#!/usr/bin/env bash
# Generation and depth-budget regression. Optionally compare a pre-change
# source snapshot: test-fixed-depth-generation.sh /path/to/baseline-root
set -euo pipefail
export LC_ALL=C
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
[[ $# -le 1 ]] || { echo "Usage: $0 [BASELINE_ROOT]" >&2; exit 2; }
baseline=${1-}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/newminer-generation-tests.XXXXXX")
trap 'status=$?; if (( status != 0 )); then echo "Failed test artifacts: $scratch" >&2; else rm -rf -- "$scratch"; fi' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
expect_row() { rg -Fxq -- "$2" "$1" || fail "missing row in $1: $2"; }
[[ -x $mork_bin ]] || fail "MORK executable not found: $mork_bin"

# Keep this test internally consistent if a developer edits sources while it
# runs. The optional oracle is an explicitly supplied source tree, never a
# hardcoded local temporary path or a reimplementation of mining in shell.
mkdir "$scratch/current"
cp "$root"/src/fixed-depth*.metta "$scratch/current/"
if [[ -n $baseline ]]; then
  [[ -f $baseline/src/fixed-depth.metta ]] || fail "missing baseline sources: $baseline/src"
  mkdir "$scratch/baseline"
  cp "$baseline"/src/fixed-depth*.metta "$scratch/baseline/"
fi

RUST_LOG=error timeout 30 "$mork_bin" convert metta metta '$' '[2] FACT _1' \
  "$root/tests/fixed-depth-generation-data.metta" "$scratch/facts.metta" \
  --instrumentation 0 >"$scratch/convert.log" 2>&1
RUST_LOG=error timeout 30 "$mork_bin" convert metta metta '$' '[2] FACT _1' \
  "$root/tests/fixed-depth-predicate-pairs.metta" "$scratch/mixed-facts.metta" \
  --instrumentation 0 >"$scratch/convert-mixed.log" 2>&1

run_mm2() {
  local source=$1 name=$2 config=$3 facts=${4:-$scratch/facts.metta}
  local aux=() module
  for module in fixed-depth fixed-depth-terms fixed-depth-canonical fixed-depth-output fixed-depth-support; do
    aux+=(--aux-path "$scratch/$source/$module.metta")
  done
  RUST_LOG=error timeout 60 "$mork_bin" run "$config" "$scratch/$name.state.metta" \
    --aux-path "$facts" "${aux[@]}" --steps 1000000 --instrumentation 0 \
    >"$scratch/$name.log" 2>&1 || { cat "$scratch/$name.log" >&2; fail "$name did not complete"; }
  if rg -q '(TRACE|ERROR) pure\] err |panicked at' "$scratch/$name.log"; then
    cat "$scratch/$name.log" >&2
    fail "$name evaluation failed"
  fi
  if rg -q '^\((exec |fixed-depth-error[ )]|fd-(small-clause|keep-variable|isolated|connected|have-growth|have-outputs|next-level|data-signature)[ )])' "$scratch/$name.state.metta"; then
    fail "$name left pending work or an input error"
  fi
}

compare_baseline() {
  local name=$1 config=$2 facts=${3:-$scratch/facts.metta} source
  [[ -n $baseline ]] || return 0
  run_mm2 baseline "baseline-$name" "$config" "$facts"
  expect_row "$scratch/baseline-$name.state.metta" '(fixed-depth-complete)'
  for source in current baseline; do
    awk '/^\(expanded-conjunct /' "$scratch/$source-$name.state.metta" | sort >"$scratch/$source-$name.outputs"
    awk '/^\(fd-seen /' "$scratch/$source-$name.state.metta" | sort >"$scratch/$source-$name.seen"
  done
  diff -u "$scratch/baseline-$name.outputs" "$scratch/current-$name.outputs"
  # Pruning skips states which cannot lead to an output by the ceiling. A
  # doomed state may lose its shortest path yet be generated later through
  # another parent. Retained patterns must exist in the unpruned oracle, and
  # pruning cannot produce a shorter path. Per-run checks enforce the cap.
  awk '
    {depth = $2; pattern = $0; sub(/^\(fd-seen [0-9]+ /, "", pattern)}
    NR == FNR {baseline[pattern] = depth; next}
    !(pattern in baseline) || depth < baseline[pattern] {print; failed = 1}
    END {exit failed}
  ' "$scratch/baseline-$name.seen" "$scratch/current-$name.seen" \
    >"$scratch/$name.unexpected-seen" || {
      cat "$scratch/$name.unexpected-seen" >&2
      fail "$name introduced a state or shorter depth absent from the baseline"
    }
}

run_mm2 current bridges "$root/tests/fixed-depth-bridge-pairs.metta"
cat > "$scratch/expected-bridges" <<'EOF'
(bridge ((R (var 0) (var 1)) (S (var 1)) (T (var 2))) 0 2)
(bridge ((R (var 0) (var 1)) (S (var 1)) (T (var 2))) 1 2)
(bridge ((U (var 0)) (V (var 1)) (W (var 1) (var 2))) 0 1)
(bridge ((U (var 0)) (V (var 1)) (W (var 1) (var 2))) 0 2)
(bridge ((X (var 0) (var 1)) (Y (var 2)) (Z (var 3))) 0 2)
(bridge ((X (var 0) (var 1)) (Y (var 2)) (Z (var 3))) 0 3)
(bridge ((X (var 0) (var 1)) (Y (var 2)) (Z (var 3))) 1 2)
(bridge ((X (var 0) (var 1)) (Y (var 2)) (Z (var 3))) 1 3)
(bridge ((X (var 0) (var 1)) (Y (var 2)) (Z (var 3))) 2 3)
EOF
awk '/^\(bridge /' "$scratch/bridges.state.metta" | sort > "$scratch/actual-bridges"
diff -u "$scratch/expected-bridges" "$scratch/actual-bridges"
echo 'PASS tight generation only joins separate components'

for allow in false true; do
  config=$scratch/generation-$allow.metta
  printf '(fd-predicate-mode %s)\n' "$allow" >"$config"
  cat "$root/tests/fixed-depth-generation.metta" >>"$config"
  run_mm2 current "current-generation-$allow" "$config"
  state=$scratch/current-generation-$allow.state.metta
  # A full-fact request has the indexed pair ((var 0) (var 0)). Inspecting
  # requests, instead of execution time, directly guards the scaling fix.
  if rg '^\(generation-domain ' "$state" | rg -q ' \(\(var 0\) \(var 0\)\)\)$'; then
    fail "$allow mode still requested a full-fact domain for a whole-clause slot"
  fi
  expect_row "$state" '(generation-domain 0 ((var 0) (Wrap (var 0))) 0 ((Wrap (var 0)) (var 0)))'
  expect_row "$state" '(generation-observation 0 ((var 0) (Wrap (var 0))) 0 (Inner a b c d))'
  if [[ $allow == false ]]; then
    expect_row "$state" '(fd-work 1 ((Wrap (Inner (var 0) (var 1) (var 2) (var 3))) (Inner (var 0) (var 1) (var 2) (var 3))))'
  else
    expect_row "$state" '(fd-work 1 ((Wrap ((var 0) (var 1) (var 2) (var 3) (var 4))) ((var 0) (var 1) (var 2) (var 3) (var 4))))'
  fi
  if [[ -n $baseline ]]; then
    run_mm2 baseline "baseline-generation-$allow" "$config"
    for source in current baseline; do
      awk '/^\(fd-work /' "$scratch/$source-generation-$allow.state.metta" | sort >"$scratch/$source-generation-$allow.work"
    done
    diff -u "$scratch/baseline-generation-$allow.work" "$scratch/current-generation-$allow.work"
  fi
  printf 'PASS generation %s: no whole-clause domain scan; shared nested shapes preserved\n' "$allow"

  for size in 1 2 3; do
    depth=3
    if (( size == 1 )); then depth=2; fi
    config=$scratch/k$size-$allow.metta
    {
      printf '(INPUT MAX-SIZE %s)\n(INPUT MIN-SUPPORT 1)\n(INPUT DEPTH %s)\n' "$size" "$depth"
      printf '(INPUT ALLOW-VARIABLE-PREDICATES %s)\n' "$allow"
      cat <<'METTA'
(run-fixed-depth)
(exec (fd a000 start)
  (, (DEF fixed-depth-fn $p $t))
  (O (+ (exec (fd a010 start) $p $t))))
METTA
    } >"$config"
    run_mm2 current "current-k$size-$allow" "$config"
    state=$scratch/current-k$size-$allow.state.metta
    expect_row "$state" '(fixed-depth-complete)'
    awk -v cap="$depth" -v grounded="$([[ $allow == false ]] && echo 1 || echo 0)" \
      -f "$root/tests/check-fixed-depth-state.awk" "$state"
    if rg -Fxq '(fd-flat-small)' "$state"; then
      fail "nested facts enabled flat-only growth"
    fi
    if (( size == 1 )); then
      if [[ $allow == false ]]; then
        expect_row "$state" '(expanded-conjunct 1 ((R (var 0) (var 1))) 2)'
        expect_row "$state" '(expanded-conjunct 1 (((Rel kind) (var 0) (var 1))) 1)'
        expect_row "$state" '(expanded-conjunct 1 ((Wrap (Inner (var 0) (var 1) (var 2) (var 3)))) 2)'
      else
        expect_row "$state" '(expanded-conjunct 1 (((var 0) (var 1) (var 2))) 4)'
        expect_row "$state" '(expanded-conjunct 1 (((var 0) ((var 1) (var 2) (var 3) (var 4) (var 5)))) 2)'
      fi
    elif (( size == 2 )); then
      if [[ $allow == false ]]; then
        expect_row "$state" '(expanded-conjunct 2 ((R (var 0) (var 1)) (R (var 0) (var 2))) 4)'
      else
        expect_row "$state" '(expanded-conjunct 2 (((var 0) (var 1) (var 2)) ((var 3) (var 1) (var 4))) 16)'
      fi
    else
      [[ $(rg -c '^\(fd-seen ' "$state") == 1 ]] \
        || fail "K3 depth3 $allow did not prune the unreachable root frontier"
      expect_row "$state" '(fd-seen 0 ((var 0) (var 1) (var 2)))'
    fi
    compare_baseline "k$size-$allow" "$config"
    awk -v size="$size" -v depth="$depth" -v allow="$allow" '
      /^\(fd-seen / {states++} /^\(expanded-conjunct / {outputs++}
      END {printf "PASS generic K%d depth%d %s: %d evaluated states, %d conjunctions\n", size, depth, allow, states, outputs}
    ' "$state"
  done

  # Positive K3 coverage at the first productive depth, using two predicates
  # and five facts. This tests budget pruning on actual three-clause outputs.
  config=$scratch/mixed-k3-$allow.metta
  {
    printf '(INPUT MAX-SIZE 3)\n(INPUT MIN-SUPPORT 1)\n(INPUT DEPTH 5)\n'
    printf '(INPUT ALLOW-VARIABLE-PREDICATES %s)\n' "$allow"
    cat <<'METTA'
(run-fixed-depth)
(exec (fd a000 start)
  (, (DEF fixed-depth-fn $p $t))
  (O (+ (exec (fd a010 start) $p $t))))
METTA
  } >"$config"
  run_mm2 current "current-mixed-k3-$allow" "$config" "$scratch/mixed-facts.metta"
  state=$scratch/current-mixed-k3-$allow.state.metta
  expect_row "$state" '(fixed-depth-complete)'
  awk -v cap=5 -v grounded="$([[ $allow == false ]] && echo 1 || echo 0)" \
    -f "$root/tests/check-fixed-depth-state.awk" "$state"
  if [[ $allow == false ]]; then
    expect_row "$state" '(expanded-conjunct 3 ((Likes (var 0) (var 1)) (Likes (var 0) (var 2)) (Likes (var 0) (var 3))) 9)'
    expect_row "$state" '(expanded-conjunct 3 ((Owns (var 0) (var 1)) (Likes (var 0) (var 2)) (Likes (var 0) (var 3))) 5)'
  else
    expect_row "$state" '(expanded-conjunct 3 (((var 0) (var 1) (var 2)) ((var 3) (var 1) (var 4)) ((var 5) (var 1) (var 6))) 35)'
  fi
  compare_baseline "mixed-k3-$allow" "$config" "$scratch/mixed-facts.metta"
  awk -v allow="$allow" '
    /^\(fd-seen / {states++} /^\(expanded-conjunct / {outputs++}
    END {printf "PASS mixed predicates K3 depth5 %s: %d evaluated states, %d conjunctions\n", allow, states, outputs}
  ' "$state"
done
# A rare fixed clause (only ana has water) can still participate in
# a frequent pair. Only its one-variable descendants have support <= 1.
RUST_LOG=error timeout 30 "$mork_bin" convert metta metta '$' '[2] FACT _1' \
  "$root/tests/fixed-depth-connected.metta" "$scratch/flat.metta" \
  --instrumentation 0 >"$scratch/convert-flat.log" 2>&1
for spec in '2 5 2' '3 6 2' '2 5 7'; do
  read -r k depth support <<<"$spec"
  name=flat-$k-$depth-$support
  config=$scratch/$name.metta
  sed -e "s/MAX-SIZE 3/MAX-SIZE $k/" -e "s/MIN-SUPPORT 1/MIN-SUPPORT $support/" \
      -e "s/DEPTH 5/DEPTH $depth/" "$scratch/mixed-k3-false.metta" >"$config"
  run_mm2 current "current-$name" "$config" "$scratch/flat.metta"
  state=$scratch/current-$name.state.metta
  expect_row "$state" '(fixed-depth-complete)'
  expect_row "$state" '(fd-flat-data true)'
  expect_row "$state" '(fd-flat-small)'
  awk -v cap="$depth" -v grounded=1 -f "$root/tests/check-fixed-depth-state.awk" "$state"
  if [[ $spec == '2 5 2' ]]; then
    expect_row "$state" '(expanded-conjunct 2 ((R (var 0) (var 1)) (R (var 0) water)) 3)'
    expect_row "$state" '(expanded-conjunct 2 ((R (var 0) tea) (R (var 0) coffee)) 2)'
  fi
  compare_baseline "$name" "$config" "$scratch/flat.metta"
  echo "PASS flat connected growth K$k depth $depth support $support"
done

# The last-step shortcut for R(x,y), R(x,a), R(b,y) must still allow
# merging x and y before binding both leaves at a deeper ceiling.
printf '(FACT (R a a))\n(FACT (R a b))\n(FACT (R b a))\n(FACT (R b b))\n' >"$scratch/loops.metta"
sed 's/DEPTH 5/DEPTH 8/' "$scratch/mixed-k3-false.metta" >"$scratch/deep.metta"
run_mm2 current current-deep "$scratch/deep.metta" "$scratch/loops.metta"
state=$scratch/current-deep.state.metta
expect_row "$state" '(fixed-depth-complete)'
expect_row "$state" '(expanded-conjunct 3 ((R (var 0) (var 0)) (R (var 0) a) (R b (var 0))) 2)'
[[ $(rg -c '^\(expanded-conjunct ' "$state") == 90 ]] || fail "expected 90 depth-8 conjunctions"
compare_baseline deep "$scratch/deep.metta" "$scratch/loops.metta"
echo 'PASS self-loops and late leaf bindings at depth 8'

if [[ -n $baseline ]]; then
  printf 'PASS baseline parity for generated children, conjunctions and supports. Evaluated patterns form a subset.\n'
fi
