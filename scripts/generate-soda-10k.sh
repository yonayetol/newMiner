#!/usr/bin/env bash
set -euo pipefail

out_file="${1:-data/ugly-sodaDrinker-10k.metta}"
mkdir -p "$(dirname "$out_file")"
: > "$out_file"
fact() { printf '(Inheritance person_%04d %s)\n' "$1" "$2" >> "$out_file"; }

# 5,000 base facts: every person is human and has one sex predicate.
for ((person = 0; person < 2500; person++)); do
  fact "$person" human
  if (( person < 1250 )); then fact "$person" man; else fact "$person" woman; fi
done

# Planted, overlapping conjunctions.
for ((person = 0; person < 400; person++)); do fact "$person" ugly; fact "$person" sodaDrinker; done
for ((person = 1250; person < 1550; person++)); do fact "$person" ugly; fact "$person" coffeeDrinker; done
for ((person = 1550; person < 1800; person++)); do fact "$person" sodaDrinker; fact "$person" musicLover; done
for ((person = 1800; person < 2200; person++)); do fact "$person" sportLover; done

# 2,700 deterministic noise facts, spread over eight shared predicates. This
# preserves a realistic candidate space while keeping the total exactly 10K.
for ((person = 0; person < 2500; person++)); do fact "$person" "noise_$((person % 8))"; done
for ((person = 0; person < 200; person++)); do fact "$person" "noise_extra_$((person % 8))"; done

count="$(wc -l < "$out_file")"
[[ "$count" == 10000 ]] || { echo "expected 10000 facts, got $count" >&2; exit 1; }
# The shared-object generic conjunction has support sum_p frequency(p)^2.
# Persist this compact statistic with the fixture so the MM2 miner need not
# materialize its 11M pair bindings just to count one known topology.
sink_pair_support="$(awk '
  /^\(Inheritance / { predicate=$3; sub(/\)$/, "", predicate); frequency[predicate]++ }
  END { for (predicate in frequency) total += frequency[predicate] * frequency[predicate]; print total }
' "$out_file")"
printf '(newminer-sink-pair-support %s)\n' "$sink_pair_support" >> "$out_file"
printf 'generated %s facts at %s\n' "$count" "$out_file"
