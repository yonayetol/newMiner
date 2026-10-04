# Mined conjunction outputs

These files contain the `(expanded-conjunct ...)` lines emitted by the
benchmark runs. Names encode the implementation, dataset, support, and size.

- `newminer-*` files are NewMiner outputs.
- `existing-*` files are extracted from the existing-miner runs where the raw
  output was available locally.

The current runs are in [`logging-fixed-2026-10-03/`](logging-fixed-2026-10-03/).
Its `measurements.json` records completed runs and incomplete attempts, input
and binary hashes, source hashes, timings, and memory use. Completed output
names contain the dataset, relation, support, maximum size, and `generic`.
`existing-*` captures in that directory are targeted correctness references;
`comparison-*.json` compares patterns modulo clause order and variable names.
FREQ reuses the edge reference because their extracted FACT inputs are identical.

Files directly in this directory are older captures, including seeded probes
and incomplete implementations. Use the dated directory and the current
[comparison](../docs/benchmark-session-2026-10-01.md) for the repaired pipeline.

`verified-2026-10-03/` retains the earlier trace-enabled runs; their timings and
memory use are superseded by the logging-fixed measurements. Retry directories
retain unsuccessful attempts, not final conjunction counts.
