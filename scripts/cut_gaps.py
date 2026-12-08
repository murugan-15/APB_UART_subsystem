#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""cut_gaps.py: docs/cut_gaps.md generated from docs/spec.md for one release cut (D-101).

For every row of docs/spec.md at or below the cut, one gap row per verify method the cut does not define (v0.1: all but
sim and script; v0.5: formal, board and review), with the gate that evidences that method and the reason, both fixed
per method below. The limitations (what a defining method covers less widely than the requirement's range, though the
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
from cut_check import CUTS, DEFINING, spec_rows  # noqa: E402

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
    ],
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
            out.append(f'| {rid} | {m} | {GATE[m][0]} | owner | {GATE[m][1]} |\n')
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
    print(f'cut_gaps self-test: {n} of {len(plants)} planted errors refused; the correct fixture '
          f'{"passes" if ok else "FAILS"}')
    return ok and n == len(plants)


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
