#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Which APB transfer right after presetn rises completes in a block out of reset (D-098, UB-09, D-080, D-093).

presetn asserts the block's reset at once and releases it through a 2-flop reset synchronizer (D-080). Cycle k runs
from rising edge k to edge k+1; a flop updated at edge k takes the value its input had in cycle k-1. The block is
released (out of reset) in cycle k if the synchronizer's second flop holds 1 after edge k. A transfer with its Setup
cycle in cycle s has its Access cycle in s+1 and completes at edge s+2 (zero wait states, D-028): its PREADY, PRDATA
and PSLVERR come from the logic in cycle s+1, and its write lands at edge s+2, where the asynchronously reset flops
still see the value the synchronizer held in cycle s+1. So the transfer completes in a block out of reset only if the
block is released in cycle s+1.

Two releases of presetn: (sync) it goes high at edge 0, as a flop on pclk would release it; (async) it goes high
inside cycle 0, so close to edge 1 that the first flop resolves to 0 there (metastability) and to 1 at edge 2. In
both, edge 1 is the first rising edge at which presetn is sampled high (E). UB-09 forbids a Setup cycle that begins
before edge E+1 = 2 (a Setup in cycle 0 or 1); the script checks that this covers both releases.

Usage:  python3 scripts/reset_release.py           the earliest safe Setup cycle for each release, checked
        python3 scripts/reset_release.py --plant   a 1-flop synchronizer: the check must fail (exit 1)
"""
import sys

EXPECTED = {'sync': 1, 'async': 2}   # written out by hand from the docstring's rules: the check's independent side
UB09_FIRST_SETUP = 2                 # UB-09: the first Setup cycle allowed begins at edge E+1 = 2 (cycle 2)


def internal_release(flops, first_one_edge):
    """The first cycle in which the block is released, for a chain of `flops` flops whose first flop first
    holds 1 after edge `first_one_edge` (each later flop one edge later)."""
    return first_one_edge + flops - 1


def earliest_setup(flops, release):
    first_one_edge = 1 if release == 'sync' else 2      # pin high in cycle 0: sampled at edge 1 (or 2, metastable)
    rel = internal_release(flops, first_one_edge)
    for s in range(10):                                 # Setup in cycle s, Access in s+1
        if s + 1 >= rel:
            return s
    return None


def main():
    plant = '--plant' in sys.argv[1:]
    if any(a != '--plant' for a in sys.argv[1:]):
        print(__doc__)
        return 2
    flops = 1 if plant else 2
    bad = []
    for release, want in EXPECTED.items():
        got = earliest_setup(flops, release)
        unsafe = f'cycles 0 to {got - 1}' if got else 'none'
        print(f'{release:5}  {flops}-flop synchronizer: block released in cycle '
              f'{internal_release(flops, 1 if release == "sync" else 2)}; earliest safe Setup cycle {got}; '
              f'Setup cycles that complete in reset: {unsafe}')
        if got != want:
            bad.append(f'{release}: earliest safe Setup cycle {got}, expected {want}')
        if got > UB09_FIRST_SETUP:
            bad.append(f'{release}: UB-09 allows a Setup in cycle {UB09_FIRST_SETUP}, which completes in reset')
    for b in bad:
        print('FAIL   ' + b)
    print(f'reset_release: {"FAIL" if bad else "pass"}' + (' (planted 1-flop synchronizer)' if plant else ''))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
