# Fixed-depth search after join pruning

Baseline commit `8c812e6` includes the MM2 join planner. Both versions used
the same MORK release executable, size 3, minimum support 4, and grounded
predicates. The timings below are medians of five runs in alternating order
and include input conversion. Each output matched the baseline byte for byte.

| Input | Depth | Baseline | Revised | Evaluated states | Writes | Outputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Soda, 10,001 facts | 5 | 1.076 s | 0.740 s | 63 → 49 | 126,798 → 62,658 | 2 |
| Soda, 59 facts | 6 | 2.744 s | 1.631 s | 865 → 690 | 261,593 → 215,011 | 27 |

Wall time varied with machine load. The baseline ranges were 0.871–3.254 s
and 2.244–4.485 s respectively. The revised ranges were 0.678–0.906 s and
1.531–1.689 s. The count of MORK transitions fell from 597,413 to 377,374
on the larger input and from 4,460,524 to 3,197,641 on the smaller input.

A single additional depth-7 run on Soda-59 took 15.760 s at baseline and
11.171 s after the changes. Both produced the same 226 conjunctions and
supports. Evaluated states fell from 7,462 to 6,313. Large-data deep search
remains unmeasured for this revision.

## Why fewer candidates suffice

The existing lower bound for remaining steps is W + C − 1, where W counts
whole-clause placeholders and C counts connected components. When remaining
depth equals that bound, a variable identification must connect two components.
A merge within one component spends one step without decreasing either
quantity. Merging two whole placeholders makes duplicate clauses, which
cannot become distinct under further specialization.

For K ≤ 3, every pair of distinct components contains at least one component
consisting of a single clause. The generation rules mark these isolated clauses
and consider variable pairs crossing their boundaries. Both orientations are
checked before choosing the lower variable label. This shortcut relies on the
three-clause limit. With spare depth the miner still considers all pairs.

The miner reuses the budget graph's clause variables and the support stage's
connectivity decision. It rejects duplicate children before enumerating
permutations. The specialization result already numbers variables by first
occurrence, so its identity permutation needs no second normalization.
Input validation now extracts variable markers without storing indexed copies
of every fact. Predicate discovery groups facts by head and arity.

## Reproduction

Run from the newminer root with a fresh output directory. The baseline
comparison uses the committed sources even with local edits present.

```bash
work=$(mktemp -d)
git archive 8c812e6 src scripts | tar -x -C "$work"
export MORK_BIN="$PWD/../MORK/target/release/mork"
bash scripts/test-fixed-depth-generation.sh "$work"
for depth in 5 6; do
  file=data/ugly-sodaDrinker-10k.metta
  if [[ $depth == 6 ]]; then file=../Pattern-miner-mm2/data/ugly-sodaDrinker.metta; fi
  for run in 1 2 3 4 5; do
    order=(base current)
    if (( run % 2 == 0 )); then order=(current base); fi
    for version in "${order[@]}"; do
      root=$PWD
      if [[ $version == base ]]; then root=$work; fi
      bash "$root/scripts/run-fixed-depth-mm2.sh" "$file" 3 4 "$depth" false \
        "$work/$version-$run-$depth.metta"
    done
    cmp "$work/base-$run-$depth.metta" "$work/current-$run-$depth.metta"
  done
done
grep '^wall_seconds' "$work"/*.metrics.tsv
```
