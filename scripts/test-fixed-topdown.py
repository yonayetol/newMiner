#!/usr/bin/env python3
"""Independent full-result and bounded-depth oracles using ground fact tuples."""
from dataclasses import dataclass
from collections import deque
from functools import lru_cache
from itertools import permutations, product
from pathlib import Path
import argparse
import importlib.util
import json
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('comparison', ROOT / 'scripts/compare-conjunctions.py')
comparison = importlib.util.module_from_spec(spec)
spec.loader.exec_module(comparison)

@dataclass(frozen=True)
class Hole:
    value: object

@dataclass(frozen=True)
class Var:
    id: int

@dataclass(frozen=True)
class RigidVar:
    id: int

@lru_cache(None)
def abstractions(fact):
    """All structural cuts: retain a constant/subtree or put a hole there."""
    result = [Hole(fact)]
    if isinstance(fact, tuple):
        result.extend(tuple(xs) for xs in product(*(abstractions(x) for x in fact)))
    else:
        result.append(fact)
    return tuple(result)

def vars_in(t):
    if isinstance(t, Var):
        return {t.id}
    return set().union(*(vars_in(x) for x in t)) if isinstance(t, tuple) else set()

def eligible(p):
    if any(not isinstance(c, tuple) or not vars_in(c) for c in p) or len(set(p)) != len(p):
        return False
    def subtrees(term):
        yield term
        if isinstance(term, tuple):
            for part in term:
                yield from subtrees(part)
    if any(clause in subtrees(other) for i, clause in enumerate(p)
           for j, other in enumerate(p) if i != j):
        return False
    def match(pattern, specific, mapped):
        if isinstance(pattern, Var):
            if pattern.id in mapped and mapped[pattern.id] != specific:
                return False
            mapped[pattern.id] = specific
            return True
        if isinstance(pattern, tuple):
            return (isinstance(specific, tuple) and len(pattern) == len(specific)
                    and all(match(a, b, mapped) for a, b in zip(pattern, specific)))
        return pattern == specific
    def abstract_for_each_var(i, clause):
        # Independently implement PeTTa's freeze-then-match definition, one
        # variable at a time. The native implementation batches this check.
        for variable in vars_in(clause):
            witnesses = [other for j, other in enumerate(p)
                         if j != i and variable in vars_in(other)]
            if not witnesses:
                return False
            frozen = object()  # Cannot collide with a dataset symbol or term.
            def freeze(term, target=False):
                if isinstance(term, Var):
                    return (frozen if term.id == variable else
                            RigidVar(term.id) if target else term)
                return tuple(freeze(x, target) for x in term) if isinstance(term, tuple) else term
            if not all(match(freeze(clause), freeze(other, True), {}) for other in witnesses):
                return False
        return True
    if any(abstract_for_each_var(i, clause) for i, clause in enumerate(p)):
        return False
    reached = {0}
    while True:
        following = reached | {i for i, c in enumerate(p)
                               if any(vars_in(c) & vars_in(p[j]) for j in reached)}
        if following == reached:
            return len(reached) == len(p)
        reached = following

def key(p):
    def encode(order):
        labels = {}
        def walk(t):
            if isinstance(t, Var):
                return ('V', labels.setdefault(t.id, len(labels)))
            if isinstance(t, tuple):
                return ('E', tuple(walk(x) for x in t))
            return ('S', t)
        return tuple(walk(c) for c in order)
    return min(encode(order) for order in permutations(p))

def identify_holes(pattern):
    """Enumerate all equality partitions compatible with the observed values."""
    holes = []
    def collect(t):
        if isinstance(t, Hole):
            holes.append(t.value)
        elif isinstance(t, tuple):
            for x in t:
                collect(x)
    collect(pattern)
    assigned = []
    representatives = []
    def build(t, ids):
        if isinstance(t, Hole):
            return Var(next(ids))
        return tuple(build(x, ids) for x in t) if isinstance(t, tuple) else t
    def recurse(i):
        if i == len(holes):
            yield build(pattern, iter(assigned))
            return
        for label, value in enumerate(representatives):
            if value == holes[i]:
                assigned.append(label)
                yield from recurse(i + 1)
                assigned.pop()
        assigned.append(len(representatives))
        representatives.append(holes[i])
        yield from recurse(i + 1)
        representatives.pop()
        assigned.pop()
    yield from recurse(0)

def expected(facts, size, threshold):
    facts = sorted(set(facts), key=repr)
    # First discover all output patterns by direct abstraction of ground tuples.
    # Count separately: clause-order canonicalization must NOT count a tuple
    # against a different clause order and accidentally multiply support.
    patterns = {}
    for facts_tuple in product(facts, repeat=size):
        choices = [tuple(x for x in abstractions(f) if isinstance(x, tuple)) for f in facts_tuple]
        for abstract in product(*choices):
            for p in identify_holes(abstract):
                if eligible(p):
                    patterns.setdefault(key(p), p)
    def match(p, f, bindings):
        if isinstance(p, Var):
            if p.id in bindings:
                return bindings[p.id] == f
            bindings[p.id] = f
            return True
        if isinstance(p, tuple):
            return isinstance(f, tuple) and len(p) == len(f) and all(match(a, b, bindings) for a, b in zip(p, f))
        return p == f
    result = {}
    for k, p in patterns.items():
        support = sum(all(match(c, f, bindings) for c, f in zip(p, fs))
                      for fs in product(facts, repeat=size) for bindings in [{}])
        if support >= threshold:
            result[k] = support
    return result

@dataclass
class BoundedReference:
    outputs: dict
    depths: dict
    supports: dict

def bounded_expected(facts, size, threshold, depth):
    """Independent shortest-depth oracle for tiny ground databases.

    Enumerate substitutions using every observed ground subtree and expression
    arity, rather than reproducing the miner's histograms, indexes, upper bounds,
    or domain intersections. Brute-force support removes incompatible choices.
    FIFO traversal gives the minimum number of global substitutions from the
    initial K independent variables. This is deliberately unsuitable for large
    datasets; it is a correctness reference for bounded-search fixtures.
    """
    if size not in (1, 2, 3) or threshold < 1 or depth < 0:
        raise ValueError('require size 1..3, positive support, nonnegative depth')
    facts = tuple(sorted(set(facts), key=repr))
    tuples = tuple(product(facts, repeat=size))

    def subtrees(term):
        yield term
        if isinstance(term, tuple):
            for part in term:
                yield from subtrees(part)

    values = tuple(sorted({part for fact in facts for part in subtrees(fact)}, key=repr))
    arities = sorted({len(value) for value in values if isinstance(value, tuple)})
    nested = any(isinstance(fact, tuple) and any(isinstance(part, tuple) for part in fact)
                 for fact in facts)

    def match(pattern, fact, bindings):
        if isinstance(pattern, Var):
            if pattern.id in bindings:
                return bindings[pattern.id] == fact
            bindings[pattern.id] = fact
            return True
        if isinstance(pattern, tuple):
            return (isinstance(fact, tuple) and len(pattern) == len(fact)
                    and all(match(p, f, bindings) for p, f in zip(pattern, fact)))
        return pattern == fact

    def support(pattern):
        return sum(all(match(clause, fact, bindings) for clause, fact in zip(pattern, row))
                   for row in tuples for bindings in [{}])

    def replace(term, variable, value):
        if isinstance(term, Var):
            return value if term.id == variable else term
        return tuple(replace(part, variable, value) for part in term) if isinstance(term, tuple) else term

    def prunable(pattern):
        if any(not vars_in(clause) for clause in pattern):
            return True
        return nested and any(clause in subtrees(other)
                              for i, clause in enumerate(pattern)
                              for j, other in enumerate(pattern) if i != j)

    root = tuple(Var(i) for i in range(size))
    root_key = key(root)
    seen = {root_key}
    queue = deque([(root, 0)])
    result = BoundedReference({}, {}, {})
    while queue:
        pattern, current_depth = queue.popleft()
        pattern_key = key(pattern)
        count = support(pattern)
        if count < threshold:
            continue
        result.depths[pattern_key] = current_depth
        result.supports[pattern_key] = count
        if eligible(pattern):
            result.outputs[pattern_key] = count
        if current_depth == depth:
            continue
        variables = sorted(vars_in(pattern))
        fresh = max(variables, default=-1) + 1
        substitutions = [(variable, value) for variable in variables for value in values]
        substitutions.extend((variable, tuple(Var(fresh + i) for i in range(arity)))
                             for variable in variables for arity in arities)
        substitutions.extend((right, Var(left)) for i, left in enumerate(variables)
                             for right in variables[i + 1:])
        for variable, value in substitutions:
            child = tuple(replace(clause, variable, value) for clause in pattern)
            if prunable(child):
                continue
            child_key = key(child)
            if child_key in seen:
                continue
            seen.add(child_key)
            queue.append((child, current_depth + 1))
    return result

def check_depth_oracle_examples():
    """Concrete distance assertions shared by either native or MM2 tests."""
    facts = [('R', ('N', 'a'), 'x', 'y'), ('R', ('N', 'a'), 'x', 'z')]
    zero = bounded_expected(facts, 1, 1, 0)
    assert zero.outputs == {} and zero.depths == {key((Var(0),)): 0}
    # The entire ground subtree (N a) is one binding, regardless of nesting.
    parent = (('R', ('N', 'a'), Var(0), Var(1)),)
    child = (('R', ('N', 'a'), 'x', Var(0)),)
    nested = bounded_expected(facts, 1, 1, 5)
    assert nested.depths[key(parent)] == 3
    assert nested.depths[key(child)] == 4
    assert nested.outputs[key(child)] == 2
    assert key(child) not in bounded_expected(facts, 1, 1, 3).outputs
    assert bounded_expected(facts, 1, 1, 4).outputs[key(child)] == 2
    # Exposing a shared variable changes both clauses in one specialization.
    shared_facts = [('R', ('N', 'a')), ('S', ('N', 'a'))]
    shared = ((Var(0), (Var(2), Var(3))), (Var(1), (Var(2), Var(3))))
    sharing = bounded_expected(shared_facts, 2, 1, 4)
    assert sharing.depths[key(shared)] == 4
    assert sharing.outputs[key(shared)] == 4
    assert key(shared) not in bounded_expected(shared_facts, 2, 1, 3).outputs
    # Three occurrences require two variable identifications after root shape.
    repeated_facts = [('R', 'R', 'R'), ('S', 'S', 'S')]
    repeated = ((Var(0), Var(0), Var(0)),)
    repeated_result = bounded_expected(repeated_facts, 1, 1, 3)
    assert repeated_result.depths[key(repeated)] == 3
    assert repeated_result.outputs[key(repeated)] == 2
    # A sufficient explicit ceiling agrees with direct fact-tuple abstraction.
    mixed = [('R', 'a'), ('S', 'a')]
    for size in (1, 2):
        assert bounded_expected(mixed, size, 1, 8).outputs == expected(mixed, size, 1)
    print('PASS independent depth oracle: zero, whole-subtree bindings, global sharing, and full-result parity', flush=True)

def render(t):
    return '(' + ' '.join(map(render, t)) + ')' if isinstance(t, tuple) else t

def read_output(path):
    def decode(t):
        if isinstance(t, tuple):
            if len(t) == 2 and t[0] == 'var':
                return Var(int(t[1]))
            return tuple(decode(x) for x in t)
        return t
    result = {}
    for line in path.read_text().splitlines():
        tag, size, p, support = comparison.parse(line)
        assert tag == 'expanded-conjunct' and len(p) == int(size)
        p = decode(p)
        assert eligible(p), line
        k = key(p)
        assert k not in result, ('duplicate output', line)
        result[k] = int(support)
    return result

def check_filter_examples():
    x, y, z, h = (Var(i) for i in range(4))
    cases = [
        ('standard covered clause',
         (('R', x, y), ('R', x, 'a'), ('R', 'b', y)), False),
        ('incompatible additional nested witness',
         (('R', x, y), ('R', x, ('S', y)), ('R', 'b', y)), True),
        ('variable head must stay fixed',
         ((h, x, y), (h, x, 'a'), ('R', h, y)), True),
        ('compatible head and argument witnesses',
         ((h, x), (h, 'a'), ('R', x)), False),
        ('repeated variable must stay fixed everywhere',
         (('R', x, x), ('R', x, 'a'), ('R', 'b', x)), True),
        ('private variable and specific constants in Ugly example',
         ((h, x, y), (h, z, 'ugly'), ('Inheritance', 'Bob', y)), True),
        ('chain is not redundant',
         (('R', x, y), ('R', y, z), ('R', z, h)), True),
        ('specialization of a redundant ancestor',
         (('R', x, ('S', y)), ('R', x, 'a'), ('R', 'b', ('S', y))), True),
    ]
    for name, pattern, wanted in cases:
        for order in permutations(pattern):
            assert eligible(order) == wanted, name
    print(f'PASS {len(cases)} per-variable filter cases in every clause order', flush=True)

def check_bounded_binary(binary, directory):
    fixtures = [
        ('depth-mixed', [('R', 'a'), ('S', 'a')], (1, 2, 3), 6),
        ('depth-nested-shortcut', [('R', ('N', 'a'), 'x', 'y'),
                                  ('R', ('N', 'a'), 'x', 'z')], (1,), 5),
        ('depth-global-sharing', [('R', ('N', 'a')), ('S', ('N', 'a'))], (2,), 5),
        ('depth-repeated', [('R', 'R', 'R'), ('S', 'S', 'S')], (1,), 3),
        ('depth-mixed-arity', [('R', 'a'), ('T', 'a', 'b')], (1, 2), 4),
        ('depth-empty', [], (1,), 2),
    ]
    comparisons = 0
    for name, facts, sizes, ceiling in fixtures:
        data = directory / f'{name}.metta'
        data.write_text('\n'.join(map(render, facts)) + '\n')
        for size in sizes:
            reference = bounded_expected(facts, size, 1, ceiling)
            for depth in range(ceiling + 1):
                for threshold in (1, 2):
                    wanted = {k: count for k, count in reference.outputs.items()
                              if reference.depths[k] <= depth and count >= threshold}
                    output = directory / f'{name}-{size}-{threshold}-d{depth}.metta'
                    run = subprocess.run([str(binary), str(data), str(size), str(threshold),
                                          str(depth), str(output), '200000', '200000', '90'],
                                         text=True, capture_output=True, timeout=100)
                    assert run.returncode == 0, (name, size, threshold, depth, run.stderr)
                    actual = read_output(output)
                    assert actual == wanted, (name, size, threshold, depth,
                                              list(wanted.keys() - actual.keys())[:2],
                                              list(actual.keys() - wanted.keys())[:2])
                    meta = json.loads(run.stdout)
                    assert meta['status'] == 'complete' and meta['depth'] == depth
                    assert meta['conjunctions'] == len(actual) and meta['max_depth'] <= depth
                    if depth == 0:
                        assert meta['states'] == 1 and meta['max_depth'] == 0
                        assert meta['pruned_ground'] == 0 and meta['duplicates'] == 0
                        assert meta['domain_rejections'] == 0
                    comparisons += 1
            print(f'PASS {name} size={size}: ceilings 0..{ceiling}, independent shortest depths and supports', flush=True)
    print(f'PASS {comparisons} bounded-output comparisons', flush=True)

    missing_data = directory / 'not-present.metta'
    output = directory / 'invalid-depth.metta'
    # A missing or invalid required depth is rejected before even opening data.
    run = subprocess.run([str(binary), str(missing_data), '1', '1', str(output)],
                         text=True, capture_output=True)
    assert run.returncode != 0 and not output.exists() and 'DEPTH' in run.stderr
    for depth in ('-1', '1.5', 'no', '', '18446744073709551616'):
        run = subprocess.run([str(binary), str(missing_data), '1', '1', depth, str(output)],
                             text=True, capture_output=True)
        assert run.returncode != 0 and not output.exists() and 'depth' in run.stderr.lower(), (depth, run.stderr)
    print('PASS missing and invalid depth rejected before input access', flush=True)

    data = directory / 'depth-boundary.metta'
    data.write_text('(R a)\n')
    for depth, states in ((0, 1), (1, 2)):
        output = directory / f'exact-boundary-d{depth}.metta'
        run = subprocess.run([str(binary), str(data), '1', '1', str(depth), str(output), str(states)],
                             text=True, capture_output=True)
        assert run.returncode == 0, run.stderr
        meta = json.loads(run.stdout)
        assert meta['states'] == states and meta['max_depth'] == depth and meta['depth_cutoffs'] == 1
    output = directory / 'past-boundary.metta'
    run = subprocess.run([str(binary), str(data), '1', '1', '2', str(output), '2'],
                         text=True, capture_output=True)
    assert run.returncode != 0 and not output.exists() and 'state limit' in run.stderr
    print('PASS actual search stops at depth 0 and 1; independent state limits still fail', flush=True)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--binary', type=Path, default=ROOT / 'native/target/release/newminer-fixed')
    args = parser.parse_args()
    check_filter_examples()
    check_depth_oracle_examples()
    fixtures = [
        ('mixed', [('R', 'a'), ('S', 'a')], (1, 2, 3), (1, 2, 3)),
        ('soda', [('I', 'abe', 'ugly'), ('I', 'abe', 'soda'), ('I', 'sara', 'ugly'), ('I', 'sara', 'soda')], (1, 2, 3), (1, 2, 5)),
        ('nested', [('R', ('DNA', ('gene', '20'))), ('S', ('DNA', ('gene', '20'))), ('S', ('DNA', ('gene', '21')))], (1, 2), (1, 2)),
        ('rare-clause', [('R', 'a', 'b'), ('S', 'a', 'c'), ('S', 'a', 'd'), ('S', 'a', 'e')], (2,), (3,)),
        ('mixed-arity', [('R', 'a'), ('T', 'a', 'b'), ('R', 'a')], (1, 2), (1, 2)),
        ('overlapping-head-values', [('a', 'a'), ('a', 'b'), ('b', 'a')], (2, 3), (1, 2)),
        ('incompatible-nested-domains', [('R', ('X', 'a')), ('S', ('X', 'b'))], (2,), (1, 2)),
        ('embedded-clause', [('R', 'a'), ('S', ('R', 'a'))], (2,), (1, 2)),
    ]
    with tempfile.TemporaryDirectory(prefix='fixed-k-oracle-') as temp:
        temp = Path(temp)
        check_bounded_binary(args.binary, temp)
        for name, facts, sizes, thresholds in fixtures:
            data = temp / f'{name}.metta'
            data.write_text('\n'.join(map(render, facts)) + '\n')
            for size in sizes:
                all_expected = expected(facts, size, 1)
                for threshold in thresholds:
                    reference = {k: v for k, v in all_expected.items() if v >= threshold}
                    output = temp / f'{name}-{size}-{threshold}.metta'
                    run = subprocess.run([str(args.binary), str(data), str(size), str(threshold), '64', str(output),
                                          '200000', '200000', '90'], text=True, capture_output=True, timeout=100)
                    assert run.returncode == 0, (name, size, threshold, run.stderr)
                    actual = read_output(output)
                    missing = reference.keys() - actual.keys()
                    extra = actual.keys() - reference.keys()
                    mismatches = {k for k in reference.keys() & actual.keys() if reference[k] != actual[k]}
                    assert not (missing or extra or mismatches), (name, size, threshold, list(missing)[:2], list(extra)[:2], list(mismatches)[:2])
                    meta = json.loads(run.stdout)
                    assert meta['status'] == 'complete' and meta['conjunctions'] == len(actual)
                    print(f'PASS {name} size={size} support={threshold}: {len(actual)} complete patterns and exact supports', flush=True)
        # A resource-limited run must not publish a seemingly complete output.
        output = temp / 'incomplete.metta'
        run = subprocess.run([str(args.binary), str(data), '2', '1', '64', str(output), '1'], capture_output=True, text=True)
        assert run.returncode != 0 and not output.exists() and 'INCOMPLETE' in run.stderr
        print('PASS incomplete search does not publish output', flush=True)

if __name__ == '__main__':
    main()
