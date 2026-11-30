#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""RX timeout length in 16x baud ticks for every frame format CTRL can select (D-047, D-050).

D-047: the timeout is 4 character times, counted in baud ticks. A character time is one frame: a start bit,
8 data bits, a parity bit when CTRL.PARITY_EN is set, and 1 or 2 stop bits (CTRL.STOP2). The 16550 counts the
second stop bit in the character time [R2 §8.11]. The receiver samples at 16 ticks per bit (seed: Baud).
Prints one line per format and the counter width each choice needs. A number for the spec, not evidence.
"""
import sys

TICKS_PER_BIT = 16          # seed: 16x oversampling on RX
CHARS = 4                   # D-047


def frame_bits(parity_en, stop2):
    return 1 + 8 + int(parity_en) + (2 if stop2 else 1)


def main():
    rows = []
    for parity_en in (False, True):
        for stop2 in (False, True):
            bits = frame_bits(parity_en, stop2)
            rows.append((f'8{"P" if parity_en else "N"}{2 if stop2 else 1}', bits, CHARS * bits * TICKS_PER_BIT))
    for name, bits, ticks in rows:
        print(f'{name}: {bits} bits per character, {ticks} ticks for {CHARS} characters')
    longest = max(t for _, _, t in rows)
    shortest = min(t for _, _, t in rows)
    print(f'per-format compare: values {sorted({t for _, _, t in rows})}, counter {longest.bit_length()} bits')
    print(f'one fixed compare at the longest format: {longest} ticks, '
          f'{100 * (longest - shortest) / shortest:.1f} % longer than needed at 8N1')
    return 0


if __name__ == '__main__':
    sys.exit(main())
