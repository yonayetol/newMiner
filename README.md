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
connected relational skeleton; retain variable slots as valid specialization
states; specialize predicate slots from observed facts; then count each
canonical conjunction with the same support semantics as `freq-miner`.

For the soda-10k fixture, size two covers both connected shapes emitted by the
normal miner: shared subject and shared object. The fixture generator writes a
compact `newminer-sink-pair-support` statistic for the shared-object shape;
this is the sum of squared predicate frequencies. It preserves the exact
support while avoiding an 11-million-binding materialization in MORK.

Size three currently covers the shared-subject topology. General size-three
topology enumeration and cached groundings remain the next extension.

```sh
MORK_BIN=../MORK/target/release/mork scripts/run-tests.sh
scripts/benchmark-soda-10k.sh 100 3
scripts/benchmark-matrix.sh
scripts/benchmark-edges-gene-regulates-10k.sh
```

`data/edges-gene-regulates-gene-10k.metta` is a local-only heterogeneous
fixture copied from Pattern-miner-mm2. It is intentionally ignored by Git.
The edge benchmark exercises the nested `database(regulates(gene, gene),
source)` template. The current normal MM2 miner entry point is seeded with an
`Inheritance` pattern and therefore cannot provide a meaningful full-mining
comparison for this heterogeneous dataset yet.

`oldy-newMiner-idea.pdf` is the architecture reference for this implementation.
