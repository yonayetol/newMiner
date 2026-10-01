# Mined conjunction output

Benchmark runners place their complete `expanded-conjunct` output here using
descriptive dataset, predicate, minimum-support, and maximum-size names.

Generated `.metta` result files are intentionally ignored by Git. Run a
benchmark to refresh them:

```sh
scripts/benchmark-soda-10k.sh 100 2
SUPPORTS='25 50 100 400 800 1000' \
  scripts/benchmark-edges-gene-regulates-10k.sh
```
