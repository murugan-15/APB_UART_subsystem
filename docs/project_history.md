<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Project history

Finished history moved out of `docs/project_status.md` on 2026-12-01 (that file is loaded in every
session; this one is read when needed). Nothing here is changed from its last state there.

## Gate 1 — learn the block

Deliverable: `docs/context_note.md` with the context note and a learning checklist that
separates **specified facts**, **design choices**, and **open questions**.

| # | Topic | State |
|---|---|---|
| L1 | System context (where the UART sits, who drives it) | done 2026-10-12 |
| L2 | APB3 protocol (setup/access phases, PREADY, PSLVERR) | done 2026-10-22 |
| L3 | UART frame (start, data, parity, stop; LSB first) and transmitter | done 2026-10-23 |
| L4 | Baud generation (divisor, oversampling, error budget) | done 2026-10-25 |
| L5 | RX synchronizer and start-bit detection | done 2026-10-26 |
| L6 | FIFOs (depth, full/empty, overflow policy) | done 2026-10-27 |
| L7 | Registers and interrupts | done 2026-11-01 |
| L8 | Verification strategy (sim / SVA / formal / FPGA split) | done 2026-11-02 |

## Gate 0 history

Two implementations of Gate 0 exist:

- **Original line** (Mac host, 2026-10-10): `90d1ec3` baseline template, `fc6c64b` M0 probes,
  `883f661` solvers + baseline, `571ee98` Gate 0 close + D-003. Pushed later to a separate
  branch (history rewritten 2026-10-13; tip `f58b124`; branch deleted 2026-10-14).
  Its probe set was measured as 26 PASS / 8 FAIL / 1 UNAVAILABLE.
- **Rebuilt line** (cloud host, this branch): built from the handoff summary when the original
  was believed lost. Toolchain built from source at the same pinned versions (D-004). Probes
  re-implemented (new code, same design) and re-measured: 26 PASS / 13 FAIL / 1 UNAVAIL over
  40 checks; the extra checks pin gaps found during the rebuild (Yosys has no
  `import`/`return`, Icarus has no `$error` format args, Icarus assertion failures exit 0).

`main` is the project line (decided 2026-10-13). From the original line it adopted the decision
log (D-001 to D-003), `conventions.md` §3–§8, the original BUG-001/BUG-002 entries, the seed
spec and the directory scaffolding. Its probe suite is kept as a separate suite in `tb/probes/mac_suite/`; the four constructs it
alone covered were ported into the main suite on 2026-11-15 (`docs/project_history.md`, conventions §2.3).

Lesson from the rebuild: three Verilator FAILs and one sby FAIL in the first run were **probe
bugs** (lint, uninitialized state at step 0). Read the log before recording a FAIL as a tool gap.

## Key M0 findings that affect later phases

- SMT solvers are a hard dependency: Verilator `randomize()` needs `z3`; sby `smtbmc`, cover
  and CEX traces need `yices-smt2`. CI must install them too.
- Yosys rejects `import` and `return` → package-qualified names, function-name assignment.
- Yosys silently drops `bind` → formal checkers are instantiated, never bound.
- Yosys rejects concurrent SVA → formal uses immediate assertions only (§5).
- Verilator reports elaboration `$error` as a warning → `-Werror-USERERROR`, no blanket
  `-Wno-fatal` (BUG-002).
- Icarus cannot run class / SVA / bind / constrained-random TBs, and a failing assertion does not
  change its exit code → Icarus is for plain directed portability benches only.

Findings of 2026-11-15 (probes p15 to p27):

- Icarus rejects an interface port anywhere in the hierarchy, and Icarus and Yosys reject named
  assignment patterns → no interfaces in RTL, struct members assigned one by one (D-011).
- A `uvm_error` leaves the exit code at 0 → a UVM verdict reads the report counts (D-012).
- svlint checks only the rules its rule file lists (an empty file checks nothing), and slang
  without its analysis pass misses a double-driven variable → every tool check keeps a run that must fail (conventions rule 18).
- Icarus accepts a variable written by `always_comb` and by a second process; Verilator warns
  (MULTIDRIVEN) and slang rejects it.
- Verilator 5.050 reports PROCASSINIT only under `-Wall` (p24). Ubuntu 24.04's 5.020 does not
  report it at all (seen by hand, not pinned by a probe) → results count only on the pinned version.
- Verilator's `get_inst_coverage()` returns bins hit over bins (37.5 for 3 of 8 in p26). IEEE
  1800-2023 §19.11 defines the weighted average over coverpoints and crosses, 41.67 for p26
  (checked 2026-11-26) → Gate 4 states coverage targets on numbers computed to the standard (O-16).

## Closed decisions

- [x] Reset convention — D-001, 2026-10-10
- [x] FPGA flow — D-002, 2026-10-10
- [x] Target release cut — D-003, 2026-10-10
- [x] Project line — `main` (2026-10-13)
- [x] Port the four original-only probes — done 2026-11-15 (milestone M0b): mailbox p25,
      covergroup p26, FST dump p27, `--coverage` p17; the original suite stays in
      `tb/probes/mac_suite/`
- [x] Delete the original-line branch — done 2026-10-14 (the public repo then had `main` only; review branches have been pushed since, and the throwaway `ci-must-fail-twin` is still to be deleted)
- [x] Async FIFO / separate UART clock — D-051 (at v1.0), 2026-11-30; its CDC design at Gate 3
- [x] Register description — D-007 (SystemRDL for docs and header, hand-written RTL), 2026-10-23
- [x] FPGA APB driver — D-008 (on-board test sequencer), 2026-10-23
- [x] License — D-009 (Apache-2.0), 2026-10-23
- [x] CI — D-010 (own pinned toolchain image on GHCR, CI on every push, Codespaces), 2026-10-23
- [x] ASIC flow (OpenLane / SKY130) — not pursued (2026-10-23)
- [x] Interfaces in RTL — D-011 (none; packed structs on ports), 2026-11-15
- [x] UVM host — D-012 (Verilator with uvm-verilator; EDA Playground optional), 2026-11-15
- [x] Tools for the production-level checks — D-013, 2026-11-15
- [x] License headers on every file — D-014, 2026-11-15
- [x] Quality rules for every artifact and a light CI now — D-015, 2026-11-15
- [x] Conventions rule 19 (PROCASSINIT on for `rtl/`, waived for testbenches) — D-016, 2026-11-15
- [x] Copyright holder name in the SPDX headers — Ramasubbu Bala Murugan (2026-11-16)
- [x] Receiver start edge, previous sample on ticks — D-017, 2026-11-17
- [x] Verification register model from SystemRDL, in principle — D-018, 2026-11-17 (confirm at Gate 4 after a probe)
- [x] TX_OVF as a W1C INT_STATUS event with an enable — D-019, 2026-11-17 (applies: seed decision 3 taken as drop and flag, D-025)
- [x] tx_done means the transmitter is idle — D-020, 2026-11-17
- [x] RX re-arm in a back-to-back burst — D-073 (shared tick, false-start rejection), its sample point superseded by
      D-078 (majority of ticks 7, 8, 9 with re-arm in STOP), with D-074 (a load keeps the tick counter); `scripts/rx_model.py`,
      2026-12-01
- [x] Far-end tolerance ±3 % and the rates promised at PCLK 100 MHz — D-068; clock target PCLK 100 MHz, resource
      budget and power as open items — D-069, 2026-11-30
- [x] Basis of every requirement and evidence of every behaviour — D-021, 2026-11-25 (study material is
      overview only; enforced gate by gate from Gate 2)
- [x] Gate 1 closed on measured error rates; study guide frozen, later changes are errata or evidence links; new Doubts entries stay allowed — D-022, 2026-11-27
- [x] Layout of docs/spec.md (ID, Requirement, Basis, Stage, Verify method, How would you verify it?; Assumptions, Non-goals, Unsupported behaviour, Open items) — D-023, 2026-11-27
- [x] One executable model plus a second reader for behaviour claims at Gates 2-3; all releases within 15 days (by 2026-12-12) — D-024, 2026-11-27
- [x] APB batch, seed decisions 3, 4, 7, 9 — D-025 to D-028, 2026-11-27 (TXDATA full: drop + TX_OVF; RXDATA empty: 0, no pop; unmapped or read-only write: PSLVERR, no side effect, full decode; no wait states)
- [x] TXDATA write in the cycle of a shifter pop from a full TX FIFO: dropped — D-029, 2026-11-28
- [x] Read of the write-only TXDATA: PSLVERR, PRDATA 0, no side effect — D-030, 2026-11-28
- [x] PSLVERR low outside the last cycle of a transfer — D-031, 2026-11-28
- [x] APB side effects only in the cycle that completes the transfer — D-032, 2026-11-28
- [x] STATUS read-only; events in INT_STATUS — D-033, 2026-11-30
- [x] Formal properties only in checker modules under formal/ — D-034, 2026-11-30
- [x] Where each FPGA tier runs (supersedes D-002 in part) — D-035, 2026-11-30
- [x] Receiver push kept when a read pops a full RX FIFO (read before write) — D-036, 2026-11-30
- [x] RX checks observe the receiver's push strobe at the receiver-to-FIFO boundary — D-037, 2026-11-30
- [x] TX checks observe the shifter's pop strobe at the FIFO-to-shifter boundary — D-038, 2026-11-30
- [x] Strobe access in simulation: hierarchical references into the checker's ports, no bind — D-105, 2026-12-02
- [x] A read-only VERSION register at 0x1C — D-104, 2026-12-02
- [x] FIFO and errors batch, seed decisions 1, 5, 6 — D-039 to D-043, 2026-11-30 (RX overrun: drop the new byte, set
      RX_OVR; DEPTH a power of two 4 to 256, default 16; a byte with a framing or parity error pushed with its error
      bits; a receiver set beats a W1C clear in the same cycle; INT_STATUS W1C only, reads have no side effect)
- [x] Registers batch, seed decisions 8, 10 and O-13, O-14, O-18 — D-044 to D-052, 2026-11-30 (BAUDDIV 0: PSLVERR;
      BAUDDIV applies when both directions idle, STATUS.BAUD_PEND; irq from live data conditions and sticky events; RX
      timeout 4 character times; RX_THR 1 to DEPTH; any non-APB set beats a clear; CTRL fields and reset; one clock in
      v0.1/v0.5, a UART clock with async FIFOs at v1.0; loopback at v1.0)
- [x] Gate 2 exit check of the rules and records — D-053 (the testbench instantiates the formal/ checkers), D-054 (v1.0
      designed at Gate 3, built in a second pass after v0.5), D-055 (lint, regression and formal in CI before v0.5), D-056
      (D-037's method also for REQ-IF-006 and REQ-ERR-003), 2026-11-30
- [x] Decision set for the rows of D-039 to D-052 — D-057 (LOOPBACK before v1.0: PSLVERR), D-058 (INT_EN resets
      to 0), D-059 (break: unsupported, stated), D-060 (D-045's idle is each state machine's IDLE), D-061 (RX timeout
      per frame format: 640, 704, 768 ticks), D-062 (framing error on the first stop bit), D-063 (a dropped byte sets
      RX_OVR only and restarts the timeout), D-064 (RX_EN off: the frame in flight finishes), D-065 (frame format
      taken at each frame start), 2026-11-30
- [x] Internal signals the line rows' checkers read — D-066; "script" as a Verify method — D-067, 2026-11-30
- [x] Shadow BAUDDIV load against RX start detection — D-074 (the counter keeps counting; `scripts/rx_model.py` part 2
      shows the limits unchanged), 2026-12-01
- [x] CDC sign-off scope — D-077 (written review plus a structural netlist script, shown failing first), 2026-12-01
- [x] FIFO storage (D-072), the v1.0 UART clock (D-075), the v1.0 same-cycle principle (D-076; the row texts at Gate 3
      exit, OI-11), decision set 2, 2026-12-01

## From conventions.md (moved 2026-12-01)

### conventions §1.2 Mac host (original line, verified 2026-10-10; historical)

Kept as the record of the original line. Current work builds and checks on the cloud host of §1.1;
where the board flow runs is §6.

Same pinned versions where they overlap, installed with Homebrew.

Host: Apple Silicon Mac, macOS 26.6.1, Homebrew 6.0.22.

| Purpose | Tool | Version | How it is run |
|---|---|---|---|
| Primary simulation + lint | Verilator | 5.050 | `make sim`, `make lint` |
| Secondary simulation (portability check) | Icarus Verilog | 13.0 | `make sim SIM=icarus` |
| Formal | Yosys + SymbiYosys (`sby`) | Yosys 0.69+post | `source ~/fpga-env/bin/activate && make formal` |
| SMT solvers | Yices 2 (`yices-smt2`, sby default for `smtbmc`, cover, CEX traces); Z3 (Verilator `randomize()` runtime solver) | Yices 2.7.0, Z3 5.1.0 (Homebrew) | called by `sby` / Verilator-built binaries; must be on `PATH` |
| Synthesis (area/resources) | Yosys `synth_xilinx` | 0.69+post | `make synth` |
| Python automation | Python | 3.14.7 | `scripts/*.py` (in `~/fpga-env` when FPGA/formal tools are needed) |
| FPGA flow helpers | Apio | in `~/fpga-env` | see §6 |
| Waveforms | Surfer | — | open `build/sim/*.fst` / `*.vcd` |
| Board-level capture | `sigrok-cli` | — | UART line capture + protocol decode during bring-up |
| Target hardware | Digilent Basys 3 (Artix-7 XC7A35T) | — | see §6 |

On that host, scripts activated `~/fpga-env` themselves when they called `sby`, `apio` or other tools installed
there. Historical: on the cloud host the tools are in `/opt/eda` (§1.1), and no current flow uses Apio (§6, D-035).

### conventions §2.3 Findings from the original line (ported on 2026-11-15, milestone M0b)

Measured on the Mac host with the original probe suite, kept in `tb/probes/mac_suite/`
(`make probe-mac`; cloud-host status in its README). All four are now also in the main suite:
mailboxes in p25, covergroups in p26, `--coverage` in p17 and the FST dump in p27, with the same
results. The table below keeps the Mac suite's own probe numbers.

| Construct | Needed for | Verilator 5.050 | Icarus 13.0 | Yosys/sby | Fallback if unsupported |
|---|---|---|---|---|---|
| Classes, queues, mailboxes | Modular TB (transaction/driver/monitor/scoreboard) | **PASS** incl. inheritance + virtual dispatch [p01] | **FAIL** — syntax error at `mailbox #(txn)` [p01] | n/a | Struct-based transactions + tasks (only if the TB must run on Icarus) |
| `covergroup` / `coverpoint` / `cross` | Functional coverage | **PASS with caveats** — bins + cross counted; `get_inst_coverage()` returns 37.5, then 100. Type-level `get_coverage()` returns 0 even when bins are hit; `cg.cp.get_coverage()` does not compile [p03] | **FAIL** — syntax error [p03] | n/a | Query with `get_inst_coverage()` only; per-coverpoint numbers from `coverage.dat` (`--coverage`) |
| `--coverage` (line/toggle) | Code coverage | **PASS** — `coverage.dat` written; `verilator_coverage --annotate` shows the never-taken branch at count 0 [p07] | n/a | n/a | — |
| FST waveform dump | Debug in Surfer | **PASS** with `--trace-fst` **plus** `-CFLAGS -I/opt/homebrew/include -LDFLAGS -L/opt/homebrew/lib` (the FST writer needs `lz4.h`; Apple clang does not search Homebrew paths) [p08] | **PASS** with `vvp -fst` (corrects the earlier "VCD only") [p08] | n/a | VCD |

### conventions §2.4 Toolchain gotchas (original line)

- Verilator treats any `//` comment whose first word is `verilator` as a pragma
  (`%Error-BADVLTPRAGMA`). Don't start a comment with the tool name. This holds in `.vlt`
  configuration files too, and in any letter case (seen again on the cloud host, 2026-11-15).
- `sby` (this install): a line prefixed with several task names (`a b: …`) was not applied
  (the job reported "Missing mode"); one task name per prefix works.
- Without an SMT solver, `abc pdr` can still *prove* properties, but every failing property
  ends as an sby ERROR without a counterexample trace (observed before Yices was installed).

