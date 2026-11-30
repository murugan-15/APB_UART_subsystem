#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Numbers behind the far-end baud tolerance statement (O-11, spec open item OI-13).

Own side (exact): the block's bit rate is PCLK / (16 * D), D the integer BAUDDIV (16 ticks per bit,
REQ-FUNC-015), D = round(PCLK / (16 * R)) for a nominal rate R. Its error is (actual - R) / R.

Far end on the board (Basys 3, F-14: the FT2232HQ): R16 §4.2 (F-15) gives an x16 or x10 clock from
120 MHz through a 14-bit prescaler plus fraction bits, but not the fraction's step. The bound printed
here uses the integer prescaler alone, on both clocks (12 MHz for x10, 7.5 MHz for x16): a fraction only
adds choices, so the closest achievable rate is at least this close (an upper bound, not the device's
error), under F-16's statement that the driver uses the closest divisor (stated for the older devices).

Mismatch: what the receiver must absorb is the ratio of the two rates; the worst case pairs the own
error with the far-end bound of the opposite sign, so it is printed as |own| + far bound.

Usage: python3 scripts/baud_tolerance.py [--plant]   (prints the table; exit 1 if a self-check fails;
       --plant truncates the divisor, which the self-check must catch)
"""
import sys

RATES = [9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600]
PCLK_BOARD = 100e6           # F-13: the Basys 3 oscillator
FT_CLOCKS = {"x10": 120e6 / 10, "x16": 120e6 / 16}
FT_PRESCALER_MAX = 2 ** 14 - 1


PLANT = "--plant" in sys.argv   # planted error: truncate the divisor instead of rounding it


def own(pclk, rate):
    """Integer divisor D and the block's relative bit-rate error at that divisor."""
    q = pclk / (16 * rate)
    d = max(1, int(q) if PLANT else round(q))
    return d, (pclk / (16 * d) - rate) / rate


def far_bound(rate):
    """Worst over the two FT2232H clocks of the closest integer-prescaler rate's relative error."""
    worst = 0.0
    for clk in FT_CLOCKS.values():
        n = min(FT_PRESCALER_MAX, max(1, round(clk / rate)))
        best = min(abs(clk / m - rate) / rate for m in (n - 1, n, n + 1) if 1 <= m <= FT_PRESCALER_MAX)
        worst = max(worst, best)
    return worst


def table(pclk):
    rows = []
    for r in RATES:
        d, e = own(pclk, r)
        f = far_bound(r)
        rows.append((r, d, e, f, abs(e) + f))
    return rows


def self_check():
    """Hand-checkable anchors: 115200 at 100 MHz gives D = 54 (54.25 rounded), +0.469 %."""
    d, e = own(100e6, 115200)
    ok = d == 54 and abs(e * 100 - 0.4694) < 1e-3
    ok &= abs(far_bound(9600) * 100 - 0.0320) < 1e-3  # x10: 12 MHz / 1250 exact; x16: 7.5 MHz / 781
    ok &= own(100e6, 921600)[0] == 7                # 6.78 rounds to 7
    return ok


def main():
    print(f"PCLK {PCLK_BOARD / 1e6:.0f} MHz (board, F-13); far end FT2232H integer-prescaler bound (R16 §4.2)")
    print(f"{'rate':>8} {'D':>5} {'own %':>8} {'far bound %':>12} {'|own|+far %':>12}")
    for r, d, e, f, m in table(PCLK_BOARD):
        print(f"{r:>8} {d:>5} {e * 100:>+8.3f} {f * 100:>12.3f} {m * 100:>12.3f}")
    if not self_check():
        print("self-check: FAIL")
        return 1
    print("self-check: pass")
    return 0


if __name__ == "__main__":
    sys.exit(main())
