// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// apb_uart v1.0: APB/register logic in pclk and UART engines in clk_uart
// (D-051, D-054, D-080, D-084, D-085). Each domain has its own reset
// synchronizer. Only the Gray-pointer FIFOs, bundled-data mailboxes, sticky
// restart handshake, synchronized RX pin/status levels, and counted event
// FIFOs cross the clock boundary. See D-114/D-115 and docs/v1_0_cdc_rows.md.
`default_nettype none

module apb_uart #(
  parameter int unsigned DEPTH  = 16,
  parameter int unsigned ADDR_W = 12,
  parameter bit TMO_ASSERT_ON_OVERFLOW = 1'b1
) (
  input  logic              pclk,
  input  logic              clk_uart,
  input  logic              presetn,
  input  logic              psel,
  input  logic              penable,
  input  logic              pwrite,
  input  logic [ADDR_W-1:0] paddr,
  input  logic [31:0]       pwdata,
  output logic [31:0]       prdata,
  output logic              pready,
  output logic              pslverr,
  input  logic              uart_rx,
  output logic              uart_tx,
  output logic              irq
);

  localparam int unsigned LVL_W = $clog2(DEPTH) + 1;

  logic p_rst_n, u_rst_n;
  logic [16:0] ctrl_p, ctrl_u;
  logic [15:0] div_p, div_u;
  logic loopback_q;
  logic tx_en_u, rx_en_u, parity_en_u, parity_odd_u, stop2_u;
  logic tx_push, tx_full, tx_empty_p, tx_empty_u, tx_pop;
  logic [7:0] tx_wdata, tx_rdata;
  logic [LVL_W-1:0] tx_wlevel, tx_rlevel;
  logic tx_idle, tx_idle_p, tx_done, tick;
  logic rx_push, rx_full_u, rx_full_p, rx_empty_p, rx_idle, rx_idle_p, rx_tmo_hit_u, rx_tmo_hit_p;
  logic rx_rd, rx_restart;
  logic rx_restart_overflow;
  logic [9:0] rx_wdata, rx_rdata;
  logic [LVL_W-1:0] rx_wlevel, rx_level;
  logic rx_pin_sync, rx_line, tx_line, tx_pin;
  logic evt_ovr_u, evt_fe_u, evt_pe_u;
  logic evt_ovr_p, evt_fe_p, evt_pe_p, evt_done_p;
  logic evt_overflow_ovr, evt_overflow_fe, evt_overflow_pe, evt_overflow_done;
  logic baud_mailbox_done;

  uart_rst_sync u_pclk_reset (.clk(pclk), .arst_n(presetn), .rst_n(p_rst_n));
  uart_rst_sync u_uart_reset (.clk(clk_uart), .arst_n(presetn), .rst_n(u_rst_n));

  /* verilator lint_off PINCONNECTEMPTY */
  uart_regs #(.DEPTH(DEPTH), .ADDR_W(ADDR_W), .CDC_MODE(1'b1)) u_regs (
    .clk(pclk), .rst_n(p_rst_n), .psel(psel), .penable(penable), .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata),
    .prdata(prdata), .pready(pready), .pslverr(pslverr), .tx_en(), .rx_en(), .parity_en(), .parity_odd(), .stop2(),
    .div(div_p), .ctrl_value(ctrl_p), .baud_apply_done(baud_mailbox_done),
    .tx_push(tx_push), .tx_wdata(tx_wdata), .tx_full(tx_full), .tx_empty(tx_empty_p),
    .rx_rd(rx_rd), .rx_rdata(rx_rdata), .rx_empty(rx_empty_p), .rx_full(rx_full_p), .rx_level(rx_level),
    .tx_idle(tx_idle_p), .tx_done(evt_done_p), .rx_idle(rx_idle_p), .rx_push(1'b0), .rx_push_err(2'b00),
    .event_rxovr(evt_ovr_p), .event_fe(evt_fe_p), .event_pe(evt_pe_p), .rx_tmo_hit(rx_tmo_hit_p), .irq(irq)
  );

  // CTRL is accepted atomically in clk_uart. LOOPBACK itself applies only
  // while both engines are IDLE, as required by D-083.
  uart_cfg_cdc #(.WIDTH(17), .RESET_VALUE(uart_regs_pkg::CTRL_RST[16:0])) u_ctrl_cdc (
    .sclk(pclk), .srst_n(p_rst_n), .source_value(ctrl_p), .source_done(),
    .dclk(clk_uart), .drst_n(u_rst_n), .apply_enable(tx_idle && rx_idle), .dest_value(ctrl_u)
  );
  /* verilator lint_on PINCONNECTEMPTY */

  uart_cfg_cdc #(.WIDTH(16), .RESET_VALUE(uart_regs_pkg::BAUDDIV_RST[15:0])) u_baud_cdc (
    .sclk(pclk), .srst_n(p_rst_n), .source_value(div_p), .source_done(baud_mailbox_done),
    .dclk(clk_uart), .drst_n(u_rst_n), .apply_enable(tx_idle && rx_idle), .dest_value(div_u)
  );

  always_comb begin
    tx_en_u      = ctrl_u[uart_regs_pkg::CTRL_TX_EN_LSB];
    rx_en_u      = ctrl_u[uart_regs_pkg::CTRL_RX_EN_LSB];
    parity_en_u  = ctrl_u[uart_regs_pkg::CTRL_PARITY_EN_LSB];
    parity_odd_u = ctrl_u[uart_regs_pkg::CTRL_PARITY_ODD_LSB];
    stop2_u      = ctrl_u[uart_regs_pkg::CTRL_STOP2_LSB];
  end

  always_ff @(posedge clk_uart or negedge u_rst_n) begin
    if (!u_rst_n) loopback_q <= 1'b0;
    else if (tx_idle && rx_idle) loopback_q <= ctrl_u[uart_regs_pkg::CTRL_LOOPBACK_LSB];
  end

  uart_sync2 #(.WIDTH(1), .RST_VAL(1'b1)) u_rx_pin_sync (
    .clk(clk_uart), .rst_n(u_rst_n), .d(uart_rx), .q(rx_pin_sync)
  );

  assign rx_line = loopback_q ? tx_line : rx_pin_sync;
  uart_baud u_baud (.clk(clk_uart), .rst_n(u_rst_n), .div(div_u), .tick(tick));

  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(8)) u_tx_fifo (
    .wclk(pclk), .wrst_n(p_rst_n), .push(tx_push), .wdata(tx_wdata), .full(tx_full), .wlevel(tx_wlevel),
    .rclk(clk_uart), .rrst_n(u_rst_n), .pop(tx_pop), .rdata(tx_rdata), .empty(tx_empty_u), .rlevel(tx_rlevel)
  );
  assign tx_empty_p = (tx_wlevel == '0);

  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(10)) u_rx_fifo (
    .wclk(clk_uart), .wrst_n(u_rst_n), .push(rx_push && !rx_full_u), .wdata(rx_wdata),
    .full(rx_full_u), .wlevel(rx_wlevel), .rclk(pclk), .rrst_n(p_rst_n), .pop(rx_rd),
    .rdata(rx_rdata), .empty(rx_empty_p), .rlevel(rx_level)
  );

  uart_sync2 #(.WIDTH(1), .RST_VAL(1'b0)) u_rx_full_status_sync (
    .clk(pclk), .rst_n(p_rst_n), .d(rx_full_u), .q(rx_full_p)
  );
  uart_sync2 #(.WIDTH(1), .RST_VAL(1'b1)) u_tx_idle_sync (
    .clk(pclk), .rst_n(p_rst_n), .d(tx_idle), .q(tx_idle_p)
  );
  uart_sync2 #(.WIDTH(1), .RST_VAL(1'b0)) u_rx_idle_sync (
    .clk(pclk), .rst_n(p_rst_n), .d(rx_idle), .q(rx_idle_p)
  );
  uart_sync2 #(.WIDTH(1), .RST_VAL(1'b0)) u_rx_tmo_sync (
    .clk(pclk), .rst_n(p_rst_n), .d(rx_tmo_hit_u), .q(rx_tmo_hit_p)
  );

  uart_tmo_restart_cdc #(.ASSERT_ON_OVERFLOW(TMO_ASSERT_ON_OVERFLOW)) u_tmo_restart_cdc (
    .pclk(pclk), .prst_n(p_rst_n), .rx_read(rx_rd),
    .uclk(clk_uart), .urst_n(u_rst_n), .tick(tick), .restart(rx_restart), .overflow(rx_restart_overflow)
  );

  uart_transmitter u_tx (
    .clk(clk_uart), .rst_n(u_rst_n), .tick(tick), .tx_en(tx_en_u), .parity_en(parity_en_u),
    .parity_odd(parity_odd_u), .stop2(stop2_u), .loopback(loopback_q), .fifo_empty(tx_empty_u),
    .fifo_rdata(tx_rdata), .pop(tx_pop), .tx(tx_pin), .tx_internal(tx_line), .idle(tx_idle), .done(tx_done)
  );

  uart_receiver u_rx (
    .clk(clk_uart), .rst_n(u_rst_n), .tick(tick), .rx_en(rx_en_u), .parity_en(parity_en_u),
    .parity_odd(parity_odd_u), .stop2(stop2_u), .rx_s(rx_line), .rx_read(rx_restart),
    .push(rx_push), .push_data(rx_wdata), .idle(rx_idle), .tmo_hit(rx_tmo_hit_u)
  );

  assign evt_ovr_u = rx_push && rx_full_u;
  assign evt_fe_u  = rx_push && !rx_full_u && rx_wdata[8];
  assign evt_pe_u  = rx_push && !rx_full_u && rx_wdata[9];

  uart_event_cdc u_evt_ovr (.sclk(clk_uart), .srst_n(u_rst_n), .event_in(evt_ovr_u),
    .overflow(evt_overflow_ovr), .dclk(pclk), .drst_n(p_rst_n), .event_out(evt_ovr_p));
  uart_event_cdc u_evt_fe (.sclk(clk_uart), .srst_n(u_rst_n), .event_in(evt_fe_u),
    .overflow(evt_overflow_fe), .dclk(pclk), .drst_n(p_rst_n), .event_out(evt_fe_p));
  uart_event_cdc u_evt_pe (.sclk(clk_uart), .srst_n(u_rst_n), .event_in(evt_pe_u),
    .overflow(evt_overflow_pe), .dclk(pclk), .drst_n(p_rst_n), .event_out(evt_pe_p));
  uart_event_cdc u_evt_done (.sclk(clk_uart), .srst_n(u_rst_n), .event_in(tx_done),
    .overflow(evt_overflow_done), .dclk(pclk), .drst_n(p_rst_n), .event_out(evt_done_p));

  assign uart_tx = tx_pin;

  // Event overflow state is intentionally internal to the RTL interface. The
  // default assertions in uart_event_cdc make any no-loss claim conditional on
  // the queues not overflowing (D-114); these reductions keep all four status
  // flags visible to formal/debug without adding software-visible registers.
  logic any_event_overflow;
  assign any_event_overflow = evt_overflow_ovr | evt_overflow_fe | evt_overflow_pe | evt_overflow_done |
                              rx_restart_overflow;

`ifndef SYNTHESIS
  always_ff @(posedge clk_uart) begin
    // Cross-domain flags and levels are meaningful after both resets release.
    if (p_rst_n && u_rst_n) begin
      if (TMO_ASSERT_ON_OVERFLOW) assert (!any_event_overflow);
      assert (tx_rlevel <= LVL_W'(DEPTH));
      assert (rx_wlevel <= LVL_W'(DEPTH));
    end
  end
`endif
`ifdef FORMAL
  assert property (@(posedge clk_uart) disable iff (!u_rst_n)
    $changed(loopback_q) |-> $past(tx_idle && rx_idle));
  cover property (@(posedge pclk) disable iff (!p_rst_n)
    psel && penable && pwrite && tx_full && paddr == ADDR_W'(uart_regs_pkg::TXDATA_OFF));
  cover property (@(posedge clk_uart) disable iff (!u_rst_n)
    rx_push && rx_full_u);
  cover property (@(posedge clk_uart) disable iff (!u_rst_n)
    rx_push && !rx_full_u && rx_wdata[8]);
  // Explicit top-level bindings keep CDC-instance scenarios visible in the
  // integrated coverage report, which omits child-module cover points.
  cover property (@(posedge pclk) disable iff (!p_rst_n)
    u_baud_cdc.req_q && (div_p != u_baud_cdc.sent_q));
  cover property (@(posedge pclk) disable iff (!p_rst_n)
    u_tmo_restart_cdc.u_read_events.wlevel >= 5'd2);
`endif

endmodule

`default_nettype wire
