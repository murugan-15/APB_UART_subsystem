// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_sync2: two-flop synchronizer for a signal from another clock domain (D-084).
// Domain: clk; rst_n is the domain's synchronized reset (asynchronous assertion, D-001).
// Parameters: WIDTH, the bits synchronized, each on its own (so only a level, or a Gray code that
// changes one bit at a time, may be wider than 1); RST_VAL, the reset value of both flops: 1 for
// uart_rx, the idle line (D-093), 0 for every v1.0 synchronizer (D-093 erratum K-01).
// q follows d two rising clk edges after d is stable before an edge. The flops carry no vendor
// attribute (conventions section 6): the board constraint marks them at Gate 10.
`default_nettype none

module uart_sync2 #(
  parameter int unsigned      WIDTH   = 1,
  parameter logic [WIDTH-1:0] RST_VAL = '0
) (
  input  logic             clk,
  input  logic             rst_n,
  input  logic [WIDTH-1:0] d,      // asynchronous to clk
  output logic [WIDTH-1:0] q
);

  if (WIDTH == 0) begin : g_chk_width
    $error("uart_sync2: WIDTH must be at least 1");
  end

  logic [WIDTH-1:0] meta_q;   // first flop: samples d, may go metastable; read only by sync_q
  logic [WIDTH-1:0] sync_q;   // second flop: a full cycle for meta_q to resolve

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      meta_q <= RST_VAL;
      sync_q <= RST_VAL;
    end else begin
      meta_q <= d;
      sync_q <= meta_q;
    end
  end

`ifdef MUT_SYNC_1FLOP
  assign q = meta_q;          // mutant sync_1flop: one flop, q one edge after d
  logic [WIDTH-1:0] mut_unused;            // the bypassed flop, read here so lint stays clean (*unused*)
  assign mut_unused = sync_q;
`else
  assign q = sync_q;
`endif

endmodule

`default_nettype wire
