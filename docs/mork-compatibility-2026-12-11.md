# Updated MORK compatibility — 2026-12-11

The fixed-depth MM2 miner passes its correctness suites on MORK `b56284a`
with PathMap `0c8d10d` and the compatibility changes below. Mining rules and
search semantics were not changed. The build uses default features; leapfrog
was not enabled.

The tested executable is:

```text
/tmp/newminer-mork-compat-idw86v_6/MORK/target/release/mork
```

This is an isolated copy of the updated MORK source. The main MORK checkout
remains clean, and its previously stashed changes remain stashed. The launcher's
default executable still points to the main checkout, so select the tested
build explicitly with `MORK_BIN`.

## Required compatibility changes

The shared installer is
`../Pattern-miner-mm2/scripts/setup-mork-mm2-deps.sh`. It now copies and declares
both helper modules on a clean checkout, adapts the existing sink subtree
forks when the sibling PathMap API returns `Option`, and wires the standalone
result adapter into newer MORK. Installing twice was checked for duplicate
modules, sink variants, and adapter calls.

The counting helpers in `../MM2-Helper` import `ZipperPath`, which supplies
`path` and `move_to_path` in the new PathMap API.

The first runtime check caught incorrect variable sharing during
canonicalization. Upstream MORK now preserves the enclosing variable namespace
when inserting a `pure` result. A direct `indices_to_vars` call instead creates
a fresh standalone expression whose references start at zero. The helper's
`pure_result_base` adapter selects zero for that direct call and preserves
upstream behavior for every other call. This keeps duplicate clauses, cycles,
and shared variables intact without reverting the quoted-variable fix.

This adapter covers the direct conversion calls used by the current miner.
It is not a general solution for fresh-variable conversions nested inside other
pure calls, nor a certification of all legacy helpers or Pattern-miner-mm2.

The launcher accepts both the old execution summary and the new optional
`, max unify N` field. When present, it records `max_unify_iterations`; it
continues to reject missing or ambiguous execution summaries.

To prepare another updated MORK checkout with a sibling PathMap, use the shared
installer, then build that checkout:

```bash
# Run from the mm2 workspace, substituting the chosen checkout path.
bash Pattern-miner-mm2/scripts/setup-mork-mm2-deps.sh \
  /path/to/MORK MM2-Helper mm2-stdlib
cd /path/to/MORK
cargo +nightly build --release -p mork
```

## Correctness evidence

All five existing suites passed on the updated executable:

- Canonicalization: 18 exact cases, including permutations and alpha-renaming.
- Support: 20 exact counts, including zero, disconnected products, and large
  factorized counts above signed 32-bit range.
- Predicate modes: output patterns, supports, depth limits, metrics, and failure
  cleanup.
- Generation: grounded and variable predicates, nested shapes, and sizes 1–3.
- Growth budget: independent lower-bound and cleanup checks.

The new `scripts/test-mork-compatibility.sh` separately checks direct fresh
conversion results with surrounding binders, quoted variable identity,
multiple quoted arguments, and buffered versus immediate sink ordering.
It compares serialized variable identities rather than accepting mere
unifiability. All eight expected output facts matched.

Run these checks from `newminer`:

```bash
export MORK_BIN=/tmp/newminer-mork-compat-idw86v_6/MORK/target/release/mork
bash scripts/test-mork-compatibility.sh
for suite in canonical support predicates generation budget; do
  bash "scripts/test-fixed-depth-${suite}.sh" || break
done
```

## Complete-run comparison

Both executables used the same 59-fact Ugly Soda dataset, size 3, and minimum
support 4. The old executable was preserved before rebuilding; its exact build
source is not independently attested, so it is identified by its binary hash
in the provenance artifact.

| Predicate mode | Depth | Conjunctions in both | Old wall seconds | Updated wall seconds | Old peak RSS KiB | Updated peak RSS KiB |
|---|---:|---:|---:|---:|---:|---:|
| Grounded | 6 | 27 | 3.870 | 1.630 | 11,868 | 13,756 |
| Grounded | 7 | 226 | 24.250 | 11.796 | 39,544 | 43,864 |
| Variable | 6 | 195 | 23.615 | 9.691 | 23,092 | 26,948 |

For every row, `scripts/compare-conjunctions.py` found zero missing patterns,
zero extra patterns, and zero support mismatches, comparing modulo variable
renaming and clause order. These are single-run observations, not repeated
performance benchmarks. Timings include conversion and search. The runtime,
PathMap, and resolved dependencies changed together; the measurements do not
isolate individual upstream optimizations. Peak memory increased in all three
runs.

Local artifacts are under `out/performance-20261211/`: the `before-*` and
`updated-*` conjunction files and metrics, `compatibility-comparison.json`, and
`compatibility-provenance.json` containing binary hashes, repository revisions,
working-tree status, and the updated Cargo lockfile hash. That directory is
Git-ignored; the table above preserves the measured results in this report.

These runs establish a compatibility baseline for further profiling. They do
not establish a speedup on larger datasets or justify changing the miner's
counting heuristic yet.
