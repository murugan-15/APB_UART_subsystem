#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Start-bit alignment of the transmitter (spec open item OI-12, Gate 3 decision set 3).

Cycle model: the baud generator ticks once every D cycles (REQ-TIM-003). The transmitter pops in cycle t; uart_tx
is low from cycle t + 1 and each bit ends on its 16th tick after the pop cycle (REQ-FUNC-015; a tick in the pop cycle
itself does not count, as in scripts/apb_slave_model.py).
  'any':     the pop may come in any cycle (the Gate 2 model): the start bit lasts 15D + c cycles, c in 1..D.
  'aligned': the pop comes only in a tick cycle: the start bit lasts 16D cycles exactly.
The script runs the cycle model at every pop phase for each promised divisor and prints the start bit's
shortest and longest length, in cycles and in bits (16D cycles).

Far end: an ideal receiver that times every sample from the falling edge and samples bit k at (k + 0.5) of its own
bit time (an upper bound on what a real 16x receiver tolerates; it shows the cost, not the far end's limit). The
start bit short by s bits moves every later edge s earlier; the printed slow limit is the far end's rate error
below which its sample of the first stop bit falls past that bit's end, for the worst s.

Usage: python3 scripts/tx_start_align.py [--plant]   (exit 1 if a self-check fails; --plant counts the tick in the
       pop cycle, which the self-check against the closed form must catch)
"""
import sys

from baud_tolerance import PCLK_BOARD, PROMISED

FORMATS = {'8N1': 9, '8E1': 10}     # index of the first stop bit (start = 0): the last bit the far end samples


def start_len(d, phase, aligned, plant=False):
    """Cycles uart_tx is low for the start bit; the pop is `phase` cycles after a tick (0: in the tick cycle)."""
    if aligned and phase != 0:
        return None
    cnt, ticks, low = phase, 0, 0       # cnt: cycles since the last tick as the pop cycle starts
    first = True
    while True:
        tick = cnt == d - 1 if not first else (cnt == 0)
        if first:
            tick = phase == 0           # the pop cycle: is it a tick cycle
            if plant and tick:
                ticks += 1
            first = False
            cnt = 0 if tick else phase
        else:
            cnt = 0 if tick else cnt + 1
            low += 1
            if tick:
                ticks += 1
                if ticks == 16:
                    return low


def main():
    plant = '--plant' in sys.argv
    ok = True
    print('D      rate     start bit, any phase (cycles)   short by (bits)   aligned (cycles)')
    worst = 0.0
    for rate in PROMISED:
        d = round(PCLK_BOARD / (16 * rate))
        lens = [start_len(d, ph, False, plant) for ph in range(d)]
        al = start_len(d, 0, True, plant)
        lo, hi = min(lens), max(lens)
        if (lo, hi, al) != (15 * d + 1, 16 * d, 16 * d):           # closed form: 15D + c, c in 1..D
            print(f'SELF-CHECK FAIL at D={d}: {lo}..{hi}, aligned {al}')
            ok = False
        s = (16 * d - lo) / (16 * d)
        worst = max(worst, s)
        print(f'{d:<6} {rate:<8} {lo}..{hi:<26} {s:.4f}            {al}')
    print(f'worst shortfall over the promised rates: {worst:.4f} bit')
    for name, k in FORMATS.items():
        fast = (k + 0.5) / k - 1
        slow0 = 1 - (k + 0.5) / (k + 1)
        slow = 1 - (k + 0.5) / (k + 1 - worst)
        print(f'{name}: ideal far end, aligned: fast +{100 * fast:.3f} %, slow -{100 * slow0:.3f} %; '
              f'any phase: slow -{100 * slow:.3f} % (loss {100 * (slow0 - slow):.3f} points)')
    print('self-check:', 'pass' if ok else 'FAIL')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
