// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_async_fifo: D-084 Gray-pointer FIFO for unrelated write/read clocks.
// The write side owns binary/Gray write pointers and full; the read side owns
// binary/Gray read pointers and empty. Each side sees the remote pointer only
// after its two-flop synchronizer, so levels are local conservative estimates.
// A remote pop does not clear write-side full until its Gray pointer arrives.
// Storage is written before read and is not reset (D-072, D-093). Empty data is
// zero (D-103). Reset assertion is asynchronous; release must be synchronized
// separately for each clock by uart_rst_sync (D-001, D-080, D-093).
`default_nettype none

module uart_async_fifo #(
  parameter int unsigned DEPTH = 16,                  // entries: power of two, 4 to 256 (D-040)
  parameter int unsigned WIDTH = 8,                   // TX byte or RX byte plus error bits
  localparam int unsigned LVL_W = $clog2(DEPTH) + 1,   // pointer width includes the wrap bit
  localparam int unsigned AW = LVL_W - 1              // memory index width
) (
  input  logic             wclk,
  input  logic             wrst_n,
  input  logic             push,
  input  logic [WIDTH-1:0] wdata,
  output logic             full,
  output logic [LVL_W-1:0] wlevel,
  input  logic             rclk,
  input  logic             rrst_n,
  input  logic             pop,
  output logic [WIDTH-1:0] rdata,
  output logic             empty,
  output logic [LVL_W-1:0] rlevel
`ifdef FORMAL_GCLK_MODEL
  , input logic            formal_gclk
`endif
);

  if (DEPTH < 4 || DEPTH > 256 || (DEPTH & (DEPTH - 1)) != 0) begin : g_chk_depth
    $error("uart_async_fifo: DEPTH must be a power of two from 4 to 256 (D-040)");
  end
  if (WIDTH < 1) begin : g_chk_width
    $error("uart_async_fifo: WIDTH must be at least 1");
  end

  logic [WIDTH-1:0] mem_q [DEPTH];
  logic [LVL_W-1:0] wbin_q, wgray_q;
  logic [LVL_W-1:0] rbin_q, rgray_q;
  (* ASYNC_REG = "TRUE" *) logic [LVL_W-1:0] rgray_wmeta_q, rgray_wsync_q;
  (* ASYNC_REG = "TRUE" *) logic [LVL_W-1:0] wgray_rmeta_q, wgray_rsync_q;
  logic [LVL_W-1:0] rbin_wsync, wbin_rsync;
  logic [LVL_W-1:0] rgray_full_compare;
  logic             push_act, pop_act;
`ifdef FORMAL_GCLK_MODEL
  logic wclk_prev_formal = 1'b0, rclk_prev_formal = 1'b0;
  logic wclk_step, rclk_step;

  // Formal-only discrete-time abstraction: sample each source clock level on
  // one global formal edge and update that domain only on its detected rise.
  // Reset is still checked every global step, modeling its asynchronous assert.
  assign wclk_step = wclk && !wclk_prev_formal;
  assign rclk_step = rclk && !rclk_prev_formal;
  always_ff @(posedge formal_gclk) begin
    wclk_prev_formal <= wclk;
    rclk_prev_formal <= rclk;
  end
`endif

  function automatic logic [LVL_W-1:0] gray_to_bin(input logic [LVL_W-1:0] gray);
    integer i;
    begin
      gray_to_bin[LVL_W-1] = gray[LVL_W-1];
      for (i = LVL_W - 2; i >= 0; i = i - 1)
        gray_to_bin[i] = gray_to_bin[i+1] ^ gray[i];
    end
  endfunction

  // Gray-to-binary is local combinational decode after the synchronized pointer.
  assign rbin_wsync = gray_to_bin(rgray_wsync_q);
  assign wbin_rsync = gray_to_bin(wgray_rsync_q);

  // Full compares the next lap/index position: the two most significant
  // synchronized read Gray bits invert when the write pointer is one FIFO ahead.
  assign rgray_full_compare = {~rgray_wsync_q[LVL_W-1:LVL_W-2], rgray_wsync_q[LVL_W-3:0]};
  assign full  = (wgray_q == rgray_full_compare);
  assign empty = (rgray_q == wgray_rsync_q);
  assign wlevel = wbin_q - rbin_wsync;
  assign rlevel = wbin_rsync - rbin_q;

  // A blocked push/pop is ignored in its own domain. Remote activity only
  // changes these flags after the corresponding synchronized pointer advances.
  assign push_act = push && !full;
  assign pop_act  = pop && !empty;
  assign rdata    = empty ? '0 : mem_q[rbin_q[AW-1:0]];

  // The write port uses only wclk; the read port is an asynchronous head lookup,
  // matching uart_fifo's interface and avoiding an unreset datapath register.
`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (wrst_n && wclk_step && push_act) mem_q[wbin_q[AW-1:0]] <= wdata;
  end
`else
  always_ff @(posedge wclk) begin
    if (push_act) mem_q[wbin_q[AW-1:0]] <= wdata;
  end
`endif

  // Write pointer: binary is local for addressing/levels; Gray crosses domains.
`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (!wrst_n) begin
      wbin_q  <= '0;
      wgray_q <= '0;
    end else if (wclk_step && push_act) begin
      wbin_q  <= wbin_q + LVL_W'(1);
      wgray_q <= (wbin_q + LVL_W'(1)) ^ ((wbin_q + LVL_W'(1)) >> 1);
    end
  end
`else
  always_ff @(posedge wclk or negedge wrst_n) begin
    if (!wrst_n) begin
      wbin_q  <= '0;
      wgray_q <= '0;
    end else if (push_act) begin
      wbin_q  <= wbin_q + LVL_W'(1);
      wgray_q <= (wbin_q + LVL_W'(1)) ^ ((wbin_q + LVL_W'(1)) >> 1);
    end
  end
`endif

  // Read pointer: binary is local for addressing/levels; Gray crosses domains.
`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (!rrst_n) begin
      rbin_q  <= '0;
      rgray_q <= '0;
    end else if (rclk_step && pop_act) begin
      rbin_q  <= rbin_q + LVL_W'(1);
      rgray_q <= (rbin_q + LVL_W'(1)) ^ ((rbin_q + LVL_W'(1)) >> 1);
    end
  end
`else
  always_ff @(posedge rclk or negedge rrst_n) begin
    if (!rrst_n) begin
      rbin_q  <= '0;
      rgray_q <= '0;
    end else if (pop_act) begin
      rbin_q  <= rbin_q + LVL_W'(1);
      rgray_q <= (rbin_q + LVL_W'(1)) ^ ((rbin_q + LVL_W'(1)) >> 1);
    end
  end
`endif

  // Each remote Gray pointer crosses through exactly two destination flops.
`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (!wrst_n) begin
      rgray_wmeta_q <= '0;
      rgray_wsync_q <= '0;
    end else if (wclk_step) begin
      rgray_wmeta_q <= rgray_q;
      rgray_wsync_q <= rgray_wmeta_q;
    end
  end
`else
  always_ff @(posedge wclk or negedge wrst_n) begin
    if (!wrst_n) begin
      rgray_wmeta_q <= '0;
      rgray_wsync_q <= '0;
    end else begin
      rgray_wmeta_q <= rgray_q;
      rgray_wsync_q <= rgray_wmeta_q;
    end
  end
`endif

`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (!rrst_n) begin
      wgray_rmeta_q <= '0;
      wgray_rsync_q <= '0;
    end else if (rclk_step) begin
      wgray_rmeta_q <= wgray_q;
      wgray_rsync_q <= wgray_rmeta_q;
    end
  end
`else
  always_ff @(posedge rclk or negedge rrst_n) begin
    if (!rrst_n) begin
      wgray_rmeta_q <= '0;
      wgray_rsync_q <= '0;
    end else begin
      wgray_rmeta_q <= wgray_q;
      wgray_rsync_q <= wgray_rmeta_q;
    end
  end
`endif

  // REQ-NF-002 / REQ-IF-005 and -007 safety checks: Gray pointers change at
  // most one bit per local transfer, blocked operations hold their pointer,
  // and the boundary/wrap states remain reachable for directed coverage.
`ifdef FORMAL
  property p_wgray_one_bit;
    @(posedge wclk) disable iff (!wrst_n) $onehot0(wgray_q ^ $past(wgray_q));
  endproperty
  property p_rgray_one_bit;
    @(posedge rclk) disable iff (!rrst_n) $onehot0(rgray_q ^ $past(rgray_q));
  endproperty
  assert property (p_wgray_one_bit);
  assert property (p_rgray_one_bit);
  assert property (@(posedge wclk) disable iff (!wrst_n) push && full |=> $stable(wbin_q));
  assert property (@(posedge rclk) disable iff (!rrst_n) pop && empty |=> $stable(rbin_q));
  cover property (@(posedge wclk) disable iff (!wrst_n) full);
  cover property (@(posedge rclk) disable iff (!rrst_n) pop_act && (&rbin_q[AW-1:0]));
`endif

endmodule

`default_nettype wire
