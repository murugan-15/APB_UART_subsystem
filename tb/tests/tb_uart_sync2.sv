// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_sync2: directed test of uart_sync2 (D-084, D-093). Two instances: WIDTH 1 with RST_VAL 1
// (the uart_rx synchronizer) and WIDTH 3 with RST_VAL 3'b010. Checks, at every falling clk edge,
// that q holds the value d had at the rising edge before the last one (two-edge latency), that q
// holds RST_VAL while rst_n is low and until a value sampled after the release has passed both
// flops, and that q changes only at a rising edge or at an asynchronous reset. d changes at the
// rising edge (NBA, rule 5) or 1 to 4 ns after it (never on an edge); rst_n asserts mid-cycle.
// Must fail with MUT=sync_1flop.
`timescale 1ns / 1ps
`default_nettype none

module tb_uart_sync2;

`include "tb_check.svh"

  localparam int unsigned W = 3;
  localparam logic [W-1:0] RV3 = 3'b010;
  localparam int unsigned NE = 4000;          // rising edges in the run

  logic clk = 1'b0;
  logic rst_n = 1'b0;
  logic [W-1:0] d3 = '0;
  logic         d1 = 1'b0;
  logic [W-1:0] q3;
  logic         q1;

  uart_sync2 #(.WIDTH(1), .RST_VAL(1'b1)) u_s1 (.clk(clk), .rst_n(rst_n), .d(d1), .q(q1));
  uart_sync2 #(.WIDTH(W), .RST_VAL(RV3))  u_s3 (.clk(clk), .rst_n(rst_n), .d(d3), .q(q3));

`ifdef TB_WIDTH0
  // Planted: WIDTH 0 must stop elaboration ($error of rule 3); make mutants expects this build not to run.
  logic [1:0] q0;
  uart_sync2 #(.WIDTH(0)) u_s0 (.clk(clk), .rst_n(rst_n), .d(2'b00), .q(q0));
  initial #1 $display("q0 %b", q0);   // reads q0, so the $error is the build's only fault (M12-08)
`endif

  always #5 clk = ~clk;

  // Reference: what each rising edge sampled, and the first edge that sampled rst_n high.
  int unsigned  e = 0;                        // rising edges so far
  int unsigned  first_hi = 0;                 // first edge with rst_n high since its last low
  logic [W-1:0] smp3 [0:NE+8];
  logic         smp1 [0:NE+8];
  realtime      t_edge = 0;

  always @(posedge clk) begin
    e = e + 1;
    t_edge = $realtime;
    if (rst_n && first_hi == 0) first_hi = e;
    smp3[e] = d3;
    smp1[e] = d1;
  end

  always @(negedge rst_n) first_hi = 0;

  // Expected q after edge k: RST_VAL in reset or until edge first_hi + 1; then the sample of edge k - 1.
  int unsigned n_rise = 0, n_fall = 0, n_hold = 0, n_mid = 0, n_rst_mid = 0;
  logic        q1_prev = 1'b1;
  always @(negedge clk) begin
    if (!rst_n || first_hi == 0 || e < first_hi + 1) begin
      `TB_CHECK(q1 === 1'b1 && q3 === RV3, $sformatf("edge %0d: q1 %b q3 %b, expected reset values", e, q1, q3))
      n_hold = n_hold + 1;
    end else begin
      `TB_CHECK(q1 === smp1[e-1], $sformatf("edge %0d: q1 %b, expected %b", e, q1, smp1[e-1]))
      `TB_CHECK(q3 === smp3[e-1], $sformatf("edge %0d: q3 %b, expected %b", e, q3, smp3[e-1]))
      if (q1 && !q1_prev) n_rise = n_rise + 1;
      if (!q1 && q1_prev) n_fall = n_fall + 1;
    end
    q1_prev = q1;
  end

  // q moves only at a rising edge (same time step) or while rst_n is low.
  always @(q1 or q3) begin
    `TB_CHECK($realtime == t_edge || !rst_n, $sformatf("q changed at %0t, not at a rising edge", $time))
  end

  // A reset inside the cycle, 1 to 4 ns after the edge, held one to three edges.
  task automatic reset_mid(input int unsigned ns, input int unsigned hold);
    realtime dly;
    dly = ns;
    tb_async(dly);
    if (q1 !== 1'b1 && q3 !== RV3) n_rst_mid = n_rst_mid + 1;   // both q away from RST_VAL
    rst_n = 1'b0;
    #0.1;
    `TB_CHECK(q1 === 1'b1 && q3 === RV3, "q not at RST_VAL at once after rst_n fell")
    repeat (hold) @(posedge clk);
    rst_n <= 1'b1;
  endtask

  initial begin
    /* verilator lint_off UNUSEDSIGNAL */
    int unsigned r;                    // a random word, used in parts
    /* verilator lint_on UNUSEDSIGNAL */
    realtime     dly;
    tb_seed_init();
    repeat (3) @(posedge clk);
    rst_n <= 1'b1;
    while (e < NE) begin
      @(posedge clk);
      r = tb_rand();
      if (e == NE / 2) begin                    // directed: both q away from RST_VAL, then a reset mid-cycle
        d1 <= 1'b0;
        d3 <= ~RV3;
        repeat (3) @(posedge clk);
        reset_mid(2, 2);
      end else if (r[31:22] == 10'd0) begin     // random reset inside the cycle
        reset_mid(1 + 32'(r[13:12]), 1 + 32'(r[17:16]) % 3);
      end else if (r[3:0] == 4'd0) begin       // a change inside the cycle, 1 to 4 ns after the edge
        dly = 1 + 32'(r[5:4]);
        tb_async(dly);
        d1 = r[8];
        d3 = r[11:9];
        n_mid = n_mid + 1;
      end else if (r[3:0] < 4'd9) begin        // a change at the edge (NBA)
        d1 <= r[8];
        d3 <= r[11:9];
      end                                       // else: d holds
    end
`ifdef TB_HANG_TWIN
    wait (1'b0);                         // planted: never finishes; the watchdog must fail it (BUG-007)
`endif
    tb_cover("q rose two edges after d", n_rise);
    tb_cover("q fell two edges after d", n_fall);
    tb_cover("q held at RST_VAL in or just after reset", n_hold);
    tb_cover("d changed between edges", n_mid);
    tb_cover("reset mid-cycle with both q away from RST_VAL", n_rst_mid);
    tb_finish();
  end

endmodule

`default_nettype wire
