#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Elaboration sweep of apb_uart (REQ-PAR-001, REQ-PAR-002, REQ-NF-004's elaboration half; Gate 6 item 3).

Every legal value must elaborate on Verilator, Icarus and Yosys (exit 0), and every illegal value must stop elaboration
(a nonzero exit code and the parameter check's own message in the log), each on all three:
  DEPTH   legal 4, 8, 16, 32, 64, 128, 256 (ADDR_W 12); illegal 0, 2, 3, 12, 512 (the cell's list)
  ADDR_W  legal 5 to 32 (DEPTH 16);                     illegal 0, 4, 33 (the cell's list)
The legal sets are written out here by hand, not read from the RTL, like the model's (scripts/apb_slave_model.py).

Usage: elab_check.py [--rtl DIR] [--tools verilator,icarus,yosys] [--work DIR]   (from the project root; default rtl/)
The must-fail twins (tb/mutants/depth_any.patch, addrw_any.patch: the RTL check built with the upper bound 512 and 33)
are run by `make elab`: each must make this script exit 1 on the value its bound lets through.
Prints one line per unexpected run and a summary; exits 1 if any run is not as expected.
"""
import argparse
import glob
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

PKG = ["rdl/gen/uart_regs_pkg.sv"]
DEPTH_LEGAL = [4, 8, 16, 32, 64, 128, 256]
DEPTH_BAD = [0, 2, 3, 12, 512]
ADDR_LEGAL = list(range(5, 33))
ADDR_BAD = [0, 4, 33]
MSG = {"DEPTH": "DEPTH must be a power of two from 4 to 256", "ADDR_W": "ADDR_W must be 5 to 32"}


def command(tool, rtl, depth, addr, out_dir, tag):
    srcs = PKG + sorted(glob.glob(os.path.join(rtl, "*.sv")))
    if tool == "verilator":
        return ["verilator", "--lint-only", "--top-module", "apb_uart", f"-GDEPTH={depth}", f"-GADDR_W={addr}"] + srcs
    if tool == "icarus":
        return ["iverilog", "-g2012", "-s", "apb_uart", f"-Papb_uart.DEPTH={depth}", f"-Papb_uart.ADDR_W={addr}",
                "-o", os.path.join(out_dir, tag + ".vvp")] + srcs
    script = (f"read_verilog -sv {' '.join(srcs)}; chparam -set DEPTH {depth} -set ADDR_W {addr} apb_uart; "
              "hierarchy -check -top apb_uart; proc")
    return ["yosys", "-q", "-p", script]


def run_one(job):
    tool, rtl, name, value, depth, addr, legal, out_dir = job
    p = subprocess.run(command(tool, rtl, depth, addr, out_dir, f"{name}{value}"), capture_output=True, text=True,
                       check=False)
    out = p.stdout + p.stderr
    if legal:
        ok, why = p.returncode == 0, f"exit {p.returncode}"
    else:
        ok = p.returncode != 0 and MSG[name] in out
        why = f"exit {p.returncode}, message {'present' if MSG[name] in out else 'absent'}"
    return tool, name, value, legal, ok, why


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl", default="rtl")
    ap.add_argument("--tools", default="verilator,icarus,yosys")
    ap.add_argument("--work", default="build/elab")
    a = ap.parse_args()
    os.makedirs(a.work, exist_ok=True)
    jobs = []
    for tool in a.tools.split(","):
        for d in DEPTH_LEGAL + DEPTH_BAD:
            jobs.append((tool, a.rtl, "DEPTH", d, d, 12, d in DEPTH_LEGAL, a.work))
        for w in ADDR_LEGAL + ADDR_BAD:
            if w != 12:
                jobs.append((tool, a.rtl, "ADDR_W", w, 16, w, w in ADDR_LEGAL, a.work))
    with ThreadPoolExecutor(max_workers=4) as ex:
        res = list(ex.map(run_one, jobs))
    bad = 0
    for tool, name, value, legal, ok, why in res:
        if not ok:
            bad += 1
            print(f"FAIL: {tool} {name} {value}: {'must elaborate' if legal else 'must stop with the check message'} ({why})")
    n_leg = sum(1 for r in res if r[3])
    ok_leg = sum(1 for r in res if r[3] and r[4])
    ok_ill = sum(1 for r in res if not r[3] and r[4])
    print(f"elab_check: {len(res)} runs on {a.tools}: {ok_leg} of {n_leg} legal values elaborate, {ok_ill} of "
          f"{len(res) - n_leg} illegal values stop with the parameter check; {bad} unexpected")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
