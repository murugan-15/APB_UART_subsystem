# Project Status

Read at the start of every session; updated at the end of every session.

```text
Project:            APB UART
Current phase/gate: 6 — v0.1 cut passed; Gate 5 owner sign-off recorded 2026-12-11
Target release cut: v0.1, staged v0.1 → v0.5 → v1.0 (D-003)
Active milestone:   M1 — Stage 1 RTL of the v0.1 block with directed tests (card approved 2026-12-01)
Last updated:       2026-12-11
```

## Gate checklist

| Phase | Status (done / in progress / not started / N/A / not run) | Evidence or reason |
|---|---|---|
| 0 Inspect & bound | done (2026-10-10, rebuilt same day) | Toolchain baseline M0: `make probe` matches `tb/probes/expected.txt`; release cut D-003. See `docs/project_history.md`. |
| 1 Learn | done (2026-11-27) | `docs/context_note.md` (fresh read: 1 error, fixed; acceptance read: 0 content errors); exit checks: guide check and self-test pass, check_quality_plan and `make check-docs` pass, rule audit of 45 boxes (`rule_audit.py` 100 of 100 checks; the guide, `rule_audit.py` and check_quality_plan are in the private repository), errata trend recorded; three weighted acceptance samples (1, 3, 1 content errors, all fixed); closed on measured error rates with the study guide frozen (D-022) |
| 2 Requirements | done (2026-11-30) | `docs/spec.md`: 54 rows, second read 0 ERROR (private spec_read.md); input: `docs/uart_spec_seed.md`, `docs/context_note.md`; entry: the check_docs basis and layout rule (D-021, D-023; check 8, done 2026-11-27) and the guide-freeze rule in the private guide_check.py (D-022; done 2026-11-27); revisit items are asked only where a decision depends on them (sprint cut, 2026-11-27) |
| 3 Architecture | done (2026-12-01, approved by the owner) | `docs/architecture.md`, `docs/register_map.md` (from `rdl/uart_regs.rdl`, D-071), D-071 to D-093 in four decision sets; every second-read chain closed at 0 ERROR (private set2_read, d078_read, set3_read, set3_fix_read, set4_read, set4_fix_read); model 88 of 88 planted bugs over 57 rows; verify record 61 rows agreed; checkpoint graded (private learning_log) |
| 4 Verification plan | done (2026-12-01, approved by the owner) | `docs/verification_plan.md`, generated from the verify record by the private `verification_plan.py` (refuses a stale plan); second read 0 ERROR, 16 WARN, 6 NOTE, all fixed or open items VP-01 to VP-07 (private plan_read.md); vector replay recorded as D-094; exit needs the owner's answers on VP-01 to VP-07 and the M1 milestone card |
| 5 Stage 1 RTL | in progress (M1.1 done 2026-12-01, M1.2 done 2026-12-02, M1.3 and M1.4 built 2026-12-02, their batch read fixed 2026-12-07; M1.5 and M1.6 built 2026-12-07, their batch read fixed the same day) | M1.5+M1.6 second read (private m1_5_6_read.md): 1 ERROR (M156-07, the Yosys rule-1 self-test), 9 WARN, 11 NOTE, all fixed or dispositioned. M1.3+M1.4 second read (private m1_3_4_read.md): 1 ERROR (M134-01, the tx_no_gap plant), 8 WARN, 8 NOTE, all fixed except M134-03 (decided by the owner 2026-12-07: the START re-arm; a false start whose tick-9 sample is 0, modelled in `scripts/rx_model.py` part 6); ERROR re-read 0 ERROR (m1_3_4_fix_read.md), chain closed. Since then `make lint` also checks that uart_tx is a flop (`scripts/reg_out_check.py`, twin `tb/mutants/tx_comb.patch`), the counter widths are `$clog2` expressions (D-091), the TX monitor decodes from the pin alone and the RX covers count what the DUT did. M1.4: `rtl/uart_receiver.sv` (D-017, D-073, D-078, D-089) with `tb/tests/tb_uart_receiver.sv` (per-cycle reference, scoreboard of the frames sent, tick and far-end line drivers; `make sim SIM=both SEED=1` passes on both simulators, 2180663 checks since 2026-12-07), 11 rx_* mutants caught. M1.3: `rtl/uart_transmitter.sv` with `tb/tests/tb_uart_transmitter.sv` (1329734 checks, both simulators), 10 tx_* mutants caught. M1.2: `rtl/uart_fifo.sv` (D-102 guards, D-103 rdata 0 when empty) with `tb/tests/tb_uart_fifo.sv` (DEPTH 4 x 8, 16 x 10 and 256 x 10 side by side; `make sim SIM=both SEED=1` passes with identical check and cover counts on both simulators; Verilator seed sweep in the Directed tests row), 6 named mutants caught and its DEPTH check (DEPTH 12) stops the Verilator build with its USERERROR (the row turns MISSED with the check removed); second read 1 ERROR (M12-08) fixed, re-read 0 ERROR, chain closed (private m1_2_read.md, m1_2_fix_read.md). M1.1: `rtl/uart_sync2.sv`, `rtl/uart_rst_sync.sv`, `rtl/uart_baud.sv`, each with its directed test in `tb/tests/` (`make sim SIM=both SEED=1` passes on Verilator and Icarus; Verilator seeds 1 to 200 pass for uart_sync2 and uart_rst_sync, 1 to 50 for uart_baud), `make lint` 0 warnings and 0 waivers in rtl/ with its twin rejected by all three readers for their planted codes, `make mutants` 9 of 9 as expected; second read 1 ERROR fixed (private m1_1_read.md); next M1.2 (uart_fifo) |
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
| 1 | Tools for the later gates chosen and probed before anything relies on them (D-011 to D-014) | uvm-verilator, mcy, eqy, svlint, slang, PeakRDL, lcov, sigrok-cli, reuse; probes p15 to p27; `make license` | pass (2026-11-15; baseline then 48 / 20 / 0 over 68 checks): `make probe` 59 / 22 / 0 matches the baseline since p30 (2026-12-07); `reuse lint` and `make check-docs` pass |
| 2 | Requirements traceable by ID | `docs/spec.md` with REQ-* IDs | pass (2026-11-30): 54 REQ rows, check 8 of `make check-docs` passes on the real file (it first refused 6 rows with more than one shall); every behaviour row has a planted bug the model catches (68 of 68); `baud_tolerance.py --docs` passes |
| 3 | One register description generating docs and C header (D-007); board test sequencer designed (D-008) | SystemRDL + PeakRDL (`rdl/`, probed in p21); `rtl/board/` | pass (2026-12-01): `make rdl` generates `rdl/gen/uart_regs.h` and `docs/register_map.md`; `rdl_gen.py --check` in `make check-docs` refuses a stale file or a drifted model constant (its own planted errors, 6, all refused); sequencer designed in D-086 (`rtl/board/` built at Gate 10) |
| 4 | Verification plan names a tool per check | `docs/verification_plan.md` | pass (2026-12-01): section 1 names every method's tools at their section 1.1 pins; the generator refuses a method or tool without a version (its planted errors, 6, all refused) |
| 5 | RTL lint clean on three readers | `verilator --lint-only -Wall`; slang (`scripts/slang_check.py`, p22); svlint with `.svlint.toml` (p23). Verible is not used: its binaries are release downloads, which the cloud host blocks | pass on every rtl/ file, M1.1 to M1.6 (2026-12-07), with the Yosys read of rule 1 (BUG-009): `make lint`, `build/reports/lint.txt`; its twin `tb/mutants/lint_twin.sv` rejected by each reader (gate exit re-runs it on all of rtl/) |
| 7 | Reproducible regression with seeds and coverage | `scripts/regression.py`; Verilator `--coverage` with an lcov HTML report (p17); mutation coverage with mcy (p19); sigrok line monitor (p20); UVM on Verilator (p15, D-012); covergroups through `get_inst_coverage()` (p26) | not run |
| 8 | Formal jobs per block | SymbiYosys (`formal/`); eqy for equivalence (p18) | not run |
| 9 | CI anyone can run (D-010): pinned tool image, all checks on push, Codespaces | GitHub Actions (`.github/workflows/`), GHCR image from `scripts/install_toolchain.sh`, `.devcontainer/` | GHCR image and Codespaces remain at Gate 9. D-111 brought push RTL CI and weekly/manual/tag full CI forward. D-113 cold bootstrap and warm restore passed in run 48132089204 (2026-12-08). Warm run 48238824883 at d9563c6 (2026-12-09) passed lint, elaboration, clock check, both-simulator sweep and all 225 mutant rows. RTL workflow planted-failure validation remains unconfirmed. |
| 10 | Resource, timing, bring-up evidence; written CDC review | Yosys `synth_xilinx`, openXC7, Vivado (D-002); `sigrok-cli` | not run (openXC7 pinned in `scripts/install_toolchain.sh` 2026-12-01, VP-04: builds, skips when current, made a bitstream; its probe, with a must-fail twin, is built at Gate 10 entry) |
| 11 | Release-ready IP package | FuseSoC `.core`, `README.md`, `CHANGELOG.md`, `LICENSE` (added, D-009), datasheet, `sw/` header and driver, version tags | not run |

## Check results (latest)

| Check | Status | Command | Evidence |
|---|---|---|---|
| Probes | pass — matches baseline (59 PASS / 22 FAIL known tool limits / 0 UNAVAIL over 81 checks), 2026-12-07, cloud host, after p30 (force on a sub-instance's net for the M1.6 replay; its one FAIL is Icarus's refusal of force in a task) | `make probe` | `build/probe/results.txt`; baseline `tb/probes/expected.txt` (re-accepted 2026-11-15, D-011 to D-013); summary in `conventions.md` §2 |
| Probes, original Mac suite | pass — matches its baseline (26 PASS / 8 FAIL / 1 UNAVAILABLE), 2026-11-15, cloud host | `make probe-mac` | `build/reports/probes_mac.txt`; `tb/probes/mac_suite/README.md` |
| License headers | pass — every file, 2026-11-15 | `make license` | `reuse lint` output; `REUSE.toml` (D-014) |
| Documents agree with each other and the repository | pass (2026-12-07), self-test 50 of 50 (check 8, the spec basis rule of D-021 and the layout of D-023, added 2026-11-27 and shown failing on 31 planted errors in a fixture, whose correct form must pass; check 9, every open item names its decider and gate, added 2026-11-30 with 2 planted errors; the script method of D-067 added 2026-11-30 with 1), 2026-11-30 | `make check-docs` | `scripts/check_docs.py` output |
| Lint | pass — 6 files, 0 warnings, 0 waivers in rtl/ (8 testbench waivers in tb/, each with its reason); twin rejected by 3 of 3 readers for their planted codes; uart_tx driven by a flop (`scripts/reg_out_check.py`, Yosys 0.69), its twin `tx_comb.patch` rejected, 2026-12-07, cloud host, pinned tools | `make lint` | `build/reports/lint.txt` |
| Directed tests (M1) | pass — uart_sync2, uart_rst_sync, uart_baud at seed 1 on Verilator 5.050 and Icarus 13.0; Verilator seed sweeps 1 to 200 (sync2, rst_sync) and 1 to 50 (baud) all pass; `make mutants` 40 of 40 rows as expected (33 RTL mutants caught by a behaviour check, 7 planted twins), 2026-12-07 (apb_uart's whole-block rows: `make mutants` 216 of 216 rows as expected and `make sim-sweep` pass at d753c3e, 2026-12-08; T2's nine rows added: `make mutants` 225 of 225 and `make sim-sweep` pass on tree 4e659f6-dirty, 2026-12-09, development evidence, reports of tb/mutants and build/reports; `make elab` 126 runs and `make clk-check` pass, build/reports/elab.txt, clk.txt); uart_fifo added 2026-12-02 (DEPTH 4, 16, 256: seed 1 both simulators, Verilator seeds 1 to 50); uart_transmitter and uart_receiver at seed 1 on both simulators, 2026-12-07 | `make sim TEST=<t> SEED=<n> SIM=both`; `make mutants` | `build/reports/sim_<tag>.txt`, `build/reports/mutants.txt` |
| Regression | not run | `make regression` (not implemented) | |
| Formal | not run | `make formal` (not implemented) | |
| Synthesis | not run | `make synth` (not implemented) | |
| Timing | not run | — | |
| FPGA bring-up | not run | — | |

## v0.1 cut status (2026-12-11)

The local `v0.1` cut passed on tested commit `f830fdafb378b7576ef980fffbab0a56916d51c4`. It passed 59 requirement
rows with 0 problems; 58 of 126 method entries have current evidence, and the 68 remaining entries are documented
gaps in `docs/cut_gaps.md`. The 245 stamped cut reports are archived in `release/v0.1/` under D-101.

Gate 5 owner sign-off is complete based on the five selected assessment questions. Local `tx_odd_live` plant detection
is separately evidenced at `5c5fef8c8245aaf576fea1e99b4e5876429de313`; hosted D-111 planted-failure workflow validation
remains open and no hosted validation result is claimed. The v0.1 cut is local evidence and does not close D-111.

## Decisions

See `docs/decisions.md` (D-001 to D-113).

## Open decisions (mine to make)

Closed items: `docs/project_history.md` (moved 2026-12-01 to keep this always-loaded file short).

- [ ] Mutant schemata (D-110, proposed: one build per test, a run-time mutant select; amends D-099): the owner chooses
      between it and one build per row (D-099 as is) — owner, Gate 8 entry (before the v0.5 cut)
- [ ] Soft CPU running the C driver on the board — owner, revisit after v1.0
- [ ] Clock-domain crossings at v1.0 (D-051): every rule written for one clock that compares a PCLK event with a
      transmitter or receiver event in the same cycle (D-029, D-036, D-039, D-042, D-045, D-047, D-049; BAUD_PEND, CTRL,
      the INT_STATUS sets, the timeout restart) gets its v1.0 rule; owner, Gate 5 at the start of the v1.0 pass (D-087;
      structures D-084) (Gate 2 exit check, records R-02)
- [ ] Where the formal checker of D-034 is instantiated (a wrapper under formal/ reading the DUT's ports, or a bind-free
      instance in the RTL under `ifdef FORMAL`) and how it reaches internal state in formal (the simulation instance
      of D-053 reads it by hierarchical reference, D-105); owner, Gate 8 (found by the read of the audit fixes, F-06)

## Next step

v0.1: the requirement-row benches and the synthesis report with approved OI-14 limits are built, and the
v0.1 CHANGELOG is on main at d9563c6. Warm RTL CI passed there with all 225 mutant rows as expected.
Confirm the independent re-read of the item-1 ERROR fixes and the D-111 RTL planted-failure run. Resume the
owner's Gate 5 block walkthroughs when authorized and reconcile release evidence at the candidate commit.
Then run a fresh `make cut CUT=v0.1` (D-101) with owner approval. D-110 awaits the owner by Gate 8 entry.
Finished history:
`docs/project_history.md`.
