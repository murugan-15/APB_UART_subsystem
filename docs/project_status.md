# Project Status

Read at the start of every session; updated at the end of every session.

```text
Project:            APB UART
Current phase/gate: 3 — Architecture (Gate 2 closed 2026-11-30; Gate 1 closed 2026-11-27)
Target release cut: v1.0, staged v0.1 → v0.5 → v1.0 (D-003)
Active milestone:   none — Gate 3 deliverable: the architecture; the register map is done (D-071, rdl/uart_regs.rdl)
Last updated:       2026-12-01
```

## Gate checklist

| Phase | Status (done / in progress / not started / N/A / not run) | Evidence or reason |
|---|---|---|
| 0 Inspect & bound | done (2026-10-10, rebuilt same day) | Toolchain baseline M0: `make probe` matches `tb/probes/expected.txt`; release cut D-003. See `docs/project_history.md`. |
| 1 Learn | done (2026-11-27) | `docs/context_note.md` (fresh read: 1 error, fixed; acceptance read: 0 content errors); exit checks: guide check and self-test pass, check_quality_plan and `make check-docs` pass, rule audit of 45 boxes (`rule_audit.py` 100 of 100 checks; the guide, `rule_audit.py` and check_quality_plan are in the private repository), errata trend recorded; three weighted acceptance samples (1, 3, 1 content errors, all fixed); closed on measured error rates with the study guide frozen (D-022) |
| 2 Requirements | done (2026-11-30) | `docs/spec.md`: 54 rows, second read 0 ERROR (private spec_read.md); input: `docs/uart_spec_seed.md`, `docs/context_note.md`; entry: the check_docs basis and layout rule (D-021, D-023; check 8, done 2026-11-27) and the guide-freeze rule in the private guide_check.py (D-022; done 2026-11-27); revisit items are asked only where a decision depends on them (sprint cut, 2026-11-27) |
| 3 Architecture | in progress (opened 2026-11-30) | register map D-071 (`rdl/uart_regs.rdl`, `make rdl`, `rdl_gen.py --check` in `make check-docs`); decision set 2 D-072 to D-078 (FIFO storage, receiver, load, v1.0 clocking, CDC; `scripts/rx_model.py`, `scripts/fifo_budget.py`); decision set 3 D-079 to D-087 (address window, port names, load cycle, aligned start, loopback switch, crossings, port list, board sequencer; `scripts/tx_start_align.py`); set 3 verify batch agreed (61 rows); second read 1 ERROR, 8 WARN, 3 NOTE, all fixed; `docs/architecture.md` (re-read 0 ERROR, chain closed); decision set 4 D-088 to D-093 (state machines, binary encoding with a legal-state proof, widths, FIFO interface, reset); next: set 4's second read, then Gate 3 exit |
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

## Decisions

See `docs/decisions.md` (D-001 to D-093).

## Open decisions (mine to make)

Closed items: `docs/project_history.md` (moved 2026-12-01 to keep this always-loaded file short).

- [ ] Soft CPU running the C driver on the board — owner, revisit after v1.0
- [ ] Clock-domain crossings at v1.0 (D-051): every rule written for one clock that compares a PCLK event with a
      transmitter or receiver event in the same cycle (D-029, D-036, D-039, D-042, D-045, D-047, D-049; BAUD_PEND, CTRL,
      the INT_STATUS sets, the timeout restart) gets its v1.0 rule; owner, Gate 5 at the start of the v1.0 pass (D-087;
      structures D-084) (Gate 2 exit check, records R-02)
- [ ] How the simulation testbench reads the receiver's push strobe and byte (D-037) and the shifter's pop strobe
      (D-038) on Verilator: a hierarchical
      reference or a bind into a checker module; owner, Gate 5 (a probe in `tb/probes/` before the RX tests) (found by
      the re-read of the verify rows 1-5 fix, finding 4)
- [ ] Where the formal checker of D-034 is instantiated (a wrapper under formal/ reading the DUT's ports, or a bind-free
      instance in the RTL under `ifdef FORMAL`; the simulation instance of D-053 too) and how it reaches internal state;
      owner, Gate 5 for the simulation instance (D-053's probe), Gate 8 for formal (found by the
      read of the audit fixes, F-06)

## Next step

Gate 3 (DESIGN). Decision set 3 accepted by the owner 2026-12-01 ("I accept all") and recorded as D-079 to D-087: ADDR_W
default 12 (OI-03), pclk/presetn/clk_uart (OI-07), the load cycle and BAUD_PEND (OI-12), the start aligned to a tick
(D-082, `scripts/tx_start_align.py`), LOOPBACK applied with both state machines in IDLE and the mux after the synchronizer
(OI-10), the v1.0 crossing structures, the port list and modules, the board sequencer (D-008 designed), and the v1.0 row
texts moved to the start of the v1.0 pass (OI-11, D-087). Spec swept; the model follows (86 of 86 plants over 57 rows;
pop_any_phase and loop_now new). The owner agreed set 3's verify batch (REQ-ERR-004, REQ-FUNC-004, 006, 015; REQ-FUNC-022 added). Second read (private set3_read.md): 1 ERROR (D-083 named a plant that does not exist), 8 WARN, 3 NOTE, all fixed. `docs/architecture.md` written. Re-read of the ERROR fix and architecture.md: 0 ERROR, chain closed. Decision set 4 (owner, 2026-12-01): D-088 to D-093, five-state transmitter and receiver (no WAIT_HI: a receiver in IDLE during a break lets D-060's load apply), binary encoding with a legal-state proof, widths, one FIFO interface, reset; architecture.md extended; the model's run B sends a break (one byte) with a BAUDDIV load during it. Next: set 4's second read, then the Gate 3 exit checks and the checkpoint quiz. Finished history: `docs/project_history.md`.
