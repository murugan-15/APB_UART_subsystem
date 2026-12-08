#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Merge the shard reports of apb_uart_rx's run E into one report (owner, 2026-12-08, "I accept both A and B").

    python3 scripts/shard_merge.py --out build/reports/sim_apb_uart_rx.txt SHARD_REPORT...
    python3 scripts/shard_merge.py --self-test

Each shard (make sim TEST=apb_uart_rx SHARD=k/n) prints its cover bins raw (COVERBIN <row> D<depth> <bin> <count>
<name>, bin "-" for a single scenario) and judges none of them. This script refuses unless it gets shards 1 to n of one
n, each with verdict PASS, one commit and one tool version, and one set of bins; then it judges every bin on the sum of
the shards and writes the COVER lines tb_row_chk's report() writes for a whole run, a FAIL line for each bin no shard
reached, and the verdict line (rule 8). Every merge first runs the self-test, which must see a planted missing bin, a
missing shard and a failing shard refused (rule 18). Exit 0 on PASS, 1 otherwise.
"""
import argparse
import re
import sys
import tempfile
from pathlib import Path


def merge(paths):
    """Returns (lines of the merged report, verdict)."""
    errs, shards, groups, scen, head, checks = [], {}, {}, {}, None, 0
    keysets = []
    for p in paths:
        t = Path(p).read_text()
        m = re.search(r'^SHARD (\d+)/(\d+)$', t, re.M)
        if not m:
            raise SystemExit(f'shard_merge: {p} has no SHARD k/n line')
        k, n = int(m[1]), int(m[2])
        if k in shards:
            raise SystemExit(f'shard_merge: shard {k} given twice')
        hd = [ln for ln in t.splitlines() if ln.startswith(('# commit:', '# tools:'))]
        if head is None:
            head = hd
        elif hd != head:
            raise SystemExit(f'shard_merge: {p} has another commit or tool version: {hd} against {head}')
        v = re.search(r'^# exit code (\d+); verdict (\w+)$', t, re.M)
        pc = re.search(r'^PASS (\d+) checks$', t, re.M)
        if not v or v[2] != 'PASS' or not pc:
            errs.append(f'FAIL merge: shard {k}/{n} did not pass ({p})')
        else:
            checks += int(pc[1])
        shards[k] = (n, p, t)
        keys = set()
        for row, d, b, c, name in re.findall(r'^COVERBIN (\S+) (D\d+) (\S+) (\d+) (.*)$', t, re.M):
            g = groups.setdefault((row, d, name), {})
            g[b] = g.get(b, 0) + int(c)
            keys.add((row, d, name, b))
        keysets.append((p, keys))
        for name, c in re.findall(r'^COVER (.*\S) +(\d+)$', t, re.M):
            scen[name] = scen.get(name, 0) + int(c)
    ns = {n for n, _, _ in shards.values()}
    if len(ns) != 1 or set(shards) != set(range(1, ns.pop() + 1)):
        raise SystemExit(f'shard_merge: shards {sorted(shards)} of n = {sorted(n for n, _, _ in shards.values())}: '
                         'every shard 1 to n of one n is needed')
    for p, keys in keysets[1:]:
        if keys != keysets[0][1]:
            raise SystemExit(f'shard_merge: {p} reports other cover bins than {keysets[0][0]}')
    out = [f'# shard {k}/{shards[k][0]}: {shards[k][1]}' for k in sorted(shards)]
    out += [ln for ln in shards[1][2].splitlines() if ln.startswith('SEED ')][:1]
    for (row, d, name), g in groups.items():
        if list(g) == ['-']:
            out.append(f'COVER {row:<12} {d:<4} {name:<52} {g["-"]}')
            if g['-'] == 0:
                errs.append(f'FAIL merge: scenario not reached: {row} {d} {name}')
            continue
        miss = [b for b, c in g.items() if c == 0]
        ms = f' missing: {" ".join(miss)}' if miss else ''
        out.append(f'COVER {row:<12} {d:<4} {name:<52} {len(g) - len(miss)} of {len(g)}{ms}')
        if miss:
            errs.append(f'FAIL merge: scenario not reached: {row} {d} {name}:{ms}')
    for name, c in scen.items():
        out.append(f'COVER {name:<48} {c}')
        if c == 0:
            errs.append(f'FAIL merge: scenario not reached: {name}')
    verdict = 'FAIL' if errs else 'PASS'
    out += errs
    out.append(f'PASS {checks} checks' if not errs else f'FAIL merge: {len(errs)} failures')
    return head + out, verdict


def self_test():
    """Planted errors: a bin no shard reached, a missing shard, a failing shard; and one good merge."""
    def rpt(k, n, bins, ok=True):
        lines = ['# commit: abc', '# tools: sim 1', 'SEED 1 (state 1)', f'SHARD {k}/{n}',
                 'COVER run E, DEPTH 16 (cycles)                   5']
        lines += [f'COVERBIN REQ-X D16 {b} {c} a group' for b, c in bins]
        lines += [f'COVERBIN REQ-Y D16 - {1 if k == 1 else 0} one scenario']
        lines += ['PASS 10 checks', f'# exit code 0; verdict {"PASS" if ok else "FAIL"}'] if ok else \
                 ['FAIL 1 of 10 checks failed', '# exit code 1; verdict FAIL']
        return '\n'.join(lines) + '\n'
    with tempfile.TemporaryDirectory() as d:
        def files(*texts):
            fs = []
            for i, t in enumerate(texts):
                f = Path(d) / f's{i}.txt'
                f.write_text(t)
                fs.append(f)
            return fs
        good = files(rpt(1, 2, [(0, 1), (1, 0)]), rpt(2, 2, [(0, 0), (1, 3)]))
        lines, v = merge(good)
        assert v == 'PASS' and 'COVER REQ-X        D16  a group' in '\n'.join(lines), 'good merge refused'
        _, v = merge(files(rpt(1, 2, [(0, 1), (1, 0)]), rpt(2, 2, [(0, 2), (1, 0)])))
        assert v == 'FAIL', 'a bin no shard reached was accepted'
        _, v = merge(files(rpt(1, 2, [(0, 1)]), rpt(2, 2, [(0, 1)], ok=False)))
        assert v == 'FAIL', 'a failing shard was accepted'
        try:
            merge(files(rpt(1, 3, [(0, 1)]), rpt(2, 3, [(0, 1)])))
            raise AssertionError('a missing shard was accepted')
        except SystemExit:
            pass
    print('shard_merge self-test: 4 cases as expected (a planted missing bin, a failing shard, a missing shard refused)')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out')
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('reports', nargs='*')
    a = ap.parse_args()
    self_test()
    if a.self_test:
        return 0
    lines, v = merge(a.reports)
    lines.append(f'# exit code {0 if v == "PASS" else 1}; verdict {v}')
    Path(a.out).write_text('\n'.join(lines) + '\n')
    print('\n'.join(ln for ln in lines if ln.startswith(('COVER', 'PASS', 'FAIL'))))
    print(f'{a.out}: {v}')
    return 0 if v == 'PASS' else 1


if __name__ == '__main__':
    sys.exit(main())
