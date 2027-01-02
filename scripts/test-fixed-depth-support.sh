#!/usr/bin/env bash
# Exact support and adaptive counter-path checks against the installed MORK.
set -euo pipefail
export LC_ALL=C

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mork_bin=${MORK_BIN:-$root/../MORK/target/release/mork}
fixture=$root/tests/fixed-depth-factorized.metta
test_dir=$(mktemp -d "${TMPDIR:-/tmp}/newminer-support-tests.XXXXXX")
trap 'rm -rf -- "$test_dir"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

run_fixture() {
  local name=$1 input=$2
  state="$test_dir/$name-state.metta"
  log="$test_dir/$name.log"
  if ! MM2_FACTORIZED_TRACE=1 RUST_LOG=error timeout 30 "$mork_bin" run \
    "$input" "$state" \
    --aux-path "$root/src/fixed-depth-support.metta" \
    --aux-path "$root/src/fixed-depth-canonical.metta" \
    --steps 100000 --instrumentation 0 >"$log" 2>&1; then
    cat "$log" >&2
    fail "$name support fixture did not complete"
  fi
  if rg -q '(TRACE|ERROR) pure\] err |panicked at' "$log"; then
    cat "$log" >&2
    fail "$name MM2 evaluation failed"
  fi
  awk '/^\(expected-support / {sub(/^\(expected-support /, "(fd-support "); print}' "$input" \
    | sort > "$test_dir/expected.metta"
  awk '/^\(fd-support /' "$state" | sort > "$test_dir/actual.metta"
  if ! cmp -s "$test_dir/expected.metta" "$test_dir/actual.metta"; then
    diff -u "$test_dir/expected.metta" "$test_dir/actual.metta" >&2 || true
    fail "$name exact support results differ"
  fi
  if rg -q '^\((exec|fd-canonicalize|fd-canonical|fdc-[^ ]+|fds-(input|components|component|vars|overlap|edge|canonical|need|query|stream-query|count|stream|factorized|empty-input|plan|unmatched|ranked|first|second|common|compare|before|ordered|clause-need|clause-query|measure-facts))[ )]' "$state"; then
    fail "$name left unfinished work or scratch records"
  fi
}

# Small datasets use streaming for every component, including broad shapes.
run_fixture small "$fixture"
rg -Fxq '(fds-total-facts 4)' "$state" || fail 'small fact count is wrong'
rg -Fxq '(fds-large-data false)' "$state" || fail 'small-data route is wrong'
if rg -q '^count-factorized start:' "$log"; then
  fail 'small-data query paid for a grouped full-space scan'
fi
rg -Fxq '(fds-cache ((Missing (var 0))) 0)' "$state" \
  || fail 'single-clause zero was not cached'
rg -Fxq '(fds-cache ((R (var 0) (var 1)) (Missing (var 0) (var 2))) 0)' "$state" \
  || fail 'connected-pair zero was not cached'
rg -Fxq '(fds-cache ((R (var 0) (var 1))) 3)' "$state" \
  || fail 'single-clause nonzero support was not cached'
if rg -Fxq '(fds-cache ((R (var 0) (var 1))) 0)' "$state"; then
  fail 'single-clause provisional zero was not removed'
fi

# A 1,300-edge hub creates 1,300^3 = 2,197,000,000 triple assignments, above
# signed 32-bit range, without making the test enumerate those assignments.
awk 'BEGIN {for (i=1; i<=1300; i++) printf "(FACT (R hub node%d))\n", i}' > "$test_dir/large.metta"
cat >> "$test_dir/large.metta" <<'METTA'
(expected-support 20 ((R (var 0) (var 1))) 1300)
(expected-support 21 ((var 0) (var 1) (var 2)) 2197000000)
(expected-support 22 ((R (var 0) (var 1)) (R (var 0) (var 2))) 1690000)
(expected-support 23 ((R (var 0) (var 1)) (R (var 0) (var 2)) (R (var 0) (var 3))) 2197000000)
(expected-support 24 (((var 0) (var 1) (var 2)) ((var 0) (var 3) (var 4)) ((var 0) (var 5) (var 6))) 2197000000)
(expected-support 25 ((R (var 0) (var 1)) (Missing (var 0) (var 2))) 0)
(expected-support 26 ((R (var 0) node1) (R (var 0) (var 1))) 1300)
(expected-support 27 ((R (var 0) node1) (R (var 0) node2) (R (var 0) (var 1))) 1300)
(expected-support 28 ((R (var 0) (var 1)) (R (var 0) (var 1))) 1300)
(expected-support 29 ((R (var 0) (var 1)) (R (var 1) (var 2)) (R (var 2) (var 0))) 0)
METTA
awk '/^\(exec / {copy=1} copy {print}' "$fixture" >> "$test_dir/large.metta"
run_fixture large "$test_dir/large.metta"
rg -Fxq '(fds-total-facts 1300)' "$state" || fail 'large fact count is wrong'
rg -Fxq '(fds-large-data true)' "$state" || fail 'large-data route is wrong'
for count in 0 1690000 2197000000; do
  rg -Fq "count-factorized finish: result=Some($count)" "$log" \
    || fail "grouped query path was not observed for support $count"
done
# All distinct non-wildcard clauses plus seven joins. Missing has zero
# support, so the eighth connected join must never reach the counter.
singles=$(awk '/^\(fds-clause-support / && !/^\(fds-clause-support \(var / {n++} END {print n}' "$state")
[[ $(rg -c '^count-factorized finish: result=' "$log") == $((singles + 7)) ]] \
  || fail 'unexpected grouped-query count: connected queries used wrong route'
rg -Fq 'count-factorized finish: result=Some(1300)' "$log" \
  || fail 'zero/one-private-clause query did not use grouped counting'
rg -Fxq '(fds-cache ((R (var 0) (var 1)) (Missing (var 0) (var 2))) 0)' "$state" \
  || fail 'factorized zero was not cached'

# Check the explicit opt-in large K=1 override, including a zero-match clause
# and a whole-clause wildcard. The unconfigured large test above must
# still reach factorized count; this fixture must never do so.
{
  printf '(fd-config 1 1 4)\n(fds-single-clause-counter stream)\n'
  for ((i=0; i<130; i++)); do printf '(FACT (R node%s hub))\n' "$i"; done
  printf '(expected-support 0 ((R (var 0) (var 1))) 130)\n'
  printf '(expected-support 1 ((Missing (var 0))) 0)\n'
  printf '(expected-support 2 ((var 0)) 130)\n'
  printf '(expected-support 3 ((R (var 0) hub)) 130)\n'
  awk '/^\(exec / {copy=1} copy {print}' "$fixture"
} > "$test_dir/large-k1.metta"
run_fixture large-k1 "$test_dir/large-k1.metta"
rg -Fxq '(fds-large-data true)' "$state" || fail 'large K=1 did not reach large route'
if rg -q '^count-factorized start:' "$log"; then
  fail 'large K=1 should use streaming single-clause counts'
fi
rg -Fxq '(fds-cache ((Missing (var 0))) 0)' "$state" \
  || fail 'large K=1 zero was not cached'

run_fixture join-order "$root/tests/fixed-depth-join-order.metta"
python3 "$root/scripts/check-support-order.py" "$state"

# Force the same semantic/ordering cases through the large-data route without
# changing FACT matches. This isolates the routing decision from the data.
sed 's/(i128_from_string 128)/(i128_from_string 1)/' \
  "$root/src/fixed-depth-support.metta" > "$test_dir/large-route-support.metta"
MM2_FACTORIZED_TRACE=1 RUST_LOG=error timeout 30 "$mork_bin" run \
  "$root/tests/fixed-depth-join-order.metta" "$test_dir/large-order-state.metta" \
  --aux-path "$test_dir/large-route-support.metta" \
  --aux-path "$root/src/fixed-depth-canonical.metta" \
  --steps 100000 --instrumentation 0 > "$test_dir/large-order.log" 2>&1
awk '/^\(fd-support /' "$test_dir/large-order-state.metta" | sort > "$test_dir/actual.metta"
cmp "$test_dir/expected.metta" "$test_dir/actual.metta"
python3 "$root/scripts/check-support-order.py" "$test_dir/large-order-state.metta"

# Test the planner itself with supports beyond exact double precision.
# These synthetic counts need no matching FACT data.
cat > "$test_dir/numeric.metta" <<'METTA'
(fds-clause-support (A (var 0)) 9007199254740993)
(fds-clause-support (B (var 0)) 9007199254740992)
(fds-clause-support (C (var 0)) 10)
(fds-clause-support (D (var 0)) 2)
(fds-need ((A (var 0)) (B (var 0))))
(fds-need ((C (var 0)) (D (var 0))))
(exec (fd c001 numeric)
  (, (DEF fds-plan-fn $p $t))
  (O (+ (exec (fd c043 b055) $p $t))))
METTA
timeout 30 "$mork_bin" run "$test_dir/numeric.metta" "$test_dir/numeric-state.metta" \
  --aux-path "$root/src/fixed-depth-support.metta" --steps 1000 --instrumentation 0
for pair in 'A B' 'C D'; do
  read -r a b <<< "$pair"
  rg -Fxq "(fds-ordered (($a (var 0)) ($b (var 0))) (($b (var 0)) ($a (var 0))))" \
    "$test_dir/numeric-state.metta" || fail "numeric ordering failed for $pair"
done

printf 'PASS MM2 support: exact counts, support ordering, adaptive routes, large products, zeros, and cleanup\n'
