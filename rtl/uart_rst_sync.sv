// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_rst_sync: reset synchronizer, one per clock domain (D-001, D-080).
// Domain: clk. arst_n is the presetn pin, asynchronous to clk. rst_n asserts (0) at once when
// arst_n falls, with or without a running clock, and deasserts at the second rising clk edge
// that samples arst_n high: presetn rising at edge 0 (first sampled high at edge 1) releases the
// domain after edge 2 (D-098, scripts/reset_release.py). Both flops reset to the asserted state
// (D-093). No parameters.
`default_nettype none

module uart_rst_sync (
  input  logic clk,
  input  logic arst_n,   // presetn: asynchronous, active low
  output logic rst_n     // the domain's reset: asynchronous assertion, synchronous deassertion
);

  logic meta_q;   // first flop: samples the constant 1 once arst_n is high; may go metastable
  logic sync_q;   // second flop: the released value, a full cycle after meta_q

`ifdef MUT_RST_SYNC_ASSERT
  always_ff @(posedge clk) begin   // mutant rst_sync_assert: assertion waits for a clock edge
`else
  always_ff @(posedge clk or negedge arst_n) begin
`endif
    if (!arst_n) begin
      meta_q <= 1'b0;
      sync_q <= 1'b0;
    end else begin
      meta_q <= 1'b1;
      sync_q <= meta_q;
    end
  end

`ifdef MUT_RST_1FLOP
  assign rst_n = meta_q;           // mutant rst_1flop: release one edge early (reset_release.py --plant)
  logic mut_unused;                // the bypassed flop, read here so lint stays clean (*unused*)
  assign mut_unused = sync_q;
`else
  assign rst_n = sync_q;
`endif

endmodule

`default_nettype wire
