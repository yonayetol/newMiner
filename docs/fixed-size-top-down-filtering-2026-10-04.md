# Fixed-K conjunction filtering — 2026-10-04

NewMiner now rejects three unwanted output forms:

1. A clause with no pattern variable. This was already rejected during search.
2. A clause that occurs as an exact subtree of another clause. This is pruned
   before support counting because global specialization preserves the subtree.
3. An abstract clause whose every variable is preserved by at least one
   compatible, more specific witness clause. For example, `(Inheritance $x $y)`
   is omitted when paired with `(Inheritance $x pet)` and
   `(Inheritance cat $y)`. Repeated variables must map consistently: `($x $x)`
   is not more abstract than `($x $y)`.

The third form is filtered only when emitting results. Specializing a variable
can break a witness relation, so pruning the whole search branch would lose
valid descendants. Subtree checks are skipped for flat input facts because a
matching nested clause cannot occur there.

## Verified results

| Case | Before | After | Difference |
| --- | ---: | ---: | ---: |
| Four-fact Soda fixture, K=3, support=2 | 856 | 748 | −108 |
| 600-fact Soda sample, K=2, support=20 | 11,029 | 11,029 | 0 |

All 748 retained K=3 lines match the earlier output exactly, including support;
there are no new lines. The 600-fact output is byte-for-byte identical. The
filtered K=3 fixture completed in 0.41 seconds (7,644 KiB peak RSS). The final
600-fact run took 2.13 seconds (58,192 KiB), compared with 1.82 seconds for
the previous build. These are single runs: **there is no measured speedup on
flat Soda data**. The early subtree prune is useful only where nested clauses
can occur; a larger nested benchmark is still needed to measure its benefit.

14 native tests and 35 independent exhaustive oracle configurations pass, with
complete output sets and exact supports. A nested embedded-clause fixture checks
the subtree rule; a repeated-variable test checks witness consistency.

[Saved filtered K=3 conjunctions](../mined-conjunctions/fixed-k-filtered-2026-10-04/fixed-soda-k3-support-2.metta)
and the [600-fact run metadata](../mined-conjunctions/fixed-k-filtered-2026-10-04/soda-600-k2-support-20-result.json)
record the short checks. The previous complete 10K benchmark was made before
this filter change, so its time and output should be treated as historical.

For a fresh full 10K comparison, run from `newminer` with a new output path:

```sh
python3 scripts/benchmark-fixed-topdown.py data/ugly-sodaDrinker-10k.metta \
  --predicate Inheritance --size 2 --support 100 --timeout 120 \
  --max-states 1000000 --out out/soda-10k-filtered-recheck
```
