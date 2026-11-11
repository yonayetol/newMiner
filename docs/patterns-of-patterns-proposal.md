# Earlier patterns-of-patterns proposal (superseded)

Status: superseded by the agreed
[MM2 specialization depth ceiling](specialization-depth.md), implemented
2026-10-23 as MeTTa rules executed by MM2/MORK. Its required `depth`
parameter limits the specialization search and preserves existing support and
output semantics. It requires no grouping, meta-support, or descendant counting.

The material below records the earlier discussion and the removed Python
prototype. It is historical context, not the current implementation plan.
The prototype's [historical description](pattern-families.md) remains available;
its scripts and tests have been deleted. The miner implementation baseline
referenced in that work is commit `cde6a16`.

## Historical proposal and prototype

The first version selects disjoint structural families, preserves the
variable/constant mask, and refines only to the requested depth. Meta-support
counts distinct original source conjunctions at every depth. The default writes
plain `expanded-conjunct` rows, with comments separating representative
meta-support from retained-original support. `--with-index` optionally retains
a portable source index and all original supports. The defaults are maximum
depth zero and minimum meta-support two; the CLI option is `--max-depth`.

The sections below retain the broader design discussion. Immediate-child
support thresholds, families crossing structural masks (including the broad
215/21 examples), arbitrary overlapping family selection, standalone storage
compression, and integration into the original miner's enumeration are future
work. They are not claims about the implemented stage.

Represent recurring structure across mined conjunctions with templates whose
support counts the conjunctions they represent. Retain access to the members,
their substitutions, and their original supports. The depth parameter controls
how far to descend from broad representatives toward specific patterns:
**lower depth means more abstract; higher depth means more detailed**.

The motivation is the archived Ugly Soda run: 59 facts produced 84,503
conjunctions of size three. Many records differ only in particular people or
properties. Grouping these records could make the result substantially easier
to inspect. The number of useful representatives and the storage savings must
be measured; high coverage alone does not establish a strong association in the
underlying data.

## Scope and decisions

The requested direction is to treat existing conjunction records as the data
for another level of pattern discovery, apply a minimum support at that level,
and control the detail of the resulting representation with a depth parameter.
Reuse relevant abstractions already found by the top-down miner wherever
possible.

The implemented first version is a separate post-processing stage over a
completed output file. It leaves the source file intact and writes a compact
view; an optional family index supports exact member inspection and restoration.
The default avoids storing the full forest and performing index-validation work.
This permits evaluating representation quality before changing search.
It does not reduce the work already spent enumerating the original patterns.

Broader abstraction domains, selection scores, and immediate-child support for
families of families remain design choices; the notation below is illustrative.
This feature does not
establish a blanket rule that variable predicates are irrelevant, or change
the existing miner's support and output eligibility rules.

## Two levels of variables and support

An input record is a complete expression:

```metta
(expanded-conjunct 3
  ((Inheritance (var 0) (var 1))
   (Inheritance Abe (var 1))
   (Inheritance Alaura (var 1)))
  29)
```

At the new level, `(var 0)` and `(var 1)` are quoted syntax describing the
original conjunction. Fresh metavariables such as `$PersonA` match portions of
that stored record. These two variable namespaces must remain distinct.
Changing original variable names consistently must not change the family;
changing which positions share a variable can change it.

| Quantity | Meaning |
| --- | --- |
| Original support | The existing miner's match count against the original facts, such as 29 above. |
| Meta-support over source conjunctions | The number of distinct canonical source conjunction records matched by a template. |
| Original clause count | The `3` inside `expanded-conjunct`; the template still describes a three-clause conjunction. |
| Representation depth | Distance down a selected hierarchy from broad representatives toward narrower families and original conjunctions. |

A member contributes once to meta-support even if several substitutions,
clause permutations, or discovery paths match it. Duplicate input lines must
not inflate the count. The proposed identity is the canonical conjunction
within a particular source run, with original support retained as metadata;
conflicting support values for the same identity require an input error.

For a template `T` and its structural/alignment constraints `C` over source
records `P`, define:

```text
members(T, C) = { id(p) | p in P and p satisfies T and C }
meta_support(T, C) = size(members(T, C))
frequent(T, C) = meta_support(T, C) >= min_meta_support
```

In the implemented stage, `C` retains the original structural skeleton and
canonical slot alignment; fixed slot bindings specialize that skeleton.
Equality masks and symmetric-pair ordering therefore remain part of the
matching rule even when the displayed template hides them. The optional portable
bundle records these constraints and exact member IDs; the plain view alone is
not a lossless encoding.

The support field inside each record must be generalized or excluded from
structural matching to group records with different original supports. Preserve
its actual value for every member. Adding member supports does not compute the
original-data support of the generalized conjunction.

This stage groups whole records. The inner clause count does not instruct it
to enumerate conjunctions of three source pattern records, which would be a
separate mining problem.

## Verified families in the archived output

Line numbers below are one-based and inclusive, from
`out/ugly59-k3-support4-20261009/newminer-conjunctions.metta`.
The archived run used **minimum original support 4**, size 3, and 59 facts.
The archive predates the all-witness filter correction. A verification run of
the current native miner on 2026-10-22 reproduced its output byte for byte.

The following `pattern-of-patterns` expressions are illustrative notation,
not an implemented API. The outer count is meta-support. `$OriginalSupport`
captures each member's original support without contributing an extra vote.

### Two grounded people sharing a property

Lines **84304–84493** contain 190 records, one for each unordered pair of
20 people. Each has one original subject variable, two distinct grounded
people, and the same original property variable in all three clauses.

```metta
(pattern-of-patterns
  (expanded-conjunct 3
    ((Inheritance (var 0) (var 1))
     (Inheritance $PersonA (var 1))
     (Inheritance $PersonB (var 1)))
    $OriginalSupport)
  190)
```

Here `$PersonA` and `$PersonB` range over grounded person symbols in the
observed subject role, with distinctness and canonical pair ordering.
They cannot match an original `(var N)` node. This is an explicit domain
constraint for this example; general domain inference remains a design choice.

The first record, Abe/Alaura, has original support 29; Abe/Allen has 30;
the last, Sophia/Zac, has 19. Exactly 50 of these 190 records have support 19.
Keeping literal `19` in the template would therefore describe a different,
smaller family. Allowing the two person slots to match original variable nodes
as well would broaden this shape to 211 records, lines 84283–84493.

### Two grounded properties of the same person

Lines **84274–84282** contain nine records:

```metta
(pattern-of-patterns
  (expanded-conjunct 3
    ((Inheritance (var 0) (var 1))
     (Inheritance (var 0) $PropertyA)
     (Inheritance (var 0) $PropertyB))
    $OriginalSupport)
  9)
```

Both property slots must be distinct grounded property symbols. The subject
variable is shared across all clauses, and the first property remains an
original variable.

| Line | Property pair | Original support |
| --- | --- | ---: |
| 84274 | human, man | 26 |
| 84275 | human, sodaDrinker | 31 |
| 84276 | human, ugly | 31 |
| 84277 | human, woman | 30 |
| 84278 | man, sodaDrinker | 19 |
| 84279 | man, ugly | 19 |
| 84280 | sodaDrinker, ugly | 19 |
| 84281 | sodaDrinker, woman | 15 |
| 84282 | ugly, woman | 15 |

This family qualifies at `min_meta_support = 9` and fails at 10. If it fails,
its members remain available individually unless another accepted family
represents them. A broader qualifying template can still cover them.

The missing man/woman pair illustrates why a template alone is insufficient
for exact reconstruction. Independent property domains would also generate
that absent combination. Preserve the actual binding pairs or equivalent
constraints. Allowing the property slots to match original variable nodes
would instead cover 15 records, lines 84268–84282.

## What the top-down miner already finds

The colleague's observation is correct for the broad conjunction bodies.
Both are already present in this output:

```metta
;; Line 84283: three subjects share a property
(expanded-conjunct 3
  ((Inheritance (var 0) (var 1))
   (Inheritance (var 2) (var 1))
   (Inheritance (var 3) (var 1)))
  10859)

;; Line 84268: one subject has three property slots
(expanded-conjunct 3
  ((Inheritance (var 0) (var 1))
   (Inheritance (var 0) (var 2))
   (Inheritance (var 0) (var 3)))
  593)
```

These original variables need not receive distinct values when matching raw
facts. Their original supports count matches, not distinct people or distinct
property triples.

| Existing body | Original support | Output records structurally covered, including itself |
| --- | ---: | ---: |
| Shared property, line 84283 | 10,859 | 215 = 1 fully variable + 20 with one grounded person + 190 with two + 4 with three |
| Shared subject, line 84268 | 593 | 21 = 1 fully variable + 5 with one grounded property + 9 with two + 6 with three |

The 190 and nine families are narrower than these ancestors: their templates
also specify which positions were variables and which were grounded constants
in a source record. An ordinary generalized conjunction does not express that
distinction.

In [the current search](../native/src/lib.rs), `Miner::mine` counts each state
against the original facts, emits eligible frequent states, and continues
specializing. It stores canonical visited states and parent support, but no
family membership index or complete specialization graph. The
[writer](../native/src/main.rs) emits sorted results; neighboring line numbers
are not a trace of execution order.

Reuse these bodies as candidate representatives where their coverage fits.
Add structural constraints for narrower families and calculate meta-support
over output records. A single recorded discovery parent would not recover
every valid generalization relationship: patterns may belong to overlapping
families, forming a directed acyclic graph rather than a tree.

The 215 and 21 counts explicitly include the ancestor's source record. A
proper-descendant count would be 214 and 20. Candidate generation does not
create an extra supporting record merely by constructing a representative.

## Depth control and stopping

The agreed direction is **lower depth for broader representations, higher depth
for more specific patterns**. Measure depth downward from the selected broad
representatives, with those roots at zero. The working parameter name
`max_abstraction_depth` was used during design; the implemented CLI spelling is
`--max-depth`, defaulting to zero.

| Maximum depth | Allowed detail in the selected hierarchy |
| ---: | --- |
| 0 | Broad qualifying representatives at the roots, with uncovered originals retained. |
| 1 | Descend at most one edge to narrower families or original records. |
| 2 | Descend at most two edges, exposing more specific families or original records. |
| n | Descend at most n edges from the selected roots. |

An illustrative branch within the verified 190-record person-pair family is:

```metta
;; Depth 0: broad person-pair representative
((Inheritance (var 0) (var 1))
 (Inheritance $PersonA (var 1))
 (Inheritance $PersonB (var 1)))

;; Depth 1: narrower family with Abe fixed
((Inheritance (var 0) (var 1))
 (Inheritance Abe (var 1))
 (Inheritance $PersonB (var 1)))

;; Depth 2: an original conjunction, Abe/Alaura
((Inheritance (var 0) (var 1))
 (Inheritance Abe (var 1))
 (Inheritance Alaura (var 1)))
```

The root covers 190 original records. With pairs assigned by their first name
in canonical file order, the Abe family covers 19 records, lines 84304–84322.
The final record is line 84304, whose original-data support is 29. Its one
source-record identity and its 29 raw-data matches are different quantities.
Other people and pairs occupy sibling branches; the displayed branch does not
discard them. Exact bindings and support metadata stay attached to the nodes.

This is one possible selected hierarchy. Depth does not intrinsically equal
the number of grounded positions, and different branches can reach original
records at different depths. The choice of roots and intermediate families
must be explicit. Where the underlying membership graph has multiple parents,
depth is measured along a selected hierarchy or path; a canonical node does
not necessarily have a unique depth across every path.

The maximum is a ceiling on descent. Stop a branch at the requested depth, at
an original record, or where no useful permitted refinement is available.
Retain the representative there and preserve coverage of its members. Minimum
support governs whether a family qualifies; reaching a greater depth cannot
make an infrequent family qualify or justify discarding its original records.
Reject cycles and repeated representations.

Keep representation depth separate from the number of abstraction passes used
to build the hierarchy, clause count K, internal search steps, and compute
limits. Building families of families may move toward broader nodes; increasing
the user's depth moves toward more specific nodes. A stored hierarchy can be
viewed at different depths without being mined again if those nodes have
already been constructed. The implemented stage uses the depth cap to stop
child construction while preserving coverage of every original source record.

## Support for families of families

The construction level of a metapattern is distinct from its position in the
selected hierarchy. A family of families may be a broad depth-zero root.
Two counts are useful wherever representatives have other representatives as
members:

| Count | Meaning and consequence |
| --- | --- |
| Immediate-member support | Number of distinct records in the declared input collection represented by the family. For a family of families these are child representatives, so the count depends on grouping choices. |
| Original-leaf coverage | Number of distinct original conjunction IDs reachable through members. Overlapping families require set union. |

For example, two child families covering ten original records each might
cover only fifteen distinct originals if five overlap. Their parent has two
immediate members and fifteen original leaves, not twenty leaves.

Record both counts. Choose the support unit and threshold policy before
implementing families of families; the displayed depth must not silently choose
the unit. Counts come from declared membership, so changing the view depth alone
does not change a family's support. A previously accepted family may remain
frequent by leaf coverage without supplying new evidence for a broader family.

## Boundaries that preserve useful information

Selecting a low depth must not admit an unhelpfully broad template merely to
produce a compact view. Root representatives still need to satisfy the declared
support, structure, and usefulness requirements.

The proposed initial policy preserves clause count, predicate structure,
argument roles, nested structure, and original variable-sharing relationships;
it abstracts selected grounded constants within declared domains. Broader
changes, including predicate abstraction, should be explicit policy choices.

Frequency is an eligibility condition, not the entire selection rule. The
190-person family partly reflects enumeration of pairs among twenty names.
It is useful structural regularity without automatically being a stronger
empirical discovery than a more specific conjunction.

For compression, evaluate total representation cost under one specified
encoding:

```text
gain = cost(current representation of the covered records)
     - cost(template + bindings + exceptions + support metadata + provenance)
```

Accepting only positive marginal gain is a proposed selection heuristic; it
does not guarantee a globally optimal set of templates. Overlapping coverage
must not earn the same saving repeatedly. A readable family index should also
report how many records remain individually displayed. If storage compression
is claimed, count all files required to recover the originals.

Retain narrower families and their evidence when a broader representative is
selected. A small top-level view can be useful if its details remain accessible.
Deleting those details would require an explicit lossy-summary mode and an
account of what was discarded.

## Proposed representation and processing

Each family needs a stable identity, a template with typed slots, its position
in the selected hierarchy, the support unit and counts, and member identities.
Preserve per-member
substitutions and original supports, plus links to broader or narrower
families. These are design requirements for information retained, not a fixed
serialization schema.

For the proposed family index, member IDs may refer to an immutable source
artifact identified by its hash. Such an index depends on that artifact. A
standalone lossless package must instead contain enough bindings, residuals,
and metadata to reconstruct every original canonical record and support.

The proposed processing sequence is:

1. Parse complete source records, canonicalize clause order and original
   variable names, and assign distinct source IDs.
2. Group compatible structure and grounding masks to propose typed templates;
   reuse matching existing generalized bodies where possible.
3. Compute exact membership sets, meta-support, and residual representation
   cost. Count each source ID once.
4. Select useful families under the declared policy, retain uncovered records,
   and preserve overlapping membership without duplicating evidence counts.
5. Establish broad roots and permitted refinements under the selected hierarchy
   policy. If constructing families of families, use their explicitly declared
   support units and separate construction limits.
6. Starting at those roots, descend no farther than the requested representation
   depth. Retain original records and shallower terminal representatives so that
   a limited-depth view preserves source coverage.
7. Emit deterministic families, provenance, the selected view, parameters, and
   measurements.

Enumerating every possible metapattern can recreate the original explosion.
Restricting candidate generation to compatible structural groups is a proposed
starting point. Any resource limit must mark the result as incomplete rather
than present partial family discovery as exhaustive.

Using families to prune the original search is a later problem. A frequent
abstract parent does not prove that its unseen specializations are irrelevant;
search pruning needs a separate correctness argument.

## Remaining design choices beyond the initial implementation

- Choose an initial output contract: a readable family index referencing the
  original output, or a standalone reversible encoding.
- Define allowed abstraction domains and whether they come from configuration,
  schema information, or observed term roles. Define any predicate abstraction
  separately.
- Choose all qualifying overlapping families, a selected cover, or a hierarchy
  with selected representatives. Specify deterministic tie-breaking and the
  ranking or encoding used to measure gain.
- Choose the parameter's final name and default, roots, refinement edges, and
  treatment of multiple-parent paths. Preserve the agreed direction: zero at
  the selected broad roots, increasing toward specific patterns. Decide whether
  the cap limits only output detail or also hierarchy construction.
- Resolve support units and thresholds for families of families independently
  of representation depth.
- Decide whether a broad representative counts its own source record. The
  examples use inclusive source-record membership, with proper descendants
  available as a separate statistic.
- Keep original support as metadata by default, or explicitly allow templates
  to constrain it. Do not silently interpret it as another meta-support count.

## Acceptance criteria for the broader design

- Recover exactly the 190-person-pair and nine-property-pair memberships from
  the archived corpus under the stated domain constraints.
- Preserve every original support, including the 50 members with support 19
  in the 190 family. Reproduce the 215 and 21 inclusive broad coverages.
- Mark the nine-member family frequent at threshold nine and infrequent at
  ten. Selection must also satisfy the declared usefulness criterion; retain
  the members or their representation by another accepted family.
- Keep original variables distinct from metavariables. Preserve sharing,
  repeated terms, nesting, and clause multiplicity through canonicalization.
- Count canonical member IDs once across duplicate input lines, different
  alignments, permutations, and overlapping paths. Detect conflicting supports.
- Preserve evidenced binding combinations; exact decoding must not invent
  the absent man/woman member or lose a source record or its support.
- At depth zero expose the selected broad representatives. Increasing depth
  permits descent to narrower families and eventually original conjunctions;
  never interpret it as permission for more upward abstraction passes.
- Respect every configured depth cap, stop at terminal nodes, and retain
  coverage of all source IDs at every view depth. Keep a family's membership
  counts unchanged when only the view depth changes. Test the chosen support
  semantics using overlapping child families.
- Produce deterministic output and disclose incomplete runs. Report source
  count, selected family count, uncovered count, unique coverage, runtime,
  peak memory, and total encoded size if claiming compression.

The archived examples are regression evidence. Evaluate the feature on output
from the current filter as well; do not assume the historical 84,503-record
count will recur.

## Archived evidence identity

The referenced run is local and Git-ignored. Its `parameters.json` records
revision `53f26fa4702f3caa6a71182be104f5daf11c7a33`, 59 facts, size three,
and minimum support four. The input has twenty grounded person symbols and
five grounded property symbols. All 199 original supports in the two exact
families were independently recomputed from those facts and agree with the
stored records.

```text
Input SHA256
dc47fafc9827272839df4d846dee6ec0900f0d1b3b2f20b128201a478bb4d634

Conjunction output SHA256
35bd12cda399f6cdac78e256369c97ff2a0ab45afb27193d8fa146d370117c60
```

The exact source lines and counts above refer to these artifacts. A future
portable regression fixture should preserve the required examples and their
membership evidence without relying on an untracked local archive.
