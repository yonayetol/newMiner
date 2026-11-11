# MM2 newminer: generation, counting, and depth-budget performance

This report measures the current MeTTa miner after reducing repeated generation
work, choosing between the installed support counters, and stopping branches
that cannot produce an eligible conjunction within the depth ceiling. Mining,
canonicalization, support counting, and pruning remain MM2 rules. The shell
only prepares input, runs MORK, and saves conjunctions and metrics.

The output contract remains exact conjunction records with their original
support values. Fewer internal states are deliberately evaluated. A requested
depth is a ceiling; a completed search may now stop below it.

## What changed

### Whole-clause shapes are discovered once

Previously, each whole-clause slot `(var N)` requested every input fact for
every growing parent. Those full values were retained as intermediate
observations even though grounding an entire clause is forbidden. Generation
only needed their expression shapes.

The miner now discovers the relevant schemas once: expression arities in
variable-predicate mode, or concrete heads and argument counts in grounded
mode. Parents reuse those schemas. A variable appearing inside another clause
still receives observations from that clause's matches, so nested shapes are
not lost. Compound heads, different arities, atoms, and empty expressions keep
their existing behavior.

For the 10,000-fact input, the old depth-2 frontier included 3,390
subject-grounded parents with two remaining whole-clause slots. Growing those
parents could request approximately `3,390 × 2 × 10,000 = 67.8 million`
full-fact observations. This is a calculation from the rules and dataset
structure, not a profiler measurement of the stage where a process was killed.

### Exact counters are selected per uncached component

Disconnected variable components still have independent assignments, so their
supports multiply. Canonical component counts remain cached.

The current routing rule selects `count-factorized` for connected multi-clause
components when the dataset has at least 128 facts and at least two clauses
have private variables. A private variable occurs in that clause and no other
clause of the component. Other components use `count-fast`, including all
single clauses and all queries on smaller datasets.

This is a cost heuristic, not a support approximation. Both routes count the
same satisfying fact assignments, including reuse of a fact across clauses.
The installed factorized implementation builds factors by traversing the MORK
space for each clause. That setup can outweigh its savings on small or
selective queries. Broad joins with independent branching can benefit greatly
from avoiding assignment enumeration. The 128-fact threshold is an initial
policy, not a measured universal optimum; variable structure alone does not
predict selectivity or every difficult cyclic join.

Repeated requests to canonicalize the same raw support component within a
frontier now share one canonicalization task. Its result is delivered to every
requesting state and slot, then temporary records are removed.

### Branches use a lower bound on required remaining steps

Let `W` be the number of whole-clause placeholders, and `C` the number of
components in the graph connecting clauses that share a variable. An eligible
descendant requires at least:

```text
W + C - 1 additional specialization steps
```

Each whole-clause placeholder needs an expression shape. Shape creation uses
fresh variables and cannot join previously disconnected components. Ground
value substitutions cannot create shared variables. Identifying two variables
can merge at most two components, so connecting `C` components needs at least
`C - 1` identifications. Identifying two whole-clause placeholders would create
duplicate clauses, which are rejected and cannot later diverge.

Generation stops when the remaining depth is smaller than this bound. Current
state support and output eligibility are checked before pruning. The bound may
underestimate the work required; that only leaves some unproductive branches
in the search. It does not remove an eligible output reachable within the cap.
The component calculation supports the miner's existing sizes 1, 2, and 3 and
makes no assumptions about predicate names or a particular dataset.

At the size-3 root, `W=3` and `C=3`, so ceilings below 5 cannot produce an
eligible conjunction and now finish after evaluating the root. For ceilings
that can produce results, intermediate branches also benefit from the bound.

Internal visit depths need a distinction: a state that cannot lead to output
may lose its shortest path through pruning and later be generated through a
different parent. Retained canonical patterns must belong to the unpruned
search, but their recorded depths need not all match its earliest visits.
Paths to eligible within-cap outputs remain available.

## Measurements

All comparisons use conjunction size 3 and minimum support 4. Each depth is a
fresh process. `execution_steps` counts executed MM2 rules, not specialization
depth. `evaluated_states` counts visited canonical search states, many of which
are ineligible for output. Conjunction outputs are cumulative through the cap.

The fresh pre-change 59-fact baseline used the same installed MORK executable
with pre-change MeTTa modules. Its result is preserved in
[`before-ugly59-grounded-depth5.metrics.tsv`](../out/counter-generation-20261024/before-ugly59-grounded-depth5.metrics.tsv).

| Dataset | Version | Predicate variables | Depth | Wall seconds | Peak RSS KiB | MM2 steps | Evaluated states | Conjunctions |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly-59 | Before | false | 5 | 59.173 | 29,860 | 3,118 | 2,084 | 2 |
| Ugly-59 | Optimized | false | 5 | 0.903 | 9,212 | 1,474 | 34 | 2 |
| Ugly-59 | Optimized | true | 5 | 3.104 | 9,176 | 1,554 | 103 | 6 |
| Ugly-59 | Optimized | false | 6 | 4.012 | 12,200 | 2,102 | 865 | 27 |
| Ugly-59 | Optimized | true | 6 | 21.502 | 23,768 | 3,692 | 3,633 | 195 |
| Ugly-10k | Optimized | false | 3 | 0.787 | 14,152 | 228 | 1 | 0 |
| Ugly-10k | Optimized | true | 3 | 0.568 | 12,024 | 228 | 1 | 0 |
| Ugly-10k | Optimized | false | 5 | 13.693 | 19,064 | 1,474 | 34 | 2 |
| Ugly-10k | Optimized | true | 5 | 10.489 | 21,796 | 1,554 | 103 | 6 |

On the controlled Ugly-59 depth-5 grounded run, elapsed time fell by 65.5×,
from 59.173 to 0.903 seconds. Both conjunction rows and their supports match
exactly. The other 59-fact optimized depth-5 and depth-6 outputs also match the
archived conjunction/support files byte-for-byte.

Both 10,000-fact depth-5 runs completed under the same 4 GiB memory cap with
swap disabled. Grounded mode returned two patterns with supports 100,504 and
52,865,357,500. Variable-predicate mode returned six patterns with supports
1,000,000,000,000; 310,160,000; 218,605,000,000; 100,504; 67,044,370; and
52,865,357,500. These were independently checked from the dataset's degree
counts. This is a completion result, not a before/after speed ratio: the earlier
10k process failed during its depth-3 run.

Optimized conjunctions and metrics are in
[out/optimized-depth-budget-20261025](../out/optimized-depth-budget-20261025).
The controlled baseline is in
[out/counter-generation-20261024](../out/counter-generation-20261024). The
optimized benchmark used a 300-second per-run timeout and the 4 GiB/no-swap
scope. Completed 10k depth-5 runs took 13.693 seconds grounded and 10.489
seconds with variable predicates. These are single sequential samples on the
same machine; each metrics file contains the full launcher measurements.

The older October 23 timings used a different runtime and canonicalization path
and remain semantic references rather than controlled timing baselines.

The earlier 10,000-fact benchmark reached depth 3 and then was killed near its
4 GiB memory cap in both modes. Grounded mode exited 137 after 168.04 seconds
with 4,188,236 KiB peak RSS; variable-predicate mode exited 137 after 168.91
seconds with 4,187,972 KiB peak RSS. Neither run produced a completed result;
their conjunction counts, evaluated-state counts, and MM2 step counts are
unavailable. Controller OOM counters were not retained, so exit 137 alone is
not presented as proof of an OOM kill. See the
[preserved benchmark artifacts](../out/ugly10k-count-factorized-20261024-5oPHMBUU).

## Correctness checks

`scripts/test-fixed-depth-generation.sh` compares the optimized miner with an
explicitly supplied pre-change source tree. It checks exact conjunction and
support equality, retained-pattern inclusion, depth ceilings, and that pruning
does not invent a shorter path than the unpruned search. A direct generation
fixture with ample depth budget checks exact child-set equality separately.

The generic fixture includes a bare atom, an empty expression, multiple
arities, compound predicates, and nested terms. One parent shares a variable
between a whole clause and `(Wrap (var 0))`; the nested term has an arity absent
from top-level facts. Both modes preserve this additional shape. Probes inspect
actual emitted domain requests and confirm whole-clause scans are absent.

Completed comparisons against the pre-change snapshot. The table records the
first pruning version before tight-budget domain skipping; the latter was
rerun on the same fixtures and preserved every conjunction and support row.

| Fixture | Predicate variables | Size | Depth | Evaluated states | Conjunctions |
| --- | --- | ---: | ---: | ---: | ---: |
| Generic nested | false | 1 | 2 | 17 | 12 |
| Generic nested | false | 2 | 3 | 120 | 12 |
| Generic nested | false | 3 | 3 | 1 | 0 |
| Generic nested | true | 1 | 2 | 20 | 14 |
| Generic nested | true | 2 | 3 | 115 | 5 |
| Generic nested | true | 3 | 3 | 1 | 0 |
| Five mixed-predicate facts | false | 3 | 5 | 278 | 8 |
| Five mixed-predicate facts | true | 3 | 5 | 187 | 6 |

Every output and support row matched the baseline in these eight searches.
After tight-budget skipping, the five-fact size-3 fixture visited 144 states in
grounded mode and 103 in variable-predicate mode, with the same 8 and 6 outputs.
The mixed-predicate fixture includes positive size-3 outputs: support 9 for
three `Likes` clauses sharing a person, support 5 for one `Owns` and two `Likes`
clauses sharing a person, and support 35 for three variable-predicate clauses
sharing a subject.

The separate support suite checks exact counts and counter routing, including
zero matches, selective joins, duplicate clauses, cycles, and a 1,300-edge hub
with `1,300³ = 2,197,000,000` matching triple assignments. The counter routing
does not require enumerating those assignments.

Boundary tests cover exact remaining-budget equality, one step below, all
size-1 through size-3 component shapes, and the maximum accepted 64-bit depth.

## Reproducing runs

From `newminer`, choose a new destination for each run. The launcher writes
only the conjunction file and its companion metrics file:

```sh
MM2_TIMEOUT_SECONDS=900 scripts/run-fixed-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker-10k.metta \
  3 4 5 false out/ugly10k-optimized-grounded-depth5.metta
```

Use `true` for variable predicates. For 59 facts, use
`../Pattern-miner-mm2/data/ugly-sodaDrinker.metta`. Increase the required depth
argument to request further specialization; it does not change conjunction
size or the meaning of support. The timeout above is independent of any
operating-system memory limit used by the benchmark harness.

Run the regression without a baseline for its permanent assertions, or supply
a source tree containing the five pre-change `src/fixed-depth*.metta` modules:

```sh
scripts/test-fixed-depth-generation.sh /path/to/pre-change-newminer
```

These changes do not make every larger or deeper search cheap. Many distinct
heads, arities, nested domains, and useful specializations can still produce a
large search. The pruning bound removes branches that cannot meet output
requirements within the budget; it does not rank, summarize, or discard
otherwise eligible conjunctions.
