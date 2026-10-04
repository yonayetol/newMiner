# Fixed-K implementation — 2026-10-04

Branch: `feature/fixed-size-top-down`. This is the first working implementation,
not a claim that all full-dataset performance gates have passed.

## Delivered

- Standalone, dependency-free Rust engine in `native/`; raw facts in an isolated
  index, no FACT wrappers or legacy single-pattern discovery.
- K abstract slots from the start; global constant binding, structural expansion
  and variable identification. Nested positions and variable heads are supported.
- Exact tuple-support counting with grouped joins and variable elimination.
- Structural indexes, canonical-state deduplication, domain checks, query cache,
  and product upper bounds before constant children are queued.
- Explicit incomplete status on time/state/row limits; benchmark runner enforces
  a 2 GiB hard memory cap and disables swap for the miner process.

## Validation

10 native semantic tests pass. The independent Python oracle checks complete
output sets and every support across 27 configurations (sizes 1–3, multiple
thresholds, Soda, mixed heads/arities, nested DNA/gene terms, and rare-clause joins).
It also verifies that a state-limited run publishes no completed output.
`cargo clippy --all-targets -- -D warnings` passes.

## Measurements

Local single runs; wall time includes the systemd/time launcher. Engine time is
reported separately. These are not controlled speedup comparisons with the old
miner, which searches a narrower language. RSS is KiB.

| Dataset | Facts | K | Support | Status | Wall s | Engine s | Peak RSS | Outputs |
| --- | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| Raw Soda fixture | 4 | 2 | 2 | complete | 0.12 | 0.0074 | 7,504 | 83 |
| Raw Soda fixture | 4 | 3 | 2 | complete | 0.32 | 0.2512 | 7,640 | 856 |
| Raw nested fixture | 3 | 2 | 1 | complete | 0.12 | 0.0946 | 7,436 | 680 |
| Soda 10K, before early bounds | 10,000 | 2 | 100 | state limit | 5.02 | — | 109,704 | — |
| Soda 10K, with early bounds | 10,000 | 2 | 100 | 120 s timeout | 120.23 | — | 75,168 | — |

The early-bound full run visited 60,372 states before its timeout; it rejected
30,884,420 constant choices using safe product bounds. This is not a complete
conjunction count. No partial full-Soda conjunction file is published.

Variable heads can connect clauses through a shared predicate position. Patterns
with a constant person and a variable predicate are therefore legal in this
design, unlike many old outputs. The small-fixture counts are oracle-verified;
the old Soda result of 59 is not an expected count for the new search language.

## Remaining work

Full Soda has not completed within the tested limits. Next optimization targets
are reuse of grouped valuation/projection results across related states, exact
batched child counts, and frontier/cache profiling. The broader dataset/parameter
matrix remains pending. Do not silently restrict variable heads, prune disconnected
ancestors, or reinstate individual-clause frequency filtering to reduce counts.

[Saved conjunctions, run logs and measurements](../mined-conjunctions/fixed-k-v1-2026-10-04/)
include source/binary hashes and explicit incomplete statuses.

## Reproduce

From `newminer`, in a systemd user session:

```sh
cargo build --release --offline --manifest-path native/Cargo.toml
cargo test --release --offline --manifest-path native/Cargo.toml
python3 scripts/test-fixed-topdown.py
python3 scripts/benchmark-fixed-topdown.py tests/fixed-soda.metta \
  --size 3 --support 2 --out out/fixed-soda-new-run
```

Use a new output directory for each run. `--predicate` is an optional explicit
dataset filter; no filter is used in the measurements above.
