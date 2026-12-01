// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_rst_sync: directed test of uart_rst_sync (D-001, D-080, D-093, D-098).
// Reference: hi counts the rising clk edges that sampled arst_n high since arst_n last fell; rst_n
// must equal (arst_n && hi >= 2) at every falling clk edge, be low just after every arst_n fall and
// with the clock stopped, fall only while arst_n is low (asynchronous assertion, also with the clock
// stopped) and rise only at a rising clk edge. The D-098 case is checked explicitly: presetn rising
// at edge E0 (NBA at the edge) leaves rst_n low after E0 and E1 and releases it at E0 + 2. Then
// random holds, release phases and assertion phases from the seed. Asynchronous changes go through
// tb_async, 1 to 4 ns after a rising edge, never on an edge. Every cover counts what rst_n did.
// Must fail with +define+MUT_RST_1FLOP, +define+MUT_RST_SYNC_ASSERT and +define+TB_RACE_TWIN (a
// planted stimulus on the falling edge, which tb_async refuses: BUG-004).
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

  // Covers, counted on what rst_n did.
  int unsigned n_d098 = 0, n_rel_edge = 0, n_rel_mid = 0, n_assert_mid = 0, n_assert_noclk = 0;
  int unsigned n_glitch = 0, n_long = 0, n_window = 0;
  bit          rise_mid = 1'b0;    // the last arst_n rise was inside a cycle
  bit          glitch = 1'b0;      // a glitch was seen to pull rst_n low; waiting for its release

  always @(negedge rst_n) begin
    `TB_CHECK(arst_n === 1'b0, $sformatf("rst_n fell at %0t with arst_n high", $time))
  end
  always @(posedge rst_n) begin
    `TB_CHECK($realtime == t_edge, $sformatf("rst_n rose at %0t, not at a rising clk edge", $time))
    if (hi == 2 && rise_mid)  n_rel_mid  = n_rel_mid + 1;
    if (hi == 2 && !rise_mid) n_rel_edge = n_rel_edge + 1;
    if (hi == 2 && glitch)    n_glitch   = n_glitch + 1;
    glitch = 1'b0;
  end

  // Assert arst_n now (blocking, inside a cycle); rst_n must be low 0.1 ns later, before any clock edge.
  task automatic assert_now(output bit seen_low);
    int unsigned hi_then;
    hi_then = hi;
    arst_n = 1'b0;
    #0.1;
    seen_low = (rst_n === 1'b0);
    `TB_CHECK(seen_low, $sformatf("rst_n %b 0.1 ns after arst_n fell", rst_n))
    if (seen_low && clk_on)              n_assert_mid = n_assert_mid + 1;
    if (seen_low && clk_on && hi_then == 1) n_window = n_window + 1;   // fell in the release window
  endtask

  // Release inside a cycle: 1 to 4 ns after the next rising edge.
  task automatic release_mid(input int unsigned ns);
    realtime d;
    d = ns;
    @(posedge clk);
    tb_async(d);
    arst_n = 1'b1;
    rise_mid = 1'b1;
  endtask

  // The D-098 case: arst_n rises at edge E0 (NBA); rst_n low after E0 and E1, high after E0 + 2.
  task automatic release_at_edge();
    int unsigned e0;
    bit ok;
    @(posedge clk);
    arst_n <= 1'b1;
    rise_mid = 1'b0;
    e0 = e;
    @(negedge clk); ok = (rst_n === 1'b0);
    `TB_CHECK(rst_n === 1'b0, $sformatf("D-098: rst_n %b after E0 (edge %0d)", rst_n, e0))
    @(negedge clk); ok = ok && (rst_n === 1'b0);
    `TB_CHECK(rst_n === 1'b0, $sformatf("D-098: rst_n %b after E0 + 1", rst_n))
    @(negedge clk); ok = ok && (rst_n === 1'b1);
    `TB_CHECK(rst_n === 1'b1, $sformatf("D-098: rst_n %b after E0 + 2", rst_n))
    if (ok) n_d098 = n_d098 + 1;
  endtask

  initial begin
    /* verilator lint_off UNUSEDSIGNAL */
    int unsigned r;                    // a random word, used in parts
    /* verilator lint_on UNUSEDSIGNAL */
    int unsigned low;
    bit          seen;
    realtime     dly;
    tb_seed_init();
    // Power-up: arst_n low from time 0; rst_n must read low at each of 20 falling edges.
    low = 0;
    repeat (20) begin
      @(negedge clk);
      if (rst_n === 1'b0) low = low + 1;
    end
    if (low == 20) n_long = n_long + 1;
    release_at_edge();

    // Asynchronous assertion inside a cycle, then release inside a cycle (first sampled at the next edge).
    @(posedge clk);
`ifdef TB_RACE_TWIN
    tb_async(5);                       // planted: on the falling edge, where the reference checks
`else
    tb_async(3);
`endif
    assert_now(seen);
    repeat (1) @(posedge clk);
    release_mid(4);
    repeat (4) @(negedge clk);

    // Clock stopped: assertion with no edge, release with no edge, then the clock restarts.
    @(negedge clk); clk_on = 1'b0; #20;
    assert_now(seen);
    #20; `TB_CHECK(rst_n === 1'b0, "rst_n not held low with the clock stopped")
    arst_n = 1'b1; rise_mid = 1'b1; #20;
    `TB_CHECK(rst_n === 1'b0, "rst_n released with the clock stopped")
    if (seen && rst_n === 1'b0) n_assert_noclk = n_assert_noclk + 1;
    clk_on = 1'b1;
    repeat (4) @(negedge clk);

    // A glitch shorter than a cycle still resets, and the release then takes two edges.
    @(posedge clk); tb_async(2); assert_now(seen); glitch = seen;
    tb_async(1.9); arst_n = 1'b1; rise_mid = 1'b1;
    repeat (4) @(negedge clk);

    // Assertion in the release window: one edge has sampled arst_n high, rst_n still low.
    @(posedge clk); tb_async(2); assert_now(seen);
    @(posedge clk); arst_n <= 1'b1; rise_mid = 1'b0;      // E0: samples the old 0
    @(posedge clk); tb_async(2); assert_now(seen);         // E1 sampled 1: hi is 1
    release_at_edge();
    repeat (2) @(negedge clk);

    // Random: hold lengths, release at the edge or inside the cycle, assertion phases, from the seed.
    repeat (400) begin
      r = tb_rand();
      repeat (1 + 32'(r[4:0])) @(posedge clk);
      dly = 1 + 32'(r[6:5]);
      tb_async(dly);
      assert_now(seen);
      repeat (32'(r[10:9])) @(posedge clk);
      if (r[11]) release_at_edge();
      else       release_mid(1 + 32'(r[13:12]));
    end
    repeat (4) @(negedge clk);

    tb_cover("power-up: rst_n low at 20 falling edges", n_long);
    tb_cover("D-098: rst_n released two edges after presetn rises at an edge", n_d098);
    tb_cover("rst_n released at the second edge after a rise inside a cycle", n_rel_mid);
    tb_cover("rst_n released at the second edge after a rise at an edge", n_rel_edge);
    tb_cover("rst_n low at once after an assertion inside a cycle", n_assert_mid);
    tb_cover("rst_n low at once in the release window (one edge high)", n_window);
    tb_cover("rst_n low and held with the clock stopped", n_assert_noclk);
    tb_cover("glitch shorter than a cycle pulled rst_n low, released two edges later", n_glitch);
    tb_finish();
  end

endmodule

`default_nettype wire
