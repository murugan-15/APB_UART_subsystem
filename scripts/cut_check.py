#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""cut_check.py: may this commit be cut as release CUT? (D-101; D-003: only the claims its evidence supports)

Rows: every row of docs/spec.md whose version is at or below CUT (v0.1 < v0.5 < v1.0). Methods a cut requires of a
row, cumulative, and only those the row's verify column names (METHODS below): v0.1 sim; v0.5 adds assertion; v1.0
adds formal, board and review. For each (row, method) the check needs one of:
  evidence  for sim: a test tb/tests/tb_<t>.sv with a tag line "// Rows: <ID>, ..." whose reports
            build/reports/sim_<t>.txt and sim_<t>_icarus.txt both say "verdict PASS" and "# commit: <HEAD>" (not
            -dirty). Evidence of the other methods is read here when its first source exists (assertion: the
            checkers of Gate 5, tagged "// Rows:"; formal: the sby reports of Gate 8; board: the bring-up summary of
            Gate 10; review: docs/design_review.md of Gate 11); until then only a gap satisfies them.
  gap       a row of docs/cut_gaps.md: | ID | method | gate | owner | reason |, gate a number after the cut's gate,
            so the cut states it instead of claiming it.
Also: the working tree is clean, `make lint` and `make mutants` reports are current and pass, every test in tb/tests/
has a current passing report on both simulators (each cut reruns every earlier check, D-101), and CHANGELOG.md has a
"## <CUT>" section. A tag line names a row only when the test or checker meets the row's whole verify cell for that
method; partial work is not tagged (unit tests of one block carry no tag).

Usage:  python3 scripts/cut_check.py --cut v0.1       the check (exit 1 with every missing item listed)
        python3 scripts/cut_check.py --selftest       planted errors, each must be refused
"""
import glob
import os
import re
import subprocess
import sys

CUTS = ['v0.1', 'v0.5', 'v1.0']
METHODS = {'v0.1': {'sim'}, 'v0.5': {'sim', 'assertion'}, 'v1.0': {'sim', 'assertion', 'formal', 'board', 'review'}}
CUT_GATE = {'v0.1': 6, 'v0.5': 8, 'v1.0': 11}       # PLANS.md section 4: the gate whose exit allows the cut


def spec_rows(text):
    rows = {}
    for line in text.splitlines():
        m = re.match(r'^\| (REQ-[A-Z]+-\d{3}) \|', line)
        if m:
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            rows[m.group(1)] = (cells[3], {x.strip() for x in cells[4].split(',')})
    return rows


def tags(paths):
    out = {}
    for p in paths:
        for line in open(p):
            m = re.match(r'^\s*//\s*Rows:\s*(.*)$', line)
            if m:
                for rid in re.findall(r'REQ-[A-Z]+-\d{3}', m.group(1)):
                    out.setdefault(rid, []).append(p)
    return out


def report_ok(path, head):
    if not os.path.exists(path):
        return f'{path}: missing'
    t = open(path).read()
    m = re.search(r'^# commit: (\S+)', t, re.M)
    if not m or m.group(1) != head:
        return f'{path}: stamped {m.group(1) if m else "nothing"}, not {head}'
    if not re.search(r'verdict PASS|^LINT PASS|^MUTANTS PASS', t, re.M):
        return f'{path}: no passing verdict'
    return None


def gaps(text):
    out, bad = {}, []
    for line in text.splitlines():
        m = re.match(r'^\| (REQ-[A-Z]+-\d{3}) \|', line)
        if m:
            c = [x.strip() for x in line.strip().strip('|').split('|')]
            if len(c) != 5 or not c[2].isdigit() or not c[3] or not c[4]:
                bad.append(f'cut_gaps.md: {m.group(1)} must give method, gate (a number), owner and reason')
                continue
            out[(c[0], c[1])] = int(c[2])
    return out, bad


def check(cut, d):
    """d: spec, tests (name -> path), checkers (paths), reports (path -> text or None), gaps, changelog, head, clean."""
    probs = []
    if not d['clean']:
        probs.append('working tree not clean: a cut is made from a commit')
    rank = CUTS.index(cut)
    rows = {k: v for k, v in spec_rows(d['spec']).items() if v[0] in CUTS and CUTS.index(v[0]) <= rank}
    if not rows:
        probs.append('no rows found in docs/spec.md for this cut')
    for name in ('lint', 'mutants'):
        e = report_ok(f'build/reports/{name}.txt', d['head']) if d['reports'] is None else d['reports'].get(name)
        if e:
            probs.append(e)
    ok_tests = set()
    for t, path in d['tests'].items():
        es = [d['report'](f'build/reports/sim_{t}{s}.txt') for s in ('', '_icarus')]
        es = [e for e in es if e]
        probs += es
        if not es:
            ok_tests.add(path)
    sim_tags = tags(d['tests'].values()) if d['tags'] is None else d['tags']
    gap, bad = gaps(d['gaps'])
    probs += bad
    covered = met = 0
    for rid, (_, verify) in sorted(rows.items()):
        for meth in sorted(METHODS[cut] & verify):
            covered += 1
            ev = meth == 'sim' and any(p in ok_tests for p in sim_tags.get(rid, []))
            g = gap.get((rid, meth))
            if ev:
                met += 1
            elif g is None:
                probs.append(f'{rid} {meth}: no evidence and no gap in docs/cut_gaps.md')
            elif g <= CUT_GATE[cut]:
                probs.append(f'{rid} {meth}: gap names gate {g}, which this cut ({cut}, gate {CUT_GATE[cut]}) must close')
    if not re.search(rf'^## {re.escape(cut)}\b', d['changelog'], re.M):
        probs.append(f'CHANGELOG.md: no "## {cut}" section')
    return probs, len(rows), covered, met


def real(cut):
    head = subprocess.run(['git', 'rev-parse', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip()
    clean = subprocess.run(['git', 'status', '--porcelain'], capture_output=True, text=True).stdout.strip() == ''
    tests = {os.path.basename(p)[3:-3]: p for p in sorted(glob.glob('tb/tests/tb_*.sv'))}
    rd = (lambda p: open(p).read() if os.path.exists(p) else '')
    d = {'spec': rd('docs/spec.md'), 'tests': tests, 'reports': None, 'tags': None, 'gaps': rd('docs/cut_gaps.md'),
         'changelog': rd('CHANGELOG.md'), 'head': head, 'clean': clean, 'report': lambda p: report_ok(p, head)}
    return check(cut, d)


def selftest():
    spec = ('| REQ-A-001 | x | b | v0.1 | sim, assertion | c |\n| REQ-A-002 | x | b | v0.1 | sim | c |\n'
            '| REQ-A-003 | x | b | v1.0 | sim, formal | c |\n')
    good = {'spec': spec, 'tests': {'t': 'tb_t.sv'}, 'reports': {}, 'tags': {'REQ-A-001': ['tb_t.sv']},
            'gaps': '| REQ-A-002 | sim | 7 | owner | the block test waits for M2 |\n',
            'changelog': '## v0.1\n', 'head': 'abc', 'clean': True, 'report': lambda p: None}
    planted = [
        ('a row with no evidence and no gap', {'gaps': ''}),
        ('a gap that names a gate the cut must close', {'gaps': '| REQ-A-002 | sim | 5 | owner | r |\n'}),
        ('a gap with no owner', {'gaps': '| REQ-A-002 | sim | 7 |  | r |\n'}),
        ('a test report stamped by another commit or failing', {'report': lambda p: f'{p}: stamped xyz, not abc'}),
        ('a lint report that does not pass', {'reports': {'lint': 'build/reports/lint.txt: no passing verdict'}}),
        ('a dirty working tree', {'clean': False}),
        ('no CHANGELOG section for the cut', {'changelog': '## v0.5\n'}),
        ('evidence from a test whose report fails', {'report': lambda p: 'x' if 'sim_t' in p else None,
                                                     'gaps': ''}),
    ]
    probs, *_ = check('v0.1', good)
    if probs:
        print('cut_check self-test: the correct fixture fails:', probs)
        return False
    n = 0
    for name, change in planted:
        p, *_ = check('v0.1', {**good, **change})
        if p:
            n += 1
        else:
            print(f'cut_check self-test: not refused: {name}')
    print(f'cut_check self-test: {n} of {len(planted)} planted errors refused; the correct fixture passes')
    return n == len(planted)


def main(argv):
    if argv == ['--selftest']:
        return 0 if selftest() else 1
    if len(argv) != 2 or argv[0] != '--cut' or argv[1] not in CUTS:
        print(__doc__)
        return 2
    if not selftest():
        return 1
    probs, nrows, covered, met = real(argv[1])
    for p in probs:
        print('  ' + p)
    print(f'cut_check {argv[1]}: {"pass" if not probs else "FAIL"} ({nrows} rows; {met} of {covered} row methods '
          f'with current evidence; {len(probs)} problems)')
    return 0 if not probs else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
