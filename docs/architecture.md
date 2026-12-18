<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Architecture — APB UART

The Gate 3 architecture, collected from the decisions that fix it. Nothing here is decided in this file: each line names
its decision, and a change starts there. Register layout: `docs/register_map.md`, generated from `rdl/uart_regs.rdl`
(D-071). Requirements: `docs/spec.md`.

## Ports and parameters (D-085)

| Port | Dir | Width | Version | Note |
|---|---|---|---|---|
| `pclk` | in | 1 | all | APB clock (D-080) |
| `presetn` | in | 1 | all | the only reset: asynchronous assertion, deassertion synchronized per clock domain (D-001, D-080) |
| `psel`, `penable`, `pwrite` | in | 1 | all | APB3 signal set; no PSTRB, PPROT or PWAKEUP (A-01) |
| `paddr` | in | `ADDR_W` | all | every bit decoded (D-027, D-079) |
| `pwdata` | in | 32 | all | |
| `prdata` | out | 32 | all | |
| `pready`, `pslverr` | out | 1 | all | no wait states (D-028) |
| `uart_rx` | in | 1 | all | asynchronous; a 2-flop synchronizer (D-084) |
| `uart_tx` | out | 1 | all | high when no frame is in flight |
| `irq` | out | 1 | all | D-046 |
| `clk_uart` | in | 1 | v1.0 | the UART clock, any frequency; the promised rates at 100 MHz (D-051, D-075, D-080) |

| Parameter | Legal | Default | Decision |
|---|---|---|---|
| `DEPTH` | a power of two, 4 to 256 | 16 | D-040 |
| `ADDR_W` | 5 to 32 | 12 (a 4 KB window) | D-079 |

## Block diagram

```text
          pclk domain                                  | UART domain (clk_uart at v1.0; pclk before, D-051)
                                                       |
 APB ──► uart_regs ── CTRL, BAUDDIV ──[handshake]──────┼─► uart_baud ── tick ──┬─► uart_transmitter ──► loopback ─► uart_tx
        (decode,     INT_EN, INT_STATUS ◄─[count/ack]──┼── events              │      ▲ pop (tick only)    mux
         PSLVERR) ── TXDATA push ─► TX FIFO ───────────┼──────────────────────────────┘                      │
                  ◄─ RXDATA pop ─── RX FIFO ◄──────────┼── push ◄─ uart_receiver ◄─ loopback mux ◄─ 2-flop sync ◄─ uart_rx
        irq ◄── (live OR sticky) & INT_EN              |   (synchronous FIFOs before v1.0, Gray-pointer async FIFOs at v1.0)
        reset synchronizer (presetn)                   |   reset synchronizer (presetn, v1.0)
```

The register handshake, event count/acknowledgement, and RX-read timeout restart crossings exist at v1.0 only;
before v1.0 the same signals are wires in one domain.

## Modules (D-085; one per file, conventions §3)

| Module | Role | Decisions |
|---|---|---|
| `apb_uart` | top: wiring, the loopback mux after the uart_rx synchronizer | D-052, D-083 |
| `uart_regs` | APB decode, PSLVERR, CTRL, BAUDDIV with its pending register and load, the held LOOPBACK (v1.0), INT_EN, INT_STATUS, the constant VERSION (DEPTH_LOG2 from the DEPTH parameter, D-104), irq; constants from rdl/gen/uart_regs_pkg.sv (D-108); at v1.0 the load and the LOOPBACK apply are decided on the UART side of the handshake (D-076) | D-027, D-044 to D-049, D-071, D-076, D-081, D-083, D-104, D-107, D-108 |
| `uart_fifo` | synchronous FIFO, inferred array, synchronous write and asynchronous read | D-040, D-072 |
| `uart_async_fifo` | v1.0: Gray-pointer asynchronous FIFO | D-051, D-084 |
| `uart_baud` | tick every BAUDDIV cycles; a load keeps the counter | D-045, D-074 |
| `uart_transmitter` | pops only in a tick cycle; frame format taken at the pop | D-050, D-065, D-082 |
| `uart_receiver` | shared tick, majority of ticks 7, 8, 9, false-start rejection, re-arm in STOP and START; the RX timeout count (tmo_hit to uart_regs) | D-017, D-047, D-061, D-073, D-078, D-106, D-107 |
| `uart_sync2` | 2-flop synchronizer | D-084 |
| `uart_rst_sync` | reset synchronizer, one per clock domain | D-001, D-080 |

## State machines (D-088 to D-090)

Both are binary `enum logic [2:0]`; the three unused codes go to IDLE through `default`, a formal property per machine
is to be proved at Gate 8 (sby, prove mode) that the state is always one of the five codes (D-090). The netlist
encoding is synthesis's: recovery from an upset in the netlist is not claimed (UB-08).

| Machine | State | Meaning | Leaves when |
|---|---|---|---|
| Transmitter (D-088) | IDLE | no frame in flight; the serial output high (uart_tx, except in loopback, D-052) | a tick cycle with TX_EN 1 and the TX FIFO not empty: the pop, the format taken (D-082, D-065) |
| | START, DATA, PARITY, STOP | that bit on the serial output, 16 ticks each | the bit's 16th tick (DATA after the eighth data bit); PARITY skipped when PARITY_EN is 0; STOP sends one or two stop bits, then IDLE; the next pop waits for a later tick, so back-to-back frames are one tick apart, the IDLE tick in which a load can apply (D-060, D-088) |
| Receiver (D-089) | IDLE | waiting for a falling edge on ticks (D-017); RX_EN 1 to leave | a tick with the previous sample 1 and the synchronized line 0 |
| | START | the start bit | tick 9: a majority of 1 is a false start, back to IDLE (D-073, D-078), or, with the tick-9 sample 0 and RX_EN 1, the re-arm into START (D-106) |
| | DATA, PARITY, STOP | that bit, the majority of ticks 7, 8, 9 (D-078) | tick 9 of the bit (DATA after the eighth data bit); at the first stop bit the push, then IDLE or the re-arm into START (D-078) |

Reset state: IDLE for both. After a break frame's push the receiver sits in IDLE with the previous sample 0 and starts no frame until
the line has gone high (one byte per break, UB-02; at v1.0 a LOOPBACK change out of loopback during a break can start a second frame,
D-083); being in IDLE, it lets a BAUDDIV load or a LOOPBACK change apply
during the break once the transmitter is in IDLE too (D-060, D-089).

## Counters and widths (D-091)

| Counter | Range | Width |
|---|---|---|
| Baud counter | 0 to BAUDDIV − 1 (BAUDDIV up to 65535) | 16 |
| RX timeout count | 0 to 768 ticks, saturating | 10 |
| Tick in a bit | 0 to 15 | 4 |
| Data index | 0 to 7 | 3 |
| FIFO pointer, FIFO level | 0 to 2·DEPTH − 1, 0 to DEPTH | log2(DEPTH) + 1 |

## FIFO interface (D-092)

Write side `push`, `wdata`, `full`, `wlevel`; read side `pop`, `rdata` (combinational, D-072), `empty`, `rlevel`. The
same ports for `uart_fifo` and the v1.0 `uart_async_fifo`, each level in its own side's clock. Unused: both levels of
the TX FIFO and the RX FIFO's `wlevel`, left unconnected in apb_uart under one waiver next to them (conventions rule 20).

## Reset (D-093, D-001)

Reset: the state machines, indices and counters (to IDLE and 0), the FIFO pointers, CTRL, BAUDDIV, INT_EN and INT_STATUS
(values in REQ-RST-001), BAUDDIV's pending register (0) and divisor in use (54, as BAUDDIV), the held LOOPBACK (0), the
uart_rx synchronizer and the receiver's previous sample (to 1, the idle line), every other synchronizer (v1.0
Gray-pointer and handshake state) and the source-side event pending counts to 0, the reset synchronizers to the asserted state (each domain leaves reset on its
own clock), and uart_tx (to 1). Not reset (written before read): the FIFO arrays, the shift and vote registers, each
frame's captured format and the receiver's parity-error bit (the framing error has no flop, D-089 erratum).

## Rules fixed at Gate 3

- BAUDDIV load (D-081): the pending register is set at the end of a legal write's completing cycle; the load is the first
  later cycle with both state machines in IDLE as the cycle starts (D-060); STATUS.BAUD_PEND is the pending register.
- LOOPBACK, v1.0 only (D-052; before v1.0 a write of LOOPBACK 1 gets PSLVERR, D-057) (D-083): held like BAUDDIV and applied at the end of a cycle with both state machines in IDLE as the cycle
  starts; no frame is cut.
- Crossings at v1.0 (D-076, D-084, D-114, D-116): 2-flop synchronizers; one 4-phase handshake each for CTRL and BAUDDIV; a
  counted asynchronous FIFO carries every RXDATA-read timeout restart; counted/acknowledged delivery for UART-domain sticky
  events (framing and parity error, RX_OVR, TX_DONE; TX_OVF is set in pclk); Gray-pointer FIFOs. FIFO full/empty uses
  each side's local view of the synchronized remote pointer; a remote pop does not clear local full early (D-114).
  The v1.0 row texts and measured latency bounds are in `docs/v1_0_cdc_rows.md` (D-087). CDC sign-off: written review
  plus a netlist script (D-077).

## Board test sequencer (D-086, designs D-008)

`rtl/board/`: after reset, write BAUDDIV 54 and CTRL (TX_EN, RX_EN); at v1.0 a loopback self-test (LD0 pass, LD1 fail);
send a fixed ASCII message, polling STATUS; then echo RXDATA to TXDATA, polling STATUS. The centre button is the reset.
The same top is the simulation integration test.
