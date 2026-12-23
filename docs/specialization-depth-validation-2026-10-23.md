# Native Rust specialization depth validation, 2026-10-23

This report records the earlier standalone Rust implementation, which did not
fulfill the requested MM2 execution. The current implementation is documented
in the [MM2 depth guide](specialization-depth.md). The measurements and counts
below belong only to the native Rust backend; they are not MM2 measurements.
These checks execute the native search on raw facts and do not use the earlier
Python pattern-family representation stage.

## Semantic checks

The following checks pass:

```sh
cargo test --release --offline --manifest-path native/Cargo.toml
python3 scripts/test-fixed-topdown.py
cargo fmt --check --manifest-path native/Cargo.toml
git diff --check
```

There are 25 Rust tests: one canonical-key unit test and 24 semantic tests.
The independent Python oracle performs 100 bounded-search output comparisons
and 35 complete-output comparisons at a sufficient explicit ceiling. It also
checks missing and invalid depth arguments, ordinary output eligibility,
support values, and resource-limit failure behavior.

The bounded oracle uses global observed ground subterms and arities, brute-force
fact-tuple support, and shortest-path traversal. It does not use the miner's
indexes, histogram domains, or support bounds. Fixtures cover different heads,
arities, repeated variables, global variable sharing, nested expressions, and
empty input. A nested-expression regression checks that binding a whole observed
subtree in one step remains available even when a longer construction route
reaches the same canonical pattern.

Exact state budgets at depths zero and one verify that no children beyond the
ceiling are scheduled. Reaching the ceiling completes normally; exhausting an
independent state limit fails without publishing output. Missing or invalid
depth is rejected before input access. The benchmark wrapper also requires a
nonnegative `--depth` and passes it to the binary.

## Ugly-59 raw-facts runs

Input: `../Pattern-miner-mm2/data/ugly-sodaDrinker.metta`, 59 unique ground facts.
All rows below use K=3, minimum support 4, a 2,000,000-state limit, a 300,000-row
limit, and a 120-second cooperative time limit. The validation processes also
ran under a 2 GiB virtual-memory cap.

| Depth | Output conjunctions | Evaluated states | Wall seconds | Peak RSS MiB |
| --- | ---: | ---: | ---: | ---: |
| 0 | 0 | 1 | <0.01 | 2.57 |
| 3 | 0 | 201 | 0.01 | 3.34 |
| 5 | 6 | 5,390 | 0.20 | 7.32 |
| 7 | 3,109 | 92,359 | 3.37 | 44.66 |
| 9 | 65,654 | 556,345 | 27.10 | 186.21 |
| 11 | 84,503 | 651,118 | 33.85 | 193.30 |

A separate depth-four check evaluated 969 states and emitted no conjunctions.
These shallow empty outputs follow existing eligibility rules: the initial
three variable slots must become expression clauses and acquire variable
connections before an output can qualify. Depth five is the first eligible
level for this input and K.

Every measured output is an exact subset of the archived full output, including
its support values. Increasing the ceiling retains all shallower outputs.
At depth eleven the complete output is byte-identical to the original
84,503-row archive. No family counts or new support measure are involved.

Input SHA256:

```text
dc47fafc9827272839df4d846dee6ec0900f0d1b3b2f20b128201a478bb4d634
```

Depth-eleven output and original archive SHA256:

```text
35bd12cda399f6cdac78e256369c97ff2a0ab45afb27193d8fa146d370117c60
```

Generated conjunction files, logs, timings, and `results.json` are under
`out/specialization-depth-20261023/ugly59/`. These local artifacts are ignored
by Git. Example direct invocation from `newminer`:

```sh
native/target/release/newminer-fixed \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta 3 4 7 \
  out/ugly59-depth-7.metta 2000000 300000 120
```

## Resource behavior

The search uses a breadth-first queue so each canonical state is first reached
at its shortest specialization depth. This avoids missing descendants when
there are multiple paths to a state. It can hold a larger frontier than the
previous depth-first traversal; a depth limit does not replace resource limits.

These timings describe this machine and these inputs. The bounded runs reduce
actual evaluated states; a high ceiling can still permit the full search.
See [the depth guide](specialization-depth.md) for the interface and semantics.
