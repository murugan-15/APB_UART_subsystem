#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Tier 1 resource report (v1.0, conventions section 6, D-072, D-117): Yosys synth_xilinx on apb_uart at DEPTH 16 and 256.

Flow: read the generated package and rtl/*.sv, `chparam DEPTH`, `synth_xilinx -top apb_uart -family xc7 -flatten`, then
`stat`. The target is the Xilinx 7 series cell library (LUT1..6, FDRE/FDCE/FDPE, RAM32M/RAM64M, RAMB*, CARRY4, MUXF7/F8)
of the project's FPGA (Artix-7 XC7A35T, D-002); the counts are Yosys pre-place-and-route estimates, never Vivado results.
No device is selected: Yosys does not fit the design, so no utilisation percentage is claimed. IBUF/OBUF/BUFG are the
pads synth_xilinx adds and are not counted. INV cells are listed apart: Vivado absorbs them into LUT1.

Checks (each run must pass):
  - the mapped netlist holds no block RAM (RAMB*, FIFO*, URAM*) and no latch (LD*), and no unmapped `$` cell;
  - the FIFO storage is distributed RAM (RAM32M/RAM64M/...: at least one, D-072);
  - the stat parsed (LUT and flop counts above zero);
  - every Yosys warning is one of ALLOWED_WARNINGS;
  - the total LUT count (logic LUTs + INV + the LUT6s of each RAM32M/RAM64M, four each per UG953 [R13]; Yosys's own LUT
    count excludes the RAM primitives, so nothing is counted twice) and the flop count are within the limits of the limits file, when it exists. The limits are OI-14, set by the owner:
    with no file the script reports "limits not set" and does not end in PASS.

Usage: synth_check.py [--rtl DIR] [--out DIR] [--limits FILE] [--depths 16,256]
       synth_check.py --selftest    planted violations on fixture statistics, each must be refused for its own reason
Last line: "RESULT PASS", "RESULT LIMITS_NOT_SET" or "RESULT FAIL"; exit 0 only on PASS.
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys

ALLOWED_WARNINGS = {   # exact text of the benign Yosys warnings, with the reason each is allowed
    'ABC: Warning: The network is combinational.': 'ABC maps a combinational network at the end of synth_xilinx; no flop is in that part',
}
PADS = {'IBUF', 'OBUF', 'BUFG'}
RAM_LUTS = {'RAM32M': 4, 'RAM64M': 4}   # SliceM LUT6s one primitive occupies, UG953 [R13] (RAM32M and RAM64M entries); a RAM type not listed is refused


def parse_stat(text):
    """cell type -> count from the last design-total block of a Yosys `stat` (flattened: the single top module)."""
    cells = {}
    for n, cell in re.findall(r'^\s+(\d+)\s+(\$?[A-Za-z][A-Za-z0-9_$]*)\s*$', text, re.M):
        if cell not in ('wires', 'cells', 'ports', 'wire'):
            cells[cell] = cells.get(cell, 0) + int(n)
    return cells


def summarize(cells):
    c = {k: v for k, v in cells.items() if k not in PADS and k != '$scopeinfo'}
    r = {
        'lut': sum(v for k, v in c.items() if re.fullmatch(r'LUT[1-6]', k)),
        'inv': c.get('INV', 0),
        'ram_lut': sum(RAM_LUTS.get(k, 0) * v for k, v in c.items()),
        'unknown_ram': sorted(k for k in c if re.fullmatch(r'RAM(32|64|128|256)[A-Z0-9]*', k) and k not in RAM_LUTS),
        'ff': sum(v for k, v in c.items() if re.fullmatch(r'FD[A-Z]*', k)),
        'dram': sum(v for k, v in c.items() if re.fullmatch(r'RAM(32|64|128|256)[A-Z0-9]*', k)),
        'bram': sum(v for k, v in c.items() if re.match(r'(RAMB|FIFO|URAM)', k)),
        'latch': sum(v for k, v in c.items() if re.fullmatch(r'LD[A-Z]*', k)),
        'unmapped': sorted(k for k in c if k.startswith('$')),
        'cells': c,
    }
    r['lut_total'] = r['lut'] + r['inv'] + r['ram_lut']   # logic LUTs + INV (one LUT1 each, an upper bound) + the RAM primitives' LUT6s
    return r


def judge(depth, cells, warnings, limits):
    """Problems for one configuration: a list of FAIL strings (empty = structure and limits pass); limits None = not set."""
    s = summarize(cells)
    p = []
    if s['lut'] == 0 or s['ff'] == 0:
        p.append(f'DEPTH {depth}: no LUT or flop found in the statistics (lut {s["lut"]}, ff {s["ff"]}): nothing was measured')
    if s['bram']:
        p.append(f'DEPTH {depth}: block RAM in the mapped netlist ({s["bram"]} cells): D-072 requires none')
    if not s['dram']:
        p.append(f'DEPTH {depth}: no distributed RAM (RAM32M/RAM64M) in the mapped netlist: the FIFO storage is not in LUT RAM (D-072)')
    if s['unknown_ram']:
        p.append(f'DEPTH {depth}: RAM primitive(s) {", ".join(s["unknown_ram"])} have no LUT cost in RAM_LUTS: the total cannot be computed')
    if s['latch']:
        p.append(f'DEPTH {depth}: {s["latch"]} latch cells (REQ-NF-004)')
    if s['unmapped']:
        p.append(f'DEPTH {depth}: unmapped cells {", ".join(s["unmapped"])}')
    for w in warnings:
        if w not in ALLOWED_WARNINGS:
            p.append(f'DEPTH {depth}: unexpected Yosys warning: {w}')
    if limits is not None:
        lim = limits.get(str(depth))
        for res in ('lut_total', 'ff'):
            if not lim or not isinstance(lim.get(res), int):
                p.append(f'DEPTH {depth}: no {res} limit in the limits file')
            elif s[res] > lim[res]:
                p.append(f'DEPTH {depth}: {res.upper()} {s[res]} exceeds the limit {lim[res]}')
    return p


def load_limits(text, depths):
    """(limits, None) from the JSON text of the limits file, or (None, the problem). Strict: every depth asked for must
    have exactly the keys lut_total and ff, each a positive integer (a bool is not one); anything else is refused."""
    try:
        d = json.loads(text)
    except ValueError as e:
        return None, f'limits file is not valid JSON: {e}'
    if not isinstance(d, dict):
        return None, 'limits file is not a JSON object'
    for dep in depths:
        e = d.get(str(dep))
        if not isinstance(e, dict):
            return None, f'limits file has no entry for DEPTH {dep}'
        if set(e) != {'lut_total', 'ff'}:
            return None, f'limits file DEPTH {dep}: keys must be exactly lut_total and ff, found {sorted(e)}'
        for k, v in e.items():
            if not isinstance(v, int) or isinstance(v, bool) or v <= 0:
                return None, f'limits file DEPTH {dep}: {k} must be a positive integer, found {v!r}'
    extra = sorted(set(d) - {str(x) for x in depths})
    if extra:
        return None, f'limits file has entries for unrequested depths {extra}'
    return d, None


def synth(files, depth, out):
    os.makedirs(out, exist_ok=True)
    stat, net = os.path.join(out, f'stat_{depth}.txt'), os.path.join(out, f'netlist_{depth}.v')
    cmd = (f'read_verilog -sv {" ".join(files)}; chparam -set DEPTH {depth} apb_uart; '
           f'synth_xilinx -top apb_uart -family xc7 -flatten; write_verilog -noattr {net}; tee -q -o {stat} stat')
    r = subprocess.run(['yosys', '-p', cmd], capture_output=True, text=True, check=False)
    with open(os.path.join(out, f'yosys_{depth}.log'), 'w', encoding='utf-8') as f:
        f.write(r.stdout + r.stderr)
    if r.returncode:
        return None, [], f'yosys stopped at DEPTH {depth}: {(r.stdout + r.stderr).strip().splitlines()[-1]}'
    warns = sorted({m.group(1).strip() for m in re.finditer(r'^(?:\d+\. )?(.*Warning:.*)$', r.stdout + r.stderr, re.M)})
    with open(stat, encoding='utf-8') as f:
        return parse_stat(f.read()), warns, None


def selftest():
    base = {'LUT2': 70, 'LUT5': 50, 'FDCE': 120, 'FDRE': 24, 'RAM32M': 4, 'CARRY4': 25, 'IBUF': 50, 'BUFG': 1}
    lim = {'16': {'lut_total': 200, 'ff': 200}}
    ok_warn = ['ABC: Warning: The network is combinational.']
    cases = [   # name, cells, warnings, limits, substring of the expected problem (None: must pass)
        ('the correct fixture', base, ok_warn, lim, None),
        ('LUT limit violated', base, ok_warn, {'16': {'lut_total': 100, 'ff': 200}}, 'DEPTH 16: LUT_TOTAL 136 exceeds the limit 100'),
        ('flop limit violated', base, ok_warn, {'16': {'lut_total': 200, 'ff': 100}}, 'DEPTH 16: FF 144 exceeds the limit 100'),
        ('no limit for a resource', base, ok_warn, {'16': {'lut_total': 200}}, 'no ff limit'),
        ('no limits for the depth', base, ok_warn, {'256': {'lut_total': 1, 'ff': 1}}, 'no lut_total limit'),
        ('block RAM', dict(base, RAMB18E1=2), ok_warn, lim, 'block RAM in the mapped netlist'),
        ('FIFO in flops (no distributed RAM)', {k: v for k, v in base.items() if k != 'RAM32M'}, ok_warn, lim,
         'no distributed RAM'),
        ('LUT limit met by logic LUTs alone but exceeded by the total', dict(base, RAM32M=40), ok_warn, {'16': {'lut_total': 200, 'ff': 200}},
         'DEPTH 16: LUT_TOTAL 280 exceeds the limit 200'),
        ('a RAM primitive with no LUT cost', dict(base, RAM128X1S=1), ok_warn, lim, 'have no LUT cost'),
        ('a latch', dict(base, LDCE=1), ok_warn, lim, '1 latch cells'),
        ('an unmapped cell', dict(base, **{'$mem_v2': 1}), ok_warn, lim, 'unmapped cells $mem_v2'),
        ('a new warning', base, ok_warn + ['Warning: Replacing memory x with list of registers'], lim, 'unexpected Yosys warning'),
        ('empty statistics', {}, ok_warn, lim, 'nothing was measured'),
        ('statistics with pads only', {'IBUF': 3, 'OBUF': 2}, ok_warn, lim, 'nothing was measured'),
    ]
    bad = 0
    for name, cells, warns, limits, want in cases:
        probs = judge(16, cells, warns, limits)
        good = (not probs) if want is None else any(want in x for x in probs)
        bad += not good
        print(f'  {"ok  " if good else "FAIL"} {name}: {probs[0] if probs else "passes"}')
    good = '{"16": {"lut_total": 300, "ff": 190}, "256": {"lut_total": 450, "ff": 210}}'
    lcases = [   # name, text, substring of the problem (None: accepted)
        ('the approved limits file', good, None),
        ('limits not JSON', '{"16": ', 'not valid JSON'),
        ('limits not an object', '[1, 2]', 'not a JSON object'),
        ('limits without a depth', '{"16": {"lut_total": 300, "ff": 190}}', 'no entry for DEPTH 256'),
        ('limits with a missing key', good.replace('"ff": 190', '"x": 190'), 'keys must be exactly'),
        ('limits with an extra key', good.replace('"ff": 190', '"ff": 190, "bram": 0'), 'keys must be exactly'),
        ('limits with a string value', good.replace('300', '"300"'), 'must be a positive integer'),
        ('limits with a zero value', good.replace('"ff": 210', '"ff": 0'), 'must be a positive integer'),
        ('limits with a bool value', good.replace('"ff": 210', '"ff": true'), 'must be a positive integer'),
        ('limits for an unrequested depth', good[:-1] + ', "32": {"lut_total": 1, "ff": 1}}', 'unrequested depths'),
    ]
    for name, text, want in lcases:
        _, prob = load_limits(text, [16, 256])
        good_case = prob is None if want is None else (prob is not None and want in prob)
        bad += not good_case
        print(f'  {"ok  " if good_case else "FAIL"} {name}: {prob or "accepted"}')
    n_all = len(cases) + len(lcases) + 1
    if parse_stat('garbage\nno cells here\n') != {}:
        print('  FAIL parse_stat reads cells from malformed text')
        bad += 1
    print(f'synth_check self-test: {n_all - bad} of {n_all} planted errors refused or correct case passed')
    return bad == 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--rtl', default='rtl')
    ap.add_argument('--out', default='build/synth')
    ap.add_argument('--limits', default='scripts/synth_limits_v1.json')
    ap.add_argument('--depths', default='16,256')
    ap.add_argument('--selftest', action='store_true')
    a = ap.parse_args()
    if a.selftest:
        return 0 if selftest() else 1
    if not selftest():
        return 1
    depths = [int(x) for x in a.depths.split(',')]
    limits = None
    if os.path.exists(a.limits):
        with open(a.limits, encoding='utf-8') as f:
            limits, prob = load_limits(f.read(), depths)
        if prob:
            print(f'FAIL: {prob}')
            print('RESULT FAIL')
            return 1
        print(f'limits: {a.limits} (OI-14, approved by the owner; v1.0 D-117): ' + '; '.join(
            f'DEPTH {d}: total LUT <= {limits[str(d)]["lut_total"]}, FF <= {limits[str(d)]["ff"]}' for d in depths))
    files = ['rdl/gen/uart_regs_pkg.sv'] + sorted(glob.glob(os.path.join(a.rtl, '*.sv')))
    allp = []
    for d in depths:
        cells, warns, err = synth(files, d, a.out)
        if err:
            allp.append(err)
            print(f'FAIL: {err}')
            continue
        s = summarize(cells)
        mem = ', '.join(f'{k} {v}' for k, v in sorted(s['cells'].items()) if re.match(r'RAM|FIFO|URAM', k)) or 'none'
        print(f'DEPTH {d}: LUT {s["lut"]} (+{s["inv"]} INV, +{s["ram_lut"]} in RAM primitives = {s["lut_total"]} LUT total) FF {s["ff"]} distributed RAM {s["dram"]} block RAM {s["bram"]} '
              f'latches {s["latch"]} CARRY4 {s["cells"].get("CARRY4", 0)} MUXF7/F8 '
              f'{s["cells"].get("MUXF7", 0)}/{s["cells"].get("MUXF8", 0)}; memory cells: {mem}; warnings {len(warns)}')
        for w in warns:
            print(f'  warning ({"allowed: " + ALLOWED_WARNINGS[w] if w in ALLOWED_WARNINGS else "NOT ALLOWED"}): {w}')
        for pr in judge(d, cells, warns, limits):
            print(f'FAIL: {pr}')
            allp.append(pr)
    if allp:
        print('RESULT FAIL')
        return 1
    if limits is None:
        print(f'limits: not set ({a.limits} absent; OI-14 is the owner\'s): structure checks pass, no limit is applied')
        print('RESULT LIMITS_NOT_SET')
        return 1
    print('RESULT PASS')
    return 0


if __name__ == '__main__':
    sys.exit(main())
