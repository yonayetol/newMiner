# Fixed-K optimization benchmark — 2026-10-04

Only NewMiner changed. MORK and MM2-Helper were not modified.
The algorithm remains whole-conjunction top-down specialization with variable
heads, recursive expression expansion and exact ordered fact-tuple support.

## Completed measurements

Local single runs, release builds; 120-second timeout, 2 GiB memory cap with no
swap, 1,000,000-state and 200,000-intermediate-row limits. RSS is in KiB.

| Dataset | K | Support | Build | Wall s | Peak RSS | Conjunctions | Count difference |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| Soda, 100 subjects / 600 facts | 2 | 20 | Before (`79f2d70`) | 6.12 | 48,180 | 11,029 | — |
| Soda, same 600 facts | 2 | 20 | Optimized | 1.82 | 58,252 | 11,029 | 0 |
| Soda, 10,000 `Inheritance` facts | 2 | 100 | Optimized | 51.17 | 509,332 | 236,492 | Not checked against full baseline |

The sequential 600-fact A/B runs produced **byte-identical output**, including
every support count: **3.36× wall-time speedup**, with about 21% higher peak RSS.
This is one controlled pair, not a repeated-run median or a comparison against
the historical normal miner. Tests overlapped part of the full 10K run; its time
is a completion measurement, not an isolated performance comparison.

The source Soda file also contains `(newminer-sink-pair-support 11386252)`.
The full result above explicitly filters input to `Inheritance`, leaving the
dataset unchanged. This input filter does not prevent variable-head patterns.
An exploratory unfiltered run (10,001 facts) completed in 63.88 seconds with
236,492 outputs; it is not the clean-input measurement above.

The earlier full unfiltered baseline did not finish within 120 seconds. Raising
the optimized state limit was necessary for completion; no full-dataset speedup
ratio or full-baseline set equivalence is claimed. The new language allows
structural and variable-head conjunctions absent from the legacy pipeline, so
236,492 versus the historical legacy counts is not a missing-pattern test.

## What changed

- Share immutable cached relations instead of deep-copying their rows.
- Cache valuation histograms, arities and grouped projections.
- Intersect valuation domains lazily, smallest first.
- Skip entire constant domains when a sound upper bound is below support, or
  binding would ground a clause. Still explore expression expansions.

No frequent-single-pattern mining stage was introduced. Cache row budgets are
not byte limits; the benchmark's process memory cap remains important.

## Correctness checks

- 13 native tests pass, including cached versus cache-disabled complete results.
- 33 independent exhaustive oracle configurations pass: complete pattern sets
  and exact supports, covering K=1–3, nested structures, variable heads and rare
  clauses. Incomplete searches do not publish output.
- Rust formatting, Clippy with warnings denied, and Python compilation pass.
- Full 10K enumeration completed; it has not been independently exhaustively
  enumerated by the oracle. Other large datasets and K=3 remain to benchmark.

## Saved conjunctions and provenance

[Artifacts](../mined-conjunctions/fixed-k-optimized-2026-10-04/) contain the
600-fact input, both A/B outputs, full filtered Soda output, logs and JSON
measurements with dataset, binary and source hashes. Outputs are losslessly
compressed as `.metta.gz`; `result.json` names the original uncompressed file.
Inspect using `gzip -cd PATH.metta.gz | less`.

Baseline binary SHA-256:
`e2da64294a55128bc2833fd9e38877bb73337b63a2cfab88bed50f7c392366f8`.
Optimized binary SHA-256:
`16a54bac24772b296706ff66f5a6c87873076c1e110299697d940ed356939d85`.

Reproduce from `newminer` (use a fresh output directory):

```sh
cargo build --release --offline --manifest-path native/Cargo.toml
python3 scripts/benchmark-fixed-topdown.py data/ugly-sodaDrinker-10k.metta \
  --predicate Inheritance --size 2 --support 100 --timeout 120 \
  --max-states 1000000 --out out/soda-optimized-recheck
```
