# Fixed-K benchmark on other datasets — 2026-10-04

The native miner searches whole conjunctions over raw facts. The initial sweep
used K=2, a 2 GiB process cap, a 1,000,000-state limit and 240 seconds per
case. The completed Edges 10K rerun used a 3,000,000-state limit and 900-second
timeout. The relation filter selects source facts only; predicate heads inside
patterns remain variables where the search chooses them.

FREQ and Galaxy source files contain `(FACT ...)` records and other MeTTa
expressions. The [preparation script](../scripts/prepare-fixed-raw-facts.py)
extracted the ground FACT bodies into raw-data copies. FREQ's 10,000 extracted
facts have exactly the same SHA-256 as Edges 10K's raw file:
`1ae9f1ae4df8f056228683f5e9d5c0b3e2ade0c9edbaa409755b3c4b870394b6`.

| Dataset / selected relation | Support | Selected facts | Status | Wall s | Peak RSS KiB | Fixed-K count | Historical normal count | Raw count difference |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: |
| Edges 10K / `regulates` | 100 | 812 | Complete | 605.05 | 667,184 | 584,698 | 6 | +584,692 |
| FREQ-10K / `regulates` | 100 | 812 | Same raw input as Edges 10K | — | — | 584,698¹ | 6 | +584,692¹ |
| Galaxy / `FEEDS_INTO` | 10 | 2,176 unique | Complete | 76.92 | 486,764 | 103,493 | 10 | +103,483 |
| Edges 100K / `regulates` | 100 | 8,182 unique | Timeout (30 min) | 1,803.41 | 1,131,660 | — | 77 | — |

¹ Inferred from byte-identical prepared FREQ and Edges 10K inputs and identical
parameters. FREQ was not timed again after the memory optimization.

The historical counts and timings come from the [existing-miner benchmark](../../Pattern-miner-mm2/docs/benchmark-session-2026-10-01.md).
They use a narrower pattern language and another machine, so count or time
differences do not by themselves establish correctness or speedup. Incomplete
cases have **no final conjunction count or output file**.

The completed Edges 10K and Galaxy outputs, earlier incomplete measurements,
logs and CPU/RSS files are [archived here](../mined-conjunctions/fixed-k-other-2026-10-04/).
Completed conjunctions are losslessly compressed as `.metta.gz`.

## Edges cache diagnostic

The original 100k-row clause-query cache rebuilt many relations on Edges. A
30-second, same-input pilot processed 38,126 states with 100k cached rows,
versus 140,270 states with 300k cached rows. Peak RSS grew from 113,128 KiB to
313,084 KiB. A 500k-row pilot processed 137,262 states, so 300k was selected.
The pilots are incomplete and establish throughput for their first 30 seconds,
not completed-case speedup. The 300k default is tested with the independent
oracle before any longer rerun.

## Subsequent Edges 10K run and memory work

A user-run Edges 10K K=2/support=100 search with the 300k cache, a 900-second
timeout, 3,000,000-state limit and 2 GiB memory cap ended incomplete after
729.68 seconds. Its peak RSS was 2,093,788 KiB, close to the cap, and the
process exit was 124. The log is empty, so the exact stopping mechanism is
unconfirmed; no conjunction count was published. The [run metadata](../mined-conjunctions/fixed-k-other-2026-10-04/edges10k-cache300k-long/result.json)
is preserved.

To reduce memory without changing the pattern language, the native miner now
interns input symbols, shares immutable expression nodes, and keeps exact
typed byte keys for visited states. Each key includes unambiguous tags and
variable-length integers; no probabilistic hash alone decides equality.
Long runs report search progress every 100,000 processed states.

Same 30-second Edges 10K pilots at the 300k cache limit:

| Storage | Processed states | Peak RSS KiB |
| --- | ---: | ---: |
| Original owned terms and full visited patterns | 140,270 | 313,084 |
| Interned symbols | 176,353 | 225,468 |
| Shared nested terms | 183,481 | 211,220 |
| Compact typed visited keys | 187,477 | 178,016 |
| Variable-length typed visited keys | 182,280 | 150,044 |

These are incomplete pilot runs. The final version passes 14 native integration
tests, one key-encoding unit test and 35 independent exhaustive oracle cases.
Its completed 600-fact Soda output is byte-for-byte identical to the saved
pre-change output (11,029 conjunctions).

The user-run compact-key Edges 10K rerun completed: **584,698 conjunctions** in
605.05 wall seconds, using 667,184 KiB peak RSS. It processed 2,357,687
states and stayed below the 3,000,000-state and 2 GiB caps. The uncompressed
output has 584,698 lines and SHA-256
`46adb249d2dfed3214767f686799cdfbc64387d5bd16701cd10a2df2fe024289`.
[Its result JSON and compressed conjunctions](../mined-conjunctions/fixed-k-other-2026-10-04/edges10k-compact-complete/)
preserve the binary and dataset hashes. This completes Edges 10K K=2/support=100;
Full Edges 100K completion and K=3 cases remain unmeasured with this build.

## Edges 100K cache pilot

On the compact build, 30-second Edges 100K K=2/support=100 pilots gave:

| Clause/projection cache budget | Processed states | Peak RSS KiB |
| --- | ---: | ---: |
| 300,000 rows | 14,099 | 89,016 |
| 1,000,000 rows | 159,480 | 197,532 |

The larger budget avoids substantial query-cache rebuilding early in this
dataset. The native CLI now selects 1,000,000 rows when the filtered input has
at least 5,000 facts, and 300,000 otherwise. A final 30-second check of this
automatic choice recorded 8,189 input facts, a 1,000,000-row budget, 149,519
states and 198,124 KiB peak RSS. The result JSON records the budget for both
completed and incomplete runs. These pilots do not predict full-case completion
or peak memory. The [pilot logs](../mined-conjunctions/fixed-k-other-2026-10-04/)
are archived. A user-run Edges 100K search with the adaptive 1,000,000-row
cache, a 10,000,000-state cap and an 1,800-second timeout was **incomplete**:
2,166,604 states processed in 1,803.41 wall seconds, with 1,131,660 KiB peak
RSS. Its last progress line reported 970,352 provisional outputs at 2.1 million
states; this is **not** a final count, and no complete conjunction file was
published. The [30-minute run metadata](../mined-conjunctions/fixed-k-other-2026-10-04/edges100k-adaptive-30min/)
preserves the binary hash and progress log.

## Selective cache eviction pilot

The clause-query and projection caches previously cleared every entry when
full. They now evict the least recently used entries until the exact row budget
is met. On the same Edges 100K K=2/support=100 workload, 30-second pilots were:

| Cache behavior | Processed states | Peak RSS KiB |
| --- | ---: | ---: |
| Clear-all, adaptive 1,000,000 rows | 149,519 | 198,124 |
| Selective clause-query eviction | 183,971 | 203,856 |
| Selective clause-query and projection eviction | 182,024 | 204,724 |

These incomplete pilots measure only early throughput; they do not establish
full-run speedup or completion. The dual-eviction build retains exact relation
keys and is checked against the native tests and independent oracle.
