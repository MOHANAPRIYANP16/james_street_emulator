#!/usr/bin/env python3
"""ProtocolForge Phase 6 Mutation Test Suite.
Copies src/ into verification/mutants/_work_<id>/ (NEVER modifies src/),
injects 10 realistic RTL bugs, compiles + runs a fast targeted test set on
VCS or Questa, and checks that every single mutant is KILLED.
"""
import argparse, re, shutil, subprocess, sys
from pathlib import Path

MUTANTS = [
    ("M1_timeout_off_by_one", "protocol_engine.v",
     "else if(op==`PF_WAIT_PIN && !match && ticks==1) reason = `PF_TIMEOUT;",
     "else if(op==`PF_WAIT_PIN && !match && ticks==2) reason = `PF_TIMEOUT;",
     ["fault_priority_test", "isa_directed_test"]),
    ("M2_pc63_wrap", "protocol_engine.v",
     "else if(pc==63 && !taken && !waiting && op!=`PF_HALT) reason = `PF_OVERFLOW;",
     "else if(1'b0) reason = `PF_OVERFLOW;",
     ["pc63_test"]),
    ("M3_missing_oe_release", "gpio_bank.v",
     "if(release_pins) oe <= 0;",
     "if(1'b0) oe <= 0;",
     ["fault_priority_test", "gpio_od_test"]),
    ("M4_wrong_fault_priority", "protocol_engine.v",
     "if(!loaded) reason = `PF_INVALID;\n     else if(illegal || unsafe_mode) reason = `PF_ILLEGAL;",
     "if(illegal || unsafe_mode) reason = `PF_ILLEGAL;\n     else if(!loaded) reason = `PF_INVALID;",
     ["load_invalidate_test", "illegal_encoding_test"]),
    ("M5_busy_host_write", "host_spi.v",
     "wire idle_frame = !occupied && !busy;",
     "wire idle_frame = 1'b1;",
     ["host_malformed_test"]),
    ("M6_od_drive_high", "gpio_bank.v",
     "assign uio_out = dout & ~od;",
     "assign uio_out = dout;",
     ["gpio_od_test"]),
    ("M7_djnz_zero_wrap", "protocol_engine.v",
     "op==`PF_DJNZ && x>1",
     "op==`PF_DJNZ && x!=1",
     ["isa_directed_test", "pc63_test"]),
    ("M8_overflow_no_side_effect", "protocol_engine.v",
     "assign issue = busy && (!release_pins || reason==`PF_OVERFLOW) && !waiting && op!=`PF_HALT;",
     "assign issue = busy && !release_pins && !waiting && op!=`PF_HALT;",
     ["pc63_test"]),
    ("M9_unsafe_od_allowed", "gpio_bank.v",
     "assign unsafe_mode = op==`PF_SET_OD && |(oe & io_mask & (od ^ io_value));",
     "assign unsafe_mode = 1'b0;",
     ["fault_priority_test"]),
    ("M10_wait_len_off_by_one", "protocol_engine.v",
     "wire waiting = (op==`PF_WAIT && ticks>1) || (op==`PF_WAIT_PIN && !match);",
     "wire waiting = (op==`PF_WAIT && ticks>0) || (op==`PF_WAIT_PIN && !match);",
     ["isa_directed_test"]),
]

def run_tests(sim, work_dir, filelist_path, tests):
    sim_dir = Path(__file__).resolve().parent.parent / "sim"
    log_dir = sim_dir / "logs" / "mutants"
    log_dir.mkdir(parents=True, exist_ok=True)
    tag = work_dir.name
    if sim == "vcs":
        simv = str(work_dir / "simv")
        c = subprocess.run(
            ["vcs", "-full64", "-sverilog", "-ntb_opts", "uvm-1.2", "-timescale=1ns/1ps",
             "-f", str(filelist_path), "-top", "tb_top", "-o", simv,
             "-Mdir=" + str(work_dir / "csrc"), "-l", str(log_dir / f"{tag}_cmp.log")],
            cwd=sim_dir, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        if c.returncode != 0:
            return False, "compile_error"
        for t in tests:
            log_p = log_dir / f"{tag}_{t}.log"
            subprocess.run(
                [simv, f"+UVM_TESTNAME={t}", "+UVM_VERBOSITY=UVM_LOW",
                 "+PROG_DIR=../../programs", "+WATCHDOG_NS=20000000", "-l", str(log_p)],
                cwd=sim_dir, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT, timeout=180)
            txt = log_p.read_text(errors="replace") if log_p.is_file() else ""
            if "PF_TEST_DONE" not in txt or re.search(r"UVM_(ERROR|FATAL)\s*:\s*[1-9]\d*", txt) or re.search(r"A\d+ FAIL:", txt):
                return True, f"killed_by_{t}"
        return False, "SURVIVED"
    else:
        wlib = str(work_dir / "work")
        subprocess.run(["vlib", wlib], cwd=sim_dir, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        c = subprocess.run(
            ["vlog", "-sv", "-timescale", "1ns/1ps", "-work", wlib, "-f", str(filelist_path),
             "-l", str(log_dir / f"{tag}_cmp.log")],
            cwd=sim_dir, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        if c.returncode != 0:
            return False, "compile_error"
        for t in tests:
            log_p = log_dir / f"{tag}_{t}.log"
            subprocess.run(
                ["vsim", "-c", "-l", str(log_p), f"+UVM_TESTNAME={t}", "+UVM_VERBOSITY=UVM_LOW",
                 "+PROG_DIR=../../programs", "+WATCHDOG_NS=20000000",
                 "-do", "run -all; quit -f", f"{wlib}.tb_top"],
                cwd=sim_dir, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT, timeout=180)
            txt = log_p.read_text(errors="replace") if log_p.is_file() else ""
            if "PF_TEST_DONE" not in txt or re.search(r"UVM_(ERROR|FATAL)\s*:\s*[1-9]\d*", txt) or re.search(r"A\d+ FAIL:", txt):
                return True, f"killed_by_{t}"
        return False, "SURVIVED"

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sim", choices=["vcs", "questa"], default="vcs")
    args = ap.parse_args()

    mut_root = Path(__file__).resolve().parent
    repo_root = mut_root.parent.parent
    src_orig = repo_root / "src"
    fl_orig = (mut_root.parent / "sim" / "filelist.f").read_text()

    killed = survived = errors = 0
    results = []
    for mid, fname, old, new, tests in MUTANTS:
        wd = mut_root / f"_work_{mid}"
        if wd.exists():
            shutil.rmtree(wd)
        m_src = wd / "src"
        shutil.copytree(src_orig, m_src)
        target = m_src / fname
        txt = target.read_text()
        if old not in txt:
            print(f"[ERROR] {mid}: pattern not found in {fname}")
            errors += 1
            results.append(f"ERROR    {mid}: pattern not found")
            continue
        target.write_text(txt.replace(old, new, 1))
        fl_text = fl_orig.replace("../../src", str(m_src))
        fl_path = wd / "filelist.f"
        fl_path.write_text(fl_text)
        ok, detail = run_tests(args.sim, wd, fl_path, tests)
        if detail == "compile_error":
            errors += 1
            print(f"[ERROR]  {mid}: {detail}")
        elif ok:
            killed += 1
            print(f"[KILLED] {mid}: {detail}")
        else:
            survived += 1
            print(f"[SURVIVED] {mid}: {detail}")
        results.append(f"{detail:28s} {mid}")
        shutil.rmtree(wd, ignore_errors=True)

    summary_path = mut_root.parent / "sim" / "logs" / f"mutants_{args.sim}.summary"
    summary_path.parent.mkdir(parents=True, exist_ok=True)
    summary_path.write_text(
        f"Mutation Summary ({args.sim}): {killed} KILLED, {survived} SURVIVED, {errors} ERROR\n"
        + "\n".join(results) + "\n"
    )
    print(f"\n=== Mutation Summary ({args.sim}): {killed} KILLED, {survived} SURVIVED, {errors} ERROR ===")
    print(f"Saved: {summary_path}")
    return 0 if (survived == 0 and errors == 0) else 1

if __name__ == "__main__":
    sys.exit(main())
