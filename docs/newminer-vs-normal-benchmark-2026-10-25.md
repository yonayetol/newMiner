# Grounded newminer versus Pattern-miner-mm2

This benchmark uses `allow-variable-predicates=false` for every newminer run.
It compares size-3 conjunction mining at minimum support 4. The normal miner has
no specialization-depth option; its result is one complete `MAX-SIZE=3` run.
Newminer runs are cumulative depth ceilings, so a depth row includes results
emitted by that ceiling.

## Results

### Ugly soda, 59 facts

The normal miner was run from `(Inheritance $x $y)` and emitted 36 conjunctions
in 4.12 seconds. Newminer used the same data, size, and support:

| Newminer depth | Conjunctions | Wall time | Peak RSS | Exact rows also in normal miner |
|---:|---:|---:|---:|---:|
| 5 | 2 | 0.903 s | 9,212 KiB | 2 / 36 |
| 6 | 27 | 4.012 s | 12,200 KiB | 11 / 36 |
| 7 | 226 | 21.796 s | 37,312 KiB | 26 / 36 |
| 8 | 236 | 93.682 s | 134,784 KiB | 36 / 36 |

At depth 7, 10 normal-miner results had not yet appeared. By depth 8, every
normal-miner output was present in newminer, along with 200 other conjunctions.
Thus these 36 normal outputs have a path through newminer's grounded search at
these settings. This is evidence for coverage on this dataset and output
language, not a proof that every miner or every supported pattern has a mother
pattern within a fixed depth.

The depth-5 and depth-6 runs are in
`out/optimized-depth-budget-20261025/optimized-ugly59-grounded-depth{5,6}`;
depths 7 and 8 and the normal result are in `out/miner-comparison-20261025/`.
Each result has a `.metta` conjunction file and a `.metrics.tsv` companion.

### Ugly soda, 10,000 facts

| Newminer depth | Conjunctions | Wall time | Peak RSS |
|---:|---:|---:|---:|
| 3 | 0 | 0.787 s | 14,152 KiB |
| 5 | 2 | 13.693 s | 19,064 KiB |

Depth 3 visits only the initial state because no eligible size-3 result can be
reached within that ceiling. At depth 5, the two grounded outputs are:

```metta
(expanded-conjunct 3 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) (var 2)) (Inheritance (var 0) (var 3))) 100504)
(expanded-conjunct 3 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 3) (var 1))) 52865357500)
```

The normal 10k run did not produce a completed result in this environment, so
there is no valid normal-miner time or output count to compare for that input.
The user systemd resource scope was unavailable, and the uncapped attempt did
not leave a completed result artifact. Do not interpret that as a timeout or a
normal-miner performance measurement.

## What this says about completeness and speed

For the 59-fact data, newminer reaches all 36 normal-miner results by depth 8.
Depth 7 is not yet sufficient. Depth is a bound on specialization steps, not a
shared setting in the conventional miner, so comparing newminer depth 8 time
with the normal miner's full run shows a real practical tradeoff, not equal
search bounds: newminer takes 93.7 seconds and emits 236 results, while the
normal miner takes 4.1 seconds and emits 36.

Newminer is bounded exhaustive only over its configured search space: data,
size, support threshold, grounded predicate mode, allowed term shapes, and
depth ceiling. A normal-miner result can have an abstract ancestor in the
newminer search tree without that ancestor itself being an emitted conjunction.
For the measured Soda-59 run, all normal outputs do occur by depth 8. That
dataset-specific observation does not establish universal completeness at
all depths or for other miner output languages.

At 10k facts, grounded newminer depth 5 finishes in 13.7 seconds and returns
two outputs. This shows the newminer run itself scales to that input under the
measured configuration, but speed relative to the normal miner on 10k remains
unmeasured. Avoid extrapolating from output counts alone; the miners emit
different sets and use different search procedures.
