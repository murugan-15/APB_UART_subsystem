// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_tmo_restart_cdc: one FIFO token per PCLK RXDATA read, consumed by the
// UART receiver on a baud tick. This preserves every read across arbitrary
// handshake latency; finite-depth overflow is sticky and asserted (D-116).
`default_nettype none

module uart_tmo_restart_cdc #(
  parameter int unsigned DEPTH = 16,
  parameter bit ASSERT_ON_OVERFLOW = 1'b1,
  localparam int unsigned LVL_W = $clog2(DEPTH) + 1
) (
  input  logic pclk,
  input  logic prst_n,
  input  logic rx_read,
  input  logic uclk,
  input  logic urst_n,
  input  logic tick,
  output logic restart,
  output logic overflow
`ifdef FORMAL_GCLK_MODEL
  , input logic formal_gclk
`endif
);

  logic full, empty;
  logic [LVL_W-1:0] wlevel, rlevel;
  logic push, pop;
  logic token_out;
  logic overflow_q;

  assign push = rx_read && !full && (wlevel < LVL_W'(DEPTH));
  assign pop = tick && !empty && (rlevel != '0) && token_out;
`ifdef PLANT_TMO_DROP_RESTART
  assign restart = 1'b0;
`else
  assign restart = pop;
`endif
  assign overflow = overflow_q;

  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(1)) u_read_events (
    .wclk(pclk), .wrst_n(prst_n), .push(push), .wdata(1'b1), .full(full), .wlevel(wlevel),
    .rclk(uclk), .rrst_n(urst_n), .pop(pop), .rdata(token_out), .empty(empty), .rlevel(rlevel)
`ifdef FORMAL_GCLK_MODEL
    , .formal_gclk(formal_gclk)
`endif
  );

`ifdef FORMAL_GCLK_MODEL
  logic tmo_pclk_prev_formal = 1'b0;
  logic tmo_pclk_step;
  assign tmo_pclk_step = pclk && !tmo_pclk_prev_formal;
  always_ff @(posedge formal_gclk) tmo_pclk_prev_formal <= pclk;
  always_ff @(posedge formal_gclk) begin
    if (!prst_n) overflow_q <= 1'b0;
    else if (tmo_pclk_step && rx_read && (full || (wlevel >= LVL_W'(DEPTH)))) begin
      overflow_q <= 1'b1;
`ifndef SYNTHESIS
      if (ASSERT_ON_OVERFLOW) assert (1'b0);
`endif
    end
`ifdef PLANT_TMO_OVERFLOW_CLEAR
    else overflow_q <= 1'b0;
`endif
  end
`else
  always_ff @(posedge pclk or negedge prst_n) begin
    if (!prst_n) overflow_q <= 1'b0;
    else if (rx_read && (full || (wlevel >= LVL_W'(DEPTH)))) begin
      overflow_q <= 1'b1;
`ifndef SYNTHESIS
      if (ASSERT_ON_OVERFLOW) assert (1'b0);
`endif
    end
  end
`endif

  // REQ-TIM-002 / D-116: every queued read produces exactly one restart pulse
  // at a UART tick. Multiple reads are distinct FIFO entries, not a coalesced bit.
`ifdef FORMAL
  assert property (@(posedge uclk) disable iff (!urst_n)
    restart |-> (tick && !empty && token_out));
  assert property (@(posedge pclk) disable iff (!prst_n)
    overflow |=> overflow);
  cover property (@(posedge uclk) disable iff (!urst_n)
    rlevel > LVL_W'(1) && restart);
  cover property (@(posedge pclk) disable iff (!prst_n) full && rx_read);
`endif

endmodule

`default_nettype wire
