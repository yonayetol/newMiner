# newminer

## Fixed-size top-down miner (current development)

The approved replacement starts with exactly K abstract clause slots and
specializes the whole conjunction. It accepts raw facts, including nested
expressions and variable head positions, without using the old single-pattern
generator. Implementation and correctness tests are in [native/](native/README.md).

```sh
cargo build --release --offline --manifest-path native/Cargo.toml
cargo test --release --offline --manifest-path native/Cargo.toml
python3 scripts/test-fixed-topdown.py
python3 scripts/benchmark-fixed-topdown.py tests/fixed-soda.metta \
  --size 2 --support 2 --out out/fixed-soda-check
```

See the [approved plan](docs/fixed-size-top-down-miner-plan.md). Benchmarks use
hard memory limits and explicit incomplete status; full-dataset performance
validation is in progress. The implementations below are preserved as legacy
baselines, not the new search algorithm.

The [patterns of patterns proposal](docs/patterns-of-patterns-proposal.md)
describes grouping mined conjunctions with separate meta-support, preserved
member evidence, and a depth limit: lower depth shows broader representatives;
higher depth exposes more specific patterns. Implementation is deferred.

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
