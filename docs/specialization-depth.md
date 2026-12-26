# MM2 specialization depth and predicate settings

The fixed-depth miner runs as MeTTa rules in MM2/MORK.

The required **`depth`** parameter limits how far the mining search specializes
a conjunction. The program takes the original dataset and stops generating
specializations when it reaches the ceiling. This is a generic search parameter,
with no Ugly-59 predicates, entity names, arities, or nesting levels hardcoded.
The required **`allow-variable-predicates`** switch chooses whether newly
exposed expressions may have variable predicates or must have concrete
predicates taken from the data.

The implementation is in [fixed-depth.metta](../src/fixed-depth.metta),
[fixed-depth-terms.metta](../src/fixed-depth-terms.metta),
[fixed-depth-canonical.metta](../src/fixed-depth-canonical.metta),
[fixed-depth-support.metta](../src/fixed-depth-support.metta), and
[fixed-depth-output.metta](../src/fixed-depth-output.metta). Search control,
specialization, support counting, and output selection execute in these MM2
rules, using existing generic runtime operations for terms and matching.

The earlier standalone Rust implementation in `native/` is a separate reference.
It reads and writes MeTTa syntax but does not execute this MM2 program. Its
[validation report](specialization-depth-validation-2026-10-23.md) records native
results only. The earlier Python prototype that grouped completed output has
been removed.

## Run and inspect

From the `newminer` directory:

```sh
scripts/run-fixed-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 5 false \
  out/ugly59-mm2-grounded.metta
less out/ugly59-mm2-grounded.metta
cat out/ugly59-mm2-grounded.metrics.tsv
```

This selects conjunction size 3, minimum support 4, depth ceiling 5, and grounded
predicates. Change `false` to `true` to permit variable predicates. Choose a
fresh output filename for each run. Press `q` to leave `less`.

```text
scripts/run-fixed-depth-mm2.sh DATA SIZE SUPPORT DEPTH ALLOW_VARIABLE_PREDICATES OUTPUT
```

The launcher requires all six arguments. `DEPTH` must be a nonnegative integer
and `ALLOW_VARIABLE_PREDICATES` must be exactly `true` or `false`; missing or
invalid settings are rejected before reading the dataset. `DATA` contains raw
ground MeTTa facts, including
multiline expressions and comments. MORK's converter wraps each complete input
expression in `FACT` so source data is isolated from executable rules and search
state. Repeated identical facts share one atomspace entry.
The MM2 startup rejects variables and reserved `(var ID)` markers in source
facts before creating the initial search state.

The launcher invokes MORK on the five `.metta` modules. After successful MM2
completion, `awk` copies the exact emitted `expanded-conjunct` records to
`OUTPUT`; this step performs no mining, support calculation, grouping, or
abstraction. Each successful run saves exactly two files:

| File | Contents |
| --- | --- |
| `OUTPUT` | Only the mined `expanded-conjunct` records, one per line. |
| `OUTPUT` with its final `.metta` replaced by `.metrics.tsv` | Parameters and measured run statistics, as `metric<TAB>value` rows. |

If `OUTPUT` has no final `.metta`, the metrics filename is `OUTPUT.metrics.tsv`.
Both paths must be new. Wrapped input, MM2 state, logs, and other intermediate
files exist only in a temporary directory that is removed automatically on
success or failure. Errors are reported concisely on standard error; an
incomplete run publishes neither completed file.

The metrics file records the dataset and settings, conjunction count, evaluated
states, and resource measurements:

| Measurement | Meaning |
| --- | --- |
| `wall_seconds` | Elapsed launcher time covering input conversion, MM2 search, output validation, and extraction. |
| `search_wall_seconds` | Elapsed time of the MORK search process, including its input loading and state serialization. |
| `execution_steps` | Actual MM2 execution steps consumed by the search. |
| `maximum_depth_reached` | Deepest state actually evaluated; this can be below the ceiling when no remaining branch can produce an output. |
| CPU time | User and system CPU seconds summed across conversion and search. |
| `peak_rss_kib` | Larger of the conversion and search peak resident-memory measurements, in KiB. |

`execution_steps` is separate from specialization `depth`, the number of evaluated
states, and the configured execution cap `max_steps`. It measures the MM2
execution work actually performed. CPU time and peak memory cover conversion
and search, rather than all shell-launcher operations.

The default executable is `../MORK/target/release/mork`. Override it with
`MORK_BIN`. The default wall-clock timeout is 120 seconds and the MM2 execution
step ceiling is 10,000,000; use `MM2_TIMEOUT_SECONDS` and `MM2_MAX_STEPS` to
change them. Timeout, evaluation failure, or an exhausted step budget fails the
run without publishing a completed output file. These execution limits are
separate from the requested specialization depth.

## Agreed behavior

| Setting | Search behavior |
| --- | --- |
| `depth` omitted | Reject the invocation before mining; a value is required. |
| `depth = 0` | Evaluate only the initial abstract conjunction. |
| `depth = 1` | Allow at most one specialization step from that initial state. |
| `depth = D` | Mine eligible conjunctions reachable within at most D specialization steps. |

`depth` is a nonnegative integer with no default. Lower depth permits broader
patterns; higher depth permits more specific ones. It is a ceiling, so support
pruning can stop a branch sooner.

The initial conjunction has exactly K independent clause slots at depth zero.
Each specialization transition adds one: binding a variable to an observed
value, exposing an expression shape with fresh variables, or identifying two
variables. Replacement is global across the whole conjunction, including
heads, nested terms, and repeated occurrences. It counts as one step even when
several positions change. Choosing K, canonicalizing, calculating support, and
emitting output do not increase depth. Depth differs from clause count and term
nesting depth.

## Predicate mode

| `allow-variable-predicates` | Expression specialization |
| --- | --- |
| `true` | Expose the observed expression shape with fresh variables, including its head. The head can remain variable or specialize later. |
| `false` | Expose the observed expression shape with its concrete head and fresh argument variables in one step. |

With `true`, a clause can have the following form:

```metta
((var 0) (var 1) sodaDrinker)
```

With `false`, every expression predicate is concrete. For example, these two
clauses can share their subject while keeping their predicates grounded:

```metta
(Inheritance (var 0) sodaDrinker)
(Inheritance (var 0) ugly)
```

The miner discovers predicates from matching input facts. It can mix different
predicates in a conjunction, such as `worksAt` and `locatedIn`; it does not
require all clauses to use the same predicate. Grounded mode also applies when
specializing nested expressions. A compound ground head is preserved in full,
rather than reduced to a single symbol. Argument positions can still contain
variables, and argument variables can still be shared across clauses and
nested terms.

The switch changes child generation inside the MM2 search. Grounded mode
avoids constructing variable-headed expression shapes and their predicate
specializations; it does not first mine the unrestricted output and then
filter it. The initial K abstract clause slots still exist at depth zero, and
the existing output checks still apply.

In grounded mode, choosing an observed head is included in the step that
exposes its expression shape. For example, specializing a clause slot to
`(Inheritance (var 0) (var 1))` costs one step; with variable predicates allowed,
exposing `((var 0) (var 1) (var 2))` and then grounding its head takes two.
Therefore, depth comparisons are meaningful within a mode; equal ceilings
across modes need not yield equal specificity or comparable output sets.

Grounded mode is intended to reduce unnecessary search branches when variable
predicates are not useful to the application. It can still branch over many
observed predicates, argument values, and variable-sharing choices. Runtime
improvement depends on the data and requested depth and should be measured.

## Search and output

The MM2 program completes an entire frontier before advancing to the next
depth. Canonical deduplication records the shortest path encountered in the
retained search. Eligible outputs retain their shortest specialization distance;
states that can never contribute an output may lose earlier paths through
pruned branches. This matters when a whole observed nested term can be bound
in one step, while constructing that same term through individual shapes and
values takes several steps.

```text
frontier = {initial_conjunction}
for current_depth from 0 through depth:
    evaluate unseen canonical states in frontier
    retain eligible frequent outputs
    if current_depth == depth:
        finish without creating specialization children
    discard growth requests needing more than the remaining depth
    specialize the remaining frequent states into the next frontier
```

States at the ceiling receive ordinary support and output checks. Child
construction is guarded by `current_depth < depth`; no descendants are generated
and discarded merely to implement the ceiling.

Eligible outputs from every reached depth remain included. A state that fails
an output-only filter can still specialize below the ceiling. A shallow search
can return no conjunctions because abstract slots do not yet meet the existing
output conditions. The requested ceiling does not make the root eligible.

Before growing a state, the miner counts its whole-clause placeholders `W`
and variable-connected components `C`. Any eligible descendant needs at least
`W + C - 1` more steps: one expression exposure per placeholder and one variable
identification per component to connect. Shape creation introduces fresh
variables within an existing component; it cannot connect separate components.
Identifying two whole-clause slots would make permanently identical clauses,
which are ineligible. Grounding an entire clause is also ineligible. Therefore
these required operations cannot be combined into fewer steps. A branch grows
only if the remaining depth is at least this lower bound, including equality.

This check preserves all emitted conjunctions and supports while reducing
visited states. For example, three initially separate placeholders need at
least five steps, so ceilings below five can finish at the root with no output.
The ceiling is not a requirement to visit that depth. Other output rejection
conditions do not automatically prune a branch.

When the remaining budget equals the lower bound, every remaining step must
reduce the bound. The miner therefore skips ordinary value bindings and
non-placeholder shape queries at those states. It still considers whole-slot
shapes and variable identifications across different components. With
K ≥ 4 and flat facts, tight searches expose independent whole slots before
joining. Each such slot is interchangeable. Merging it into an argument
would require an expression inside a fact when the slot is exposed, so no
eligible match could survive. Nested inputs disable this shortcut.

Reaching the ceiling completes the bounded search successfully. Breadth-first
search can retain a large frontier, and a high depth can still explore many
patterns. Depth is a control over the search, not a guarantee of small output
or bounded memory.

### Choosing the specialization order

MM2 checks the input while collecting expression shapes. Both size ranges
use the same result. It checks one- and two-argument facts directly and
walks the elements of other expressions. A nested argument or a compound
predicate disables both flat-data shortcuts for the entire dataset.

| Input | Generation rules |
|---|---|
| Nested facts | General search with the depth budget and all applicable variable merges |
| Flat facts with variable predicates, K ≥ 4, or other relation arities | Canonical ordering |
| Flat unary and binary facts with grounded predicates and K ≤ 3 | Canonical ordering plus connected growth |

Canonical ordering expands the lowest-index independent whole-clause
placeholder first. If a placeholder also occurs inside another clause,
the generator keeps all whole-clause choices. Once a clause has a constant
argument, it skips further variable merges. A concrete predicate alone
does not count as a constant argument.

### Connected growth

For the last row of the table, every connected answer can expose all clauses and
build a spanning tree of shared variables first. Additional equalities and
constants can wait until the clauses are connected. Every match of the
final pattern extends to a match of each less constrained intermediate
pattern, so the support threshold cannot remove this route. Grounding
a variable shared across m positions costs m steps including the preceding
m−1 merges. Binding those positions separately has the same cost.

The miner also uses three local shortcuts.

* For same-predicate stars with distinct leaves, binding any leaf produces
  the same canonical child. Only the first leaf needs a domain query.
* When two variables remain and all clauses are exposed, a strict child
  has at most one variable. Each eligible clause must retain that variable.
  The number of matches of any parent clause therefore bounds child support.
  The bound applies after evaluating the parent, whose join can have many
  more matches than a single clause.
* In `R(x,y), R(x,a), R(b,y)` with four distinct variables, fixing either
  leaf leaves the middle clause abstract under the output filter. Skip
  these bindings on the final step only. Earlier steps still allow
  descendants that change which witnesses qualify.

Run `scripts/test-fixed-depth-generation.sh PATH_TO_BASELINE` with a source
tree containing the earlier `src/` to compare complete patterns and supports.
Use `scripts/test-fixed-depth-ordering.sh` to inspect individual generation
decisions and `scripts/test-fixed-depth-ordering-equivalence.sh PATH_TO_BASELINE`
for both predicate modes and sizes 2 through 6.

## Support and format

Support counts satisfying assignments of original input facts to the
conjunction's clauses, preserving shared-variable constraints. The same input
fact may satisfy more than one clause. The minimum-support threshold uses that
ordinary support. It never counts represented patterns, family memberships,
or skipped descendants.

For K ≤ 3 the counter switches from streaming to grouped counting at 128
facts. For K ≥ 4 the MM2 rules compute graph reachability by repeatedly
composing paths until no new pair appears. A component has one representative,
the smallest encoded clause. This handles chains, cycles, and disconnected
groups of any size. A graph with no isolated vertices can still be disconnected.

The larger path counts distinct single clauses first and skips components
with an empty clause. In each uncached component, it takes the smallest
support first and repeatedly chooses the cheapest remaining clause sharing a
variable with the current join. Encoded clause order breaks ties. Execution
order is separate from the cache key. Each component uses a single
`count-factorized` sink. Caches last for one run with immutable facts.

Only connected patterns can be emitted. Their counts must fit the MORK
counter's native unsigned word. Disconnected counts serve only to test
frequency before specialization. For K ≥ 4, partial products use i128 and
saturate at the largest legal threshold (2^63 − 1), preserving every
threshold comparison while allowing later zero factors to reset the result.
Do not read a saturated internal product as an exact disconnected count.

For up to three clauses, canonicalization compares all normalized permutations.
For larger K, it extends the smallest normalized prefixes one clause at a
time. Prefix and remainder are renamed together. Equal prefixes retain every
distinct continuation because later clauses can distinguish shared variables.
A larger prefix can never win lexicographically. Equivalent states coalesce in
the atom space. This avoids generating a list of K! permutations up front,
although highly symmetric cases can still require extensive branching.

Specialization values and expression shapes come from actual clause matches
in the input facts. Whole-clause slots reuse expression arities or concrete
heads and argument counts discovered once from the dataset. They no longer
copy every fact for each parent and slot. Other occurrences of the same variable
still contribute their matching domains, including nested shapes absent from
top-level facts. These optimizations execute in MM2 too.

The public output keeps the existing form and variable notation:

```metta
(expanded-conjunct 3
  ((Inheritance (var 0) ugly)
   (Inheritance (var 0) human)
   (Inheritance (var 0) sodaDrinker))
  4)
```

Output clauses must be expressions containing variables, distinct, and
connected through shared variables. A clause equal to another clause's proper
subtree is excluded. The abstract-clause check holds shared variables fixed
and requires every relevant witness to be compatible, including occurrences
in predicate positions and nested terms. These checks select outputs; they do
not turn output rejection into search pruning.

There are no `$meta` variables, family wrappers, source-record wrappers,
representation IDs, or membership bundles in the output.

## Direct MM2 configuration

For an existing MM2 workflow, put these inputs and the start rule in a
configuration file such as `parameters.metta`:

```metta
(INPUT MAX-SIZE 3)
(INPUT MIN-SUPPORT 4)
(INPUT DEPTH 5)
(INPUT ALLOW-VARIABLE-PREDICATES false)
(run-fixed-depth)
(exec (fd a000 start)
  (, (DEF fixed-depth-fn $p $t))
  (O (+ (exec (fd a010 start) $p $t))))
```

Load a data file whose entries are already wrapped as `(FACT ground-atom)`:

```sh
../MORK/target/release/mork run parameters.metta state.metta \
  --aux-path facts.metta \
  --aux-path src/fixed-depth.metta \
  --aux-path src/fixed-depth-terms.metta \
  --aux-path src/fixed-depth-canonical.metta \
  --aux-path src/fixed-depth-support.metta \
  --aux-path src/fixed-depth-output.metta \
  --steps 10000000 --instrumentation 0
```

For `INPUT MAX-SIZE` from 4 through 62, replace `fixed-depth-canonical.metta`
and `fixed-depth-support.metta` above with
[fixed-depth-wide-canonical.metta](../src/fixed-depth-wide-canonical.metta)
and [fixed-depth-wide.metta](../src/fixed-depth-wide.metta), respectively.
The public launcher selects the modules automatically.

The full state includes `(fixed-depth-complete)` after successful search, or
`(fixed-depth-error invalid-or-missing-input)` for invalid configuration. The
MM2 entry point itself requires both `INPUT DEPTH` and
`INPUT ALLOW-VARIABLE-PREDICATES`; the shell launcher is not the only place that
enforces their presence and validity. The normal launcher checks completion
and evaluation errors before publishing conjunctions.

## Measure different depths

The shell benchmark runs each ceiling independently and sequentially, recording
the same parameters and measurements as a single run.
It also checks that higher ceilings retain earlier outputs and their supports
within the selected mode. Its arguments are:

```text
scripts/benchmark-depth-mm2.sh DATA SIZE SUPPORT ALLOW_VARIABLE_PREDICATES OUT_DIR DEPTH [DEPTH ...]
```

For example, to measure grounded predicates on Ugly-59:

```sh
MM2_TIMEOUT_SECONDS=900 scripts/benchmark-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 false \
  out/ugly59-grounded-depths 0 1 2 3 4 5
less out/ugly59-grounded-depths/depth-5.metta
cat out/ugly59-grounded-depths/depth-5.metrics.tsv
```

The directory contains only `depth-D.metta` and `depth-D.metrics.tsv` for each
completed depth D. It retains no input copies, states, logs, hashes, or separate
summary files. Earlier benchmark reports link to historical artifacts from
the former output layout.

Use a fresh output directory and strictly increasing depth values. To compare
the two modes, repeat with `true` and a different output directory, keeping the
dataset, conjunction size, minimum support, and execution limits fixed. Record
the mode alongside the measurements: a smaller output or a different depth
alone does not establish equivalent mining work.

## Larger conjunction checks on Soda-59

These single runs used the release MORK executable, threshold 4, grounded
predicates and the first possible output depth. Times include conversion.
They are examples of this dataset's behavior, not general runtime estimates.

| K | Depth | Evaluated states | Seconds | Shared subject support | Shared object support |
|---:|---:|---:|---:|---:|---:|
| 4 | 7 | 38 | 1.085 | 1,995 | 170,321 |
| 5 | 9 | 100 | 4.462 | 6,929 | 2,876,099 |
| 6 | 11 | 282 | 16.737 | 24,723 | 51,045,881 |

Each run emitted two conjunctions. Because the subject and object sets
are disjoint, each shared-subject star has support equal to the sum of the
Kth powers of the subject frequencies. The same identity holds for object
frequencies. Both checks matched the MM2 results for all three sizes.

```bash
work=$(mktemp -d)
for k in 4 5 6; do
  scripts/run-fixed-depth-mm2.sh ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta \
    "$k" 4 "$((2*k-1))" false "$work/soda-$k.metta"
done
```

## Scope and verification

The MM2 launcher accepts K=1..62. MORK allows 63 elements in a query,
one of which is the conjunction head. A root with 62 slots is tested at
depth zero. This says nothing about the cost of reaching depth 123.
The miner supports arbitrary source predicates and
nested terms within the runtime's limits. Each input expression can contain at
most 63 elements (including its head). Restored queries and specialization
expressions support at most 64 distinct MM2 variables. Numeric parameters use
signed 64-bit integers. These are implementation/runtime limits, not properties
of the Ugly-59 dataset.

Run `python3 scripts/test-fixed-depth-wide.py` for the new path. Tests include
all 24 orderings of a four-cycle, a 12-slot symmetric case, two connected pairs
that must remain separate, 21 eligible directed trees on a self-loop at K=4,
and a K=5 conjunction with two assignments.

Before removal of the temporary Python validation harnesses, the MM2 program
passed 90 complete-output comparisons on raw facts against an independent
bounded-search oracle. Those checks covered required depth, depth-zero
behavior, finite ceilings, shortest-path specialization, global replacement,
different arities and nesting, and incomplete-run handling. The recorded
results remain available; those harnesses are no longer part of the repository.

The output-filter checks independently covered 1,256 conjunctions, including
variable heads, nested and repeated variables, clause permutations, transitive
connectivity, and conflicting abstraction witnesses. They compared the MeTTa
rules against a freeze-and-match reference and checked scratch-state cleanup.

The support checks covered 145 patterns against brute-force fact assignments
and verified a disconnected support product above the signed 64-bit range.

Ugly-59 is one verification dataset, not a source of special-case rules. Native
Rust timings and output counts in the earlier validation report should not be
read as MM2 performance measurements.

See the [MM2 validation report](mm2-depth-validation-2026-10-23.md) for the
actual Ugly-59 outputs and measured search costs.
The [depth benchmark](ugly59-depth-benchmark-2026-10-23.md) adds a sequential
timing series and examples showing how patterns specialize at each ceiling
with variable predicates allowed. Those measurements predate grounded mode.
The [predicate-mode benchmark](predicate-mode-benchmark-2026-10-23.md) records
grounded-mode timings, counts, examples, and fresh variable-mode comparisons.
Run `scripts/test-fixed-depth-predicates.sh` for the predicate-mode regression
suite, which exercises both modes and checks evaluated states as well as output.
The [current performance report](newminer-performance-2026-10-24.md) records
the hybrid counter, shape reuse, depth-budget pruning, and new measurements.
