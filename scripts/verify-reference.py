#!/usr/bin/env python3
"""Compare a completed generic run with current normal-miner public results.

This is a correctness check, not a replacement for the recorded server timings.
"""
import argparse
import importlib.util
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('comparison', ROOT / 'scripts/compare-conjunctions.py')
comparison = importlib.util.module_from_spec(spec)
spec.loader.exec_module(comparison)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run', type=Path, help='completed benchmark-generic output directory')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--timeout', type=int, default=300)
    args = parser.parse_args()
    metadata = json.loads((args.run / 'result.json').read_text())
    args.out.mkdir(parents=True, exist_ok=False)
    facts = (args.run / 'facts.metta').read_text().splitlines()
    (args.out / 'raw.metta').write_text(''.join(line[6:-1] + '\n' for line in facts))
    predicate, support, size = metadata['predicate'], metadata['min_support'], metadata['max_size']
    entry = args.out / 'run.metta'
    entry.write_text(f'''(INPUT MIN-SUPPORT {support})
(INPUT MAX-SIZE {size})
(INPUT SUPPORT-MODE cached)
(INPUT DB db)
(run-frequent-pattern-miner reference ({predicate} $x $y))
(exec (freq f001 start)
  (, (DEF frequent-pattern-miner-fn $p $t))
  (O (+ (exec (freq f002 mine) $p $t))))
''')
    full = args.out / 'full.out.metta'
    cmd = [str(ROOT.parent / 'MORK/target/release/mork'), 'run', str(entry), str(full)]
    normal = ROOT.parent / 'Pattern-miner-mm2/src'
    for aux in (args.out / 'raw.metta', args.run / 'facts.metta',
                normal / 'common-utils/utils.metta', normal / 'freq/components/candidate-patterns.metta',
                normal / 'freq/components/iterative-miner.metta',
                normal / 'freq/components/conjunction-expansion-triplet.metta',
                normal / 'freq/frequent-pattern-miner.metta'):
        cmd += ['--aux-path', str(aux)]
    cmd += ['--steps', '10000000', '--instrumentation', '0']
    with (args.out / 'run.log').open('w') as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT,
                       timeout=args.timeout, check=True)
    if 'executing 10000000 steps' in (args.out / 'run.log').read_text():
        raise SystemExit('Reference hit step limit')
    public = args.out / ('existing-' + metadata['output'].removeprefix('newminer-')
                        .removesuffix('-generic.metta') + '.metta')
    public.write_text('\n'.join(sorted(line for line in full.read_text().splitlines()
                                      if line.startswith('(expanded-conjunct '))) + '\n')
    result = comparison.compare(public, args.run / metadata['output'])
    if not result['reference']:
        raise SystemExit('Reference emitted no conjunctions; comparison is inconclusive')
    result['reference_raw_count'] = len(public.read_text().splitlines())
    (args.out / 'comparison.json').write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result, indent=2))
    if result['missing'] or result['support_mismatches']:
        raise SystemExit(1)

if __name__ == '__main__':
    main()
