#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""tx_decode.py: REQ-FUNC-015's independent decoder, sigrok-cli's UART decoder (probe p20) on uart_tx.

`make sim TEST=apb_uart` runs the test with +txdec=<dir>; each bench's tb_row_chk then writes, in <dir>,
  tx_D<DEPTH>.vcd     uart_tx as each falling edge samples it, a one-signal VCD (timescale 1 ns), from the pin alone;
  tx_D<DEPTH>.frames  one line per frame the TX frame tracker saw whole with neither TX_EN cleared nor a format
                      field written since its pop (the frames REQ-FUNC-015 names): pop time, end time (ns, the falling
                      edges of the pop cycle and of the frame's last cycle), the popped byte (hex), PARITY_EN,
                      PARITY_ODD, STOP2 as the pop cycle starts, and the divisor the model gives the frame.
For each DEPTH and each (format, divisor) of its frames, one decoder run: a VCD holding uart_tx inside those frames'
windows and 1 outside them (every other frame masked), decoded at the format and 100 MHz / (16 x divisor). The
decoded bytes must equal the popped bytes in order, with no parity error and no frame error. libsigrokdecode 0.5.3's
UART decoder (sigrok-cli 0.7.2) offers at most 1.5 stop bits: for STOP2 it checks the first stop bit; the second is the tracker's and the
SVA's (cycle by cycle).

  tx_D<DEPTH>.frames also ends with `END <ns>`, written only by report() (tb_row_chk.svh): a run that stopped earlier
  (a +stop_row stop, the watchdog, any $fatal) has none.

  scripts/tx_decode.py <dir> [DEPTH ...]   prints one DECODE line per run, FAIL lines and NOTJUDGED lines; exit 1 on a
      failure or a file not judged. The DEPTHs are the ones the bench must have written (make sim passes TX_DEPTHS): a
      missing one, and a file of any other DEPTH, is a FAIL; each must be a legal DEPTH (REQ-PAR-001), else exit 2.
      A frames file without its END marker prints "NOTJUDGED decode REQ-FUNC-015: run did not reach report()": no
      FAIL line (the run never gave the decoder a whole file, so REQ-FUNC-015 was not seen failing and mutant_row.sh
      counts no catch), and never a pass (exit 1; the simulator's own exit code and FAIL lines decide the verdict).
      With the marker, no whole frame, a frame past the VCD's end, a missing VCD and every decoder mismatch stay FAIL.
  scripts/tx_decode.py --self-test   only the self-test below, one line per case
Every run of <dir> first runs the self-tests: synthetic frames through the same decoder and the same verdict (judge()) must
show each check seen failing (a wrong byte, a flipped parity bit, a first stop bit of 0, each refused for its own reason)
and a correct frame accepted (I1-1002). A second stop bit of 0 at 8N2 and 8E2 is accepted: the decoder checks only the
first (above); the self-test records that limit. A self-test failure prints "SELFTEST FAIL" lines, never "FAIL decode",
so it is not counted as a catch of REQ-FUNC-015 (mutant_row.sh), and the exit is 1 before any file of <dir> is read. A second
self-test (contract_selftest) runs run() on fixture files: complete, no marker, marker and no frame, marker and a
mismatch, a frame past the VCD's end, a missing, an unexpected and a not-judged DEPTH (I1-1001, I1-1008).
Its planted error is the mutant msb_first with plant "sigrok" (tb/mutants/mutants.txt): only a FAIL line marked
[sigrok] counts there.
"""
import contextlib
import glob
import io
import os
import re
import subprocess
import sys
import tempfile

PCLK_HZ = 100_000_000          # the benches' PCLK (always #5, tb_apb_uart_bench.svh)
ROW = 'REQ-FUNC-015'


def read_vcd(path):
    """The (time ns, value) changes of the single signal '!' and the end time."""
    ch, t, end = [], 0, 0
    with open(path, encoding='utf-8') as f:
        for ln in f:
            w = ln.strip()
            if w.startswith('#'):
                t = end = int(w[1:])
            elif len(w) == 2 and w[1] == '!':
                ch.append((t, w[0]))
    return ch, end


def read_frames(path):
    """The frames of a frames file and its completion marker: the time of its `END <ns>` line, or None. Only
    report() writes that line (tb_row_chk.svh), so a run that stopped earlier has none."""
    fr, end = [], None
    with open(path, encoding='utf-8') as f:
        for ln in f:
            w = ln.split()
            if len(w) == 7:
                fr.append((int(w[0]), int(w[1]), int(w[2], 16), int(w[3]), int(w[4]), int(w[5]), int(w[6])))
            elif len(w) == 2 and w[0] == 'END' and w[1].isdigit():
                end = int(w[1])
    return fr, end


def fmt_name(pe, po, s2):
    return '8' + ('O' if pe and po else 'E' if pe else 'N') + ('2' if s2 else '1')


def masked(ch, wins, end):
    """uart_tx inside the windows, 1 outside: a VCD body (list of (time, value))."""
    out, i, cur, last = [(0, '1')], 0, '1', '1'
    for a, b in wins:
        while i < len(ch) and ch[i][0] <= a:
            cur = ch[i][1]
            i += 1
        seq = [(a, cur)]
        while i < len(ch) and ch[i][0] < b:
            seq.append(ch[i])
            cur = ch[i][1]
            i += 1
        seq.append((b, '1'))
        for t, v in seq:
            v = v if v in '01' else 'x'
            if v != last:
                out.append((t, v))
                last = v
    out.append((end, None))
    return out


def write_vcd(path, body):
    with open(path, 'w', encoding='utf-8') as f:
        f.write('$timescale 1ns $end\n$scope module top $end\n$var wire 1 ! tx $end\n$upscope $end\n'
                '$enddefinitions $end\n')
        for t, v in body:
            f.write(f'#{t}\n' + (f'{v}!\n' if v is not None else ''))


def decode(body, pe, po, s2, div, tmp):
    write_vcd(tmp, body)
    baud = round(PCLK_HZ / (16 * div))
    par = 'none' if not pe else 'odd' if po else 'even'
    stop = '1.5' if s2 else '1.0'
    r = subprocess.run(['sigrok-cli', '-I', 'vcd', '-i', tmp, '-P',
                        f'uart:rx=tx:baudrate={baud}:parity={par}:stop_bits={stop}:format=hex',
                        '-A', 'uart=rx-data:rx-parity-err:rx-warnings'],
                       capture_output=True, text=True, check=False)
    data, errs = [], []
    for ln in (r.stdout + r.stderr).splitlines():
        m = re.match(r'uart-1: ([0-9A-F]{2})$', ln.strip())   # a data byte; any other line is a parity or frame error
        if m:
            data.append(int(m.group(1), 16))
        elif ln.strip():
            errs.append(ln.strip())
    return data, errs, r.returncode


def judge(data, errs, rc, exp):
    """The verdict of one decoder run: the reasons it fails (empty: it matches). run() and the self-test share it."""
    bad = []
    if rc != 0:
        bad.append(f'sigrok-cli exit {rc}')
    bad += errs[:3]
    if data != exp:
        k = next((i for i, (x, y) in enumerate(zip(data, exp, strict=False)) if x != y), min(len(data), len(exp)))
        got = f'{data[k]:02X}' if k < len(data) else 'none'
        want = f'{exp[k]:02X}' if k < len(exp) else 'none'
        bad.append(f'{len(data)} bytes decoded for {len(exp)} popped; first difference at frame {k}: '
                   f'decoded {got}, popped {want}')
    return bad


def synth(byte, pe, po, s2, div, parity_flip=0, stop1=1, stop2=1):
    """A VCD body (as masked() returns) of one frame on an idle line: start, 8 data bits LSB first, the parity bit
    (flipped when parity_flip), the stop bit(s) with the given levels, then idle; 16 x div PCLK cycles a bit."""
    bit = 16 * div * 1_000_000_000 // PCLK_HZ
    bits = [0] + [(byte >> i) & 1 for i in range(8)]
    if pe:
        bits.append((bin(byte).count('1') & 1) ^ po ^ parity_flip)   # even parity makes the ones even; odd inverts
    bits += [stop1] + ([stop2] if s2 else [])
    out, t, cur = [(0, '1')], 3 * bit, '1'
    for b in bits:
        if str(b) != cur:
            out.append((t, str(b)))
            cur = str(b)
        t += bit
    if cur != '1':
        out.append((t, '1'))
    out.append((t + 3 * bit, None))
    return out


# (name, frame, format (pe, po, s2), expected: None accepts, else the text a refusal must hold). The divisor is 1.
SELFTEST = [
    ('correct 8N1', dict(byte=0xA5), (0, 0, 0), 0xA5, None),
    ('correct 8E1', dict(byte=0xA5), (1, 0, 0), 0xA5, None),
    ('correct 8O1', dict(byte=0xA5), (1, 1, 0), 0xA5, None),
    ('correct 8N2', dict(byte=0xA5), (0, 0, 1), 0xA5, None),
    ('correct 8E2', dict(byte=0xA5), (1, 0, 1), 0xA5, None),
    ('wrong byte at 8N1', dict(byte=0x85), (0, 0, 0), 0xA5, 'first difference at frame 0: decoded 85, popped A5'),
    ('flipped parity bit at 8E1', dict(byte=0xA5, parity_flip=1), (1, 0, 0), 0xA5, 'Parity error'),
    ('first stop bit 0 at 8N1', dict(byte=0xA5, stop1=0), (0, 0, 0), 0xA5, 'Frame error'),
    ('second stop bit 0 at 8N2 (accepted: the known limit)', dict(byte=0xA5, stop2=0), (0, 0, 1), 0xA5, None),
    ('second stop bit 0 at 8E2 (accepted: the known limit)', dict(byte=0xA5, stop2=0), (1, 0, 1), 0xA5, None),
]


def selftest(verbose=False):
    """Run SELFTEST; returns the number of cases not as expected (every one printed as SELFTEST FAIL)."""
    n_bad = 0
    with tempfile.TemporaryDirectory() as tmp:
        for name, frame, (pe, po, s2), exp, why in SELFTEST:
            try:
                body = synth(pe=pe, po=po, s2=s2, div=1, **frame)
                data, errs, rc = decode(body, pe, po, s2, 1, os.path.join(tmp, 'st.vcd'))
            except OSError as e:
                print(f'SELFTEST FAIL tx_decode: {name}: sigrok-cli did not run: {e}')
                return n_bad + 1
            bad = judge(data, errs, rc, [exp])
            ok = (not bad) if why is None else any(why in b for b in bad)
            if not ok:
                print(f'SELFTEST FAIL tx_decode: {name}: expected {"accepted" if why is None else "refused with " + why!r}, '
                      f'got {"accepted" if not bad else bad}')
                n_bad += 1
            elif verbose:
                print(f'tx_decode self-test: {name}: {"accepted" if why is None else "refused: " + why}')
    if not n_bad:
        print(f'tx_decode self-test: {len(SELFTEST)} cases as expected (correct frames accepted; a wrong byte, a flipped '
              f'parity bit and a first stop bit of 0 each refused for its own reason)')
    return n_bad


def run(d, expected=None):
    """Decode the frame files of d. Returns (failures, not judged). A frames file without its END marker (the run
    stopped before report()) is NOT JUDGED: a NOTJUDGED line, never a FAIL line, so it is never counted as a catch of
    REQ-FUNC-015 (mutant_row.sh), and never a pass (main() exits 1). expected: the DEPTHs whose files the bench must
    have written (I1-1008); a missing one, or a file of another DEPTH, is a FAIL; None: judge whatever is found."""
    n_fail, n_notj, n_runs = 0, 0, 0
    found = {os.path.basename(f)[4:-7]: f for f in glob.glob(os.path.join(d, 'tx_D*.frames'))}   # DEPTH -> file
    if expected is None:
        if not found:
            print(f'FAIL decode {ROW}: [sigrok] no frame file tx_D*.frames in {d}')
            return 1, 0
    else:
        for k in expected:
            if str(k) not in found:
                print(f'FAIL decode {ROW}: [sigrok] [D{k}] no frame file tx_D{k}.frames in {d}: the bench did not write it')
                n_fail += 1
        for k in sorted(found, key=int):
            if int(k) not in expected:
                print(f'FAIL decode {ROW}: [sigrok] [D{k}] frame file tx_D{k}.frames is not one of the expected DEPTHs '
                      f'{" ".join(map(str, expected))}')
                n_fail += 1
    for k in sorted(found, key=int):
        if expected is not None and int(k) not in expected:
            continue
        ff, tag = found[k], f'D{k}'
        frames, marker = read_frames(ff)
        if marker is None:
            print(f'NOTJUDGED decode {ROW}: run did not reach report() [{tag}]: {len(frames)} frames written, no END marker')
            n_notj += 1
            continue
        try:
            ch, end = read_vcd(ff[:-7] + '.vcd')
        except OSError as e:
            print(f'FAIL decode {ROW}: [sigrok] [{tag}] no VCD for the frame file: {e}')
            n_fail += 1
            continue
        if frames and frames[-1][1] > end:
            print(f'FAIL decode {ROW}: [sigrok] [{tag}] the VCD ends at {end} ns, before the last frame ends '
                  f'({frames[-1][1]} ns): the run did not close its files')
            n_fail += 1
            continue
        if not frames:
            print(f'FAIL decode {ROW}: [sigrok] [{tag}] no whole REQ-FUNC-015 frame to decode')
            n_fail += 1
            continue
        groups = {}
        for fr in frames:
            groups.setdefault((fr[3], fr[4] if fr[3] else 0, fr[5], fr[6]), []).append(fr)
        for (pe, po, s2, div), frs in sorted(groups.items()):
            n_runs += 1
            name = f'{fmt_name(pe, po, s2)} BAUDDIV {div}'
            body = masked(ch, [(a, b) for a, b, *_ in frs], end)
            data, errs, rc = decode(body, pe, po, s2, div, ff[:-7] + '_dec.vcd')
            exp = [fr[2] for fr in frs]
            bad = judge(data, errs, rc, exp)
            print(f'DECODE [{tag}] {name}: {len(frs)} frames popped, {len(data)} bytes decoded, '
                  f'{"match" if not bad else "MISMATCH"}')
            for b in bad:
                print(f'FAIL decode {ROW}: [sigrok] [{tag}] {name}: {b}')
            n_fail += bool(bad)
    print(f'DECODE {n_runs} decoder runs, {n_fail} failed, {n_notj} not judged')
    return n_fail, n_notj


LEGAL_DEPTHS = (4, 8, 16, 32, 64, 128, 256)   # REQ-PAR-001


def parse_depths(args):
    """The expected DEPTHs of the command line: each a legal DEPTH (REQ-PAR-001), none twice; ValueError otherwise."""
    out = []
    for a in args:
        if not a.isdigit() or int(a) not in LEGAL_DEPTHS:
            raise ValueError(f'{a!r} is not a legal DEPTH {LEGAL_DEPTHS}')
        if int(a) in out:
            raise ValueError(f'DEPTH {a} given twice')
        out.append(int(a))
    return out


def fixture(d, depth, vcd_byte=0xA5, frame=True, marker=True, late=False):
    """tx_D<depth>.vcd and .frames in d: one 8N1 BAUDDIV 1 frame of 0xA5 (popped) on a line that carries vcd_byte."""
    body = synth(byte=vcd_byte, pe=0, po=0, s2=0, div=1)
    bit = 16 * 1_000_000_000 // PCLK_HZ
    write_vcd(os.path.join(d, f'tx_D{depth}.vcd'), body)
    with open(os.path.join(d, f'tx_D{depth}.frames'), 'w', encoding='utf-8') as f:
        if frame:
            f.write(f'{3 * bit} {body[-1][0] + 1 if late else 13 * bit} A5 0 0 0 1\n')
        if marker:
            f.write(f'END {body[-1][0]}\n')


def contract_selftest(verbose=False):
    """The file-level contract (I1-1001, I1-1008): what run() prints and returns for each kind of frame file.
    Returns the number of cases not as expected."""
    # (name, DEPTHs written as (depth, kwargs), expected DEPTHs, (failures, not judged), text the output must hold,
    #  text it must not hold)
    cases = [
        ('a complete run, its frame decodes', [(4, {})], [4], (0, 0), 'DECODE [D4] 8N1 BAUDDIV 1: 1 frames popped, 1 bytes decoded, match', 'FAIL'),
        ('no END marker: not judged, not a FAIL', [(4, dict(marker=False))], [4], (0, 1),
         'NOTJUDGED decode REQ-FUNC-015: run did not reach report()', 'FAIL decode'),
        ('no END marker and no frame: not judged', [(4, dict(marker=False, frame=False))], [4], (0, 1), 'NOTJUDGED', 'FAIL decode'),
        ('END marker, no frame: the genuine FAIL', [(4, dict(frame=False))], [4], (1, 0), 'no whole REQ-FUNC-015 frame', 'NOTJUDGED'),
        ('END marker, a byte mismatch: the genuine FAIL', [(4, dict(vcd_byte=0x85))], [4], (1, 0),
         'first difference at frame 0: decoded 85, popped A5', 'NOTJUDGED'),
        ('END marker, a frame that ends after the VCD: the genuine FAIL', [(4, dict(late=True))], [4], (1, 0),
         'the VCD ends at', 'NOTJUDGED'),
        ('an expected DEPTH without files', [(4, {})], [4, 16], (1, 0), 'no frame file tx_D16.frames', 'NOTJUDGED'),
        ('a DEPTH that is not expected', [(4, {}), (16, {})], [4], (1, 0), 'not one of the expected DEPTHs', 'NOTJUDGED'),
        ('an expected DEPTH not judged and another judged', [(4, {}), (16, dict(marker=False))], [4, 16], (0, 1),
         'NOTJUDGED decode REQ-FUNC-015: run did not reach report() [D16]', 'FAIL decode'),
        ('no files and no expected list', [], None, (1, 0), 'no frame file tx_D*.frames', 'NOTJUDGED'),
    ]
    n_bad = 0
    for name, files, expected, want, holds, not_holds in cases:
        with tempfile.TemporaryDirectory() as tmp:
            for depth, kw in files:
                fixture(tmp, depth, **kw)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                got = run(tmp, expected)
            out = buf.getvalue()
        if got != want or holds not in out or not_holds in out:
            print(f'SELFTEST FAIL tx_decode: {name}: expected {want} with {holds!r} and without {not_holds!r}, got {got}: '
                  f'{out.strip()[:300]!r}')
            n_bad += 1
        elif verbose:
            print(f'tx_decode self-test: {name}: {got[0]} failed, {got[1]} not judged')
    for name, args in (('a DEPTH that is not legal', ['5']), ('a DEPTH that is not a number', ['x']),
                       ('a DEPTH given twice', ['4', '4'])):
        try:
            parse_depths(args)
        except ValueError:
            if verbose:
                print(f'tx_decode self-test: {name}: refused')
        else:
            print(f'SELFTEST FAIL tx_decode: {name}: accepted')
            n_bad += 1
    return n_bad


def main(argv):
    if not argv:
        print(__doc__)
        return 2
    if argv == ['--self-test']:
        return 1 if (selftest(verbose=True) or contract_selftest(verbose=True)) else 0
    try:
        expected = parse_depths(argv[1:]) or None
    except ValueError as e:
        print(f'tx_decode: {e}')
        return 2
    if selftest() or contract_selftest():
        return 1
    n_fail, n_notj = run(argv[0], expected)
    return 1 if n_fail or n_notj else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
