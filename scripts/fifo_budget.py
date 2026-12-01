#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""FIFO storage budget for Gate 3 decision set 2 (spec open item OI-14): the cells Yosys synth_xilinx (Tier 1, the
pinned Yosys) maps a FIFO storage array to, for three storage styles, at DEPTH 16 (default) and 256 (largest,
D-040), 8 bits wide (TX) and 10 bits wide (RX: the byte and its two error bits, D-041). Storage only: pointers,
levels and flags are not included.

Styles: lutram  synchronous write, asynchronous read of an inferred array (the form of R20 Example 3);
        flops   the same array with ram_style "logic", so Yosys keeps it in flip-flops;
        regread synchronous write, registered read.
The exhibit RTL is written to build/fifo_budget/ (not a design file). Tier 1 counts are Yosys results, never
Vivado results (conventions §6).

Usage: python3 scripts/fifo_budget.py [--plant]   (prints the table; exit 1 if Yosys fails or a style maps to no cell;
       --plant drives the LUT-RAM style's read port with 0, so Yosys removes that array and the run must be refused)
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'build' / 'fifo_budget'
SV = '''module mem #(parameter int W = 10, parameter int A = 4, parameter int STYLE = 0, parameter bit PLANT = 0) (
  input  logic clk, input logic we, input logic [A-1:0] wa, input logic [W-1:0] wd,
  input  logic [A-1:0] ra, output logic [W-1:0] rd);
  if (STYLE == 2) begin : g_regread
    logic [W-1:0] m [2**A];
    always_ff @(posedge clk) begin if (we) m[wa] <= wd; rd <= m[ra]; end
  end else if (STYLE == 1) begin : g_flops
    (* ram_style = "logic" *) logic [W-1:0] m [2**A];
    always_ff @(posedge clk) if (we) m[wa] <= wd;
    assign rd = m[ra];
  end else begin : g_lutram
    logic [W-1:0] m [2**A];
    always_ff @(posedge clk) if (we) m[wa] <= wd;
    assign rd = PLANT ? '0 : m[ra];
  end
endmodule
'''
STYLES = ('lutram', 'flops', 'regread')
PLANT = '--plant' in sys.argv


def cells(style, a, w):
    st = OUT / f'stat_{style}_{a}_{w}.txt'
    cmd = (f'read_verilog -sv {OUT / "mem.sv"}; chparam -set STYLE {STYLES.index(style)} -set A {a} -set W {w} -set PLANT {int(PLANT)} mem; '
           f'synth_xilinx -top mem -family xc7; tee -q -o {st} stat')
    r = subprocess.run(['yosys', '-q', '-p', cmd], capture_output=True, text=True)
    if r.returncode:
        sys.exit(f'yosys failed: {r.stderr[-400:]}')
    got = {}
    for n, cell in re.findall(r'^\s+(\d+)\s+([A-Z][A-Z0-9_]+)\s*$', st.read_text(), re.M):
        if cell not in ('IBUF', 'OBUF', 'BUFG'):
            got[cell] = got.get(cell, 0) + int(n)
    return got


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'mem.sv').write_text(SV)
    ver = subprocess.run(['yosys', '-V'], capture_output=True, text=True).stdout.strip()
    print(f'FIFO storage cells, {ver}, synth_xilinx -family xc7 (Tier 1; I/O buffers left out)')
    bad = False
    for a in (4, 8):
        for w in (8, 10):
            for style in STYLES:
                got = cells(style, a, w)
                luts = sum(v for k, v in got.items() if k.startswith('LUT'))
                ffs = sum(v for k, v in got.items() if k.startswith('FD'))
                rams = ', '.join(f'{v} {k}' for k, v in sorted(got.items()) if k.startswith('RAM'))
                other = ', '.join(f'{v} {k}' for k, v in sorted(got.items()) if not k.startswith(('LUT', 'FD', 'RAM')))
                print(f'  DEPTH {2 ** a:3d} x {w:2d} bits  {style:8s} LUT {luts:5d}  FF {ffs:5d}  {rams or "no RAM"}'
                      + (f'  other: {other}' if other else ''))
                bad |= not (rams or ffs)                   # the array must be in LUT RAM or in flip-flops
    print('fifo_budget: ' + ('FAIL (a style mapped to no cell)' if bad else 'done'))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
