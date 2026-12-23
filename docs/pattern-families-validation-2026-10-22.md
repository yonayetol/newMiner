# Pattern families validation, 2026-10-22

These measurements concern the historical Python grouping prototype. They do
not validate the requested [MM2 specialization depth ceiling](specialization-depth.md),
which is implemented separately in the current fixed-K MM2/MORK miner.
The prototype and its tests have been removed; this document preserves results
from completed runs and supplies no current commands for that prototype.

The representation stage was checked on fresh Ugly-59 miner output,
archived Galaxy output, and portable structural fixtures. All measured runs
below used `--min-meta-support 3`, the default fixed-head policy, and a 120-second
representation timeout. Each CLI process ran under a 2 GiB virtual-memory cap.

## Plain default results

The default wrote only `view.metta`, containing plain `expanded-conjunct` rows.
It skipped family hashes, JSON copies, full hierarchy retention, input fingerprinting,
and the second generalization pass used to validate the optional index.

| Input | Depth | Output rows | Elapsed seconds | Peak RSS MiB | Output bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ugly-59 | 0 | **348** | 11.78 | 169 | 36,910 |
| Ugly-59 | 1 | **4,253** | 12.53 | 170 | 439,151 |
| Ugly-59 | 2 | **20,507** | 14.07 | 173 | 2,103,804 |
| Galaxy | 0 | **55** | 11.20 | 190 | 5,312 |

For every row above, the complete output was compared against the previous
indexed view after removing its wrappers. All conjunction bodies and support
counts match exactly, allowing for output order. Each command wrote exactly
one file; no metadata bundle was constructed or saved.

Generated results are under `out/pattern-families-20261022/plain/`, with a
`verification.json` recording commands, timings, sizes, and comparison results.

## Historical indexed full-corpus results

These earlier measurements include family IDs, retained hierarchy, bundle
serialization, and a second generalization pass for validation. The index later
became opt-in; these timings describe the earlier version.

| Input | Source records | Depth | Visible families | Visible originals | Total visible entries | Family nodes built | Elapsed seconds | Peak RSS MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly-59 | 84,503 | 0 | 308 | 40 | **348** | 308 | 28.34 | 521 |
| Ugly-59 | 84,503 | 1 | 2,605 | 1,648 | **4,253** | 2,913 | 29.64 | 541 |
| Ugly-59 | 84,503 | 2 | 5,211 | 15,296 | **20,507** | 8,124 | 33.52 | 577 |
| Galaxy | 103,493 | 0 | 36 | 19 | **55** | 36 | 22.52 | 477 |

Visible entries are the selected frontier: families plus individually retained
original records. Ancestors remain in the bundle as evidence. Every source
record is covered exactly once in the frontier. The maximum constructed depth
was exactly the requested depth in each run; no deeper nodes were constructed.

These counts measure the selected structural grouping policy. They do not
establish statistical strength in the raw data or enumerate every possible
metapattern. Broader families crossing original variable/constant masks are
outside this version's policy.

The historical depth-zero Ugly-59 text view, including the earlier ID wrappers,
is 60,745 bytes, while its reversible bundle is 28,321,313 bytes. These text
sizes do not apply to the current plain `expanded-conjunct` format.
The bundle retains all original clauses and supports;
the reduction in visible entries is not a claim of total storage compression.

Generated local artifacts are under
`out/pattern-families-20261022/final/`, including a `bundle.json`, `view.metta`,
and `summary.json` for each table row. `cli-verification.json` records commands,
input fingerprints, counts, elapsed time, peak memory, and output byte sizes.
These generated artifacts are ignored by Git.

## Input provenance

The native miner was rerun on the 59-fact archived input using K=3 and minimum
original support 4, before its CLI required a depth argument. The input was
`out/ugly59-k3-support4-20261009/input.metta`; the result was saved as
`out/pattern-families-20261022/ugly59-current-conjunctions.metta`. That run used
limits of 2,000,000 states, 300,000 rows, and 120 seconds.

It completed with 84,503 output records in 21.30 seconds. Its output was
byte-identical to the archived `newminer-conjunctions.metta`:

```text
35bd12cda399f6cdac78e256369c97ff2a0ab45afb27193d8fa146d370117c60
```

Galaxy input was the tracked gzip file
`mined-conjunctions/fixed-k-other-2026-10-04/galaxy/newminer-fixed-k-v1-galaxy-raw-FEEDS_INTO-support-10-size-2.metta.gz`.
Its decompressed SHA256 is:

```text
7cf8092191f4945eaafc9b48d2fe27ba038c13959d5e12288c7c54293202b84d
```

## Semantic and failure checks

The prototype passed all 23 tests before its test harness was removed. An
independent matcher checked complete family membership over each fixture corpus, including
the equality and canonical-order constraints omitted by simplified display
templates. Coverage included:

- The 190 unordered person pairs: 1, 20, and 190 visible entries at depths
  0, 1, and 2, respectively, at minimum meta-support 3.
- The nine observed property pairs: a family at minimum meta-support 9,
  individually retained records at 10.
- Nested and mixed-arity expressions, variable heads, optional constant-head
  abstraction, repeated constants, alpha-renaming, quoted atoms, and large
  original supports.
- Exact reconstruction, duplicate handling, rejection of conflicting supports,
  and semantic rejection of forged family membership even with a valid digest.
- Time/node limits, existing output paths, and truncated or corrupted gzip
  input: failures report `INCOMPLETE` without publishing partial results.
- Default CLI output contains only `view.metta`, without IDs or wrappers.
- Plain and indexed rendering agree across 14 fixture/depth/option cases.
  These checks also forbid index-building, family-hashing, JSON-copying, and
  bundle-validation functions from running on the default path.

Each historical indexed rendering also validated every family against the
complete source corpus using indexed canonical bindings. The default view
did not repeat that validation pass. Python compilation and
`git diff --check` passed at validation time.

The final depth-two Ugly-59 bundle was restored through the CLI. The existing
independent `scripts/compare-conjunctions.py` checker compared it with fresh
native output modulo clause order and variable renaming: **84,503 records,
zero missing, zero extra, and zero support mismatches**. The saved comparison is
`out/pattern-families-20261022/final/restore-comparison.json`.

The prototype consumed completed conjunction output. It limited family
refinement work; it did not reduce the original miner's enumeration cost.
See [the historical overview](pattern-families.md) for the abandoned approach.
