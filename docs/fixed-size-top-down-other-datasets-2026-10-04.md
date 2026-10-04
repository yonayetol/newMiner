# Fixed-K benchmark on other datasets — 2026-10-04

The native miner searches whole conjunctions over raw facts. Measurements here
used K=2, a 2 GiB process cap, a 1,000,000-state limit and 240 seconds per
case. The relation filter selects source facts only; predicate heads inside
patterns remain variables where the search chooses them.

FREQ and Galaxy source files contain `(FACT ...)` records and other MeTTa
expressions. The [preparation script](../scripts/prepare-fixed-raw-facts.py)
extracted the ground FACT bodies into raw-data copies. FREQ's 10,000 extracted
facts have exactly the same SHA-256 as Edges 10K's raw file:
`1ae9f1ae4df8f056228683f5e9d5c0b3e2ade0c9edbaa409755b3c4b870394b6`.

| Dataset / selected relation | Support | Selected facts | Status | Wall s | Peak RSS KiB | Fixed-K conjunctions | Historical normal-miner count |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| Edges 10K / `regulates` | 100 | 812 | Timeout | 241.26 | 295,068 | — | 6 |
| FREQ-10K / `regulates` | 100 | 812 | Timeout | 241.06 | 295,148 | — | 6 |
| Galaxy / `FEEDS_INTO` | 10 | 2,176 unique | Complete | 76.92 | 486,764 | 103,493 | 10 |
| Edges 100K / `regulates` | 100 | 8,182 unique | Timeout | 241.33 | 299,016 | — | 77 |

The historical counts and timings come from the [existing-miner benchmark](../../Pattern-miner-mm2/docs/benchmark-session-2026-10-01.md).
They use a narrower pattern language and another machine, so count or time
differences do not by themselves establish correctness or speedup. Incomplete
cases have **no final conjunction count or output file**.

The completed Galaxy output and all four JSON measurements, logs and CPU/RSS
files are [archived here](../mined-conjunctions/fixed-k-other-2026-10-04/).
The Galaxy conjunctions are losslessly compressed as `.metta.gz`.

## Edges cache diagnostic

The original 100k-row clause-query cache rebuilt many relations on Edges. A
30-second, same-input pilot processed 38,126 states with 100k cached rows,
versus 140,270 states with 300k cached rows. Peak RSS grew from 113,128 KiB to
313,084 KiB. A 500k-row pilot processed 137,262 states, so 300k was selected.
The pilots are incomplete and establish throughput for their first 30 seconds,
not completed-case speedup. The 300k default is tested with the independent
oracle before any longer rerun.

Long Edges benchmarks using the 300k cache are still pending. Their output
sets must be checked after completion before comparing counts.
