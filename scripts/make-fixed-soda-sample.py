#!/usr/bin/env python3
"""Retain every raw fact for the first N Soda subjects (deterministic A/B input)."""
import argparse
from pathlib import Path
import re

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('input', type=Path)
parser.add_argument('output', type=Path)
parser.add_argument('--subjects', type=int, default=100)
args = parser.parse_args()
if args.subjects < 1:
    parser.error('--subjects must be positive')
selected = set()
facts = []
for line in args.input.read_text().splitlines():
    if not (match := re.fullmatch(r'\(Inheritance (person_\d+) ([^\s()]+)\)', line.strip())):
        continue
    subject = match[1]
    if subject not in selected and len(selected) < args.subjects:
        selected.add(subject)
    if subject in selected:
        facts.append(line.strip())
if len(selected) != args.subjects:
    parser.error('not enough matching subjects')
with args.output.open('x') as out:
    out.write('\n'.join(facts) + '\n')
print(f'{len(facts)} facts for {len(selected)} subjects: {args.output}')
