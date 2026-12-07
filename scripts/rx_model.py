#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Gate 3 receiver model: the far-end tolerance of each candidate receiver (decision set 2, the RX re-arm open item).

One PCLK cycle per step (cycles that cannot change the state are skipped). uart_rx -> 2-flop synchronizer (the
sample at cycle c is the line at c - 2) -> the receiver. A candidate is three choices:
  sample  'one': one sample at tick 8 of each bit (D-073, superseded in part by D-078);
          'maj': majority of ticks 7, 8, 9, the bit decided at tick 9.
  tick    'shared': the baud generator's tick, one every D cycles, also the transmitter's; the start edge is seen on a
          tick against the previous sample, which every tick updates (D-017);
          'restart': the receiver's own tick counter, restarted at the start edge, which is checked every cycle.
  rearm   'idle': IDLE in the cycle the first stop bit is decided (push there, D-062);
          'stop': as 'idle', and with 'maj' a good stop whose live sample at tick 9 is already 0 starts the next
          frame at that tick (the study's re-arm in STOP).
Every candidate has false-start rejection off in parts 1 and 2; it does not change the timing limits (the start
bit's own sample is 0 in every frame of these bursts). Part 3 shows what it changes: a glitch on an idle line.

Far end: back-to-back bursts (each start bit right after the last stop bit) of BYTES, every bit 16 * D / (1 + m)
cycles long as a real number, m the rate mismatch with the block's own rate (fast > 0). The first edge is swept over
PHASES positions across one tick and the four cycle positions next to a tick. The limit of a candidate is the largest
|m| at which every burst at every phase is received with the bytes sent and no error bit, found by bisection to STEP
and confirmed on a grid below it; it is compared with the mismatch REQ-TIM-004 asks at each promised rate (D-068).
Load (part 2): a BAUDDIV load while idle (D-045) that rewrites the divisor in use, j cycles before the tick that
detects a start edge; 'restart' sets the shared counter to 0 (the Gate 2 model's convention), 'keep' lets it run on.
Part 2b: a load of another value (UB-07) near a start edge, before the old grid's detecting tick; the edge is then seen
at the first tick after both, up to the longer of one old tick and one new tick after it (the count is kept, D-074), so
the frame is lost once that passes half a bit of the new rate (8 new ticks). Part 4: the limits at D = 1 to 4 (OI-09). Part 5: every glitch width up to 8D.

Closed form of the fast limit (the check on the simulation): the next start edge must come after the sample that
decides the first stop bit. M = 16 x (bits up to and including the first stop bit) ticks (160 at 8N1, 176 with
parity), s = M - 16 + 8 ('one') or + 9 ('maj') the deciding tick after the detected edge, L the latest detection
after the true edge (the 2-cycle synchronizer delays both edges alike): 1 tick for 'shared', 0 for 'maj' with 'stop'
(the deciding tick's own 0 sample starts the next frame), 1/D for 'restart'; a load that restarts the counter adds
(D - 1) / D. Fast limit M / (s + L) - 1. Two stop bits leave one more bit before the next edge (printed, no form).
The slow limit is printed from the simulation only.

Usage: python3 scripts/rx_model.py [--plant]   (prints the limits; exit 1 if a check fails; --plant takes one sample at tick
       12 in every candidate, which the check against REQ-TIM-004 must refuse; not the cycle model's rx_late, which votes
       at ticks 11 to 13)
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from baud_tolerance import PROMISED, PCLK_BOARD, LIMIT  # noqa: E402  (one list of promised rates, D-068)

BYTES = (0x55, 0x00, 0xFF, 0xA3, 0x0F)
DECIDED = ('maj', 'shared', 'stop')               # D-078 (supersedes D-073's sample point)
PHASES = 24
STEP = 1e-5
CANDIDATES = (('one', 'shared', 'idle'), ('maj', 'shared', 'idle'), ('maj', 'shared', 'stop'),
              ('one', 'restart', 'idle'), ('maj', 'restart', 'idle'))
FORMATS = (('8N1', False, False), ('8E1', True, False), ('8N2', False, True), ('8E2', True, True))
PLANT = '--plant' in sys.argv


def frame_bits(byte, parity, stop2):
    data = [(byte >> j) & 1 for j in range(8)]
    return [0] + data + ([sum(data) % 2] if parity else []) + ([1, 1] if stop2 else [1])


def receive(bits, start, period, D, cand, parity, phase, load=None, reject=False, tail=40, line=None,
            rearm_start=False):
    """Run the receiver over the line; return the pushes (byte, parity error, framing error). With `line` (one level
    per cycle from cycle 0, shared tick only) the line is that list and bits, start and period are not used; with
    `rearm_start` a false start whose tick-9 sample is 0 re-arms into START at that tick (D-106; parts 1 to 5 run
    without it, part 6 shows it moves no limit)."""
    sample_kind, tick_kind, rearm = cand
    nbits = 10 + parity                                   # start, 8 data, parity, first stop (D-062)
    end = (len(line) if line is not None else start + len(bits) * period) + tail * D

    def samp(c):                                          # synchronizer: the line two cycles earlier
        if line is not None:
            return line[c - 2] if 0 <= c - 2 < len(line) else 1
        i = math.floor((c - 2 - start) / period)
        return bits[i] if 0 <= i < len(bits) else 1
    falls = [] if line is not None else [math.ceil(start + i * period) + 2 for i in range(len(bits))
                                         if bits[i] == 0 and (i == 0 or bits[i - 1] == 1)]
    pushes, prev = [], 1
    vote_at = (12,) if PLANT else ((8,) if sample_kind == 'one' else (7, 8, 9))
    if tick_kind == 'shared':
        # tick grid: one tick every D cycles at c = -1 mod D; with a load (kind, Dold, j) the grid runs at Dold until
        # the load completes at cycle Lc, j cycles before the old grid's tick that detects the first start edge, then at D: 'restart'
        # sets the counter to 0 (the next tick D cycles later), 'keep' keeps it and ticks once it reaches D - 1
        if load:
            kind, dold, j = load
            # D-045: a load only while the receiver is in IDLE, so no later than the old grid's detecting tick;
            # j counts cycles back from that tick
            lc = falls[0] + (-(falls[0] + 1)) % dold - j
            last = lc - (lc + 1) % dold                    # the last old tick at or before lc
            if kind == 'restart':
                t1 = lc + D
            else:
                cnt = 0 if last == lc else lc - last       # the counter at lc + 1
                t1 = lc + 1 + max(0, D - 1 - cnt)
        else:
            dold, lc, t1 = D, None, None

        def next_tick(c):                                  # the first tick after cycle c
            if lc is not None and c < lc:
                n = c + 1 + (-(c + 2)) % dold
                if n <= lc:
                    return n
            if lc is not None:
                return t1 if c < t1 else t1 + ((c - t1) // D + 1) * D
            return c + 1 + (-(c + 2)) % D
        c = next_tick((math.floor(start) // dold - 3) * dold)
        frame, t = False, 0
        while c < end:
            s = samp(c)
            if not frame:
                if prev == 1 and s == 0:
                    frame, t, votes, got = True, 0, [], []
            else:
                t += 1
                k, j = divmod(t, 16)
                if j in vote_at:
                    votes.append(s)
                if j == vote_at[-1]:
                    b = int(sum(votes) * 2 > len(votes))
                    votes = []
                    got.append(b)
                    if k == 0 and b == 1 and reject:      # false-start rejection: the start bit's sample is 1
                        frame = False
                        if rearm_start and s == 0:         # D-106: re-arm as STOP does
                            frame, t, votes, got = True, 0, [], []
                    elif k == nbits - 1:
                        data = got[1:9]
                        perr = parity and (sum(data) + got[9]) % 2 == 1
                        pushes.append((sum(x << i for i, x in enumerate(data)), perr, b == 0))
                        frame = False
                        if rearm == 'stop' and b == 1 and s == 0:
                            frame, t, votes, got = True, 0, [], []
            prev = s
            c = next_tick(c)
    else:
        c = math.floor(start) - 3 * D
        while c < end:
            nxt = [f for f in falls if f > c]             # IDLE: the edge is checked every cycle
            if not nxt:
                break
            t0 = nxt[0]
            got, votes = [], []
            for t in range(1, 16 * nbits):
                k, j = divmod(t, 16)
                if j in vote_at:
                    votes.append(samp(t0 + t * D))
                if j == vote_at[-1]:
                    got.append(int(sum(votes) * 2 > len(votes)))
                    votes = []
                    if k == nbits - 1:
                        break
            data = got[1:9]
            perr = parity and (sum(data) + got[9]) % 2 == 1
            pushes.append((sum(x << i for i, x in enumerate(data)), perr, got[-1] == 0))
            c = t0 + t * D                                 # IDLE from the decision cycle; a later fall starts a frame
    return pushes


def ok(D, cand, parity, stop2, m, load=None, rs=False):
    """True if every burst at every first-edge phase (and, with load = 'restart' or 'keep', every load position and
    old divisor) is received exactly."""
    bits = [b for x in BYTES for b in frame_bits(x, parity, stop2)]
    period = 16 * D / (1 + m)
    want = [(x, False, False) for x in BYTES]
    fracs = [p / PHASES for p in range(PHASES)] + [k / D for k in (1, 2, D - 2, D - 1)]
    loads = [None]
    if load:
        fracs = fracs[::3] + fracs[-4:]
        loads = [(load, dold, j) for dold in (D,)        # a rewrite of the value in use (REQ-TIM-004's fixed rate)
                 for j in sorted(set(range(0, 2 * dold + 1, max(1, dold // 8))) | {1, 2, dold - 1, dold})]
    for frac in fracs:                                     # first edge position across one tick, in ticks
        start = 1000 * D + frac * D + 0.001                # just after a cycle edge: the latest detection
        for ld in loads:
            if receive(bits, start, period, D, cand, parity, 0, ld, rearm_start=rs) != want:
                return False
    return True


def limit(D, cand, parity, stop2, sign, load=None):
    lo, hi = 0.0, 0.08
    if not ok(D, cand, parity, stop2, 0.0, load):
        return 0.0
    while hi - lo > STEP:
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if ok(D, cand, parity, stop2, sign * mid, load) else (lo, mid)
    for g in range(1, 6):                                  # confirm: received on a grid below the limit
        if not ok(D, cand, parity, stop2, sign * lo * g / 6, load):
            return -1.0
    return lo


def glitch(D, width, reject, parity=False):
    """A low pulse of `width` cycles on an idle line, placed on a tick: the pushes of the decided receiver (D-078; the
    noise case of false-start rejection)."""
    period = width                                         # one "bit" of the pulse; the rest of the line is idle
    start = 1000 * D - 3.5                                 # the synchronized pulse covers the tick at 1000 D - 1
    return receive([0], start, period, D, DECIDED, parity, 0, None, reject, tail=200)


def closed_fast(D, cand, parity, load=None):
    M = 176 if parity else 160
    s = M - 16 + (8 if cand[0] == 'one' else 9)            # the tick that decides the first stop bit
    L = 1.0 if cand[1] == 'shared' else 1 / D             # how late the detected edge can be, in ticks
    if cand[0] == 'maj' and cand[2] == 'stop':
        L = 0.0                                            # the decision tick's own 0 sample starts the next frame
    if load == 'restart' and cand[1] == 'shared':
        L += (D - 1) / D
    return M / (s + L) - 1


def main():
    fails = []
    need = {}                                              # the mismatch REQ-TIM-004 asks at each promised rate
    for r in PROMISED:
        D = round(PCLK_BOARD / (16 * r))
        own = PCLK_BOARD / (16 * D) / r - 1
        need[D] = (r, (1 + LIMIT) / (1 + own) - 1, 1 - (1 - LIMIT) / (1 + own))
    print('mismatch with the block\'s own rate the receiver must take (REQ-TIM-004, far end +-3 %):')
    print('  ' + ', '.join(f'{r} (D = {D}): fast {100 * f:.3f} %, slow {100 * s:.3f} %' for D, (r, f, s) in need.items()))
    print(f'1. no BAUDDIV load: limits by simulation (bisection to {100 * STEP:.3f} points, {PHASES + 4} first-edge '
          f'phases, bursts of {len(BYTES)} frames), closed form in brackets; worst margin over the promised rates')
    lim = {}
    for cand in CANDIDATES:
        for fname, par, st2 in FORMATS:
            worst_f = worst_s = 1.0
            for D, (_r, nf, ns) in need.items():
                f, s = limit(D, cand, par, st2, +1), limit(D, cand, par, st2, -1)
                lim[cand, fname, D] = (f, s)
                if f < 0 or s < 0:
                    fails.append(f'{cand} {fname} D={D}: a burst below the limit is lost (not monotone)')
                    continue
                if not st2 and abs(f - closed_fast(D, cand, par)) > 0.0002:
                    fails.append(f'{cand} {fname} D={D}: fast {100 * f:.3f} % vs closed form '
                                 f'{100 * closed_fast(D, cand, par):.3f} %')
                worst_f, worst_s = min(worst_f, f - nf), min(worst_s, s - ns)
            verdict = 'meets' if min(worst_f, worst_s) >= 0 else 'FAILS'
            d0 = 109
            cf = f' [{100 * closed_fast(d0, cand, par):.3f}]' if not st2 else ''
            print(f'  {"/".join(cand):17s} {fname}  at D={d0}: fast {100 * lim[cand, fname, d0][0]:.3f} %{cf}, slow '
                  f'{100 * lim[cand, fname, d0][1]:.3f} %;  worst margin fast {100 * worst_f:+.3f}, slow '
                  f'{100 * worst_s:+.3f} points: {verdict} REQ-TIM-004')
            if cand == DECIDED and verdict != 'meets':
                fails.append(f'{cand} {fname}: the decided receiver (D-078) must meet REQ-TIM-004')
    print('2. a BAUDDIV load while idle (D-045) that rewrites the divisor in use, at every position from one tick before a '
          'start edge to its detecting tick; shared tick only (the restarted counter ignores it). A load of another value '
          'while a start bit is on the line is outside REQ-TIM-004 (UB-07): see 2b')
    for cand in CANDIDATES:
        if cand[1] != 'shared':
            continue
        for fname, par, st2 in FORMATS[:2]:
            worst = 1.0
            for D, (_r, nf, _ns) in need.items():
                worst = min(worst, closed_fast(D, cand, par, 'restart') - nf)
            for D in (54, 109):
                f0, s0 = lim[cand, fname, D]
                cr = closed_fast(D, cand, par, 'restart')
                got = (ok(D, cand, par, st2, cr - 0.0002, 'restart'), ok(D, cand, par, st2, cr + 0.0002, 'restart'),
                       ok(D, cand, par, st2, f0 - 0.0002, 'keep'), ok(D, cand, par, st2, f0 + 0.0002, 'keep'),
                       ok(D, cand, par, st2, -(s0 - 0.0002), 'keep'))
                if got != (True, False, True, False, True):
                    fails.append(f'{cand} {fname} D={D}: load results {got}, expected (True, False, True, False, True)')
            print(f'  {"/".join(cand):17s} {fname}  load restarts the counter: fast limit {100 * cr:.3f} % at D=109, '
                  f'worst margin {100 * worst:+.3f} points ({"meets" if worst >= 0 else "FAILS"}); load keeps the '
                  f'counter: limits unchanged (checked at D=54, 109)')
    print('3. the line cases of D-078\'s receiver (majority of ticks 7, 8, 9, re-arm in STOP, 8N1, D = 54; the break '
          'and UB-05 with false-start rejection on): a low glitch seen on one tick')
    for w in (1, 8 * 54 - 1):
        for rej in (False, True):
            got = glitch(54, w, rej)
            print(f'  width {w:3d} cycles, false-start rejection {"on " if rej else "off"}: pushes {got}')
            if rej and got:
                fails.append(f'glitch of {w} cycles pushes {got} with false-start rejection on')
    cand, D = DECIDED, 54
    # a one-tick high spike at tick 8 of data bit 2 of 0x00: the vote outvotes it, one sample takes it (D-078's reason)
    fine = [b for b in frame_bits(0x00, False, False) for _ in range(16)] + [1] * 32
    fine[16 * 3 + 8] = 1
    for c2 in (DECIDED, ('one', 'shared', 'idle')):
        got = receive(fine, 1000 * D + 0.001 - 2, D, D, c2, False, 0, None, True)
        print(f'  0x00 with a one-tick spike at tick 8 of data bit 2, {"/".join(c2)}: pushes {got}')
        if (got == [(0, False, False)]) != (c2 == DECIDED):
            fails.append(f'spike: {c2} pushes {got}')
    brk = receive([0] * 30 + [1] * 4, 1000 * D + 0.5, 16 * D, D, cand, False, 0, None, True)
    print(f'  a break (30 bit times low, then high): pushes {brk}')
    if brk != [(0, False, True)]:
        fails.append(f'UB-02: a break pushes {brk}, expected one byte 0x00 with its framing error')
    ub5 = frame_bits(0x55, False, False)[:-1] + [0] + frame_bits(0xA3, False, False)[1:]
    got5 = receive(ub5 + [1] * 4, 1000 * D + 0.5, 16 * D, D, cand, False, 0, None, True)
    print(f'  0x55 with its stop bit 0, then 0xA3 at once (UB-05): pushes {got5}')
    if not got5 or got5[0] != (0x55, False, True) or (0xA3, False, False) in got5:
        fails.append(f'UB-05: pushes {got5}, expected 0x55 with its framing error and 0xA3 not received intact')
    if not glitch(54, 1, False):
        fails.append('a 1-cycle glitch on a tick pushes nothing without false-start rejection (the hazard not shown)')
    print('2b. a load of another value while a start bit is on the line (UB-07): the far end already at the new rate, no '
          'mismatch, the receiver of D-078, 8N1, D = 54; the first edge swept across one old tick and the load back from the old detecting tick over one old tick')
    cand = DECIDED
    bits = [b for x in BYTES for b in frame_bits(x, False, False)]
    want = [(x, False, False) for x in BYTES]
    for dold in (108, 27, 651):
        runs = [(e, j) for e in range(0, dold, max(1, dold // 16)) for j in range(0, dold, max(1, dold // 16))]
        lost = sum(receive(bits, 1000 * 54 + e + 0.001, 16 * 54, 54, cand, False, 0, ('keep', dold, j)) != want
                   for e, j in runs)
        print(f'  old divisor {dold:3d}: bursts received wrongly at {lost} of {len(runs)} (edge, load) positions')
        if (dold > 8 * 54) != bool(lost):              # lost only when one old tick passes half a bit (8 new ticks)
            fails.append(f'2b: a load from {dold} to 54 loses {lost} bursts, expected {"some" if dold > 8 * 54 else "none"}')
    print('4. small divisors (OI-09): the receiver of D-078, 8E1')
    for D in (1, 2, 3, 4):
        f, s = limit(D, cand, True, False, +1), limit(D, cand, True, False, -1)
        print(f'  D = {D}: fast {100 * f:.3f} %, slow {100 * s:.3f} %')
        if f < 0.0347 or s < 0.0346:
            fails.append(f'4: D = {D} limits {f:.4f}, {s:.4f} below the REQ-TIM-004 demand')
    print('5. glitch width sweep (D = 54, 8N1, false-start rejection on): every width from 1 to 8D cycles')
    bad = [w for w in range(1, 8 * 54 + 1) if glitch(54, w, True)]
    first = next(w for w in range(8 * 54, 16 * 54) if glitch(54, w, True))
    print(f'  widths that push a byte: {len(bad)} of {8 * 54}; the narrowest pulse that pushes: {first} cycles')
    if bad:
        fails.append(f'5: glitches of {bad[:5]} cycles push a byte with false-start rejection on')
    print('6. a false start whose tick-9 sample is 0 (M134-03, D-106): a low glitch of w ticks on an idle line, then a burst '
          '(0x55, 0xA3, 8N1) whose start edge falls at every cycle from the glitch\'s tick 6 to its tick 10 (ticks counted '
          'from the glitch\'s detecting tick); the receiver of D-073 and D-078 alone, and with D-106\'s re-arm in START')
    want6 = [(0x55, False, False), (0xA3, False, False)]
    burst = [b for x in (0x55, 0xA3) for b in frame_bits(x, False, False)]
    for D in (54, 3):
        t0 = 100 * D - 1                                   # a tick cycle: the glitch's detecting tick sees it there
        g0 = t0 - 2                                        # the line falls 2 cycles before (synchronizer)
        for rs in (False, True):
            lost, runs, where = 0, 0, set()
            for w in range(1, 8):
                for e in range(6 * D, 10 * D + 1):         # the burst's start edge, cycles after the detecting tick
                    if w * D >= e:                         # the glitch must end before the burst starts
                        continue
                    ln = [1] * (g0 + e)
                    for i in range(w * D):
                        ln[g0 + i] = 0
                    ln += [b for b in burst for _ in range(16 * D)] + [1] * (32 * D)
                    got = receive([], 0, 1, D, DECIDED, False, 0, None, True, line=ln, rearm_start=rs)
                    runs += 1
                    if got != want6:
                        lost += 1
                        where.add((w, e // D))
            ws = sorted({w for w, _ in where})
            es = sorted({e for _, e in where})
            print(f'  D = {D:2d}, {"with the START re-arm (D-106)" if rs else "D-078 alone, no START re-arm"}: bursts received wrongly at '
                  f'{lost} of {runs} (glitch width, edge) positions' + (f'; glitch widths {ws[0]} to {ws[-1]} ticks, '
                  f'edge in tick {es[0]} to {es[-1]} after the detecting tick' if where else ''))
            if rs and lost:
                fails.append(f'6: the START re-arm still loses {lost} bursts at D = {D}')
            if not rs and not lost:
                fails.append(f'6: the hazard of M134-03 not shown at D = {D} (the model would miss it)')
    for par in (False, True):                              # the option leaves the far-end limits as they are
        f, sl = lim[DECIDED, '8E1' if par else '8N1', 54]
        same = (ok(54, DECIDED, par, False, f - 0.0002, rs=True), ok(54, DECIDED, par, False, f + 0.0002, rs=True),
                ok(54, DECIDED, par, False, -(sl - 0.0002), rs=True), ok(54, DECIDED, par, False, -(sl + 0.0002), rs=True))
        print(f'  far-end limits at D = 54, {"8E1" if par else "8N1"}, with the START re-arm: received just inside '
              f'part 1\'s limits (fast {100 * f:.3f} %, slow {100 * sl:.3f} %) and not just outside: {same == (True, False, True, False)}')
        if same != (True, False, True, False):
            fails.append(f'6: the START re-arm moves the far-end limits at D = 54 ({same})')
    if fails:
        print('FAIL:\n  ' + '\n  '.join(fails))
        return 1
    print('rx_model: pass')
    return 0


if __name__ == '__main__':
    sys.exit(main())
