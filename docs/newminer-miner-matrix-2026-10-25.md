# Grounded newminer and normal miner benchmark matrix

This comparison fixes newminer to `allow-variable-predicates=false`. Both
miners use the same input facts, conjunction size (`K`), and minimum support
(`S`). The normal miner starts from `(Inheritance $x $y)`; newminer starts with
K abstract clauses and uses concrete predicates found in the data. For each
newminer depth, the reference is the normal miner's complete run at that same K
and S. The normal miner has no depth parameter, so its one full run is repeated
only when K or S changes.

Newminer reports cumulative results through a depth ceiling. A result at D6 is
eligible at D6 or earlier. The tables give wall time and output count; complete
runs also have a per-run `.metrics.tsv` containing parameters, steps, CPU,
memory, and other counters alongside the conjunction-only `.metta` output.

## Results

Times are seconds. `count / time` is conjunction count / wall time.
`>cap` means the run did not finish within the stated timeout; there is no
completed output count for that run.

Runs were executed sequentially on the same machine. There was no enforced
memory cgroup for this matrix; peak RSS is recorded in each completed run's
metrics file. Each wall time includes dataset conversion and search.

### Ugly soda, 59 facts

| K | S | Newminer depth: count / time | Normal miner: count / time |
|---:|---:|---|---:|
| 2 | 4 | D3: 2 / 0.476; D4: 27 / 0.890 | 26 / 0.820 |
| 3 | 2 | D5: 2 / 0.883; D6: 27 / 3.950 | >60 s |
| 3 | 4 | D5: 2 / 0.903; D6: 27 / 4.012; D7: 226 / 21.796; D8: 236 / 93.682 | 36 / 4.120 |
| 3 | 8 | D5: 2 / 0.894; D6: 27 / 4.582 | 16 / 1.730 |

At K3/S4, all 36 normal-miner rows occur in newminer by D8. At D7, 26 of the
36 occur. At D8, newminer has 200 additional rows. K2/S4 at D4 has 27 rows,
but only 11 exactly match the normal miner's 26 rows. Matching K and S alone
does not make the miners' output sets identical.

### Ugly soda, 10,000 facts

| K | S | Newminer depth: count / time | Normal miner |
|---:|---:|---|---:|
| 2 | 4 | D3: 2 / 8.418; D4: >30 s | >30 s |
| 3 | 4 | D3: 0 / 0.787; D5: 2 / 13.693 | >30 s |

The D4 size-2 newminer run and both normal runs did not finish within their
30-second timeout. The D3 size-3 result is empty because that ceiling is too
shallow to produce an eligible size-3 conjunction.

### ISURP mock-coupled, 60 facts

| K | S | Newminer depth: count / time | Normal miner: count / time | Exact overlap at deepest measured depth |
|---:|---:|---|---:|---:|
| 2 | 5 | D3: 2 / 0.515; D4: 29 / 1.189 | 17 / 1.020 | 8 / 17 at D4 |
| 3 | 5 | D5: 2 / 0.778; D6: 30 / 4.694 | 22 / 2.320 | 7 / 22 at D6 |

### ISURP true-nested, 25 facts

| K | S | Newminer depth: count / time | Normal miner |
|---:|---:|---|---:|
| 2 | 5 | D3: 2 / 0.494; D4: 31 / 1.206 | >30 s |
| 3 | 5 | D5: 2 / 0.772; D6: 33 / 5.950 | >30 s |

## Reading the performance results

The small Soda-59 size-2 case is close: normal takes 0.82 s for 26 results,
while newminer takes 0.89 s at D4 for 27. On the Soda-59 size-3/support-4
case, the normal miner is faster than newminer through D7; newminer reaches all
normal outputs at D8, but takes 93.7 s and emits many more conjunctions. On
mock-coupled data, the normal miner is faster for these full runs too. On
true-nested data it did not finish within 30 seconds, while newminer completed
the listed ceilings in under 6 seconds. On 10k Soda, neither normal run finished
within 30 seconds; newminer K3/S4/D5 finished in 13.7 seconds.

This is evidence of workload-dependent performance, not a universal speed
ranking. In particular, an incomplete normal run has no trustworthy output
count, so its count is left blank. Use the time cap when reading every `>cap`
entry. Runtime and output count also do not establish that the two miners
enumerate the same pattern language. The exact intersections above show that
their results differ on several matched settings.

Newminer is exhaustive only within its configured search space and depth
ceiling. The Soda-59 K3/S4 result demonstrates that some normal-miner results
appear only at a deeper newminer ceiling; it does not prove that every normal
output on every dataset has an emitted mother rule at a lower depth.

Artifacts are under `out/miner-matrix-20261025/` and
`out/miner-comparison-20261025/`. The latter also holds the Soda-59 K3/S4
normal result and newminer D7/D8 runs; the D5/D6 runs are in
`out/optimized-depth-budget-20261025/`. Every completed run has its conjunction
file and metrics companion. The reusable launchers are
`scripts/run-fixed-depth-mm2.sh` and `scripts/run-normal-miner-mm2.sh`.
