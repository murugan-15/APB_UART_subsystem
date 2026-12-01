# Project Status

Read at the start of every session; updated at the end of every session.

```text
Project:            APB UART
Current phase/gate: 3 — Architecture (Gate 2 closed 2026-11-30; Gate 1 closed 2026-11-27)
Target release cut: v1.0, staged v0.1 → v0.5 → v1.0 (D-003)
Active milestone:   none — Gate 3 deliverable: the architecture; the register map is done (D-071, rdl/uart_regs.rdl)
Last updated:       2026-11-30
```

## Gate checklist

| Phase | Status (done / in progress / not started / N/A / not run) | Evidence or reason |
|---|---|---|
| 0 Inspect & bound | done (2026-10-10, rebuilt same day) | Toolchain baseline M0: `make probe` matches `tb/probes/expected.txt`; release cut D-003. See "Gate 0 history" below. |
| 1 Learn | done (2026-11-27) | `docs/context_note.md` (fresh read: 1 error, fixed; acceptance read: 0 content errors); exit checks: guide check and self-test pass, check_quality_plan and `make check-docs` pass, rule audit of 45 boxes (`rule_audit.py` 100 of 100 checks; the guide, `rule_audit.py` and check_quality_plan are in the private repository), errata trend recorded; three weighted acceptance samples (1, 3, 1 content errors, all fixed); closed on measured error rates with the study guide frozen (D-022) |
| 2 Requirements | done (2026-11-30) | `docs/spec.md`: 54 rows, second read 0 ERROR (private spec_read.md); input: `docs/uart_spec_seed.md`, `docs/context_note.md`; entry: the check_docs basis and layout rule (D-021, D-023; check 8, done 2026-11-27) and the guide-freeze rule in the private guide_check.py (D-022; done 2026-11-27); revisit items are asked only where a decision depends on them (sprint cut, 2026-11-27) |
| 3 Architecture | in progress (opened 2026-11-30) | register map D-071 (`rdl/uart_regs.rdl`, `make rdl`, `rdl_gen.py --check` in `make check-docs`); decision set 2 (FIFO storage, receiver and RX re-arm, v1.0 clocking) next |
| 4 Verification plan | not started | |
| 5 Stage 1 RTL | not started | |
| 6 Stage 2 RTL | not started | |
| 7 Stage 3 verification | not started | |
| 8 Assertions & formal | not started | |
| 5-8 v1.0 pass (D-054) | not started | the v1.0 blocks (async FIFOs, per-domain reset synchronizers, register crossings, loopback) pass Gates 5 to 8 a second time after v0.5, with formal and the CDC review |
| 9 Automation & CI | not started | |
| 10 Synth / timing / CDC / FPGA | not started | |
| 11 Readiness review | not started | |
| 12 Design defense and rebuild | not started | |

## Tools and structure check (per gate, D-006)

At each gate exit, confirm the tools and the repository structure that gate needs are in
place, are the right choice, and pass a probe before anything relies on them (conventions §2).
Status: pass / fail / not run / not applicable, with evidence.

| Gate | Check | Candidate tools / structure | Status |
|---|---|---|---|
| 0 | Pinned toolchain, probe baseline, repository skeleton | Verilator, Icarus, Yosys, sby, Yices, Z3; `make probe` | pass (2026-10-10) |
| 1 | Tools for the later gates chosen and probed before anything relies on them (D-011 to D-014) | uvm-verilator, mcy, eqy, svlint, slang, PeakRDL, lcov, sigrok-cli, reuse; probes p15 to p27; `make license` | pass (2026-11-15): `make probe` 48 / 20 / 0 matches the new baseline; `reuse lint` and `make check-docs` pass |
| 2 | Requirements traceable by ID | `docs/spec.md` with REQ-* IDs | pass (2026-11-30): 54 REQ rows, check 8 of `make check-docs` passes on the real file (it first refused 6 rows with more than one shall); every behaviour row has a planted bug the model catches (68 of 68); `baud_tolerance.py --docs` passes |
| 3 | One register description generating docs and C header (D-007); board test sequencer designed (D-008) | SystemRDL + PeakRDL (`rdl/`, probed in p21); `rtl/board/` | not run |
| 4 | Verification plan names a tool per check | `docs/verification_plan.md` | not run |
| 5 | RTL lint clean on three readers | `verilator --lint-only -Wall`; slang (`scripts/slang_check.py`, p22); svlint with `.svlint.toml` (p23). Verible is not used: its binaries are release downloads, which the cloud host blocks | not run |
| 7 | Reproducible regression with seeds and coverage | `scripts/regression.py`; Verilator `--coverage` with an lcov HTML report (p17); mutation coverage with mcy (p19); sigrok line monitor (p20); UVM on Verilator (p15, D-012); covergroups through `get_inst_coverage()` (p26) | not run |
| 8 | Formal jobs per block | SymbiYosys (`formal/`); eqy for equivalence (p18) | not run |
| 9 | CI anyone can run (D-010): pinned tool image, all checks on push, Codespaces | GitHub Actions (`.github/workflows/`), GHCR image from `scripts/install_toolchain.sh`, `.devcontainer/` | not run |
| 10 | Resource, timing, bring-up evidence; written CDC review | Yosys `synth_xilinx`, openXC7, Vivado (D-002); `sigrok-cli` | not run |
| 11 | Release-ready IP package | FuseSoC `.core`, `README.md`, `CHANGELOG.md`, `LICENSE` (added, D-009), datasheet, `sw/` header and driver, version tags | not run |

## Check results (latest)

| Check | Status | Command | Evidence |
|---|---|---|---|
| Probes | pass — matches baseline (48 PASS / 20 FAIL known tool limits / 0 UNAVAIL over 68 checks), 2026-11-15, cloud host, toolchain rebuilt from `scripts/install_toolchain.sh` | `make probe` | `build/probe/results.txt`; baseline `tb/probes/expected.txt` (re-accepted 2026-11-15, D-011 to D-013); summary in `conventions.md` §2 |
| Probes, original Mac suite | pass — matches its baseline (26 PASS / 8 FAIL / 1 UNAVAILABLE), 2026-11-15, cloud host | `make probe-mac` | `build/reports/probes_mac.txt`; `tb/probes/mac_suite/README.md` |
| License headers | pass — every file, 2026-11-15 | `make license` | `reuse lint` output; `REUSE.toml` (D-014) |
| Documents agree with each other and the repository | pass, self-test 49 of 49 (check 8, the spec basis rule of D-021 and the layout of D-023, added 2026-11-27 and shown failing on 31 planted errors in a fixture, whose correct form must pass; check 9, every open item names its decider and gate, added 2026-11-30 with 2 planted errors; the script method of D-067 added 2026-11-30 with 1), 2026-11-30 | `make check-docs` | `scripts/check_docs.py` output |
| Lint | not run | `make lint` (not implemented) | |
| Regression | not run | `make regression` (not implemented) | |
| Formal | not run | `make formal` (not implemented) | |
| Synthesis | not run | `make synth` (not implemented) | |
| Timing | not run | — | |
| FPGA bring-up | not run | — | |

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
alone covered were ported into the main suite on 2026-11-15 (`conventions.md` §2.3).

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

## Decisions

See `docs/decisions.md` (D-001 to D-071).

## Open decisions (mine to make)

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
- [ ] Soft CPU running the C driver on the board — owner, revisit after v1.0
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
- [ ] RX re-arm in a back-to-back burst — owner, Gate 3: as proposed, the receiver decides the stop
      bit at tick 153 and updates its previous-sample flop on every tick, so a far end more than 3.90 %
      fast at 8N1 (shared tick; 3.53 % at 8E1) loses the next start edge, and ±2 % at each end does not fit. Options: re-arm in
      STOP (4.58 %), the restarted RX counter (4.56 % at D = 54), or a stated lower limit (found
      2026-11-24 by a cycle model of the proposed receiver, Gate 1 checkpoint; the numbers come from a study model in
      the private repository and are claims until the Gate 3 receiver model in `scripts/` reproduces them). Target
      since D-068: the far end ±3 % at every promised rate and format (REQ-TIM-004), a mismatch of up to 3.47 % at 57600
      with the block's own error (`scripts/baud_tolerance.py`); the Gate 2 model receiver (one
      sample at tick 8, push at the first stop sample) passes it in `scripts/apb_slave_model.py` (a claim, D-024)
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
- [ ] Clock-domain crossings at v1.0 (D-051): every rule written for one clock that compares a PCLK event with a
      transmitter or receiver event in the same cycle (D-029, D-036, D-039, D-042, D-045, D-047, D-049; BAUD_PEND, CTRL,
      the INT_STATUS sets, the timeout restart) gets its v1.0 rule; owner, Gate 3 (Gate 2 exit check, records R-02)
- [ ] How the simulation testbench reads the receiver's push strobe and byte (D-037) and the shifter's pop strobe
      (D-038) on Verilator: a hierarchical
      reference or a bind into a checker module; owner, Gate 5 (a probe in `tb/probes/` before the RX tests) (found by
      the re-read of the verify rows 1-5 fix, finding 4)
- [ ] Where the formal checker of D-034 is instantiated (a wrapper under formal/ reading the DUT's ports, or a bind-free
      instance in the RTL under `ifdef FORMAL`; the simulation instance of D-053 too) and how it reaches internal state;
      owner, Gate 5 for the simulation instance (D-053's probe), Gate 8 for formal (found by the
      read of the audit fixes, F-06)
- [ ] Shadow BAUDDIV load against RX start detection (loads now restricted to idle by D-045) — owner, Gate 3, with the receiver: with the proposed
      up-counter (restart at 0 on a load), a load between a start edge and the tick that detects it delays the
      detection by up to 2D − 2 cycles instead of D − 1, which narrows the receiver's error budget (found 2026-11-27 by
      the second reader's cycle model, private read fixes8 finding 6; a claim until the Gate 3 receiver model in
      `scripts/` re-runs it)
- [ ] CDC sign-off has no free tool: written review plus a structural script; its scope: owner, Gate 3, with the
      v1.0 clocking (D-051)

## Next step

Gate 3 (DESIGN). The register map is decided and built (2026-11-30): D-071 (decision set M-1, closes OI-06 and OI-08),
`rdl/uart_regs.rdl`, generated `rdl/gen/uart_regs.h` and `docs/register_map.md` (`make rdl`); `scripts/rdl_gen.py --check`
in `make check-docs` refuses a stale generated file or a cycle-model constant that differs from the map (self-test 6 of
6: a stale file, a drifted model mask or reset value, an absolute path in a generated file, a REQ-RST-001 reset value
that differs from the map); the model follows the map (68 of 68 plants caught). Second read of D-071 done 2026-12-01 (private d071_read.md: 2 ERROR, both fixed and re-read, 0 ERROR; CI was red on
gate3-design from a path in the generated docs, fixed). D-071 verify batch agreed by the owner 2026-12-01 (second read: 1 ERROR, fixed and re-read): REQ-IF-013 (bits no
field names read 0), REQ-FUNC-017 (STATUS FIFO flags), REQ-FUNC-018 (TX_IDLE), REQ-FUNC-019 (INT_STATUS live bits) and
REQ-RST-001 widened (BAUDDIV 54, STATUS 0x15, INT_STATUS 0x01; checked against the map by rdl_gen.py R4); the model
catches 78 of 78 plants over 54 rows; 58 verify cells agreed. Then one decision
set: FIFO storage (OI-14's budget), the receiver and RX re-arm (against REQ-TIM-004), v1.0 clocking (OI-11, OI-16).
The toolchain rebuild runs (scripts/install_toolchain.sh); a Tier 2 openXC7 probe follows it.
