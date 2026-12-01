// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_baud: directed test of uart_baud (REQ-TIM-003, D-074, D-093).
// div is the divisor in use; the testbench changes it with an NBA at a rising edge, as uart_regs does
// at the end of a load cycle (D-081). Two checks, written from the row, not from the RTL:
//   per cycle   k counts the cycles since the last tick (1 in the cycle after a tick, and in every
//               cycle in reset); tick must be high exactly when k >= div, div as it stands in that
//               cycle: one tick every div cycles, and at once after a load when k has passed the new
//               div (D-074);
//   per tick    the interval since the last tick is div when div did not change since it, else
//               max(N, c + 1), N the new divisor and c the cycles since the last tick in the load
//               cycle (REQ-TIM-003's cell).
// Scenarios: reset value 54, N = 1, 2, 3, 1000, 65535, loads to a smaller divisor past and before
// the count, to a larger one, in a tick cycle and in the cycle after one, a reset asserted inside a
// tick cycle (tick must drop at once: the asynchronous reset of D-001, D-093), then random loads.
// Must fail with +define+MUT_TICK_OFF, +define+MUT_LOAD_RESTART and +define+MUT_BAUD_SYNC_RST.
`timescale 1ns / 1ps
`default_nettype none

module tb_uart_baud;

`include "tb_check.svh"

  logic        clk   = 1'b0;
  logic        rst_n = 1'b0;
  logic [15:0] div   = 16'd54;       // the reset value of the divisor in use (D-071)
  logic        tick;

  uart_baud u_dut (.clk(clk), .rst_n(rst_n), .div(div), .tick(tick));

  always #5 clk = ~clk;

  // Reference state, updated at each rising edge from the values the flops sample.
  int unsigned k = 1;                // cycles since the last tick, this cycle included
  int unsigned prev_div = 54;        // div in the previous cycle
  bit          changed = 1'b0;       // div changed since the last tick
  int unsigned k_change = 0;         // k in the first cycle with the new div
  int unsigned n_ticks = 0, n_div1 = 0, n_div2 = 0, n_div3 = 0, n_max = 0, n_first54 = 0;
  int unsigned n_at_once = 0, n_after_load = 0, n_larger = 0, n_load_tick = 0, n_load_after = 0;
  int unsigned n_1000 = 0, n_rst_tick = 0;
  bit          from_reset = 1'b1;

  function automatic int unsigned max2(input int unsigned a, input int unsigned b);
    max2 = (a > b) ? a : b;
  endfunction

  // Checks at the falling edge: div and the DUT's state are settled for this cycle.
  always @(negedge clk) begin
    if (32'(div) != prev_div) begin           // the first cycle with a new divisor
      changed  = 1'b1;
      k_change = k;
      if (k >= 32'(div) && 32'(div) < prev_div) n_at_once = n_at_once + 1;
      else if (32'(div) < prev_div)              n_after_load = n_after_load + 1;
      else                                       n_larger = n_larger + 1;
      if (k == 1) n_load_tick = n_load_tick + 1;           // the load cycle ticked (c = 0)
      if (k == 2) n_load_after = n_load_after + 1;         // the load cycle was the one after a tick
    end
    prev_div = 32'(div);
    `TB_CHECK(tick === (k >= 32'(div)), $sformatf("tick %b with k %0d, div %0d", tick, k, div))
    if (rst_n && tick === 1'b1) begin
      n_ticks = n_ticks + 1;
      `TB_CHECK(k == (changed ? max2(32'(div), k_change) : 32'(div)),
                $sformatf("interval %0d, div %0d, load since the last tick %0d, first seen at k %0d",
                          k, div, changed, k_change))
      if (from_reset && div == 16'd54 && k == 54) n_first54 = n_first54 + 1;
      if (!changed && div == 16'd1)     n_div1 = n_div1 + 1;
      if (!changed && div == 16'd2)     n_div2 = n_div2 + 1;
      if (!changed && div == 16'd3)     n_div3 = n_div3 + 1;
      if (!changed && div == 16'd1000)  n_1000 = n_1000 + 1;
      if (!changed && div == 16'hFFFF)  n_max  = n_max + 1;
    end
  end

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      k = 1;
      changed = 1'b0;
      from_reset = 1'b1;
    end else if (k >= prev_div) begin         // the cycle that just ended ticked
      k = 1;
      changed = 1'b0;
      from_reset = 1'b0;
    end else begin
      k = k + 1;
    end
  end

  // Wait until the reference count k reaches n, then load d at the next rising edge.
  task automatic load_at_k(input int unsigned n, input logic [15:0] d);
    while (k != n) @(negedge clk);
    @(posedge clk);
    div <= d;
  endtask

  task automatic wait_ticks(input int unsigned n);
    repeat (n) begin
      @(negedge clk);
      while (tick !== 1'b1) @(negedge clk);
    end
  endtask

  initial begin
    /* verilator lint_off UNUSEDSIGNAL */
    int unsigned r;                    // a random word, used in parts
    /* verilator lint_on UNUSEDSIGNAL */
    int unsigned hold;
    logic [15:0] d;
    tb_seed_init();
    repeat (3) @(posedge clk);
    rst_n <= 1'b1;
    wait_ticks(4);                                     // reset divisor 54: first tick 54 cycles after release

    @(posedge clk); div <= 16'd1;  wait_ticks(40);     // N = 1: a tick every cycle
    @(posedge clk); div <= 16'd2;  wait_ticks(20);     // N = 2
    @(posedge clk); div <= 16'd3;  wait_ticks(20);     // N = 3
    @(posedge clk); div <= 16'd1000; wait_ticks(4);    // a large N, several intervals
    @(posedge clk); div <= 16'hFFFF; wait_ticks(3);    // N = 65535, the largest divisor

    load_at_k(1, 16'd100);   wait_ticks(2);            // the load cycle is the one after a tick (k 2 at the new div)
    load_at_k(60, 16'd10);   wait_ticks(3);            // smaller divisor, count already past: tick at once
    @(posedge clk); div <= 16'd100; wait_ticks(1);
    load_at_k(5, 16'd10);    wait_ticks(3);            // smaller divisor, count below it
    load_at_k(7, 16'd200);   wait_ticks(2);            // larger divisor mid-count
    load_at_k(3, 16'd200);   wait_ticks(1);            // the same value again: no change

    // A reset asserted inside a tick cycle: tick is high before it and must drop at once, with no clock
    // edge (the counter's asynchronous reset, D-001, D-093); then the first tick comes div cycles after
    // the release.
    @(posedge clk); div <= 16'd54;
    @(negedge clk);
    hold = 0;                                               // bounded: fails instead of hanging (M11F-01)
    while (!(k == 54 && 32'(div) == 54) && hold < 1000) begin
      @(negedge clk);                                       // k settled: this cycle is a tick cycle
      hold = hold + 1;
    end
    tb_async(2);                                            // 7 ns into the cycle, before its end
    `TB_CHECK(tick === 1'b1, "the reset case needs a tick cycle")
    rst_n = 1'b0;
    #0.1;
    `TB_CHECK(tick === 1'b0, "tick still high 0.1 ns after rst_n fell in a tick cycle")
    if (tick === 1'b0) n_rst_tick = n_rst_tick + 1;
    repeat (2) @(posedge clk);
    rst_n <= 1'b1;
    wait_ticks(2);

    // Random loads: small, medium and large divisors, at random points of the count.
    repeat (3000) begin
      r = tb_rand();
      case (r[1:0])
        2'd0:    d = 16'(1 + r[4:2]);                  // 1 to 8
        2'd1:    d = 16'(1 + r[12:4]);                 // 1 to 512
        2'd2:    d = 16'(1 + r[6:2]);                  // 1 to 32
        default: d = 16'(1 + r[14:4]);                 // 1 to 2048
      endcase
      hold = 1 + 32'(r[23:16]) % 64;
      repeat (hold) @(posedge clk);
      div <= d;
    end
    wait_ticks(2);

    `TB_CHECK(n_ticks > 0, "no tick seen")
    tb_cover("first tick 54 cycles after release (reset divisor)", n_first54);
    tb_cover("N = 1: a tick every cycle", n_div1);
    tb_cover("N = 2", n_div2);
    tb_cover("N = 3", n_div3);
    tb_cover("N = 65535: a full interval", n_max);
    tb_cover("tick at once after a load to a smaller divisor", n_at_once);
    tb_cover("load to a smaller divisor, count below it", n_after_load);
    tb_cover("load to a larger divisor", n_larger);
    tb_cover("N = 1000: a large divisor, unchanged intervals", n_1000);
    tb_cover("load in a tick cycle (c = 0: next tick after N)", n_load_tick);
    tb_cover("load in the cycle after a tick", n_load_after);
    tb_cover("reset in a tick cycle drops tick at once", n_rst_tick);
    tb_finish();
  end

endmodule

`default_nettype wire
