// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// apb_uart: the top of the APB UART before v1.0 (D-085): one clock, pclk (D-051), and wiring only.
// presetn goes through the reset synchronizer (D-001, D-080); uart_rx through the 2-flop synchronizer, reset to 1, the
// idle line (D-084, D-093). uart_regs holds the registers and the APB slave; uart_baud makes the 16x tick from the
// divisor in use; the TX FIFO takes uart_regs' pushes and feeds the transmitter; the receiver pushes into the RX FIFO,
// which uart_regs reads. The RX FIFO's push comes straight from the receiver: the FIFO stores it when not full or
// beside a pop (D-036), and uart_regs sees the same strobe to set FE, PE or RX_OVR (D-039, D-063). One strobe, rx_rd,
// is both the RX FIFO's pop and the receiver's RX timeout restart (D-047). No loopback mux before v1.0: a CTRL write
// with LOOPBACK 1 gets PSLVERR (D-057), so the line in is always uart_rx (D-052 at v1.0).
// The TX FIFO's two levels and the RX FIFO's write level are not used (D-092 gives both FIFOs the same ports): left
// unconnected under the one lint waiver of rtl/ (conventions rule 20, D-092).
// Parameters: DEPTH (D-040), ADDR_W (D-079); uart_regs and uart_fifo check them at elaboration.
`default_nettype none

module apb_uart #(
  parameter int unsigned DEPTH  = 16,                 // FIFO entries: a power of two, 4 to 256 (D-040)
  parameter int unsigned ADDR_W = 12                  // paddr bits: 5 to 32 (D-079)
) (
  input  logic              pclk,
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
`ifdef FORMAL
  , output logic formal_rst_n
  , output logic formal_tx_idle, formal_rx_idle, formal_tx_empty, formal_rx_empty
  , output logic [16:0] formal_ctrl
  , output logic [15:0] formal_baud
  , output logic [7:0] formal_inten
  , output logic [7:3] formal_sticky
  , output logic [15:0] formal_div_active
`endif
);

  localparam int unsigned LVL_W = $clog2(DEPTH) + 1;

  logic             rst_n;                            // the synchronized reset (D-001)
  logic             rx_s;                             // uart_rx, synchronized
  logic             tick;
  logic             tx_en, rx_en, parity_en, parity_odd, stop2;
  logic [15:0]      div;
  logic             tx_push, tx_full, tx_empty, tx_pop;
  logic [7:0]       tx_wdata, tx_rdata;
  logic             tx_idle, tx_done;
  logic             rx_push, rx_rd, rx_full, rx_empty, rx_idle, rx_tmo_hit;
  logic [9:0]       rx_wdata, rx_rdata;
  logic [LVL_W-1:0] rx_level;

  uart_rst_sync u_rst_sync (.clk(pclk), .arst_n(presetn), .rst_n(rst_n));

  uart_sync2 #(.WIDTH(1), .RST_VAL(1'b1)) u_rx_sync (.clk(pclk), .rst_n(rst_n), .d(uart_rx), .q(rx_s));

  uart_regs #(.DEPTH(DEPTH), .ADDR_W(ADDR_W)) u_regs (
    .clk(pclk), .rst_n(rst_n), .psel(psel), .penable(penable), .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata),
    .prdata(prdata), .pready(pready), .pslverr(pslverr), .tx_en(tx_en), .rx_en(rx_en), .parity_en(parity_en),
    .parity_odd(parity_odd), .stop2(stop2), .div(div), .tx_push(tx_push), .tx_wdata(tx_wdata), .tx_full(tx_full),
    .tx_empty(tx_empty), .rx_rd(rx_rd), .rx_rdata(rx_rdata), .rx_empty(rx_empty), .rx_full(rx_full),
    .rx_level(rx_level), .tx_idle(tx_idle), .tx_done(tx_done), .rx_idle(rx_idle), .rx_push(rx_push),
    .rx_push_err(rx_wdata[9:8]), .rx_tmo_hit(rx_tmo_hit), .irq(irq)
`ifdef FORMAL
    , .formal_ctrl_if012_o(formal_ctrl), .formal_baud_if012_o(formal_baud),
    .formal_inten_if012_o(formal_inten), .formal_sticky_if012_o(formal_sticky)
`endif
  );

  uart_baud u_baud (.clk(pclk), .rst_n(rst_n), .div(div), .tick(tick));

  // Unused FIFO levels, unconnected on purpose (D-092; conventions rule 20).
  /* verilator lint_off PINCONNECTEMPTY */
  uart_fifo #(.DEPTH(DEPTH), .WIDTH(8)) u_tx_fifo (
    .clk(pclk), .rst_n(rst_n), .push(tx_push), .wdata(tx_wdata), .full(tx_full), .wlevel(),
    .pop(tx_pop), .rdata(tx_rdata), .empty(tx_empty), .rlevel()
  );

  uart_fifo #(.DEPTH(DEPTH), .WIDTH(10)) u_rx_fifo (
    .clk(pclk), .rst_n(rst_n), .push(rx_push), .wdata(rx_wdata), .full(rx_full), .wlevel(),
    .pop(rx_rd), .rdata(rx_rdata), .empty(rx_empty), .rlevel(rx_level)
  );
  /* verilator lint_on PINCONNECTEMPTY */

  uart_transmitter u_tx (
    .clk(pclk), .rst_n(rst_n), .tick(tick), .tx_en(tx_en), .parity_en(parity_en), .parity_odd(parity_odd),
    .stop2(stop2), .fifo_empty(tx_empty), .fifo_rdata(tx_rdata), .pop(tx_pop), .tx(uart_tx), .idle(tx_idle),
    .done(tx_done)
  );

  uart_receiver u_rx (
    .clk(pclk), .rst_n(rst_n), .tick(tick), .rx_en(rx_en), .parity_en(parity_en), .parity_odd(parity_odd),
    .stop2(stop2), .rx_s(rx_s), .rx_read(rx_rd), .push(rx_push), .push_data(rx_wdata), .idle(rx_idle),
    .tmo_hit(rx_tmo_hit)
  );

`ifdef FORMAL
  assign formal_rst_n = rst_n;
  assign formal_tx_idle = tx_idle;
  assign formal_rx_idle = rx_idle;
  assign formal_tx_empty = tx_empty;
  assign formal_rx_empty = rx_empty;
  assign formal_div_active = div;
`endif
endmodule

`default_nettype wire
