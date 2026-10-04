#!/usr/bin/env python3
"""Check generic outputs against a small independent relational join oracle."""
import importlib.util
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('comparison', ROOT / 'scripts/compare-conjunctions.py')
comparison = importlib.util.module_from_spec(spec)
spec.loader.exec_module(comparison)
parse, canonical = comparison.parse, comparison.canonical

def match(pattern, fact, bindings):
    if isinstance(pattern, tuple) and len(pattern) == 2 and pattern[0] == 'var':
        key = pattern[1]
        if key in bindings and bindings[key] != fact:
            return None
        return bindings | {key: fact}
    if isinstance(pattern, tuple):
        if not isinstance(fact, tuple) or len(pattern) != len(fact):
            return None
        for p, f in zip(pattern, fact):
            bindings = match(p, f, bindings)
            if bindings is None:
                return None
        return bindings
    return bindings if pattern == fact else None

def support(clauses, facts):
    bindings = [{}]
    for clause in clauses:
        bindings = [b for previous in bindings for fact in facts
                    if (b := match(clause, fact, previous)) is not None]
    return len(bindings)

facts_file = ROOT / 'tests/generic-growth-facts.metta'
facts = [parse(line)[1] for line in facts_file.read_text().splitlines() if line.startswith('(FACT ')]
with tempfile.TemporaryDirectory(prefix='newminer-growth-tests-') as temp:
    temp = Path(temp)
    error_probe = subprocess.run([
        str(ROOT.parent / 'MORK/target/release/mork'), 'run',
        str(ROOT / 'tests/generic-evaluation-error-test.metta'),
        str(temp / 'error.metta'), '--steps', '100', '--instrumentation', '0'],
        text=True, capture_output=True, timeout=30, check=True,
        env=os.environ | {'RUST_LOG': 'error'})
    assert 'ERROR pure] err ' in error_probe.stderr, error_probe.stderr
    print('PASS evaluation failures are visible without trace logging', flush=True)
    probe = temp / 'extension-pair.metta'
    result = subprocess.run([
        str(ROOT.parent / 'MORK/target/release/mork'), 'run',
        str(ROOT / 'tests/generic-extension-pair-test.metta'), str(probe),
        '--steps', '100', '--instrumentation', '0'],
        text=True, capture_output=True, timeout=30, check=True)
    extensions = {row[0]: row[1] for line in probe.read_text().splitlines()
                  if (row := parse(line))[0] in ('bound-extensions', 'literal-extensions')}
    assert extensions['bound-extensions'] == extensions['literal-extensions']
    tail, count = extensions['bound-extensions'], 0
    while tail:
        _, tail = tail
        count += 1
    assert count == 6, ('lost self-growth operands', count)
    print('PASS dynamic extension pair: six variants, identical to literal pair', flush=True)
    for size in (1, 2, 3):
        temp = Path(temp)
        params, output = temp / 'params.metta', temp / f'size-{size}.metta'
        params.write_text(f'(INPUT MIN-SUPPORT 2)\n(INPUT MAX-SIZE {size})\n')
        cmd = [str(ROOT.parent / 'MORK/target/release/mork'), 'run', str(ROOT / 'experiments/generic-run.metta'), str(output)]
        for aux in (params, facts_file, ROOT / 'src/generic-generator.metta', ROOT / 'src/generic-topdown.metta',
                    ROOT.parent / 'Pattern-miner-mm2/src/freq/components/candidate-patterns.metta',
                    ROOT.parent / 'Pattern-miner-mm2/src/freq/components/iterative-miner.metta'):
            cmd += ['--aux-path', str(aux)]
        cmd += ['--steps', '1000000', '--instrumentation', '0']
        result = subprocess.run(cmd, text=True, capture_output=True, timeout=120,
                                env=os.environ | {"RUST_LOG": "error"})
        assert result.returncode == 0, result.stderr
        assert 'TRACE pure] err ' not in result.stderr, result.stderr
        assert 'ERROR pure] err ' not in result.stderr, result.stderr
        assert 'executing 1000000 steps' not in result.stdout
        rows = comparison.read(output)
        assert rows, (size, result.stdout)
        for (actual_size, _), (count, line) in rows.items():
            assert int(actual_size) == size, line
            clauses = parse(line)[2]
            assert int(count) == support(clauses, facts), line
        expected = {
            1: ['((regulates (var 0) (var 1)))',
                '((regulates (gene (var 0)) (gene (var 1))))',
                '((regulates (var 0) (var 0)))'],
            2: ['((regulates (var 0) (var 1)) (regulates (var 0) (var 2)))',
                '((regulates (var 0) (var 1)) (regulates (var 2) (var 1)))',
                '((regulates (var 0) (var 1)) (regulates (var 1) (var 2)))',
                '((regulates (gene (var 0)) (gene (var 1))) (regulates (gene (var 0)) (gene (var 2))))',
                '((Owns (var 0) (Box tea)) (Likes (var 0) tea))'],
            3: ['((regulates (var 0) (var 1)) (regulates (var 0) (var 2)) (regulates (var 0) (var 3)))'],
        }[size]
        for pattern in expected:
            # Require only patterns meeting this fixture's support threshold.
            if support(parse(pattern), facts) < 2:
                continue
            assert (str(size), canonical(parse(pattern))) in rows, (size, 'missing', pattern)
        print(f'PASS generic size {size}: {len(rows)} outputs checked against join oracle', flush=True)
