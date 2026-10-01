#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mork_bin="${MORK_BIN:-$root/../MORK/target/release/mork}"
data_file="$root/data/ugly-sodaDrinker-10k.metta"
out_dir="${OUT_DIR:-$root/out/comparison}"
timeout_seconds="${TIMEOUT_SECONDS:-60}"

"$root/scripts/generate-soda-10k.sh" "$data_file"
mkdir -p "$out_dir"

echo 'RUN newminer'
new_start="$(date +%s)"
"$mork_bin" run "$root/experiments/soda-10k-run.metta" "$out_dir/newminer.out.metta" \
  --aux-path "$data_file" --aux-path "$root/src/newminer.metta" \
  --steps 1000000 --instrumentation 0 >/dev/null
new_elapsed="$(( $(date +%s) - new_start ))"
new_count="$(rg -c '^\(newminer-compressive ' "$out_dir/newminer.out.metta" || true)"

echo 'RUN freq-miner baseline'
freq_start="$(date +%s)"
set +e
timeout "${timeout_seconds}s" "$mork_bin" run "$root/experiments/freq-miner-soda-10k-run.metta" "$out_dir/freq-miner.out.metta" \
  --aux-path "$data_file" \
  --aux-path "$root/../Pattern-miner-mm2/src/common-utils/utils.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/components/candidate-patterns.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/components/iterative-miner.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/components/conjunction-expansion-triplet.metta" \
  --aux-path "$root/../Pattern-miner-mm2/src/freq/frequent-pattern-miner.metta" \
  --steps 1000000 --instrumentation 0 >/dev/null
freq_status="$?"
set -e
freq_elapsed="$(( $(date +%s) - freq_start ))"

printf 'newminer: %ss; %s positive-utility candidates\n' "$new_elapsed" "$new_count"
if [[ "$freq_status" == 0 ]]; then
  freq_count="$(rg -c '^\(expanded-conjunct ' "$out_dir/freq-miner.out.metta" || true)"
  printf 'freq-miner: %ss; %s size-3 conjunctions\n' "$freq_elapsed" "$freq_count"
else
  printf 'freq-miner: did not complete within %ss (exit %s)\n' "$timeout_seconds" "$freq_status"
fi
