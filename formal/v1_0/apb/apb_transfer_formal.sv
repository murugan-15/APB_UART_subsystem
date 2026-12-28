// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`default_nettype none

// Requirement-level APB proof for the v1.0 register slave.
//
// Scope:
//   * REQ-IF-001: PREADY is asserted in every APB Access cycle.
//   * REQ-IF-010: PSLVERR is low outside a completed Access cycle, including
//     reset and Setup/idle.
//   * REQ-FUNC-007: irq equals the independently modeled masked live and sticky
//     sources. The model decodes APB writes and source events without reading
//     DUT irq/live.
//   * REQ-IF-012 (partial register-slave scope): noncompleting cycles do not
//     update CTRL, BAUDDIV, INT_EN, sticky bits except independent event sets,
//     or assert TX push/RX pop. This does not prove FIFO pointers or entries.
//   * REQ-ERR-007 (partial register-slave scope): a rejected Access does not
//     update APB-owned registers or assert TX push/RX pop. This does not prove
//     FIFO pointers or entries.
//
// There are no assumptions on APB pins, address/data, FIFO flags, or event
// inputs. pclk is the SBY global proof clock. tx_full/rx_* are abstract
// register-slave inputs here; the TX-full cover is an interface-state cover,
// not a proof that an attached FIFO reaches full. FIFO reachability remains a
// separate integration/coverage obligation.
module apb_transfer_formal(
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
  localparam int unsigned LVL_W = $clog2(DEPTH) + 1;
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
  wire sel_status = paddr == ADDR_W'(uart_regs_pkg::STATUS_OFF);
  wire sel_ctrl = paddr == ADDR_W'(uart_regs_pkg::CTRL_OFF);
  wire sel_baud = paddr == ADDR_W'(uart_regs_pkg::BAUDDIV_OFF);
  wire sel_inten = paddr == ADDR_W'(uart_regs_pkg::INT_EN_OFF);
  wire sel_int_status = paddr == ADDR_W'(uart_regs_pkg::INT_STATUS_OFF);
  wire sel_version = paddr == ADDR_W'(uart_regs_pkg::VERSION_OFF);
  wire [uart_regs_pkg::CTRL_RX_THR_W-1:0] wr_thr =
      pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: uart_regs_pkg::CTRL_RX_THR_W];

  // Independent v1.0 APB rejection decode. LOOPBACK=1 is intentionally legal
  // in CDC mode; RX_THR=0 or RX_THR>DEPTH remains illegal.
  wire expected_write_error =
      !(sel_tx || sel_ctrl || sel_baud || sel_inten || sel_int_status) ||
      (sel_baud && (pwdata[15:0] == 16'b0)) ||
      (sel_ctrl && ((wr_thr == '0) || (wr_thr > uart_regs_pkg::CTRL_RX_THR_W'(DEPTH))));
  wire expected_read_error =
      !(sel_rx || sel_status || sel_ctrl || sel_baud || sel_inten || sel_int_status || sel_version);
  wire expected_error = pwrite ? expected_write_error : expected_read_error;
  wire rejected_access = psel && penable && expected_error;
  wire model_write_ok = access_complete && pwrite && !expected_write_error;

  // Independent IRQ reference state. These are ghost registers updated from
  // APB pins and source inputs. No DUT live bit or irq output feeds this model.
  logic [16:0] model_ctrl = uart_regs_pkg::CTRL_RST[16:0];
  logic [15:0] model_baud = uart_regs_pkg::BAUDDIV_RST[15:0];
  logic model_baud_pend = 1'b0;
  logic [7:0] model_inten = uart_regs_pkg::INT_EN_RST[7:0];
  logic [7:3] model_sticky = uart_regs_pkg::INT_STATUS_RST[7:3];
  wire [2:0] model_live = {
    rx_tmo_hit && !rx_empty,
    (rx_level >= model_ctrl[uart_regs_pkg::CTRL_RX_THR_LSB +: uart_regs_pkg::CTRL_RX_THR_W]),
    tx_empty
  };
  wire [7:3] model_sets = {
    tx_done,
    event_pe,
    event_fe,
    event_rxovr,
    model_write_ok && sel_tx && tx_full
  };
  wire [7:0] model_irq_sources = {model_sticky, model_live};
  wire model_irq = |(model_irq_sources & model_inten);

  always_ff @(posedge pclk or negedge rst_n) begin
    if (!rst_n) begin
      model_ctrl <= uart_regs_pkg::CTRL_RST[16:0];
      model_baud <= uart_regs_pkg::BAUDDIV_RST[15:0];
      model_baud_pend <= 1'b0;
      model_inten <= uart_regs_pkg::INT_EN_RST[7:0];
      model_sticky <= uart_regs_pkg::INT_STATUS_RST[7:3];
    end else begin
      if (model_write_ok && sel_ctrl)
        model_ctrl <= pwdata[16:0] & uart_regs_pkg::CTRL_MASK[16:0];
      if (model_write_ok && sel_baud) begin
        model_baud <= pwdata[15:0];
        model_baud_pend <= 1'b1;
      end else if (baud_apply_done) begin
        model_baud_pend <= 1'b0;
      end
      if (model_write_ok && sel_inten)
        model_inten <= pwdata[7:0];
      model_sticky <= (model_sticky & ~((model_write_ok && sel_int_status) ? pwdata[7:3] : 5'b0))
                      | model_sets;
    end
  end

  // Establish reset for the first proof edge, then leave all APB/source inputs
  // unconstrained. No environment assumption is needed for these properties.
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

  // Snapshot APB-owned state before each edge. The sticky equation includes
  // independently sourced sets, which are allowed even during a rejected APB
  // transfer; an APB W1C clear is not allowed on such a transfer.
  logic state_valid = 1'b0;
  logic rejected_prev = 1'b0;
  logic noncomplete_prev = 1'b0;
  logic [16:0] ctrl_prev = '0;
  logic [15:0] baud_prev = '0;
  logic [7:0] inten_prev = '0;
  logic [7:3] sticky_prev = '0;
  logic [7:3] sets_prev = '0;

  always_ff @(posedge pclk) begin
    // REQ-IF-001. No reset exemption: every Access must be ready.
    begin : req_if_001_pready_on_access
      assert (!(psel && penable) || pready);
    end

    // REQ-IF-010. PSLVERR is never asserted outside the last cycle of a
    // transfer, including reset. PREADY is separately checked on every Access.
    begin : req_if_010_error_only_on_complete_access
      assert (access_complete || !pslverr);
    end

    if (rst_n) begin
      // This also checks the independently decoded rejected-access predicate
      // against the DUT's error indication before checking its side effects.
      if (rejected_access) begin : req_err_007_reject_and_no_strobes
        assert (pslverr);
        assert (!dut.wr_ok);
        assert (!tx_push);
        assert (!rx_rd);
      end

      if (state_valid && rejected_prev) begin : req_err_007_apb_state_unchanged
        assert (dut.ctrl_q == ctrl_prev);
        assert (dut.baud_q == baud_prev);
        assert (dut.inten_q == inten_prev);
        assert (dut.sticky_q == (sticky_prev | sets_prev));
      end

      // REQ-IF-012 register-slave portion. Noncompleting cycles have no APB
      // write/clear side effects; source event sets remain permitted. This
      // proves write strobes and register state only, not actual FIFO storage.
      if (state_valid && noncomplete_prev) begin : req_if_012_noncomplete_state_unchanged
        assert (dut.ctrl_q == ctrl_prev);
        assert (dut.baud_q == baud_prev);
        assert (dut.inten_q == inten_prev);
        assert (dut.sticky_q == (sticky_prev | sets_prev));
      end
      if (!access_complete) begin : req_if_012_no_fifo_side_effect_strobes
        assert (!tx_push);
        assert (!rx_rd);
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

    // REQ-FUNC-007 uses only the ghost registers above and independent input
    // sources. It is checked every cycle, including reset (INT_EN resets 0).
    assert (irq == model_irq);
    assert (dut.baud_q == model_baud);
    assert (dut.pend_q == model_baud_pend);

    // Reachable interface transactions keep the safety assertions from being
    // vacuous. tx_full is an unconstrained slave input in this harness.
    cover (psel && penable && pwrite && sel_tx && tx_full);
    cover (rejected_access);
    cover (psel && penable && !pwrite && !expected_read_error);
    cover (model_write_ok && sel_baud);
    cover (model_baud_pend && baud_apply_done);
  end
endmodule

`default_nettype wire
