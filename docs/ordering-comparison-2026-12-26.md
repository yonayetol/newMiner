# Fixed-depth ordering comparison

The combined miner returned the same conjunctions and support counts as
the other three versions in all 11 comparisons. Its largest repeatable
time savings over PR #2 came from the grounded three-clause Soda searches.
The four-clause run was effectively tied with the PR. The local version
was slightly faster on nested Gene-10K and faster on the tiny fixtures.

The separate equivalence suite matched the original miner on **44 of 44**
cases, including 31 with nonempty outputs. The combined miner evaluated
fewer states in 24 cases and the same number in 20. The suite covered
two through six clauses, both predicate modes, flat facts with different
arities, and nested input. The targeted generation and ordering suites
also passed against both the original miner and PR #2.

## What changed

| Version | Source and behavior |
|---|---|
| Original | `259e9e0`, before PR #2 and the local edits |
| Local | Original plus the saved connected-growth changes |
| PR | `9a78f65`, the merged canonical ordering rules |
| Combined | PR plus selective connected growth and one shared input check |

The combined version checks unary and binary facts directly. Nested input
uses the general search. Flat input uses canonical ordering, including
when predicates can be variables. When all relations are unary or binary,
predicates are grounded and K ≤ 3, the miner also connects clauses before
trying constants and skips equivalent bindings. See the
[selection rules](specialization-depth.md#choosing-the-specialization-order).

## Wall time in seconds

K is the clause count, D the maximum depth, and S the minimum support.
Predicates are grounded unless marked variable. Results include all
eligible conjunctions through D.

| Dataset | K | D | S | Results | Original | Local | PR | Combined |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Soda-59 | 3 | 6 | 4 | 27 | 2.064 | 0.561 | 1.215 | 0.457 |
| Soda-10K | 3 | 5 | 100 | 2 | 0.898 | 1.025 | 2.242 | 0.789 |
| Soda-10K, single run | 2 | 4 | 100 | 2,526 | 58.553 | 12.712 | 21.317 | 10.191 |
| Gene-10K, nested | 2 | 3 | 100 | 38 | 1.449 | 1.385 | 3.113 | 1.462 |
| Soda-59, variable | 2 | 5 | 4 | 544 | 3.531 | 3.820 | 2.715 | 2.608 |
| One self-loop | 4 | 8 | 1 | 97 | 6.959 | 7.630 | 5.022 | 5.008 |

The table uses the median of three sequential runs per version except
for the two-clause Soda-10K case, which had one run per version. The
machine was shared and CPU speeds varied. Small differences and single
runs are weak evidence of a speed advantage. For instance, the local
and combined two-clause Soda-10K searches executed nearly the same
number of MORK transitions, 12.55 million and 12.54 million respectively.

## Evaluated states

| Dataset | K | D | S | Original | Local | PR | Combined |
|---|---:|---:|---:|---:|---:|---:|---:|
| Soda-59 | 3 | 6 | 4 | 690 | 56 | 250 | 45 |
| Soda-10K | 3 | 5 | 100 | 49 | 49 | 31 | 31 |
| Soda-10K | 2 | 4 | 100 | 17,703 | 2,540 | 10,111 | 2,537 |
| Gene-10K, nested | 2 | 3 | 100 | 253 | 253 | 253 | 253 |
| Soda-59, variable | 2 | 5 | 4 | 3,201 | 3,201 | 1,505 | 1,505 |
| One self-loop | 4 | 8 | 1 | 458 | 458 | 317 | 317 |
| Six facts, 10 results | 2 | 5 | 2 | 90 | 29 | 53 | 22 |
| Six facts, 14 results | 3 | 6 | 2 | 300 | 73 | 139 | 53 |
| Six facts, 2 results | 2 | 5 | 7 | 60 | 17 | 36 | 15 |
| Self-loops, 90 results | 3 | 8 | 1 | 446 | 128 | 310 | 114 |
| Two predicates, 168 results | 3 | 7 | 2 | 3,376 | 875 | 2,485 | 787 |

The three six-fact rows use [the connected-growth fixture](../tests/fixed-depth-connected.metta).
Each was run once for correctness. Local took 0.19–0.43 seconds and
combined took 0.37–0.78 seconds. Setup cost can dominate at this scale.
The last two rows check deeper searches over all four directed edges on
two nodes, then a three-node cycle with a second relation containing
loops. Their state counts come from separate correctness runs.

The three-clause Soda-10K run shows why state counts alone are insufficient.
The PR and combined versions each evaluated 31 states, but the combined
version reduced MORK transitions from 3,253,265 to 336,537.

## Peak memory in MiB

Each observation uses the larger peak resident size of the conversion
and search processes. Medians use the same runs as the wall-time table.

| Dataset | K | D | Original | Local | PR | Combined |
|---|---:|---:|---:|---:|---:|---:|
| Soda-59 | 3 | 6 | 10.39 | 8.14 | 8.95 | 8.04 |
| Soda-10K | 3 | 5 | 16.50 | 16.26 | 17.96 | 14.80 |
| Soda-10K | 2 | 4 | 27.38 | 21.63 | 23.44 | 22.06 |
| Gene-10K, nested | 2 | 3 | 17.23 | 17.68 | 20.95 | 17.27 |
| Soda-59, variable | 2 | 5 | 12.89 | 12.57 | 11.02 | 10.93 |
| One self-loop | 4 | 8 | 13.36 | 12.71 | 12.04 | 11.72 |

## Separate comparison with the normal miner

The integrated Pattern-miner-mm2 at `667e5ce` starts from
`(Inheritance $x $y)` and has no specialization depth limit. Using the
same Soda-10K input and support 100, it produced 59 pairs in 8.07 seconds
and 127 triples in 17.61 seconds, one run each. Its launcher times
conversion and search. The fixed-depth launcher's wall time also includes
validation and output extraction. These searches have different output
criteria, so their times do not measure the same task.

| K | Depth | Normal outputs | Combined outputs | Shared | Normal only | Combined only |
|---|---:|---:|---:|---:|---:|---:|
| 2 | 4 | 59 | 2,526 | 18 | 41 | 2,508 |
| 2 | 5 | 59 | 2,567 | 59 | 0 | 2,508 |
| 3 | 5 | 127 | 2 | 1 | 126 | 1 |
| 3 | 6 | 127 | 2,526 | 17 | 110 | 2,509 |

All shared patterns matched on support after normalizing variable names
and clause order. The 110 normal triples outside depth 6 each require three
clause exposures and two merges to share a central variable. Of these,
81 also need two constant bindings and 29 need three. Their minimum depths
are 7 and 8, respectively. These two deeper searches were not run.

Of the additional results at pair depth 5 and triple depth 6, 2,508 in
each case contain a clause with fewer than 100 matches on its own. A join
can still have at least 100 matches because one fact can extend to many
assignments of the remaining clauses. The remaining extra triple shares
one property among three variable subjects.

A separate check recomputed all 7,621 emitted support counts across the
four combined runs from the raw relation. On this dataset the person and
property domains are disjoint and all emitted patterns are stars. For each
central value compatible with every fixed leaf, the check raises its
neighbor count to the number of free leaves and sums across central values.
All counts matched. This check validates the emitted supports without
establishing completeness at untested depths.

## Reproducing the comparison

The runs used the same release MORK executable from the local integration
checkout at `160c6d6` on an Intel Core i7-8650U. Input files were
`../Pattern-miner-mm2/data/ugly-sodaDrinker.metta`,
`data/ugly-sodaDrinker-10k.metta` (10,000 relation facts and one metadata
record), and `data/edges-gene-regulates-gene-10k.metta`. The synthetic
four-clause case used the single fact `(R a a)`.

From the repository root, the local run archive in
`out/ordering-2026-12-26/` contains source snapshots, the original patch,
the per-run `measurements.tsv`, comparison results, and the independent
support checker. The archive is ignored by Git. The following commands
repeat the two-clause comparison using the same launcher for every snapshot.

```bash
set -euo pipefail
archive=out/ordering-2026-12-26
work=$(mktemp -d)
export MORK_BIN="$PWD/../MORK/target/release/mork"
for version in base local pr combined; do
  mkdir -p "$work/$version/scripts"
  cp -r "$archive/$version/src" "$work/$version/"
  cp scripts/run-fixed-depth-mm2.sh "$work/$version/scripts/"
  bash "$work/$version/scripts/run-fixed-depth-mm2.sh" \
    data/ugly-sodaDrinker-10k.metta 2 100 4 false "$work/$version.metta"
  LC_ALL=C sort "$work/$version.metta" > "$work/$version.sorted"
  diff -u "$work/base.sorted" "$work/$version.sorted"
done
python3 "$archive/check-soda.py"
```

The comparison sorts complete output rows, including support, before
checking equality. The wider regression suite can use an independent
pre-PR source tree without the local archive.

```bash
baseline=$(mktemp -d)
git archive 259e9e0 src | tar -x -C "$baseline"
bash scripts/test-fixed-depth-generation.sh "$baseline"
bash scripts/test-fixed-depth-ordering.sh "$baseline"
bash scripts/test-fixed-depth-ordering-equivalence.sh "$baseline"
```
