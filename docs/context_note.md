# Context note — APB UART (Gate 1)

The Gate 1 deliverable (PLANS phase 1): what the block is for, where it sits, and every statement
about it sorted into one of four kinds. Gate 2 starts from this file.

| Kind | Test | What it carries here |
|---|---|---|
| Specified fact | It can be cited from a primary reference | the reference and section, `[Rn §x]` |
| Design choice | We decided it and recorded it | its decision record D-NNN and one alternative |
| Seed proposal or model claim | It is written down, but nothing approved it or no pinned tool showed it | where it is written; the gate that settles it |
| Open question | Nobody has decided it | who decides, by which gate, and the work it blocks |

A line of the seed spec is a proposal, not a fact or a choice: the seed says nothing in it is
approved. A result from a cycle model is a claim, not evidence, until a directed test on the RTL
passes (D-021). The study material is overview only and is never the basis of a requirement (D-021).

## 1. Purpose and system context

A reusable UART peripheral that a CPU controls over APB: it serializes bytes from a TX FIFO,
deserializes bytes into an RX FIFO, reports errors and raises an interrupt (seed spec, Purpose).

The seed proposes three interfaces (seed spec, Proposed feature set; Gate 2 accepts or changes them):

| Interface | Other side | Clock relation |
|---|---|---|
| APB3 completer (slave) | the CPU, through the interconnect and an APB bridge | synchronous to PCLK |
| Serial pins `uart_tx`, `uart_rx` | a far-end device | the far end sends from its own clock (an asynchronous link, F-12 and §3) |
| `irq` | the interrupt controller | synchronous to PCLK |

On the Basys 3 demo the APB master is an on-board test sequencer, not a CPU (D-008).

## 2. References

The basis of every fact below. The documents themselves are not in this repository; the
identifiers let anyone obtain the same edition.

| ID | Document |
|---|---|
| R2 | National Semiconductor, *PC16550D UART with FIFOs*, datasheet, 1995, TL/C/8652 |
| R3 | ARM, *PrimeCell UART (PL011) Technical Reference Manual*, r1p5, ARM DDI 0183G |
| R4 | ARM, *AMBA APB Protocol Specification*, ARM IHI 0024D |
| R10 | AMD, *7 Series FPGAs Data Sheet: Overview*, DS180 (v2.6.1), September 8, 2020 |
| R13 | AMD, *Vivado Design Suite 7 Series FPGA and Zynq 7000 SoC Libraries Guide*, UG953 (v2026.2), November 11, 2026 |
| R14 | R. Ginosar, *Metastability and Synchronizers: A Tutorial*, IEEE Design & Test of Computers, Sept./Oct. 2011, pp. 23-35 |
| R15 | FTDI, *AN232B-05 Configuring FT232R, FT2232 and FT232B Baud Rates*, version 1.1, 2006 |
| R16 | FTDI, *FT2232H Dual High Speed USB to Multipurpose UART/FIFO IC*, datasheet, version 2.6, Clearance No. FTDI#77 |
| R17 | Digilent, *Basys 3 FPGA Board Reference Manual*, revised April 8, 2016 (board rev. C) |
| R18 | C. E. Cummings and P. Alfke, *Simulation and Synthesis Techniques for Asynchronous FIFO Design with Asynchronous Pointer Comparisons*, SNUG San Jose 2002, rev 1.2 |
| R19 | IEEE Std 1800-2023, *IEEE Standard for SystemVerilog*, approved 6 December 2023 |
| R20 | C. E. Cummings, *Simulation and Synthesis Techniques for Asynchronous FIFO Design*, SNUG San Jose 2002, rev 1.3 |
| R21 | SiFive, *SiFive FE310-G002 Manual*, v19p04, 2019 |
| R22 | lowRISC, *OpenTitan register tool* (util/reggen/README.md, section Error responses), commit 7948d2088be5b63d068c43b7ba02c84d58fff7ce, read 2026-11-27 |
| R23 | AMD, *7 Series FPGAs Clocking Resources User Guide*, UG472 (v1.14), July 30, 2018 |

R4 calls the master the Requester and the slave the Completer. R17 gives page numbers of the
form "Page n of 19", which the citations use.

R20 synchronizes Gray-code pointers into the other clock domain before testing for full or empty;
R18, its companion, compares the pointers asynchronously instead. Both inform O-10.

## 3. Specified facts

Facts about APB bind our design once Gate 2 adopts the seed's APB3 completer, and so do facts about SystemVerilog
(R19), the language of the RTL and testbenches. Facts about the Basys 3 and its FTDI bridge (R15 to
R17) bind the board demo only. Facts about the 16550 and the PL011 describe that IP only: each is a
comparison point, and binds our design only if Gate 2 or Gate 3 chooses the same behaviour.

| # | Fact | Source |
|---|---|---|
| F-01 | APB is not pipelined, and every transfer takes at least two cycles. | [R4 §1.1] |
| F-02 | The SETUP state lasts one clock cycle and always moves to ACCESS on the next rising edge. PADDR and PWRITE, and PWDATA on writes, must not change between SETUP and ACCESS or between cycles in ACCESS. | [R4 §4.1] |
| F-03 | In ACCESS the completer extends a transfer by driving PREADY low. PREADY can take any value while PENABLE is low, so a completer with a fixed two-cycle access can tie PREADY high. | [R4 §3.1.2] |
| F-04 | PSLVERR is valid only in the last cycle of a transfer, when PSEL, PENABLE and PREADY are all high. Driving it low at other times is recommended, not required. | [R4 §3.4] |
| F-05 | A transfer that receives an error might or might not have changed the state of the peripheral; an errored write may still have updated the register; a requester may still use the data of an errored read. | [R4 §3.4] |
| F-06 | A completer is not required to support PSLVERR; where it has none, the requester's input is tied low. | [R4 §3.4] |
| F-07 | The 16550 receiver checks the first stop bit only, whatever the number of stop bits selected. | [R2 §8.1] |
| F-08 | The 16550 baud generator outputs 16 times the baud rate. Its divisor is held in two 8-bit latches, and loading either latch immediately loads the 16-bit baud counter. | [R2 §8.3] |
| F-09 | In the 16550's FIFO mode an overrun occurs only after the FIFO is full and the next character has been completely received in the shift register; that character is overwritten and not transferred to the FIFO. | [R2 §8.4] |
| F-10 | The PL011 has two clocks, PCLK and UARTCLK, and synchronizes control signals in both directions between them with synchronization registers and handshaking logic. | [R3 §2.2.10] |
| F-11 | The PL011 divisor is F_UARTCLK / (16 × baud rate), split into an integer and a fractional register; new divisor values are not used until the current character has been sent or received; an integer divisor of 0 is invalid. | [R3 §3.3.6] |
| F-12 | The 16550 describes its serial link as asynchronous data communications. | [R2 §8.1] |
| F-13 | The Basys 3 has a single 100 MHz oscillator, on pin W5. | [R17 p. 6] |
| F-14 | The Basys 3 connects an FTDI FT2232HQ USB-UART bridge to the FPGA through a two-wire serial port (TXD/RXD). | [R17 p. 7] |
| F-15 | The FT2232H baud rate generator gives the UART an x16 or x10 clock from a 120 MHz reference, through a 14-bit prescaler and 4 bits of fraction; its UART runs from 183 baud to 12 Mbaud, except 7, 9, 10 and 11 Mbaud. | [R16 §4.2] |
| F-16 | For the FT232R, FT2232 (UART mode) and FT232B, FTDI states that a link should work without errors as long as the actual baud rate is within ±3 % of the required one, and its driver uses the closest divisor within that margin. | [R15, Baud Rate Calculation, p. 4] |
| F-17 | The coverage of a covergroup is the weighted average of the coverage of its items (coverpoints and crosses). | [R19 §19.11] |
| F-18 | A variable assigned in an `always_comb` procedure shall not be assigned by any other process; assignments to independent elements of a variable are allowed as long as their longest static prefixes do not overlap. | [R19 §9.2.2.2] |

F-16 is stated for FTDI's older devices; R16 points to R15 for the FT2232H's details, so the far end's
actual error at each rate the spec promises is computed by script at Gate 2 (O-11). On the board, F-14 makes the FT2232HQ the far end. On any asynchronous link (F-12) no clock
travels with the data: the far end's transmitter runs from its own clock, so `uart_rx` can change at
any point of a PCLK cycle. That is why the receive input needs a synchronizer. How many stages it has is not a fact: it is a
Gate 3 choice (O-15).

## 4. Design choices recorded

### 4.1 Choices about the block

| Record | Choice | One alternative | Applies from |
|---|---|---|---|
| D-001 | One active-low `rst_n`: asserted asynchronously, released through a two-flop reset synchronizer in each clock domain; control state is reset, datapath registers written before read may stay unreset if documented | a fully synchronous reset | every RTL module |
| D-007 | The register map is described once in SystemRDL; the C header and register documentation are generated; the register block RTL is written by hand | generate the RTL as well | Gate 3 |
| D-008 | The FPGA demo drives APB from an on-board test sequencer | a UART-to-APB debug bridge | designed Gate 3, built Gate 10 |
| D-011 | No SystemVerilog interfaces in synthesizable RTL; plain ports or packed structs | allow interfaces and drop Icarus as the second simulator | Gate 5 |
| D-017 | The receiver's start-edge detector updates its previous-sample flop on 16× ticks only | update it every clock and hold an edge flag until the next tick | Gate 3 |
| D-018 | The verification register model is generated from the SystemRDL source, in principle | a hand-written register model | confirmed or rejected at Gate 4, after a probe |
| D-019 | The flag TX_OVF of a dropped write to a full TX FIFO is a W1C bit in INT_STATUS with its own INT_EN bit | the same bit with no enable | Gate 2; applies, since O-03 was decided as drop and flag (D-025) |
| D-020 | `tx_done` is set when the last stop bit has left the shift register and the TX FIFO is empty | set it when the last byte leaves the FIFO | Gate 2 |
| D-025 | A TXDATA write to a full TX FIFO completes without a wait state or PSLVERR, leaves the FIFO unchanged and sets TX_OVF | stall with PREADY low until a slot frees | Gate 2 |
| D-026 | A RXDATA read of an empty RX FIFO completes without a wait state or PSLVERR, returns 0 and does not pop | a valid flag in the RXDATA word | Gate 2 |
| D-027 | The address window is fully decoded; an unmapped offset or a write to a read-only register gets PSLVERR, PRDATA 0 and no side effect | read as zero, write ignored, no error | Gate 2 |
| D-028 | PREADY is high in every Access cycle: no wait states | wait states for a synchronous-RAM read | Gate 2 |
| D-029 | A TXDATA write in the cycle of a shifter pop from a full TX FIFO is dropped: the full flag of that cycle decides | accept the write when the same cycle frees a slot | Gate 2 |
| D-030 | A read of the write-only TXDATA gets PSLVERR, PRDATA 0 and no side effect | PRDATA 0 with no error | Gate 2 |
| D-031 | PSLVERR is low in every cycle that is not the last cycle of a transfer | any value outside the last cycle | Gate 2 |
| D-032 | A transfer changes state only in the cycle that completes it | no rule beyond one entry per transfer | Gate 2 |
| D-033 | STATUS is read-only (live levels); every latched event is in INT_STATUS | W1C error bits in STATUS | Gate 2 |
| D-036 | A receiver push in the cycle a read pops a full RX FIFO is kept; the read returns the old entry (read before write) | drop it, as D-029 does on the TX side | Gate 2 |
| D-037 | The RX checks take each receiver push from the receiver's push strobe at the receiver-to-FIFO boundary, never from FIFO state | derive it from the uart_rx pin with a push latency fixed at Gate 3 | Gate 2 |
| D-038 | The TX checks take each shifter pop from the shifter's pop strobe at the FIFO-to-shifter boundary, never from FIFO state | derive it from the uart_tx pin with a latency fixed at Gate 3 | Gate 2 |
| D-039 | An RX overrun drops the new byte and sets RX_OVR (W1C, with an enable) | overwrite the oldest entry | Gate 2 |
| D-040 | DEPTH is a power of two from 4 to 256, default 16, one parameter for both FIFOs | any depth 2 to 256; fixed 16 | Gate 2 |
| D-041 | A byte with a framing or parity error is pushed with its error bits, read above PRDATA[7:0] | sticky bits only; drop the byte | Gate 2 |
| D-042 | A receiver set of an INT_STATUS bit beats a W1C clear of it in the same cycle | the clear wins | Gate 2 |
| D-043 | INT_STATUS bits clear only by a write of 1; reads have no side effect | clear on read; both | Gate 2 |
| D-044 | A BAUDDIV write of 0 gets PSLVERR and is not stored | divide by value + 1; clamp | Gate 2 |
| D-045 | A new BAUDDIV applies when TX and RX are both idle; STATUS.BAUD_PEND while pending | load at once; per direction | Gate 2 |
| D-046 | irq: live TX-empty, RX-threshold and RX-timeout conditions plus sticky W1C events, each enabled | every source sticky | Gate 2 |
| D-047 | RX timeout after 4 character times with data waiting and no character or RXDATA read | 32 bit periods, sticky | Gate 2 |
| D-048 | CTRL.RX_THR 1 to DEPTH, reset 1; an illegal value gets PSLVERR | four fixed levels | Gate 2 |
| D-049 | Any non-APB set beats a W1C clear of the same bit (extends D-042) | receiver bits only | Gate 2 |
| D-050 | CTRL fields; reset disabled, 8N1; disabled directions keep their FIFOs live and the line idle | enabled at reset; PSLVERR when disabled | Gate 2 |
| D-051 | One clock in v0.1/v0.5; a UART clock with async FIFOs at v1.0 | one clock always | Gate 2 |
| D-052 | Internal loopback at v1.0, uart_tx held idle | no loopback | Gate 2 |

### 4.2 Choices about the project and its evidence

| Record | Choice | One alternative |
|---|---|---|
| D-002 | Tiered FPGA flow: Yosys reports, openXC7 bring-up, Vivado timing once per release | Vivado only |
| D-003 | Target v1.0, reached through v0.1 and v0.5 | stop at v0.5 |
| D-004 | Toolchain built from source at the pinned tags | Ubuntu packages |
| D-005 | `main` of this repository is the project line | keep the original line as the base |
| D-006 | A tools-and-structure check at every gate exit | decide tools when each phase starts |
| D-009 | Apache-2.0 | Solderpad Hardware License 2.1 |
| D-010 | CI on a pinned toolchain image on every push | build the tools in every CI run |
| D-012 | UVM runs on Verilator with uvm-verilator | UVM on EDA Playground only |
| D-013 | Pinned toolchain extended for the production-level checks | add each tool when its gate starts |
| D-014 | License and copyright information on every file | headers from the first RTL file on |
| D-015 | Quality rules for every artifact; light CI now | add one check per error after it is found |
| D-016 | Verilator PROCASSINIT on for RTL, waived for testbenches | waive it everywhere |
| D-023 | Layout of docs/spec.md, enforced by check 8 | ID, Requirement, Basis and Verify only |
| D-024 | One executable model and a second reader per behaviour claim at Gates 2-3; all releases by 2026-12-12 | two independent models per claim |
| D-034 | Formal properties only in checker modules under formal/ | properties inside RTL files under `` `ifdef FORMAL `` |
| D-035 | Where each FPGA tier runs: bitstream on the cloud host, board programmed from the Mac, Vivado first tried on the cloud host (supersedes D-002 in part) | Tier 2 on the Mac |
| D-021 | Every requirement names its basis; behaviour is established by evidence on the pinned tools | treat the study material as the reference design |
| D-022 | Gate 1 closed on measured error rates; the study guide frozen, later changes errata or evidence links | draw samples until one reads 0 content errors |

## 5. Seed proposals and model claims

### 5.1 Seed proposals (become requirements only at Gate 2)

Everything in `docs/uart_spec_seed.md` is a proposal: the APB3 completer and the single `irq`
output, the frame (8 data bits, optional even or odd
parity, 1 or 2 stop bits, LSB first), the programmable divisor and 16× oversampling on RX, the
two-flop receive synchronizer, the parameterized synchronous FIFOs on a simple dual-port RAM, the
three error kinds, the status and interrupt sets, the draft register map, and the candidate
non-goals (among them 5 to 7 data bits), and the optional v1.0 items (an async FIFO, loopback mode).
Gate 2 accepts, changes or rejects each item that software, the bus or the far end would see, and
records the basis of the requirement that results (D-021); the microarchitectural items (synchronizer
depth, FIFO storage) are settled at Gate 3 (O-02, O-15), the final register layout at Gate 3 with the fields software sees
stated at Gate 2 (O-19; the seed's draft map marks it for Phase 3), and the async FIFO at Gate 3 with the v0.1 clock stated at Gate 2 (O-10).

### 5.2 Model claims (become evidence only as RTL tests, Gate 5 on)

| Claim | Where it is written | What settles it |
|---|---|---|
| As proposed (shared 16× tick, stop bit decided at the last stop sample, previous-sample flop updated on ticks only, D-017), the receiver loses the next start edge in a back-to-back burst when the far end is more than 3.90 % fast at 8N1 (3.53 % at 8E1), so the usual ±2 % at each end does not fit | `scripts/rx_model.py` (limits and options; decided as D-073, 2026-12-01) | O-11 decided at Gate 3 (D-073), then a directed test against the RTL (D-021) |

The model (`scripts/cp_l5_model.py`, private repo) was written for the proposed receiver, with
D-017's tick-only previous sample. The Gate 3 receiver model (D-024: one executable model in `scripts/`,
read by a second reader) re-runs this claim on the receiver Gate 3 chooses (O-11).

## 6. Open questions

All of them are the owner's to decide. The gate follows one test: if software, the APB bus or the
far end on the line would see the difference, the requirement comes first (Gate 2); if only the
microarchitecture, area or verification changes, it belongs to Gate 3. Three items recorded for Phase 3
have an external face, so Gate 2 states the requirement and Gate 3 the design.

| # | Question | Gate | Who would see it | Blocks |
|---|---|---|---|---|
| O-01 | FIFO depth: default, allowed range, power of two only? (seed 1) **Decided: D-040** | 2 | software: threshold range and level fields | field widths; pointer design (lap bit or wrap compare) |
| O-02 | FIFO storage: inferred RAM or flops? (seed 2) | 3 | nobody outside, while reads stay zero-wait | FIFO microarchitecture and its read latency |
| O-03 | Write to TXDATA while the TX FIFO is full: drop and flag, PSLVERR, or wait states? (seed 3) **Decided: D-025, D-029** | 2 | the bus (PSLVERR or PREADY) or software (a flag) | D-019 (TX_OVF); the PREADY logic; decide with O-09 |
| O-04 | Read of RXDATA while the RX FIFO is empty: 0, last value, or PSLVERR? (seed 4) **Decided: D-026** | 2 | the bus: PRDATA and PSLVERR | pop gating and the read mux |
| O-05 | RX overrun: drop the new byte or overwrite the oldest? (seed 5) **Decided: D-039** | 2 | software: which bytes it receives | RX FIFO write side |
| O-06 | Error and interrupt clear: W1C, clear on read, or both? (seed 6; narrowed by D-033 to INT_STATUS, STATUS being read-only) **Decided: D-043** | 2 | software: driver idioms | INT_STATUS block; SystemRDL access types |
| O-07 | Unmapped or illegal address access: PSLVERR or silent? (seed 7) **Decided: D-027, D-030** | 2 | the bus | address decode |
| O-08 | BAUDDIV of 0 or too small: forbid, clamp or flag; PSLVERR on the write? (seed 8) **Decided: D-044** | 2 | software (read-back, PSLVERR) and the line | baud generator guard |
| O-09 | Does the completer insert wait states anywhere, or is it always zero-wait? (seed 9) **Decided: D-028** | 2 | the bus: the length of each transfer to this completer, and how long it holds the bridge | PREADY logic; a registered PRDATA; decide with O-03 |
| O-10 | One clock in v0.1 and an async FIFO later, or two clocks from the start? (seed 10; recorded for Phase 3) **Decided: D-051** | 3, with the v0.1 clock stated as a Gate 2 assumption | a second clock adds a port | CDC design; reset synchronizers per domain (D-001); O-12 |
| O-11 | RX re-arm in a back-to-back burst: re-arm in STOP, a restarted RX counter, or a stated lower limit (§5.2; recorded for Phase 3) | 3, with the required far-end tolerance stated at Gate 2 (the board's far end is the FT2232HQ, F-14 to F-16) | the far end: the tolerance it may have | RX state machine |
| O-12 | Scope of the structural CDC script (no free CDC sign-off tool, D-013) | 3, with O-10 | nobody outside | Gate 10 CDC review |
| O-13 | Source of the TX interrupt: the seed proposes a sticky TX-empty status bit, D-020's reason assumes a TX level interrupt, and the study guide's proposed INT_STATUS map has neither: sticky or level, empty or threshold? **Decided: D-046** | 2 | software: when it may refill the TX FIFO | INT_STATUS and INT_EN maps |
| O-14 | A status bit that shows a BAUDDIV write not yet in use (if the divisor change is deferred to a frame boundary) **Decided: D-045** | 2 | software: when the new rate applies | STATUS map; baud generator update rule |
| O-15 | Number of stages in the `uart_rx` synchronizer, from the MTBF at the chosen clock: MTBF = e^(S/τ) / (T_W · F_C · F_D), where S is the resolution time the stages give [R14 p. 28] | 3 | nobody outside, beyond latency | receiver front end |
| O-16 | How coverage is reported: the standard defines a covergroup's coverage as the weighted average over its items (F-17), while Verilator's `get_inst_coverage()` gave bins hit over all bins in probe p26 (conventions §2.1) | before Gate 4 names a coverage target | nobody outside | coverage targets in the verification plan |
| O-17 | A soft CPU running the C driver on the board | after v1.0 | nobody outside | — |
| O-18 | Source of the RX interrupt: RX not empty or an RX threshold (the seed leaves both) **Decided: D-046, D-047, D-048** | 2 | software: when it reads RXDATA | INT_STATUS and INT_EN maps; a threshold field in CTRL |
| O-19 | Final register layout: offsets and bit positions (the seed's draft map, to be finalized in Phase 3) | 3, with the fields software sees stated at Gate 2 | software: every offset and bit position | the SystemRDL source (D-007), the C header and the register block |

## 7. Learning checklist

| # | Topic | State |
|---|---|---|
| M0 | Toolchain probes: vacuity, `$past`, ASSUME, BMC depth (Gate 0) | done; checkpoint round deferred to Gate 8 entry |
| L1 | System context | done 2026-10-12 |
| L2 | APB3 protocol | done 2026-10-22 |
| L3 | UART frame and transmitter | done 2026-10-23 |
| L4 | Baud generation | done 2026-10-25 |
| L5 | RX synchronizer and start-bit detection | done 2026-10-26 |
| L6 | FIFOs | done 2026-10-27 |
| L7 | Registers and interrupts | done 2026-11-01 |
| L8 | Verification strategy | done 2026-11-02; checkpoint round deferred to Gate 4 entry |

Gate 1 checkpoint: rounds for Set 0, L1 to L7 and G1 (this note's sorting) are done, each explained
cold by the owner and graded. The grades and the topics to ask again at Gate 2 entry are kept in the
owner's private learning log.
