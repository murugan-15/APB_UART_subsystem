// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_rst_sync: directed test of uart_rst_sync (D-001, D-080, D-093, D-098).
// Reference: hi counts the rising clk edges that sampled arst_n high since arst_n last fell; rst_n
// must equal (arst_n && hi >= 2) at every falling clk edge and just after every arst_n change, must
// fall only while arst_n is low (asynchronous assertion, also with the clock stopped) and rise only
// at a rising clk edge. The D-098 case is checked explicitly: presetn rising at edge E0 (NBA at the
// edge) leaves rst_n low after E0 and E1 and releases it at E0 + 2. Then random holds, release
// phases and assertion phases from the seed. Asynchronous changes fall 1 to 4 ns after a rising
// edge, never on an edge, so the reference and the DUT sample the same value.
// Must fail with +define+MUT_RST_1FLOP and with +define+MUT_RST_SYNC_ASSERT.
`timescale 1ns / 1ps
`default_nettype none

module tb_uart_rst_sync;

`include "tb_check.svh"

  logic clk    = 1'b0;
  logic clk_on = 1'b1;     // the clock stops low when clk_on is 0
  logic arst_n = 1'b0;
  logic rst_n;

  uart_rst_sync u_dut (.clk(clk), .arst_n(arst_n), .rst_n(rst_n));

  always begin
    #5;
    if (clk_on || clk) clk = ~clk;
  end

  // Reference.
  int unsigned e = 0;      // rising edges so far
  int unsigned hi = 0;     // rising edges that sampled arst_n high since it last fell
  realtime     t_edge = 0;
  always @(posedge clk) begin
    e = e + 1;
    t_edge = $realtime;
    if (arst_n) hi = hi + 1;
  end
  always @(negedge arst_n) hi = 0;

  function automatic logic expect_rst_n();
    expect_rst_n = arst_n && hi >= 2;
  endfunction

  always @(negedge clk) begin
    `TB_CHECK(rst_n === expect_rst_n(), $sformatf("edge %0d: rst_n %b, expected %b (arst_n %b, %0d high edges)",
              e, rst_n, expect_rst_n(), arst_n, hi))
  end

  always @(negedge rst_n) begin
    `TB_CHECK(arst_n === 1'b0, $sformatf("rst_n fell at %0t with arst_n high", $time))
  end
  always @(posedge rst_n) begin
    `TB_CHECK($realtime == t_edge, $sformatf("rst_n rose at %0t, not at a rising clk edge", $time))
  end

  int unsigned n_d098 = 0, n_rel_mid = 0, n_assert_mid = 0, n_assert_noclk = 0, n_glitch = 0, n_long = 0;

  // Assert arst_n now (blocking, inside a cycle) and check rst_n is low at once, before any clock edge.
  task automatic assert_now();
    arst_n = 1'b0;
    #0.1;
    `TB_CHECK(rst_n === 1'b0, $sformatf("rst_n %b 0.1 ns after arst_n fell", rst_n))
  endtask

  // The D-098 case: arst_n rises at edge E0 (NBA); rst_n low after E0 and E1, high after E0 + 2.
  task automatic release_at_edge();
    int unsigned e0;
    @(posedge clk);
    arst_n <= 1'b1;
    e0 = e;
    @(negedge clk); `TB_CHECK(rst_n === 1'b0, $sformatf("D-098: rst_n %b after E0 (edge %0d)", rst_n, e0))
    @(negedge clk); `TB_CHECK(rst_n === 1'b0, $sformatf("D-098: rst_n %b after E0 + 1", rst_n))
    @(negedge clk); `TB_CHECK(rst_n === 1'b1, $sformatf("D-098: rst_n %b after E0 + 2", rst_n))
    n_d098 = n_d098 + 1;
  endtask

  initial begin
    int unsigned r;
    tb_seed_init();
    // Power-up: arst_n low from time 0 for 20 cycles.
    repeat (20) @(negedge clk);
    n_long = n_long + 1;
    release_at_edge();

    // Asynchronous assertion inside a cycle, then release inside a cycle (first sampled at the next edge).
    @(posedge clk); #3; assert_now(); n_assert_mid = n_assert_mid + 1;
    repeat (2) @(posedge clk);
    #4; arst_n = 1'b1; n_rel_mid = n_rel_mid + 1;
    repeat (4) @(negedge clk);

    // Clock stopped: assertion with no edge, release with no edge, then the clock restarts.
    @(negedge clk); clk_on = 1'b0; #20;
    assert_now(); n_assert_noclk = n_assert_noclk + 1;
    #20; `TB_CHECK(rst_n === 1'b0, "rst_n not held low with the clock stopped")
    arst_n = 1'b1; #20;
    `TB_CHECK(rst_n === 1'b0, "rst_n released with the clock stopped")
    clk_on = 1'b1;
    repeat (4) @(negedge clk);

    // A glitch shorter than a cycle still resets, and the release then takes two edges.
    @(posedge clk); #2; assert_now(); #3; arst_n = 1'b1; n_glitch = n_glitch + 1;
    repeat (4) @(negedge clk);

    // Random: hold lengths, release at the edge or inside the cycle, assertion phases, from the seed.
    repeat (400) begin
      r = tb_rand();
      repeat (1 + 32'(r[4:0])) @(posedge clk);
      #(1 + 32'(r[6:5]));                      // 1 to 4 ns: inside the cycle, never on an edge
      if (r[8]) begin
        assert_now(); n_assert_mid = n_assert_mid + 1;
      end else begin
        arst_n = 1'b0; #0.1;
        `TB_CHECK(rst_n === 1'b0, "rst_n not low at once")
      end
      repeat (32'(r[10:9])) @(posedge clk);
      if (r[11]) begin
        release_at_edge();
      end else begin
        @(posedge clk); #(1 + 32'(r[13:12])); arst_n = 1'b1; n_rel_mid = n_rel_mid + 1;
      end
    end
    repeat (4) @(negedge clk);

    tb_cover("power-up reset held 20 cycles", n_long);
    tb_cover("D-098: release two edges after presetn rises at an edge", n_d098);
    tb_cover("release with presetn rising inside a cycle", n_rel_mid);
    tb_cover("assertion inside a cycle, rst_n low at once", n_assert_mid);
    tb_cover("assertion and release with the clock stopped", n_assert_noclk);
    tb_cover("glitch shorter than a cycle", n_glitch);
    tb_finish();
  end

endmodule

`default_nettype wire
