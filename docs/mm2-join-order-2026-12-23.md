# MM2 join ordering and zero pruning

The fixed-depth miner supports up to three clauses. A connected triple whose
two least frequent clauses share no variables must have a third clause
connecting them. The planner places that clause second. It compares cached
counts as signed 128-bit integers and breaks ties by canonical position.
Indexed labels stay intact until the final query is materialized.

An empty clause makes the entire component empty. A nonempty clause with
support below the minimum can have many extensions, so it cannot justify
discarding the component. Disjoint components still multiply independently.
The grouped counter retains its own table-size-based join strategy.

## Local measurements

Each time is the median of three alternating baseline and candidate runs
with the same release MORK binary (local integration 160c6d6). Every pair
returned identical outputs. The baseline used the pre-edit local rules with
the missing Rust sorting stage replaced by canonical execution order. It kept
the existing grouped counter. These results measure all the rule changes
together, including reduced canonicalization work and cached clause counts.

| Workload | Baseline seconds | MM2 seconds |
| --- | ---: | ---: |
| 100k facts, missing clause last | 4.847 | 0.300 |
| 100k facts, missing clause first | 0.243 | 0.243 |
| 59 Soda facts, depth 6 | 2.618 | 2.269 |
| 10,001 Soda facts, depth 5 | 1.017 | 0.999 |
| 4 Soda facts, depth 6 | 0.790 | 0.682 |

The synthetic cases time the MORK support process, including loading and
writing its state. Each contains 100,000 facts of the form
`(FACT (A hub n0))` with distinct numbered objects. The 300 requests use
`(fd-work 0 ((A (var 0) (var 1)) (Z0 (var 0) fixed fixed)))` with a distinct
depth ID and missing predicate per request. Removing both fixed arguments
makes the missing clause sort first. All 300 supports must be zero. The
16-fold improvement applies to the expensive missing-last case.

Soda runs include conversion and search using size 3, minimum support 4,
and grounded predicates. Inputs in table order were
`../Pattern-miner-mm2/data/ugly-sodaDrinker.metta`,
`data/ugly-sodaDrinker-10k.metta` and `tests/fixed-soda.metta`.
The 10k difference is within run-to-run variation. These tests do not
establish performance for deeper searches on large datasets.

## Validation

Run the following from the newminer directory.

```bash
bash scripts/test-fixed-depth-support.sh
bash scripts/test-fixed-depth-canonical.sh
bash scripts/test-fixed-depth-budget.sh
bash scripts/test-fixed-depth-generation.sh
bash scripts/test-fixed-depth-predicates.sh
python3 scripts/test-factorized-count.py
```
