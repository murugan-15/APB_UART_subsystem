// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_baud: the 16x baud tick generator (D-045, D-074, D-100, REQ-TIM-003).
// Domain: clk (pclk before v1.0, clk_uart from v1.0, D-051); rst_n the domain's synchronized reset.
// div is the divisor in use, held by uart_regs (BAUDDIV, reset 54, D-071, D-081). tick is high for
// one cycle every div cycles. A change of div (a BAUDDIV load) does not restart the counter: the
// next tick comes in the first cycle in which the count has reached or passed the new div - 1, so
// in the first cycle the new div is in use (the cycle after the load cycle, D-081) if the count is
// already there or past it (D-074). tick is combinational from cnt_q and div: one incrementer
// serves both the next count and the compare (D-100). div = 0 is never in use (a write of 0 is
// refused, REQ-ERR-014); it would give a tick every cycle. No parameters: BAUDDIV.DIV is 16 bits.
`default_nettype none

module uart_baud (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [15:0] div,    // divisor in use, 1 to 65535
  output logic        tick,   // one-cycle strobe, combinational from cnt_q and div
`ifdef FORMAL
  output logic [15:0] formal_count_o // D-034: count observation for REQ-TIM-003 only
`endif
);

  localparam int unsigned DIV_MAX = 65535;               // BAUDDIV.DIV is 16 bits (D-071)
  localparam int unsigned CNT_W   = $clog2(DIV_MAX);     // count 0 to DIV_MAX - 1: 16 bits (D-091)

  logic [CNT_W-1:0] cnt_q;    // cycles since the last tick, minus 1; 0 after reset and after a tick.
                              // At most the largest div in use - 1; after a load to a smaller div it
                              // can sit above the new div - 1 for the one cycle that then ticks.
  logic [CNT_W-1:0] cnt_inc;  // cnt_q + 1: the cycles since the last tick; at most 65535, no overflow
  logic [CNT_W-1:0] cnt_d;

`ifdef FORMAL
  assign formal_count_o = cnt_q;
`endif

  assign cnt_inc = cnt_q + CNT_W'(1);

  // >=, not ==: after a load to a smaller div the count may already be past it; the tick comes at once (D-074).
  assign tick = (cnt_inc >= div);

  logic [15:0] div_q;              // mutant load_restart: a change of div restarts the count
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) div_q <= 16'd54;
    else        div_q <= div;
  end
  always_comb begin
    cnt_d = cnt_inc;
    if (tick || div != div_q) cnt_d = '0;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) cnt_q <= '0;
    else        cnt_q <= cnt_d;
  end

endmodule

`default_nettype wire
