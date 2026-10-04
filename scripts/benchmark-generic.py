#!/usr/bin/env python3
"""Benchmark generic discovery with explicit, recorded parameters and FACT inputs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]

def main():
    p = argparse.ArgumentParser()
    p.add_argument("dataset", type=Path)
    p.add_argument("predicate")
    p.add_argument("--support", type=int, default=100)
    p.add_argument("--size", type=int, choices=(1, 2, 3), default=2)
    p.add_argument("--timeout", type=int, default=300)
    p.add_argument("--memory-mib", type=int, default=2048,
                   help="hard memory limit for the miner; requires systemd user scopes (default: 2048)")
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    if a.timeout <= 0 or a.memory_mib <= 0:
        p.error("timeout and memory limit must be positive")
    if a.support < 1 or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]*", a.predicate):
        p.error("positive support and a simple predicate name are required")
    a.out.mkdir(parents=True, exist_ok=False)
    facts = []
    for line in a.dataset.read_text().splitlines():
        line = line.strip()
        if line.startswith("(FACT ") and line.endswith(")"):
            line = line[6:-1]
        if line.startswith("(" + a.predicate + " "):
            facts.append(line)
    if not facts:
        p.error("no matching facts")
    data = a.out / "facts.metta"
    data.write_text("".join("(FACT " + x + ")\n" for x in facts))
    params = a.out / "parameters.metta"
    params.write_text(f"(INPUT MIN-SUPPORT {a.support})\n(INPUT MAX-SIZE {a.size})\n")
    binary = ROOT.parent / "MORK/target/release/mork"
    output = a.out / "full.out.metta"
    cmd = ["/usr/bin/time", "-f", "%e %U %S %M", "-o", str(a.out / "time.txt"),
           "systemd-run", "--user", "--scope", "--quiet",
           "-p", f"MemoryMax={a.memory_mib}M", "-p", "MemorySwapMax=0",
           "timeout", str(a.timeout), str(binary), "run", str(ROOT / "experiments/generic-run.metta"), str(output)]
    for aux in (data, params, ROOT / "src/generic-generator.metta", ROOT / "src/generic-topdown.metta",
                ROOT.parent / "Pattern-miner-mm2/src/freq/components/candidate-patterns.metta",
                ROOT.parent / "Pattern-miner-mm2/src/freq/components/iterative-miner.metta"):
        cmd += ["--aux-path", str(aux)]
    cmd += ["--steps", "10000000", "--instrumentation", "0"]
    with (a.out / "run.log").open("w") as log:
        status = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT,
                                env=os.environ | {"RUST_LOG": "error"}).returncode
    log = (a.out / "run.log").read_text()
    steps = re.search(r"executing (\d+) steps", log)
    if status or not steps or int(steps[1]) >= 10000000 or re.search(r'(?:TRACE|ERROR) pure\] err ', log):
        raise SystemExit(f"Incomplete run, status={status}: {a.out / 'run.log'}")
    rows = sorted(x for x in output.read_text().splitlines() if x.startswith("(expanded-conjunct "))
    if any(not x.startswith(f"(expanded-conjunct {a.size} ") for x in rows):
        raise SystemExit("unexpected output size")
    name = f"newminer-{a.dataset.stem}-{a.predicate}-support-{a.support}-size-{a.size}-generic.metta"
    (a.out / name).write_text("\n".join(rows) + ("\n" if rows else ""))
    wall, user, system, rss = (a.out / "time.txt").read_text().split()
    result = dict(dataset=str(a.dataset), predicate=a.predicate, min_support=a.support, max_size=a.size,
                  memory_limit_mib=a.memory_mib, rust_log='error', timeout_s=a.timeout,
                  input_rows=len(facts), unique_facts=len(set(facts)), wall_s=float(wall),
                  user_s=float(user), system_s=float(system), peak_rss_kib=int(rss),
                  conjunctions=len(rows), steps=int(steps[1]), output=name,
                  binary_sha256=hashlib.sha256(binary.read_bytes()).hexdigest(),
                  dataset_sha256=hashlib.sha256(a.dataset.read_bytes()).hexdigest(),
                  source_sha256={str(path.relative_to(ROOT.parent)):
                      hashlib.sha256(path.read_bytes()).hexdigest() for path in (
                          ROOT / 'src/generic-topdown.metta',
                          ROOT / 'src/generic-generator.metta',
                          ROOT.parent / 'MM2-Helper/indexed_growth.rs',
                          ROOT.parent / 'MORK/expr/src/lib.rs',
                          ROOT.parent / 'MORK/kernel/src/sinks.rs',
                          Path(__file__).resolve())})
    (a.out / "result.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))

if __name__ == "__main__":
    main()
