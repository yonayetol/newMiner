# Fixed-size, whole-conjunction top-down miner

Status: approved for implementation on a new branch (2026-10-04).

Implementation branch: `feature/fixed-size-top-down`.
The first executable version is `native/` (standalone Rust, no dependencies).
Its isolated Rust-owned data index replaces MM2's shared execution/data space;
it does not call the old specializer. This deliberately changes the backend,
not the approved search semantics or the public conjunction format.

Implemented: fixed-K roots, all three specialization operators, whole-query
counting, canonicalization, connected-output filtering, structural indexes,
grouped variable elimination, valuation-domain checks, product upper bounds,
bounded query cache and explicit resource-limit failures. Native tests and an
independent exhaustive oracle cover all 27 initial small-data configurations.
Parent-delta reuse, exact joint batched child counts, external-memory search and
parallelism remain future optimizations. Full-dataset performance gates are not
yet claimed passed; see the [implementation-session record](fixed-size-top-down-implementation-session-2026-10-04.md) for measurements.

## 1. Replace the current architecture

The current generic miner discovers frequent single clauses using the existing
miner's specializer, then joins those clauses to grow larger conjunctions.
That is not the intended algorithm. Replace it with a search that fixes the
requested conjunction size at the start and specializes the entire conjunction.

For size K = 2:

```metta
$root
; Allocate two independent clause slots:
(, $c1 $c2)
; Match against pairs of database facts, then specialize this whole pattern.
```

The slot `$c1` means an arbitrary complete atom. `($c1)` would instead mean a
one-element expression, so it is not the intended root slot representation.
The initial `$root` is the conceptual top; after allocating K slots, every
search state has exactly K slots. Do not grow from size 1 to size 2 to size 3.

Do not import the old single-clause candidate generator or iterative miner.
Existing parsing, indexing, and low-level matching utilities may be reused,
but not its candidate-discovery algorithm. There will be no precomputed
frequent-single-pattern catalog or base-pattern joining stage.

This is a top-down structural specialization design inspired by the user's
idea; it is not a claim to implement the exact Stitch algorithm.

## 2. Raw database facts, isolated from execution state

Accept the original dataset unchanged:

```metta
(Inheritance abe human)
(Inheritance abe ugly)
(Inheritance abe sodaDrinker)
```

`FACT` wrappers are not part of the mathematical algorithm. The current code
uses them because its imported specializer expects them and because database
facts share a space with executable rules and temporary miner state.

Replacement design: load raw facts into an immutable, dataset-only index;
keep search state and MM2 worker rules outside that matching domain. Do not
materialize another unwrapped copy into the execution space. No predicate-name
allowlist is required for correctness: a benchmark may explicitly filter a
relation, but the miner itself must accept arbitrary heads, arities and nesting.

During implementation, inspect the available MORK space/index interfaces. If
the MM2 interface cannot provide isolated database queries, implement a small
native database-index/matching layer rather than quietly restoring wrappers
or allowing matches against miner state. Record this backend decision.

Default data semantics: unique, ground facts. Reject non-ground input explicitly
until its matching and support semantics are separately defined. Repeating a
line does not multiply support; selecting the same fact in different clause
slots is permitted. Record any explicit dataset filtering in benchmark metadata.

## 3. Search state and specialization operators

A state contains the whole K-clause pattern, a canonical key, exact support
or a sound bound, and information needed to enumerate its children.
Represent variables by stable IDs, including variables in expression-head
positions. Never assume that `Inheritance`, `gene`, or `DNA` must be constant.

For each state, match the whole conjunction and inspect valuations of its
variables. Generate children through three primitive operations:

1. **Bind to an observed value.** Replace a variable with an atomic constant
   or a complete ground expression observed in its valuations.
2. **Expose an observed expression shape.** If a valuation is an expression
   of arity A, replace the variable by an expression containing A fresh
   variables. The head position is included; it is not automatically constant.
3. **Identify variables.** Replace two distinct variable IDs by one shared ID
   everywhere in the entire conjunction. Enumerating sequences of pairwise
   identifications covers larger variable-sharing partitions.

All replacements are global for the selected variable ID. If a shared variable
is expanded into an expression, all its occurrences receive the same expression
and component-variable IDs. Independent clause variables begin with disjoint
IDs. Do not infer sharing merely because temporary names look alike.

The unchanged parent represents the option to keep a position variable.
Sequences of these primitive operations enumerate the combinations of constants,
variables, exposed expression shapes, and variable sharing. This avoids eagerly
constructing the full Cartesian product of every position's choices at once.
Canonicalization removes duplicate states reached in different orders.

Observed values and shapes must come from valuations that participate in at
least one complete match of the parent conjunction. Local clause matches alone
may be used as a superset for candidate generation, but cannot establish joint
support or justify accepting a candidate without whole-conjunction checking.

## 4. Soda example

Starting at two slots, expression-shape discovery can proceed as follows:

```metta
(, $c1 $c2)
(, ($h1 $s1 $o1) $c2)
(, ($h1 $s1 $o1) ($h2 $s2 $o2))
(, (Inheritance $s1 $o1) (Inheritance $s2 $o2))
```

These are intermediate states, not a separately mined list of single patterns.
Other branches retain variable heads or choose other observed values.

Identify `$s1` and `$s2`, then specialize the object positions:

```metta
(, (Inheritance $person $o1) (Inheritance $person $o2))
(, (Inheritance $person ugly) (Inheritance $person $o2))
(, (Inheritance $person ugly) (Inheritance $person sodaDrinker))
```

The last pattern has support 400 in the current 10K Soda dataset. At threshold
100 it is a valid output. Its general, connected ancestors can also be outputs;
the result is not restricted to maximally specific patterns.

A different identification joins object positions rather than subjects:

```metta
(, (Inheritance $person1 $property)
   (Inheritance $person2 $property))
```

Do not restrict the search to shared-subject patterns. Include cross-position
equalities, equalities within a clause, variable heads, and equalities at nested
positions. Unsupported branches disappear through matching/support pruning.

## 5. Nested expressions

Suppose `$v` has a valuation `(DNA (gene 20))`. Its branches include keeping
`$v`, binding it to the whole value, or exposing one structural level:

```metta
$v
(DNA (gene 20))
($head $arg)
```

From `($head $arg)`, further substitutions yield, among others:

```metta
(DNA $arg)
($head (gene 20))
(DNA (gene 20))
```

The `$arg` branch may subsequently expose another expression level:

```metta
(DNA ($innerHead $innerArg))
(DNA (gene $innerArg))
(DNA ($innerHead 20))
```

An exposed nested variable can be identified with a variable anywhere else in
the conjunction. Expression structure comes from observed valuations, not from
hardcoded constructor names. Expand one level at a time; do not invent deeper
structures absent from the finite input. Atomic valuations have no structural
expansion. Reject cyclic substitutions through an occurs check.

## 6. Support and safe Apriori-style pruning

Define support as the number of ordered K-tuples of facts matching the entire
conjunction under one consistent substitution. Count a tuple once, not once per
search path. This matches the intended full-binding count for ground facts and
ordinary structural matching, rather than counting only distinct subjects.

For example, a person with three properties contributes 9 matches to:

```metta
(, (Inheritance $person $a) (Inheritance $person $b))
```

There is no implicit `$a != $b`, and the same fact can fill both slots.
For N unique facts the unconstrained root has support N^K; calculate that count
without enumerating or storing all N^K tuples. Use checked arithmetic and reject
overflow rather than silently wrapping counts.

For each allowed specialization Q of P, matching tuples for Q are a subset of
those for P. Therefore support(Q) <= support(P). This is the pruning invariant:

```text
If exact support(P) < threshold, discard P and all its specializations.
```

This invariant must be tested, including expression expansion and repeated
variables. A sound upper bound below threshold also permits pruning. Reaching
the threshold during a partial count proves frequency, but does not provide
the final support to emit or all valuations needed for child generation.

Do not apply the old single-clause frequency filter. Under binding-count
semantics, one rare clause can participate in many complete tuple matches.
Example: one `(R a b)` fact joins 100 `(S a value_i)` facts; the connected
two-clause pattern has 100 matches despite R alone having support 1.
Likewise, dropping a clause is not the fixed-K specialization relation and
cannot automatically be used as an Apriori pruning test here.

## 7. Search eligibility versus output eligibility

Do not confuse an invalid output with a dead search branch.

- **Disconnected state:** keep searching. The root is disconnected, and later
  identifications can connect its clauses. A connected graph means all K clauses
  are connected through shared variables, not necessarily that every pair shares
  a variable. Nested occurrences and head positions count as occurrences.
- **Opaque root slot:** searchable, but not a final relational clause. Expose its
  structure before it can be emitted.
- **Ground clause:** exclude from output, as requested. Once a clause is fully
  ground, specialization cannot introduce variables into it, so this branch can
  be pruned. Other branches that retained variables must still be explored.
- **Repeated identical clauses:** never silently collapse K slots into fewer
  slots. Preserve multiplicity in search keys and support calculations; reject
  duplicate-clause final outputs under the requested K-distinct-clause contract.
- **Subtree clause:** if an entire clause occurs unchanged inside another,
  reject the branch; global substitutions preserve this repetition.
- **Covered abstract clause:** exclude it from output when every variable occurs
  in another clause and all other clauses containing it are compatible
  specialization witnesses with that variable held fixed (PeTTa's per-variable
  rule, corrected 2026-10-09). A successful witness cannot override a conflicting
  witness. Include head, nested and repeated variable positions.
  Continue searching: later substitutions can break a witness match.

Output a state when it has K distinct, structured clauses, at least one variable
per clause, a connected clause graph, and support >= threshold. Continue exploring
its children even after emitting it. Canonicalize variable names and clause order
without merging unequal patterns merely because they happen to match the same data.

## 8. Execution and memory strategy

The abstract root on 10,000 facts represents 100 million pairs or one trillion
triples. The implementation must not materialize that product.

- Use dataset indexes and lazy joins for whole-pattern matching.
- Collect distinct variable valuations and structural shapes incrementally;
  do not retain one full binding record per root tuple.
- Use factorized counts where proven exact; match disconnected components
  independently when their variables are disjoint and multiply component counts.
  This is query evaluation, not mining and joining single-pattern catalogs.
- Expand states on demand, with a canonical visited set and a bounded frontier.
  Spill or report resource exhaustion explicitly; never silently truncate candidates.
- Keep query join order independent from the canonical output clause order.
- Retain the trace-formatter fix, error-level evaluation diagnostics, timeout,
  and hard memory cap from the existing benchmark runner.
- Record candidate counts, pruning reasons, maximum frontier size, support-count
  work, elapsed/CPU time and peak RSS. An incomplete run must not claim completeness.

## 9. Implementation phases and acceptance gates

### Optimization priorities (approved design extension)

1. Count unconstrained roots analytically; never enumerate N^K root tuples.
2. Index observed expression shapes, constants and nested paths in the raw database.
3. Count shared-variable joins using grouped frequencies, eliminate private
   variables early, and multiply independent components instead of expanding products.
4. Canonicalize and deduplicate whole states before counting. Cache indexed clause
   query results as an evaluation optimization, never as a frequent-pattern catalog.
5. Reuse parent matching information and batch child valuation counts where the
   implementation can preserve exact multiplicities and complete child generation.
6. Reject variable identifications with disjoint observed domains. Nonempty domain
   overlap is only a necessary condition, not proof of a full joint match.
7. Use sound product/component bounds before exact counts. Do not use a single
   clause's frequency as an upper bound for a whole conjunction.
8. Optimize search order after correctness; parallel execution comes last.

Start with items 1–4 and domain checks. Parent-delta reuse, batched child counts,
and additional bounds are follow-up optimizations, not prerequisites for claiming
the basic algorithm implemented. Report which optimizations are actually present.
Use explicit state/intermediate-row/time/memory limits. Reaching a limit means
an incomplete run, not a complete smaller result.

### A. Lock semantics with an independent tiny-data oracle

Create raw Soda, mixed-head, mixed-arity, nested-DNA and nested-gene fixtures.
For tiny databases enumerate all K-tuples and independently enumerate bounded
structural abstractions/variable partitions. Check complete expected output sets,
not just the correctness of support for whatever the miner happens to emit.

Required regressions:

- K = 1, 2, 3; support thresholds on both sides of a candidate's exact count.
- Shared subject, shared object, chains and three-clause connected graphs.
- Disconnected ancestors that later produce connected outputs.
- Rare individual clauses participating in a frequent full conjunction.
- Constants, variable heads, whole-expression variables and recursive expansion.
- Nested variable identification and globally consistent repeated-variable expansion.
- Ground-clause rejection, duplicate clauses, repeated fact use and duplicate input lines.
- Equivalent clause orders/variable names; support monotonicity for every tested edge.

### B. Implement the isolated raw-data matching backend

Implement loading, dataset-only structural queries, exact tuple counting,
distinct valuation/shape discovery, and clear overflow/error handling.
Verify that executable rules and temporary states cannot match database slots.

### C. Implement the fixed-K search

Allocate K fresh root slots. Add the three specialization operators, whole-state
canonicalization, support-based pruning, visited/frontier management and output
eligibility checks. Remove dependence on old single-clause discovery and
`connected_indexed_extensions`-style base joining from this new execution path.

Gate: exact equality with the independent oracle's complete output sets and supports.

### D. Integrate and replace the benchmark entry point

Keep the public `(expanded-conjunct K PATTERN SUPPORT)` format. Accept raw data
without required FACT wrapping. Mark the current grow-from-singles implementation
as legacy so its results cannot be confused with this algorithm. Preserve earlier
artifacts and recorded normal-miner server baselines.

### E. Benchmark and explain differences

Start with small Soda subsets, then the full 10K Soda dataset, nested fixtures,
edges/FREQ and Galaxy. Reuse the existing parameter matrix and resource caps.
Save conjunctions with dataset, K, threshold and algorithm-version identifiers.
Compare canonical sets and exact supports against both the tiny-data oracle and
available normal-miner captures. Additional variable-head or structural patterns
may legitimately change counts; document actual differing patterns rather than
forcing the new implementation to reproduce a historical count.

Update the benchmark Markdown only with completed, verified measurements;
distinguish raw counts, distinct counts, missing/extra patterns and incomplete
reference checks. Performance optimization follows semantic correctness.

## Optimization implementation — 2026-10-04

Implemented exclusively inside NewMiner; MORK and MM2-Helper remain unchanged:

- Share immutable cached relation rows instead of deep-copying on cache hits.
- Cache per-variable valuation histograms, observed arities and maximum counts.
- Intersect domains lazily, visiting the smallest histogram first.
- Cache weighted projections keyed by clause and retained shared variables.
- Reject entire constant domains using safe product upper bounds, and avoid
  enumerating constants that would ground a clause. Expression expansion remains
  available independently; neither heads nor nested constructors are fixed.
- Bound both caches by row counts; retain hard process memory caps in benchmarks.

Validation: 13 native tests and 33 independent exhaustive oracle configurations,
including cache-disabled equivalence, repeated projections and nested domains.
These changes preserve fixed-K whole-conjunction search and exact support.
See [measurements and saved outputs](fixed-size-top-down-optimization-2026-10-04.md).

## Approval boundary (unchanged)

The user approved implementation on 2026-10-04. Default decisions are: unique ground facts, ordered fact-tuple
support with repeated fact use allowed, K distinct clauses at output, a variable
in every output clause, and connectedness required at output but not at the root.
