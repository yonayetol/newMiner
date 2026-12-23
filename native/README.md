# Fixed-K native miner

This standalone Rust implementation is retained as a reference for the
whole-conjunction algorithm. The requested MM2 implementation now runs MeTTa
rules; see the [MM2 depth guide](../docs/specialization-depth.md). This native
backend has no external Rust dependencies.

```sh
cargo build --release --offline --manifest-path native/Cargo.toml
cargo test --release --offline --manifest-path native/Cargo.toml
python3 scripts/test-fixed-topdown.py
python3 scripts/benchmark-fixed-topdown.py tests/fixed-soda.metta \
  --size 2 --support 2 --depth 7 --out out/fixed-soda-check
```

Run from `newminer`. Benchmarking requires a systemd user session and enforces
a 2 GiB cap with no swap. The standalone binary takes:

```text
newminer-fixed DATA SIZE SUPPORT DEPTH OUTPUT [MAX_STATES MAX_ROWS TIMEOUT_SECONDS [PREDICATE]]
```

Use the Python benchmark wrapper for hard memory/process-time limits. The binary
itself enforces state, intermediate-row and cooperative time limits, not a hard
RSS limit. It supports K=1..3 explicitly, because canonicalization currently
enumerates clause permutations. Counts use checked u128 arithmetic.

The required nonnegative `DEPTH` limits the actual specialization search in
this native/Rust backend. Its depth convention agrees with the separate MM2
implementation, but its commands, resource limits, and measurements are native.
The library API is
`mine(k, threshold, depth)`; the benchmark wrapper requires `--depth`.
The initial K-slot state is at zero, and each specialization adds one.
Ceiling states receive their normal support and output checks without generating
children. Output remains ordinary `expanded-conjunct` rows with support against
the input facts. At depth zero, current eligibility rules produce no rows.
The earlier Python grouping prototype has been removed.

## Search and matching

Every state has K clause slots from the start. Operators bind a variable to an
observed ground value, expose an observed arity with fresh variables, or identify
two variables globally. Disconnected states remain searchable. Output requires
K distinct expression clauses, a variable in each clause, and connectedness via
variables (including head and nested positions). Frequent general patterns are
emitted as well as their frequent specializations.

A breadth-first queue ensures canonical states are reached at their shortest
specialization depth, including when an observed nested expression can be bound
in one step. It may retain a larger frontier than the previous depth-first
traversal; existing resource limits still apply.

Output also excludes constant clauses, clauses duplicated inside another
clause's subtree, and abstract clauses under PeTTa's per-variable rule: every
variable must occur in another clause, and **every** other clause containing it
must be a compatible specialization while that variable is held fixed.
One compatible witness cannot override an incompatible one. Variables are
checked in heads and at every nested/repeated occurrence using typed identities.
This preserves the intended rule without PeTTa's constant-head assumptions or
literal sentinel encoding. For example, `(R $x $y)` survives alongside
`(R $x (S $y))` and `(R b $y)`: the nested clause fails the frozen-`$y` check.
The earlier any-witness filter could incorrectly reject this output.

Exact subtree repetition is pruned during search because global specialization
preserves it. Abstract clauses are checked
at output time: a descendant can stop being abstract. The subtree check is
skipped for flat input facts, where nested clause repetition cannot occur.
See the [filtering checks](../docs/fixed-size-top-down-filtering-2026-10-04.md)
for examples and measured output differences.

Raw ground facts live in a separate immutable Rust-owned index. There are no
FACT wrappers, embedded executable rules, old specializer imports, or catalogs
of frequent single patterns. Clause query relations are cached only to evaluate
the current whole-conjunction query; they are never individually support-pruned.

Implemented optimizations:

- Whole-pattern canonicalization and visited-state deduplication.
- Arity and nested-path value posting lists, intersected before matching.
- Grouped weighted joins and variable elimination; private variables are summed
  out before joining, and disconnected components multiply as scalar counts.
  The root therefore never materializes N^K tuples.
- Local valuation-domain intersection and impossible-sharing rejection.
- Batched local-value frequency histograms giving sound product upper bounds
  before queuing constant specializations. These are bounds, not exact joint counts.
- A row-bounded clause-query cache, state limit, intermediate-row limit and timeout.
- The default clause-query and projection cache budgets are 300,000 rows each;
  the native CLI uses 1,000,000 rows when its filtered input has at least 5,000
  facts. The benchmark process cap still bounds actual memory use. The selected
  budget is printed in the run log and completion summary.
- Input symbols and nested expression nodes are shared. Visited patterns use
  exact, typed byte keys with compact integer IDs for symbols; long searches
  print progress every 100,000 states.
- Immutable shared query rows: cache hits do not deep-copy relations.
- Cached valuation histograms and grouped projections; lazy domain intersections
  start with the smallest histogram. Whole-domain upper bounds skip impossible
  constant refinements without skipping expression expansion.

Local valuation domains are conservative supersets of full joint valuations.
Every retained state still receives an exact whole-query support count. No
individual clause frequency is used as a conjunction frequency.

Not implemented yet: parent-delta matching, batched *exact joint* child counts,
spill-to-disk frontier/visited storage, parallelism, and specialized cyclic-join
planners. Exceeding a limit reports INCOMPLETE and does not publish search results.

## Validation and comparison

The Python oracle independently cuts ground fact tuples into constants and holes,
enumerates compatible equality partitions, then brute-force counts the resulting
patterns. It compares entire output sets and exact supports. A separate bounded
oracle checks shortest specialization distances, depth ceilings, and support
across mixed predicates, arities, nesting, and shared variables. Native tests additionally exercise
analytical-root behavior, grouped counts, indexes, parsing and resource limits.
The oracle implements abstraction independently by freezing one variable at a
time and treating witness variables as rigid terms. Dedicated regressions cover
incompatible additional witnesses and valid descendants of filtered parents.

These semantics intentionally allow variable heads and additional structural
patterns excluded by the old pipeline. Do not compare raw result counts as if
the two engines searched identical pattern languages. Keep old benchmark results
labelled legacy; new results use `fixed-k-v1` and record source/binary hashes.

See the [optimization measurements](../docs/fixed-size-top-down-optimization-2026-10-04.md)
for a controlled before/after comparison and full Soda results.

The public MeTTa format retains the existing `(var N)` convention for variables.
Internally variables are typed separately from symbols/expressions. Existing
comparison scripts reserve `(var N)` when parsing outputs; datasets using that
literal constructor need a typed output format before external comparison.
