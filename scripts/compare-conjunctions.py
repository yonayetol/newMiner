#!/usr/bin/env python3
"""Compare support-labelled conjunction sets modulo alpha-renaming/clause order."""
import itertools
import json
import re
import sys
from pathlib import Path

def parse(line):
    tokens = iter(re.findall(r'\(|\)|[^\s()]+', line))
    def term(token):
        if token != '(':
            return token
        items = []
        for token in tokens:
            if token == ')':
                return tuple(items)
            items.append(term(token))
        raise ValueError("unbalanced expression")
    return term(next(tokens))

def canonical(clauses):
    def encode(order):
        labels = {}
        def visit(t):
            if isinstance(t, tuple):
                if len(t) == 2 and t[0] == 'var':
                    return ('var', str(labels.setdefault(t[1], len(labels))))
                return tuple(visit(x) for x in t)
            return t
        return repr(tuple(visit(c) for c in order))
    return min(encode(order) for order in itertools.permutations(clauses))

def read(path):
    out = {}
    for line in Path(path).read_text().splitlines():
        if line.startswith('(expanded-conjunct '):
            _, size, clauses, support = parse(line)
            key = (size, canonical(clauses))
            if key in out and out[key][0] != support:
                raise ValueError('conflicting support for equivalent patterns')
            out[key] = (support, line)
    return out

def compare(left, right):
    old, new = read(left), read(right)
    return dict(reference=len(old), newminer=len(new),
                missing=[old[k][1] for k in sorted(old.keys()-new.keys())],
                extra=[new[k][1] for k in sorted(new.keys()-old.keys())],
                support_mismatches=[(old[k][1], new[k][1]) for k in sorted(old.keys() & new.keys()) if old[k][0] != new[k][0]])

if __name__ == '__main__':
    print(json.dumps(compare(*sys.argv[1:]), indent=2))
