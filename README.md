# newminer

`newminer` is an independent MM2/MORK experiment that preserves the pattern
miner's conjunction language and public output:

```metta
(expanded-conjunct 3
  ((Inheritance (var 0) ugly)
   (Inheritance (var 0) human)
   (Inheritance (var 0) sodaDrinker))
  4)
```

It does not use Stitch as a literal program compressor. Instead it adapts the
top-down idea to conjunctive pattern mining: start with a variable-only,
connected relational skeleton; test that structure; specialize predicate slots
from the skeleton's observed facts; then count each canonical conjunction with
the same support semantics as `freq-miner`.

The first vertical slice covers the soda topology with one shared subject and
two or three `Inheritance` clauses. It is intentionally narrower than the
general `freq-miner` topology space while the top-down support-set workflow is
validated.

```sh
MORK_BIN=../MORK/target/release/mork scripts/run-tests.sh
scripts/benchmark-soda-10k.sh 100 3
scripts/benchmark-matrix.sh
```

`oldy-newMiner-idea.pdf` is the architecture reference for this implementation.
