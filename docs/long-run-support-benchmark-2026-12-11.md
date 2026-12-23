# Minute-scale support-ordering benchmarks — 2026-12-11

Four workloads were tested with the frozen baseline and completed support-ordering
implementation. Every baseline ran for more than one minute. All runs were
sequential, with a 300-second search limit per run; no binaries were rebuilt.

## Results

All cases use conjunction size 3. Gene cases use minimum support 100; Soda cases
use minimum support 4. Predicate variables are disabled except in the explicitly
labelled variable-predicate case.

| Workload | Depth | Before | After | Measured improvement |
| --- | ---: | ---: | ---: | --- |
| Gene, 10,000 records | 5 | >300 s, timeout | 16.54 s | >18.1× faster; >94% less runtime |
| Gene, 100,000 records | 5 | >300 s, timeout | 180.31 s | >1.66× faster; >39% less runtime |
| Soda, 59 facts, variable predicates | 7 | 205.07 s | 170.02 s | 1.21× faster; 17.1% less runtime |
| Soda, 10,000 facts | 6 | 300-second timeout | 300-second timeout* | Unresolved |

Timeouts are lower bounds, not completed runtimes. The speedup bounds for the
gene workloads use 300 seconds as the minimum baseline duration, not its actual
unknown completion time. They do not imply that the true speedup on Gene-100k
is smaller than on Gene-10k.

For the **three workloads completed by the updated version**, the baseline
combined runtime is **more than 805.07 seconds** and the updated combined runtime
is **366.87 seconds**. That is **more than 54.4% less total runtime**, or **more
than 2.19× faster** for one run of each of those three workloads. Soda-10k is
excluded because neither version completed. There is no defensible exact
four-workload average, and these single measurements are not a general runtime
prediction.

## Output checks

- The variable-predicate pair produced exactly **3,109 conjunctions** in both
  versions, with zero missing patterns, extra patterns, or support mismatches.
  Both evaluated **54,922 states**. Comparison ignores clause ordering and
  variable naming, but requires exact support equality.
- Updated Gene-10k produced **140 conjunctions** and evaluated **6,173 states**.
  Its outputs and supports also exactly match both saved, completed historical
  prototype runs (approximately eight minutes each). Those prototypes are
  separate versions, not the baseline timed in the table above.
- Updated Gene-100k produced **140 conjunctions** and evaluated **6,173 states**.
  Its timed-out baseline published no completed output, so this pair has no
  completed baseline output-equivalence result.
- Neither Soda-10k run published completed output. A timeout is not an empty
  conjunction set.

## Measurement details and limitation

Times in completed rows are measured by `/usr/bin/time` around the production
launcher, including conversion, search, serialization, and output extraction.
They exclude compilation, snapshot copying, and output comparisons. The same
300-second limit is independently applied to conversion and search; all observed
timeouts were in search. The execution-step ceiling is 10,000,000.

Each pair was run once. Pair order alternated between updated-first and
baseline-first. The workstation was shared, without exclusive CPU reservation:
Intel Core i7-8650U, eight logical CPUs, approximately 15 GiB RAM. The harness
sampled process-tree RSS every 0.5 seconds with the existing 3 GiB guard; no run
triggered it.

*The final updated Soda-10k run has inconsistent external wall-clock timing:
`/usr/bin/time` reported 14,042.95 seconds, whereas the harness recorded 300.167
monotonic seconds, approximately 288 seconds of CPU time, and search timeout
exit 124. The cause was not established. Its raw timing is preserved, but is
excluded from duration comparisons and aggregates. Only its timeout status is
used; no speedup or regression is inferred for Soda-10k.

The frozen rule snapshots differ only in `fixed-depth-support.metta` and the
launcher's reporting fields. The binaries also differ in the counting helpers.
Thus these tests measure the combined support-ordering, routing, and counter
changes, not clause sorting alone.

## Artifacts and reproduction

Local artifacts are in
[`out/support-long-20261211-100925/`](../out/support-long-20261211-100925/):
frozen binaries and rule snapshots, `manifest.json`, `environment.json`, the
sequential `run.py` harness, raw logs and timing files, completed outputs and
metrics, exact comparison results, `results.json`, and `summary.json`. The
directory is Git-ignored; this report preserves the results and limitations.

Binary SHA-256:

```text
Before: 8a86ebfd0e595615ad1f49a340d3a396de22badd651be1eecd41ef1cad515908
After:  4c52f7c0faf100f3568b29bbf50526c581b759c50cdf929ec6d936449bcc5e35
```

From `newminer`, repeat a case with a new output filename:

```sh
MORK_BIN="$PWD/out/support-long-20261211-100925/after/mork" \
MM2_TIMEOUT_SECONDS=300 \
bash out/support-long-20261211-100925/after/scripts/run-fixed-depth-mm2.sh \
  "$PWD/data/edges-gene-regulates-gene-100k.metta" 3 100 5 false \
  out/gene100k-long-repeat.metta
```

For the matching baseline, use `before/mork`, the `before/scripts` launcher,
and a different output filename. Dataset and source hashes are in the manifest.
