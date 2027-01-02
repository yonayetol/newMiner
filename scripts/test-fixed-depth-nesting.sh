#!/usr/bin/env bash
# A clause nested inside another clause must never be published, whatever the
# search observed or pruned on the way (regression: depth 3, both modes).
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d); trap 'rm -rf "$scratch"' EXIT
printf '(R a)\n(R b)\n(Wrap (R a))\n(Wrap (R b))\n' >"$scratch/facts.metta"
for variable in false true; do
  for depth in 3 4; do
    out=$scratch/$variable-$depth.metta
    bash "$root/scripts/run-fixed-depth-mm2.sh" "$scratch/facts.metta" 2 1 "$depth" "$variable" "$out" >/dev/null
    if grep -qF '((R (var 0)) (Wrap (R (var 0))))' "$out"; then
      echo "FAIL nested clause published: depth=$depth variable_predicates=$variable" >&2
      exit 1
    fi
  done
done
echo 'PASS nested clauses rejected at depths 3 and 4 in both predicate modes'
