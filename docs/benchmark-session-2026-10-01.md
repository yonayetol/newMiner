# Existing miner vs. NewMiner benchmark

This table records the **legacy generic pipeline**, not the new fixed-K miner.
The [fixed-K optimization comparison](fixed-size-top-down-optimization-2026-10-04.md)
records the current implementation: identical 11,029 outputs in the controlled
600-fact comparison (6.12 → 1.82 seconds), and a completed filtered Soda 10K run
(K=2, support=100): 236,492 conjunctions in 51.17 seconds. Its broader pattern
language means these counts are not directly interchangeable with this table.
The later [conjunction filters](fixed-size-top-down-filtering-2026-10-04.md)
remove abstract and embedded-clause outputs. A full 10K K=2 rerun produced the
same 236,492 lines byte-for-byte in 44.36 seconds; the timing difference is
not a controlled speedup estimate.
The current fixed-K miner's [other-dataset results](fixed-size-top-down-other-datasets-2026-10-04.md)
include completed Galaxy and Edges 10K K=2 runs. FREQ has byte-identical raw
facts to Edges 10K; Edges 100K remains incomplete at the tested limit.

NewMiner: generic pipeline, measured 2026-10-03, error-level logging, 2 GiB
memory cap, no swap, 600-second limit per case. All nine cases completed.
Existing values come from the [recorded server benchmark](../../Pattern-miner-mm2/docs/benchmark-session-2026-10-01.md):
server medians versus local single runs on different machines/builds, **not
controlled speedup measurements**.

Relations: `regulates` for edges/FREQ, `FEEDS_INTO` for Galaxy, `Inheritance`
for Soda. Δ = NewMiner count − recorded existing count. RSS is in KiB.
Raw count differences alone do not establish missing patterns.

| Dataset | Support | Size | Existing s | NewMiner s | Existing RSS | NewMiner RSS | Existing count | NewMiner count | Δ |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Edges 10K | 100 | 2 | 62.98 | 11.33 | 272,248 | 15,420 | 6 | 20 | +14 |
| Edges 10K | 100 | 3 | 65.89 | 145.26 | 273,356 | 18,128 | 20 | 114 | +94 |
| FREQ-10K | 100 | 2 | 63.70 | 12.23 | 270,612 | 16,584 | 6 | 20 | +14 |
| Galaxy | 10 | 2 | 177.02 | 8.02 | 1,901,568 | 19,332 | 10 | 9 | -1 |
| Edges 100K | 100 | 2 | 826.92 | 186.58 | 3,336,444 | 106,092 | 77 | 163 | +86 |
| Soda 10K | 100 | 2 | 41.87 | 47.26 | 36,864 | 32,140 | 16 | 59 | +43 |
| Galaxy | 5 | 3 | 298.76 | 128.92 | 1,901,568 | 48,560 | 386 | 255 | -131 |
| Edges 10K | 50 | 2 | — | 9.82 | — | 15,072 | — | 20 | — |
| Edges 10K | 200 | 2 | — | 10.03 | — | 15,800 | — | 20 | — |

## Conjunction correctness

Actual local output sets, ignoring variable names and clause order.
The local existing build differs from the historical server build above.
Earlier size-2 reference captures are reused; size-3 references are fresh checks,
not replacement timing baselines.

| Dataset / support / size | Existing distinct | NewMiner distinct | Missing | Extra | Support mismatches |
| --- | ---: | ---: | ---: | ---: | ---: |
| Edges 10K / 100 / 2 | 10 | 20 | 0 | 10 | 0 |
| Edges 10K / 100 / 3 | 10 | 114 | 0 | 104 | 0 |
| FREQ-10K / 100 / 2 | 10 | 20 | 0 | 10 | 0 |
| Galaxy / 10 / 2 | 9 | 9 | 0 | 0 | 0 |
| Soda 10K / 100 / 2 | 59 | 59 | 0 | 0 | 0 |

The local existing miner emits 12 raw edge size-2 rows but 10 distinct patterns,
20 raw edge size-3 rows but 10 distinct patterns, and 10 raw Galaxy size-2 rows
but 9 distinct patterns. FREQ reuses the edge reference because the extracted
FACT inputs are identical. The Galaxy size-3 and Edges 100K normal-miner
references timed out after 300 seconds each, so those two set comparisons remain
unverified. Galaxy's 386-versus-255 historical count difference remains
unresolved, not proof of either missing patterns or duplicates.

Independent join-oracle tests passed for 15 size-1, 107 size-2, and 902 size-3
outputs, checking every emitted support. Four smoke tests and 15 expression
unit tests passed.

## Memory fix and outputs

The earlier size-3 OOM was caused by leaked diagnostic variable-label strings
in MORK's trace formatter, triggered by the runner's `pure=trace` setting.
The formatter now releases those strings; evaluation errors remain detectable
at error level. A 200,000-render regression measured 0 KiB RSS growth.
The earlier trace-enabled measurements are superseded, not comparable timings.

[Mined conjunctions and comparison JSON](../mined-conjunctions/logging-fixed-2026-10-03/) ·
[Measurements, CPU times and hashes](../mined-conjunctions/logging-fixed-2026-10-03/measurements.json)

Run from `newminer` in a systemd user session, after installing the updated
MM2 helper and rebuilding MORK. Output directories must be new.

```sh
python3 scripts/test-generic-growth.py
python3 scripts/benchmark-generic-matrix.py --out out/recheck \
  --archive mined-conjunctions/recheck --timeout 600 --memory-mib 2048
```
