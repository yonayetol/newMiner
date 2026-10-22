# Patterns of patterns proposal

Status: design proposal, 2026-10-22. Implementation is deferred until requested.
The implementation baseline is commit `cde6a16`.

Represent recurring structure across mined conjunctions with templates whose
support counts the conjunctions they represent. Retain access to the members,
their substitutions, and their original supports. A configurable maximum
abstraction depth should let the user choose how many rounds of representation
are allowed.

The motivation is the archived Ugly Soda run: 59 facts produced 84,503
conjunctions of size three. Many records differ only in particular people or
properties. Grouping these records could make the result substantially easier
to inspect. The number of useful representatives and the storage savings must
be measured; high coverage alone does not establish a strong association in the
underlying data.

## Scope and decisions

The requested direction is to treat existing conjunction records as the data
for another level of pattern discovery, apply a minimum support at that level,
and control repeated abstraction with a depth parameter. Reuse relevant
abstractions already found by the top-down miner wherever possible.

The proposed first version is a separate post-processing stage over a completed
output file. Keep the source records available and produce a browsable family
index. This permits evaluating representation quality before changing search.
It does not reduce the work already spent enumerating the original patterns.

Typed abstraction domains, selection scores, higher-level support units, and
the serialized format below remain design choices. This feature does not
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
| First-level meta-support | The number of distinct canonical source conjunction records matched by a template. |
| Original clause count | The `3` inside `expanded-conjunct`; the template still describes a three-clause conjunction. |
| Abstraction depth | The number of representation rounds above the original conjunction output. |

A member contributes once to meta-support even if several substitutions,
clause permutations, or discovery paths match it. Duplicate input lines must
not inflate the count. The proposed identity is the canonical conjunction
within a particular source run, with original support retained as metadata;
conflicting support values for the same identity require an input error.

For a template `T` over source records `P`, define:

```text
members(T) = { id(p) | p in P and T matches p }
meta_support(T) = size(members(T))
frequent(T) = meta_support(T) >= min_meta_support
```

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
It predates the current all-witness filter correction, so these counts describe
that archive rather than a new run of the current baseline.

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

Proposed parameter: `max_abstraction_depth`, with existing conjunction output
at depth zero. This indexing convention and a default of one are proposals
for the first implementation.

| Maximum depth | Allowed result |
| ---: | --- |
| 0 | Original conjunction records, without meta-abstraction. |
| 1 | Families of original conjunction records, such as the 190 and nine examples. |
| 2 | Families of the first-level representatives, retaining links to their members. |
| n | At most n representation rounds. |

The maximum is a ceiling. Stop earlier if no admissible candidate meets the
support threshold and selection criterion, or if a pass makes no change.
Reject cycles and repeated representations. More depth permits broader
organization; it does not guarantee stronger evidence or a better summary.

Keep this parameter distinct from clause count K, specialization steps inside
the current miner, compute limits, and the level displayed to a reader. A
stored hierarchy can be viewed at several levels without being mined again.

Above depth one, two support counts become useful:

| Count | Meaning and consequence |
| --- | --- |
| Immediate-member support | Number of distinct preceding-level records represented. This follows the idea of treating representations as the next data, but changes when grouping choices change. |
| Original-leaf coverage | Number of distinct original conjunction IDs reachable through members. It preserves a common coverage unit across depths; overlapping families require set union. |

For example, two child families covering ten original records each might
cover only fifteen distinct originals if five overlap. Their parent has two
immediate members and fifteen original leaves, not twenty leaves.

Record both counts. The unit used by a threshold above depth one, and whether
thresholds are configured per level, must be settled before implementing
recursive abstraction. A previously accepted family may remain frequent by
leaf coverage without supplying new evidence for a higher abstraction.

## Boundaries that preserve useful information

Depth alone cannot prevent an unhelpfully broad template, even at depth one.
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

Each family needs a stable identity, a template with typed slots, its depth,
the support unit and counts, and member identities. Preserve per-member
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
5. Repeat only within the depth limit and the explicitly chosen higher-level
   support semantics. Stop when no accepted change remains.
6. Emit deterministic families, provenance, parameters, and measurements.

Enumerating every possible metapattern can recreate the original explosion.
Restricting candidate generation to compatible structural groups is a proposed
starting point. Any resource limit must mark the result as incomplete rather
than present partial family discovery as exhaustive.

Using families to prune the original search is a later problem. A frequent
abstract parent does not prove that its unseen specializations are irrelevant;
search pruning needs a separate correctness argument.

## Decisions before implementation

- Choose an initial output contract: a readable family index referencing the
  original output, or a standalone reversible encoding.
- Define allowed abstraction domains and whether they come from configuration,
  schema information, or observed term roles. Define any predicate abstraction
  separately.
- Choose all qualifying overlapping families, a selected cover, or a hierarchy
  with selected representatives. Specify deterministic tie-breaking and the
  ranking or encoding used to measure gain.
- Confirm the proposed depth-zero convention and default maximum depth one.
  Resolve support units and thresholds before enabling further rounds.
- Decide whether a broad representative counts its own source record. The
  examples use inclusive source-record membership, with proper descendants
  available as a separate statistic.
- Keep original support as metadata by default, or explicitly allow templates
  to constrain it. Do not silently interpret it as another meta-support count.

## Acceptance criteria for the later implementation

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
- Respect depth zero and every configured maximum; terminate on unchanged
  passes. Test the chosen support semantics using overlapping child families.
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
