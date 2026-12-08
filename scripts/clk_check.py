#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Clock check (REQ-NF-001): every flop, latch and memory port of the block is clocked by the APB clock alone.

Yosys reads the RTL, flattens the design (`proc; flatten; memory; opt_clean`) and the script lists the clock net of every
storage cell: the CLK pin of each flop and latch enable ($dff family, $dlatch family), and the read and write clock of
each memory port ($mem_v2). It fails on a cell whose clock is not the top module's clock input, on a latch (no latch
may exist in the block, REQ-NF-004), and on a design with no flop at all (a script that lists nothing proves nothing).
Reset pins are not clocks: the asynchronous reset of each flop is the synchronized reset, one net derived from presetn.

Usage: clk_check.py [--rtl DIR] [--top MODULE] [--clock PORT] [FILE ...]
  default: the generated package and rtl/*.sv, top apb_uart, clock pclk. The must-fail twin is tb/mutants/clk_two.sv
  (--top clk_two --clock clk_a): one flop on a second clock; tb/mutants/clk_latch.sv (--top clk_latch --clock clk_a): a
  latch; tb/mutants/clk_comb_latch.sv (--top clk_comb_latch --clock clk_a): a latch from always_comb, which stops Yosys; `make clk-check` requires this script to refuse each for its own cause.
Prints one line per clock net with its cell count; exits 1 on any violation.
"""
import argparse
import glob
import json
import os
import subprocess
import sys
import tempfile

CLK_PORTS = {"CLK", "RD_CLK", "WR_CLK"}
LATCHES = {"$dlatch", "$adlatch", "$dlatchsr", "$sr"}


def netlist(files, top):
    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, "n.json")
        cmd = f"read_verilog -sv {' '.join(files)}; hierarchy -check -top {top}; proc; flatten; memory; opt_clean -purge; write_json {out}"
        r = subprocess.run(["yosys", "-q", "-p", cmd], capture_output=True, text=True, check=False)
        if r.returncode:   # e.g. an always_comb latch makes `proc` abort: a FAIL line, not a traceback
            print(f"FAIL: yosys stopped on {top}: {(r.stdout + r.stderr).strip().splitlines()[-1]}")
            sys.exit(1)
        with open(out, encoding="utf-8") as f:
            return json.load(f)["modules"][top]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl", default="rtl")
    ap.add_argument("--top", default="apb_uart")
    ap.add_argument("--clock", default="pclk")
    ap.add_argument("files", nargs="*")
    a = ap.parse_args()
    files = a.files or ["rdl/gen/uart_regs_pkg.sv"] + sorted(glob.glob(os.path.join(a.rtl, "*.sv")))
    mod = netlist(files, a.top)
    names = {}
    for nm, net in mod["netnames"].items():
        for b in net["bits"]:
            if isinstance(b, int):
                names.setdefault(b, nm)
    clk_bits = mod["ports"][a.clock]["bits"]
    if len(clk_bits) != 1:
        print(f"FAIL: clock port {a.clock} is not one bit")
        return 1
    clock, count, bad = clk_bits[0], {}, 0
    for cname, cell in mod["cells"].items():
        t = cell["type"]
        if t in LATCHES:
            print(f"FAIL: {cname} is a latch ({t})")
            bad += 1
            continue
        for port, bits in cell["connections"].items():
            if port in CLK_PORTS and cell.get("port_directions", {}).get(port) == "input":
                for b in bits:
                    key = names.get(b, str(b))
                    count[key] = count.get(key, 0) + 1
                    if b != clock:
                        print(f"FAIL: {cname} ({t}.{port}) is clocked by {key}, not {a.clock}")
                        bad += 1
    if not count:
        print("FAIL: no clocked cell found")
        return 1
    for key, n in sorted(count.items()):
        print(f"clock {key}: {n} storage cell clock pins")
    print(f"clk_check: {a.top}: {sum(count.values())} clock pins on {len(count)} net(s), clock {a.clock}; {bad} violation(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
