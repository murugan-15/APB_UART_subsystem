#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""check_docs.py: the project documents agree with each other and with the repository.

Checks (each prints one line per problem; exit 1 if any):
  1. every decision record has all eight fields and a date, and the ids run D-001, D-002, ...
  2. every D-NNN, BUG-NNN and probe pNN cited in docs/, README.md and tb/probes/README.md exists
     (bug_log.md is not searched for probes: its first entries use the Mac suite's numbers)
  3. every probe directory appears in scripts/probe.sh, tb/probes/expected.txt and the README table
  4. every numbered rule of conventions section 2.2 cites a probe or a bug-log entry
  5. conventions section 7 and the Makefile list the same implemented targets
  6. conventions, project_status and the README quote the probe baseline that expected.txt holds:
     PASS, FAIL and UNAVAIL counts, the number of checks, and (conventions, README) of probes;
     project_status also gives the right short form (P / F / U), self-test count and last decision,
     and conventions the number of rules in .svlint.toml
  7. no comment in a SystemVerilog or .vlt file starts with the word "verilator" unless it is a
     pragma: Verilator reads such a comment as one and stops (conventions section 2.4)
  8. docs/spec.md (D-021, layout D-023): every requirement is a table row whose ID cell is REQ-<AREA>-NNN,
     unique, in a table with the columns ID, Requirement, Basis, Stage, Verify method and "How would you
     verify it?". The Requirement holds exactly one "shall" and no vague word (should, may, TBD, TBC, etc.,
     and/or, as appropriate); the Basis names at least one of [Rn §x] (Rn in the references of
     context_note.md or spec.md), D-NNN (in decisions.md) or "seed: <item>" (a feature-table area or a
     draft register of uart_spec_seed.md), every reference it names exists, and it never names the study
     material (guide, cards, Doubts, MCQ, a study Set); the Stage is v0.1, v0.5 or v1.0 (D-003); the
     Verify method lists sim, assertion, formal, board, script (D-067) or review, with at least one of the first five
     (review never stands alone); the last cell is neither empty nor a placeholder. spec.md has the sections
     Assumptions (A-NN, with the impact if wrong), Non-goals (NG-NN, with a basis), Unsupported behaviour
     (UB-NN, with what happens) and Open items (OI-NN, naming who decides and a gate from 2 to 12); an empty
     section says "None.". Before spec.md exists the self-test runs the check on a built-in fixture.
  9. every unchecked item of project_status.md "Open decisions" names who decides (owner) and when (a gate 2 to 12,
     or "after v1.0"), as AGENTS.md section 12 asks of open questions (Gate 2 exit check, rules R-22).
Not checked (read these by eye): a second, stale quote beside a correct one; whether a cited probe
tests the claim that cites it; tool versions in section 1.1; numbers a probe asserts (38 of 40).

  scripts/check_docs.py            check the repository
  scripts/check_docs.py --selftest plant one error per check in memory; each must be reported
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PRAGMAS = ('lint_off', 'lint_on', 'lint_save', 'lint_restore', 'coverage_off', 'coverage_on', 'tracing_off',
           'tracing_on', 'public', 'public_flat', 'public_flat_rd', 'public_flat_rw', 'no_inline_module',
           'inline_module', 'no_inline_task', 'sc_bv', 'sformat', 'clock_enable', 'split_var', 'isolate_assignments')
FIELDS = ('Date:', 'Phase:', 'Decision:', 'Alternatives:', 'Reason:', 'Impact:', 'Decided by:', 'Supersedes:')


def load():
    names = {'dec': 'docs/decisions.md', 'conv': 'docs/conventions.md', 'st': 'docs/project_status.md',
             'bug': 'docs/bug_log.md', 'readme': 'tb/probes/README.md', 'sh': 'scripts/probe.sh',
             'exp': 'tb/probes/expected.txt', 'mk': 'Makefile', 'top': 'README.md', 'sv': '.svlint.toml',
             'seed': 'docs/uart_spec_seed.md', 'ctx': 'docs/context_note.md'}
    t = {k: (ROOT / v).read_text(encoding='utf-8') for k, v in names.items()}
    spec = ROOT / 'docs/spec.md'
    t['spec'] = spec.read_text(encoding='utf-8') if spec.exists() else None
    t['probes'] = sorted(d.name for d in (ROOT / 'tb/probes').glob('p[0-9][0-9]_*'))
    t['hdl'] = {str(f.relative_to(ROOT)): f.read_text(encoding='utf-8', errors='replace')
                for d in ('rtl', 'tb', 'formal', 'assertions') for f in sorted((ROOT / d).rglob('*'))
                if f.suffix in ('.sv', '.svh', '.v', '.vlt') and 'mac_suite' not in f.parts}
    return t


def check(t):
    probs = []
    recs = [r for r in re.findall(r'^### (D-\d{3}) — (.+)\n((?:(?!^### ).+\n)+)', t['dec'], re.M) if '<title>' not in r[1]]
    ids = [r[0] for r in recs]
    if ids != [f'D-{i:03d}' for i in range(1, len(ids) + 1)]:
        probs.append(f'1 decisions.md: ids are not D-001 .. D-{len(ids):03d} in order: {ids}')
    for i, _title, body in recs:
        for f in FIELDS:
            if f not in body:
                probs.append(f'1 {i}: field "{f}" missing')
        if not re.search(r'Date:\s+20\d\d-\d\d-\d\d', body):
            probs.append(f'1 {i}: no date')
    known_p = {p[:3] for p in t['probes']}
    conv_rules = t['conv'].split('### 2.3')[0] + t['conv'].split('## 3. RTL')[-1]      # 2.3 and 2.4 cite the Mac suite's own probe numbers
    for name, text in (('conventions.md', t['conv']), ('project_status.md', t['st']), ('decisions.md', t['dec']),
                       ('bug_log.md', t['bug']), ('tb/probes/README.md', t['readme']), ('README.md', t['top'])):
        for d in sorted(set(re.findall(r'\bD-\d{3}\b', text))):
            if d not in ids:
                probs.append(f'2 {name}: cites {d}, which is not in decisions.md')
        for b in sorted(set(re.findall(r'\bBUG-\d{3}\b', text))):
            if f'### {b}' not in t['bug']:
                probs.append(f'2 {name}: cites {b}, which is not in bug_log.md')
        body = conv_rules if name == 'conventions.md' else text
        if name != 'bug_log.md':
            for p in sorted(set(re.findall(r'\bp\d\d(?=\b|_)', body))):       # p16 and p16_struct_port alike
                if p not in known_p:
                    probs.append(f'2 {name}: cites probe {p}, which has no directory in tb/probes/')
    for p in t['probes']:
        for name, text in (('scripts/probe.sh', t['sh']), ('tb/probes/expected.txt', t['exp']), ('tb/probes/README.md', t['readme'])):
            if p not in text:
                probs.append(f'3 probe {p} is missing from {name}')
    rules = re.findall(r'^(\d+)\. \*\*(.+?)(?=^\d+\. \*\*|^\*\*[A-Z]|^### |\Z)', t['conv'].split('### 2.2 Rules')[1].split('### 2.3')[0], re.M | re.S)
    for n, body in rules:
        if not re.search(r'\bp\d\d\b|BUG-\d{3}', body):
            probs.append(f'4 conventions rule {n} cites no probe and no bug')
    targets = set(re.findall(r'^([a-z][a-z0-9-]*):', t['mk'], re.M)) - {'help'}
    rows = re.findall(r'^\| `make ([a-z][a-z0-9-]*)[^|]*\|.*\| (yes|planned) \|$', t['conv'], re.M)
    for name, state in rows:
        if (state == 'yes') != (name in targets):
            probs.append(f'5 make {name}: conventions says "{state}", the Makefile {"has" if name in targets else "lacks"} it')
    for name in sorted(targets - {r[0] for r in rows}):
        probs.append(f'5 make {name}: in the Makefile but not in conventions section 7')
    n_pass, n_fail, n_un = (len(re.findall(rf' {k}$', t['exp'], re.M)) for k in ('PASS', 'FAIL', 'UNAVAIL'))
    base = f'{n_pass} PASS / {n_fail} FAIL'
    total = n_pass + n_fail + n_un
    # the UNAVAIL count is written "0 UNAVAIL", or "known tool limits / 0 UNAVAIL" in project_status
    full = re.compile(rf'{n_pass} PASS / {n_fail} FAIL(?: known tool limits)? / {n_un} UNAVAIL\S* \(?(?:over )?{total} checks')
    for name, text in (('conventions.md', t['conv']), ('project_status.md', t['st']), ('README.md', t['top'])):
        if not full.search(text):
            probs.append(f'6 {name}: does not quote the baseline in expected.txt ({base} / {n_un} UNAVAIL over {total} checks)')
    for name, text, phrase in (('README.md', t['top'], f'{len(t["probes"])} small tests'),
                               ('conventions.md', t['conv'], f'{total} checks, {len(t["probes"])} probes')):
        if phrase not in text:
            probs.append(f'6 {name}: does not say "{phrase}"')
    for name, text in t['hdl'].items():
        for n, line in enumerate(text.splitlines(), 1):
            m = re.match(r'\s*(?://|/\*)\s*verilator\b\s*(\w*)', line, re.I)
            if m and m.group(1) not in PRAGMAS:
                probs.append(f'7 {name}:{n}: a comment starts with "verilator"; Verilator will read it as a pragma')
    for short in re.findall(r'`make probe` (\d+ / \d+ / \d+)', t['st']):
        if short != f'{n_pass} / {n_fail} / {n_un}':
            probs.append(f'6 project_status.md: quotes `make probe` {short}; expected.txt holds {n_pass} / {n_fail} / {n_un}')
    n_mut = len(mutations(t))
    for a, b in re.findall(r'self-test (\d+) of (\d+)', t['st']):
        if (int(a), int(b)) != (n_mut, n_mut):
            probs.append(f'6 project_status.md: says self-test {a} of {b}; check_docs has {n_mut} planted errors')
    if ids and f'(D-001 to {ids[-1]})' not in t['st']:
        probs.append(f'6 project_status.md: does not say the decisions run "(D-001 to {ids[-1]})"')
    n_sv = len(re.findall(r'^[a-z_]+ = true', t['sv'], re.M))
    for n in re.findall(r'each of its (\d+) rules', t['conv']):
        if int(n) != n_sv:
            probs.append(f'6 conventions.md: says svlint has {n} rules; .svlint.toml switches on {n_sv}')
    if t['spec'] is not None:
        probs += check_spec(t, ids)
    sec = t['st'].split('## Open decisions', 1)[-1].split('\n## ', 1)[0]
    for item in re.findall(r'^- \[ \] (.+(?:\n {6}.+)*)', sec, re.M):
        txt = ' '.join(item.split())
        gate = re.search(r'\bGate ([2-9]|1[0-2])\b|after v1\.0', txt)
        if 'owner' not in txt or not gate:
            probs.append(f'9 project_status.md: open item without {"owner" if "owner" not in txt else "a gate"}: {txt[:70]}')
    return probs, (len(ids), len(t['probes']), len(rules), base)


STUDY = re.compile(r'\b(guide|cards?|doubts?|MCQ|cheat sheet|learning[_ ]log|checkpoint|Set (?:0|L\d|M0|G1|CP))\b|uart_(?:guide|cards|doubts)|docs/practice|mcq_', re.I)
FIXTURE = """# Fixture (check_docs self-test only)

Status (fixture): 4 requirements.

## Requirements

| ID | Requirement | Basis | Stage | Verify method | How would you verify it? |
|---|---|---|---|---|---|
| REQ-IF-001 | The slave shall complete a transfer in two cycles when PREADY is held high. | [R4 §3.1]; seed: Bus | v0.1 | sim, assertion | directed test: one write, one read, cycle count |
| REQ-FUNC-001 | The transmitter shall send the data bits LSB first. | seed: Frame | v0.1 | sim | line monitor decodes a known byte |
| REQ-RST-001 | Reset shall assert asynchronously and release synchronously. | D-001 | v0.1 | formal, review | assertion on the reset synchronizer |
| REQ-PAR-001 | The parity bit shall be the XOR \\| reduction of the data bits for even parity. | seed: Frame | v0.1 | sim | compare with ^data in the scoreboard |

## Assumptions

| ID | Assumption | Impact if wrong |
|---|---|---|
| A-01 | PCLK runs at 100 MHz on the board. | divisor table changes |

## Non-goals

| ID | Non-goal | Basis |
|---|---|---|
| NG-01 | Hardware flow control (RTS/CTS). | seed: non-goals |

## Unsupported behaviour

| ID | Behaviour | What happens |
|---|---|---|
| UB-01 | A transfer whose PADDR changes between Setup and Access. | the Access cycle is answered as its signals stand |

## Open items

| ID | Item | Affects | Decides | Gate |
|---|---|---|---|---|
| OI-01 | FIFO storage type | area and the read path | owner | 3 |
"""
AREAS = {'FUNC', 'IF', 'TIM', 'RST', 'ERR', 'PAR', 'NF'}              # PLANS.md Phase 2
VAGUE = re.compile(r'\b(?:should|may|TBD|TBC|etc|and/or|as appropriate)\b', re.I)
PLACEHOLDER = re.compile(r'^\W*$|\b(?:TBD|TBC|to be (?:decided|defined|determined|confirmed))\b|^(?:n/?a|none)\W*$', re.I)
STAGES = {'v0.1', 'v0.5', 'v1.0'}
METHODS = {'sim', 'assertion', 'formal', 'board', 'script', 'review'}   # script: D-067
RUN = {'sim', 'assertion', 'formal', 'board', 'script'}                        # a test, an assertion or a formal property (AGENTS.md §12)
COLS = ('id', 'requirement', 'basis', 'stage', 'verify method', 'how would you verify it?')
SECTIONS = (                                                          # (heading, ID form, required columns)
    ('Assumptions', r'A-\d{2}', ('id', 'assumption', 'impact if wrong')),
    ('Non-goals', r'NG-\d{2}', ('id', 'non-goal', 'basis')),
    ('Unsupported behaviour', r'UB-\d{2}', ('id', 'behaviour', 'what happens')),
    ('Open items', r'OI-\d{2}', ('id', 'item', 'affects', 'decides', 'gate')),
)


def tables(text):
    for block in re.findall(r'^(\|.+\|\n\|[-| :]+\|\n(?:\|.+\|\n?)*)', text, re.M):
        rows = [[c.strip().replace('\\|', '|') for c in re.split(r'(?<!\\)\|', r.strip()[1:-1])]   # an escaped \| stays in its cell
                for r in block.strip().splitlines()]
        yield [h.lower() for h in rows[0]], [r + [''] * (len(rows[0]) - len(r)) for r in rows[2:]]


def section(text, name):
    m = re.search(rf'^## {name}\s*\n(.*?)(?=^## |\Z)', text, re.M | re.S)
    return m.group(1) if m else None


def basis_problems(rid, basis, ids, refs, items):
    """Each ';'-separated part of a Basis is exactly one [Rn §x], one D-NNN or one "seed: <item>"."""
    probs = []
    parts = [x.strip() for x in basis.split(';') if x.strip()]
    if not parts:
        probs.append(f'8 spec.md: {rid}: the Basis names no [Rn §x], D-NNN or "seed: <item>"')
    for part in parts:
        m_r = re.fullmatch(r'\[(R\d+) §\s?\d[^\];,\[]*\]', part)          # a section number, not a placeholder
        m_d = re.fullmatch(r'D-\d{3}', part)
        m_s = re.fullmatch(r'seed: (.+)', part)
        if m_r:
            if m_r.group(1) not in refs:
                probs.append(f'8 spec.md: {rid}: the Basis cites {m_r.group(1)}, which is in no reference list')
        elif m_d:
            if part not in ids:
                probs.append(f'8 spec.md: {rid}: the Basis cites {part}, which is not in decisions.md')
        elif m_s:
            if m_s.group(1).strip().lower() not in items:
                probs.append(f'8 spec.md: {rid}: the Basis cites "seed: {m_s.group(1).strip()}", which is no seed area, register or "non-goals"')
        else:
            probs.append(f'8 spec.md: {rid}: the Basis part "{part}" is not one [Rn §x], one D-NNN or one "seed: <item>"')
    m = STUDY.search(basis)
    if m:
        probs.append(f'8 spec.md: {rid}: the Basis names the study material ("{m.group()}"; D-021)')
    return probs


def check_spec(t, ids):
    probs, seen = [], set()
    refs = set(re.findall(r'^\| (R\d+) \|', t['ctx'] + '\n' + t['spec'], re.M))
    seed_feat = t['seed'].split('## Proposed feature set')[1].split('\n## ')[0]
    seed_map = t['seed'].split('## Draft register map')[1].split('\n## ')[0]
    items = {c.strip().lower() for c in re.findall(r'^\| ([^|]+?) \|', seed_feat, re.M)} - {'area', '---'}
    items |= {c.strip().lower() for c in re.findall(r'^\| 0x[0-9A-F]+ \| (\w+) \|', seed_map, re.M)}
    items.add('non-goals')
    for head, body in tables(t['spec']):
        if 'requirement' not in head and not any(r[0].startswith('REQ') for r in body):
            continue
        missing = [c for c in COLS if c not in head]
        if missing:
            probs.append(f'8 spec.md: a requirement table lacks the column(s) {", ".join(missing)}')
            continue
        col = {c: head.index(c) for c in COLS}
        for r in body:
            cell = {c: r[i] for c, i in col.items()}
            rid, req = cell['id'], cell['requirement']
            m = re.fullmatch(r'REQ-([A-Z]+)-\d{3}', rid)
            if not m or m.group(1) not in AREAS:
                probs.append(f'8 spec.md: {rid}: the ID is not REQ-<AREA>-NNN with an area of PLANS.md Phase 2 ({", ".join(sorted(AREAS))})')
            if rid in seen:
                probs.append(f'8 spec.md: {rid}: the ID is used twice')
            seen.add(rid)
            n_shall = len(re.findall(r'\bshall\b', req))
            if n_shall != 1:
                probs.append(f'8 spec.md: {rid}: the Requirement holds {n_shall} "shall", not exactly one')
            m = VAGUE.search(req)
            if m:
                probs.append(f'8 spec.md: {rid}: the Requirement uses the vague word "{m.group()}"')
            probs += basis_problems(rid, cell['basis'], ids, refs, items)
            if cell['stage'] not in STAGES:
                probs.append(f'8 spec.md: {rid}: the Stage "{cell["stage"]}" is not v0.1, v0.5 or v1.0 (D-003)')
            meths = [x.strip() for x in cell['verify method'].split(',') if x.strip()]
            if not meths or any(x not in METHODS for x in meths):
                probs.append(f'8 spec.md: {rid}: the Verify method "{cell["verify method"]}" is not a list of {", ".join(sorted(METHODS))}')
            elif not RUN & set(meths):
                probs.append(f'8 spec.md: {rid}: the Verify method has no sim, assertion, formal, board or script (review never stands alone)')
            if PLACEHOLDER.match(cell['how would you verify it?']):
                probs.append(f'8 spec.md: {rid}: the "How would you verify it?" cell is empty or a placeholder')
    for rid in sorted(set(re.findall(r'\bREQ-[A-Z]+-\d{3}\b', t['spec'])) - seen):
        probs.append(f'8 spec.md: {rid} appears outside a requirement table and is defined in none (a requirement lives in a table row)')
    if not seen:
        probs.append('8 spec.md: no requirement row (an ID cell REQ-<AREA>-NNN in a table with the D-023 columns)')
    st = re.search(r'^Status \([^)]*\): (\d+) requirements', t['spec'], re.M)   # VL-16: the count went stale once
    if not st:
        probs.append('8 spec.md: no "Status (<date>): <n> requirements" line')
    elif int(st.group(1)) != len(seen):
        probs.append(f'8 spec.md: the status says {st.group(1)} requirements, the tables hold {len(seen)}')
    for name, form, cols in SECTIONS:
        sec = section(t['spec'], name)
        if sec is None:
            probs.append(f'8 spec.md: no "## {name}" section')
            continue
        tabs = list(tables(sec))
        if not tabs and sec.strip().lower() != 'none.':
            probs.append(f'8 spec.md: "{name}" has no table (write "None." if it is empty)')
        for head, body in tabs:
            missing = [c for c in cols if c not in head]
            if missing:
                probs.append(f'8 spec.md: the {name} table lacks the column(s) {", ".join(missing)}')
                continue
            sids = []
            for r in body:
                sid = r[head.index('id')]
                sids.append(sid)
                if not re.fullmatch(form, sid):
                    probs.append(f'8 spec.md: {name} row "{sid}": the ID is not of the form {form}')
                for c in cols[1:]:
                    if PLACEHOLDER.match(r[head.index(c)]):
                        probs.append(f'8 spec.md: {name} {sid}: the {c} cell is empty or a placeholder')
                if name == 'Open items' and not re.fullmatch(r'[2-9]|1[0-2]', r[head.index('gate')]):
                    probs.append(f'8 spec.md: open item {sid}: the gate "{r[head.index("gate")]}" is not a gate from 2 to 12')
                if name == 'Non-goals':
                    probs += basis_problems(sid, r[head.index('basis')], ids, refs, items)
            if len(sids) != len(set(sids)):
                probs.append(f'8 spec.md: an ID of {name} is used twice')
    return probs


# one planted error per check: (name, key of the text to change, old, new, the check that must report it)
def mutations(t):
    last = re.findall(r'^### (D-\d{3}) ', t['dec'], re.M)[-1]
    base = re.search(r'\d+ PASS / \d+ FAIL', t['conv']).group()
    return [
        ('a decision without its Reason', 'dec', 'Reason:', 'Because:', '1'),
        ('a stale requirement count in the spec status', 'spec', '4 requirements', '3 requirements', '8'),
        ('an open item that names no decider', 'st', '- [ ] Soft CPU running the C driver on the board — owner,', '- [ ] Soft CPU running the C driver on the board —', '9'),
        ('an open item that names no gate', 'st', 'Gate 5 at the start of the v1.0 pass (D-087;\n      structures D-084) (Gate 2 exit check, records R-02)', 'at the start of the v1.0 pass (D-087;\n      structures D-084)', '9'),
        ('a decision that does not exist', 'st', last, 'D-999', '2'),
        ('a probe that does not exist', 'readme', 'p01_sv_basics', 'p99_nothing', '2'),
        ('a probe left out of the baseline', 'exp', 'p02_interfaces', 'pXX_interfaces', '3'),
        ('a rule with no probe', 'conv', '(p03)', '', '4'),
        ('a target claimed but not implemented', 'mk', 'license:', 'licence:', '5'),
        ('a stale baseline', 'st', base, '1 PASS / 1 FAIL', '6'),
        ('a stale number of checks', 'conv', re.search(r'\((\d+ checks), \d+ probes', t['conv']).group(1), '1 checks', '6'),
        ('a probe that does not exist, cited by a decision', 'dec', 'p17 to p23', 'p17 to p93', '2'),
        ('a decision that does not exist, cited by the README', 'top', 'D-003', 'D-903', '2'),
        ('a stale short baseline in the status file', 'st', '`make probe` ' + re.search(r'`make probe` (\d+ / \d+ / \d+)', t['st']).group(1), '`make probe` 1 / 1 / 1', '6'),
        ('a stale self-test count', 'st', 'self-test ', 'self-test 3 of 3, not ', '6'),
        ('a stale last decision', 'st', f'(D-001 to {last})', '(D-001 to D-002)', '6'),
        ('a comment that Verilator reads as a pragma', 'hdl', None, None, '7'),
        ('a stale number of svlint rules', 'conv', 'each of its ', 'each of its 99 rules, not ', '6'),
        ('a requirement with an empty basis', 'spec', '| seed: Frame |', '|  |', '8'),
        ('a requirement based on the study guide', 'spec', '| D-001 |', '| D-001; guide Set L4 |', '8'),
        ('a requirement based on a study file by name', 'spec', '| D-001 |', '| D-001; docs/practice/uart_guide.md |', '8'),
        ('a requirement citing a decision that does not exist', 'spec', '| D-001 |', '| D-999 |', '8'),
        ('a requirement citing a reference in no list', 'spec', '[R4 §3.1]', '[R99 §3.1]', '8'),
        ('a requirement citing a reference with no section', 'spec', '[R4 §3.1]', '[R4]', '8'),
        ('a requirement citing a second, unchecked seed item', 'spec', 'seed: Frame |', 'seed: Frame, Framing |', '8'),
        ('a requirement citing no seed item', 'spec', 'seed: Frame', 'seed: Framing', '8'),
        ('a requirement ID used twice', 'spec', 'REQ-FUNC-001', 'REQ-IF-001', '8'),
        ('a requirement ID mistyped', 'spec', 'REQ-FUNC-001', 'REG-FUNC-001', '8'),
        ('a requirement ID with an area PLANS.md does not name', 'spec', 'REQ-FUNC-001', 'REQ-FRM-001', '8'),
        ('a requirement with no verify question', 'spec', '| line monitor decodes a known byte |', '|  |', '8'),
        ('a requirement with a placeholder verify question', 'spec', '| line monitor decodes a known byte |', '| TBD |', '8'),
        ('a requirement table without a Basis column', 'spec', '| Basis | Stage', '| Source | Stage', '8'),
        ('a requirement without "shall"', 'spec', 'The transmitter shall send', 'The transmitter sends', '8'),
        ('a requirement with two "shall"', 'spec', 'LSB first.', 'LSB first and shall stop.', '8'),
        ('a requirement with a vague word', 'spec', 'when PREADY is held high', 'when PREADY may be held high', '8'),
        ('a requirement with no release stage', 'spec', '| seed: Frame | v0.1 |', '| seed: Frame | soon |', '8'),
        ('a requirement with an unknown verify method', 'spec', '| v0.1 | sim |', '| v0.1 | testing |', '8'),
        ('a requirement verified by review alone', 'spec', '| formal, review |', '| review |', '8'),
        ('a requirement with script misspelled (D-067)', 'spec', '| formal, review |', '| scrpt, review |', '8'),
        ('a spec without an Assumptions section', 'spec', '## Assumptions', '## Notes', '8'),
        ('an assumption with no impact', 'spec', '| divisor table changes |', '|  |', '8'),
        ('an assumption ID not of the form A-NN', 'spec', '| A-01 |', '| A1 |', '8'),
        ('a spec without a Non-goals section', 'spec', '## Non-goals', '## Later', '8'),
        ('a spec without an Unsupported behaviour section', 'spec', '## Unsupported behaviour', '## Other', '8'),
        ('an Open items section with no table', 'spec', '| ID | Item | Affects | Decides | Gate |\n|---|---|---|---|---|\n', '', '8'),
        ('an open item decided by nobody', 'spec', '| owner | 3 |', '| TBD | 3 |', '8'),
        ('an open item at a gate that does not exist', 'spec', '| owner | 3 |', '| owner | 99 |', '8'),
        ('a requirement written as a bullet, outside any table', 'spec', '## Assumptions', '- REQ-ERR-009: the UART shall flag a break.\n\n## Assumptions', '8'),
        ('a verify question that is a placeholder sentence', 'spec', '| line monitor decodes a known byte |', '| TBD later. |', '8'),
        ('a reference with a placeholder section', 'spec', '[R4 §3.1]', '[R4 §x]', '8'),
    ]


def selftest():
    t0, fails = load(), 0
    t0['spec'] = FIXTURE                      # the self-test tests the checker: check 8 always runs on the fixture,
    #                                           never on the real spec.md (read of the step-0 fixes, fixes6b finding 1)
    clean, _ = check(t0)
    false_pos = [x for x in clean if x.startswith('8 ')]   # the correct fixture must pass check 8 (fixes7 finding 4)
    print(f'{"PASS" if not false_pos else "FAIL"}   the correct fixture passes check 8' + ''.join('\n       ' + x for x in false_pos))
    fails += bool(false_pos)
    for name, key, old, new, kind in mutations(t0):
        t = dict(t0)
        if key == 'hdl':                      # plant the comment in a copy of the first HDL file
            first = sorted(t['hdl'])[0]
            t['hdl'] = dict(t['hdl'], **{first: '// Verilator must reject this file.\n' + t['hdl'][first]})
            hit = [p for p in check(t)[0] if p.startswith(kind + ' ') and p not in clean]
            print(f'{"PASS" if hit else "MISS"}   {name}')
            fails += not hit
            continue
        if old not in t[key]:
            print(f'SETUP  {name}: anchor not found')
            fails += 1
            continue
        t[key] = t[key].replace(old, new)
        hit = [p for p in check(t)[0] if p.startswith(kind + ' ') and p not in clean]
        print(f'{"PASS" if hit else "MISS"}   {name}')
        fails += not hit
    n = len(mutations(t0))
    missed = fails - bool(false_pos)
    print(f'check_docs self-test: {"pass" if not fails else "FAIL"} ({n - missed} of {n} caught'
          f'{"" if not false_pos else "; the correct fixture fails check 8"})')
    return 1 if fails else 0


def main(argv):
    if '--selftest' in argv:
        return selftest()
    probs, (n_dec, n_probe, n_rule, base) = check(load())
    for p in probs:
        print(p)
    print(f'check_docs: {"pass" if not probs else "FAIL"} ({n_dec} decisions, {n_probe} probes, {n_rule} rules, baseline {base})')
    return 1 if probs else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
