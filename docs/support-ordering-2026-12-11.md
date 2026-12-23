# Ascending support order and indexed counting — 2026-12-11

Follow-up: [minute-scale before/after benchmarks](long-run-support-benchmark-2026-12-11.md)
cover four heavier workloads with matching five-minute search limits.

## Implementation

`src/fixed-depth-support.metta` orders the clauses of each uncached connected
component by their exact single-clause support, ascending. Equal supports retain
canonical clause order. The `order-by-support` helper sorts nonnegative integers
without floating-point conversion. Indexed variable labels are preserved until
the complete reordered query is converted to fresh variables. This is execution
planning: generation, canonical conjunction identity, support thresholds, and
output eligibility do not change.

Single-clause supports are cached as `fds-clause-support` across mining batches.
The existing immutable-ground-FACT input contract makes those cached counts
valid. Component support still uses its original canonical cache key.

Datasets below 128 facts and single-clause components use streaming. Larger
connected components use grouped counting even when zero or only one clause has
private variables. This removes the old routing restriction that left some
quadratic streaming joins in place.

`MM2-Helper/factorized_count.rs` seeks the longest constant byte prefix, matches
encoded terms without allocating a syntax tree for every fact, packs retained
bindings, and aggregates private variables during factor construction. The
query's supplied support order is preserved during construction. Variable
elimination joins smaller current tables first. Multiplicities use checked
arithmetic; repeated use of the same fact remains legal.

Prefix seeking checks for stored-variable alternatives along the fixed prefix.
Those alternatives, and stored variables encountered during matching, trigger
normal streaming unification. This fixes the unfinished rewrite's false-zero
case involving a ground clause matching variable-bearing data. The completed
implementation also fixes its missing PathMap trait import and stores binding
spans instead of retaining references across mutable zipper movements.

No persistent Rust factor cache was introduced. Dense cyclic joins can still
produce large intermediate tables. Ordering and support counting do not remove
the cost of canonicalization or candidate generation at deeper search levels.

## Validation

The release executable is `../MORK/target/release/mork`, which is also the
launcher's default. The build used cached dependencies and the lockfile from
the previously validated compatibility checkout. There is no new external
dependency. The helper copies in MORK match MM2-Helper exactly.

Passed:

- 225 grouped/streaming comparisons against independent ground-fact enumeration,
  including clause permutations, nested facts, private/repeated variables,
  absent prefixes, ground clauses, empty conjunctions, and unrelated metadata.
- Seven stored-variable fallback comparisons with normal streaming unification.
- Exact integer sorting including ties and counts above floating-point precision.
- Support fixtures: small/large routes, products above signed 32-bit range,
  cache keys, zero counts, cleanup, and 11 observed ordered plans on each route.
- All six existing suites: compatibility, canonicalization, support, predicate
  modes, generation, and growth budgets.

Reproduce from `newminer` (the scripts use the default executable):

```sh
python3 scripts/test-factorized-count.py
bash scripts/test-mork-compatibility.sh
for suite in canonical support predicates generation budget; do
  bash "scripts/test-fixed-depth-${suite}.sh" || break
done
```

## Benchmarks

The baseline is the frozen pre-optimization rules and executable in
`out/optimization-20261211-czqoq7v6/`. The updated variant is the completed helper
and support-ordering implementation. These measurements combine the changes;
they do not isolate sorting from routing or factor construction. Times include
conversion, mining, and serialization, but exclude compilation. Tests finished
before the sequential benchmark runs began. This is a shared local machine.

| Workload | Before | After | Output comparison |
| --- | ---: | ---: | --- |
| Gene first 1,000 records, K=2 / support=100 / depth=3 | 4.582 s median | 0.734 s median | 21 outputs, identical supports |
| Soda 59 facts, K=3 / support=4 / depth=7 | 17.384 s | 18.122 s | 226 outputs, identical supports |
| Soda 10,000 facts, K=2 / support=4 / depth=4 | >30 s (timeout) | >30 s (timeout) | Neither run completed |

The 1,000-record case used three interleaved repetitions per variant: median
4.582 → 0.734 seconds, approximately 6.2× faster. All six runs retained 287
evaluated states and 21 conjunctions with exactly equal supports. Baseline times
ranged 3.872–5.865 seconds, updated times 0.674–0.815 seconds.

The small deep case was one run per variant and retained 7,462 evaluated states.
Its 17.384 → 18.122 seconds does not show a speedup; the approximately 4% increase
is a single-run observation on a shared machine. Computing and caching clause
supports adds overhead. Neither Soda-10k run completed within the same 30-second
search cap, so no speedup or output-equivalence claim is made for that workload.

The updated full Gene-10k case (K=3, support=100, depth=5, grounded predicates)
completed in **22.853 seconds**, producing **140 conjunctions**. The earlier
[compatibility baseline report](large-depth-benchmark-2026-12-11.md) recorded a
180-second search timeout for these settings on the same raw dataset. This is
an earlier timeout observation, not a newly timed paired baseline or an exact
output comparison. No reference output was published by that timed-out run.

Artifacts: `out/support-order-final-20261211/` contains the sequential benchmark
script, raw result files, logs, metrics, comparisons, binary hashes and source
hashes. This directory is Git-ignored; this report preserves the measured
results. `results.json` records failed runs as failures, not zero-output results.
The raw benchmark metrics retained an obsolete launcher label,
`factorized_minimum_private_clauses=2`; the tested rules already used the new
component routing. The launcher now reports `factorized_minimum_component_clauses=2`
and the support-ordering policy, covered by the predicate/metrics suite.

Run the completed large case with a fresh output path:

```sh
MM2_TIMEOUT_SECONDS=60 bash scripts/run-fixed-depth-mm2.sh \
  data/edges-gene-regulates-gene-10k.metta 3 100 5 false \
  out/gene10k-support-order-check.metta
```
