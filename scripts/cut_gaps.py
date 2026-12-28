#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""cut_gaps.py: docs/cut_gaps.md generated from docs/spec.md for one release cut (D-101).

For every row of docs/spec.md at or below the cut, one gap row per verify method the cut does not define (v0.1: all but
sim and script; v0.5: formal, board and review), with the gate that evidences that method and the reason, both fixed
per method below (a method whose gate the cut itself closes, formal at v0.5, is written as `limitation D-101`: it is
defining only from v1.0, I1-411). The limitations (what a defining method covers less widely than the requirement's range, though the
cell is met) are fixed text, copied into the cut's CHANGELOG section. cut_check.py then decides, per row and method,
whether current evidence or the gap row stands (a gap row for a method that has evidence is not a claim of a gap).

Usage:  python3 scripts/cut_gaps.py --cut v0.1     write docs/cut_gaps.md
        python3 scripts/cut_gaps.py --check        refuse a docs/cut_gaps.md that differs from what its cut generates
        python3 scripts/cut_gaps.py --selftest     planted errors on a fixture, each must be refused
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cut_check import CUT_GATE, CUTS, DEFINING, spec_rows  # noqa: E402

PATH = os.path.join('docs', 'cut_gaps.md')
GATE = {   # method: (the gate whose work evidences it, the reason a cut before that gate states it as a gap)
    'assertion': (8, "the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101)"),
    'formal': (8, "the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing "
                  "prove run (conventions rule 13)"),
    'board': (10, "the cell's run on the Basys 3, the line captured and decoded by sigrok-cli (Tier 2, D-035)"),
    'review': (11, "the cell's written review by a second reader (D-015), in the readiness review (docs/design_review.md)"),
}
LIMITS = {   # cut: the limitations its CHANGELOG section states
    'v0.1': [
        'REQ-PAR-001 (DEPTH): every legal DEPTH (4 to 256) elaborates on Verilator, Icarus and Yosys (`make elab`); the '
        'whole block runs every run of `tb_apb_uart` at DEPTH 4 and 16, and only the lite run (reset, first reads, '
        'VERSION) at 8, 32, 64, 128 (`tb_apb_uart_legal`) and 256 (`tb_apb_uart`, with the unmapped-offset sweep); the '
        'FIFO alone runs at 4, 16 and 256 (`tb_uart_fifo`).',
        'REQ-PAR-002 (ADDR_W): every legal ADDR_W (5 to 32) elaborates on the three tools (`make elab`); simulation '
        'runs at 5 (the whole block, lite run with the unmapped-offset sweep), 12 (the whole block, every run) and 32 '
        '(uart_regs alone, `tb_uart_regs`). ADDR_W 6 to 11 and 13 to 31 are elaborated, not simulated.',
        'REQ-NF-001 and REQ-NF-004: the clock check, the latch check and the elaboration half run by `make clk-check`, '
        '`make lint`, `make elab` and `make cut` on the pinned tools; they are not claimed as CI evidence (the RTL '
        'workflow of D-111 is not part of the cut\'s evidence, D-101, and the light CI of D-015 runs no EDA tool).',
    ],
    'v1.0': [
        'REQ-ERR-016 is explicitly a pre-v1.0 rule (D-057). Its rejection simulation and assertion apply only to v0.1/v0.5; '
        'v1.0 stores legal LOOPBACK writes under REQ-FUNC-014. No v1.0 rejection pass is claimed.',
        'REQ-NF-001 is limited by its text to v0.1 and v0.5. D-051 makes v1.0 dual-clock; the older single-clock script '
        'and review methods do not apply to v1.0, whose CDC structure and review are covered by REQ-NF-002.',
        'REQ-FUNC-002: D-114 supersedes D-036 for v1.0 RX FIFO crossings. A same-physical-interval PCLK read and '
        'UART-domain push does not guarantee admission while the UART-local full flag remains set; this cut makes no '
        'v1.0 simulation or SVA claim for the older same-domain full-pop exception. Cross-domain FIFO order and '
        'full/drop behavior remain covered by the current REQ-IF-005 and REQ-NF-002 evidence.',
        'REQ-NF-003: no target-valid XC7A35T place-and-route timing-closure claim is made. The owner accepted the '
        'documented Tier 1/2 release basis under D-035; resource synthesis and functional board capture do not prove '
        '100 MHz timing closure. Vivado/Tier 3 evidence remains unavailable.',
    ],
}
APPROVED_METHOD_LIMITATIONS = {
    ('REQ-FUNC-002', 'sim'): 'D-114',
    ('REQ-FUNC-002', 'assertion'): 'D-114',
    ('REQ-NF-003', 'script'): 'D-035',
}
V1_LIMITATION_BY_ROW = {
    'REQ-NF-001': LIMITS['v1.0'][1],
    'REQ-FUNC-002': LIMITS['v1.0'][2],
    'REQ-NF-003': LIMITS['v1.0'][3],
}
HEAD = """<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Cut gaps

The requirement methods a release cut states as not yet evidenced, instead of claiming them (D-101). `scripts/cut_check.py`
refuses a cut whose rows of that cut have a required method with neither current evidence nor a row here, and a row
here whose gate is one the cut must close (v0.1: Gate 6, v0.5: Gate 8, v1.0: Gate 11). Generated from `docs/spec.md` by
`python3 scripts/cut_gaps.py --cut <cut>` (`make check-docs` refuses a stale file): one row per method of a row of the
cut that the cut does not define, its gate and reason fixed per method in the script; read by a second reader when the
cut is prepared, and listed in the cut's CHANGELOG limitations.

Cut: {cut}

| Row | Method | Gate | Owner | Reason |
|---|---|---|---|---|
"""


def generate(cut, spec_text):
    rows, probs = spec_rows(spec_text)
    if probs:
        raise ValueError('; '.join(probs))
    out = [HEAD.replace('{cut}', cut)]
    for rid, (ver, meths) in rows.items():
        if CUTS.index(ver) > CUTS.index(cut):
            continue
        for m in sorted(meths - DEFINING[cut], key=list(GATE).index):
            g = GATE[m][0]   # a method whose gate this cut closes is a limitation until the cut that defines it (D-101)
            out.append(f'| {rid} | {m} | {g if g > CUT_GATE[cut] else "limitation D-101"} | owner | {GATE[m][1]} |\n')
    if cut == 'v1.0':
        for (rid, meth), decision in APPROVED_METHOD_LIMITATIONS.items():
            if rid in rows and meth in rows[rid][1]:
                reason = V1_LIMITATION_BY_ROW[rid]
                out.append(f'| {rid} | {meth} | limitation {decision} | owner | {reason} |\n')
    out.append('\n## Limitations\n\nEach is met by the cell of its row and stated so that the cut claims no more than '
               'was run.\n\n')
    out += [f'- {x}\n' for x in LIMITS.get(cut, [])]
    return ''.join(out)


def stale(text, spec_text):
    """None if text is what its cut generates, else the problem."""
    m = re.search(r'^Cut: (v\d+\.\d+)$', text, re.M)
    if not m or m.group(1) not in CUTS:
        return f'{PATH}: no "Cut: vX.Y" line naming a known cut'
    if text != generate(m.group(1), spec_text):
        return f'{PATH}: stale: differs from `python3 scripts/cut_gaps.py --cut {m.group(1)}` (rerun it)'
    return None


def gate_problem(cut, text):
    """None if every gap row of text names what cut_check accepts for this cut (a gate after the cut's own gate, or a
    limitation decision), else the first problem (I1-411)."""
    for m in re.finditer(r'^\| (REQ-\S+) \| (\w+) \| ([^|]+) \|', text, re.M):
        g = m.group(3).strip()
        if not (g.startswith('limitation D-') or (g.isdigit() and int(g) > CUT_GATE[cut])):
            return f'{m.group(1)} {m.group(2)}: gate "{g}" is not after gate {CUT_GATE[cut]}, which {cut} closes'
    return None


def selftest():
    spec = ('| REQ-A-001 | x | b | v0.1 | sim, assertion, formal | c |\n| REQ-A-002 | x | b | v0.1 | script | c |\n'
            '| REQ-A-003 | x | b | v1.0 | sim, board | c |\n')
    good = generate('v0.1', spec)
    n, ok = 0, stale(good, spec) is None and '| REQ-A-001 | formal | 8 |' in good and 'REQ-A-003' not in good
    plants = [
        ('a gap row removed', good.replace('| REQ-A-001 | formal', '| REQ-A-001 | x'), spec),
        ('a row gaining a method in spec.md', good, spec.replace('script |', 'script, review |')),
        ('a gap row edited by hand', good.replace('| 8 | owner |', '| 9 | owner |', 1), spec),
        ('no cut line', good.replace('Cut: v0.1', 'Cut: v0.3'), spec),
        ('a generator that gaps a defining method', good.replace('| REQ-A-001 | assertion',
                                                                  '| REQ-A-001 | sim | 6 | owner | x |\n'
                                                                  '| REQ-A-001 | assertion'), spec),
    ]
    for name, text, sp in plants:
        if stale(text, sp):
            n += 1
        else:
            print(f'cut_gaps self-test: "{name}" not refused')
    allm = '| REQ-A-001 | x | b | v0.1 | sim, script, assertion, formal, board, review | c |\n'
    for cut in CUTS:   # a gap the cut itself must close would be refused by cut_check (I1-411)
        text = generate(cut, allm)
        if gate_problem(cut, text) or stale(text, allm) or (cut == 'v0.5' and '| REQ-A-001 | formal | limitation D-101 |' not in text):
            print(f'cut_gaps self-test: the {cut} gaps are not what cut_check accepts: {gate_problem(cut, text)}')
            ok = False
    if gate_problem('v0.5', generate('v0.5', allm).replace('limitation D-101', '8')):
        n += 1
    else:
        print('cut_gaps self-test: "a v0.5 formal gap naming gate 8" not refused')
    total = len(plants) + 1
    print(f'cut_gaps self-test: {n} of {total} planted errors refused; the correct fixture '
          f'{"passes" if ok else "FAILS"}')
    return ok and n == total


def main(argv):
    if argv == ['--selftest']:
        return 0 if selftest() else 1
    spec = open(os.path.join('docs', 'spec.md')).read()
    if argv == ['--check']:
        if not selftest():
            return 1
        e = stale(open(PATH).read() if os.path.exists(PATH) else '', spec)
        print(e or f'cut_gaps: {PATH} is current')
        return 1 if e else 0
    if len(argv) == 2 and argv[0] == '--cut' and argv[1] in CUTS:
        text = generate(argv[1], spec)
        open(PATH, 'w').write(text)
        print(f'cut_gaps: wrote {PATH} ({text.count(chr(10) + "| REQ-")} gap rows for {argv[1]})')
        return 0
    print(__doc__)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
