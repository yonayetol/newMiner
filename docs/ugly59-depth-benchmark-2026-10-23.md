# Ugly-59: MM2 runtime, conjunction counts, and examples by depth

This report measures the actual MM2/MORK miner on the 59-fact Ugly Soda Drinker
dataset, using conjunction size **3** and minimum support **4**. The depth
ceiling is the only mining parameter varied. The existing generic MeTTa search
is unchanged; no Python program or standalone native miner participates in
these measurements.

This series used the original search, which allows variable predicates. With
the current launcher, select `allow-variable-predicates=true` to use that mode.
The recorded hashes identify the version that produced these measurements.

## Measured results

Each depth starts a fresh process and searches from the initial abstract
conjunction. These are independent runs, not incremental continuations of the
previous depth.

| Depth ceiling | Status | Wall time (seconds) | Conjunctions | Additional conjunctions | Evaluated states | Peak RSS (KiB) |
| ---: | :--- | ---: | ---: | ---: | ---: | ---: |
| 0 | Complete | 0.33 | 0 | 0 | 1 | 8,172 |
| 1 | Complete | 0.48 | 0 | 0 | 2 | 8,228 |
| 2 | Complete | 0.43 | 0 | 0 | 35 | 8,408 |
| 3 | Complete | 1.08 | 0 | 0 | 236 | 9,704 |
| 4 | Complete | 3.16 | 0 | 0 | 1,204 | 14,212 |
| 5 | Complete | 18.44 | 6 | 6 | 9,127 | 41,940 |
| 6 | Complete | 97.58 | 195 | 189 | 45,876 | 167,028 |
| 7 | Complete | 500.58 | 3,109 | 2,914 | 208,000 | 712,976 |

The source of this table is
[`results.tsv`](../out/mm2-depth-profile-20261023/results.tsv). Every row is a
completed MM2 run. Depth 6 took about **1 minute 38 seconds** and depth 7 about
**8 minutes 21 seconds**. No higher ceilings were measured in this series.

**Conjunctions are cumulative through the ceiling.** A depth-6 output includes
eligible depth-5 patterns as well as newly reached patterns. “Additional” is
the increase over the previous measured ceiling. The benchmark checks that
every earlier output record, including its support, remains present. Evaluated
states count the final MM2 state's `fd-seen` records; many states do not qualify
as output conjunctions.

Depth counts specialization operations, starting from zero: expose an
expression shape, bind a variable, or identify variables. It is not the number
of clauses or fixed constants. For this dataset, three clause shapes and two
connections are needed before any three-clause pattern qualifies, so depths
0–4 have no output examples. The exact rules are described in the
[depth guide](specialization-depth.md).

## Reading the examples

The examples below are selected for understandable structure and changes in
specificity, rather than ranked by support. They are exact emitted patterns,
with line breaks added for readability. `(var N)` denotes a variable; repeated
IDs within one pattern refer to the same value. Different IDs may still receive
equal values.

Support counts satisfying assignments of input facts to the three clauses.
The same fact may fill multiple clauses. Consequently, support is usually
neither the number of people nor the number of distinct, unordered fact triples.
All 59 facts in this dataset use `Inheritance`, so every predicate variable in
the displayed examples happens to bind to `Inheritance`. Their predicate
positions are still variables in the actual patterns.

### Depth 5: broad structural relationships

These examples first appear at depth 5 and are present in the measured
[depth-5 output](../out/mm2-depth-profile-20261023/depth-5.metta).

**Three matching facts about the same person:**

```metta
(expanded-conjunct 3
  (((var 0) (var 1) (var 2))
   ((var 3) (var 1) (var 4))
   ((var 5) (var 1) (var 6)))
  593)
```

The shared subject is `(var 1)`. For example, Abe's `human`, `man`, and
`sodaDrinker` facts can fill the three clauses. Nothing requires three distinct
traits: Abe's `human` fact could also fill every clause. Five people have two
facts each, eleven have three, and four have four. Thus support is
`5 × 2³ + 11 × 3³ + 4 × 4³ = 593`.

**Three matching facts with a common category:**

```metta
(expanded-conjunct 3
  (((var 0) (var 1) (var 2))
   ((var 3) (var 4) (var 2))
   ((var 5) (var 6) (var 2)))
  10859)
```

Here `(var 2)` is the shared category. The pattern can select, for example,
three `human` memberships; the people are not required to be distinct. The
dataset contains 19 `human` memberships and 10 each for `man`, `woman`, `ugly`,
and `sodaDrinker`. Support is `19³ + 4 × 10³ = 10,859`.

For comparison, the most supported depth-5 output merely connects three
clauses through their predicate. Because every fact uses the same predicate,
its support is `59³ = 205,379`. This shows why a high support number alone does
not identify the most informative conjunction.

### Depth 6: a concrete trait or person

These records first appear at depth 6 and are verified in the measured
[depth-6 output](../out/mm2-depth-profile-20261023/depth-6.metta).

**Two matching facts about a person who is a soda drinker:**

```metta
(expanded-conjunct 3
  (((var 0) (var 1) (var 2))
   ((var 3) (var 1) (var 4))
   ((var 5) (var 1) sodaDrinker))
  118)
```

This specializes the first depth-5 example by fixing one category to
`sodaDrinker`. There are ten soda drinkers: six have three facts each and four
have four. Once the soda-drinker clause is selected, the other two clauses
have `3²` or `4²` choices per person. Support is `6 × 3² + 4 × 4² = 118`,
not 118 soda drinkers.

**Two matching category memberships alongside Abe's membership:**

```metta
(expanded-conjunct 3
  (((var 0) (var 1) (var 2))
   ((var 3) (var 4) (var 2))
   ((var 5) Abe (var 2)))
  661)
```

This specializes the common-category example by naming one subject. Abe is a
member of `human`, `man`, `ugly`, and `sodaDrinker`. For each of those categories,
the first two clauses independently select matching membership facts. Support
is `19² + 10² + 10² + 10² = 661`. It does not require two other people besides
Abe.

### Depth 7: two concrete traits or people

These records first appear at depth 7 and are verified in the measured
[depth-7 output](../out/mm2-depth-profile-20261023/depth-7.metta).

**A soda drinker who is also ugly, with one matching property fact:**

```metta
(expanded-conjunct 3
  (((var 0) (var 1) (var 2))
   ((var 3) (var 1) ugly)
   ((var 4) (var 1) sodaDrinker))
  19)
```

This specializes the soda-drinker example by fixing another property to `ugly`.
The shared subject is still `(var 1)`. Allen, Abe, Cason, Davion, and Hessley
have both properties. Allen has three facts and the other four people have
four each, giving `3 + 4 × 4 = 19` choices for the remaining clause. Thus the
support is 19 assignments involving five people. The free property may itself
be `ugly` or `sodaDrinker`.

**A category shared by Abe and Cason, plus a matching membership fact:**

```metta
(expanded-conjunct 3
  (((var 0) (var 1) (var 2))
   ((var 3) Abe (var 2))
   ((var 4) Cason (var 2)))
  49)
```

This specializes the depth-6 Abe example by naming Cason in another subject
slot. Their shared categories are `human`, `man`, `ugly`, and `sodaDrinker`.
The first clause has `19 + 10 + 10 + 10 = 49` matching membership choices.
Its subject may also be Abe or Cason; the pattern does not require a third,
different person.

The two example sequences show what increasing the ceiling buys: structural
sharing at depth 5, one concrete trait or person at depth 6, then two at depth
7. This describes these selected patterns, not a general equation between
depth and the number of constants. Their broader parents remain in the output.

The six exact rows are also saved in
[`selected-examples.metta`](../out/mm2-depth-profile-20261023/selected-examples.metta),
with their first depth and original line numbers. These are selected excerpts,
not replacements for the complete conjunction files.

## Measurement scope and reproducibility

Measurements were started on **2026-10-23 at 01:31:03 UTC**, with one run per
depth in ascending order. The machine has an **Intel Core i7-8650U CPU @
1.90 GHz**, eight logical CPUs, and **15,687,688 KiB RAM** (about 14.96 GiB),
running Linux 7.0.0-38-generic x86_64.

`/usr/bin/time` measures the complete production launcher: input conversion,
MM2 search, final state serialization, completion checks, and extraction of
the emitted conjunction records. It excludes compilation and the benchmark
harness's input copy, hashes, sorting, and comparison of completed outputs.
Peak RSS is the timed command's reported maximum resident memory, not an
estimate of total system memory usage.

These are single samples, with no cache flushing or machine isolation, not
averages or a guarantee for another machine. Small timing differences such as
depth 2 finishing faster than depth 1 should not be interpreted as a search
optimization. All runs use a **900-second MORK search timeout** and a
**10,000,000-step execution ceiling**. The launcher separately applies the same
timeout to input conversion. These execution limits are independent of the
specialization depth. A timed-out or otherwise incomplete run publishes no
completed conjunction file, and the benchmark stops before trying higher
ceilings.

The exact input and runtime hashes are:

```text
Input SHA256:
dc47fafc9827272839df4d846dee6ec0900f0d1b3b2f20b128201a478bb4d634

MORK executable SHA256:
3a10496905b4cfabd9e99a2e4358961535e5638558daa5c6f33ac077ca7dc505
```

Module, launcher, benchmark, and completed output hashes are recorded in
[`sha256.txt`](../out/mm2-depth-profile-20261023/sha256.txt). Machine details and
parameters are recorded in
[`environment.txt`](../out/mm2-depth-profile-20261023/environment.txt). Each
`depth-D.metta.run/` directory preserves the wrapped input, configuration,
execution log, and final MM2 state. Generated artifacts live under the
Git-ignored `out/` directory; this Markdown report retains the measured results
and selected examples in repository documentation.
This is the archived layout. Current runs save only `depth-D.metta` and
`depth-D.metrics.tsv`, combining the parameters and measurements in the latter.

To repeat the series, from the `newminer` directory, choose a new output
directory:

```sh
MM2_TIMEOUT_SECONDS=900 MM2_MAX_STEPS=10000000 \
  scripts/benchmark-depth-mm2.sh \
  ../Pattern-miner-mm2/data/ugly-sodaDrinker.metta \
  3 4 true out/ugly59-depth-repeat 0 1 2 3 4 5 6 7

cat out/ugly59-depth-repeat/depth-6.metrics.tsv
less out/ugly59-depth-repeat/depth-6.metta
```

The benchmark script launches the existing MM2 runner sequentially and records
its measurements. Shell tools count and compare completed output records; they
do not generate, group, or abstract patterns.
