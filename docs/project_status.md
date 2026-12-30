# Project Status

Read at the start of every session; updated at the end of every session.

```text
Project:            APB UART
Current phase/gate: v1.0 release published; documented scope limits and separate package follow-ups remain
Target release cut: v1.0, staged v0.1 → v0.5 → v1.0 (D-003)
Active milestone:   Maintain the published release records and track separate package follow-ups
Last updated:       2026-12-30
```

## Gate checklist

| Phase | Status (done / in progress / not started / N/A / not run) | Evidence or reason |
|---|---|---|
| 0 Inspect & bound | done (2026-10-10, rebuilt same day) | Toolchain baseline M0: `make probe` matches `tb/probes/expected.txt`; release cut D-003. See `docs/project_history.md`. |
| 1 Learn | done (2026-11-27) | `docs/context_note.md` (fresh read: 1 error, fixed; acceptance read: 0 content errors); exit checks: guide check and self-test pass, check_quality_plan and `make check-docs` pass, rule audit of 45 boxes (`rule_audit.py` 100 of 100 checks; the guide, `rule_audit.py` and check_quality_plan are in the private repository), errata trend recorded; three weighted acceptance samples (1, 3, 1 content errors, all fixed); closed on measured error rates with the study guide frozen (D-022) |
| 2 Requirements | done (2026-11-30) | `docs/spec.md`: 54 rows, second read 0 ERROR (private spec_read.md); input: `docs/uart_spec_seed.md`, `docs/context_note.md`; entry: the check_docs basis and layout rule (D-021, D-023; check 8, done 2026-11-27) and the guide-freeze rule in the private guide_check.py (D-022; done 2026-11-27); revisit items are asked only where a decision depends on them (sprint cut, 2026-11-27) |
| 3 Architecture | done (2026-12-01, approved by the owner) | `docs/architecture.md`, `docs/register_map.md` (from `rdl/uart_regs.rdl`, D-071), D-071 to D-093 in four decision sets; every second-read chain closed at 0 ERROR (private set2_read, d078_read, set3_read, set3_fix_read, set4_read, set4_fix_read); model 88 of 88 planted bugs over 57 rows; verify record 61 rows agreed; checkpoint graded (private learning_log) |
| 4 Verification plan | done (2026-12-01, approved by the owner) | `docs/verification_plan.md`, generated from the verify record by the private `verification_plan.py` (refuses a stale plan); second read 0 ERROR, 16 WARN, 6 NOTE; owner decisions for VP-01 to VP-07 are recorded. VP-04 remains open for Gate 10 tool pins and probes. Vector replay is recorded as D-094. |
| 5 Stage 1 RTL | done (v0.1 cut passed and published 2026-12-12) | The tested v0.1 cut passed 59 requirement rows with 0 problems; see the v0.1 cut status below. |
| 6 Stage 2 RTL | done (v0.1 cut passed 2026-12-11) | The tested v0.1 cut passed 59 requirement rows with 0 problems; see the v0.1 cut status below. |
| 7 Stage 3 verification | done for v0.5 (2026-12-16) | The v0.5 clean cut passed 59 rows, 112/126 methods, and 0 problems; see the release status below. |
| 8 Assertions & formal | done for v0.5 (2026-12-16) | The clean cut passed 62 assertion properties, 13 IF assertions, and the required formal jobs and controls; see the release evidence. |
| 5-8 v1.0 pass (D-054) | done | Hosted `full.yml` run 52580720567 passed on source SHA `2606523b7ce31e42e20778213fe47a4428c6264c`; external-evidence preflight 15/15, cut 63 rows, 128/130 methods supported, 0 problems. The v1.0 report manifest is published with the release. |
| 9 Automation & CI | in progress | Hosted full workflow run 52580720567 passed at `2606523b7ce31e42e20778213fe47a4428c6264c`. Earlier `checks`/`rtl` runs and remaining GHCR/Codespaces or planted-failure items are separate evidence and remain as recorded below; the full-cut pass does not imply those unrelated items ran. |
| 10 Synth / timing / CDC / FPGA | done at approved Tier 1/2 scope | Six REQ-TIM-004 functional captures are recorded in `release/v1.0/board.txt`, bound to implementation source `86f0c7e78ed8c033c482235dff14f024bcbe5c28` and bitstream SHA256 `2d3ffd7159fa6aa1e52d1d35e5c41c69eac1d0d4ead84d0eb6af874c707e9fcd`. OpenXC7 timing is indicative only; D-035 excludes target-valid timing closure. |
| 11 Readiness review | done for v1.0 publication | Second-reader evidence is included in the passing cut. The owner authorized publication; GitHub Release `v1.0` is published at the exact tested source SHA. The separate IP-package checklist below remains not run. |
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
| 7 | Reproducible regression with seeds and coverage | `scripts/regression.py`; Verilator `--coverage` with lcov HTML (p17); functional APB register/direction covergroup (p26); simulation sweep and seeded benches | `make regression` passed on the dirty `961810e` worktree (2026-12-29). It reused all 20 matching directed Verilator/Icarus reports and the seed-1 baselines; seeds 1/2/3 passed on the four seeded benches. The default coverage stage uses supported unit benches plus the integrated APB top; APB unit benches remain covered by the assertion-enabled sweep because Verilator 5.050 has an internal error combining their SVA with coverage instrumentation. RTL line coverage: 96.0%; APB functional bins: 9/9. Evidence: `build/reports/regression.txt` and `build/reports/regression/`. This dirty-tree run is not final-SHA release evidence. Formal, mutation and UVM targets remain separate. |
| 8 | Formal jobs per block | SymbiYosys (`formal/`); eqy for equivalence (p18) | The generic `make formal` wrapper is not implemented. v1.0 proofs ran through `make v1-formal COMMIT=<sha>` and the APB/FIFO component runners; see `build/reports/v1_formal.txt`, `apb_formal.txt`, and `fifo_formal.txt`. This does not claim the planned EQY equivalence flow. |
| 9 | CI anyone can run (D-010): pinned tool image, all checks on push, Codespaces | GitHub Actions (`.github/workflows/`), GHCR image from `scripts/install_toolchain.sh`, `.devcontainer/` | Hosted full run 52580720567 passed at `2606523b7ce31e42e20778213fe47a4428c6264c`. GHCR/Codespaces and any separately scoped planted-failure work remain distinct from this release-cut result. Earlier D-113 and D-111 runs are historical evidence. |
| 10 | Resource, timing, bring-up evidence; written CDC review | Yosys `synth_xilinx`, openXC7, Vivado (D-002); `sigrok-cli` | Six functional captures pass at the source and bitstream identities above. The approved Tier 1/2 limitation remains: openXC7 timing is indicative, not target-valid timing closure. |
| 11 | Release-ready IP package | FuseSoC `.core`, `README.md`, `CHANGELOG.md`, `LICENSE` (added, D-009), datasheet, `sw/` header and driver, version tags | GitHub release and evidence archive are published. FuseSoC `.core`, datasheet, and software-driver checks remain not run; this separate package checklist is not represented as passed by the v1.0 cut. |

## Check results (historical baselines)

This table retains earlier project evidence and is not the current v1.0 qualification. Current v1.0 status is in the Gate checklist above; method-specific provenance preserves report stamps while checking relevant source, configuration, tools, and outputs. The published v1.0 manifest records the tested source SHA and evidence fingerprints.

| Check | Status | Command | Evidence |
|---|---|---|---|
| Probes | pass — matches baseline (59 PASS / 22 FAIL known tool limits / 0 UNAVAIL over 81 checks), 2026-12-07, cloud host, after p30 (force on a sub-instance's net for the M1.6 replay; its one FAIL is Icarus's refusal of force in a task) | `make probe` | `build/probe/results.txt`; baseline `tb/probes/expected.txt` (re-accepted 2026-11-15, D-011 to D-013); summary in `conventions.md` §2 |
| Probes, original Mac suite | pass — matches its baseline (26 PASS / 8 FAIL / 1 UNAVAILABLE), 2026-11-15, cloud host | `make probe-mac` | `build/reports/probes_mac.txt`; `tb/probes/mac_suite/README.md` |
| License headers | pass — every file, 2026-11-15 | `make license` | `reuse lint` output; `REUSE.toml` (D-014) |
| Documents agree with each other and the repository | pass (2026-12-07), self-test 50 of 50 (check 8, the spec basis rule of D-021 and the layout of D-023, added 2026-11-27 and shown failing on 31 planted errors in a fixture, whose correct form must pass; check 9, every open item names its decider and gate, added 2026-11-30 with 2 planted errors; the script method of D-067 added 2026-11-30 with 1), 2026-11-30 | `make check-docs` | `scripts/check_docs.py` output |
| Lint | pass — 6 files, 0 warnings, 0 waivers in rtl/ (8 testbench waivers in tb/, each with its reason); twin rejected by 3 of 3 readers for their planted codes; uart_tx driven by a flop (`scripts/reg_out_check.py`, Yosys 0.69), its twin `tx_comb.patch` rejected, 2026-12-07, cloud host, pinned tools | `make lint` | `build/reports/lint.txt` |
| Directed tests (M1) | pass — uart_sync2, uart_rst_sync, uart_baud at seed 1 on Verilator 5.050 and Icarus 13.0; Verilator seed sweeps 1 to 200 (sync2, rst_sync) and 1 to 50 (baud) all pass; `make mutants` 40 of 40 rows as expected (33 RTL mutants caught by a behaviour check, 7 planted twins), 2026-12-07 (apb_uart's whole-block rows: `make mutants` 216 of 216 rows as expected and `make sim-sweep` pass at d753c3e, 2026-12-08; T2's nine rows added: `make mutants` 225 of 225 and `make sim-sweep` pass on tree 4e659f6-dirty, 2026-12-09, development evidence, reports of tb/mutants and build/reports; `make elab` 126 runs and `make clk-check` pass, build/reports/elab.txt, clk.txt); uart_fifo added 2026-12-02 (DEPTH 4, 16, 256: seed 1 both simulators, Verilator seeds 1 to 50); uart_transmitter and uart_receiver at seed 1 on both simulators, 2026-12-07 | `make sim TEST=<t> SEED=<n> SIM=both`; `make mutants` | `build/reports/sim_<tag>.txt`, `build/reports/mutants.txt` |
| Regression | historical development evidence only: the sweep/seed matrix and coverage run were executed on a dirty worktree based on `961810e`, not on the current candidate. The current checkpoint has a passing bounded simulation sweep and integrated APB latency check; no exact-current-SHA combined coverage report is claimed. | `make regression`; `make regression REGRESSION_ARGS="--selftest"` | Historical: `build/reports/regression.txt` and `build/reports/regression/`; current targeted evidence is described above. |
| Formal | generic wrapper not implemented; v1.0 requirement/component proofs ran through dedicated targets | `make formal` (not implemented) | `build/reports/v1_formal.txt`, `apb_formal.txt`, and `fifo_formal.txt`; reports retain their source stamps and are checked by method-specific provenance. |
| Synthesis | pass — Yosys 0.72+2, v1.0 ceilings D-117, DEPTH 16/256; FIFO-in-flops plant refused | `make synth` | `build/reports/synth.txt`; input digest in report |
| Timing | fail — openXC7 board route reports hold/min-time violations; setup Fmax alone is not closure | `make board-route` | `build/reports/board_route.txt`, `build/board/pnr.log`, `build/board/holdfix.log`; see blocker review |
| FPGA bring-up | partial — the prior fixed-rate `c28cffa` image passed a 115200 capture; six-rate captures were later recorded for the v1.0 candidate (see Gate 10 above) | approved SRAM-only flow plus serial capture | `build/reports/board.txt`; `docs/v1_0_evidence/hardware_capture_procedure_20261224.md` |

## v0.1 cut status (2026-12-11)

The local `v0.1` cut passed on tested commit `f830fdafb378b7576ef980fffbab0a56916d51c4`. It passed 59 requirement
rows with 0 problems; 58 of 126 method entries have current evidence, and the 68 remaining entries are documented
gaps in `docs/cut_gaps.md`. The 245 stamped cut reports are archived in `release/v0.1/` under D-101.

Gate 5 owner sign-off is complete based on the five selected assessment questions. Local `tx_odd_live` plant detection
is separately evidenced at `5c5fef8c8245aaf576fea1e99b4e5876429de313`; hosted D-111 planted-failure workflow validation
remains open and no hosted validation result is claimed. The v0.1 cut is local evidence and does not close D-111.

## Decisions

See `docs/decisions.md` (D-001 to D-118).

## Open decisions (mine to make)

Closed items: `docs/project_history.md` (moved 2026-12-01 to keep this always-loaded file short).

- [ ] Soft CPU running the C driver on the board — owner, revisit after v1.0
- [ ] Clock-domain crossings at v1.0 (D-051): every rule written for one clock that compares a PCLK event with a
      transmitter or receiver event in the same cycle (D-029, D-036, D-039, D-042, D-045, D-047, D-049; BAUD_PEND, CTRL,
      the INT_STATUS sets, the timeout restart) gets its v1.0 rule; owner, Gate 5 at the start of the v1.0 pass (D-087;
      structures D-084) (Gate 2 exit check, records R-02)

D-034's formal wrapper and D-110's per-row builds were approved for v0.5 before the cut; see the private decision record.

## Published release status

The v0.1 release is published at the tested source tag [`v0.1`](https://github.com/murugan-15/APB_UART_subsystem/tree/v0.1)
(`f830fdafb378b7576ef980fffbab0a56916d51c4); see the [GitHub Release](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v0.1)
and the [245-report archive](https://github.com/murugan-15/APB_UART_subsystem/tree/2b291a599210f982076fd4c2b58dfe7a4bc6fb38/release/v0.1). Its attached
[`v0.1-cut-evidence-f830fda.zip`](https://github.com/murugan-15/APB_UART_subsystem/releases/download/v0.1/v0.1-cut-evidence-f830fda.zip)
has SHA256 `213ca2850048fbcc060d99bba26c522101cf182140ac8186bf76a18174577aa0`.
The [v0.5 release](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v0.5) is published at tested
source tag `997b7f672cf346445560dc1580f49c91a7038321`. Its clean cut passed 59 requirement rows with
112/126 method entries supported by current evidence and 0 problems. The separately committed
260-report archive at local commit `62883a35274020843862817a1e162133722514b3` is stamped with that source.
The release has cut, hosted RTL, and hosted full evidence assets. The cut-evidence asset SHA256 is
`e62d7a3e5857bdc4b8d1addb8a578d5945d17e295e26a83385f897266f3f900e`.
D-097's approved raw score is 92/99 behavioral detections, with the no-op counted separately;
historical production-row binding remains unresolved.

The [v1.0 release](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v1.0) is published from
tested source SHA `2606523b7ce31e42e20778213fe47a4428c6264c`. Hosted full run
[52580720567](https://github.com/murugan-15/APB_UART_subsystem/actions/runs/52580720567) passed; the cut
reported 63 requirement rows, 128/130 supported methods, and 0 problems. The release asset
[`v1.0-cut-evidence-2606523.zip`](https://github.com/murugan-15/APB_UART_subsystem/releases/download/v1.0/v1.0-cut-evidence-2606523.zip)
contains the report manifest and carriers; SHA256 `5256fbb7249c02cd3ddbe238bd94669db3379f01c2f5a54623bd7f78e2b30fb5`.
The release's accepted exclusions and limits remain in `docs/cut_gaps.md`;
publication does not claim target-valid XC7A35T timing closure or the excluded RX FIFO same-domain exception.
