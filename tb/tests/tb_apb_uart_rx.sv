// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_rx: the whole block, apb_uart, at DEPTH 16, running run E of tb_apb_uart_bench whole (RX_FULL): the
// receiver's long stimulus that tb_apb_uart runs in part. REQ-TIM-004: back-to-back bursts of three at every promised
// rate (9600 to 230400 baud, BAUDDIV = round(100 MHz / (16 x rate))), in every format, at x = -3 % and +3 %, and at
// 230400 the first edge at every third cycle position between two ticks for 8N1 and 8E1; each byte read back from
// RXDATA with no error bit, then an empty read. REQ-FUNC-021: bursts 4.2 % (8N1) and 3.8 % (8E1) faster than the
// block's own rate at 57600, the first edge at every 4th cycle position. The checks are tb_row_chk's (reference
// receiver every cycle, driver scoreboard at every push, the RXDATA reads), as in tb_apb_uart, which describes the
// bench; the rest of run E (REQ-FUNC-010 to -012, -016, -020, REQ-ERR-011, -012) runs here too.
// Rows: REQ-FUNC-016#rx, REQ-FUNC-021, REQ-TIM-004
`timescale 1ns / 1ps
`default_nettype none

`include "tb_row_chk.svh"
`include "tb_apb_uart_bench.svh"

module tb_apb_uart_rx;
`define TB_TIMEOUT_NS 64'd1_000_000_000
`include "tb_check.svh"

  tb_apb_uart_bench #(.DEPTH(16), .RX_FULL(1'b1)) u_b16 ();

  initial begin
    tb_seed_init();                            // the seed sets run E's random bytes (rule 7)
    wait (u_b16.done);
    tb_checks = tb_checks + u_b16.n_chk;
    tb_errors = tb_errors + u_b16.n_err;
    tb_cover("run E, DEPTH 16 (cycles)", u_b16.n_cyc[4]);
    tb_finish();
  end

endmodule

`default_nettype wire
