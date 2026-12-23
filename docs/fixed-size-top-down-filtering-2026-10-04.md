# Fixed-K conjunction filtering — 2026-10-04

Historical report: on 2026-10-09 the abstract-clause rule was corrected to
PeTTa's per-variable **all-witnesses** condition. Each variable must occur in
another clause, and every other clause containing it must be a compatible
specialization with that variable held fixed. The earlier any-witness condition
described below could reject valid outputs. See the current
[filter definition](../native/README.md#search-and-matching); the measurements
below belong to the earlier implementation.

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
| Full Soda, 10,000 `Inheritance` facts, K=2, support=100 | 236,492 | 236,492 | 0 |

All 748 retained K=3 lines match the earlier output exactly, including support;
there are no new lines. The 600-fact output is byte-for-byte identical. The
filtered K=3 fixture completed in 0.41 seconds (7,644 KiB peak RSS). The final
600-fact run took 2.13 seconds (58,192 KiB), compared with 1.82 seconds for
the previous build. The user-run full 10K measurement completed in 44.36
seconds (509,480 KiB peak RSS), compared with 51.17 seconds (509,332 KiB) in
the previous run. The full outputs are byte-for-byte identical (SHA-256
`e5e36957acaef15d5722bcdc5d439eb0b3482d82da6874c47162636ebf8bbe1c`).
Both runs used the same 10,000 filtered facts, K=2, support=100, a 2 GiB memory
cap and 1,000,000-state limit; the later timeout allowance was 180 rather than
120 seconds, and neither run reached it. These are single runs, so the timing
difference does not establish a filter-induced speedup. The early subtree prune
can help nested data; a larger nested benchmark is still needed to measure it.

14 native tests and 35 independent exhaustive oracle configurations pass, with
complete output sets and exact supports. A nested embedded-clause fixture checks
the subtree rule; a repeated-variable test checks witness consistency.

[Saved filtered K=3 conjunctions](../mined-conjunctions/fixed-k-filtered-2026-10-04/fixed-soda-k3-support-2.metta),
[600-fact run metadata](../mined-conjunctions/fixed-k-filtered-2026-10-04/soda-600-k2-support-20-result.json),
and the [full 10K run](../mined-conjunctions/fixed-k-filtered-2026-10-04/soda10k-inheritance/result.json)
record the checks. The full output is archived as `.metta.gz` beside its JSON,
log and timing files. Decompress it using `gzip -cd PATH.metta.gz`.

The completed full run was invoked from `newminer` with:

```sh
python3 scripts/benchmark-fixed-topdown.py data/ugly-sodaDrinker-10k.metta \
  --predicate Inheritance --size 2 --support 100 --timeout 180 \
  --max-states 1000000 --out out/soda-filtered-20261004-123658
```
