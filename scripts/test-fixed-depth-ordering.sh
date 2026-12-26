#!/usr/bin/env bash
# Targeted regressions for canonical specialization ordering:
# - flat vs nested detection (fd-flat-data)
# - leftmost unshared whole-clause expansion
# - shared whole-clause fallback
# - constant-binding blocks variable merges (small K<=3 arbitrary arity and wide K>=4)
# - exact nested-input bridge-pair parity against baseline (and hardcoded oracle)
# - cleanup of all temporary ordering atoms
# Usage: scripts/test-fixed-depth-ordering.sh [BASELINE_ROOT]
set -euo pipefail
export LC_ALL=C

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
[[ $# -le 1 ]] || { echo "Usage: $0 [BASELINE_ROOT]" >&2; exit 2; }
baseline=${1-}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/newminer-ordering-tests.XXXXXX")
trap 'status=$?; if (( status != 0 )); then echo "Failed test artifacts: $scratch" >&2; else rm -rf -- "$scratch"; fi' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
[[ -x $mork_bin ]] || fail "MORK executable not found: $mork_bin"

mkdir "$scratch/current"
cp "$root"/src/fixed-depth*.metta "$scratch/current/"
if [[ -n $baseline ]]; then
  [[ -f $baseline/src/fixed-depth.metta ]] || fail "missing baseline sources: $baseline/src"
  mkdir "$scratch/baseline"
  cp "$baseline"/src/fixed-depth*.metta "$scratch/baseline/"
fi

run_probe() {
  local source=$1 name=$2 kind=$3 config=$4
  local aux=(
    --aux-path "$scratch/$source/fixed-depth.metta"
    --aux-path "$scratch/$source/fixed-depth-terms.metta"
    --aux-path "$scratch/$source/fixed-depth-output.metta"
  )
  if [[ $kind == wide ]]; then
    aux+=(
      --aux-path "$scratch/$source/fixed-depth-wide-canonical.metta"
      --aux-path "$scratch/$source/fixed-depth-wide.metta"
    )
  else
    aux+=(
      --aux-path "$scratch/$source/fixed-depth-canonical.metta"
      --aux-path "$scratch/$source/fixed-depth-support.metta"
    )
  fi
  RUST_LOG=error timeout 60 "$mork_bin" run "$config" "$scratch/$name.state.metta" \
    "${aux[@]}" --steps 2000000 --instrumentation 0 \
    >"$scratch/$name.log" 2>&1 || { cat "$scratch/$name.log" >&2; fail "$name failed"; }
  if rg -q '(TRACE|ERROR) pure\] err |panicked at' "$scratch/$name.log"; then
    cat "$scratch/$name.log" >&2
    fail "$name evaluation error"
  fi
  if rg -q '^\((exec |fixed-depth-error[ )]|fd-(wc-saved|wc-gt|has-wc|pair-cand|arg-exp|has-bound|arg-list|chk-arg|flat-walk|nested|data-type|small-clause|keep-variable)[ )])' \
      "$scratch/$name.state.metta"; then
    fail "$name left pending work or temporary ordering atoms"
  fi
}

# 1. Flatness detector: true on flat facts, absent on nested facts.
cat > "$scratch/flat-detect.metta" <<'EOF'
(fd-config 3 1 5)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (A a b))
(FACT (B a b c))
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
EOF
run_probe current flat-detect small "$scratch/flat-detect.metta"
rg -Fxq '(fd-flat-data true)' "$scratch/flat-detect.state.metta" || fail "flat dataset missing (fd-flat-data true)"
! rg -Fxq '(fd-flat-small)' "$scratch/flat-detect.state.metta" || fail "ternary input enabled connected growth"

cat > "$scratch/nested-detect.metta" <<'EOF'
(fd-config 3 1 5)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (Wrap (Inner a b)))
(FACT (A a b))
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
EOF
run_probe current nested-detect small "$scratch/nested-detect.metta"
! rg -Fxq '(fd-flat-data true)' "$scratch/nested-detect.state.metta" || fail "nested dataset falsely set (fd-flat-data true)"
for fact in '((Relation likes) a b)' '(R a (T b))' '(R a b c (T d))'; do
  sed "s/(Wrap (Inner a b))/$fact/" "$scratch/nested-detect.metta" > "$scratch/nested-extra.metta"
  run_probe current nested-extra small "$scratch/nested-extra.metta"
  ! rg -q '^\(fd-flat-(data true|small)\)$' "$scratch/nested-extra.state.metta" \
    || fail "nested predicate or argument enabled ordering for $fact"
done
sed -e 's/fd-predicate-mode false/fd-predicate-mode true/' -e 's/(B a b c)/(B a)/' \
  "$scratch/flat-detect.metta" > "$scratch/variable.metta"
run_probe current variable small "$scratch/variable.metta"
rg -Fxq '(fd-flat-data true)' "$scratch/variable.state.metta" || fail "variable predicates lost flat ordering"
! rg -Fxq '(fd-flat-small)' "$scratch/variable.state.metta" || fail "variable predicates enabled connected growth"
echo 'PASS flat, nested, mixed arity and variable predicate detection'

# 2. Whole-clause leftmost-only ordering and shared whole-clause fallback.
cat > "$scratch/wc-order.metta" <<'EOF'
(fd-config 3 1 99)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (R a b))
(fd-can-grow 0 ((var 0) (var 1) (var 2)) true)
(fd-can-grow 1 ((R (var 0) (var 1)) (var 2) (var 3)) true)
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
(exec (fd s000 gen) (, (DEF fd-generate-fn $p $t)) (O (+ (exec (fd s001 gen) $p $t))))
(exec (fd s173 inspect-wc) (, (fd-whole-clause $d $p $v)) (O (+ (wc-chosen $d $p $v))))
(exec (fd s249 inspect-pair) (, (fd-pair $d $p $v $w true)) (O (+ (bridge $d $p $v $w))))
EOF
run_probe current wc-order small "$scratch/wc-order.metta"
rg -Fxq '(fd-flat-small)' "$scratch/wc-order.state.metta" || fail "binary facts missed connected growth"
awk '/^\(wc-chosen /' "$scratch/wc-order.state.metta" | sort > "$scratch/wc-order.actual"
cat > "$scratch/wc-order.expected" <<'EOF'
(wc-chosen 0 ((var 0) (var 1) (var 2)) 0)
(wc-chosen 1 ((R (var 0) (var 1)) (var 2) (var 3)) 2)
EOF
diff -u "$scratch/wc-order.expected" "$scratch/wc-order.actual"
! rg -q '^\(bridge ' "$scratch/wc-order.state.metta" || fail "whole-clause state emitted variable merge"
echo 'PASS leftmost whole-clause ordering blocks other merges'

# Shared whole-clause variable (defensive guard): all whole-clause slots remain eligible.
cat > "$scratch/wc-shared.metta" <<'EOF'
(fd-config 3 1 99)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (R a b))
(fd-can-grow 0 ((var 0) (R (var 0)) (var 1)) true)
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
(exec (fd s000 gen) (, (DEF fd-generate-fn $p $t)) (O (+ (exec (fd s001 gen) $p $t))))
(exec (fd s173 inspect-wc) (, (fd-whole-clause $d $p $v)) (O (+ (wc-chosen $d $p $v))))
EOF
run_probe current wc-shared small "$scratch/wc-shared.metta"
awk '/^\(wc-chosen /' "$scratch/wc-shared.state.metta" | sort > "$scratch/wc-shared.actual"
cat > "$scratch/wc-shared.expected" <<'EOF'
(wc-chosen 0 ((var 0) (R (var 0)) (var 1)) 0)
(wc-chosen 0 ((var 0) (R (var 0)) (var 1)) 1)
EOF
diff -u "$scratch/wc-shared.expected" "$scratch/wc-shared.actual"
echo 'PASS shared whole-clause variable falls back to all placeholders'

# 3. Small K<=3 constant-binding restriction across binary, ternary, and 4-ary flat clauses.
cat > "$scratch/small-bound.metta" <<'EOF'
(fd-config 3 1 99)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (P2 a b))
(FACT (P3 a b c))
(FACT (P4 a b c d))
(fd-can-grow 4 ((P2 (var 0) a) (P2 (var 1) (var 2))) true)
(fd-can-grow 4 ((P3 (var 0) (var 1) c) (P2 (var 2) (var 3))) true)
(fd-can-grow 4 ((P4 (var 0) (var 1) (var 2) d) (P2 (var 3) (var 4))) true)
(fd-can-grow 4 ((P2 (var 0) (var 1)) (P2 (var 2) (var 3))) true)
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
(exec (fd s000 gen) (, (DEF fd-generate-fn $p $t)) (O (+ (exec (fd s001 gen) $p $t))))
(exec (fd s249 inspect-pair) (, (fd-pair $d $p $v $w true)) (O (+ (bridge $d $p $v $w))))
EOF
run_probe current small-bound small "$scratch/small-bound.metta"
awk '/^\(bridge /' "$scratch/small-bound.state.metta" | sort > "$scratch/small-bound.actual"
cat > "$scratch/small-bound.expected" <<'EOF'
(bridge 4 ((P2 (var 0) (var 1)) (P2 (var 2) (var 3))) 0 1)
(bridge 4 ((P2 (var 0) (var 1)) (P2 (var 2) (var 3))) 0 2)
(bridge 4 ((P2 (var 0) (var 1)) (P2 (var 2) (var 3))) 0 3)
(bridge 4 ((P2 (var 0) (var 1)) (P2 (var 2) (var 3))) 1 2)
(bridge 4 ((P2 (var 0) (var 1)) (P2 (var 2) (var 3))) 1 3)
(bridge 4 ((P2 (var 0) (var 1)) (P2 (var 2) (var 3))) 2 3)
EOF
diff -u "$scratch/small-bound.expected" "$scratch/small-bound.actual"
echo 'PASS small path blocks merges after constant bind (2/3/4-ary) and preserves unbound merges'

# 4. Wide K>=4 tight bridge path respects constant-binding restriction (Review #1).
cat > "$scratch/wide-bound.metta" <<'EOF'
(fd-config 4 1 7)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (A a b))
(FACT (B b c))
(FACT (C c d))
(FACT (D d e))
(fd-work 5 ((A (var 0) a) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))))
(fd-work 6 ((A (var 0) a) (B (var 0) (var 1)) (C (var 2) (var 3)) (D (var 3) (var 4))))
(fd-work 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))))
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
(exec (fd c001 test) (, (DEF fd-count-fn $p $t)) (O (+ (exec (fd c030 count) $p $t))))
(exec (fd s000 start) (, (fd-work $d $p)) (O (+ (fd-grow $d $p))))
(exec (fd s000 gen) (, (DEF fd-generate-fn $p $t)) (O (+ (exec (fd s001 gen) $p $t))))
(exec (fd s249 inspect-pair) (, (fd-pair $d $p $v $w true)) (O (+ (bridge $d $p $v $w))))
EOF
run_probe current wide-bound wide "$scratch/wide-bound.metta"
awk '/^\(bridge /' "$scratch/wide-bound.state.metta" | sort > "$scratch/wide-bound.actual"
cat > "$scratch/wide-bound.expected" <<'EOF'
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 0 3)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 0 4)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 0 5)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 1 3)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 1 4)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 1 5)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 2 3)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 2 4)
(bridge 6 ((A (var 0) (var 1)) (B (var 1) (var 2)) (C (var 3) (var 4)) (D (var 4) (var 5))) 2 5)
EOF
diff -u "$scratch/wide-bound.expected" "$scratch/wide-bound.actual"
echo 'PASS wide tight bridge path blocks merges after constant bind and preserves unbound bridges'

# 5. Nested-input bridge-pair parity for BOTH small K<=3 and wide K>=4 (Review #2).
cat > "$scratch/wide-nested-bridges.metta" <<'EOF'
(fd-config 4 1 7)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (Wrap (Inner a b)))
(FACT (R a b))
(FACT (S b c))
(FACT (T c d))
(fd-work 5 ((var 0) (R (var 1) (var 2)) (S (var 2) (var 3)) (T (var 3) (var 4))))
(fd-work 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))))
(fd-work 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))))
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
(exec (fd c001 test) (, (DEF fd-count-fn $p $t)) (O (+ (exec (fd c030 count) $p $t))))
(exec (fd s000 start) (, (fd-work $d $p)) (O (+ (fd-grow $d $p))))
(exec (fd s000 gen) (, (DEF fd-generate-fn $p $t)) (O (+ (exec (fd s001 gen) $p $t))))
(exec (fd s249 inspect-pair) (, (fd-pair $d $p $v $w true)) (O (+ (bridge $d $p $v $w))))
EOF
run_probe current wide-nested-bridges wide "$scratch/wide-nested-bridges.metta"
awk '/^\(bridge /' "$scratch/wide-nested-bridges.state.metta" | sort > "$scratch/wide-nested-bridges.actual"
cat > "$scratch/wide-nested-bridges.expected" <<'EOF'
(bridge 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))) 0 1)
(bridge 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))) 0 2)
(bridge 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))) 0 3)
(bridge 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))) 0 4)
(bridge 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))) 1 2)
(bridge 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))) 1 3)
(bridge 3 ((var 0) (var 1) (R (var 2) (var 3)) (S (var 3) (var 4))) 1 4)
(bridge 5 ((var 0) (R (var 1) (var 2)) (S (var 2) (var 3)) (T (var 3) (var 4))) 0 1)
(bridge 5 ((var 0) (R (var 1) (var 2)) (S (var 2) (var 3)) (T (var 3) (var 4))) 0 2)
(bridge 5 ((var 0) (R (var 1) (var 2)) (S (var 2) (var 3)) (T (var 3) (var 4))) 0 3)
(bridge 5 ((var 0) (R (var 1) (var 2)) (S (var 2) (var 3)) (T (var 3) (var 4))) 0 4)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 0 2)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 0 3)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 0 4)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 0 5)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 1 2)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 1 3)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 1 4)
(bridge 6 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3) (var 4)) (T (var 4) (var 5))) 1 5)
EOF
diff -u "$scratch/wide-nested-bridges.expected" "$scratch/wide-nested-bridges.actual"

cat > "$scratch/small-nested-bridges.metta" <<'EOF'
(fd-config 3 1 5)
(fd-predicate-mode false)
(fd-data-shapes-needed true)
(FACT (Wrap (Inner a b)))
(FACT (R a b))
(fd-can-grow 2 ((var 0) (R (var 1) (var 2)) (S (var 3))) true)
(fd-can-grow 4 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3))) true)
(fd-can-grow 4 ((R (var 0) (var 1)) (S (var 1)) (T (var 2))) true)
(exec (fd a040 shapes) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))
(exec (fd s000 gen) (, (DEF fd-generate-fn $p $t)) (O (+ (exec (fd s001 gen) $p $t))))
(exec (fd s249 inspect-pair) (, (fd-pair $d $p $v $w true)) (O (+ (bridge $d $p $v $w))))
EOF
run_probe current small-nested-bridges small "$scratch/small-nested-bridges.metta"
awk '/^\(bridge /' "$scratch/small-nested-bridges.state.metta" | sort > "$scratch/small-nested-bridges.actual"
cat > "$scratch/small-nested-bridges.expected" <<'EOF'
(bridge 2 ((var 0) (R (var 1) (var 2)) (S (var 3))) 0 1)
(bridge 2 ((var 0) (R (var 1) (var 2)) (S (var 3))) 0 2)
(bridge 2 ((var 0) (R (var 1) (var 2)) (S (var 3))) 0 3)
(bridge 2 ((var 0) (R (var 1) (var 2)) (S (var 3))) 1 3)
(bridge 2 ((var 0) (R (var 1) (var 2)) (S (var 3))) 2 3)
(bridge 4 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3))) 0 2)
(bridge 4 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3))) 0 3)
(bridge 4 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3))) 1 2)
(bridge 4 (((Wrap (var 0)) (var 1)) (R (var 2) (var 3)) (S (var 3))) 1 3)
(bridge 4 ((R (var 0) (var 1)) (S (var 1)) (T (var 2))) 0 2)
(bridge 4 ((R (var 0) (var 1)) (S (var 1)) (T (var 2))) 1 2)
EOF
diff -u "$scratch/small-nested-bridges.expected" "$scratch/small-nested-bridges.actual"

if [[ -n $baseline ]]; then
  for spec in "wide:wide-nested-bridges" "small:small-nested-bridges"; do
    kind="${spec%%:*}"
    name="${spec#*:}"
    run_probe baseline "base-$name" "$kind" "$scratch/$name.metta"
    awk '/^\(bridge /' "$scratch/base-$name.state.metta" | sort > "$scratch/base-$name.actual"
    diff -u "$scratch/base-$name.actual" "$scratch/$name.actual"
  done
  echo 'PASS nested bridge sets match baseline exactly (small and wide)'
else
  echo 'PASS nested bridge sets match expected oracle exactly (small and wide)'
fi
