// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`default_nettype none

// APB-caused side-effect proof for REQ-ERR-007 and REQ-IF-012.
//
// Scope is intentionally exact: rejected and noncompleted APB transfers do
// not write APB-owned CTRL/BAUDDIV/INT_EN/sticky state, do not clear sticky
// state, and do not issue APB TX-push or RX-pop strobes. Independent UART
// receive/event sources may still change FIFO contents or set sticky bits;
// those source effects are not attributed to an APB transfer here. This
// harness does not prove FIFO storage, pointer, occupancy, or status-flag
// behavior. The FIFO's independent safety proof and integration checks remain
// separate evidence.
module apb_side_effects_formal (
  (* gclk *) input logic pclk,
  input logic psel, penable, pwrite,
  input logic [11:0] paddr,
  input logic [31:0] pwdata,
  input logic baud_apply_done,
  input logic tx_full, tx_empty, rx_empty, rx_full,
  input logic [9:0] rx_rdata,
  input logic [2:0] rx_level,
  input logic tx_idle, tx_done, rx_idle, rx_push,
  input logic [1:0] rx_push_err,
  input logic event_rxovr, event_fe, event_pe, rx_tmo_hit
);
  localparam int unsigned DEPTH = 4;
  localparam int unsigned ADDR_W = 12;

  logic rst_n = 1'b0;
  logic [31:0] prdata;
  logic pready, pslverr;
  logic tx_en, rx_en, parity_en, parity_odd, stop2;
  logic [15:0] div;
  logic [16:0] ctrl_value;
  logic tx_push, rx_rd, irq;
  logic [7:0] tx_wdata;

  wire access_complete = psel && penable && pready;
  wire sel_tx = paddr == ADDR_W'(uart_regs_pkg::TXDATA_OFF);
  wire sel_rx = paddr == ADDR_W'(uart_regs_pkg::RXDATA_OFF);
  wire sel_ctrl = paddr == ADDR_W'(uart_regs_pkg::CTRL_OFF);
  wire sel_baud = paddr == ADDR_W'(uart_regs_pkg::BAUDDIV_OFF);
  wire sel_inten = paddr == ADDR_W'(uart_regs_pkg::INT_EN_OFF);
  wire sel_int_status = paddr == ADDR_W'(uart_regs_pkg::INT_STATUS_OFF);
  wire [uart_regs_pkg::CTRL_RX_THR_W-1:0] wr_thr =
      pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: uart_regs_pkg::CTRL_RX_THR_W];
  wire expected_write_error =
      !(sel_tx || sel_ctrl || sel_baud || sel_inten || sel_int_status) ||
      (sel_baud && (pwdata[15:0] == 16'b0)) ||
      (sel_ctrl && ((wr_thr == '0) || (wr_thr > uart_regs_pkg::CTRL_RX_THR_W'(DEPTH))));
  wire expected_read_error = !(sel_rx || (paddr == ADDR_W'(uart_regs_pkg::STATUS_OFF)) ||
      sel_ctrl || sel_baud || sel_inten || sel_int_status ||
      (paddr == ADDR_W'(uart_regs_pkg::VERSION_OFF)));
  wire rejected_access = psel && penable &&
      (pwrite ? expected_write_error : expected_read_error);

  always_ff @(posedge pclk) rst_n <= 1'b1;

  uart_regs #(.DEPTH(DEPTH), .ADDR_W(ADDR_W), .CDC_MODE(1'b1)) dut (
    .clk(pclk), .rst_n(rst_n),
    .psel(psel), .penable(penable), .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata),
    .prdata(prdata), .pready(pready), .pslverr(pslverr),
    .tx_en(tx_en), .rx_en(rx_en), .parity_en(parity_en), .parity_odd(parity_odd),
    .stop2(stop2), .div(div), .ctrl_value(ctrl_value), .baud_apply_done(baud_apply_done),
    .tx_push(tx_push), .tx_wdata(tx_wdata), .tx_full(tx_full), .tx_empty(tx_empty),
    .rx_rd(rx_rd), .rx_rdata(rx_rdata), .rx_empty(rx_empty), .rx_full(rx_full),
    .rx_level(rx_level), .tx_idle(tx_idle), .tx_done(tx_done), .rx_idle(rx_idle),
    .rx_push(rx_push), .rx_push_err(rx_push_err), .event_rxovr(event_rxovr),
    .event_fe(event_fe), .event_pe(event_pe), .rx_tmo_hit(rx_tmo_hit), .irq(irq)
  );

  logic state_valid = 1'b0;
  logic rejected_prev = 1'b0;
  logic noncomplete_prev = 1'b0;
  logic [16:0] ctrl_prev = '0;
  logic [15:0] baud_prev = '0;
  logic [7:0] inten_prev = '0;
  logic [7:3] sticky_prev = '0;
  logic [7:3] sets_prev = '0;
  logic reset_check_pending = 1'b0;

  always_ff @(posedge pclk) begin
    if (!rst_n) begin
      reset_check_pending <= 1'b1;
    end else if (reset_check_pending) begin : req_rst_001_register_reset_values
      assert (dut.ctrl_q == uart_regs_pkg::CTRL_RST[16:0]);
      assert (dut.baud_q == uart_regs_pkg::BAUDDIV_RST[15:0]);
      assert (dut.inten_q == uart_regs_pkg::INT_EN_RST[7:0]);
      assert (dut.sticky_q == uart_regs_pkg::INT_STATUS_RST[7:3]);
      assert (!dut.pend_q);
      assert (div == uart_regs_pkg::BAUDDIV_RST[15:0]);
      assert (!irq);
      reset_check_pending <= 1'b0;
    end

    if (rst_n) begin
      if (rejected_access) begin : req_err_007_rejected_strobes
        assert (pslverr);
        assert (!dut.wr_ok && !tx_push && !rx_rd);
      end
      if (!access_complete) begin : req_if_012_noncomplete_strobes
        assert (!dut.wr_ok && !tx_push && !rx_rd);
      end

      if (state_valid && rejected_prev) begin : req_err_007_rejected_register_state
        assert (dut.ctrl_q == ctrl_prev);
        assert (dut.baud_q == baud_prev);
        assert (dut.inten_q == inten_prev);
        assert (dut.sticky_q == (sticky_prev | sets_prev));
      end
      if (state_valid && noncomplete_prev) begin : req_if_012_noncomplete_register_state
        assert (dut.ctrl_q == ctrl_prev);
        assert (dut.baud_q == baud_prev);
        assert (dut.inten_q == inten_prev);
        assert (dut.sticky_q == (sticky_prev | sets_prev));
      end

      state_valid <= 1'b1;
      rejected_prev <= rejected_access;
      noncomplete_prev <= !access_complete;
      ctrl_prev <= dut.ctrl_q;
      baud_prev <= dut.baud_q;
      inten_prev <= dut.inten_q;
      sticky_prev <= dut.sticky_q;
      sets_prev <= dut.sets;
    end else begin
      state_valid <= 1'b0;
      rejected_prev <= 1'b0;
      noncomplete_prev <= 1'b0;
      ctrl_prev <= '0;
      baud_prev <= '0;
      inten_prev <= '0;
      sticky_prev <= '0;
      sets_prev <= '0;
    end

    cover (rst_n && rejected_access);
    cover (rst_n && psel && !penable);
    cover (rst_n && psel && penable && pwrite && sel_tx && tx_push);
    cover (rst_n && psel && penable && !pwrite && sel_rx && rx_rd);
  end
endmodule

`default_nettype wire
