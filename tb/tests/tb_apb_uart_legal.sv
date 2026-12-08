// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_legal: the whole block, apb_uart, at the legal DEPTHs that tb_apb_uart does not run (8, 32, 64 and 128; it
// runs 4, 16 and 256), one lite bench each (tb/common/tb_apb_uart_run_g.svh, run_lite): a reset, the first reads of the
// registers, and VERSION read and written, by tb_row_chk's checks (REQ-FUNC-023: VERSION in each build; REQ-RST-001's
// reset values and first-cycle pins; REQ-IF-011's read-back). With the elaboration sweep of every legal DEPTH and
// ADDR_W (scripts/elab_check.py) and the three DEPTHs of tb_apb_uart this is Gate 6's "every legal DEPTH elaborates and
// passes" for REQ-PAR-001. ADDR_W stays 12 here: ADDR_W 5 is the lite bench of tb_apb_uart, 12 and 32 are tb_uart_regs'.
// It carries no row tag: it is part of the evidence for REQ-PAR-001 and REQ-FUNC-023, never the whole cell (I1-301), so
// cut_check takes REQ-PAR-001 from `make elab` and REQ-FUNC-023 from tb_apb_uart.
`timescale 1ns / 1ps
`default_nettype none

`include "tb_row_chk.svh"
`include "tb_apb_uart_bench.svh"

module tb_apb_uart_legal;
`define TB_TIMEOUT_NS 64'd10_000_000
`include "tb_check.svh"

  tb_apb_uart_bench #(.DEPTH(8),   .LITE(1'b1)) u_b8 ();
  tb_apb_uart_bench #(.DEPTH(32),  .LITE(1'b1)) u_b32 ();
  tb_apb_uart_bench #(.DEPTH(64),  .LITE(1'b1)) u_b64 ();
  tb_apb_uart_bench #(.DEPTH(128), .LITE(1'b1)) u_b128 ();

  initial begin
    tb_seed_init();                            // no random stimulus: the seed is printed only (rule 7)
    wait (u_b8.done && u_b32.done && u_b64.done && u_b128.done);
    tb_checks = tb_checks + u_b8.n_chk + u_b32.n_chk + u_b64.n_chk + u_b128.n_chk;
    tb_errors = tb_errors + u_b8.n_err + u_b32.n_err + u_b64.n_err + u_b128.n_err;
    tb_finish();
  end

endmodule

`default_nettype wire
