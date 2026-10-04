#!/usr/bin/env python3
"""Run generic benchmarks sequentially and retain successful public outputs."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
CASES = [
    ('edges-gene-regulates-gene-10k', 'regulates', 100, 2),
    ('edges-gene-regulates-gene-10k', 'regulates', 100, 3),
    ('FREQ-10K', 'regulates', 100, 2),
    ('galaxy', 'FEEDS_INTO', 10, 2),
    ('edges-gene-regulates-gene-100k', 'regulates', 100, 2),
    ('ugly-sodaDrinker-10k', 'Inheritance', 100, 2),
    ('galaxy', 'FEEDS_INTO', 5, 3),
    ('edges-gene-regulates-gene-10k', 'regulates', 50, 2),
    ('edges-gene-regulates-gene-10k', 'regulates', 200, 2),
]

def failure_measurement(output, timeout):
    """Retain resource use even when timeout stops the miner before export."""
    result = dict(timeout_s=timeout)
    timing = output / 'time.txt'
    if timing.exists():
        text = timing.read_text()
        code = re.search(r'non-zero status (\d+)', text)
        if code:
            result['exit_status'] = int(code[1])
            result['reason'] = 'timeout' if code[1] == '124' else 'process failure'
        values = text.splitlines()[-1].split() if text.strip() else []
        if len(values) == 4:
            result.update(wall_s=float(values[0]), user_s=float(values[1]),
                          system_s=float(values[2]), peak_rss_kib=int(values[3]))
    return result

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--archive', type=Path, required=True)
    parser.add_argument('--timeout', type=int, default=600)
    parser.add_argument('--memory-mib', type=int, default=2048)
    parser.add_argument('--retry-from', type=Path,
                        help='Retry only incomplete cases in a previous measurements.json')
    args = parser.parse_args()
    cases = CASES
    if args.retry_from:
        previous = json.loads(args.retry_from.read_text())
        cases = list(dict.fromkeys(
            (Path(row['dataset']).stem, row['predicate'],
             row['min_support'], row['max_size'])
            for row in previous if row['status'] != 'complete'))
        if any(case not in CASES for case in cases):
            parser.error('Retry manifest contains an unknown benchmark case')
    if args.timeout <= 0 or args.memory_mib <= 0:
        parser.error('--timeout and --memory-mib must be positive')
    args.out.mkdir(parents=True, exist_ok=False)
    args.archive.mkdir(parents=True, exist_ok=False)
    results = []
    (args.archive / 'measurements.json').write_text('[]\n')
    for dataset, predicate, support, size in cases:
        case = f'{dataset}-{predicate}-support-{support}-size-{size}'
        print(f'RUN {case}', flush=True)
        output = args.out / case
        status = subprocess.run([
            sys.executable, str(ROOT / 'scripts/benchmark-generic.py'),
            str(ROOT / 'data' / f'{dataset}.metta'), predicate,
            '--support', str(support), '--size', str(size),
            '--timeout', str(args.timeout), '--memory-mib', str(args.memory_mib),
            '--out', str(output)]).returncode
        if status:
            row = dict(dataset=dataset, predicate=predicate, min_support=support,
                       max_size=size, status='incomplete', log=str(output / 'run.log'))
            row.update(failure_measurement(output, args.timeout))
            row['memory_limit_mib'] = args.memory_mib
        else:
            row = json.loads((output / 'result.json').read_text())
            row['status'] = 'complete'
            shutil.copyfile(output / row['output'], args.archive / row['output'])
        results.append(row)
        (args.archive / 'measurements.json').write_text(json.dumps(results, indent=2) + '\n')
    print(f'Results: {args.archive / "measurements.json"}', flush=True)

if __name__ == '__main__':
    main()
