// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart: the whole block, apb_uart, replaying the cycle model's runs A and B (D-094) at DEPTH 4 and 16, one bench
// per DEPTH side by side. `make sim TEST=apb_uart` first writes the vectors (python3 scripts/apb_slave_model.py
// --export build/vectors): one line per PCLK cycle with the inputs and the pins the model expects in that cycle.
// Each run starts from a reset: presetn low, then released; the first vector is applied in the first cycle whose
// rising edge the block counts (the synchronized reset is high, D-098). Inputs change 1 ns after a rising edge; the
// pins are compared at the falling edge: pready, pslverr, prdata, irq every cycle, uart_tx in run B.
// Run A is the model's strobe mode: the transmitter's pop and the receiver's push and entry are stimulus and both
// state machines stay in IDLE. The bench forces those nets (the top's and the engines' own port nets, so the RX timeout
// count sees the forced push, D-107) and TX_DONE to 0, by hierarchical reference (D-105; force on such a net: p30);
// uart_tx is not compared in run A (the real transmitter runs on the forced pops). Run B is line mode: every input is
// a pin (APB and uart_rx), nothing is forced.
// The independent checks of each block are its own test's reference (tb_uart_*); this bench adds the cycle-exact
// compare of the whole block with the model. One module per bench (tb_apb_uart_bench), so the hierarchical references
// start from a module that holds the DUT (Verilator 5.050 does not resolve them from inside a generate scope); the
// top sums the benches' check and failure counts into its verdict.
// Row checkers (D-094): each bench also holds tb_row_chk (tb/common/tb_row_chk.svh), the checks written from the
// verify cells, and runs run C (tb/common/tb_apb_uart_run_c.svh), line mode with the stimulus their covers need, and
// run D (tb/common/tb_apb_uart_run_d.svh), the same-cycle corners of the FUNC rows' covers, and run E
// (tb/common/tb_apb_uart_run_e.svh), the receiver's stimulus (FUNC-b) checked by tb_row_chk's reference receiver and
// driver scoreboard, short here; its whole form, which REQ-FUNC-021 and REQ-TIM-004 need, is test apb_uart_rx; and
// run F (tb/common/tb_apb_uart_run_f.svh), the ERR and TIM rows' stimulus, run first, with its 65535-divisor tail last.
// run G (tb/common/tb_apb_uart_run_g.svh), REQ-RST-001's stimulus: resets in every state its cell names. A third bench,
// DEPTH 256 at ADDR_W 5, runs run_lite alone: REQ-FUNC-023's VERSION reads at the third DEPTH of its cell and
// REQ-PAR-002's sweep of the 32-byte window (no vectors: the model's runs are at DEPTH 4 and 16).
// Rows: REQ-IF-001, REQ-IF-002, REQ-IF-003, REQ-IF-004, REQ-IF-005, REQ-IF-006, REQ-IF-007, REQ-IF-008, REQ-IF-009,
// Rows: REQ-IF-011, REQ-IF-012, REQ-IF-013
// Rows: REQ-FUNC-001, REQ-FUNC-002, REQ-FUNC-003, REQ-FUNC-004, REQ-FUNC-005, REQ-FUNC-006, REQ-FUNC-007,
// Rows: REQ-FUNC-008, REQ-FUNC-009, REQ-FUNC-013, REQ-FUNC-014, REQ-FUNC-017, REQ-FUNC-018, REQ-FUNC-019,
// Rows: REQ-FUNC-022
// Rows: REQ-FUNC-010, REQ-FUNC-011, REQ-FUNC-012, REQ-FUNC-015, REQ-FUNC-016#tx, REQ-FUNC-020, REQ-ERR-011, REQ-ERR-012
// Rows: REQ-ERR-001, REQ-ERR-002, REQ-ERR-003, REQ-ERR-004, REQ-ERR-005, REQ-ERR-006, REQ-ERR-007, REQ-ERR-008,
// Rows: REQ-ERR-009, REQ-ERR-010, REQ-ERR-013, REQ-ERR-014, REQ-ERR-015
// Rows: REQ-TIM-001, REQ-TIM-002, REQ-TIM-003
// Rows: REQ-RST-001, REQ-FUNC-023, REQ-PAR-002#offsets
`timescale 1ns / 1ps
`default_nettype none

`include "tb_row_chk.svh"
`include "tb_apb_uart_bench.svh"

module tb_apb_uart;
`define TB_TIMEOUT_NS 64'd100_000_000
`include "tb_check.svh"

  tb_apb_uart_bench #(.DEPTH(4))  u_b4 ();
  tb_apb_uart_bench #(.DEPTH(16)) u_b16 ();
  tb_apb_uart_bench #(.DEPTH(256), .ADDR_W(5), .LITE(1'b1)) u_b256 ();   // REQ-FUNC-023, REQ-PAR-002 (run_lite)

  initial begin
    tb_seed_init();                            // no random stimulus: the seed is printed only (rule 7)
    wait (u_b4.done && u_b16.done && u_b256.done);
    tb_checks = tb_checks + u_b4.n_chk + u_b16.n_chk + u_b256.n_chk;
    tb_errors = tb_errors + u_b4.n_err + u_b16.n_err + u_b256.n_err;
    tb_cover("run A replayed, DEPTH 4 (cycles)", u_b4.n_cyc[0]);
    tb_cover("run B replayed, DEPTH 4 (cycles)", u_b4.n_cyc[1]);
    tb_cover("run A replayed, DEPTH 16 (cycles)", u_b16.n_cyc[0]);
    tb_cover("run B replayed, DEPTH 16 (cycles)", u_b16.n_cyc[1]);
    tb_finish();
  end

endmodule

`default_nettype wire
