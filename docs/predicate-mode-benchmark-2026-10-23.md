# Grounded predicates: MM2 implementation and Ugly-59 measurements

The required `allow-variable-predicates` parameter is implemented in the MM2
search. With `true`, expression shapes start with variable heads as before.
With `false`, each expression shape starts with a concrete head observed in
matching data and fresh argument variables. This includes nested expressions;
compound ground heads are preserved in full. Predicates are never hardcoded.

The predicate switch is in [fixed-depth.metta](../src/fixed-depth.metta). It uses the
existing support semantics, canonicalization, and output rules. Support and
specialization workers are installed once per frontier to avoid repeated setup
writes for individual candidates; the support setup is in
[fixed-depth-support.metta](../src/fixed-depth-support.metta). Neither the MORK runtime
nor the standalone Rust miner needed a change. The shell launcher passes the
setting and saves the MM2-emitted records.

Choosing the concrete head is part of the single shape-creation step in
grounded mode. Equal depth ceilings across modes therefore allow different
pattern sets and specificity. These measurements compare the cost of using
each mode, not two implementations producing identical output.

## Measured performance

Dataset: the original **59 Ugly Soda Drinker facts**. Conjunction size **3**,
minimum support **4**, timeout **900 seconds**, execution ceiling
**10,000,000 steps**. All rows below are complete runs.

| Depth | Grounded time (seconds) | Conjunctions | Additional | Evaluated states | Peak RSS (KiB) |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 0.32 | 0 | 0 | 1 | 8,400 |
| 1 | 0.34 | 0 | 0 | 2 | 8,520 |
| 2 | 0.56 | 0 | 0 | 31 | 8,624 |
| 3 | 0.84 | 0 | 0 | 88 | 10,980 |
| 4 | 2.33 | 0 | 0 | 598 | 11,672 |
| 5 | 7.61 | 2 | 2 | 2,084 | 27,576 |
| 6 | 21.51 | 27 | 25 | 7,339 | 35,752 |
| 7 | 59.38 | 226 | 199 | 16,862 | 65,456 |

Counts are cumulative through each ceiling. The benchmark verified that
earlier output rows and their exact supports remain present at higher depths.
States count the MM2 `fd-seen` records, including states that fail output
eligibility. Depths 0–4 do not yet reach an eligible three-clause conjunction.

Fresh variable-predicate comparison runs:

| Depth | Variable predicates: seconds / conjunctions / states | Grounded predicates: seconds / conjunctions / states |
| ---: | --- | --- |
| 5 | 25.68 / 6 / 9,127 | 7.61 / 2 / 2,084 |
| 6 | 116.23 / 195 / 45,876 | 21.51 / 27 / 7,339 |
| 7 | 437.21 / 3,109 / 208,000 | 59.38 / 226 / 16,862 |

At depth 6, wall time fell from 116.23 to 21.51 seconds, a **5.4× speedup** for
these settings, evaluating 7,339 states instead of 45,876. At depth 7, the
measured speedup was **7.4×**. These improvements accompany the intentional
restriction of the pattern language; they are not guarantees for other data.

The full source tables are the
[grounded results](../out/ugly59-predicate-grounded-batched-20261023/results.tsv) and
[variable-predicate results](../out/ugly59-predicate-variable-batched-20261023/results.tsv).
The earlier [depth benchmark](ugly59-depth-benchmark-2026-10-23.md) records a
separate variable-predicate series, including depth 7; it is not a fresh
comparison run for this change.

These are single samples on the same Intel Core i7-8650U machine, with fresh
processes and sequential runs: grounded depths 0–7, then variable-predicate
depths 0–7. No concurrent miner regression runs, cache flushing, or machine
isolation were used. Wall time includes the production launcher's conversion,
search, serialization, completion checks, and output extraction. It excludes
the benchmark's hashes and output comparisons. Performance on other datasets
depends on their predicates, shapes, supports, and requested ceiling.

The archived output directories contain `environment.txt`, `sha256.txt`, the exact
`input.metta`, per-depth timing files and logs, and the full MM2 state.
Hashes identify the input, executable, rules, launchers, and completed outputs.
These artifacts predate the compact output layout. Current runs save only a
conjunction file and its `.metrics.tsv` companion. The completed grounded
depth-7 result is also available in that layout:
[conjunctions](../out/ugly59-grounded-depth7/conjunctions.metta) and
[metrics and parameters](../out/ugly59-grounded-depth7/conjunctions.metrics.tsv).
Those metrics retain the original measurement: `resource_scope=full_launcher`.

## Actual grounded examples

Depth 5, [output line 1](../out/ugly59-predicate-grounded-batched-20261023/depth-5.metta):
three property facts about one subject, support **593**.

```metta
(expanded-conjunct 3 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) (var 2)) (Inheritance (var 0) (var 3))) 593)
```

Depth 6, [output line 6](../out/ugly59-predicate-grounded-batched-20261023/depth-6.metta):
one property is now `sodaDrinker`, support **118**.

```metta
(expanded-conjunct 3 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) (var 2)) (Inheritance (var 0) sodaDrinker)) 118)
```

Depth 7, [output line 12](../out/ugly59-predicate-grounded-batched-20261023/depth-7.metta):
the same subject is both `ugly` and a `sodaDrinker`, with a remaining property
slot, support **19**.

```metta
(expanded-conjunct 3 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) ugly) (Inheritance (var 0) sodaDrinker)) 19)
```

Support still counts satisfying assignments of original facts, allowing a fact
to fill more than one clause. The last pattern involves five people: Allen has
three property facts, and Abe, Cason, Davion, and Hessley have four each, giving
`3 + 4 × 4 = 19` assignments. The free property may itself be `ugly` or
`sodaDrinker`. These examples are selected for interpretability, not ranked by
support or statistical significance.

## Run and verify

From the `newminer` directory, choose fresh output paths:

```sh
scripts/run-fixed-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 7 false \
  out/ugly59-grounded-example.metta
less out/ugly59-grounded-example.metta
cat out/ugly59-grounded-example.metrics.tsv

MM2_TIMEOUT_SECONDS=900 scripts/benchmark-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 false \
  out/grounded-repeat 0 1 2 3 4 5 6 7
MM2_TIMEOUT_SECONDS=900 scripts/benchmark-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 true \
  out/variable-repeat 0 1 2 3 4 5 6 7

scripts/test-fixed-depth-predicates.sh
```

The regression suite passed exact outputs/supports in both modes, mixed
predicates and arities, nested and compound heads, empty expressions, depth
ceilings, cumulative output, support thresholds, and missing/invalid settings
through both the launcher and direct MM2 configuration. Its state checker
verifies that every exposed head is ground in grounded mode. The same checker
passed on all 16,862 evaluated states of the Ugly-59 depth-7 run.

Variable-mode outputs, supports, and depth-tagged search states at depths 5–7
match the earlier original-mode artifacts exactly. Grounded outputs and
depth-tagged states at every ceiling 0–7 also match the version before worker
setup was batched. Batching reduces repeated setup writes; the timing samples
do not isolate its runtime contribution from other variation.

See the [depth and predicate guide](specialization-depth.md) for the complete
parameter semantics and direct MM2 configuration.
