#!/usr/bin/env bash
# Sequential measurements of the actual MM2 miner. No pattern postprocessing.
set -euo pipefail

if (( $# < 6 )); then
  echo 'Usage: benchmark-depth-mm2.sh DATA SIZE SUPPORT ALLOW_VARIABLE_PREDICATES OUT_DIR DEPTH [DEPTH ...]' >&2
  exit 2
fi
data=$1
size=$2
support=$3
allow_variable_predicates=$4
out=$5
shift 5
[[ $allow_variable_predicates == true || $allow_variable_predicates == false ]] || {
  echo 'allow-variable-predicates must be true or false' >&2; exit 2;
}
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
[[ -r $data && -f $data ]] || { echo "Unreadable dataset: $data" >&2; exit 2; }
[[ ! -e $out ]] || { echo "Output directory already exists: $out" >&2; exit 2; }
previous_depth=-1
for depth in "$@"; do
  # Keep numeric shell comparisons within signed integer range.
  [[ $depth =~ ^(0|[1-9][0-9]*)$ && ${#depth} -le 18 ]] || {
    echo "Invalid depth: $depth" >&2; exit 2;
  }
  (( depth > previous_depth )) || { echo 'Depths must increase strictly.' >&2; exit 2; }
  previous_depth=$depth
done
mkdir -p -- "$out"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/newminer-depth-benchmark.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
previous_sorted=
for depth in "$@"; do
  output="$out/depth-$depth.metta"
  if ! "$root/scripts/run-fixed-depth-mm2.sh" "$data" "$size" "$support" "$depth" "$allow_variable_predicates" "$output"; then
    echo 'Stopped after an incomplete run; deeper ceilings were not measured.' >&2
    exit 1
  fi
  LC_ALL=C sort "$output" > "$scratch/current.metta"
  if [[ -n $previous_sorted ]]; then
    LC_ALL=C comm -23 "$previous_sorted" "$scratch/current.metta" > "$scratch/missing.metta"
    [[ ! -s "$scratch/missing.metta" ]] || {
      echo "Earlier outputs or their supports missing at depth $depth" >&2
      exit 1
    }
  fi
  mv -- "$scratch/current.metta" "$scratch/previous.metta"
  previous_sorted="$scratch/previous.metta"
done
