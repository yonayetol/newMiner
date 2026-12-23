#!/usr/bin/env python3
"""Verify execution order against cached exact supports, including stable ties."""
import collections
import re
import sys
from pathlib import Path


def parse(text):
    stack, roots = [], []
    for token in re.findall(r'\(|\)|[^\s()]+', text):
        if token == '(':
            stack.append([])
        elif token == ')':
            item = tuple(stack.pop())
            (stack[-1] if stack else roots).append(item)
        else:
            stack[-1].append(token)
    assert not stack
    return roots


def variables(term):
    if isinstance(term, str):
        return set()
    if len(term) == 2 and term[0] == 'var':
        return {term}
    return set().union(*(variables(child) for child in term))


if __name__ == '__main__':
    atoms = parse(Path(sys.argv[1]).read_text())
    supports = {a[1]: int(a[2]) for a in atoms if a[0] == 'fds-clause-support'}
    observed = [a for a in atoms if a[0] == 'observed-order' and len(a[1]) > 1]
    assert observed, 'no multi-clause execution plans observed'
    changed = bridged = False
    for _, key, order in observed:
        assert collections.Counter(key) == collections.Counter(order), (key, order)
        ranked = sorted(key, key=supports.__getitem__)
        if len(ranked) == 3 and not variables(ranked[0]) & variables(ranked[1]):
            ranked[1], ranked[2] = ranked[2], ranked[1]
            bridged = True
        expected = tuple(ranked)
        assert order == expected, (key, order, expected)
        changed |= key != order
    assert bridged, 'no disjoint endpoint pair exercised'
    assert changed, 'fixture did not exercise reordering'
    assert not any(a[0] in ('fds-ordered', 'fds-clause-need', 'fds-clause-query', 'exec')
                   for a in atoms), 'unfinished planning work'
    print(f'PASS support order: {len(observed)} plans, connected ordering and stable ties')
