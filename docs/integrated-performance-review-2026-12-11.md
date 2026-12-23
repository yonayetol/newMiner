# Integrated performance review — 2026-12-11

The completed implementation from the other editor is already in the shared
`newminer`, `MM2-Helper`, and `MORK` checkout. The helper files installed in MORK
match MM2-Helper, and the default release executable matches the tested snapshot.
No Git merge or reapplication of the older query-ordering patch is needed.

## What combines, and what overlaps

- Keep prefix-indexed factor construction, direct encoded matching, packed
  bindings, early aggregation, and the completed stored-variable fallback fix.
- Keep the new routing rule: datasets of at least 128 facts use grouped counting
  for all connected multi-clause components, including zero/one-private-variable
  cases that previously used expensive streaming joins.
- Keep the completed exact-support planner and its cached single-clause counts.
  It is an alternative to the older whole-clause-last planner. Stacking both
  planning pipelines would duplicate work and could create multiple execution
  orders for the same canonical cache key.

The previous fallback regression is fixed: all seven stored-variable cases pass
against normal streaming unification, including the case that previously returned
zero instead of one. The binding-lifetime and missing-import build issues are
also fixed in the shared implementation.

## Independent validation

I froze the completed source and executable, then ran the 225 independent
counting comparisons, exact-integer ordering checks, seven fallback cases, and
all six miner suites: compatibility, canonicalization, support, predicates,
generation, and depth budgets. All passed.

I also built an isolated alternative combining our older whole-clause-last
ordering with the completed helper and broader grouped routing. It passed 37
support checks. Both alternatives were then tested on the same raw gene dataset:
10,000 facts, K=3, minimum support=100, depth=5, grounded predicates, with a
one-hour limit per stage. Every run completed.

## Fresh comparison

Three runs per variant, alternating the variant order between repetitions:

| Variant | Runs (seconds) | Median |
| --- | --- | ---: |
| Completed exact-support planner + completed helper | 33.614, 38.516, 38.938 | **38.516 s** |
| Older whole-clause-last planner + new routing/helper | 36.946, 33.549, 39.989 | **36.946 s** |

The medians differ by 1.570 seconds (about 4.1%), while the observed ranges
overlap substantially. Another benchmark from the other editor was active on
the shared machine. These measurements do not establish a reliable advantage
for replacing the completed planner. Retain the completed implementation;
keep the alternate planner isolated for further experiments.

All six runs produced **the same 140 patterns and exact supports**, and evaluated
**6,173 states**. Each was compared against the completed previous 7m58s run,
not only against the other fresh variant.

## Comparison with the earlier long runs

| Version | Completed time |
| --- | ---: |
| Earlier simpler indexed prototype | 524.635 s (8m44.6s), one run |
| Earlier helper snapshot with build fixes | 478.275 s (7m58.3s), one run |
| Completed implementation, fresh measurements | 38.516 s median of three |

The new median is about **12.4× faster than the previous 7m58s observation**.
The older and fresh runs were collected in different sessions and host-load
conditions, so this is a historical comparison rather than a paired estimate.
All compared outputs and supports match exactly.

MORK's recorded traversal transitions fell from **1,710,178,253** in the earlier
long run to **32,571,251** with the completed planner (and 31,942,677 with the
alternate planner), while evaluated states stayed unchanged. Native grouped
counting work is not represented by those interpreter-transition counters;
they are evidence of reduced interpreted matching, not total operation counts.
The broader grouped-routing policy is a substantive addition to the earlier
counter implementation, and avoids leaving these joins on the streaming path.

## Artifacts and state

`out/integration-review-20261211-131330/` holds frozen implementations and binary,
source hashes, complete outputs, metrics, comparisons, summary, and validation
record. The `light-order/` experiment is isolated. Shared optimization source was
left as completed by the other editor, and its hashes were checked again after
the review. The old MORK stash remains untouched.

The primary source and build instructions remain in
[support-ordering-2026-12-11.md](support-ordering-2026-12-11.md).
