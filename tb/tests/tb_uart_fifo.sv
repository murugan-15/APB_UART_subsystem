// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_fifo: directed test of uart_fifo (D-040, D-072, D-092, D-093, D-102, D-103; REQ-IF-003, REQ-IF-006,
// REQ-IF-007, REQ-ERR-001, REQ-ERR-003, REQ-ERR-008, REQ-FUNC-002, REQ-FUNC-017 at the FIFO's ports).
// Two configurations run side by side, each with its own DUT, reset and random stream: DEPTH 4 with WIDTH 8 (a TX
// FIFO at the smallest depth) and DEPTH 16 with WIDTH 10 (an RX FIFO at the default depth).
// The reference is a ring of entries written from the decisions, not from the RTL: at each rising edge, with the
// count c as the cycle starts, a pop acts when c > 0; a push is stored when c < DEPTH or the pop acts (D-036, D-039,
// D-102). Checks at every falling edge: empty is (c == 0), full is (c == DEPTH), wlevel and rlevel are c, and rdata
// is the oldest entry, or 0 when c == 0 (D-103).
// Scenarios: a pop of the empty FIFO, a push and a pop together at empty (rdata 0 in that cycle, the byte stays), a
// fill to full, a push at full alone (dropped), a push and a pop together at full (kept as the newest), a drain in
// order, every level 0 to DEPTH, the pointers lapping, an asynchronous reset with entries held (empty at once, with no
// clock edge), then random epochs biased to fill, drain or balance.
// Must fail with MUT=fifo_push_full, fifo_full_pop_drop, fifo_pop_empty, fifo_rdata_raw, fifo_empty_nolap and
// fifo_ptr_sync_rst; and its DEPTH check must stop the build with DEFS=TB_DEPTH12 (tb/mutants/mutants.txt).
`timescale 1ns / 1ps
`default_nettype none

module tb_uart_fifo;

`include "tb_check.svh"

  logic clk = 1'b0;
  always #5 clk = ~clk;

  bit done [2];

`ifdef TB_DEPTH12
  // Planted: DEPTH 12, not a power of two, must stop elaboration ($error of rule 3, D-040); make mutants expects
  // this build not to run, and its log must name the check.
  logic       p_full, p_empty;
  logic [4:0] p_wl, p_rl;
  logic [7:0] p_rd;
  uart_fifo #(.DEPTH(12), .WIDTH(8)) u_bad (
    .clk(clk), .rst_n(1'b0), .push(1'b0), .wdata(8'h00), .full(p_full), .wlevel(p_wl),
    .pop(1'b0), .rdata(p_rd), .empty(p_empty), .rlevel(p_rl)
  );
`endif

  for (genvar g = 0; g < 2; g++) begin : g_cfg
    localparam int unsigned D  = (g == 0) ? 4 : 16;
    localparam int unsigned W  = (g == 0) ? 8 : 10;
    localparam int unsigned LW = $clog2(D) + 1;

    logic          rst_n = 1'b0;
    logic          push  = 1'b0;
    logic          pop   = 1'b0;
    logic [W-1:0]  wdata = '0;
    logic          full, empty;
    logic [LW-1:0] wlevel, rlevel;
    logic [W-1:0]  rdata;

    uart_fifo #(.DEPTH(D), .WIDTH(W)) u_dut (
      .clk(clk), .rst_n(rst_n), .push(push), .wdata(wdata), .full(full), .wlevel(wlevel),
      .pop(pop), .rdata(rdata), .empty(empty), .rlevel(rlevel)
    );

    // Reference ring: entries ref_q[(h + i) % 256] for i < c, the oldest first.
    logic [W-1:0] ref_q [256];
    int unsigned  h = 0, c = 0;
    int unsigned  n_pop_empty = 0, n_both_empty = 0, n_push_full = 0, n_both_full = 0, n_rst_held = 0;
    int unsigned  n_stored = 0, n_levels = 0;
    bit           seen [257];
    int unsigned  st;                                     // this configuration's xorshift32 state

    function automatic int unsigned rnd();
      st = st ^ (st << 13);
      st = st ^ (st >> 17);
      st = st ^ (st << 5);
      rnd = st;
    endfunction

    always @(negedge clk) begin
      `TB_CHECK(empty === (c == 0), $sformatf("D%0d: empty %b at count %0d", D, empty, c))
      `TB_CHECK(full === (c == D), $sformatf("D%0d: full %b at count %0d", D, full, c))
      `TB_CHECK(32'(wlevel) == c && 32'(rlevel) == c,
                $sformatf("D%0d: wlevel %0d, rlevel %0d at count %0d", D, wlevel, rlevel, c))
      `TB_CHECK(rdata === ((c == 0) ? W'(0) : ref_q[h]),
                $sformatf("D%0d: rdata 0x%0h, expected 0x%0h at count %0d", D, rdata, (c == 0) ? W'(0) : ref_q[h], c))
      if (rst_n && !seen[c]) begin
        seen[c] = 1'b1;
        n_levels = n_levels + 1;
      end
      if (rst_n && pop && !push && c == 0) n_pop_empty = n_pop_empty + 1;
      if (rst_n && pop && push && c == 0)  n_both_empty = n_both_empty + 1;
      if (rst_n && push && !pop && c == D) n_push_full = n_push_full + 1;
      if (rst_n && push && pop && c == D)  n_both_full = n_both_full + 1;
    end

    // The reference takes the values the flops sample: push, pop and wdata as they stand before this edge's NBAs.
    always @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
        h = 0;
        c = 0;
      end else begin
        bit pop_ok, push_ok;
        pop_ok  = pop && c > 0;
        push_ok = push && (c < D || pop_ok);
        if (push_ok) begin
          ref_q[(h + c) % 256] = wdata;
          n_stored = n_stored + 1;
        end
        if (pop_ok) h = (h + 1) % 256;
        c = c + (push_ok ? 1 : 0) - (pop_ok ? 1 : 0);
      end
    end

    // One cycle of stimulus, driven at the rising edge.
    task automatic step(input bit pu, input bit po);
      @(posedge clk);
      push  <= pu;
      pop   <= po;
      wdata <= W'(rnd());
    endtask

    initial begin
      int unsigned mode, r;
      repeat (3) @(posedge clk);                          // tb_seed_init has run (time 0) before this reads tb_state
      st = 32'h9E37_79B9 ^ (tb_state + 32'(g));          // the seed, per configuration
      if (st == 0) st = 1;
      rst_n <= 1'b1;
      step(1'b0, 1'b1);                                   // pop of the empty FIFO: nothing changes
      step(1'b1, 1'b1);                                   // push and pop at empty: rdata 0, the entry stays
      repeat (D + 2) step(1'b1, 1'b0);                    // fill to full, then two pushes at full alone (dropped)
      repeat (3) step(1'b1, 1'b1);                        // push and pop at full: each push kept as the newest
      repeat (D + 2) step(1'b0, 1'b1);                    // drain in order, then pops at empty
      step(1'b0, 1'b0);

      // An asynchronous reset with entries held: empty at once, with no clock edge (D-001, D-093).
      repeat (D / 2 + 1) step(1'b1, 1'b0);
      step(1'b0, 1'b0);
      @(negedge clk);
      tb_async(2);
      `TB_CHECK(c > 0, $sformatf("D%0d: the reset case needs entries", D))
      rst_n = 1'b0;
      #0.1;
      `TB_CHECK(empty === 1'b1 && full === 1'b0 && wlevel == '0 && rlevel == '0 && rdata === '0,
                $sformatf("D%0d: 0.1 ns after rst_n fell: empty %b, full %b, level %0d, rdata 0x%0h",
                          D, empty, full, wlevel, rdata))
      if (empty === 1'b1) n_rst_held = n_rst_held + 1;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;

      // Random epochs of 32 cycles: biased to fill, to drain, or balanced.
      repeat (200) begin
        mode = rnd() % 3;
        repeat (32) begin
          r = rnd() % 10;
          case (mode)
            0:       step(r < 8, r >= 7);                 // fill: push 80 %, pop 30 %
            1:       step(r < 3, r >= 2);                 // drain: push 30 %, pop 80 %
            default: step(r < 5, r[0]);                   // balanced
          endcase
        end
      end
      step(1'b0, 1'b0);
      @(negedge clk);
      done[g] = 1'b1;
    end
  end

  initial begin
    tb_seed_init();
    wait (done[0] && done[1]);
    tb_cover("D4: pop of the empty FIFO", g_cfg[0].n_pop_empty);
    tb_cover("D4: push and pop together at empty", g_cfg[0].n_both_empty);
    tb_cover("D4: push at full alone (dropped)", g_cfg[0].n_push_full);
    tb_cover("D4: push and pop together at full (kept)", g_cfg[0].n_both_full);
    tb_cover("D4: asynchronous reset with entries held", g_cfg[0].n_rst_held);
    tb_cover("D4: every level 0 to 4 seen", (g_cfg[0].n_levels == 5) ? 1 : 0);
    tb_cover("D4: the pointers lapped four times", (g_cfg[0].n_stored >= 32) ? 1 : 0);
    tb_cover("D16: pop of the empty FIFO", g_cfg[1].n_pop_empty);
    tb_cover("D16: push and pop together at empty", g_cfg[1].n_both_empty);
    tb_cover("D16: push at full alone (dropped)", g_cfg[1].n_push_full);
    tb_cover("D16: push and pop together at full (kept)", g_cfg[1].n_both_full);
    tb_cover("D16: asynchronous reset with entries held", g_cfg[1].n_rst_held);
    tb_cover("D16: every level 0 to 16 seen", (g_cfg[1].n_levels == 17) ? 1 : 0);
    tb_cover("D16: the pointers lapped four times", (g_cfg[1].n_stored >= 128) ? 1 : 0);
    tb_finish();
  end

endmodule

`default_nettype wire
