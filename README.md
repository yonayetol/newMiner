# newminer

## Fixed-size top-down MM2 miner

The current depth-limited miner is implemented in **MeTTa rules executed by
MM2/MORK**. It starts with exactly K abstract clause slots and specializes the
whole conjunction directly from raw facts. `depth` is required: the initial
state is depth zero, and each global specialization adds one. At the ceiling,
the miner evaluates support and output eligibility, then stops creating children.
The required `allow-variable-predicates` switch controls expression creation:
`true` permits variable predicates; `false` creates expressions with concrete
predicates observed in the data and fresh argument variables. This restriction
applies during search, including nested expressions.

The MM2 launcher accepts **1 to 62 clauses**. The smallest depth that can
produce a connected output is `2*K - 1`. Start with 7 for four clauses or
9 for five. These are lower bounds. Runtime depends heavily on the number
of shapes and variable identifications. The upper size limit is a format
limit, not a practical search target.

Try a four-clause example from this directory. The single self-loop can
satisfy multiple clauses in an assignment.

```sh
work=$(mktemp -d)
printf '(R a a)\n' > "$work/edges.metta"
scripts/run-fixed-depth-mm2.sh "$work/edges.metta" 4 1 7 false "$work/four.metta"
wc -l "$work/four.metta"  # 21 eligible conjunctions
```

Run on the original Ugly-59 facts from this directory:

```sh
scripts/run-fixed-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 5 false \
  out/ugly59-mm2-grounded.metta
less out/ugly59-mm2-grounded.metta
cat out/ugly59-mm2-grounded.metrics.tsv
```

The arguments are `DATA SIZE SUPPORT DEPTH ALLOW_VARIABLE_PREDICATES OUTPUT`;
here they select size 3, minimum support 4, depth 5, and grounded predicates.
Use `true` to retain the original variable-predicate search. Creating a shape
with a concrete predicate costs one specialization step in grounded mode, so
equal depth ceilings across the two modes do not imply equal specificity.
Grounded mode removes variable-predicate branches to reduce search work;
the actual runtime depends on the dataset and ceiling.

Each run saves exactly two files:

- `out/ugly59-mm2-grounded.metta`: only the mined `expanded-conjunct` records.
- `out/ugly59-mm2-grounded.metrics.tsv`: the parameters, elapsed time, execution
  steps, CPU time, peak memory, evaluated states, and conjunction count.

Both paths must be new. `MORK_BIN` can select another MM2/MORK executable;
the default is `../MORK/target/release/mork`. Very shallow ceilings can produce
no eligible output.

Search, specialization, support, and output selection execute in
[src/fixed-depth.metta](src/fixed-depth.metta),
[src/fixed-depth-terms.metta](src/fixed-depth-terms.metta),
[src/fixed-depth-canonical.metta](src/fixed-depth-canonical.metta),
[src/fixed-depth-support.metta](src/fixed-depth-support.metta), and
[src/fixed-depth-output.metta](src/fixed-depth-output.metta).
For K ≥ 4 the launcher replaces the small canonicalization and support
modules with [fixed-depth-wide-canonical.metta](src/fixed-depth-wide-canonical.metta)
and [fixed-depth-wide.metta](src/fixed-depth-wide.metta).
The shell launcher validates parameters, uses MORK to wrap raw facts as data,
and saves the exact `expanded-conjunct` rows emitted by those rules. It uses no
Python mining or grouping stage. Input preparation, state, and logs are temporary
and are removed automatically, including after failure. An incomplete run does
not publish either completed output file.

The MM2 planner starts each connected join with the least frequent clause.
It prefers clauses sharing variables with the growing join, breaking ties
by encoded clause order on the larger path. This avoids multiplying
independent endpoints before joining their connecting clause. A clause with
zero matches rules out the join. A positive count below the threshold cannot
rule it out because a match can have several extensions.

Sizes 1–3 use `count-fast` below 128 facts and `count-factorized` for
larger datasets. Sizes 4–62 use `count-factorized` per connected component.
Execution order preserves cache keys and variable identities. Component
counts are cached on immutable FACT input. Only connected patterns are
published. See [support limits](docs/specialization-depth.md#support-and-format)
for details on disconnected products. Whole-clause slots reuse
data-derived expression shapes, and the search stops growing branches that lack
enough remaining depth to become eligible outputs. These changes preserve the
conjunctions and supports for each requested ceiling. Canonicalization runs in
MeTTa, so this entry point does not need the removed
`canonical_indexed_conjunction` helper. The current MORK build must include
both counters and the standard term helpers.

Run `python3 scripts/test-fixed-depth-wide.py` for the larger sizes. It checks
canonicalization against exhaustive ordering, both predicate modes, exact
support, graph connectivity and the four- and five-clause searches.
Run `bash scripts/test-fixed-depth-support.sh` to verify join plans, zero
shortcuts, both counting routes and numeric comparisons. No Rust sorting
helper is required. Run `python3 scripts/test-factorized-count.py` for
independent ground-count and stored-variable fallback checks. See the
[MM2 join benchmarks](docs/mm2-join-order-2026-12-23.md) for timings and limits.

After updating MORK or its helpers, check the current miner with
`scripts/test-fixed-depth-canonical.sh`, `scripts/test-fixed-depth-support.sh`,
`scripts/test-fixed-depth-predicates.sh`, `scripts/test-fixed-depth-generation.sh`,
and `scripts/test-fixed-depth-budget.sh`.

For updated MORK, also run `bash scripts/test-mork-compatibility.sh`. Set
`MORK_BIN` explicitly to the freshly built executable; pulling MORK source does
not replace the executable. The [December compatibility report](docs/mork-compatibility-2026-12-11.md)
records the required helper integration, correctness checks, and comparisons
against the preserved old executable.

The [larger-data benchmark](docs/large-depth-benchmark-2026-12-11.md) measures
depths 8–9 on Soda-59 and deeper size-3 searches on the 10k and 100k fixtures.
It records completed runtimes separately from three-minute search timeouts.

The [current performance report](docs/newminer-performance-2026-10-24.md)
records the support and search optimizations, output comparisons, and measured
59-fact and 10k runs.
The [grounded newminer versus normal miner benchmark](docs/newminer-vs-normal-benchmark-2026-10-25.md)
compares `allow-variable-predicates=false` at multiple depth ceilings with
Pattern-miner-mm2's full size-3 run, including the limits of that comparison.
The [expanded miner benchmark matrix](docs/newminer-miner-matrix-2026-10-25.md)
compares both miners across Soda and ISURP datasets, conjunction sizes,
support thresholds, and newminer depth ceilings; timed-out runs are marked.

See the [depth guide](docs/specialization-depth.md) for semantics, direct MM2
configuration, current limits, and output format. The
[MM2 validation report](docs/mm2-depth-validation-2026-10-23.md) records completed
checks and actual Ugly-59 runs with variable predicates allowed: 6 conjunctions
at depth 5 and 195 at depth 6.
The [depth benchmark](docs/ugly59-depth-benchmark-2026-10-23.md) records runtime,
conjunction counts, and concrete examples at each measured depth for that mode.
The [predicate-mode benchmark](docs/predicate-mode-benchmark-2026-10-23.md)
records grounded-mode results and fresh comparisons with variable predicates.
To measure grounded mode on the same data, choose a new output directory:

```sh
MM2_TIMEOUT_SECONDS=900 scripts/benchmark-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 false \
  out/ugly59-grounded-depths 0 1 2 3 4 5
less out/ugly59-grounded-depths/depth-5.metta
cat out/ugly59-grounded-depths/depth-5.metrics.tsv
```

The benchmark keeps only the conjunction and metrics file for each depth.
The linked benchmark reports describe earlier runs and their historical artifacts.

The temporary Python validation harnesses have been removed; running this
miner requires no Python.

The [native Rust miner](native/README.md) remains a separate reference implementation;
its earlier depth implementation did not fulfill the requested MM2 execution.
The [native validation report](docs/specialization-depth-validation-2026-10-23.md)
contains Rust measurements, not MM2 measurements. The
[earlier backend plan](docs/fixed-size-top-down-miner-plan.md) records that history.

The earlier Python grouping prototype and its tests have been removed.
Its [historical notes](docs/pattern-families.md) and
[superseded proposal](docs/patterns-of-patterns-proposal.md) record the abandoned
approach.

## Legacy MM2 miners

`newminer` is an independent MM2/MORK experiment that preserves the pattern
miner's conjunction language and public output:

```metta
(expanded-conjunct 3
  ((Inheritance (var 0) ugly)
   (Inheritance (var 0) human)
   (Inheritance (var 0) sodaDrinker))
  4)
```

It does not use Stitch as a literal program compressor. Instead it adapts the
top-down idea to conjunctive pattern mining: start with a variable-only,
connected relational skeleton; retain variable slots as valid specialization
states; specialize predicate slots from observed facts; then count each
canonical conjunction with the same support semantics as `freq-miner`.

For the soda-10k fixture, size two covers both connected shapes emitted by the
normal miner: shared subject and shared object. The fixture generator writes a
compact `newminer-sink-pair-support` statistic for the shared-object shape;
this is the sum of squared predicate frequencies. It preserves the exact
support while avoiding an 11-million-binding materialization in MORK.

The legacy soda-specific entry point covers shared-subject size-three shapes.
The generic entry point discovers single-clause patterns recursively from
FACT data, then enumerates connected variable mappings at arbitrary nested
positions through sizes 1–3. It emits only the requested final size. Variable
labels and clause order are canonicalized before repeated joins are counted.

```sh
MORK_BIN=../MORK/target/release/mork scripts/run-tests.sh
scripts/benchmark-soda-10k.sh 100 3
scripts/benchmark-matrix.sh
scripts/benchmark-edges-gene-regulates-10k.sh
```

Use the generic runner for nested benchmarks (data files remain Git-ignored):

```sh
python3 scripts/benchmark-generic.py data/edges-gene-regulates-gene-10k.metta \
  regulates --support 100 --size 2 --out out/generic-edges10k
python3 scripts/test-generic-growth.py
python3 scripts/benchmark-generic-matrix.py --out out/generic-matrix \
  --archive mined-conjunctions/generic-matrix --timeout 600
```

The runner filters the requested relation, accepts bare or FACT-wrapped data,
and starts discovery from a root variable. It does not supply a `gene` seed.
The output directory must be new; it retains inputs, logs, timing, hashes and
conjunctions. `scripts/compare-conjunctions.py OLD NEW` compares actual patterns
and support, ignoring variable names and clause order. The generic code reuses
the existing recursive single-clause specializer; joining is NewMiner-owned.
Install the helper extension (including `indexed_growth.rs`) and rebuild MORK
before running the generic tests on another checkout.

The growth regression test checks bound versus literal extension operands,
self-growth, different predicates, nested variable sharing, and sizes 1–3.
Every emitted support in the small fixture is checked by an independent join
oracle. The matrix runner executes cases sequentially and archives completed
outputs with measurements; a timeout remains marked incomplete.

Generic benchmarks require a systemd user session. Each miner runs with a hard
2 GiB memory cap and no swap (`--memory-mib` changes the cap); failure to create
the scope fails the run rather than falling back to unlimited memory. Evaluation
errors are logged at error level and invalidate the run. Do not enable trace
logging for performance measurements: it formats query-traversal diagnostics.
The helper installer also applies the MORK trace-formatter memory-leak fix.
The Linux formatter regression can be run from `../MORK` with
`cargo run --release -p mork-expr --example show-memory`.

`oldy-newMiner-idea.pdf` is the architecture reference for this implementation.

### Optional single-clause streaming counter

The default hybrid support-count routing is unchanged. On a workload where
indexed direct counting is known to be faster, opt in for size 1 only:

```sh
MM2_SINGLE_CLAUSE_COUNTER=stream scripts/run-fixed-depth-mm2.sh data.metta 1 100 3 false result.metta
```

The exact support semantics, zero-match behavior, and search completeness
are unchanged. The alternative is not uniformly faster: factorized counting
can win on other data distributions. Benchmark both modes using the same input,
minimum support, depth and runtime, compare canonical patterns and supports,
and choose the mode based on repeated measurements. Other conjunction sizes
and unconfigured support module calls retain the existing hybrid routing.
