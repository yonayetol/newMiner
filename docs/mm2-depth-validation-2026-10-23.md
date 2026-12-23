# MM2 specialization depth validation, 2026-10-23

For a subsequent timing series across depth ceilings with interpreted examples,
see the [Ugly-59 depth benchmark](ugly59-depth-benchmark-2026-10-23.md).

The artifact layout below is historical. The current launcher saves only the
conjunction file and its `.metrics.tsv` companion with parameters and measurements.

The required depth ceiling now executes in MM2/MORK. The production runner
loads `fixed-depth.metta`, `fixed-depth-terms.metta`,
`fixed-depth-support.metta`, and `fixed-depth-output.metta`. These rules own the
search frontier, specialization, support calculation, and output selection.
No standalone native miner or Python pattern grouping runs in that pipeline.

## Completed automated checks

The temporary Python validation harnesses were removed after these checks
passed. This report preserves their results; it does not describe test scripts
currently available in the repository. The MM2 runner itself requires no Python.

The completed checks covered:

- 90 complete-output comparisons against an independent bounded-search oracle,
  covering K=1..3, nested subtrees, repeated and shared variables, variable
  predicates, mixed arities, empty input, different thresholds, and ceilings.
- 13 structural-operation checks, including global native-MM2 unification for
  constant binding, variable identification, and fresh expression shapes.
- 13 execution-step interruptions around completion transitions. A completion
  marker must never coexist with an unfinished frontier or pending execution.
- 1,256 output-eligibility comparisons against a separate freeze-and-match
  reference, including incompatible abstraction witnesses and nested subtrees.
- 145 independent brute-force fact-assignment support comparisons, plus an
  exact disconnected support product of 27,000,000,000,000,000,000.
- Missing/invalid depth, direct-MM2 missing depth, raw variables and reserved
  variable markers, parser limits, multiline facts, and duplicate input facts.
  Invalid or incomplete runs do not publish a completed output file.

Those harnesses supplied independent expectations and invoked the real MM2
program. The production search and its output records came from the MeTTa rules.

## Ugly-59 runs

Input: `../Pattern-miner-mm2/data/ugly-sodaDrinker.metta`, 59 unique facts.
Both measured runs used K=3, minimum support 4, the actual MORK executable,
a 120-second timeout, and a 10,000,000-step execution ceiling.

| Depth | Conjunctions | Evaluated states | Wall seconds | Peak RSS KiB |
| ---: | ---: | ---: | ---: | ---: |
| 5 | 6 | 9,127 | 21.19 | 45,576 |
| 6 | 195 | 45,876 | 114.84 | 167,164 |

Every emitted pattern and support agrees with the separately validated native
reference at the same ceiling, comparing canonical forms. Every recorded
search-state depth is within its requested ceiling. Depth six retains all
depth-five outputs. The native program was used only for this comparison.

The measured files are:

- `out/ugly59-mm2-depth5.metta`
- `out/ugly59-mm2-depth6.metta`
- `out/mm2-depth-validation-20261023.json`

Each conjunction file has a sibling `.run/` directory containing the actual
MORK parameter file, FACT-wrapped data, final atomspace, and execution log.
Generated artifacts are ignored by Git. The public conjunction files contain
only `(expanded-conjunct K PATTERN SUPPORT)` records.

The depth-five output SHA256 is
`7ac85926c8575f0cb7722b117279cc4a3f2ab9f8f0024c0ad052e5e18c2bbcd8`;
depth six is
`88dd15d6633083a4fec38067cd4b9ced03f26cc1e94ffc0181e1e42d6adabf19`.

These are MM2 timings on this machine. The depth ceiling reduces the actual
search, but does not make high-depth searches cheap. The earlier native Rust
measurements are a different implementation. No full 84,503-row MM2 run is
claimed here.

See [the depth guide](specialization-depth.md) for commands and semantics.
