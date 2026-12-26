#!/usr/bin/env python3
"""Independent exact checks for the K > 3 MM2 path."""
import itertools
import os
import random
import runpy
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
MORK = Path(os.environ.get('MORK_BIN', ROOT.parent / 'MORK/target/release/mork')).resolve()
parse = runpy.run_path(str(ROOT / 'scripts/check-support-order.py'))['parse']


def emit(term):
    if isinstance(term, tuple):
        return '(' + ' '.join(map(emit, term)) + ')'
    return str(term)


def encoded(term):
    """MORK byte order for the fixture's small tuples and ASCII symbols."""
    if isinstance(term, tuple):
        return bytes([len(term)]) + b''.join(map(encoded, term))
    return bytes([192 + len(term)]) + term.encode()


def var(n):
    return ('var', str(n))


def normalize(pattern):
    labels = {}

    def visit(x):
        if isinstance(x, str):
            return x
        if len(x) == 2 and x[0] == 'var':
            return labels.setdefault(x, var(len(labels)))
        return tuple(map(visit, x))

    return visit(pattern)


def minimum(pattern):
    return min(map(normalize, itertools.permutations(pattern)), key=encoded)


def run(tmp, name, source, modules):
    src, state = tmp / (name + '.metta'), tmp / (name + '-state.metta')
    src.write_text(source)
    cmd = [MORK, 'run', src, state, '--steps', '100000', '--instrumentation', '0']
    for module in modules:
        cmd += ['--aux-path', ROOT / 'src' / (module + '.metta')]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=120,
                            env={**os.environ, 'RUST_LOG': 'error'})
    assert not result.returncode and 'pure] err' not in result.stderr, result.stderr
    records = parse(state.read_text())
    for row in records:
        assert row[0] not in ('exec', 'fixed-depth-error', 'wg', 'wp', 'wide-need', 'wide-ready'), row
        assert not isinstance(row[0], str) or not row[0].startswith('kc-'), row
    return records


def check_canonical(tmp):
    cycle = tuple(('R', var(i), var((i + 1) % 4)) for i in range(4))
    cases = list(itertools.permutations(cycle))
    rng = random.Random(298)
    clauses = [('R', var(i), var(j)) for i in range(5) for j in range(5)]
    clauses += [(var(i), ('nested', var(j))) for i in range(3) for j in range(3)]
    cases.extend(tuple(rng.sample(clauses, k)) for k in (4, 5, 6) for _ in range(4))
    expected = {str(i): minimum(p) for i, p in enumerate(cases)}
    # 12! possible orders collapse by symmetry. Never enumerate these in Python.
    key = str(len(cases))
    expected[key] = tuple(var(i) for i in range(12))
    cases.append(tuple(reversed(expected[key])))
    lines = [emit(('fd-canonicalize', str(i), case)) for i, case in enumerate(cases)]
    lines.append('(fd-canonicalize duplicate ((R a) (S b) (T c) (R a)))')
    lines.append('''(exec (fd u100 a010) (, ((fd-canonical-batch u100) $p $t))
      (O (+ (exec (fd u100 a020) $p $t))))''')
    rows = run(tmp, 'canonical', '\n'.join(lines), ['fixed-depth-wide-canonical'])
    got = [r for r in rows if r[0] == 'fd-canonical']
    assert len(got) == len(expected) and {r[1] for r in got} == set(expected)
    for _, ident, actual in got:
        assert actual == expected[ident], (ident, actual, expected[ident])
    print('PASS prefix search, exhaustive permutation oracle, alpha symmetry and duplicates')


def check_support(tmp):
    source = '''(FACT (R a a))
(FACT (R a b))
(FACT (R b a))
(FACT (S a))
(FACT (S b))
(fd-work 1 ((R (var 0) (var 1)) (S (var 0)) (R (var 2) (var 3)) (S (var 2))))
(fd-work 2 ((S (var 0)) (R (var 0) (var 1)) (R (var 1) (var 2)) (S (var 2))))
(fd-work 3 ((S (var 0)) (S (var 1)) (S (var 2)) (S (var 3)) (S (var 4))))
(fd-work 4 ((Missing (var 0)) (S (var 1)) (S (var 2)) (S (var 3))))
(fd-work 5 ((R (var 0) (var 0)) (R (var 0) (var 1)) (S (var 1)) (S (var 0))))
(fd-config 4 1 2)
(exec (fd s010 test) (, (fd-work 1 $p)) (O (+ (fd-grow 1 $p))))
(kw round s162 (, (wg $p apart ($a $b))) (O (+ (across $a $b))))
(kw plan p049 (, (wp $key order $ordered)) (O (+ (plan $key $ordered))))
(exec (fd c001 test) (, (DEF fd-count-fn $p $t)) (O (+ (exec (fd c030 count) $p $t))))
'''
    # Above the i64 threshold range, a late empty factor must still win.
    slots = tuple(var(i) for i in range(30))
    source += emit(('fd-work', '6', slots)) + '\n'
    source += emit(('fd-work', '7', slots + (('Missing', var(30)),))) + '\n'
    rows = run(tmp, 'support', source, ['fixed-depth-wide'])
    counts = sorted((r[1], int(r[3])) for r in rows if r[0] == 'fd-support')
    assert counts == [('1', 9), ('2', 5), ('3', 32), ('4', 0), ('5', 2),
                      ('6', 2**63 - 1), ('7', 0)], counts
    assert {r[1] for r in rows if r[0] == 'fd-connected'} == {'2', '5'}
    # The two endpoint predicates are cheapest but disconnected. A bridge
    # must be selected before the opposite endpoint.
    a, b, c = var(0), var(1), var(2)
    left, right = [('R', a, b), ('S', a)], [('R', c, var(3)), ('S', c)]
    bridges = {(x, y) for x in left for y in right}
    assert {r[1:] for r in rows if r[0] == 'across'} == bridges | {(y, x) for x, y in bridges}
    chain = (',', *(('FACT', term) for term in
                    [('S', a), ('R', a, b), ('R', b, c), ('S', c)]))
    assert ('plan', chain, chain) in rows
    assert not any(r[0] == 'plan' and 'Missing' in emit(r) for r in rows)
    # Both widths use the common classifier. Even a flat wide input must
    # leave the K<=3 connected-growth shortcut disabled.
    for name, fact, flat in [('flat', '(R a b)', True), ('nested', '(R (S x))', False)]:
        probe = f"""(fd-config 4 1 7) (fd-predicate-mode false) (FACT {fact})
(exec (fd a040 test) (, (DEF fd-data-shapes-fn $p $t)) (O (+ (exec (fd a041 shapes) $p $t))))"""
        state = run(tmp, name, probe, ['fixed-depth', 'fixed-depth-wide'])
        assert (('fd-flat-data', 'true') in state) == flat
        assert ('fd-flat-small',) not in state
    print('PASS disjoint pairs, chains, zero, repeated variables and exact products')


def trees():
    # At depth 7, four binary clauses require four shapes and three bridges.
    # All structures are orientations of a tree on five variables.
    patterns = {()}
    for i in range(1, 5):
        patterns = {minimum(t + (('R', var(a), var(b)),))
                    for t in patterns for j in range(i) for a, b in ((i, j), (j, i))}
    assert len(patterns) == 27
    for pattern in patterns:
        # Every neighbor must witness the candidate with the shared endpoint
        # fixed. For binary edges this requires the same argument position.
        for edge in pattern:
            _, a, b = edge
            other = set(pattern) - {edge}
            if (any(x == a for _, x, y in other) and any(y == b for _, x, y in other)
                    and all(x != b and y != a for _, x, y in other)):
                break
        else:
            yield pattern


def mine(tmp, name, data, k, threshold, depth, variable=False):
    src, out = tmp / (name + '-data.metta'), tmp / (name + '.metta')
    src.write_text(data)
    cmd = [ROOT / 'scripts/run-fixed-depth-mm2.sh', src, str(k), str(threshold), str(depth),
           str(variable).lower(), out]
    subprocess.run(cmd, env={**os.environ, 'MORK_BIN': str(MORK)}, check=True,
                   stdout=subprocess.DEVNULL, timeout=180)
    return set(parse(out.read_text()))


def main():
    with TemporaryDirectory(prefix='wide-miner-') as temp:
        tmp = Path(temp)
        check_canonical(tmp)
        check_support(tmp)
        actual = mine(tmp, 'trees', '(R a a)\n', 4, 1, 7)
        expected = {('expanded-conjunct', '4', t, '1') for t in trees()}
        assert len(expected) == 21 and actual == expected, (expected - actual, actual - expected)
        variable = mine(tmp, 'variable', '(R a a)\n', 4, 1, 7, True)
        assert len(variable) == 62
        assert all(r[1] == '4' and r[3] == '1' and minimum(r[2]) == r[2] for r in variable)
        assert not mine(tmp, 'short', '(R a a)\n', 4, 1, 6)
        assert not mine(tmp, 'boundary', '(R a a)\n', 62, 1, 0)
        print('PASS all 21 eligible oriented trees, shallow pruning and 62-slot root')
        data = ''.join(f'({pred} {x})\n' for pred in 'ABCDE' for x in 'ab')
        actual = mine(tmp, 'five', data, 5, 2, 9)
        assert actual == {('expanded-conjunct', '5', tuple((c, var(0)) for c in 'ABCDE'), '2')}, actual
        print('PASS size-five search with exact support at the threshold')


if __name__ == '__main__':
    main()
