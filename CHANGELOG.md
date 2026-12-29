<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Changelog

Each release cut (D-003) has a section "## vX.Y" written when it is cut: what it claims, each claim with its evidence
(a file in `release/vX.Y/` or a row of `docs/verification_plan.md`), and its limitations (the rows of
`docs/cut_gaps.md` for that cut). `scripts/cut_check.py --cut vX.Y` refuses a cut without its section (D-101).

## Unreleased

The v1.0 candidate sets the read-only VERSION register to 1.0 and adds a synchronized
Basys 3 switch selection for the six REQ-TIM-004 rates. Six functional captures are
recorded in `build/reports/board.txt`, bound to implementation source
`86f0c7e78ed8c033c482235dff14f024bcbe5c28` and bitstream SHA256
`2d3ffd7159fa6aa1e52d1d35e5c41c69eac1d0d4ead84d0eb6af874c707e9fcd`.

At local checkpoint `79c776a41d983b72d164abe08c11eddab403a7cb`,
`scripts/cut_check.py --cut v1.0` passed with 63 rows, 128/130 methods supported, and
zero problems. The bounded simulation sweep and integrated three-clock APB latency check
also passed there. Report stamps were preserved: the evidence checker accepts a report only
when method-specific source, configuration, tool, and output provenance matches. A documentation-
only update does not invalidate evidence whose behavioral fingerprints remain unchanged; every
candidate documentation update still requires its docs check and `cut_check` before publication. Hosted validation for the
resulting SHA, the full release cut, and owner review remain open, so this candidate entry does
not claim a release. Tier 2 openXC7 observations remain indicative and are not Vivado timing
closure.

## v1.0

Candidate scope: the requirements and methods in `docs/spec.md` and `docs/verification_plan.md`.
Claims are admitted only by the exact-SHA `release/v1.0/` manifest and reports accepted by a
passing cut. Evidence carriers retain their original commit stamps and are reused only when
their method-specific provenance matches. Any approved exclusions must be named with their
decision in `docs/cut_gaps.md`; no full passing cut or final release is claimed by this entry.

### Explicit limitations

- `REQ-NF-001 is limited by its text to v0.1 and v0.5. D-051 makes v1.0 dual-clock; the older single-clock script and review methods do not apply to v1.0, whose CDC structure and review are covered by REQ-NF-002.`
- `REQ-ERR-016 is explicitly a pre-v1.0 rule (D-057). Its rejection simulation and assertion apply only to v0.1/v0.5; v1.0 stores legal LOOPBACK writes under REQ-FUNC-014. No v1.0 rejection pass is claimed.`
- `REQ-FUNC-002: D-114 supersedes D-036 for v1.0 RX FIFO crossings. A same-physical-interval PCLK read and UART-domain push does not guarantee admission while the UART-local full flag remains set; this cut makes no v1.0 simulation or SVA claim for the older same-domain full-pop exception. Cross-domain FIFO order and full/drop behavior remain covered by the current REQ-IF-005 and REQ-NF-002 evidence.`
- `REQ-NF-003: no target-valid XC7A35T place-and-route timing-closure claim is made. The owner accepted the documented Tier 1/2 release basis under D-035; resource synthesis and functional board capture do not prove 100 MHz timing closure. Vivado/Tier 3 evidence remains unavailable.`

The exact-SHA v1.0 cut remains the release authority. Its report archive must contain current
simulation, assertion, formal, board, review, synthesis, lint and mutant evidence; this
candidate section alone is not a completion claim.

## v0.5

Published from tested source [`997b7f672cf346445560dc1580f49c91a7038321`](https://github.com/murugan-15/APB_UART_subsystem/tree/v0.5).
The [release](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v0.5) provides the cut and hosted evidence;
the 260 stamped reports were committed separately at local commit `62883a35274020843862817a1e162133722514b3`.
The clean cut passed 59 requirement rows, 112/126 methods, and 0 problems.
The approved D-097 raw score is 92/99 behavioral detections; historical production-row binding remains unresolved.

## v0.1

Stage 1 of D-003: the APB UART block, `rtl/apb_uart.sv` with the modules it instantiates (`uart_regs`, `uart_fifo`,
`uart_transmitter`, `uart_receiver`, `uart_baud`, `uart_sync2`, `uart_rst_sync`), on one clock, `pclk` (D-051), with the
FIFO depth `DEPTH` and the address width `ADDR_W` as parameters. VERSION reads 0.1 (D-104). The cut claims only the
simulation and script methods of the rows of `docs/spec.md` marked v0.1, the two methods v0.1 defines (D-101), and only
where `scripts/cut_check.py --cut v0.1` found current, passing evidence at the cut commit. `make cut CUT=v0.1` reruns
every check at that commit, never reusing a result, and copies the reports it stamped with that commit and the pinned
tool versions (conventions section 1.1, rule 22) to `release/v0.1/`; each claim below names its report there. A row's
verify cell, which its evidence must meet whole, is the one in `docs/spec.md` and the traceability matrix
(`docs/verification_plan.md` section 3).

### Claims

- `tb_apb_uart` on Verilator and Icarus (`release/v0.1/sim_apb_uart.txt`, `release/v0.1/sim_apb_uart_icarus.txt`), the
  sim method of REQ-IF-001, REQ-IF-002, REQ-IF-003, REQ-IF-004, REQ-IF-005, REQ-IF-006, REQ-IF-007, REQ-IF-008,
  REQ-IF-009, REQ-IF-011, REQ-IF-012, REQ-IF-013, REQ-FUNC-001, REQ-FUNC-002, REQ-FUNC-003, REQ-FUNC-004, REQ-FUNC-005,
  REQ-FUNC-006, REQ-FUNC-007, REQ-FUNC-008, REQ-FUNC-009, REQ-FUNC-010, REQ-FUNC-011, REQ-FUNC-012, REQ-FUNC-013,
  REQ-FUNC-015, REQ-FUNC-017, REQ-FUNC-018, REQ-FUNC-019, REQ-FUNC-020, REQ-FUNC-023, REQ-ERR-001, REQ-ERR-002,
  REQ-ERR-003, REQ-ERR-004, REQ-ERR-005, REQ-ERR-006, REQ-ERR-007, REQ-ERR-008, REQ-ERR-009, REQ-ERR-010, REQ-ERR-011,
  REQ-ERR-012, REQ-ERR-013, REQ-ERR-014, REQ-ERR-015, REQ-ERR-016, REQ-TIM-001, REQ-TIM-002, REQ-TIM-003 and
  REQ-RST-001; and the transmit part of REQ-FUNC-016 and the unmapped-offset part of REQ-PAR-002.
- `tb_apb_uart_rx` on Verilator and Icarus (`release/v0.1/sim_apb_uart_rx.txt`, `release/v0.1/sim_apb_uart_rx_icarus.txt`),
  the sim method of REQ-FUNC-021 and REQ-TIM-004, and the receive part of REQ-FUNC-016.
- `make elab` (`release/v0.1/elab.txt`), the sim method of REQ-PAR-001, the elaboration part of REQ-PAR-002, and the
  elaboration half of the script method of REQ-NF-004, whose lint half is `make lint` (`release/v0.1/lint.txt`).
- `make clk-check` (`release/v0.1/clk.txt`), the script method of REQ-NF-001.
- `make synth` (`release/v0.1/synth.txt`), the Tier 1 resource report (the "Yosys resource report" of the v0.1 contents,
  PLANS.md section 3; no requirement row names it, so it carries no row tag): Yosys 0.69 `synth_xilinx -top apb_uart
  -family xc7 -flatten` at DEPTH 16 and DEPTH 256, stamped with the commit, the tool version and a hash of its inputs.
  Measured at the cut commit and within the approved OI-14 limits (`scripts/synth_limits.json`; the owner, 2026-12-09):
  total LUT <= 300 and FF <= 190 at DEPTH 16, total LUT <= 450 and FF <= 210 at DEPTH 256, where total LUT is the logic
  LUTs plus INV plus four LUT6 per RAM32M or RAM64M (UG953). Both FIFOs map to distributed RAM (RAM32M at DEPTH 16, RAM64M
  at DEPTH 256), with no block RAM, no latch, no unmapped cell and no warning but the one allowed (D-072). The report
  checks itself first (25 planted errors on fixture statistics) and refuses its twin `tb/mutants/fifo_flops.patch`.
- REQ-FUNC-016 sim and REQ-PAR-002 sim are each met only by both of their parts together (the `SPLIT` table of
  `scripts/cut_check.py`).
- Behind every claim: each row of `tb/mutants/mutants.txt` gave its expected outcome (`release/v0.1/mutants.txt`), and
  the block tests and `tb_apb_uart_legal`, which carry no row, ran on both simulators (`release/v0.1/sim_<test>.txt`).

### Gaps

Methods the rows name and v0.1 does not define, each with the gate that evidences it (`docs/cut_gaps.md`, generated from
`docs/spec.md` by `scripts/cut_gaps.py`). Nothing here is claimed.

- assertion, Gate 8 (a defining method from v0.5): REQ-IF-001, REQ-IF-002, REQ-IF-003, REQ-IF-004, REQ-IF-005,
  REQ-IF-006, REQ-IF-007, REQ-IF-008, REQ-IF-009, REQ-IF-010, REQ-IF-011, REQ-IF-012, REQ-IF-013, REQ-FUNC-001,
  REQ-FUNC-002, REQ-FUNC-003, REQ-FUNC-004, REQ-FUNC-005, REQ-FUNC-006, REQ-FUNC-007, REQ-FUNC-008, REQ-FUNC-009,
  REQ-FUNC-010, REQ-FUNC-011, REQ-FUNC-012, REQ-FUNC-013, REQ-FUNC-015, REQ-FUNC-016, REQ-FUNC-017, REQ-FUNC-018,
  REQ-FUNC-019, REQ-FUNC-020, REQ-FUNC-021, REQ-FUNC-023, REQ-ERR-001, REQ-ERR-002, REQ-ERR-003, REQ-ERR-004,
  REQ-ERR-005, REQ-ERR-006, REQ-ERR-007, REQ-ERR-008, REQ-ERR-009, REQ-ERR-010, REQ-ERR-011, REQ-ERR-012, REQ-ERR-013,
  REQ-ERR-014, REQ-ERR-015, REQ-ERR-016, REQ-TIM-001, REQ-TIM-002, REQ-TIM-003, REQ-RST-001.
- formal, Gate 8 (proved only by a passing prove run, conventions rule 13): REQ-IF-001, REQ-IF-010, REQ-IF-012,
  REQ-FUNC-004, REQ-FUNC-007, REQ-ERR-007, REQ-TIM-003, REQ-RST-001.
- board, Gate 10 (the Basys 3 line captured and decoded by sigrok-cli, D-035): REQ-FUNC-015, REQ-FUNC-016, REQ-TIM-004.
- review, Gate 11 (the readiness review): REQ-PAR-001, REQ-PAR-002, REQ-NF-001.
- REQ-IF-010 names only assertion and formal, so v0.1 claims nothing for it.

### Limitations

Each is met by the cell of its row and stated so that the cut claims no more than was run (`docs/cut_gaps.md`).

- REQ-PAR-001 (DEPTH): every legal DEPTH (4 to 256) elaborates on Verilator, Icarus and Yosys (`make elab`); the whole
  block runs every run of `tb_apb_uart` at DEPTH 4 and 16, and only the lite run (reset, first reads, VERSION) at 8, 32,
  64, 128 (`tb_apb_uart_legal`) and 256 (`tb_apb_uart`, with the unmapped-offset sweep); the FIFO alone runs at 4, 16
  and 256 (`tb_uart_fifo`). Reports: `release/v0.1/elab.txt`, `release/v0.1/sim_apb_uart.txt`,
  `release/v0.1/sim_apb_uart_legal.txt`, `release/v0.1/sim_uart_fifo.txt` and their Icarus twins.
- REQ-PAR-002 (ADDR_W): every legal ADDR_W (5 to 32) elaborates on the three tools (`make elab`); simulation runs at 5
  (the whole block, lite run with the unmapped-offset sweep), 12 (the whole block, every run) and 32 (uart_regs alone,
  `tb_uart_regs`). ADDR_W 6 to 11 and 13 to 31 are elaborated, not simulated. Reports: `release/v0.1/elab.txt`,
  `release/v0.1/sim_apb_uart.txt`, `release/v0.1/sim_uart_regs.txt` and their Icarus twins.
- REQ-NF-001 and REQ-NF-004: the clock check, the latch check and the elaboration half run by `make clk-check`, `make
  lint`, `make elab` and `make cut` on the pinned tools; they are not claimed as CI evidence (the RTL workflow of D-111
  is not part of the cut's evidence, D-101, and the light CI of D-015 runs no EDA tool). Reports:
  `release/v0.1/clk.txt`, `release/v0.1/lint.txt`, `release/v0.1/elab.txt`.

### Not claimed

- No timing, place-and-route, device-fit or Vivado result and no utilisation percentage (Gate 10; tiers of D-002 and
  D-035): the `make synth` counts are Yosys estimates on a cell library, not a fit to the XC7A35T.
- No clock-domain crossing: v0.1 has one clock; the UART clock, the asynchronous FIFOs and their review come with the
  v1.0 pass (D-051, D-054).
- No coverage figure and no seeded regression (Gate 7): the directed tests run at the seed of `make cut` (`SEED`,
  default 1).
- No GitHub Actions run is evidence for a row (D-101, D-111).
