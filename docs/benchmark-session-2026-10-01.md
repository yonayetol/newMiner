# Newminer local benchmark session — 2026-10-01

This log records commands run locally in this repository. It distinguishes
seeded generic-pattern support counting from full automatic mining: newminer
currently has a generic nested candidate pipeline, while automatic recursive
skeleton discovery is still being implemented.

## Environment and measurement

- MORK: `../MORK/target/release/mork`
- Timing: `/usr/bin/time -f '%e %U %S %M'`
- Dataset source: local files only
- Edge fixture: `data/edges-gene-regulates-gene-10k.metta`, copied from
  `../Pattern-miner-mm2/data/`; 10,000 bare expressions

The Pattern-miner benchmark record at
`../Pattern-miner-mm2/docs/benchmark-session-2026-10-01.md` gives its server
baseline for the same edge fixture: `regulates`, support 100, max size 2,
62.98 seconds full mining and 272,248 KiB peak RSS. That is a full discovery
run, so it is not directly comparable to newminer's current seeded-template
measurement below.

## Heterogeneous nested gene-regulation fixture

Template:

```metta
((regulates (gene (var 0)) (gene (var 1))))
```

This is a nested, non-`Inheritance` expression. Its exact support is 812,
which agrees with the Pattern-miner benchmark record.

Three local runs at support 100:

| Run | Wall | User CPU | System CPU | Peak RSS | Support |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 0.03 s | 0.02 s | 0.01 s | 7,904 KiB | 812 |
| 2 | 0.03 s | 0.02 s | 0.00 s | 7,952 KiB | 812 |
| 3 | 0.02 s | 0.02 s | 0.00 s | 7,972 KiB | 812 |

Parameter sweep:

| Minimum support | Wall | Peak RSS | Emitted seed |
| ---: | ---: | ---: | --- |
| 25 | 0.03 s | 7,808 KiB | yes |
| 50 | 0.02 s | 7,908 KiB | yes |
| 100 | 0.02 s | 7,920 KiB | yes |
| 400 | 0.02 s | 8,100 KiB | yes |
| 800 | 0.02 s | 7,900 KiB | yes |
| 1,000 | 0.02 s | 7,948 KiB | no |

Run it with:

```sh
SUPPORTS='25 50 100 400 800 1000' \
  scripts/benchmark-edges-gene-regulates-10k.sh
```

## Existing local full newminer soda runs

These runs exercise newminer's implemented automatic soda `Inheritance`
topologies, rather than the generic seed path.

| Support | Max size | Wall | Peak RSS | Results |
| ---: | ---: | ---: | ---: | ---: |
| 50 | 2 | 0.80 s | 8,220 KiB | 91 |
| 100 | 2 | 0.80 s | 8,108 KiB | 67 |
| 50 | 3 | 2.11 s | 8,308 KiB | 86 |
| 100 | 3 | 2.31 s | 8,188 KiB | 30 |

The corresponding normal MM2 runs completed at roughly 46–47 seconds for
size two and timed out after 120 seconds for size three in this workspace.
