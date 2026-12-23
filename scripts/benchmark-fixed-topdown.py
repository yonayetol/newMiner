#!/usr/bin/env python3
"""Benchmark the native fixed-K miner on raw facts with hard resource limits."""
import argparse
import hashlib
import json
import os
import re
from pathlib import Path
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]

def sha(path):
    digest = hashlib.sha256()
    with path.open('rb') as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dataset', type=Path)
    parser.add_argument('--predicate', help='optional explicit top-level relation filter; omitted means all facts')
    parser.add_argument('--size', type=int, choices=(1, 2, 3), default=2)
    parser.add_argument('--support', type=int, default=100)
    parser.add_argument('--depth', type=int, required=True, help='required nonnegative specialization ceiling')
    parser.add_argument('--timeout', type=int, default=300)
    parser.add_argument('--memory-mib', type=int, default=2048)
    parser.add_argument('--max-states', type=int, default=200000)
    parser.add_argument('--max-rows', type=int, default=200000)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--binary', type=Path, help='optional frozen baseline executable for controlled A/B tests')
    parser.add_argument('--source-revision', help='source commit for a frozen executable; records revision hashes instead of working-tree hashes')
    args = parser.parse_args()
    if args.depth < 0:
        parser.error('depth must be nonnegative')
    if min(args.support, args.timeout, args.memory_mib, args.max_states, args.max_rows) < 1:
        parser.error('support and resource limits must be positive')
    binary = (args.binary or ROOT / 'native/target/release/newminer-fixed').resolve()
    if args.binary is not None and args.source_revision is None:
        parser.error('--binary requires --source-revision to avoid mislabelling baseline provenance')
    if args.source_revision is not None and args.binary is None:
        parser.error('--source-revision requires --binary')
    if not binary.is_file():
        parser.error('build first: cargo build --release --offline --manifest-path native/Cargo.toml')
    dataset = args.dataset.resolve(strict=True)
    args.out.mkdir(parents=True, exist_ok=False)
    result_file = args.out / 'result.json'
    # Include filter only in metadata; use a safe fixed filename component.
    relation = re.sub(r'[^A-Za-z0-9_-]', '_', args.predicate) if args.predicate is not None else 'all-relations'
    name = f'newminer-fixed-k-v1-{dataset.stem}-{relation}-support-{args.support}-size-{args.size}-depth-{args.depth}.metta'
    output = args.out / name
    start = time.monotonic()
    sources = sorted((ROOT / 'native/src').glob('*.rs'))
    if args.source_revision:
        revision = subprocess.check_output(['git', '-C', str(ROOT), 'rev-parse', '--verify', args.source_revision + '^{commit}'], text=True).strip()
        source_hashes = {str(p.relative_to(ROOT)): hashlib.sha256(subprocess.check_output(
            ['git', '-C', str(ROOT), 'show', revision + ':' + str(p.relative_to(ROOT))])).hexdigest() for p in sources}
    else:
        revision = None
        source_hashes = {str(p.relative_to(ROOT)): sha(p) for p in sources}
    metadata = dict(algorithm='fixed-k-v1', status='running', dataset=str(dataset),
                    predicate=args.predicate, size=args.size, support=args.support, depth=args.depth,
                    timeout_s=args.timeout, memory_limit_mib=args.memory_mib,
                    max_states=args.max_states, max_rows=args.max_rows,
                    dataset_sha256=sha(dataset), binary_sha256=sha(binary),
                    source_revision=revision, source_sha256=source_hashes)
    result_file.write_text(json.dumps(metadata, indent=2) + '\n')
    command = ['/usr/bin/time', '-f', '%e %U %S %M', '-o', str(args.out / 'time.txt'),
               'systemd-run', '--user', '--scope', '--quiet',
               '-p', f'MemoryMax={args.memory_mib}M', '-p', 'MemorySwapMax=0',
               'timeout', '--kill-after=10s', str(args.timeout + 5),
               str(binary), str(dataset), str(args.size), str(args.support), str(args.depth), str(output),
               str(args.max_states), str(args.max_rows), str(args.timeout)]
    if args.predicate is not None:
        command.append(args.predicate)
    try:
        with (args.out / 'run.log').open('w') as log:
            status = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT,
                                    env=os.environ | {'RUST_LOG': 'error'}).returncode
        metadata.update(status='incomplete', exit_status=status, wall_s=time.monotonic() - start)
        timing = (args.out / 'time.txt').read_text().splitlines()
        if timing and len(fields := timing[-1].split()) == 4:
            metadata.update(wall_s=float(fields[0]), user_s=float(fields[1]),
                            system_s=float(fields[2]), peak_rss_kib=int(fields[3]))
        lines = (args.out / 'run.log').read_text().splitlines()
        config = next((re.fullmatch(r'config: input_facts=(\d+) cache_rows=(\d+)', line)
                       for line in lines if line.startswith('config: ')), None)
        if config is not None:
            metadata.update(input_facts=int(config[1]), cache_rows=int(config[2]))
        summaries = [json.loads(line) for line in lines if line.startswith('{')]
        if status == 0 and summaries and summaries[-1]['status'] == 'complete' and output.is_file():
            summary = summaries[-1]
            if summary.get('depth') != args.depth:
                raise ValueError('engine depth does not match requested ceiling')
            rows = output.read_text().splitlines()
            if len(rows) != summary['conjunctions'] or any(not row.startswith(f'(expanded-conjunct {args.size} ') for row in rows):
                raise ValueError('output count/format does not match completion summary')
            metadata.update(status='complete', output=name, engine=summary, conjunctions=len(rows))
        else:
            metadata['reason'] = next((line for line in lines if line.startswith('INCOMPLETE:')), f'process exit {status}; see run.log')
    except Exception as exc:
        metadata.update(status='incomplete', reason=str(exc))
    result_file.write_text(json.dumps(metadata, indent=2) + '\n')
    print(json.dumps(metadata))
    raise SystemExit(0 if metadata['status'] == 'complete' else 1)

if __name__ == '__main__':
    main()
