#!/usr/bin/env python3
"""ProtocolForge UVM Regression Runner (Questa & VCS).
Parses testlist.yaml (no PyYAML required), compiles once, runs all tests,
checks logs for UVM_ERROR/UVM_FATAL/SVA failures/PF_TEST_DONE, saves summary.
"""
import argparse, os, re, subprocess, sys
from pathlib import Path

def parse_testlist(path: Path, suite: str):
    items = []
    in_suite = False
    for raw in path.read_text().splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        if line.endswith(":") and not line.startswith("-"):
            in_suite = (line[:-1].strip() == suite)
            continue
        if in_suite and line.startswith("-"):
            m_name = re.search(r"name:\s*(\S+)", line.replace(",", " "))
            m_seeds = re.search(r"seeds:\s*\[([^\]]+)\]", line)
            m_extra = re.search(r'extra:\s*"([^"]*)"', line)
            m_wd = re.search(r"watchdog_ns:\s*(\d+)", line)
            if m_name and m_seeds:
                seeds = [int(s.strip()) for s in m_seeds.group(1).split(",") if s.strip()]
                items.append({
                    "name": m_name.group(1),
                    "seeds": seeds,
                    "extra": m_extra.group(1) if m_extra else "",
                    "watchdog_ns": m_wd.group(1) if m_wd else "100000000",
                })
    return items

def check_log(log_path: Path):
    if not log_path.is_file():
        return False, "missing log"
    txt = log_path.read_text(errors="replace")
    if "PF_TEST_DONE" not in txt:
        return False, "missing PF_TEST_DONE banner"
    if re.search(r"UVM_ERROR\s*:\s*[1-9]\d*", txt):
        return False, "UVM_ERROR > 0"
    if re.search(r"UVM_FATAL\s*:\s*[1-9]\d*", txt):
        return False, "UVM_FATAL > 0"
    if re.search(r"A\d+ FAIL:", txt):
        return False, "SVA failure"
    if re.search(r"\[WATCHDOG\]", txt):
        return False, "watchdog timeout"
    return True, "PASS"

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sim", choices=["vcs", "questa"], required=True)
    ap.add_argument("--suite", choices=["regress", "nightly"], default="regress")
    ap.add_argument("--cov", type=int, default=1)
    ap.add_argument("--waves", type=int, default=0)
    args = ap.parse_args()

    here = Path(__file__).resolve().parent
    os.chdir(here)
    log_dir = here / "logs"
    log_dir.mkdir(exist_ok=True)

    tests = parse_testlist(here / "testlist.yaml", args.suite)
    if not tests:
        print(f"No tests found in suite '{args.suite}'", file=sys.stderr)
        return 2

    print(f"=== Compiling ({args.sim}) ===")
    rc = subprocess.call(["make", "sv_cmp", f"SIM={args.sim}", f"COV={args.cov}", f"WAVES={args.waves}"])
    if rc != 0:
        print(f"COMPILE FAILED ({args.sim}), see logs/comp_{args.sim}.log")
        return rc

    passed = failed = 0
    for t in tests:
        for seed in t["seeds"]:
            cmd = [
                "make", "run",
                f"SIM={args.sim}",
                f"TEST={t['name']}",
                f"SEED={seed}",
                f"COV={args.cov}",
                f"WAVES={args.waves}",
                f"WATCHDOG_NS={t['watchdog_ns']}",
            ]
            if t["extra"]:
                cmd.append(f"EXTRA_ARGS={t['extra']}")
            rc = subprocess.call(cmd)
            log_file = log_dir / f"{t['name']}_{seed}_{args.sim}.log"
            ok, reason = check_log(log_file)
            if rc != 0:
                ok, reason = False, f"exit {rc} ({reason})"
            status = "PASS" if ok else "FAIL"
            print(f"[{status}] {t['name']} seed={seed} -> {reason} ({log_file})")
            if ok:
                passed += 1
            else:
                failed += 1

    print(f"\n=== Summary ({args.sim} / {args.suite}): {passed} PASS, {failed} FAIL ===")
    return 0 if failed == 0 else 1

if __name__ == "__main__":
    sys.exit(main())
