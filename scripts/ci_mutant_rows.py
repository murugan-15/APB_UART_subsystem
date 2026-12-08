#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""ci_mutant_rows.py: which rows of tb/mutants/mutants.txt a change can affect (CI workflow B, D-111).

Prints ALL, NONE, or the comma-separated row names for `make mutants M=...`. Conservative: a row's outcome depends on
everything its test compiles (inputs_hash.sh: every rtl/ file, rdl/gen, tb/common, assertions), the Makefile, the
scripts a simulation or a row runs, the toolchain and the row itself, so any change to those gives ALL. Only three
kinds of change select rows: a test file tb/tests/tb_<t>.sv (the rows of test <t>), a patch tb/mutants/<n>.patch (the
rows named <n>) and an added or changed line of tb/mutants/mutants.txt (the rows of that name). A path on the NO_EFFECT
list selects nothing; every other path, an unknown base commit or an unreadable file gives ALL, so a doubt never
omits a row.

Usage:  python3 scripts/ci_mutant_rows.py <base-sha> <head-sha>
        python3 scripts/ci_mutant_rows.py --selftest
"""
import re
import subprocess
import sys

ROWS = 'tb/mutants/mutants.txt'
NO_EFFECT_PREFIX = ('docs/', 'LICENSES/', 'constraints/', 'tb/probes/', 'release/')
NO_EFFECT_FILE = {
    'README.md', 'CHANGELOG.md', 'LICENSE', 'REUSE.toml', 'ruff.toml', '.gitignore', 'requirements-tools.txt',
    '.github/workflows/checks.yml', '.github/workflows/full.yml',
    # scripts no simulation or mutant row runs (lint, elaboration, clock, document and cut checks)
    'scripts/check_docs.py', 'scripts/cut_check.py', 'scripts/cut_gaps.py', 'scripts/rdl_gen.py',
    'scripts/clk_check.py', 'scripts/elab_check.py', 'scripts/reg_out_check.py', 'scripts/slang_check.py',
    'scripts/probe.sh', 'scripts/ci_mutant_rows.py',
    # the lint and clock checks' fixtures, which no row uses
    'tb/mutants/lint_twin.sv', 'tb/mutants/lint_latch.sv', 'tb/mutants/clk_two.sv', 'tb/mutants/clk_latch.sv', 'tb/mutants/clk_comb_latch.sv', 'tb/mutants/yosys_twin.sv',
}


def rows_of(text):
    """{line: name} for each row line of mutants.txt."""
    out = {}
    for line in text.splitlines():
        if line.strip() and not line.lstrip().startswith('#') and len(line.split()) >= 5:
            out[' '.join(line.split())] = line.split()[0]
    return out


def select(changed, base_rows, head_rows):
    """ALL, NONE or a sorted list of names. changed: paths; *_rows: mutants.txt text at base and head (None: unknown)."""
    names = set()
    by_test = {}
    for line, n in rows_of(head_rows).items():
        by_test.setdefault(line.split()[2], set()).add(n)
    for f in changed:
        if f in NO_EFFECT_FILE or f.startswith(NO_EFFECT_PREFIX):
            continue
        m = re.fullmatch(r'tb/tests/tb_(\w+)\.sv', f)
        if m:
            names |= by_test.get(m.group(1), set())
            continue
        m = re.fullmatch(r'tb/mutants/(\w+)\.patch', f)
        if m:
            names.add(m.group(1))
            continue
        if f == ROWS:
            if base_rows is None:
                return 'ALL'
            old = rows_of(base_rows)
            names |= {n for line, n in rows_of(head_rows).items() if line not in old}
            continue
        return 'ALL'
    return sorted(names) if names else 'NONE'


def git(*a):
    r = subprocess.run(['git', *a], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def main(argv):
    if argv == ['--selftest']:
        return 0 if selftest() else 1
    if len(argv) != 2:
        print(__doc__)
        return 2
    base, head = argv
    diff = None if re.fullmatch(r'0*', base) else git('diff', '--name-only', base, head)
    head_rows = git('show', f'{head}:{ROWS}')
    if diff is None or head_rows is None:
        print('ALL')                       # no usable base (a new branch, a force push): every row
        return 0
    got = select([f for f in diff.splitlines() if f], git('show', f'{base}:{ROWS}'), head_rows)
    print(got if isinstance(got, str) else ','.join(got))
    return 0


def selftest():
    rows = ('a patch uart_fifo rule-18 caught\nb patch apb_uart REQ-IF-001 caught\n'
            'b sva apb_uart REQ-IF-001 caught\nc patch uart_baud rule-18 caught\n')
    cases = [   # name, changed, base rows, head rows, expected
        ('an RTL file', ['rtl/uart_fifo.sv'], rows, rows, 'ALL'),
        ('the shared checker', ['tb/common/tb_row_chk.svh'], rows, rows, 'ALL'),
        ('an assertion file', ['assertions/row_sva_rst.svh'], rows, rows, 'ALL'),
        ('the Makefile', ['Makefile'], rows, rows, 'ALL'),
        ('a script a row runs', ['scripts/mutant_row.sh'], rows, rows, 'ALL'),
        ('the installer', ['scripts/install_toolchain.sh'], rows, rows, 'ALL'),
        ('the toolchain action', ['.github/actions/eda-toolchain/action.yml'], rows, rows, 'ALL'),
        ('an unknown path', ['newdir/x.txt'], rows, rows, 'ALL'),
        ('a test file', ['tb/tests/tb_apb_uart.sv'], rows, rows, ['b']),
        ('a patch', ['tb/mutants/c.patch'], rows, rows, ['c']),
        ('a changed row line', [ROWS], rows, rows.replace('c patch uart_baud', 'c patch uart_sync2'), ['c']),
        ('an added row', [ROWS], rows, rows + 'd TB_X uart_fifo rule-3 not-run\n', ['d']),
        ('mutants.txt with no base', [ROWS], None, rows, 'ALL'),
        ('documents only', ['docs/spec.md', 'README.md'], rows, rows, 'NONE'),
        ('a document and an RTL file', ['docs/spec.md', 'rtl/apb_uart.sv'], rows, rows, 'ALL'),
    ]
    n = 0
    for name, ch, b, h, want in cases:
        got = select(ch, b, h)
        if got == want:
            n += 1
        else:
            print(f'ci_mutant_rows self-test: "{name}" gave {got}, not {want}')
    print(f'ci_mutant_rows self-test: {n} of {len(cases)} cases as expected (every doubt gives ALL)')
    return n == len(cases)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
