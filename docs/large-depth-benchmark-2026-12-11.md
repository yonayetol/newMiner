# Larger datasets and deeper searches — 2026-12-11

All cases use the updated, helper-integrated MORK build validated in the
[compatibility report](mork-compatibility-2026-12-11.md), conjunction size 3,
and grounded predicates (`allow-variable-predicates=false`). Each setting was
run once, sequentially. Mining rules were unchanged.

Completed runtimes include input conversion and search. Conversion and search
each have a 180-second timeout; all timeouts below occurred during search.
A timeout is a lower bound, not a completed runtime or a zero-result run.

## Results

| Dataset | Minimum support | Depth | Result | Wall seconds | Conjunctions | Evaluated states | Peak RSS MiB |
|---|---:|---:|---|---:|---:|---:|---:|
| Soda, 59 facts | 4 | 8 | Complete | 43.563 | 236 | 19441 | 142.4 |
| Soda, 59 facts | 4 | 9 | Complete | 51.535 | 236 | 19441 | 158.5 |
| Soda, 10,000 facts | 4 | 5 | Complete | 10.004 | 2 | 34 | 18.8 |
| Soda, 10,000 facts | 4 | 6 | Search timed out | 180.442 | — | — | 217.3 |
| Gene network, 10,000 records | 100 | 5 | Search timed out | 180.397 | — | — | 16.7 |
| Gene network, 100,000 records | 100 | 5 | Search timed out | 180.420 | — | — | 92.2 |

The timeout rows show elapsed time until termination (including conversion and
cleanup), not the time required to finish. Incomplete runs publish no final
conjunction or miner-metrics file. External process timing and failure logs are
retained. Deeper runs were skipped after an incomplete shallower run:
Soda-10k depth 7, Gene-10k depths 6–7, and Gene-100k depth 6.

## What these runs establish

- Soda-10k grows from 10.004 seconds at depth 5 to more than 180 seconds of
  search at depth 6. This is a useful next profiling target.
- Both nested gene datasets exceed the search limit already at depth 5.
  The completed Soda-10k result does not predict their runtime.
- Soda-59 depth 8 adds 10 conjunctions to the earlier depth-7 result, preserving
  every earlier pattern and support. Depth 9 has exactly the same 236 outputs
  as depth 8, also with unchanged supports. Both evaluate 19,441 states and
  reach specialization depth 8. However, depth 9 executes 35,169 MM2 rules
  versus 14,541 at depth 8, and takes 51.535 versus 43.563 seconds.
- None of the runs approached the 3 GiB monitored process-tree RSS guard.
  The timeout runs consumed approximately 179–180 seconds of user CPU time.
  These observations point toward expensive computation, but do not identify
  which rule or operation dominates: no stage profile was collected here.

## Data and reproducibility

Soda uses `../Pattern-miner-mm2/data/ugly-sodaDrinker.metta` and its raw
10,000-fact counterpart. It does not use the legacy newminer fixture containing
an extra precomputed support record.

Gene inputs are `data/edges-gene-regulates-gene-10k.metta` and
`data/edges-gene-regulates-gene-100k.metta`. The full raw fixtures are used,
including `regulates`, `evidence`, and `database` records. They are not filtered
to just the `regulates` relation. The 100,000-record file has 99,944 distinct
input lines; MORK stores facts as a set.

Run an individual case from `newminer`, selecting a new output filename:

```bash
export MORK_BIN=/tmp/newminer-mork-compat-idw86v_6/MORK/target/release/mork
MM2_TIMEOUT_SECONDS=180 bash scripts/run-fixed-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker-10k.metta \
  3 4 6 false out/soda10k-depth6-new-run.metta
```

Local artifacts: [`out/large-depth-20261211-yhpwdqqt/`](../out/large-depth-20261211-yhpwdqqt/).
This Git-ignored directory contains the sequential harness, dataset and source
hashes in `manifest.json`, every case log and process timing, completed outputs
and metrics, `results.tsv`, `results.json`, and `depth-consistency.json`.
The memory monitor samples aggregate process-tree RSS every 0.5 seconds; it is
not a hard cgroup limit. The guard was never triggered.

Tested executable SHA-256:

```text
8a86ebfd0e595615ad1f49a340d3a396de22badd651be1eecd41ef1cad515908
```

These are single-run measurements on the current machine, not repeated medians.
The larger cases were not run against the old executable, so this report does
not measure an old-to-new speedup on those datasets.
