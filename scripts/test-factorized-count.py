#!/usr/bin/env python3
"""Compare indexed/grouped counting and streaming with a ground-fact oracle."""
import itertools
import os
from pathlib import Path
import random
import subprocess
import tempfile

from importlib.util import spec_from_file_location, module_from_spec

spec = spec_from_file_location('support_order', Path(__file__).with_name('check-support-order.py'))
parser = module_from_spec(spec)
spec.loader.exec_module(parser)


def emit(term):
    return '(' + ' '.join(map(emit, term)) + ')' if isinstance(term, tuple) else str(term)


def match(pattern, fact, bindings):
    if isinstance(pattern, str) and pattern.startswith('$'):
        if pattern in bindings:
            return bindings[pattern] == fact
        bindings[pattern] = fact
        return True
    if isinstance(pattern, tuple):
        return (isinstance(fact, tuple) and len(pattern) == len(fact)
                and all(match(p, f, bindings) for p, f in zip(pattern, fact)))
    return pattern == fact


def count(query, facts):
    assignments = [{}]
    for clause in query:
        matches = []
        for binding in assignments:
            for fact in facts:
                candidate = binding.copy()
                if match(clause, fact, candidate):
                    matches.append(candidate)
        assignments = matches
    return len(assignments)


def main():
    root = Path(__file__).resolve().parents[1]
    binary = os.environ.get('MORK_BIN', str(root.parent / 'MORK/target/release/mork'))
    rng = random.Random(1211)
    facts = {'a', 'b', 'c', ('Wrap', 'a'), ('Wrap', ('R', 'a', 'b'))}
    facts |= {(p, a, b) for p in ('R', 'S') for a in ('a', 'b', 'c')
              for b in ('a', 'b', 'c') if rng.random() < .7}
    clauses = ['$x', '$y', ('R', '$x', '$y'), ('R', '$y', '$x'),
               ('R', '$z', '$x'), ('R', '$x', '$x'), ('S', '$x', '$y'),
               ('R', 'a', '$x'), ('R', '$x', 'b'), ('$p', '$x', '$y'),
               ('Wrap', '$x'), ('Wrap', ('R', '$x', '$y')),
               ('Missing', '$x'), ('R', 'a', 'b'), ('Missing', 'a')]
    queries = [(), *((c,) for c in clauses)]
    for _ in range(65):
        query = tuple(rng.choice(clauses) for _ in range(rng.choice((2, 3))))
        queries.extend(sorted(set(itertools.permutations(query)), key=repr))
    expected = {str(i): count(query, facts) for i, query in enumerate(queries)}
    lines = [emit(('FACT', f)) for f in sorted(facts, key=repr)]
    # Metadata and a different fact arity must never leak into prefix scans.
    lines.extend(emit(('fd-seen', str(i), ('R', 'a', 'b'))) for i in range(1000))
    lines.append('(FACT extra wrong-arity)')
    for i, query in enumerate(queries):
        body = emit((',', *(('FACT', c) for c in query)))
        lines.extend([
            f'(stream-result {i} 0)',
            f'(exec (10 {i}) {body} (O (count-factorized (group-result {i} $n) $n)))',
            f'(exec (20 {i}) {body} (O (count-fast (stream-result {i} $n) $n) (- (stream-result {i} 0))))',
        ])
    with tempfile.TemporaryDirectory(prefix='mm2-factorized-') as tmp:
        tmp = Path(tmp)
        source, output = tmp / 'input.metta', tmp / 'output.metta'
        source.write_text('\n'.join(lines) + '\n')
        result = subprocess.run([binary, 'run', str(source), str(output), '--steps', '10000',
                                 '--instrumentation', '0'], capture_output=True, text=True,
                                timeout=60, env={**os.environ, 'RUST_LOG': 'error'})
        assert result.returncode == 0, result.stderr
        assert 'pure] err' not in result.stderr, result.stderr
        atoms = parser.parse(output.read_text())
        for label in ('group-result', 'stream-result'):
            actual = {a[1]: int(a[2]) for a in atoms if a[0] == label}
            assert actual == expected, (label, [(k, expected[k], actual.get(k))
                                               for k in expected if actual.get(k) != expected[k]])
            assert len([a for a in atoms if a[0] == label]) == len(expected)
        assert not any(a[0] == 'exec' for a in atoms)
        # Prefix seeking must fall back when stored variables can match a fixed
        # term, including a fully ground clause and constants after a query var.
        nonground_queries = [
            '(, (FACT (P $x)) (FACT (Q a)))',
            '(, (FACT (Q a)) (FACT (P $x)))',
            '(, (FACT (Q a)))',
            '(, (FACT (R $x a)))',
            '(, (FACT (Nest (Inner a))))',
            '(, (FACT (Pair a b)))',
            '(, (FACT (Pair a a)))',
        ]
        fallback = ['(FACT (P $z))', '(FACT (Q $w))', '(FACT (R a $v))',
                    '(FACT (Nest $v))', '(FACT (Pair $t $t))']
        for i, body in enumerate(nonground_queries):
            fallback.extend([
                f'(stream-result {i} 0)',
                f'(exec (10 {i}) {body} (O (count-factorized (group-result {i} $n) $n)))',
                f'(exec (20 {i}) {body} (O (count-fast (stream-result {i} $n) $n) (- (stream-result {i} 0))))',
            ])
        source.write_text('\n'.join(fallback) + '\n')
        result = subprocess.run([binary, 'run', str(source), str(output), '--steps', '1000',
                                 '--instrumentation', '0'], capture_output=True, text=True,
                                timeout=30, env={**os.environ, 'RUST_LOG': 'error'})
        assert result.returncode == 0, result.stderr
        atoms = parser.parse(output.read_text())
        grouped = {a[1]: int(a[2]) for a in atoms if a[0] == 'group-result'}
        streamed = {a[1]: int(a[2]) for a in atoms if a[0] == 'stream-result'}
        assert len(grouped) == len(nonground_queries)
        assert grouped == streamed, (grouped, streamed)
        assert grouped['0'] == grouped['1'] == grouped['2'] == 1
        assert grouped['5'] == 0
    print(f'PASS factorized counter: {len(queries)} oracle/streaming comparisons')
    print('PASS stored-variable fallback: 7 comparisons with normal unification')


if __name__ == '__main__':
    main()
