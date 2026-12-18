// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_event_cdc: counted/acknowledged delivery for one UART-domain event class
// (D-114). Each source pulse is one token in a finite Gray-pointer FIFO; the PCLK
// pop is its acknowledgement. overflow is sticky in the source domain so a full
// queue cannot silently drop an event. The no-loss guarantee is conditional on
// overflow remaining low; D-075 keeps clk_uart unrestricted.
`default_nettype none

module uart_event_cdc #(
  parameter int unsigned DEPTH = 16,
  parameter bit ASSERT_ON_OVERFLOW = 1'b1,
  localparam int unsigned LVL_W = $clog2(DEPTH) + 1
) (
  input  logic             sclk,
  input  logic             srst_n,
  input  logic             event_in,
  output logic             overflow,
  input  logic             dclk,
  input  logic             drst_n,
  output logic             event_out
`ifdef FORMAL_GCLK_MODEL
  , input logic            formal_gclk
`endif
);

  logic             full, empty;
  logic [LVL_W-1:0] wlevel, rlevel;
  logic             push, pop;
  logic             token_in, token_out;
  logic             overflow_q;
`ifdef FORMAL_GCLK_MODEL
  logic event_sclk_prev_formal = 1'b0;
  logic event_sclk_step;
  assign event_sclk_step = sclk && !event_sclk_prev_formal;
  always_ff @(posedge formal_gclk) event_sclk_prev_formal <= sclk;
`endif

  assign push = event_in && !full && (wlevel < LVL_W'(DEPTH));
  assign pop = !empty && (rlevel != '0) && token_out;
  assign token_in = 1'b1;
`ifdef PLANT_EVENT_DROP
  assign event_out = 1'b0;
`else
  assign event_out = pop;
`endif
  assign overflow = overflow_q;

  // One stored token per source event; the asynchronous FIFO synchronizes both
  // Gray pointers and returns read capacity only after the PCLK pop crosses back.
  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(1)) u_event_fifo (
    .wclk(sclk), .wrst_n(srst_n), .push(push), .wdata(token_in), .full(full), .wlevel(wlevel),
    .rclk(dclk), .rrst_n(drst_n), .pop(pop), .rdata(token_out), .empty(empty), .rlevel(rlevel)
`ifdef FORMAL_GCLK_MODEL
    , .formal_gclk(formal_gclk)
`endif
  );

  // Sticky source-domain evidence of attempted overflow; it clears only on reset.
`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (!srst_n) overflow_q <= 1'b0;
    else if (event_sclk_step && event_in && (full || (wlevel >= LVL_W'(DEPTH)))) begin
      overflow_q <= 1'b1;
`ifndef SYNTHESIS
      if (ASSERT_ON_OVERFLOW) assert (1'b0);
`endif
    end
`ifdef PLANT_EVENT_OVERFLOW_CLEAR
    else overflow_q <= 1'b0;
`endif
  end
`else
  always_ff @(posedge sclk or negedge srst_n) begin
    if (!srst_n) overflow_q <= 1'b0;
    else if (event_in && (full || (wlevel >= LVL_W'(DEPTH)))) begin
      overflow_q <= 1'b1;
`ifndef SYNTHESIS
      if (ASSERT_ON_OVERFLOW) assert (1'b0);
`endif
    end
  end
`endif

endmodule

`default_nettype wire
