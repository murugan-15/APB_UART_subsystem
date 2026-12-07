#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Generate and check the files made from the register map rdl/uart_regs.rdl (D-007, D-071).

Usage:  python3 scripts/rdl_gen.py            write rdl/gen/uart_regs.h, rdl/gen/uart_regs_pkg.sv and docs/register_map.md
        python3 scripts/rdl_gen.py --check    self-test, then refuse (exit 1) when
          R1  a generated file differs from what the pinned PeakRDL makes of the map now (stale or edited by hand);
          R2  a constant of the cycle model scripts/apb_slave_model.py (offsets, field masks, reset values; VERSION's
              value at the default DEPTH 16, D-104) differs from the map, so the model and the map cannot drift apart;
          R3  a generated file names an absolute path (PeakRDL prints its input path, so the files must not depend
              on where the repository is checked out);
          R4  docs/spec.md's REQ-RST-001 does not print the reset read values the map gives (BAUDDIV, STATUS,
              INT_STATUS: every field's reset value, live bits included; CTRL's fields and INT_EN).
The self-test plants one error of each kind (one changed character in a generated file; one model constant off
by one bit; one model reset value; the checkout path, and an absolute .rdl path of another checkout, in a generated file; a REQ-RST-001 reset value that differs from the map) and must see each refused before the real
check runs. rdl/gen/uart_regs_pkg.sv (D-108) is this script's own text from the compiled map, the constants the RTL
names package-qualified (conventions rule 1) and the testbenches import (offsets, field masks and positions, reset values), so R1 and R3 cover it as well. PeakRDL runs in the repository root on the relative path rdl/uart_regs.rdl.
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from systemrdl import RDLCompiler
from systemrdl.node import FieldNode, RegNode

ROOT = Path(__file__).resolve().parent.parent
RDL_REL = 'rdl/uart_regs.rdl'
RDL = ROOT / RDL_REL
OUTS = {'c-header': ROOT / 'rdl/gen/uart_regs.h', 'markdown': ROOT / 'docs/register_map.md'}
PKG = ROOT / 'rdl/gen/uart_regs_pkg.sv'


def generate(outdir):
    """Run each PeakRDL exporter into outdir; returns {committed path: generated text}."""
    res = {}
    for cmd, dest in OUTS.items():
        tmp = Path(outdir) / dest.name
        subprocess.run(['peakrdl', cmd, RDL_REL, '-o', str(tmp)], cwd=ROOT, check=True, capture_output=True, text=True)
        res[dest] = tmp.read_text()
    res[PKG] = sv_package(rdl_map())
    return res


def sv_package(regs):
    """D-108: the map as a SystemVerilog package; every name is REG_FIELD_{MSK,LSB,W,RST}, REG_{OFF,MASK,RST}."""
    out = ['// SPDX-License-Identifier: Apache-2.0', '// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan', '//',
           f'// Generated from {RDL_REL} by scripts/rdl_gen.py (`make rdl`, D-108). Do not edit: `make check-docs`',
           '// refuses a stale copy. VERSION_DEPTH_LOG2_RST is the default DEPTH 16; the RTL computes the field (D-104).',
           '// A package of constants: each user takes a few, so the unused ones are not a fault (the one waiver here).',
           '/* verilator lint_off UNUSEDPARAM */', '`default_nettype none', '', 'package uart_regs_pkg;', '']
    for reg, (off, fields) in regs.items():
        mask = rst = 0
        out.append(f'  // {reg}')
        out.append(f"  localparam logic [7:0]  {reg}_OFF = 8'h{off:02X};")
        for f, (m, r) in fields.items():
            lsb, w = (m & -m).bit_length() - 1, bin(m).count('1')
            mask |= m
            rst |= r << lsb
            out.append(f"  localparam logic [31:0] {reg}_{f}_MSK = 32'h{m:08X};")
            out.append(f'  localparam int unsigned {reg}_{f}_LSB = {lsb};')
            out.append(f'  localparam int unsigned {reg}_{f}_W   = {w};')
            out.append(f"  localparam logic [31:0] {reg}_{f}_RST = 32'h{r:08X};")
        out.append(f"  localparam logic [31:0] {reg}_MASK = 32'h{mask:08X};")
        out.append(f"  localparam logic [31:0] {reg}_RST  = 32'h{rst:08X};")
        out.append('')
    return '\n'.join(out + ['endpackage', '', '`default_nettype wire', '/* verilator lint_on UNUSEDPARAM */', ''])


def stale(gen, committed):
    """R1: the committed files that differ from the generated text."""
    return [f'R1 {p.relative_to(ROOT)}: differs from the map (run `make rdl`)'
            for p, text in gen.items() if committed.get(p) != text]


def absolute(gen):
    """R3: the generated files that print an absolute path (the checkout root, or any path from /)."""
    return [f'R3 {p.relative_to(ROOT)}: prints an absolute path' for p, text in gen.items()
            if str(ROOT) in text or re.search(r'(^|[\s(`"\'])(/|[A-Za-z]:[\\/])\S*\.rdl\b', text, re.M)]


def rdl_map():
    """{register: (offset, {field: (mask, reset)})} from the compiled map."""
    rdlc = RDLCompiler()
    rdlc.compile_file(str(RDL))
    top = rdlc.elaborate().top
    regs = {}
    for reg in top.descendants(unroll=True):
        if isinstance(reg, RegNode):
            fields = {f.inst_name: (((1 << f.width) - 1) << f.lsb, f.get_property('reset') or 0)
                      for f in reg.children() if isinstance(f, FieldNode)}
            regs[reg.inst_name] = (reg.address_offset, fields)
    return regs


def model_constants():
    """The model's view of the map, in the same shape as the facts rdl_map() gives (names as the map's)."""
    sys.path.insert(0, str(ROOT / 'scripts'))
    import apb_slave_model as m
    return {
        'offset': {n: getattr(m, n) for n in ('TXDATA', 'RXDATA', 'STATUS', 'CTRL', 'BAUDDIV', 'INT_EN', 'INT_STATUS',
                                                   'VERSION')},
        'mask': {('RXDATA', 'DATA'): 0xFF, ('RXDATA', 'FE'): m.FE_BIT, ('RXDATA', 'PE'): m.PE_BIT,
                 ('STATUS', 'TX_EMPTY'): m.S_TXE, ('STATUS', 'TX_FULL'): m.S_TXF, ('STATUS', 'RX_EMPTY'): m.S_RXE,
                 ('STATUS', 'RX_FULL'): m.S_RXF, ('STATUS', 'TX_IDLE'): m.TX_IDLE, ('STATUS', 'BAUD_PEND'): m.BAUD_PEND,
                 ('CTRL', 'TX_EN'): m.TX_EN, ('CTRL', 'RX_EN'): m.RX_EN, ('CTRL', 'PARITY_EN'): m.PAR_EN,
                 ('CTRL', 'PARITY_ODD'): m.PAR_ODD, ('CTRL', 'STOP2'): m.STOP2, ('CTRL', 'LOOPBACK'): m.LOOPBACK,
                 ('CTRL', 'RX_THR'): m.THR_MASK << m.THR_SHIFT, ('BAUDDIV', 'DIV'): m.BAUD_MASK,
                 ('INT_STATUS', 'TX_OVF'): m.TX_OVF, ('INT_STATUS', 'RX_OVR'): m.RX_OVR, ('INT_STATUS', 'FE'): m.FE,
                 ('INT_STATUS', 'PE'): m.PE, ('INT_STATUS', 'TX_DONE'): m.TX_DONE,
                 ('INT_STATUS', 'TX_EMPTY'): m.EN_TXE, ('INT_STATUS', 'RX_THR'): m.EN_THR,
                 ('INT_STATUS', 'RX_TIMEOUT'): m.EN_TMO,
                 ('INT_EN', 'TX_EMPTY'): m.EN_TXE, ('INT_EN', 'RX_THR'): m.EN_THR, ('INT_EN', 'RX_TIMEOUT'): m.EN_TMO,
                 ('INT_EN', 'TX_OVF'): m.TX_OVF << m.EN_SHIFT, ('INT_EN', 'RX_OVR'): m.RX_OVR << m.EN_SHIFT,
                 ('INT_EN', 'FE'): m.FE << m.EN_SHIFT, ('INT_EN', 'PE'): m.PE << m.EN_SHIFT,
                 ('INT_EN', 'TX_DONE'): m.TX_DONE << m.EN_SHIFT,
                 ('VERSION', 'MINOR'): 0xFF, ('VERSION', 'MAJOR'): 0xFF << m.V_MAJOR_SHIFT,
                 ('VERSION', 'DEPTH_LOG2'): 0xF << m.V_DEPTH_SHIFT, ('VERSION', 'ID'): 0xFF << m.V_ID_SHIFT},
        'regmask': {'CTRL': m.CTRL_MASK, 'INT_EN': m.INTEN_MASK, 'VERSION': m.READ_MASK[m.VERSION]},
        'sticky': m.STICKY,
        'reset': {'CTRL': m.CTRL_RST, 'BAUDDIV': m.BAUD_RST, 'INT_EN': 0, 'INT_STATUS': 0,
                  'VERSION': m.version_value(16)},                # the map's reset is the default DEPTH 16 (D-104)
    }


def drift(regs, mc):
    """R2: every model constant that differs from the map."""
    probs = []
    for n, off in mc['offset'].items():
        if regs.get(n, (None,))[0] != off:
            probs.append(f'R2 offset of {n}: model 0x{off:X}, map {regs.get(n, ("none",))[0]}')
    for (r, f), mask in mc['mask'].items():
        got = regs[r][1].get(f, (None,))[0]
        if got != mask:
            probs.append(f'R2 {r}.{f} mask: model 0x{mask:X}, map {got if got is None else hex(got)}')
    for r, mask in mc['regmask'].items():
        got = sum(m for m, _ in regs[r][1].values())
        if got != mask:
            probs.append(f'R2 {r} stored bits: model 0x{mask:X}, map 0x{got:X}')
    sticky = sum(mk for f, (mk, _) in regs['INT_STATUS'][1].items() if f not in ('TX_EMPTY', 'RX_THR', 'RX_TIMEOUT'))
    if sticky != mc['sticky']:
        probs.append(f'R2 INT_STATUS sticky bits: model 0x{mc["sticky"]:X}, map 0x{sticky:X}')
    for r, rst in mc['reset'].items():
        got = sum(v << ((mk & -mk).bit_length() - 1) for mk, v in regs[r][1].values()
                  if r != 'INT_STATUS' or mk & sticky)           # INT_STATUS: the model stores the sticky bits only
        if got != rst:
            probs.append(f'R2 {r} reset: model 0x{rst:X}, map 0x{got:X}')
    return probs


def reset_reads(regs):
    """{register: reset read value}: every field's reset value in place (live STATUS and INT_STATUS bits included)."""
    return {r: sum(v << ((mk & -mk).bit_length() - 1) for mk, v in f.values()) for r, (_, f) in regs.items()}


def spec_resets(regs, row):
    """R4: the strings REQ-RST-001 must print, each from the map."""
    rr = reset_reads(regs)
    want = [f"BAUDDIV at {rr['BAUDDIV']}", f"STATUS read returns 0x{rr['STATUS']:02X}",
            f"INT_STATUS read 0x{rr['INT_STATUS']:02X}", f"BAUDDIV {rr['BAUDDIV']}", f"STATUS 0x{rr['STATUS']:02X}",
            f"INT_STATUS 0x{rr['INT_STATUS']:02X}", f"RX_THR {regs['CTRL'][1]['RX_THR'][1]}", f"INT_EN at {rr['INT_EN']}"]
    want += [f"{f} {v}" for f, (_, v) in regs['CTRL'][1].items()]   # every CTRL field with its reset value
    return [f'R4 docs/spec.md REQ-RST-001 does not print "{w}" (the map\'s reset value)' for w in want if w not in row]


def spec_row():
    return re.search(r'^\| REQ-RST-001 \|.*$', (ROOT / 'docs/spec.md').read_text(), re.M).group(0)


def selftest(gen, regs, mc):
    """Each planted error must be refused: returns the names of the plants that were not."""
    import copy
    missed = []
    p = next(iter(gen))
    bad = dict(gen)
    bad[p] = gen[p].replace('0x', '0X', 1)
    if not stale(gen, bad):
        missed.append('R1 one changed character in a generated file')
    bad_mc = copy.deepcopy(mc)
    bad_mc['mask'][('INT_STATUS', 'TX_OVF')] <<= 1
    if not drift(regs, bad_mc):
        missed.append('R2 a model field mask off by one bit')
    bad_mc = copy.deepcopy(mc)
    bad_mc['reset']['BAUDDIV'] = 2
    if not drift(regs, bad_mc):
        missed.append('R2 a model reset value that differs from the map')
    bad = dict(gen)
    bad[p] = gen[p].replace(RDL_REL, str(RDL), 1) if RDL_REL in gen[p] else gen[p] + f'\n{RDL}\n'
    if not absolute(bad):
        missed.append('R3 the checkout path in a generated file')
    bad = dict(gen)
    bad[p] = gen[p] + '\n  - /srv/other/rdl/uart_regs.rdl\n'
    if not absolute(bad):
        missed.append('R3 an absolute path of another checkout in a generated file')
    if not spec_resets(regs, spec_row().replace('0x15', '0x05')):
        missed.append('R4 a STATUS reset value in REQ-RST-001 that differs from the map')
    return missed


def main():
    if any(a != '--check' for a in sys.argv[1:]):
        print(__doc__)
        return 2
    with tempfile.TemporaryDirectory() as d:
        gen = generate(d)
    if '--check' not in sys.argv:
        for p, text in gen.items():
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text)
        print('rdl_gen: wrote ' + ', '.join(str(p.relative_to(ROOT)) for p in gen))
        return 0
    regs, mc = rdl_map(), model_constants()
    missed = selftest(gen, regs, mc)
    print(f'rdl_gen self-test: {6 - len(missed)} of 6 planted errors refused' + ''.join(f'\n  MISSED {m}' for m in missed))
    committed = {p: p.read_text() if p.exists() else None for p in gen}
    n_drift = len(drift(regs, mc))
    probs = stale(gen, committed) + absolute(gen) + drift(regs, mc) + spec_resets(regs, spec_row())
    n_stale = len(stale(gen, committed))
    for p in probs:
        print('  ' + p)
    print(f'rdl_gen check: {"pass" if not probs else "FAIL"} ({len(regs)} registers, '
          f'{sum(len(f) for _, f in regs.values())} fields; {len(gen) - n_stale} of {len(gen)} generated files current; '
          f'{len(mc["mask"]) + len(mc["offset"]) + len(mc["reset"]) + len(mc["regmask"]) + 1} model constants compared, '
          f'{n_drift} differ)')
    return 1 if probs or missed else 0


if __name__ == '__main__':
    sys.exit(main())
