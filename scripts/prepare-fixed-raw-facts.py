#!/usr/bin/env python3
"""Extract one-line (FACT <raw fact>) records for the fixed-K native miner."""
import argparse
import hashlib
import json
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('source', type=Path)
parser.add_argument('output', type=Path)
args = parser.parse_args()

source = args.source.resolve(strict=True)
lines = source.read_text().splitlines()
facts = [line.strip()[6:-1] for line in lines
         if line.strip().startswith('(FACT (') and line.strip().endswith(')')]
if not facts or any(not fact.startswith('(') or not fact.endswith(')') for fact in facts):
    parser.error('no valid one-line FACT records found')
unmatched = [line for line in lines if line.strip().startswith('(FACT ')
             and not line.strip().endswith(')')]
if unmatched:
    parser.error(f'{len(unmatched)} FACT records span multiple lines')

raw = ('\n'.join(facts) + '\n').encode()
args.output.parent.mkdir(parents=True, exist_ok=True)
with args.output.open('xb') as target:
    target.write(raw)
metadata = {
    'source': str(source),
    'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
    'output': str(args.output.resolve()),
    'output_sha256': hashlib.sha256(raw).hexdigest(),
    'facts': len(facts),
    'excluded_non_fact_lines': len(lines) - len(facts),
}
args.output.with_suffix('.json').write_text(json.dumps(metadata, indent=2) + '\n')
print(json.dumps(metadata))
