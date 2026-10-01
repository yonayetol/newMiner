# newminer

`newminer` is an isolated experiment in compression-first conjunctive pattern mining. It borrows the useful part of Stitch’s approach—corpus-guided top-down search and compression utility—without treating an unordered logical conjunction as an ordered syntax tree.

The first scope is intentionally narrow: unary, subject-anchored MeTTa facts of the form `(Inheritance subject predicate)`. Each learned item is a parameterized conjunction over one subject. This is the correct smallest experiment for the Ugly Soda Drinker corpus.

## Why this differs from freq-miner

`freq-miner` returns every conjunction that clears a support threshold. `newminer` enumerates candidates from vertical occurrence lists, but selects a small library by greedy non-overlapping rewriting. A frequent conjunction is selected only when its uses repay both the definition and call-site costs.

The algorithm keeps a safe support-derived upper bound during growth: extending a conjunction can only remove matching subjects. It also records facts consumed by each selected abstraction, preventing the usual redundant set of overlapping frequent patterns.

## Run

```sh
cargo test
cargo run -- generate
cargo run -- mine --input data/ugly-soda-10k.metta --min-support 200 --max-literals 4 --iterations 4
```

The generator is deterministic and produces exactly 10,000 facts for 2,500 people. It writes a companion manifest containing the planted patterns and their supports. Generated data and reports are ignored by Git so every run is reproducible without committing a large fixture.

## Current limitations

This prototype does not yet support binary relations, multiple anchor variables, arbitrary unification, or the full lambda-calculus rewrite language of Stitch. Those are later stages. The current design keeps enough accounting and trace data to validate compression before broadening the pattern language.
