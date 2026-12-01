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

Worst mismatch at the far-end limit (D-068): the far end at +-3 % of nominal against the block's own rate, the larger of
1.03 / (1 + own) - 1 and 1 - 0.97 / (1 + own) over the promised rates: what the receiver must absorb.

Docs check (--docs): every number D-068, D-071, rdl/uart_regs.rdl and docs/spec.md print from this script is compared with the computed value
(the promised rate list, 0.469 %, -3.119 % at D = 14 and 7, the 1.36 % far-end bound, the worst mismatch); its
self-test changes one printed number and must see it refused. The model imports PROMISED from here (one list).

Usage: python3 scripts/baud_tolerance.py [--plant] [--docs]   (prints the table; exit 1 if a self-check fails;
       --plant truncates the divisor, which the self-check must catch; --docs also checks the documents)
"""
import re
import sys
from pathlib import Path

RATES = [9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600]
PROMISED = RATES[:6]         # D-068: the rates promised at PCLK 100 MHz
LIMIT = 0.03                 # D-068: the far end within +-3 % of nominal
ROOT = Path(__file__).resolve().parent.parent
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


def worst_mismatch(pclk=PCLK_BOARD):
    """Largest relative rate mismatch between a far end at +-LIMIT and the block, over the promised rates."""
    best = (0.0, None)
    for r in PROMISED:
        e = own(pclk, r)[1]
        m = max((1 + LIMIT) / (1 + e) - 1, 1 - (1 - LIMIT) / (1 + e))
        best = max(best, (m, r))
    return best


def doc_numbers():
    """The strings the documents must print, from the computed values."""
    rows = {r: (d, e, f) for r, d, e, f, _ in table(PCLK_BOARD)}
    own_max = max(abs(rows[r][1]) for r in PROMISED)
    far_max = max(rows[r][2] for r in PROMISED)
    unprom = [r for r in RATES if r not in PROMISED]
    m, mr = worst_mismatch()
    return {
        'rates': ', '.join(str(r) for r in PROMISED[:-1]) + f' and {PROMISED[-1]}',
        'own': f'{own_max * 100:.3f} %',
        'unpromised': f'{rows[unprom[0]][1] * 100:.3f} %',
        'divisors': f'D = {rows[unprom[0]][0]} and {rows[unprom[1]][0]}',
        'far': f'{far_max * 100:.2f} %',
        'mismatch': f'{m * 100:.2f} % at {mr}',
        # D-071: the slowest rate of a 16-bit and of a 10-bit divisor, and the BAUDDIV reset value for 115200
        'div16': f'reach {round(PCLK_BOARD / (16 * 0xFFFF))} baud',
        'div10': f'slowest rate {round(PCLK_BOARD / (16 * 0x3FF))}',
        'reset': f'{own(PCLK_BOARD, 115200)[0]} gives 115200',
        'rdl_reset': f'DIV[15:0] = {own(PCLK_BOARD, 115200)[0]}',
    }


def docs_problems(texts, nums):
    """texts: {name: text}. Every expected string must appear in the place that prints it."""
    want = {'D-068': ('rates', 'own', 'unpromised', 'divisors', 'mismatch'), 'REQ-TIM-004': ('rates', 'far'),
            'D-071': ('div16', 'div10', 'reset'), 'RDL': ('reset', 'rdl_reset')}
    probs = []
    for name, keys in want.items():
        for k in keys:
            if nums[k] not in texts[name]:
                probs.append(f'{name} does not print {k} as "{nums[k]}"')
    return probs


def doc_texts():
    dec = (ROOT / 'docs/decisions.md').read_text()
    d068 = re.search(r'^### D-068 .*?(?=^### |^## )', dec, re.M | re.S).group(0)
    spec = (ROOT / 'docs/spec.md').read_text()
    row = re.search(r'^\| REQ-TIM-004 \|.*$', spec, re.M).group(0)
    d071 = re.search(r'^### D-071 .*?(?=^### |^## )', dec, re.M | re.S).group(0)
    d071 += ''.join(re.findall(r'^\| D-071 \|.*$', dec, re.M))      # with its errata rows (entries are never edited)
    rdl = (ROOT / 'rdl/uart_regs.rdl').read_text()
    return {'D-068': re.sub(r'\s+', ' ', d068), 'REQ-TIM-004': row, 'D-071': re.sub(r'\s+', ' ', d071), 'RDL': rdl}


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
    m, mr = worst_mismatch()
    print(f"worst mismatch with the far end at +-{LIMIT * 100:.0f} % (promised rates): {m * 100:.2f} % at {mr}")
    if not self_check():
        print("self-check: FAIL")
        return 1
    print("self-check: pass")
    if "--docs" in sys.argv:
        nums, texts = doc_numbers(), doc_texts()
        planted = dict(texts, **{'D-068': texts['D-068'].replace(nums['own'], '0.470 %')})
        planted71 = dict(texts, **{'D-071': texts['D-071'].replace(nums['div10'], 'slowest rate 6108')})
        if not docs_problems(planted, nums) or not docs_problems(planted71, nums):
            print("docs check self-test: FAIL (a changed number was not refused)")
            return 1
        probs = docs_problems(texts, nums)
        for p in probs:
            print(f"docs check: {p}")
        print(f"docs check: {'FAIL' if probs else 'pass'} (self-test: a changed number in D-068 and in D-071 refused)")
        return 1 if probs else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
