# newminer

`newminer` is an independent MM2/MORK experiment in compression-first
conjunctive pattern mining. It intentionally uses the same stack as
`Pattern-miner-mm2`: MeTTa/MM2 rules, MORK scheduling, and the MM2-Helper
`count-fast` sink. It contains no Rust miner.

The first experiment is deliberately narrow: unary, subject-anchored facts of
the form `(Inheritance subject predicate)`. That lets us compare a different
search and selection algorithm without changing the runtime.

## Algorithm

The public request is `(run-newminer)`. The pipeline creates candidate
conjunctions, counts support with MORK, and computes an explicit
description-length utility. Unlike the existing frequency miner, the result
contains that compression evidence instead of treating support as the final
ranking.

The initial source handles pairs and triples. A partial conjunction's support is
an upper bound for every extension, so support below `MIN-SUPPORT` is pruned
before deeper growth. Each candidate has the following transparent model:

```text
utility = support × 2 × (literal_count - 1) - (2 + literal_count)
```

The current vertical slice publishes positive-utility candidates and has the
support-gated top-down expansion needed for a fair MORK timing comparison.
Greedy non-overlapping library rewriting is the next MM2 stage; until it lands,
`newminer-compressive` is a scored candidate stream rather than a final
selected library.

## Run

```sh
MORK_BIN=../MORK/target/release/mork scripts/run-tests.sh
scripts/benchmark-soda-10k.sh
scripts/compare-soda-10k.sh
scripts/benchmark-parameters.sh
scripts/benchmark-matrix.sh
```

The test loads the small Ugly Soda Drinker fixture from the existing project
only as test input; no miner source is shared or modified. The benchmark script
generates a separate true 10K soda fixture, then runs it through MORK.
