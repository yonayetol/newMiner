# Pattern families: historical prototype

Status: abandoned Python grouping prototype; its implementation and tests have
been removed. The requested feature is the
[specialization depth ceiling](specialization-depth.md), implemented directly
in MM2/MORK. Use that guide for current commands and behavior.

The prototype read completed conjunction output and grouped it into a hierarchy.
Lower presentation depths displayed broader families; higher depths displayed
narrower groups and individual source records. It still required the original
miner to enumerate all source conjunctions before grouping could begin.

## Historical grouping policy

Groups preserved clause count, expression arities and nesting, original variable
sharing, and equality relationships between grounded constants. Constant heads
normally stayed fixed; other grounded atoms could become new slots. An optional
mode also abstracted constant heads. Canonical clause ordering and variable
renaming made grouping deterministic.

Refinement partitioned members by an observed value in a varying slot. Each
family's support counted distinct original conjunction records, not assignments
of input facts. Below-threshold groups stayed as individual original records.
The grouping policy did not combine every possible generalization or infer
unobserved combinations.

For example, 190 source records representing unordered pairs of named people
formed a broad family at presentation depth zero. At deeper levels, the view
fixed one name, then exposed original source records. These were presentation
levels over an already mined corpus, not specialization steps during mining.

## Historical output and validation

The plain view used `expanded-conjunct` rows with two different support units:
family representatives carried counts of source records, while retained
originals carried their original data support. New slots used `$meta` names
distinct from original `(var N)` nodes. These conventions are not part of the
current depth-limited miner.

An optional JSON index retained exact family membership and every original
conjunction with its support, allowing reconstruction. The smaller text view
alone did not preserve all source information or guarantee lower total storage.

Before removal, validation checked membership, unique coverage, reconstruction,
canonicalization, depth limits, and failure behavior on generic structural
fixtures and full Ugly-59 and Galaxy outputs. The
[2026-10-22 validation report](pattern-families-validation-2026-10-22.md) preserves
the historical results. The prototype is no longer available to run.

The current MM2 feature limits specialization directly from raw facts. Its
support always counts assignments of original facts, and its depth ceiling
prevents construction of deeper search states.
