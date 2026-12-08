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

  scripts/tx_decode.py <dir>   prints one DECODE line per run and FAIL lines; exit 1 on any failure
  scripts/tx_decode.py --self-test   only the self-test below, one line per case
Every run of <dir> first runs the self-test: synthetic frames through the same decoder and the same verdict (judge()) must
show each check seen failing (a wrong byte, a flipped parity bit, a first stop bit of 0, each refused for its own reason)
and a correct frame accepted (I1-1002). A second stop bit of 0 at 8N2 and 8E2 is accepted: the decoder checks only the
first (above); the self-test records that limit. A self-test failure prints "SELFTEST FAIL" lines, never "FAIL decode",
so it is not counted as a catch of REQ-FUNC-015 (mutant_row.sh), and the exit is 1 before any file of <dir> is read.
Its planted error is the mutant msb_first with plant "sigrok" (tb/mutants/mutants.txt): only a FAIL line marked
[sigrok] counts there.
"""
import glob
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
    fr = []
    with open(path, encoding='utf-8') as f:
        for ln in f:
            w = ln.split()
            if len(w) == 7:
                fr.append((int(w[0]), int(w[1]), int(w[2], 16), int(w[3]), int(w[4]), int(w[5]), int(w[6])))
    return fr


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


def decode(body, pe, po, s2, div, tmp):
    with open(tmp, 'w', encoding='utf-8') as f:
        f.write('$timescale 1ns $end\n$scope module top $end\n$var wire 1 ! tx $end\n$upscope $end\n'
                '$enddefinitions $end\n')
        for t, v in body:
            f.write(f'#{t}\n' + (f'{v}!\n' if v is not None else ''))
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


def run(d):
    """Decode every frame file in d; returns the number of failures."""
    n_fail, n_runs, files = 0, 0, sorted(glob.glob(os.path.join(d, 'tx_D*.frames')))
    if not files:
        print(f'FAIL decode {ROW}: [sigrok] no frame file tx_D*.frames in {d}')
        return 1
    for ff in files:
        tag = os.path.basename(ff)[3:-7]            # D<DEPTH>
        ch, end = read_vcd(ff[:-7] + '.vcd')
        frames = read_frames(ff)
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
    print(f'DECODE {n_runs} decoder runs, {n_fail} failed')
    return n_fail


def main(argv):
    if len(argv) != 1:
        print(__doc__)
        return 2
    if argv[0] == '--self-test':
        return 1 if selftest(verbose=True) else 0
    if selftest():
        return 1
    return 1 if run(argv[0]) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
