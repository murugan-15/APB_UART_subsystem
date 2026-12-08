<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Cut gaps

The requirement methods a release cut states as not yet evidenced, instead of claiming them (D-101). `scripts/cut_check.py`
refuses a cut whose rows of that cut have a required method with neither current evidence nor a row here, and a row
here whose gate is one the cut must close (v0.1: Gate 6, v0.5: Gate 8, v1.0: Gate 11). Generated from `docs/spec.md` by
`python3 scripts/cut_gaps.py --cut <cut>` (`make check-docs` refuses a stale file): one row per method of a row of the
cut that the cut does not define, its gate and reason fixed per method in the script; read by a second reader when the
cut is prepared, and listed in the cut's CHANGELOG limitations.

Cut: v0.1

| Row | Method | Gate | Owner | Reason |
|---|---|---|---|---|
| REQ-IF-001 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-001 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-IF-002 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-003 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-004 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-005 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-006 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-007 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-008 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-009 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-010 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-010 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-IF-011 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-012 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-IF-012 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-IF-013 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-001 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-002 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-003 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-004 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-004 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-FUNC-005 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-006 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-007 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-007 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-FUNC-008 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-009 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-010 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-011 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-012 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-013 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-015 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-015 | board | 10 | owner | the cell's run on the Basys 3, the line captured and decoded by sigrok-cli (Tier 2, D-035) |
| REQ-FUNC-016 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-016 | board | 10 | owner | the cell's run on the Basys 3, the line captured and decoded by sigrok-cli (Tier 2, D-035) |
| REQ-FUNC-017 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-018 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-019 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-020 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-021 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-FUNC-023 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-001 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-002 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-003 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-004 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-005 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-006 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-007 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-007 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-ERR-008 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-009 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-010 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-011 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-012 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-013 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-014 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-015 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-ERR-016 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-TIM-001 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-TIM-002 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-TIM-003 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-TIM-003 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-TIM-004 | board | 10 | owner | the cell's run on the Basys 3, the line captured and decoded by sigrok-cli (Tier 2, D-035) |
| REQ-RST-001 | assertion | 8 | owner | the cell's concurrent SVA on Verilator with its must-fail twin; a defining method from v0.5 (D-101) |
| REQ-RST-001 | formal | 8 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-PAR-001 | review | 11 | owner | the cell's written review by a second reader (D-015), in the readiness review (docs/design_review.md) |
| REQ-PAR-002 | review | 11 | owner | the cell's written review by a second reader (D-015), in the readiness review (docs/design_review.md) |
| REQ-NF-001 | review | 11 | owner | the cell's written review by a second reader (D-015), in the readiness review (docs/design_review.md) |

## Limitations

Each is met by the cell of its row and stated so that the cut claims no more than was run.

- REQ-PAR-001 (DEPTH): every legal DEPTH (4 to 256) elaborates on Verilator, Icarus and Yosys (`make elab`); the whole block runs every run of `tb_apb_uart` at DEPTH 4 and 16, and only the lite run (reset, first reads, VERSION) at 8, 32, 64, 128 (`tb_apb_uart_legal`) and 256 (`tb_apb_uart`, with the unmapped-offset sweep); the FIFO alone runs at 4, 16 and 256 (`tb_uart_fifo`).
- REQ-PAR-002 (ADDR_W): every legal ADDR_W (5 to 32) elaborates on the three tools (`make elab`); simulation runs at 5 (the whole block, lite run with the unmapped-offset sweep), 12 (the whole block, every run) and 32 (uart_regs alone, `tb_uart_regs`). ADDR_W 6 to 11 and 13 to 31 are elaborated, not simulated.
- REQ-NF-001 and REQ-NF-004: the clock check, the latch check and the elaboration half run by `make clk-check`, `make lint`, `make elab` and `make cut` on the pinned tools; they are not claimed as CI evidence (the RTL workflow of D-111 is not part of the cut's evidence, D-101, and the light CI of D-015 runs no EDA tool).
