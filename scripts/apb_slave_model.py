#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Cycle model of the UART behaviour decided at Gate 2 (D-019, D-020, D-025 to D-065; D-024: one executable model).

A claim, not evidence (D-021, D-024): it becomes evidence only through the Gate 5 directed tests against the RTL.
Two parts with no behaviour code in common (they share only the constants below: register offsets, field
positions and reset values, so a wrong constant would pass both):
  Slave    the behaviour as decided. APB: two-cycle transfers (D-028); TXDATA write when the TX FIFO is full
           dropped and TX_OVF set (D-025), also in the cycle of a shifter pop (D-029); RXDATA read when the RX
           FIFO is empty returns 0 and does not pop (D-026); full decode with PSLVERR, PRDATA 0 and no side
           effect on an errored transfer (D-027, D-030; also a BAUDDIV write of 0, D-044, a CTRL write with an
           illegal RX_THR, D-048, and before v1.0 a CTRL write with LOOPBACK 1, D-057); PSLVERR low outside the
           last cycle (D-031); side effects only in the completing cycle (D-032); INT_STATUS W1C, reads without
           side effect, a set by a source other than the APB beating a clear (D-019, D-042, D-043, D-049).
           FIFOs: a receiver push kept when a read pops a full RX FIFO (D-036); an RX overrun drops the byte and
           sets RX_OVR only (D-039, D-063); a byte with a framing or parity error pushed with its error bits,
           which set INT_STATUS (D-041). Line: the transmitter (start bit, 8 data bits LSB first, optional
           parity, 1 or 2 stop bits, 16 ticks per bit, uart_tx high when idle; seed: Frame) and the receiver
           (2-flop synchronizer, start edge on ticks with the previous sample, D-017, mid-bit samples, framing
           error on the first stop bit only, D-062), both taking the frame format at the frame start (D-065);
           TX_EN and RX_EN stop new frames and let a frame in flight finish (D-050, D-064); TX_DONE when the last
           stop bit has left with the TX FIFO empty (D-020). Baud: one 16x tick every BAUDDIV cycles; a written
           value is held until both state machines are in IDLE, with STATUS.BAUD_PEND (D-045, D-060). irq from
           three live sources and the INT_STATUS events, each with an INT_EN bit, INT_EN 0 at reset (D-046,
           D-058); the RX timeout of 4 character times per frame format (D-047, D-061), restarted by any
           completed character or RXDATA read (D-063). v1.0 only: internal loopback (D-052).
  Checker  sees the bus pins, uart_tx, irq, the internal strobes the cells name (the receiver's push strobe and
           byte, D-037; the shifter's pop strobe, D-038; the baud tick; whether each state machine is in IDLE),
           and the FIFO contents and register values before and after each cycle; it predicts the whole next
           state of every cycle and reports a mismatch under its row ID (docs/spec.md; the rows were drafted in the
           private notes repository). Its RX and TX queues are its own, built from the
           strobes and the pins, never from the slave's FIFOs; the expected received frames come from the
           stimulus (the uart_rx driver's frames, or the transmitter's in loopback).

Model conventions (Gate 3 fixes each; the Gate 3 receiver): field and bit positions below are the register map
of D-071 (rdl/uart_regs.rdl); a CTRL, INT_EN or BAUDDIV write stores PWDATA masked to its fields; BAUDDIV resets
to 54 (D-071); the transmitter starts a frame in
the cycle it pops; the receiver takes each bit as the majority of its samples at ticks 7, 8 and 9 after the tick that
saw the start edge, pushes at the first stop bit's tick 9, re-arms in STOP or START (a false start) when that tick's sample is already 0 (D-078, D-106), and
returns to IDLE with no push when the start bit's majority is 1 (D-073, D-078); a load of BAUDDIV
keeps the tick counter counting, the next tick once it reaches the new divisor minus 1 (D-074). Not reachable: the PREADY-low clause of REQ-IF-012 (D-028). REQ-PAR-001 is
modelled as the parameter check alone (a sweep of DEPTH 0 to 1024). Not modelled: REQ-NF-001/002 (structure, review). Runs: A strobe mode (shifter pops and
receiver pushes given by the stimulus, the state machines idle), B line mode (v0.1), C line mode with v1.0
loopback; then the far end (REQ-TIM-004, D-068): a uart_rx driver on its own clock, +-3 % off each promised rate at
PCLK 100 MHz, back-to-back bursts in each format, with a first-edge phase sweep at the fastest rate, checked at the pins (RXDATA
reads). Stimulus rules (unsupported behaviour or open items of the rows): no CTRL write while a uart_rx start bit
is on the line, RX_EN set only while the uart_rx driver is between frames, a high gap after a 0 stop bit, LOOPBACK
changed only with both directions idle.

Usage:  python3 scripts/apb_slave_model.py              correct model (DEPTH 4 and 16), coverage, every planted bug
        python3 scripts/apb_slave_model.py --plant NAME one planted bug only (must be caught)
        python3 scripts/apb_slave_model.py --export DIR the vector files of D-094: runs A and B of the correct model at
          DEPTH 4 and 16 (seed 1) into DIR/run_{a,b}_d{4,16}.vec, one line per PCLK cycle (format: VEC_FORMAT below);
          the runs must pass their checker, or nothing is written
Exit 0 only when the correct model passes, every directed corner case ran, and every planted bug is
caught first under the row it names.
"""
import argparse
import os
import random
import sys

from baud_tolerance import PROMISED   # scripts/baud_tolerance.py: the promised rates (D-068)

DEPTH = 4
WINDOW = 0x1000
TXDATA, RXDATA, STATUS, CTRL, BAUDDIV, INT_EN, INT_STATUS, VERSION = 0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18, 0x1C
REGS = (TXDATA, RXDATA, STATUS, CTRL, BAUDDIV, INT_EN, INT_STATUS, VERSION)
READ_ONLY = (RXDATA, STATUS, VERSION)                     # a write gets PSLVERR (D-027, D-033, D-104)
V_ID, V_MAJOR, V_MINOR = 0x55, 0, 1                       # VERSION fields (D-104); MAJOR.MINOR is the next cut
V_ID_SHIFT, V_DEPTH_SHIFT, V_MAJOR_SHIFT = 24, 16, 8      # ID[31:24], DEPTH_LOG2[19:16], MAJOR[15:8], MINOR[7:0]
TX_OVF, RX_OVR, FE, PE, TX_DONE = 8, 16, 32, 64, 128     # INT_STATUS sticky W1C bits [7:3] (D-071)
STICKY = 0xF8
EN_TXE, EN_THR, EN_TMO, EN_SHIFT = 1, 2, 4, 0             # INT_EN and INT_STATUS: live sources [2:0], events [7:3]
INTEN_MASK = 0xFF
TX_EN, RX_EN, PAR_EN, PAR_ODD, STOP2, LOOPBACK = 1, 2, 4, 8, 16, 32   # CTRL fields
FMT = PAR_EN | PAR_ODD | STOP2
THR_SHIFT, THR_MASK = 8, 0x1FF                            # RX_THR: 9 bits hold 1 to 256 (D-040, D-048)
CTRL_MASK = 0x3F | THR_MASK << THR_SHIFT
CTRL_RST = 1 << THR_SHIFT                                 # D-050: all off, 8N1, RX_THR 1, LOOPBACK 0
BAUD_MASK, BAUD_RST = 0xFFFF, 54                          # D-071: 115200 at PCLK 100 MHz
TX_IDLE, BAUD_PEND = 1 << 4, 1 << 5                       # STATUS bits (D-071)
S_TXE, S_TXF, S_RXE, S_RXF = 1, 2, 4, 8                    # STATUS [3:0]: the FIFO flags (D-071)
FE_BIT, PE_BIT = 1 << 8, 1 << 9                           # RX FIFO entry and RXDATA: error bits above the byte
FIELD_MASK = {CTRL: CTRL_MASK, BAUDDIV: BAUD_MASK, INT_EN: INTEN_MASK, INT_STATUS: 0xFF}   # named bits (D-071)
NAMES = {TXDATA: 'TXDATA', RXDATA: 'RXDATA', STATUS: 'STATUS', CTRL: 'CTRL', BAUDDIV: 'BAUDDIV', INT_EN: 'INT_EN',
         INT_STATUS: 'INT_STATUS', VERSION: 'VERSION'}
READ_MASK = {RXDATA: 0x3FF, STATUS: 0x3F, CTRL: CTRL_MASK, BAUDDIV: BAUD_MASK, INT_EN: INTEN_MASK, INT_STATUS: 0xFF,
             VERSION: 0xFF0FFFFF}


def version_value(depth):
    """VERSION as a build of this DEPTH reads it (D-104): DEPTH_LOG2 is log2 of the parameter, not a constant."""
    return V_ID << V_ID_SHIFT | (depth.bit_length() - 1) << V_DEPTH_SHIFT | V_MAJOR << V_MAJOR_SHIFT | V_MINOR

ROWS = (tuple(f'REQ-IF-{i:03d}' for i in range(1, 14)) + tuple(f'REQ-FUNC-{i:03d}' for i in range(1, 24))
        + tuple(f'REQ-ERR-{i:03d}' for i in range(1, 17)) + ('REQ-TIM-001', 'REQ-TIM-002', 'REQ-TIM-003', 'REQ-TIM-004', 'REQ-RST-001', 'REQ-PAR-001', 'REQ-PAR-002'))
#                                              every row the checker asserts; each must have a planted bug
PLANTS = {                                   # name: (row it breaks, description)
    'stall':        ('REQ-IF-001', 'PREADY low for one cycle on a write to a full TX FIFO'),
    'err_full':     ('REQ-IF-002', 'PSLVERR on a write to a full TX FIFO'),
    'stale_read':   ('REQ-IF-003', 'an empty RXDATA read returns the last popped byte'),
    'err_rxread':   ('REQ-IF-004', 'PSLVERR on every RXDATA read'),
    'head_wrong':   ('REQ-IF-005', 'a RXDATA read returns the head with bit 0 inverted'),
    'write_first':  ('REQ-IF-005', 'a read of a full RX FIFO with a receiver push in that cycle returns the new byte (write before read)'),
    'rx_store_corrupt': ('REQ-IF-005', 'the RX FIFO stores a pushed byte with bit 0 inverted (seen only by a checker that does not trust the FIFO)'),
    'full_pop_drop': ('REQ-FUNC-002', 'a receiver push in the cycle a read pops a full RX FIFO is dropped (the rejected option of D-036)'),
    'pop_two':      ('REQ-IF-006', 'a RXDATA read with two or more entries pops two in its Access cycle'),
    'double_pop':   ('REQ-IF-012', 'a RXDATA read pops in Setup as well as in Access'),
    'setup_push':   ('REQ-IF-012', 'a TXDATA write pushes in Setup as well as in Access'),
    'setup_ctrl':   ('REQ-IF-012', 'a CTRL write stores PWDATA already in its Setup cycle'),
    'idle_ovf':     ('REQ-IF-012', 'TX_OVF set in an idle cycle while the TX FIFO is full'),
    'push_corrupt': ('REQ-IF-007', 'a TXDATA write pushes PWDATA[7:0] with bit 0 inverted'),
    'err_data':     ('REQ-IF-008', 'an errored read returns 0xEE, not 0'),
    'err_ctrl':     ('REQ-IF-009', 'PSLVERR on a write to CTRL'),
    'thr_edge':     ('REQ-IF-009', 'a CTRL write with RX_THR equal to DEPTH gets PSLVERR (the legal range off by one)'),
    'err_idle':     ('REQ-IF-010', 'PSLVERR high in a Setup cycle'),
    'ovf_always':   ('REQ-IF-011', 'TX_OVF set by every TXDATA write, accepted or not'),
    'status_pop':   ('REQ-IF-011', 'a STATUS read pops the RX FIFO'),
    'ctrl_push':    ('REQ-IF-011', 'a CTRL write also pushes the TX FIFO'),
    'read_clears':  ('REQ-IF-011', 'an INT_STATUS read clears every bit (clear on read, the rejected option of D-043)'),
    'w1c_dead':     ('REQ-FUNC-001', 'a write to INT_STATUS clears nothing'),
    'w1c_zero':     ('REQ-FUNC-001', 'a write to INT_STATUS clears every bit, whatever PWDATA holds'),
    'clear_wins':   ('REQ-FUNC-001', 'a W1C clear beats a receiver set of the same bit in the same cycle (the rejected option of D-042)'),
    'push_full':    ('REQ-ERR-001', 'a write to a full TX FIFO overwrites the newest entry'),
    'accept_pop':   ('REQ-ERR-001', 'a write in the cycle of a shifter pop from a full TX FIFO is pushed (the rejected option of D-029)'),
    'no_ovf':       ('REQ-ERR-002', 'TX_OVF not set by a write to a full TX FIFO'),
    'pop_ungated':  ('REQ-ERR-003', 'the RXDATA pop is not gated by the empty flag: the read pointer passes the write pointer'),
    'partial_decode': ('REQ-ERR-004', 'decode on PADDR[4:2] only: 0x104 aliases RXDATA'),
    'ro_write':     ('REQ-ERR-005', 'a write to STATUS completes without PSLVERR'),
    'wo_read':      ('REQ-ERR-006', 'a TXDATA read completes without PSLVERR (the rejected option of D-030)'),
    'err_side':     ('REQ-ERR-007', 'a write to RXDATA gets PSLVERR but sets TX_OVF'),
    'ovf_nodecode': ('REQ-ERR-007', 'TX_OVF set by any write to the TXDATA word (0x00 to 0x03) when the TX FIFO is full'),
    'err_store':    ('REQ-ERR-007', 'a CTRL write with RX_THR 0 gets PSLVERR but is stored'),
    'errbits_lost': ('REQ-FUNC-003', 'a byte is stored in the RX FIFO without its framing and parity error bits'),
    'baud_now':     ('REQ-FUNC-004', 'a written BAUDDIV value applies at once, during a frame (the 16550 behaviour D-045 rejects)'),
    'read_active':  ('REQ-FUNC-005', 'a BAUDDIV read returns the divisor in use, not the last value written'),
    'pend_dead':    ('REQ-FUNC-006', 'STATUS.BAUD_PEND reads 0 while a written value is held'),
    'irq_mask':     ('REQ-FUNC-007', 'the TX-empty source raises irq with its INT_EN bit 0'),
    'thr_gt':       ('REQ-FUNC-007', 'irq from the RX threshold source needs a level above RX_THR, not at or above it'),
    'txen_ignored': ('REQ-FUNC-008', 'the transmitter starts frames while TX_EN is 0'),
    'txen_abort':   ('REQ-FUNC-009', 'clearing TX_EN cuts the frame in flight'),
    'rxen_ignored': ('REQ-FUNC-010', 'the receiver takes a frame while RX_EN is 0'),
    'rxen_abort':   ('REQ-FUNC-011', 'clearing RX_EN drops the frame being received (the rejected option of D-064)'),
    'fmt_live_tx':  ('REQ-FUNC-012', 'the transmitter reads STOP2 and PARITY_EN from CTRL as it stands at the frame end'),
    'fmt_live_rx':  ('REQ-FUNC-012', 'the receiver reads PARITY_EN, PARITY_ODD and STOP2 from CTRL as it stands at each sample'),
    'done_early':   ('REQ-FUNC-013', 'TX_DONE set when the last byte leaves the TX FIFO (the rejected option of D-020)'),
    'loop_leak':    ('REQ-FUNC-014', 'in loopback uart_tx follows the transmitter instead of staying high'),
    'loop_rx':      ('REQ-FUNC-014', 'in loopback the receiver still listens to uart_rx'),
    'break_two':    ('REQ-FUNC-016', 'after a framing-error push the previous sample reads 1, so one break gives a second byte (against D-089)'),
    'wait_hi':      ('REQ-FUNC-004', 'the BAUDDIV load also waits for uart_rx high, as a WAIT_HI receiver would (the rejected option of D-089)'),
    'loop_now':     ('REQ-FUNC-022', 'a LOOPBACK change applies at once, during a frame (the rejected option of D-083)'),
    'pop_any_phase': ('REQ-FUNC-015', 'the transmitter pops in any cycle, not only in a tick cycle (the rejected option of D-082)'),
    'msb_first':    ('REQ-FUNC-015', 'the transmitter sends the data bits MSB first'),
    'rx_msb':       ('REQ-FUNC-016', 'the receiver assembles the data bits MSB first'),
    'rx_late':      ('REQ-TIM-004', 'the receiver votes each bit after the start bit at ticks 11 to 13 instead of 7 to 9'),
    'no_vote':      ('REQ-FUNC-016', 'the receiver takes each bit from the tick-8 sample alone (no majority, D-078)'),
    'no_rearm':     ('REQ-FUNC-021', 'the receiver waits for a new falling edge after a good stop bit (no re-arm in STOP, D-078)'),
    'no_rearm_start': ('REQ-FUNC-021', 'the receiver waits for a new falling edge after a false start whose tick-9 sample is 0 (no re-arm in START, D-106)'),
    'rearm_fe':     ('REQ-FUNC-021', 'the receiver also re-arms after a first stop bit whose majority is 0 (a framing error)'),
    'no_false_start': ('REQ-FUNC-020', 'the receiver takes a start bit whose majority is 1 as a frame (no false-start rejection, D-073)'),
    'fs_late':      ('REQ-FUNC-020', 'after a false start the receiver returns to IDLE only after the start bit\'s 16th tick'),
    'load_restart': ('REQ-TIM-003', 'a BAUDDIV load restarts the tick counter at 0 (the rejected option of D-074)'),
    'ovr_overwrite': ('REQ-ERR-008', 'an RX overrun overwrites the newest entry (the store side of the rejected option of D-039)'),
    'no_rxovr':     ('REQ-ERR-009', 'an RX overrun does not set RX_OVR'),
    'drop_sets_err': ('REQ-ERR-010', 'a byte dropped by an overrun also sets its framing and parity bits (the rejected option of D-063)'),
    'fe_stop2':     ('REQ-ERR-011', 'with STOP2 the receiver also checks the second stop bit (the rejected option of D-062)'),
    'pe_sense':     ('REQ-ERR-012', 'the parity error uses the inverted sense (odd for even)'),
    'no_err_flag':  ('REQ-ERR-013', 'a pushed byte with a framing or parity error sets no INT_STATUS bit'),
    'baud0_ok':     ('REQ-ERR-014', 'a BAUDDIV write of 0 completes without PSLVERR and is stored'),
    'thr0_ok':      ('REQ-ERR-015', 'a CTRL write with RX_THR 0 or above DEPTH completes without PSLVERR and is stored'),
    'loop_ok':      ('REQ-ERR-016', 'before v1.0 a CTRL write with LOOPBACK 1 completes without PSLVERR (the rejected option of D-057)'),
    'tmo_768':      ('REQ-TIM-001', 'the RX timeout waits 768 ticks for every frame format (the rejected option of D-061)'),
    'tmo_drop':     ('REQ-TIM-002', 'a byte dropped by an overrun does not restart the RX timeout (the rejected option of D-063)'),
    'tick_off':     ('REQ-TIM-003', 'the baud generator ticks every BAUDDIV + 1 cycles'),
    'rst_ctrl':     ('REQ-RST-001', 'CTRL resets with TX_EN 1'),
    'version_write': ('REQ-ERR-005', 'a write to VERSION completes without PSLVERR (and stores nothing)'),
    'version_depth': ('REQ-FUNC-023', 'VERSION.DEPTH_LOG2 reads 4 (the default DEPTH 16) whatever DEPTH the build has'),
    'depth_any':    ('REQ-PAR-001', 'the parameter check accepts DEPTH 512 (the upper bound off by one power of two)'),
    'addrw_any':    ('REQ-PAR-002', 'the parameter check accepts ADDR_W 33 (the upper bound off by one)'),
    'rst_inten':    ('REQ-RST-001', 'INT_EN resets with the TX-empty enable set, so irq is high out of reset'),
    'rst_baud':     ('REQ-RST-001', 'BAUDDIV resets to 2 (the model value before D-071)'),
    'full_early':   ('REQ-FUNC-017', 'STATUS.TX_FULL reads 1 at TX level DEPTH - 1'),
    'idle_fifo':    ('REQ-FUNC-018', 'STATUS.TX_IDLE reads the TX FIFO empty flag alone, 1 while the last frame is sent'),
    'live_missing': ('REQ-FUNC-019', 'an INT_STATUS read returns 0 at the live bits [2:0]'),
    'live_stuck':   ('REQ-FUNC-019', 'a write of 1 to INT_STATUS[2:0] is stored and read back after its source falls'),
    'baud_kept':    ('REQ-IF-013', 'a BAUDDIV write stores all 32 bits of PWDATA'),
    'idle_fsm':     ('REQ-FUNC-018', 'STATUS.TX_IDLE reads the transmitter state machine alone, 1 with bytes waiting'),
    'rst_txdone':   ('REQ-RST-001', 'INT_STATUS resets with TX_DONE set'),
    'rst_rxptr':    ('REQ-RST-001', 'the RX FIFO write pointer resets to 1, so STATUS reads the RX FIFO not empty'),
    'unnamed_kept': ('REQ-IF-013', 'a CTRL write stores PWDATA[7:6], bits no field names, and a read returns them'),
}


class Stop(Exception):
    """Raised at the first failure of a planted-bug run."""


class UartConfigMailbox:
    """One PCLK-stepped model of uart_cfg_cdc's four-phase bundled-data handshake."""
    def __init__(self, reset_value):
        self.sent = self.payload = reset_value
        self.req = self.ack = False
        self.req_meta = self.req_sync = False
        self.ack_meta = self.ack_sync = False
        self.state = 'idle'
        self.done = False

    def edge(self, source_value, apply_enable):
        """Return (destination apply, prior source_done); then advance one edge."""
        old_req, old_ack = self.req, self.ack
        old_req_meta, old_req_sync = self.req_meta, self.req_sync
        old_ack_meta, old_ack_sync = self.ack_meta, self.ack_sync
        done_for_regs = self.done
        applied = None
        next_done = False
        if self.state == 'idle':
            if not old_ack_sync and source_value != self.sent:
                self.payload = self.sent = source_value
                self.req = True
                self.state = 'wait_ack'
        elif self.state == 'wait_ack':
            if old_ack_sync:
                self.req = False
                self.state = 'wait_ack_low'
        elif self.state == 'wait_ack_low' and not old_ack_sync:
            self.state = 'idle'
            next_done = source_value == self.sent
        if old_req_sync and not old_ack and apply_enable:
            applied = self.payload
            self.ack = True
        elif not old_req_sync and old_ack:
            self.ack = False
        self.req_meta, self.req_sync = old_req, old_req_meta
        self.ack_meta, self.ack_sync = old_ack, old_ack_meta
        self.done = next_done
        return applied, done_for_regs


class Slave:
    def __init__(self, plant, mode='strobe', v10=False):
        p = self.plant = plant
        self.mode, self.v10 = mode, v10
        self.tx = []                          # PCLK write-side view; UART pops return through their pointer pipeline
        self.tx_uart_q = []
        self.tx_write_pipe = [None, None]     # PCLK write pointer/data becoming visible in the UART domain
        self.tx_pop_pipe = [False, False]     # UART read pointer returning to PCLK STATUS/full logic
        self.mem, self.rd, self.wr = [0] * DEPTH, 0, 1 if p == 'rst_rxptr' else 0   # RX FIFO: pointers modulo 2 * DEPTH
        self.regs = {CTRL: CTRL_RST | (TX_EN if p == 'rst_ctrl' else 0), BAUDDIV: 2 if p == 'rst_baud' else BAUD_RST,
                     INT_EN: EN_TXE if p == 'rst_inten' else 0, INT_STATUS: TX_DONE if p == 'rst_txdone' else 0}
        self.last_pop = 0                                   # storage reset value (D-001)
        self.stalled = False
        self.active, self.pend, self.bcnt = self.regs[BAUDDIV], False, 0   # baud generator
        # PCLK and UART clocks are coincident in this vector bench. Keep the
        # four-phase baud mailbox state explicit instead of treating idle as
        # completion of the CDC transaction.
        self.baud_mailbox = UartConfigMailbox(self.regs[BAUDDIV])
        self.ctrl_u = CTRL_RST                              # destination reset is independent of planted PCLK reset faults
        self.ctrl_mailbox = UartConfigMailbox(CTRL_RST)
        self.lb = False                                     # the loopback in use (D-083)
        self.tmo = 0                                        # RX timeout count, in ticks
        self.tmo_meta = self.tmo_pclk = False               # two-stage UART-to-PCLK timeout indication
        self.rx_pclk_q = []                                  # entries whose write pointer crossed into the PCLK domain
        self.rx_pclk_level = 0                               # derived PCLK-visible occupancy
        self.rx_push_meta = self.rx_push_sync = 0
        self.rx_push_data_meta = self.rx_push_data_sync = None
        self.rx_full_meta = self.rx_full_pclk = False        # synchronized UART-side full flag used by STATUS
        self.rx_uart_level = 0
        # Sticky UART-domain events cross two PCLK pointer-sync edges and one
        # PCLK register-capture edge before becoming visible in INT_STATUS.
        self.rx_event_pipe = []
        self.tx_event_pipe = []
        self.rx_read_s0 = self.rx_read_s1 = self.rx_read_s2 = False
        self.txf = None                                     # transmitter: [bits, bit index, ticks in bit]; None: IDLE
        self.rxf = None                                     # receiver: [format, ticks since the start tick, samples]
        self.sync, self.prev = [1, 1], 1                    # 2-flop synchronizer; previous sample (D-017)

    def rx_level(self):
        return len(self.rx_pclk_q)

    def rx_list(self):
        return list(self.rx_pclk_q)

    def rx_char(self, sm, f):
        p = self.plant
        data = sm[1:9][::-1] if p == 'rx_msb' else sm[1:9]
        byte = 0
        for j, x in enumerate(data):
            byte |= x << j
        pb = 1 if f & PAR_EN else 0
        fe = sm[9 + pb] == 0 or (p == 'fe_stop2' and bool(f & STOP2) and sm[10 + pb] == 0)
        pe = False
        if pb:
            ones = sum(data) + sm[9]
            pe = (ones % 2 == 1) != bool(f & PAR_ODD)
            if p == 'pe_sense':
                pe = not pe
        return byte | (FE_BIT if fe else 0) | (PE_BIT if pe else 0)

    def cycle(self, psel, penable, pwrite, paddr, pwdata, sp=False, rp=None, uart_rx=1):
        """One PCLK cycle: outputs from the state at the start of the cycle, then the update at the clock edge."""
        p = self.plant
        ctrl = self.regs[CTRL]
        ctrl_uart = self.ctrl_u                             # destination value visible before this edge
        ctrl_source = ctrl                                  # source value visible before this edge's APB write
        baud_source = self.regs[BAUDDIV]  # source value sampled before this edge's APB write
        tx_full, rx_empty = len(self.tx) == DEPTH, self.rx_level() == 0
        rx_uart_level_edge = self.rx_uart_level - int(self.rx_read_s2)
        rx_full_u = rx_uart_level_edge == DEPTH
        off = paddr & 0x1C if p == 'partial_decode' else paddr
        err = (off not in REGS) or (pwrite and off in READ_ONLY) or (not pwrite and off == TXDATA)
        if pwrite and off == BAUDDIV and not pwdata & BAUD_MASK and p != 'baud0_ok':
            err = True                                                       # D-044
        if pwrite and off == CTRL:
            thr = (pwdata >> THR_SHIFT) & THR_MASK
            if (not 1 <= thr <= DEPTH and p != 'thr0_ok') or (pwdata & LOOPBACK and not self.v10 and p != 'loop_ok'):
                err = True                                                   # D-048, D-057
            if p == 'thr_edge' and thr == DEPTH:
                err = True
        if (p == 'ro_write' and pwrite and off == STATUS) or (p == 'wo_read' and not pwrite and off == TXDATA) \
                or (p == 'version_write' and pwrite and off == VERSION):
            err = False
        access = psel and penable
        pready = not (p == 'stall' and access and pwrite and off == TXDATA and tx_full and not self.stalled)
        self.stalled = not pready
        done = access and pready
        pslverr = done and err
        if done and ((p == 'err_full' and pwrite and off == TXDATA and tx_full)
                     or (p == 'err_rxread' and not pwrite and off == RXDATA)
                     or (p == 'err_ctrl' and pwrite and off == CTRL)):
            pslverr = True
        if p == 'err_idle' and psel and not penable:
            pslverr = True
        # live interrupt sources and irq (D-046), from the state at the start of the cycle
        lvl = self.rx_level()
        thr_now = (ctrl >> THR_SHIFT) & THR_MASK
        limit = 768 if p == 'tmo_768' else {0: 640, STOP2: 704, PAR_EN: 704, PAR_EN | STOP2: 768}[ctrl_uart & (PAR_EN | STOP2)]
        en = self.regs[INT_EN]
        tmo_source = lvl > 0 and self.tmo >= limit
        live = (len(self.tx) == 0, self.rx_pclk_level >= thr_now,
                self.rx_pclk_level > 0 and self.tmo_pclk)                           # PCLK-visible timeout source
        live_irq = (live[0], self.rx_pclk_level > thr_now, live[2]) if p == 'thr_gt' else live
        irq = any(src and (en >> i & 1 or (p == 'irq_mask' and i == 0)) for i, src in enumerate(live_irq)) \
            or bool(self.regs[INT_STATUS] & (en >> EN_SHIFT))
        tick = self.bcnt == self.active if p == 'tick_off' else self.bcnt >= self.active - 1   # >=: D-074
        lb = self.v10 and (bool(ctrl & LOOPBACK) if p == 'loop_now' else self.lb)   # D-083 plant: immediate loopback
        txf = self.txf
        serial = 1 if txf is None or txf[1] >= len(txf[0]) else txf[0][txf[1]]
        uart_tx = 1 if lb and p != 'loop_leak' else serial
        # transmitter
        pop, tx_end = False, False
        if self.mode == 'strobe':
            pop = sp and bool(self.tx_uart_q)
        elif txf is None:
            pop = bool(self.tx_uart_q) and bool(ctrl_uart & TX_EN or p == 'txen_ignored') and (tick or p == 'pop_any_phase')  # D-082
        elif p == 'txen_abort' and not ctrl_uart & TX_EN:
            txf = None
        elif tick:
            bits, i, k = txf
            k += 1
            if k == 16:
                i, k = i + 1, 0
            n = 10 + bool(ctrl_uart & PAR_EN) + bool(ctrl_uart & STOP2) if p == 'fmt_live_tx' else len(bits)
            txf = None if i >= n else [bits, i, k]
            tx_end = txf is None
        if pop and self.mode == 'line':
            b = self.tx_uart_q[0]
            data = [(b >> j) & 1 for j in range(8)]
            if p == 'msb_first':
                data.reverse()
            bits = [0] + data
            if ctrl_uart & PAR_EN:
                par = 0
                for x in data:
                    par ^= x
                bits.append(par ^ (1 if ctrl_uart & PAR_ODD else 0))
            bits += [1, 1] if ctrl_uart & STOP2 else [1]
            txf = [bits, 0, 0]
        tx_done = (pop and len(self.tx_uart_q) == 1) if p == 'done_early' else (tx_end and not self.tx_uart_q)
        # receiver
        rx_in = uart_rx                                  # D-083: the synchronizer takes the pin; the mux follows it
        sample, prev, rxf, char, rx_start = (serial if lb and p != 'loop_rx' else self.sync[1]), self.prev, self.rxf, None, False
        if self.mode == 'strobe':
            char = rp
        elif rxf is not None and p == 'rxen_abort' and not ctrl_uart & RX_EN:
            rxf = None
        elif tick:
            if rxf is None:
                if prev == 1 and sample == 0 and (ctrl_uart & RX_EN or p == 'rxen_ignored'):
                    rxf, rx_start = [ctrl_uart & FMT, 0, [], []], True
            else:
                # D-078: each bit is the majority of the samples at ticks 7, 8 and 9 of the bit after the detecting tick,
                # decided at tick 9 ('rx_late': ticks 11 to 13 for the bits after the start bit; 'no_vote': tick 8 alone)
                f = ctrl_uart if p == 'fmt_live_rx' else rxf[0]
                k, sm, vt = rxf[1] + 1, rxf[2], rxf[3]
                pts = (11, 12, 13) if p == 'rx_late' and k >= 16 else (7, 8, 9)
                if k % 16 in pts and (p != 'no_vote' or k % 16 == pts[1]):
                    vt = vt + [sample]
                if k % 16 == pts[2]:
                    sm, vt = sm + [int(2 * sum(vt) > len(vt))], []
                if len(sm) == 1 and sm[0] == 1 and k % 16 == pts[2] and p != 'no_false_start':
                    # D-073: a false start, back to IDLE with no push ('fs_late': only at the start bit's 16th tick)
                    rxf = [rxf[0], k, sm, vt] if p == 'fs_late' else None
                    if p not in ('fs_late', 'no_rearm_start') and sample == 0 and (ctrl_uart & RX_EN or p == 'rxen_ignored'):
                        rxf, rx_start = [ctrl_uart & FMT, 0, [], []], True # D-106: re-arm in START
                elif p == 'fs_late' and len(sm) == 1 and sm[0] == 1 and k >= 16:
                    rxf = None
                elif len(sm) == 10 + bool(f & PAR_EN) + bool(p == 'fe_stop2' and f & STOP2):
                    rxf, char = None, self.rx_char(sm, f)
                    if (sm[-1] == 1 or p == 'rearm_fe') and sample == 0 and p != 'no_rearm' and (ctrl_uart & RX_EN or p == 'rxen_ignored'):
                        rxf, rx_start = [ctrl_uart & FMT, 0, [], []], True # D-078: re-arm in STOP
                else:
                    rxf = [rxf[0], k, sm, vt]
            prev = sample
            if p == 'break_two' and char is not None and char & FE_BIT and rxf is None:
                prev = 1
        # APB reads
        prdata, pop_rx, push_tx, set_ovf, wreg, clear, stick = 0, False, False, False, None, 0, 0
        if done and not pwrite:
            if err:
                prdata = 0xEE if p == 'err_data' else 0
            elif off == RXDATA:
                if not rx_empty:
                    prdata, pop_rx = self.rx_pclk_q[0] ^ (p == 'head_wrong'), True
                    if p == 'write_first' and char is not None and self.rx_level() == DEPTH:
                        prdata = char
                elif p == 'pop_ungated':
                    pop_rx = True
                elif p == 'stale_read':
                    prdata = self.last_pop
            elif off == STATUS:
                rx_pclk_empty = self.rx_pclk_level == 0
                prdata = (S_TXE if not self.tx else 0) | (S_TXF if tx_full or (p == 'full_early' and len(self.tx) == DEPTH - 1) else 0) | (S_RXE if rx_pclk_empty else 0) \
                    | (S_RXF if self.rx_full_pclk else 0) \
                    | (TX_IDLE if (not self.tx or p == 'idle_fsm') and (txf is None or p == 'idle_fifo') else 0) | (BAUD_PEND if self.pend and p != 'pend_dead' else 0)
                pop_rx = p == 'status_pop' and not rx_empty
            elif off == BAUDDIV:
                prdata = self.active if p == 'read_active' else self.regs[BAUDDIV]
            elif off == VERSION:
                prdata = version_value(16 if p == 'version_depth' else DEPTH)
            else:
                prdata = self.regs.get(off, 0)
                if off == INT_STATUS and p != 'live_missing':   # the live sources read at [2:0], read-only (D-071)
                    prdata |= sum(b for b, src in zip((EN_TXE, EN_THR, EN_TMO), live, strict=True) if src)
                if off == INT_STATUS and p == 'read_clears':
                    clear = STICKY
        setup = psel and not penable
        pop_rx_extra = p == 'pop_two' and done and not pwrite and off == RXDATA and self.rx_level() >= 2
        if p == 'double_pop' and setup and not pwrite and off == RXDATA and not rx_empty:
            pop_rx = True
        if p == 'setup_push' and setup and pwrite and off == TXDATA and not tx_full:
            push_tx = True
        if p == 'setup_ctrl' and setup and pwrite and off == CTRL:
            wreg = (CTRL, pwdata & CTRL_MASK)
        if p == 'idle_ovf' and not psel and tx_full:
            set_ovf = True
        # APB writes
        if done and pwrite and not err:
            if off == TXDATA:
                if not tx_full or (p == 'accept_pop' and pop):
                    push_tx = True
                    set_ovf = p == 'ovf_always'
                else:
                    set_ovf = p != 'no_ovf'
                    if p == 'push_full':
                        self.tx[-1] = pwdata & 0xFF
            elif off == INT_STATUS:
                clear = STICKY if p == 'w1c_zero' else 0 if p == 'w1c_dead' else pwdata & STICKY
                if p == 'live_stuck':
                    stick = pwdata & 7
            elif off == CTRL:
                wreg = (CTRL, pwdata & (CTRL_MASK | (0xC0 if p == 'unnamed_kept' else 0)) & ~(0 if self.v10 else LOOPBACK))
                push_tx = p == 'ctrl_push' and not tx_full
            elif off == BAUDDIV:
                wreg = (BAUDDIV, pwdata if p == 'baud_kept' else pwdata & BAUD_MASK)
            elif off == VERSION:
                pass                                                         # a constant: nothing to store (D-104)
            else:
                wreg = (INT_EN, pwdata & INTEN_MASK)
        if p == 'err_store' and pslverr and pwrite and off == CTRL and not (pwdata >> THR_SHIFT) & THR_MASK:
            wreg = (CTRL, pwdata & CTRL_MASK)
        if (p == 'err_side' and pslverr and pwrite and off == RXDATA) or \
           (p == 'ovf_nodecode' and done and pwrite and paddr < 4 and tx_full):
            set_ovf = True
        # clock edge: the APB access has read the flags above; then the shifter and the receiver act
        if pop_rx:
            self.last_pop = self.rx_pclk_q.pop(0)
            self.rd = (self.rd + 1) % (2 * DEPTH)
        if pop_rx_extra and self.rx_pclk_q:
            self.last_pop = self.rx_pclk_q.pop(0)
            self.rd = (self.rd + 1) % (2 * DEPTH)
        tx_write_data = (pwdata & 0xFF) ^ (p == 'push_corrupt') if push_tx else None
        tx_pop_accepted, _ = tx_fifo_edge(self.tx, self.tx_uart_q, self.tx_write_pipe,
                                          self.tx_pop_pipe, tx_write_data, pop)
        assert tx_pop_accepted == pop
        # Deliver only events whose independent event-FIFO pointer crossing
        # has completed. The PCLK register consumes the visible event on this
        # edge; a source event generated below starts its crossing afterward.
        rx_source_event = 0
        # TX_OVF is generated in PCLK. TX_DONE is delivered only after its
        # separate UART-to-PCLK event-FIFO crossing below.
        sets, accepted = (TX_OVF if set_ovf else 0), False
        if char is not None:
            keep = not (p == 'full_pop_drop' and pop_rx and self.rx_level() == DEPTH - 1)  # level was DEPTH
            uart_keep = rx_uart_level_edge < DEPTH
            if keep and uart_keep:
                v = char & 0xFF if p == 'errbits_lost' else char
                self.mem[self.wr % DEPTH] = v ^ (p == 'rx_store_corrupt')
                self.wr = (self.wr + 1) % (2 * DEPTH)
                accepted = True
                self.rx_uart_level += 1
                if p != 'no_err_flag':
                    rx_source_event |= (FE if char & FE_BIT else 0) | (PE if char & PE_BIT else 0)
            elif keep:                                       # overrun: the byte is dropped (D-039, D-063)
                if p == 'ovr_overwrite':
                    self.mem[(self.wr - 1) % DEPTH] = char
                rx_source_event |= 0 if p == 'no_rxovr' else RX_OVR
                if p == 'drop_sets_err':
                    rx_source_event |= (FE if char & FE_BIT else 0) | (PE if char & PE_BIT else 0)
        rx_cdc_sets, self.rx_event_pipe = rx_event_cdc_step(self.rx_event_pipe, rx_source_event)
        tx_cdc_sets, self.tx_event_pipe = rx_event_cdc_step(
            self.tx_event_pipe, TX_DONE if tx_done else 0)
        sets |= rx_cdc_sets | tx_cdc_sets
        st = self.regs[INT_STATUS]
        self.regs[INT_STATUS] = (((st | sets) & ~clear) if p == 'clear_wins' else ((st & ~clear) | sets)) | stick
        if self.txf is None and self.rxf is None:       # D-083: LOOPBACK applies with both state machines in IDLE
            self.lb = bool(ctrl_uart & LOOPBACK)
        if p == 'baud_now' and self.pend:
            self.active, self.pend = self.regs[BAUDDIV], False          # D-074: the counter keeps counting
            self.bcnt = 0 if tick or p == 'load_restart' else self.bcnt + 1
        else:
            self.bcnt = 0 if tick else self.bcnt + 1
        # Advance the source FSM, destination request synchronizer, and
        # destination acknowledge in nonblocking-assignment order.
        apply_enable = self.txf is None and self.rxf is None and (p != 'wait_hi' or self.sync[1])
        applied_div, old_baud_done = self.baud_mailbox.edge(baud_source, apply_enable)
        if applied_div is not None:
            self.active = applied_div
        applied_ctrl, _ = self.ctrl_mailbox.edge(ctrl_source, self.txf is None and self.rxf is None)
        if applied_ctrl is not None:
            self.ctrl_u = applied_ctrl
        if wreg:
            self.regs[wreg[0]] = wreg[1]
            if wreg[0] == BAUDDIV:
                self.pend = True
        elif old_baud_done:
            self.pend = False
        rx_read = done and not pwrite and off == RXDATA and not err
        if rx_read or (char is not None and (accepted or p != 'tmo_drop')):
            self.tmo = 0
        elif tick:
            self.tmo = min(self.tmo + 1, 1023)
        self.tmo_pclk, self.tmo_meta = self.tmo_meta, tmo_source
        self.rx_uart_level -= int(self.rx_read_s2)
        # A successful PCLK read advances the read pointer even when it
        # removes the final visible entry. Preserve that crossing token so
        # the UART-side occupancy releases the corresponding write slot.
        self.rx_read_s2, self.rx_read_s1, self.rx_read_s0 = self.rx_read_s1, self.rx_read_s0, bool(rx_read and not rx_empty)
        if self.rx_push_data_sync is not None:
            self.rx_pclk_q.append(self.rx_push_data_sync)
        self.rx_pclk_level = len(self.rx_pclk_q)
        self.rx_push_sync, self.rx_push_meta = self.rx_push_meta, int(accepted)
        self.rx_push_data_sync, self.rx_push_data_meta = self.rx_push_data_meta, (v if accepted else None)
        self.rx_full_pclk, self.rx_full_meta = self.rx_full_meta, rx_full_u
        assert 0 <= self.rx_uart_level <= DEPTH
        assert self.rx_pclk_level == len(self.rx_pclk_q) <= DEPTH
        assert bool(self.rx_push_sync) == (self.rx_push_data_sync is not None)
        assert bool(self.rx_push_meta) == (self.rx_push_data_meta is not None)
        self.txf, self.rxf, self.prev = txf, rxf, prev
        self.sync = [rx_in, self.sync[0]]
        return dict(pready=pready, pslverr=pslverr, prdata=prdata, irq=irq, uart_tx=uart_tx, tick=tick,
                    pop=pop, push=char, uart_rx=uart_rx, rx_start=rx_start, rx_s=sample)


def depth_accepted(depth, plant=None):
    """Slave side of REQ-PAR-001: the elaboration parameter check of D-040 (conventions rule 3 in the RTL)."""
    top = 512 if plant == 'depth_any' else 256
    return 4 <= depth <= top and depth & (depth - 1) == 0


def addrw_accepted(addr_w, plant=None):
    """Slave side of REQ-PAR-002: the elaboration parameter check of D-079 (conventions rule 3 in the RTL)."""
    return 5 <= addr_w <= (33 if plant == 'addrw_any' else 32)


def check_addrw(c, plant):
    """Checker side of REQ-PAR-002: every value from 0 to 64, against the legal set written out by hand."""
    legal = {5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32}
    for w in range(65):
        if addrw_accepted(w, plant) != (w in legal):
            c.fail('REQ-PAR-002', f'ADDR_W {w} {"accepted" if w not in legal else "refused"} by the parameter check')


def check_depth(c, plant):
    """Checker side of REQ-PAR-001: every value from 0 to 1024, against the legal set written out by hand."""
    legal = {4, 8, 16, 32, 64, 128, 256}
    for d in range(1025):
        if depth_accepted(d, plant) != (d in legal):
            c.fail('REQ-PAR-001', f'DEPTH {d} {"accepted" if d not in legal else "refused"} by the parameter check')


def observe(s):
    return dict(tx=list(s.tx), rx=s.rx_list(), regs=dict(s.regs), active=s.active, pend=s.pend,
                ctrl_u=s.ctrl_u, tx_idle=s.txf is None, rx_idle=s.rxf is None)


COV = {
    'A': ('tx full write', 'write on a shifter pop, tx full', 'errored write, tx full', 'empty read with push',
          'w1c clear of a set TX_OVF', 'w1c write of 0, TX_OVF set', 'pop and push, rx full',
          'empty read after a nonzero pop', 'rx overrun drop', 'overrun of a byte with an error',
          'push with a framing error', 'push with a parity error', 'read of a byte with error bits',
          'receiver set meets its W1C clear', 'INT_STATUS read with a bit set', 'BAUDDIV write of 0',
          'CTRL write with RX_THR 0', 'CTRL write with RX_THR above DEPTH', 'CTRL write with LOOPBACK 1',
          'BAUDDIV write of 1', 'CTRL write with RX_THR 1', 'CTRL write with RX_THR DEPTH',
          'irq from TX empty', 'irq from RX threshold', 'irq from RX timeout', 'irq from TX_OVF', 'irq from RX_OVR',
          'irq from framing error', 'irq from parity error', 'timeout at 640 ticks', 'timeout at 704 ticks',
          'timeout at 768 ticks', 'timeout restart by a dropped byte', 'timeout restart by a read',
          'STATUS read with the TX FIFO full', 'STATUS read with the RX FIFO full', 'INT_STATUS read with a live bit set',
          'STATUS read with the TX FIFO at DEPTH-1', 'STATUS read with the TX FIFO empty', 'STATUS read with the RX FIFO empty',
          'read of a byte with both error bits', 'VERSION read', 'write to VERSION',
          'VERSION read after a write to VERSION'),
    'B': ('BAUDDIV load during a break', 'tx frame 8N1', 'tx frame with parity', 'tx frame with 2 stop bits', 'rx frame with a framing error',
          'rx frame with a parity error', 'false start rejected', 're-arm at a false start', 'second stop bit 0 not checked', 'tx_en cleared during a frame',
          'rx_en cleared during a frame', 'frame sent with RX_EN 0', 'format change during a tx frame',
          'format change during an rx frame', 'TX_DONE set', 'irq from TX_DONE', 'baud load deferred by a frame',
          'tick at once after a load to a smaller divisor',
          'frame starts in a load cycle', 'STATUS read with BAUD_PEND set', 'BAUDDIV read while pending',
          'rx overrun in line mode', 'STATUS read with TX_IDLE 0 and the TX FIFO empty',
          'STATUS read with bytes waiting and the transmitter in IDLE', 'STATUS read with TX_IDLE 1',
          'legal CTRL write with bits no field names set', 'legal BAUDDIV write with bits no field names set',
          'legal INT_EN write with bits no field names set', 'legal INT_STATUS write with bits no field names set',
          'INT_STATUS write of 1 to a live bit'),
    'C': ('loopback frame received', 'uart_rx edge ignored in loopback', 'CTRL write with LOOPBACK 1 stored',
          'LOOPBACK change deferred by a frame', 'CTRL read while a LOOPBACK change is held'),
}
SOURCES = ('TX empty', 'RX threshold', 'RX timeout', 'TX_OVF', 'RX_OVR', 'framing error', 'parity error', 'TX_DONE')


def rx_event_cdc_step(pending, source_mask):
    """Advance the two pointer-sync edges and PCLK sticky-register capture edge."""
    delivered, next_pending = 0, []
    for event_mask, edges_left in pending:
        if edges_left <= 1:
            delivered |= event_mask
        else:
            next_pending.append((event_mask, edges_left - 1))
    if source_mask:
        next_pending.append((source_mask, 3))
    assert all(mask and edges_left > 0 for mask, edges_left in next_pending)
    return delivered, next_pending


def tx_fifo_edge(pclk_q, uart_q, write_pipe, pop_pipe, write_data, pop_request):
    """Advance one TX FIFO edge with separate PCLK and UART pointer views."""
    accepted_pop = bool(pop_request and uart_q)
    popped_data = uart_q[0] if accepted_pop else None
    matured_write = write_pipe[1]
    matured_pop = pop_pipe[1]
    if accepted_pop:
        uart_q.pop(0)
    if matured_pop:
        assert pclk_q, 'TX read pointer crossed without a PCLK-visible entry'
        pclk_q.pop(0)
    if matured_write is not None:
        uart_q.append(matured_write)
    if write_data is not None:
        pclk_q.append(write_data)
    write_pipe[:] = [write_data, write_pipe[0]]
    pop_pipe[:] = [accepted_pop, pop_pipe[0]]
    assert len(uart_q) <= len(pclk_q) <= DEPTH
    assert len(write_pipe) == len(pop_pipe) == 2
    return accepted_pop, popped_data


class Checker:
    """Predicts the next state of every cycle from pins, strobes and observations; reports under row IDs."""
    def __init__(self, run, mode, v10):
        self.mode, self.v10 = mode, v10
        self.fails, self.stop = [], False
        self.q, self.last = [], 0        # RX FIFO as the checker sees it (D-037): receiver push strobe, pops at the pins
        self.qt = []                     # TX FIFO as the checker sees it (D-038): writes at the pins, shifter pop strobe
        self.tx_uart_q = []
        self.tx_write_pipe = [None, None]
        self.tx_pop_pipe = [False, False]
        self.n = 0
        self.since = None                # cycles since the last tick; None: the next interval is not checked
        self.brk = False                 # the last frame on uart_rx was a break
        self.v_written = False           # a write to VERSION has completed (its read-back is a REQ-FUNC-023 corner)
        self.lb_ck = False               # D-083: the loopback in use, as the checker holds it
        self.floor = 0                   # D-074: after a load, the next tick no earlier than this many cycles
        self.baud_mailbox = UartConfigMailbox(BAUD_RST)
        self.ctrl_mailbox = UartConfigMailbox(CTRL_RST)
        self.ctrl_u = CTRL_RST
        self.ticks, self.restart = 0, 'reset'   # ticks since the last RX timeout restart, and what restarted it
        self.tmo_meta = self.tmo_pclk = False    # independent two-stage PCLK timeout-source model
        self.rx_pclk_level = 0                   # PCLK-visible level for the independent timeout gate
        self.rx_push_meta = self.rx_push_sync = 0
        self.rx_push_data_meta = self.rx_push_data_sync = None
        self.rx_full_meta = self.rx_full_pclk = False
        # UART-side FIFO occupancy is separate from the PCLK queue: RXDATA
        # reads cross back through the read-pointer synchronizer before they
        # free a UART-side write slot.
        self.rx_uart_level = 0
        self.rx_event_pipe = []          # independent RX sticky-event CDC state
        self.tx_event_pipe = []          # independent UART TX_DONE event-FIFO state
        self.rx_read_s0 = self.rx_read_s1 = self.rx_read_s2 = False
        self.txm = self.rxm = None       # the frame the transmitter sends; the frame the receiver takes
        self.line = []                   # frames started on the receiver's input, newest last
        self.after, self.rx_pin = None, 1
        self.cov = dict.fromkeys(COV[run], 0)

    def bump(self, key, n=1):
        if key in self.cov:                          # each run counts only its own corner cases
            self.cov[key] += n

    def fail(self, req, msg):
        self.fails.append(f'{req}: {msg}')
        if self.stop:
            raise Stop

    def line_start(self, fr):
        """The stimulus starts a frame on the receiver's input (called between two cycles)."""
        a = self.after
        fr.update(det=False, tk=0, elig=bool(a['ctrl_u'] & RX_EN) and a['rx_idle'] and self.rxm is None)
        if not a['ctrl_u'] & RX_EN:
            self.bump('frame sent with RX_EN 0', 1)
        self.line.append(fr)
        self.brk = bool(fr.get('brk'))                   # a break on uart_rx (D-089's cover)

    def tx_row(self, m):
        return 'REQ-FUNC-009' if m and m['off'] else 'REQ-FUNC-012' if m and m['changed'] else 'REQ-FUNC-015'

    def check(self, pins, out, before, after, sp, rp):
        psel, penable, pwrite, paddr, pwdata = pins
        pready, pslverr, prdata = out['pready'], out['pslverr'], out['prdata']
        pop, push, tick = out['pop'], out['push'], out['tick']
        rx0, r0 = before['rx'], before['regs']
        tx1, rx1, r1 = after['tx'], after['rx'], after['regs']
        ctrl0 = r0[CTRL]
        ctrl_u0 = before['ctrl_u']
        if self.ctrl_u != ctrl_u0:
            self.fail('REQ-FUNC-004', f'CTRL CDC model 0x{self.ctrl_u:X}, observed applied CTRL 0x{ctrl_u0:X}')
        applied_ctrl, _ = self.ctrl_mailbox.edge(ctrl0, before['tx_idle'] and before['rx_idle'])
        if applied_ctrl is not None:
            self.ctrl_u = applied_ctrl
        if self.ctrl_u != after['ctrl_u']:
            self.fail('REQ-FUNC-004', f'CTRL CDC applied 0x{after["ctrl_u"]:X}, model 0x{self.ctrl_u:X}')
        lb = self.v10 and self.lb_ck                     # D-083: the loopback in use, held until both are in IDLE
        line = self.mode == 'line'
        if before['tx_idle'] and before['rx_idle']:
            self.lb_ck = bool(ctrl_u0 & LOOPBACK)
        elif self.v10 and bool(ctrl0 & LOOPBACK) != self.lb_ck:
            self.bump('LOOPBACK change deferred by a frame', 1)
        if self.n == 0 and (ctrl0 != CTRL_RST or r0[INT_EN] != 0 or r0[BAUDDIV] != BAUD_RST or r0[INT_STATUS] != 0
                            or before['tx'] or before['rx'] or not before['tx_idle'] or not before['rx_idle']):
            self.fail('REQ-RST-001', f'out of reset CTRL 0x{ctrl0:X}, INT_EN 0x{r0[INT_EN]:X}, BAUDDIV {r0[BAUDDIV]}, '
                      f'INT_STATUS 0x{r0[INT_STATUS]:X}, FIFOs {len(before["tx"])}/{len(before["rx"])}')
        self.n += 1
        q0, qt0 = list(self.q), list(self.qt)
        rx_full_u = self.rx_uart_level - int(self.rx_read_s2) == DEPTH
        txm0 = self.txm                  # the frame the transmitter sends, as the cycle starts
        # irq (D-046): the live sources from the checker's own queues and tick count, the events from INT_STATUS
        en, thr = r0[INT_EN], ctrl0 >> THR_SHIFT & THR_MASK
        limit = 64 * (10 + (1 if ctrl_u0 & PAR_EN else 0) + (1 if ctrl_u0 & STOP2 else 0))
        tmo_source = bool(q0) and self.ticks >= limit
        tmo = self.rx_pclk_level > 0 and self.tmo_pclk
        # INT_STATUS[1] observes the PCLK-visible RX level at this read edge;
        # include the synchronized push arriving on the same model edge.
        rx_level_src = self.rx_pclk_level
        srcs = [not qt0, rx_level_src >= thr, tmo] + [bool(r0[INT_STATUS] >> k & 1) for k in range(3, 8)]
        act = [i for i, s in enumerate(srcs) if s and en >> i & 1]
        exp_irq = bool(act)
        if out['irq'] != exp_irq:
            other = [i for i in act if i != 2]
            row = 'REQ-FUNC-007'
            if not other and en & EN_TMO:
                row = 'REQ-TIM-001' if self.restart in ('push', 'reset') else 'REQ-TIM-002'
            self.fail(row, f'irq {out["irq"]}, expected {exp_irq} (INT_EN 0x{en:X})')
        if len(act) == 1:
            self.bump(f'irq from {SOURCES[act[0]]}')
        if tmo and self.ticks == limit:
            self.bump(f'timeout at {limit} ticks', 1)
        # baud tick (REQ-TIM-003): one tick every `active` cycles; across a load (D-074) the counter keeps counting, so
        # the next tick comes after max(new divisor, cycles already counted at the load + 1)
        a0 = before['active']
        exp = max(a0, self.floor)
        if tick:
            if self.since is not None and self.since + 1 != exp:
                self.fail('REQ-TIM-003', f'tick after {self.since + 1} cycles, expected {exp} (BAUDDIV in use {a0})')
            if self.floor > a0 and self.since is not None:
                self.bump('tick at once after a load to a smaller divisor', 1)
            self.since, self.floor = 0, 0
        elif self.since is not None:
            self.since += 1
            if self.since >= exp:
                self.fail('REQ-TIM-003', f'no tick for {self.since} cycles, expected one after {exp} (BAUDDIV in use {a0})')
                self.since = None
        applied_div, done_for_regs = self.baud_mailbox.edge(
            r0[BAUDDIV], before['tx_idle'] and before['rx_idle'])
        load = applied_div is not None                   # destination apply edge, not merely idle
        baud_write = psel and penable and pready and pwrite and paddr == BAUDDIV and not pslverr
        exp_active = applied_div if load else a0
        exp_pend = True if baud_write else False if done_for_regs else before['pend']
        if load and self.since is not None:
            self.floor = self.since + 1
        if before['pend'] and not load:
            self.bump('baud load deferred by a frame', line)
        if load and out['uart_rx'] == 0 and self.brk:    # D-060: the receiver is in IDLE during a break (D-089)
            self.bump('BAUDDIV load during a break', line)
        # the APB transfer
        exp_tx = list(qt0)
        if self.tx_pop_pipe[1]:
            assert exp_tx, 'TX read-pointer return without a PCLK-visible checker entry'
            exp_tx.pop(0)
        tx_write_data = None
        if pop and not qt0:
            self.fail('REQ-IF-007', 'shifter pop strobe with the TX FIFO empty')
        rx_read = psel and penable and pready and not pwrite and paddr == RXDATA
        matured_rx = self.rx_push_data_sync
        self.q = q0[1:] if rx_read and q0 else list(q0)
        if rx_read and q0:
            self.last = q0[0]
        # The receiver write is accepted against the UART-domain full flag.
        # PCLK queue occupancy is maintained independently above; it cannot
        # determine whether a write slot has crossed back through the CDC.
        accepted = push is not None and (self.rx_uart_level - int(self.rx_read_s2)) < DEPTH
        if matured_rx is not None:
            self.q.append(matured_rx)
        exp_rx = [list(self.q)]
        exp_r, sets, w1c, ctrl_new = dict(r0), 0, False, None
        access = psel and penable
        if access and not pready:
            self.fail('REQ-IF-001', f'PREADY low in an Access cycle at 0x{paddr:X}')
        if pslverr and not (access and pready):
            self.fail('REQ-IF-010', 'PSLVERR high outside the last cycle of a transfer')
        own = 'REQ-IF-012'                 # a cycle that completes no transfer: no APB side effect at all
        txw_full = False
        if access and pready:
            unmapped = paddr not in REGS
            ro_write = pwrite and paddr in READ_ONLY
            wo_read = not pwrite and paddr == TXDATA
            baud0 = pwrite and paddr == BAUDDIV and not pwdata & BAUD_MASK
            t = pwdata >> THR_SHIFT & THR_MASK
            thr_bad = pwrite and paddr == CTRL and not 1 <= t <= DEPTH
            loop_bad = pwrite and paddr == CTRL and bool(pwdata & LOOPBACK) and not self.v10
            expect_err = unmapped or ro_write or wo_read or baud0 or thr_bad or loop_bad
            if pwrite and expect_err and len(qt0) == DEPTH:
                self.bump('errored write, tx full', 1)
            for cond, name in ((baud0, 'BAUDDIV write of 0'), (thr_bad and t == 0, 'CTRL write with RX_THR 0'),
                               (thr_bad and t > DEPTH, 'CTRL write with RX_THR above DEPTH'),
                               (loop_bad, 'CTRL write with LOOPBACK 1')):
                if cond and name in self.cov:
                    self.bump(name, 1)
            if not expect_err:                     # the legal edges next to the errored values (REQ-IF-009)
                for cond, name in ((paddr == BAUDDIV and pwdata & BAUD_MASK == 1, 'BAUDDIV write of 1'),
                                   (paddr == CTRL and t == 1, 'CTRL write with RX_THR 1'),
                                   (paddr == CTRL and t == DEPTH, 'CTRL write with RX_THR DEPTH')):
                    if pwrite and cond:
                        self.bump(name, 1)
            if unmapped and not pslverr:
                self.fail('REQ-ERR-004', f'no PSLVERR at unmapped offset 0x{paddr:X}')
            if ro_write and paddr == VERSION:
                self.bump('write to VERSION', 1)
                self.v_written = True
            if ro_write and not pslverr:
                self.fail('REQ-ERR-005', f'no PSLVERR on a write to read-only 0x{paddr:X}')
            if wo_read and not pslverr:
                self.fail('REQ-ERR-006', 'no PSLVERR on a read of write-only TXDATA')
            if baud0 and not pslverr:
                self.fail('REQ-ERR-014', 'no PSLVERR on a BAUDDIV write of 0')
            if thr_bad and not pslverr:
                self.fail('REQ-ERR-015', f'no PSLVERR on a CTRL write with RX_THR {t}')
            if loop_bad and not pslverr:
                self.fail('REQ-ERR-016', 'no PSLVERR on a CTRL write with LOOPBACK 1 before v1.0')
            if pslverr and not pwrite and prdata != 0:
                self.fail('REQ-IF-008', f'errored read at 0x{paddr:X} returned 0x{prdata:X}')
            if not expect_err and not pwrite and prdata & ~READ_MASK.get(paddr, 0xFFFFFFFF):
                self.fail('REQ-IF-013', f'read of 0x{paddr:X} returned 0x{prdata:X}: bits no field names are set')
            if not expect_err and pwrite and paddr in FIELD_MASK and pwdata & ~FIELD_MASK[paddr]:
                self.bump(f'legal {NAMES[paddr]} write with bits no field names set', 1)
            if not expect_err and pwrite and paddr == INT_STATUS and pwdata & 7:
                self.bump('INT_STATUS write of 1 to a live bit', 1)
            if expect_err:
                own = 'REQ-ERR-007'
            else:
                own = 'REQ-IF-011'
                if pslverr:
                    row = 'REQ-IF-002' if pwrite and paddr == TXDATA else \
                          'REQ-IF-004' if not pwrite and paddr == RXDATA else 'REQ-IF-009'
                    self.fail(row, f'PSLVERR on a legal access at 0x{paddr:X}')
                if pwrite and paddr == TXDATA:
                    if len(qt0) == DEPTH:
                        txw_full = True
                        self.bump('tx full write', 1)
                        if 'write on a shifter pop, tx full' in self.cov:
                            self.bump('write on a shifter pop, tx full', pop)
                        if tx1 != exp_tx:
                            self.fail('REQ-ERR-001', 'a TXDATA write to a full TX FIFO changed the FIFO')
                            exp_tx = tx1                     # reported; the final check compares the rest
                        sets |= TX_OVF
                    else:
                        tx_write_data = pwdata & 0xFF
                        exp_tx = exp_tx + [tx_write_data]
                        if tx1 != exp_tx:
                            self.fail('REQ-IF-007', 'a TXDATA write with room did not push exactly PWDATA[7:0]')
                            exp_tx = tx1
                elif not pwrite and paddr == RXDATA:
                    if not q0:
                        if 'empty read with push' in self.cov:
                            self.bump('empty read with push', push is not None)
                            self.bump('empty read after a nonzero pop', self.last != 0)
                        if prdata != 0:
                            self.fail('REQ-IF-003', f'empty RXDATA read returned 0x{prdata:X}')
                        if rx1 not in exp_rx:
                            self.fail('REQ-ERR-003', 'an empty RXDATA read left the RX FIFO other than the receiver leaves it')
                            exp_rx = [rx1]
                    else:
                        if prdata & 0xFF != q0[0] & 0xFF:
                            self.fail('REQ-IF-005', f'RXDATA read returned 0x{prdata:X}, head 0x{q0[0]:X}')
                        elif prdata >> 8 != q0[0] >> 8:
                            self.fail('REQ-FUNC-003', f'RXDATA read returned error bits 0x{prdata >> 8:X}, head 0x{q0[0]:X}')
                        if q0[0] >> 8 and 'read of a byte with error bits' in self.cov:
                            self.bump('read of a byte with error bits', 1)
                        if q0[0] >> 8 == 3:
                            self.bump('read of a byte with both error bits', 1)
                        exp_rx = [list(self.q)]   # read result plus only an independently accepted receiver push
                        if accepted and push is not None and len(q0) == DEPTH:
                            if 'pop and push, rx full' in self.cov:
                                self.bump('pop and push, rx full', 1)
                            if rx1 != rx0[1:] + [push]:          # the pushed byte as the strobe gave it (D-037)
                                self.fail('REQ-FUNC-002', 'a receiver push in the cycle a read popped a full RX FIFO was not kept as the newest entry')
                                exp_rx = [rx1]
                        if rx1 not in exp_rx:
                            self.fail('REQ-IF-006', 'a RXDATA read with data did not pop exactly one entry')
                            exp_rx = [rx1]
                elif pwrite and paddr == INT_STATUS:
                    w1c = True
                    if r0[INT_STATUS] & TX_OVF and 'w1c clear of a set TX_OVF' in self.cov:
                        self.bump('w1c clear of a set TX_OVF' if pwdata & TX_OVF else 'w1c write of 0, TX_OVF set', 1)
                elif pwrite:
                    if paddr == CTRL:
                        ctrl_new = exp_r[CTRL] = pwdata & CTRL_MASK
                        if pwdata & LOOPBACK and 'CTRL write with LOOPBACK 1 stored' in self.cov:
                            self.bump('CTRL write with LOOPBACK 1 stored', 1)
                    elif paddr == BAUDDIV:
                        exp_r[BAUDDIV], exp_pend = pwdata & BAUD_MASK, True
                    else:
                        exp_r[INT_EN] = pwdata & INTEN_MASK
                elif paddr == INT_STATUS:
                    if r0[INT_STATUS] and 'INT_STATUS read with a bit set' in self.cov:
                        self.bump('INT_STATUS read with a bit set', 1)
                    exp_rd = r0[INT_STATUS] & STICKY | sum(1 << i for i in range(3) if srcs[i])   # live [2:0] (D-071)
                    if exp_rd & 7:
                        self.bump('INT_STATUS read with a live bit set', 1)
                    if prdata != exp_rd:                    # a live bit is the source's row, a sticky bit the W1C row
                        self.fail('REQ-FUNC-019' if (prdata ^ exp_rd) & 7 else 'REQ-FUNC-001',
                                  f'INT_STATUS read 0x{prdata:X}, expected 0x{exp_rd:X}')
                elif paddr == VERSION:
                    self.bump('VERSION read', 1)
                    if self.v_written:
                        self.bump('VERSION read after a write to VERSION', 1)
                    if prdata != version_value(DEPTH):
                        self.fail('REQ-FUNC-023', f'VERSION read 0x{prdata:08X}, DEPTH {DEPTH} gives 0x{version_value(DEPTH):08X}')
                elif paddr == BAUDDIV:
                    if before['pend'] and r0[BAUDDIV] != a0:
                        self.bump('BAUDDIV read while pending', line)
                    if prdata != r0[BAUDDIV]:
                        self.fail('REQ-FUNC-005', f'BAUDDIV read 0x{prdata:X}, last written 0x{r0[BAUDDIV]:X}')
                elif paddr == STATUS:
                    flags = (S_TXE if not qt0 else 0) | (S_TXF if len(qt0) == DEPTH else 0) \
                        | (S_RXE if self.rx_pclk_level == 0 else 0) \
                        | (S_RXF if self.rx_full_pclk else 0)
                    if prdata & 0xF != flags:
                        self.fail('REQ-FUNC-017', f'STATUS flags 0x{prdata & 0xF:X}, levels give 0x{flags:X}')
                    if bool(prdata & TX_IDLE) != (not qt0 and txm0 is None):
                        self.fail('REQ-FUNC-018', f'STATUS.TX_IDLE {bool(prdata & TX_IDLE)}, TX level {len(qt0)}, '
                                  f'frame in flight {txm0 is not None}')
                    for cond, name in ((len(qt0) == DEPTH, 'STATUS read with the TX FIFO full'),
                                       (len(qt0) == DEPTH - 1, 'STATUS read with the TX FIFO at DEPTH-1'),
                                       (not qt0, 'STATUS read with the TX FIFO empty'),
                                       (not q0, 'STATUS read with the RX FIFO empty'),
                                       (bool(qt0) and txm0 is None, 'STATUS read with bytes waiting and the transmitter in IDLE'),
                                       (not qt0 and txm0 is None, 'STATUS read with TX_IDLE 1'),
                                       (len(q0) == DEPTH, 'STATUS read with the RX FIFO full'),
                                       (not qt0 and txm0 is not None, 'STATUS read with TX_IDLE 0 and the TX FIFO empty')):
                        if cond:
                            self.bump(name, 1)
                    if before['pend']:
                        self.bump('STATUS read with BAUD_PEND set', line)
                    if bool(prdata & BAUD_PEND) != before['pend']:
                        self.fail('REQ-FUNC-006', f'STATUS.BAUD_PEND {bool(prdata & BAUD_PEND)}, a value held {before["pend"]}')
                elif paddr == CTRL:
                    if prdata & LOOPBACK and not self.v10:
                        self.fail('REQ-ERR-016', 'CTRL.LOOPBACK reads 1 before v1.0')
                    elif prdata != ctrl0:
                        self.fail('REQ-IF-011', f'CTRL read 0x{prdata:X}, holds 0x{ctrl0:X}')
                    if self.v10 and bool(ctrl0 & LOOPBACK) != self.lb_ck:
                        self.bump('CTRL read while a LOOPBACK change is held', 1)
                elif paddr == INT_EN and prdata != r0[INT_EN]:
                    self.fail('REQ-IF-011', f'INT_EN read 0x{prdata:X}, holds 0x{r0[INT_EN]:X}')
        if ctrl_new is not None:                            # a frame in flight keeps its format (D-065)
            for m, enb, name in ((self.txm, TX_EN, 'tx'), (self.rxm, RX_EN, 'rx')):
                if m is not None:
                    if ctrl_new & FMT != m['fmt']:
                        m['changed'] = True
                        key = f'format change during a{"n" if name == "rx" else ""} {name} frame'
                        self.bump(key, 1)
                    if not ctrl_new & enb:
                        m['off'] = True
                        key = f'{name}_en cleared during a frame'
                        self.bump(key, 1)
            for fr in self.line:
                if not ctrl_new & RX_EN:
                    fr['elig'] = False
        # the transmitter (line mode): pop, uart_tx bit by bit, IDLE at the end of the frame
        tx_end = False
        if line:
            m = self.txm
            exp_out = 1 if m is None or lb else m['bits'][m['i']]
            if out['uart_tx'] != exp_out:
                held = self.v10 and bool(ctrl0 & LOOPBACK) != lb   # a LOOPBACK change still held (D-083)
                self.fail('REQ-FUNC-022' if held else 'REQ-FUNC-014' if lb else self.tx_row(m), f'uart_tx {out["uart_tx"]}, expected {exp_out}')
            exp_pop = before['tx_idle'] and bool(ctrl_u0 & TX_EN) and bool(self.tx_uart_q) and tick   # D-082
            if pop != exp_pop:
                self.fail('REQ-FUNC-008' if pop and not ctrl_u0 & TX_EN else 'REQ-FUNC-015',
                          f'shifter pop {pop}, expected {exp_pop}')
            if m is not None and tick:
                m['k'] += 1
                if m['k'] == 16:
                    m['i'], m['k'] = m['i'] + 1, 0
                if m['i'] == len(m['bits']):
                    self.txm, tx_end = None, True
            if pop and qt0:
                b = self.tx_uart_q[0]
                bits = [0] + [int(c) for c in f'{b:08b}'[::-1]]
                if ctrl_u0 & PAR_EN:
                    bits.append((bin(b).count('1') + (1 if ctrl_u0 & PAR_ODD else 0)) % 2)
                bits += [1] * (2 if ctrl_u0 & STOP2 else 1)
                self.txm = dict(bits=bits, i=0, k=0, fmt=ctrl_u0 & FMT, changed=False, off=False)
                self.bump('tx frame with parity' if ctrl_u0 & PAR_EN else 'tx frame with 2 stop bits'
                         if ctrl_u0 & STOP2 else 'tx frame 8N1', 1)
                if load:
                    self.bump('frame starts in a load cycle', 1)
                if lb:
                    self.line.append(dict(byte=b, stop1=1, par=bits[9] if ctrl_u0 & PAR_EN else None, one_stop=False,
                                          det=False, tk=0, elig=False))
            if after['tx_idle'] != (self.txm is None):
                self.fail(self.tx_row(m), f'transmitter IDLE {after["tx_idle"]}, expected {self.txm is None}')
            if tx_end and not self.tx_uart_q:
                self.bump('TX_DONE set', 1)
        # the receiver (line mode): start detection, the pushed byte and its error bits, IDLE after the push
        if line:
            if lb and self.rx_pin == 1 and out['uart_rx'] == 0:
                self.bump('uart_rx edge ignored in loopback', 1)
            self.rx_pin = out['uart_rx']
            r = self.rxm
            if r is not None and r['fr'].get('glitch') and tick:
                r['n'] = r.get('n', 0) + 1
                # n counts the ticks after the detecting tick: the start bit is decided at n = 9 (D-078)
                if r['n'] == 9 and out['rx_s'] == 0 and ctrl_u0 & RX_EN and not out['rx_start']:
                    self.fail('REQ-FUNC-021', 'no re-arm at a false start whose tick-9 sample is 0 (D-106)')
                elif r['n'] == 9 and out['rx_start']:           # D-106: the false start re-arms; that tick is the frame's
                    self.bump('false start rejected', 1)       #   detecting tick
                    self.bump('re-arm at a false start', 1)
                    self.rxm = r = None
                elif r['n'] >= 10 and not after['rx_idle']:    # IDLE from the tick after the start bit's decision
                    self.fail('REQ-FUNC-020', f'receiver not in IDLE after the start bit\'s sample ({r["n"]} ticks)')
            if r is not None and r['fr'].get('glitch') and push is None and after['rx_idle'] and not out['rx_start']:
                self.bump('false start rejected', 1)
                self.rxm = r = None
            if push is not None and r is not None and r['fr'].get('glitch'):
                self.fail('REQ-FUNC-020', f'receiver push 0x{push:X} from a false start')
                self.rxm = r = None
            elif push is not None:
                if r is None:
                    self.fail('REQ-FUNC-014' if lb else 'REQ-FUNC-016', f'receiver push 0x{push:X} with no frame taken')
                else:
                    fr, f = r['fr'], r['fmt']
                    # Decode parity and stop samples from the actual wire
                    # layout. The driver encodes with source CTRL; the DUT
                    # samples with the applied CTRL captured at frame start.
                    has_wire_par = fr['par'] is not None
                    wire_par = fr['par'] if has_wire_par else fr['stop1']
                    if f & PAR_EN:
                        if has_wire_par:
                            wire_stop = fr['stop1']
                        elif fr.get('stop2') and not fr.get('one_stop'):
                            wire_stop = 1
                        else:
                            wire_stop = 0 if fr.get('gap', 0) == 0 and fr.get('next_start_low', False) else 1
                    else:
                        wire_stop = fr['par'] if has_wire_par else fr['stop1']
                    exp_fe = wire_stop == 0
                    exp_pe = bool(f & PAR_EN) and (bin(fr['byte']).count('1') + wire_par) % 2 != (1 if f & PAR_ODD else 0)
                    held = self.v10 and bool(ctrl0 & LOOPBACK) != lb   # a LOOPBACK change still held (D-083)
                    row = 'REQ-FUNC-022' if held else 'REQ-FUNC-014' if r['lb'] or lb else 'REQ-FUNC-012' if r['changed'] else None
                    if push & 0xFF != fr['byte']:
                        self.fail(row or 'REQ-FUNC-016', f'received 0x{push & 0xFF:X}, sent 0x{fr["byte"]:X}')
                    elif bool(push & FE_BIT) != exp_fe:
                        self.fail(row or 'REQ-ERR-011', f'framing error bit {bool(push & FE_BIT)}, expected {exp_fe}')
                    elif bool(push & PE_BIT) != exp_pe:
                        self.fail(row or 'REQ-ERR-012', f'parity error bit {bool(push & PE_BIT)}, expected {exp_pe}')
                    for cond, key in ((exp_fe, 'rx frame with a framing error'), (exp_pe, 'rx frame with a parity error'),
                                      (fr['one_stop'] and not exp_fe, 'second stop bit 0 not checked'),
                                      (r['lb'], 'loopback frame received')):
                        if cond:
                            self.bump(key, 1)
                self.rxm = r = None
                if not after['rx_idle'] and out['rx_start'] and push & FE_BIT:
                    self.fail('REQ-FUNC-021', 'the receiver re-armed after a first stop bit whose majority is 0')
                elif not after['rx_idle'] and not out['rx_start']:          # D-078: only the re-arm leaves IDLE out
                    self.fail('REQ-FUNC-016', 'the receiver is not IDLE after its push')
            elif r is not None and after['rx_idle']:
                self.fail('REQ-FUNC-011' if r['off'] else 'REQ-FUNC-016', 'the receiver left its frame without a push')
                self.rxm = r = None
            if out['rx_start']:                          # a frame starts: from IDLE, or by the re-arm in STOP or START (D-078, D-106)
                if not ctrl_u0 & RX_EN:
                    self.fail('REQ-FUNC-010', 'the receiver started a frame with RX_EN 0')
                fr = self.line[-1] if self.line else None
                if fr is None or fr['det']:
                    self.fail('REQ-FUNC-014' if lb else 'REQ-FUNC-016', 'the receiver started a frame with none on its input')
                else:
                    fr['det'], self.line = True, []
                    self.rxm = r = dict(fr=fr, fmt=ctrl_u0 & FMT, changed=False, off=False, lb=lb)
            for fr in self.line:
                if tick:
                    fr['tk'] += 1
                if fr['elig'] and not fr['det'] and fr['tk'] > 12:
                    self.fail('REQ-FUNC-016', f'start bit of 0x{fr["byte"]:X} not detected with RX_EN 1')
                    fr['elig'] = False
        # the RX FIFO on an overrun, and the INT_STATUS sets of a receiver push
        rx_source_event = 0
        if push is not None:
            if push & FE_BIT and 'push with a framing error' in self.cov:
                self.bump('push with a framing error', 1)
            if push & PE_BIT and 'push with a parity error' in self.cov:
                self.bump('push with a parity error', 1)
            if accepted:
                rx_source_event = (FE if push & FE_BIT else 0) | (PE if push & PE_BIT else 0)
            else:
                rx_source_event = RX_OVR
                key = 'rx overrun drop' if not line else 'rx overrun in line mode'
                self.bump(key, 1)
                if push >> 8 and 'overrun of a byte with an error' in self.cov:
                    self.bump('overrun of a byte with an error', 1)
                if self.q and self.ticks and 'timeout restart by a dropped byte' in self.cov:
                    self.bump('timeout restart by a dropped byte', 1)
                if not rx_read and rx1 not in exp_rx:
                    self.fail('REQ-ERR-008', 'an RX overrun changed the RX FIFO')
                    exp_rx = [rx1]
        rx_cdc_sets, self.rx_event_pipe = rx_event_cdc_step(self.rx_event_pipe, rx_source_event)
        tx_done_source = TX_DONE if tx_end and not self.tx_uart_q else 0
        tx_cdc_sets, self.tx_event_pipe = rx_event_cdc_step(self.tx_event_pipe, tx_done_source)
        sets |= rx_cdc_sets | tx_cdc_sets
        exp_is = (r0[INT_STATUS] & ~(pwdata & STICKY if w1c else 0)) | sets
        if w1c and sets & r0[INT_STATUS] & pwdata & ~TX_OVF & STICKY and 'receiver set meets its W1C clear' in self.cov:
            self.bump('receiver set meets its W1C clear', 1)
        if r1[INT_STATUS] != exp_is:
            d = r1[INT_STATUS] ^ exp_is
            dropped = push is not None and not accepted
            row = 'REQ-FUNC-019' if d & 7 else 'REQ-FUNC-001' if w1c else \
                'REQ-ERR-002' if d & TX_OVF and txw_full else \
                'REQ-ERR-009' if d & RX_OVR and dropped else \
                'REQ-ERR-010' if d & (FE | PE) and dropped else \
                'REQ-ERR-013' if d & (FE | PE) and accepted else \
                'REQ-FUNC-013' if d & TX_DONE and (tx_end or r1[INT_STATUS] & TX_DONE) else own
            self.fail(row, f'INT_STATUS 0x{r1[INT_STATUS]:X}, expected 0x{exp_is:X}')
            exp_is = r1[INT_STATUS]
        exp_r[INT_STATUS] = exp_is
        if after['active'] != exp_active or after['pend'] != exp_pend:
            self.fail('REQ-FUNC-004' if before['pend'] else own,
                      f'BAUDDIV in use {after["active"]}, pending {after["pend"]}; expected {exp_active}, {exp_pend}')
        # the RX timeout count (D-047, D-061, D-063): any completed character or RXDATA read restarts it
        if push is not None or rx_read:
            if rx_read and push is None and self.q and self.ticks and 'timeout restart by a read' in self.cov:
                self.bump('timeout restart by a read', 1)
            self.ticks = 0
            self.restart = 'read' if push is None else 'push' if accepted else 'drop'
        elif tick:
            self.ticks = min(self.ticks + 1, 1023)
        self.tmo_pclk, self.tmo_meta = self.tmo_meta, tmo_source
        self.rx_uart_level += int(accepted)
        self.rx_uart_level -= int(self.rx_read_s2)
        # Match the independent slave model's token admission point: after
        # this edge's read and any simultaneous accepted push have updated
        # the modeled PCLK-visible queue.
        # The read-pointer crossing is generated by every successful read,
        # including a read that empties the PCLK-visible queue.
        self.rx_read_s2, self.rx_read_s1, self.rx_read_s0 = self.rx_read_s1, self.rx_read_s0, bool(rx_read and q0)
        self.rx_pclk_level = len(self.q)
        self.rx_push_sync, self.rx_push_meta = self.rx_push_meta, int(push is not None and accepted)
        self.rx_push_data_sync, self.rx_push_data_meta = self.rx_push_data_meta, (push if accepted else None)
        self.rx_full_pclk, self.rx_full_meta = self.rx_full_meta, rx_full_u
        tx_pop_model, _ = tx_fifo_edge(self.qt, self.tx_uart_q, self.tx_write_pipe,
                                       self.tx_pop_pipe, tx_write_data, pop)
        assert tx_pop_model == pop
        assert self.qt == exp_tx
        assert len(self.tx_uart_q) <= len(self.qt) <= DEPTH
        assert 0 <= self.rx_uart_level <= DEPTH
        assert self.rx_pclk_level == len(self.q) <= DEPTH
        assert bool(self.rx_push_sync) == (self.rx_push_data_sync is not None)
        assert bool(self.rx_push_meta) == (self.rx_push_data_meta is not None)
        # every cycle: nothing changes but what the shifter, the receiver and the row named above change
        if r1 != exp_r and all(not (r1[k] ^ exp_r[k]) & FIELD_MASK.get(k, 0xFFFFFFFF) for k in r1):
            own = 'REQ-IF-013'                                # only bits no field names differ (D-071)
        if tx1 != exp_tx or rx1 not in exp_rx or r1 != exp_r:     # fields a row check reported already take
            self.fail(own, f'state changed beyond its row at 0x{paddr:X}; RX {rx1} expected {exp_rx}, '
                      f'push {push}, accepted {accepted}, UART occupancy {self.rx_uart_level}, '
                      f'read tokens {int(self.rx_read_s0)}/{int(self.rx_read_s1)}/{int(self.rx_read_s2)}')
        self.qt = exp_tx                 # after a reported failure it follows the observed FIFO
        self.after = after


class Driver:
    """The uart_rx line driver: sends queued frames, 16 ticks of the block's baud tick per bit (a shared tick), and
    hands each frame to the checker at its start. Frame layout from CTRL as it stands at the start (stimulus only)."""
    def __init__(self, env):
        self.env, self.bits, self.i, self.k, self.todo, self.blen, self.spike = env, [], 0, 0, [], 16, None

    def level(self):
        v = self.bits[self.i] if self.i < len(self.bits) else 1
        return v ^ 1 if (self.i, self.k) == self.spike else v       # a one-tick spike (D-078's vote outvotes it)

    def quiet(self):
        return self.i >= len(self.bits) and not self.todo

    def in_start(self):
        return bool(self.bits) and self.i == 0

    def glitch(self, ticks, high=None):
        """A low pulse of `ticks` baud ticks on uart_rx, then the line high (a false start, D-073); with `high`, the
        line high for that many ticks only, so the next frame's start edge falls at tick ticks + high after the pulse's
        detecting tick (9: only the re-arm in START receives it, D-106)."""
        self.todo.append(('glitch', ticks, high))

    def brk(self, bits):
        """A break: uart_rx low for `bits` bit times, then high (UB-02: one byte 0x00 with its framing error)."""
        self.todo.append(('break', bits))

    def send(self, byte, stop1=1, par_err=False, one_stop=False, gap=1, notify=True, spike=None):
        self.todo.append((byte, stop1, par_err, one_stop, max(gap, 1 if not stop1 else 0), notify, spike))

    def advance(self, tick):
        if not tick:
            return
        if self.i < len(self.bits):
            self.k += 1
            if self.k == self.blen:
                self.i, self.k = self.i + 1, 0
        if self.i >= len(self.bits) and self.todo and not self.env.hold:
            if self.todo[0][0] == 'break':
                n = self.todo.pop(0)[1]
                self.bits, self.i, self.k, self.blen, self.spike = [0] * n + [1, 1], 0, 0, 16, None
                par = 0 if self.env.s.regs[CTRL] & PAR_EN else None
                self.env.c.line_start(dict(byte=0, stop1=0, par=par, one_stop=False, brk=True))
                return
            if self.todo[0][0] == 'glitch':
                _, n, high = self.todo.pop(0)
                if high is None:
                    self.bits, self.i, self.k, self.blen = [0] + [1] * (32 // n + 2), 0, 0, n
                else:
                    self.bits, self.i, self.k, self.blen = [0] * n + [1] * high, 0, 0, 1
                self.env.c.line_start(dict(byte=None, stop1=1, par=None, one_stop=False, glitch=True))
                return
            self.blen = 16
            byte, stop1, par_err, one_stop, gap, notify, spike = self.todo.pop(0)
            self.spike = None if spike is None else (spike, 8)   # bit index, tick 8 of that bit
            ctrl = self.env.s.regs[CTRL]
            data = [(byte >> j) & 1 for j in range(8)]
            bits, par = [0] + data, None
            if ctrl & PAR_EN:
                par = ((sum(data) + (1 if ctrl & PAR_ODD else 0)) % 2) ^ par_err
                bits.append(par)
            bits.append(stop1)
            if ctrl & STOP2 and not one_stop:
                bits.append(1)
            self.bits, self.i, self.k = bits + [1] * gap, 0, 0
            if notify:
                self.env.c.line_start(dict(byte=byte, stop1=stop1, par=par,
                                           one_stop=one_stop and bool(ctrl & STOP2), stop2=bool(ctrl & STOP2),
                                           gap=gap, next_start_low=gap == 0 and bool(self.todo)))


class Env:
    def __init__(self, plant, run, mode, v10, stop):
        self.s, self.c = Slave(plant, mode, v10), Checker(run, mode, v10)
        self.c.stop, self.hold, self.d = stop, False, None
        self.rec = None                                  # the vector export's lines (D-094), when set
        self.d = Driver(self)
        self.c.after = observe(self.s)

    def step(self, pins, sp=False, rp=None):
        before = observe(self.s)
        rx = self.d.level()
        out = self.s.cycle(*pins, sp, rp, rx)
        if self.rec is not None:
            ps, pe, pw, pa, pd = pins
            self.rec.append(f'{int(ps)} {int(pe)} {int(pw)} {pa:x} {pd:x} {rx} {int(bool(sp))} {int(rp is not None)} '
                            f'{rp or 0:x} {int(out["pready"])} {int(out["pslverr"])} {out["prdata"]:x} {int(out["irq"])} '
                            f'{out["uart_tx"]}\n')
        self.c.check(pins, out, before, observe(self.s), sp, rp)
        self.d.advance(out['tick'])
        return out

    def transfer(self, pwrite, paddr, pwdata=0, sp=(False, False), rp=(None, None)):
        """One APB transfer: Setup, then Access cycles until PREADY (at most 4)."""
        self.hold = paddr == CTRL
        for i, pen in enumerate([False, True, True, True, True]):
            k = min(i, 1)
            out = self.step((True, pen, pwrite, paddr, pwdata), sp[k], rp[k])
            if pen and out['pready']:
                break
        self.hold = False
        return out

    def idle(self, sp=False, rp=None):
        return self.step((False, False, False, 0, 0), sp, rp)

    def wait(self, n):
        for _ in range(n):
            self.idle()

    def wait_ctrl_applied(self, limit=64):
        """Wait for the modeled four-phase CTRL CDC to apply the programmed source value."""
        while limit and self.s.ctrl_u != self.s.regs[CTRL]:
            self.idle()
            limit -= 1
        if self.s.ctrl_u != self.s.regs[CTRL] or self.c.ctrl_u != self.s.ctrl_u:
            raise Stop(f'CTRL CDC did not apply 0x{self.s.regs[CTRL]:X} within 64 cycles')

    def wait_ticks(self, n):
        while n:
            n -= self.idle()['tick']

    def wait_idle(self, limit=40000):
        s = self.s
        while limit and not (self.d.quiet() and s.rxf is None and s.txf is None
                             and (not s.tx or not s.regs[CTRL] & TX_EN)):
            self.idle()
            limit -= 1
        self.wait(40)


VEC_FORMAT = ('fields 1-9 the stimulus (psel penable pwrite paddr pwdata uart_rx sp rpv rp), fields 10-14 the expected '
              'pins (pready pslverr prdata irq uart_tx), hex, space-separated; sp the '
              'shifter pop and rpv/rp the receiver push and its 10-bit entry of strobe mode (run A, 0 in run B); the '
              'expected pins are those of the cycle, from the state as it starts')


def export(outdir):
    """D-094: write the stimulus and the expected pins of runs A and B, cycle by cycle; returns the files written."""
    global DEPTH
    from pathlib import Path
    out, written = Path(outdir), []
    out.mkdir(parents=True, exist_ok=True)
    for depth in (4, 16):
        DEPTH = depth
        for name, mode, v10, fn in RUNS[:2]:
            e = Env(None, name, mode, v10, stop=False)
            e.rec = []
            fn(e, 1)
            if e.c.fails:
                raise SystemExit(f'export: run {name} at DEPTH {depth} fails its checker: {e.c.fails[0]}')
            f = out / f'run_{name.lower()}_d{depth}.vec'
            tmp = f.with_name(f'{f.name}.{os.getpid()}.tmp')   # written whole, then renamed: parallel runs read it
            tmp.write_text(f'# {VEC_FORMAT}\n# run {name} ({mode} mode), DEPTH {depth}, seed 1, {len(e.rec)} cycles\n'
                           + ''.join(e.rec))
            os.replace(tmp, f)
            written.append(f)
    return written


def ctrl_word(rnd, fmt=None, en=None):
    return ((rnd.randrange(8) << 2 if fmt is None else fmt) | (rnd.randrange(4) if en is None else en)
            | rnd.randint(1, DEPTH) << THR_SHIFT)


def run_a(e, seed):
    """Strobe mode: the shifter's pops and the receiver's pushes come from the stimulus."""
    t = e.transfer
    for b in range(DEPTH + 2):                           # fill, then two writes to a full TX FIFO
        t(True, TXDATA, 0x30 + b)
    t(True, TXDATA, 0x77, sp=(False, True))              # write in the cycle of a shifter pop, FIFO full (D-029)
    t(True, TXDATA, 0x78)                                # refill
    t(True, INT_STATUS, 0)                               # W1C: a write of 0 leaves TX_OVF set
    t(True, INT_STATUS, TX_OVF)                          # W1C: a write of 1 clears it
    for off in (0x01, 0x02, 0x03, RXDATA, STATUS, VERSION, 0x20, 0xFFC):   # errored writes with the TX FIFO full
        t(True, off, 0xA5)
    t(True, BAUDDIV, 0)                                  # D-044
    t(True, CTRL, 0x3)                                   # RX_THR 0 (D-048)
    t(True, CTRL, 0x3 | (DEPTH + 1) << THR_SHIFT)        # RX_THR above DEPTH
    t(True, CTRL, 1 << THR_SHIFT)                        # legal CTRL write; v1.0 LOOPBACK is covered in run C
    t(False, CTRL)
    t(False, TXDATA)                                     # write-only read (D-030)
    for _ in range(DEPTH + 1):
        e.idle(sp=True)
    t(False, RXDATA)                                     # empty read
    t(False, RXDATA, rp=(None, 0x41))                    # empty read in the cycle of a receiver push
    e.idle()                                             # allow the pushed write pointer to cross into PCLK
    t(False, RXDATA)                                     # read after the RX FIFO entry is PCLK-visible
    for v in (0x11, 0x22):
        e.idle(rp=v)
    t(False, RXDATA)
    t(False, RXDATA)                                     # pops 0x22
    t(False, RXDATA)                                     # empty read after a nonzero pop (the stale_read corner)
    t(False, STATUS)
    t(True, CTRL, 0x3 | 1 << THR_SHIFT)
    t(True, BAUDDIV, 1)
    t(False, BAUDDIV)
    # error bits, overrun, W1C against a receiver set (D-039, D-041, D-042, D-049, D-063)
    e.idle(rp=0x51 | FE_BIT)
    e.idle(rp=0x52 | PE_BIT)
    e.idle()                                             # allow the FE/PE event CDC pulses to reach PCLK
    e.idle()                                             # let the sticky register sample the final event pulse
    t(False, INT_STATUS)
    t(False, RXDATA)
    t(False, RXDATA)
    t(True, INT_STATUS, FE, rp=(None, 0x53 | FE_BIT))    # the receiver sets FE in the cycle of its clear
    e.idle()                                             # allow the FE event and RX write pointer to reach PCLK
    e.idle()                                             # let their synchronized PCLK state settle
    t(False, INT_STATUS)
    t(True, INT_STATUS, STICKY)
    t(False, RXDATA)                                     # drain 0x53, then a byte with both error bits (D-071 [9:8])
    e.idle(rp=0x54 | FE_BIT | PE_BIT)
    e.idle()                                             # allow the RX write pointer to cross into PCLK
    t(False, RXDATA)
    t(True, INT_STATUS, STICKY)
    for v in range(DEPTH):
        e.idle(rp=0x60 + v)
    e.idle(rp=0x6F | FE_BIT | PE_BIT)                    # dropped: RX_OVR only
    e.idle()                                             # allow the RX_OVR event to cross into PCLK
    e.idle()                                             # let the sticky update settle before reading it
    t(False, INT_STATUS)
    for _ in range(DEPTH + 1):
        t(False, RXDATA)
    t(True, INT_STATUS, STICKY)
    # the RX timeout per frame format (D-047, D-061), then its restarts (D-063)
    t(True, INT_EN, EN_TMO)
    for fmt in (0, STOP2, PAR_EN | STOP2):
        t(True, CTRL, fmt | DEPTH << THR_SHIFT)
        e.idle(rp=0x70)
        e.wait(800)
        t(False, RXDATA)
    for v in range(DEPTH):
        e.idle(rp=0x80 + v)
    e.wait(500)
    e.idle(rp=0x8F)                                      # dropped, restarts the count
    e.wait(500)
    t(False, RXDATA)                                     # a read restarts it too
    e.wait(700)
    for _ in range(DEPTH):
        t(False, RXDATA)
    t(True, INT_STATUS, STICKY)
    # irq from each source alone (D-046)
    t(True, CTRL, 1 << THR_SHIFT)
    for k, src in enumerate((EN_TXE, EN_THR)):
        t(True, INT_EN, src)
        if k:
            e.idle(rp=0x90)
            e.idle()                                         # let the RX write pointer cross before reading the byte
            t(False, RXDATA)
    t(True, INT_EN, 0)
    t(True, TXDATA, 0x91)
    for bit, act in ((TX_OVF, None), (RX_OVR, None), (FE, 0x92 | FE_BIT), (PE, 0x93 | PE_BIT)):
        if bit == TX_OVF:
            for b in range(DEPTH):
                t(True, TXDATA, b)
        elif bit == RX_OVR:
            for b in range(DEPTH + 1):
                e.idle(rp=b)
            e.idle()                                         # allow RX_OVR and the RX write pointer to cross
            e.idle()                                         # let the PCLK-visible state settle before the drain
            for _ in range(DEPTH):
                t(False, RXDATA)
        else:
            e.idle(rp=act)
            e.idle()                                         # allow the FE/PE event and RX pointer to cross
            e.idle()                                         # let PCLK-visible event state settle
            t(False, RXDATA)
        e.idle()
        t(True, INT_EN, bit << EN_SHIFT)                     # enable after this source reaches PCLK
        t(True, INT_STATUS, STICKY)
    t(True, INT_EN, 0)
    for off in range(WINDOW):                            # window sweep: every byte offset with no register
        if off not in REGS:
            t(False, off)
            t(True, off, 0xA5)
    # random cases, in blocks that alternate a slow and a busy shifter so both FIFOs reach full and empty
    rnd = random.Random(seed)
    offs = [TXDATA, TXDATA, RXDATA, STATUS, CTRL, BAUDDIV, INT_EN, INT_STATUS, VERSION, 0x20, 0x02, 0x104, 0xFFC]

    def entry():
        return rnd.randrange(256) | (FE_BIT if rnd.random() < 0.1 else 0) | (PE_BIT if rnd.random() < 0.1 else 0)
    for block in range(8):
        p_pop = 0.4 if block % 2 else 0.02
        for _ in range(600):
            if rnd.random() < 0.3:
                e.idle(rnd.random() < p_pop, entry() if rnd.random() < 0.3 else None)
                continue
            sp = (rnd.random() < p_pop, rnd.random() < p_pop)
            pw, off = rnd.random() < 0.5, rnd.choice(offs)
            rp = tuple(entry() if rnd.random() < 0.2 else None for _ in range(2))
            v = rnd.randrange(256)
            if pw and off == CTRL and rnd.random() < 0.8:
                v = ctrl_word(rnd)
            if pw and off == BAUDDIV:
                v = rnd.randint(0, 3)
            e.transfer(pw, off, v, sp, rp)


def run_b(e, seed):
    """Line mode, v0.1: the transmitter, the receiver and the baud generator run."""
    t, d = e.transfer, e.d
    t(True, BAUDDIV, 1)
    e.wait(3)
    for fmt in (0, PAR_EN, PAR_EN | PAR_ODD, STOP2, PAR_EN | STOP2, PAR_EN | PAR_ODD | STOP2):
        t(True, CTRL, TX_EN | RX_EN | fmt | 1 << THR_SHIFT)
        t(True, TXDATA, 0xA5 ^ fmt)
        d.send(0x3C ^ fmt)
        e.wait_ticks(20)
        t(False, STATUS)                                 # mid-frame: TX FIFO empty, TX_IDLE 0 (D-071)
        e.wait_idle()
        t(False, RXDATA)
    t(True, CTRL, TX_EN | RX_EN | PAR_EN | 1 << THR_SHIFT)
    d.send(0x55, stop1=0, gap=2)                         # framing error
    d.send(0x66, par_err=True)                           # parity error
    e.wait_idle()
    t(False, RXDATA)
    t(False, RXDATA)
    t(False, INT_STATUS)
    t(True, INT_STATUS, STICKY)
    t(True, CTRL, TX_EN | RX_EN | STOP2 | 1 << THR_SHIFT)   # D-062: one stop bit sent where two are set,
    e.wait_ctrl_applied()                                   # isolate the STOP2 check from the preceding format's CDC phase
    d.send(0x12, one_stop=True, gap=0)                   # the next frame starts at once
    d.send(0x34)
    e.wait_idle()
    t(False, RXDATA)
    t(False, RXDATA)
    for n in (1, 4, 7):                                  # D-073: low pulses under half a bit are false starts, no push
        d.glitch(n)
    d.send(0x35)                                         # a real frame right after the last pulse
    d.glitch(3, high=6)                                  # D-106: the next start edge at the pulse's tick 9
    d.send(0x5C)                                         # received only by the re-arm in START
    d.send(0x00, spike=3)                                # a one-tick spike at tick 8 of data bit 2: outvoted (D-078)
    e.wait_idle()
    t(False, RXDATA)
    t(True, CTRL, TX_EN | 1 << THR_SHIFT)                # RX_EN 0: a frame is not received
    d.send(0x77)
    e.wait_idle()
    t(True, CTRL, TX_EN | RX_EN | 1 << THR_SHIFT)
    d.send(0x78)
    e.wait_ticks(40)
    t(True, CTRL, TX_EN | 1 << THR_SHIFT)                # RX_EN cleared during a frame: it finishes (D-064)
    e.wait_idle()
    t(False, RXDATA)
    t(True, CTRL, TX_EN | RX_EN | 1 << THR_SHIFT)
    e.wait_ctrl_applied()                                   # RX_EN must reach the receiver before this frame starts
    d.send(0x9A)
    t(True, TXDATA, 0x9B)
    e.wait_ticks(40)
    t(True, CTRL, TX_EN | RX_EN | PAR_EN | STOP2 | 1 << THR_SHIFT)   # format change in both directions (D-065)
    e.wait_idle()
    t(False, RXDATA)
    t(True, CTRL, TX_EN | RX_EN | 1 << THR_SHIFT)
    t(True, TXDATA, 0xC1)
    t(True, TXDATA, 0xC2)
    e.wait_ticks(40)
    t(True, CTRL, RX_EN | 1 << THR_SHIFT)                # TX_EN cleared during a frame: it finishes, 0xC2 waits
    e.wait(500)
    t(False, STATUS)                                     # 0xC2 waiting, transmitter in IDLE: TX_IDLE 0 (D-071)
    t(True, CTRL, TX_EN | RX_EN | 1 << THR_SHIFT)
    e.wait_idle()
    t(True, INT_STATUS, STICKY)
    t(True, INT_EN, TX_DONE << EN_SHIFT)
    t(True, TXDATA, 0xD1)
    e.wait_idle()
    t(False, INT_STATUS)
    t(True, INT_STATUS, TX_DONE)
    t(True, INT_EN, 0)
    t(True, TXDATA, 0xE1)                                # BAUDDIV written during a frame (D-045, D-060)
    t(True, TXDATA, 0xE2)
    e.wait_ticks(40)
    t(True, BAUDDIV, 2)
    t(False, STATUS)
    t(False, BAUDDIV)
    e.wait_idle()
    t(False, STATUS)
    t(True, BAUDDIV, 1)
    e.wait_idle()
    for i in range(DEPTH):                               # overrun: the last byte has a framing error (D-063)
        d.send(0x20 + i)
    d.send(0x2F, stop1=0, gap=2)
    e.wait_idle()
    t(False, INT_STATUS)
    for _ in range(DEPTH + 1):
        t(False, RXDATA)
    t(True, INT_STATUS, STICKY)
    # random: frames both ways, CTRL, BAUDDIV and INT_EN changes, reads
    rnd = random.Random(seed + 1)
    for _ in range(2500):
        if d.quiet() and rnd.random() < 0.05:
            for _ in range(rnd.randint(1, 3)):
                one = rnd.random() < 0.15
                d.send(rnd.randrange(256), stop1=0 if rnd.random() < 0.1 else 1, par_err=rnd.random() < 0.1,
                       one_stop=one, gap=0 if one else rnd.randint(0, 2))
            d.send(rnd.randrange(256), gap=2)            # ends each burst on a full stop bit and a gap
        r = rnd.random()
        if r < 0.45:
            e.idle()
        elif r < 0.6:
            t(True, TXDATA, rnd.getrandbits(32) if rnd.random() < 0.3 else rnd.randrange(256))   # [31:8] ignored
        elif r < 0.72:
            t(False, RXDATA)
        elif r < 0.78:
            t(False, rnd.choice((STATUS, INT_STATUS, BAUDDIV, CTRL, INT_EN)))
        elif r < 0.84:
            t(True, INT_STATUS, rnd.getrandbits(32))   # every bit: sticky [7:3], live [2:0], unnamed (D-071)
        elif r < 0.89:
            t(True, INT_EN, rnd.getrandbits(32))          # the eight enables and the bits no field names
        elif r < 0.93:
            t(True, BAUDDIV, rnd.choice((0, 1, 1, 2, 3)) | (rnd.getrandbits(16) << 16 if rnd.random() < 0.3 else 0))
        elif not d.in_start():
            v = ctrl_word(rnd, en=rnd.choice((1, 3, 3, 3, 2)))
            if v & RX_EN and not e.s.regs[CTRL] & RX_EN and not (d.i >= len(d.bits)):
                v &= ~RX_EN                              # RX_EN set only between frames on uart_rx
            t(True, CTRL, v | (rnd.getrandbits(32) & ~CTRL_MASK & ~LOOPBACK if rnd.random() < 0.3 else 0))
    while not d.quiet() or d.i < len(d.bits):            # RX_EN set only between frames on uart_rx
        e.idle()
    t(True, CTRL, TX_EN | RX_EN | 1 << THR_SHIFT)
    e.wait_idle()
    t(True, BAUDDIV, 1)                                  # a break (UB-02), with a BAUDDIV load while the line is low
    e.wait_idle()
    d.brk(30)
    e.wait(16 * 14)                                      # the break frame is pushed at its first stop bit; line still low
    t(True, BAUDDIV, 2)                                  # loads at once: the receiver is in IDLE during the break (D-060)
    e.wait(8)
    t(False, STATUS)                                     # BAUD_PEND 0 before the line goes high
    t(False, RXDATA)
    e.wait_idle()


def run_c(e, seed):
    """Line mode with v1.0 loopback (D-052): uart_tx held high, the receiver takes the transmitter's frames."""
    t, d = e.transfer, e.d
    t(True, BAUDDIV, 1)
    e.wait(3)
    for fmt in (0, PAR_EN | STOP2):
        t(True, CTRL, TX_EN | RX_EN | LOOPBACK | fmt | 1 << THR_SHIFT)
        t(False, CTRL)
        d.send(0x5A, notify=False)                       # on uart_rx: ignored in loopback
        d.send(0xA5, notify=False)
        for b in (0x11, 0x22, 0x33):
            t(True, TXDATA, b ^ fmt)
        e.wait_idle()
        for _ in range(3):
            t(False, RXDATA)
    t(True, CTRL, TX_EN | RX_EN | LOOPBACK | 1 << THR_SHIFT)
    t(True, TXDATA, 0x0F)
    e.wait(40)                                           # a loopback frame in flight
    t(True, CTRL, TX_EN | RX_EN | 1 << THR_SHIFT)        # D-083: held until both are in IDLE; the frame stays looped
    t(False, CTRL)                                       # reads the written value while the change is held
    e.wait_idle()
    t(False, RXDATA)
    d.send(0x44)
    e.wait_idle()
    t(False, RXDATA)


RUNS = (('A', 'strobe', False, run_a), ('B', 'line', False, run_b), ('C', 'line', True, run_c))


def run(plant, seed=1):
    """Runs A, B and C in order; a planted bug stops at its first failure. Returns the checkers run."""
    cs = []
    for name, mode, v10, fn in RUNS:
        e = Env(plant, name, mode, v10, stop=plant is not None)
        cs.append(e.c)
        try:
            if name == 'A':
                check_depth(e.c, plant)
                check_addrw(e.c, plant)
            fn(e, seed)
        except Stop:
            break
        if plant and e.c.fails:
            break
    return cs


FAR_PCLK = 100e6                                   # F-13: the board's PCLK
FAR_RATES = tuple(PROMISED)                          # D-068: the rates promised at PCLK 100 MHz (one list)
FAR_SWEEP = (0, PAR_EN)                              # 8N1, 8E1: every 3rd first-edge phase at the fastest rate
FAR_OFFSETS = (-0.03, 0.03)                          # D-068: the far end at either limit of its +-3 %
FAR_FORMATS = (0, PAR_EN, PAR_EN | PAR_ODD, STOP2, PAR_EN | STOP2, PAR_EN | PAR_ODD | STOP2)   # 8N1 ... 8O2
FAR_BYTES = (0x55, 0xA3, 0x0F)                       # one back-to-back burst


def far_end(plant, rates=FAR_RATES, cases=None, row='REQ-TIM-004'):
    """REQ-TIM-004: a far end with its own clock (bit time PCLK / (rate * (1 + x)) cycles, not tied to the block's
    tick) sends a back-to-back burst (each start bit right after the last stop bit) at each promised rate, with
    BAUDDIV = round(PCLK / (16 * rate)), in each format, at x = -3 % and +3 %. The bytes are read back at the pins:
    each must equal what was sent with no error bit, then the RX FIFO must be empty (a read returns 0, D-026).
    Returns the failures and the number of bursts run."""
    fails, runs, rearms = [], 0, {}
    given = cases is not None
    cases = cases or [(r, f, x, None) for r in rates for f in FAR_FORMATS for x in FAR_OFFSETS]
    if not given and rates[-1] == FAR_RATES[-1]:                    # a phase sweep at the fastest rate (fewest cycles per tick)
        d_top = round(FAR_PCLK / (16 * rates[-1]))
        cases += [(rates[-1], f, x, ph) for f in FAR_SWEEP for x in FAR_OFFSETS for ph in range(0, d_top, 3)]
    for case in cases:
        rate, fmt, x, phase = case[:4]
        fe0 = len(case) > 4 and case[4]                 # the first frame's stop bit sent 0 (a framing error)
        d = round(FAR_PCLK / (16 * rate))
        s, cyc = Slave(plant, 'line'), [0]
        bits = []
        for n, b in enumerate(FAR_BYTES):
            data = [(b >> j) & 1 for j in range(8)]
            bits += [0] + data
            if fmt & PAR_EN:
                bits.append((sum(data) + (1 if fmt & PAR_ODD else 0)) % 2)
            bits += [1, 1] if fmt & STOP2 else [0 if fe0 and n == 0 else 1]
        period = FAR_PCLK / (rate * (1 + x))           # far-end bit time, in PCLK cycles
        start = [None]

        def line(c, bits=bits, period=period, start=start):
            if start[0] is None or c < start[0]:
                return 1
            i = int((c - start[0]) / period)
            return bits[i] if i < len(bits) else 1

        def step(pins, s=s, cyc=cyc, line=line, fmt=fmt):
            busy, en = s.rxf is not None, bool(s.regs[CTRL] & RX_EN)
            out = s.cycle(*pins, False, None, line(cyc[0]))
            if out['rx_start'] and busy:                    # D-078: a frame started by the re-arm in STOP
                rearms[fmt & PAR_EN] = rearms.get(fmt & PAR_EN, 0) + 1
            if given and out['push'] is not None:           # REQ-FUNC-021 on the receiver's internal signals (D-066)
                good = not out['push'] & FE_BIT
                must = good and out['rx_s'] == 0 and en
                if must != (out['rx_start'] and busy):
                    fails.append(f'{row}: push 0x{out["push"]:X} (stop majority {int(good)}, tick-9 sample {out["rx_s"]}, '
                                 f'RX_EN {int(en)}): re-arm {"missing" if must else "where D-078 forbids it"}')
                elif good and out['rx_s'] == 1:
                    rearms['none'] = rearms.get('none', 0) + 1     # a good stop bit with its tick-9 sample 1
            cyc[0] += 1
            return out

        def xfer(w, a, v=0, step=step):
            step((True, False, w, a, v))
            return step((True, True, w, a, v))
        xfer(True, BAUDDIV, d)
        xfer(True, CTRL, RX_EN | fmt | 1 << THR_SHIFT)
        for _ in range(3 * d):
            step((False, False, False, 0, 0))
        start[0] = cyc[0] + ((cyc[0] * 7919) % d if phase is None else phase)   # first edge between ticks
        end = start[0] + int(len(bits) * period) + 40 * d
        while cyc[0] < end:
            step((False, False, False, 0, 0))
        got = [xfer(False, RXDATA)['prdata'] for _ in range(len(FAR_BYTES) + 1)]
        runs += 1
        want = list(FAR_BYTES) + [0]
        if not fe0 and got != want:
            fails.append(f'{row}: {rate} baud (D = {d}), CTRL format 0x{fmt:02X}, far end '
                         f'{x * 100:+.1f} %: read {[hex(g) for g in got]}, sent {[hex(w) for w in want]}')
    if given and plant is None and not {0, PAR_EN, 'none'} <= set(rearms):
        fails.append(f'{row}: coverage: re-arms {rearms}, expected one at 8N1, one at 8E1 and a good stop bit without one')
    far_end.rearms = rearms
    return fails, runs


REARM_MISMATCH = ((0, 0.042), (PAR_EN, 0.038))  # D-078: between the plain-majority limit (3.896 %, 3.529 %) and the
#                                                  re-arm limit (4.575 %, 4.142 %) of scripts/rx_model.py, 8N1 and 8E1


COV_REARM = {0: 're-arm at 8N1', PAR_EN: 're-arm at 8E1', 'none': 'good stop bit without a re-arm'}   # REQ-FUNC-021's
#                                                  coverage keys: far_end refuses a run in which any of them is 0


def rearm_case(plant):
    """REQ-FUNC-021: back-to-back bursts at 57600 whose far end is fast enough that the next start bit begins before the
    first stop bit's tick-9 sample; only the re-arm in STOP receives them. Mismatch m with the block's own rate."""
    d = round(FAR_PCLK / (16 * 57600))
    own = FAR_PCLK / (16 * d) / 57600 - 1
    cases = [(57600, fmt, (1 + m) * (1 + own) - 1, ph) for fmt, m in REARM_MISMATCH for ph in range(0, d, 4)]
    cases += [(57600, fmt, (1 + m) * (1 + own) - 1, ph, True) for fmt, m in REARM_MISMATCH for ph in (0, d // 2)]
    cases += [(57600, 0, 0.0, ph) for ph in (0, d // 2)]                # no mismatch: good stop bits, no re-arm
    return far_end(plant, cases=cases, row='REQ-FUNC-021')


def never_run(cov):
    return [k for k, v in cov.items() if not v]


def main():
    global DEPTH
    ap = argparse.ArgumentParser()
    ap.add_argument('--plant', choices=sorted(PLANTS))
    ap.add_argument('--export', metavar='DIR')
    a = ap.parse_args()
    if a.export:
        files = export(a.export)
        print('apb_slave_model: wrote ' + ', '.join(str(f) for f in files))
        return 0
    names = [a.plant] if a.plant else sorted(PLANTS, key=lambda n: (PLANTS[n][0], n))
    bad = False
    if not a.plant:
        for depth in (16, 4):
            DEPTH = depth
            cs = run(None)
            fails = [f for c in cs for f in c.fails]
            zero = [f'{n}: {k}' for (n, *_), c in zip(RUNS, cs, strict=True) for k in never_run(c.cov)]
            print(f'{"PASS" if not (fails or zero) else "FAIL"}    correct model, DEPTH {depth}: {len(fails)} assertion '
                  f'failures, {len(zero)} corner cases never run')
            for f in fails[:3]:
                print(f'        {f}')
            for (n, *_), c in zip(RUNS, cs, strict=True):
                print(f'        coverage {n}: ' + ', '.join(f'{k} {v}' for k, v in c.cov.items()))
            if zero:
                print(f'        never run: {", ".join(zero)}')
            bad = bad or bool(fails or zero)
        planted = never_run(dict(cs[0].cov, **{next(iter(cs[0].cov)): 0}))      # the coverage rule, seen failing
        print(f'{"PASS" if planted else "FAIL"}    a zero coverage count fails the run (planted: {planted})')
        reads = [r for r in REGS if r != TXDATA]                         # D-030: TXDATA is write-only
        writes = [r for r in REGS if r not in READ_ONLY]                 # read-only RXDATA, STATUS (D-033), VERSION (D-104)
        print(f'INFO    legal offset and direction pairs: {len(reads) + len(writes)} '
              f'({len(reads)} reads, {len(writes)} writes; REQ-IF-009 coverage)')
        bad = bad or not planted
        DEPTH = 16
        far, n = far_end(None)
        print(f'{"PASS" if not far else "FAIL"}    far end at +-3 % (REQ-TIM-004): {n} back-to-back bursts, '
              f'{len(far)} failures' + ''.join(f'\n        {f}' for f in far[:5]))
        bad = bad or bool(far)
        ra, n = rearm_case(None)
        print(f'{"PASS" if not ra else "FAIL"}    re-arm in STOP (REQ-FUNC-021): {n} bursts between the two limits, '
              f'{len(ra)} failures; ' + ', '.join(f'{v} {far_end.rearms.get(k, 0)}' for k, v in COV_REARM.items()) + ''.join(f'\n        {f}' for f in ra[:5]))
        bad = bad or bool(ra)
    caught = 0
    for name in names:
        row, text = PLANTS[name]
        DEPTH = 4
        fails = [f for c in run(name) for f in c.fails]
        if not fails:
            DEPTH = 16
            fails = far_end(name, FAR_RATES[-1:])[0] or rearm_case(name)[0]   # the fastest rate is enough to fail
        hit = bool(fails) and fails[0].startswith(row + ':')           # reported first under its own row
        caught += hit
        print(f'{"CAUGHT" if hit else "MISSED"}  {name} ({row}): {text}' +
              ('' if hit else f'\n        reported: {fails[0] if fails else "nothing"}'))
    if not a.plant:
        bare = [r for r in ROWS if r not in {row for row, _ in PLANTS.values()}]
        print(f'{"PASS" if not bare else "FAIL"}    every row has a planted bug' + (f': none for {", ".join(bare)}' if bare else f' ({len(ROWS)} rows)'))
        bad = bad or bool(bare)
    print(f'apb_slave_model: correct model {"not run" if a.plant else "FAILS" if bad else "passes"}; '
          f'{caught} of {len(names)} planted bugs caught under the row they break')
    return 0 if not bad and caught == len(names) else 1


if __name__ == '__main__':
    sys.exit(main())
