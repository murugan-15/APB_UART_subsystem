// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module func007_irq_mask_top(input wire pclk);
  localparam int unsigned DEPTH = 4;
  localparam int unsigned LVL_W = $clog2(DEPTH) + 1;
  localparam int unsigned THR_W = uart_regs_pkg::CTRL_RX_THR_W;

  (* anyseq *) reg rst_n, psel, penable, pwrite;
  (* anyseq *) reg [11:0] paddr;
  (* anyseq *) reg [31:0] pwdata;
  (* anyseq *) reg [9:0] rx_rdata;
  (* anyseq *) reg tx_full, tx_empty, rx_empty, rx_full;
  (* anyseq *) reg [LVL_W-1:0] rx_level;
  (* anyseq *) reg tx_idle, tx_done, rx_idle, rx_push;
  (* anyseq *) reg [1:0] rx_push_err;
  (* anyseq *) reg rx_tmo_hit;

  wire [31:0] prdata;
  wire pready, pslverr, tx_en, rx_en, parity_en, parity_odd, stop2;
  wire [15:0] div;
  wire tx_push, rx_rd, irq;
  wire [7:0] tx_wdata;
  wire [16:0] ctrl_q;
  wire [7:0] inten_q;
  wire [7:3] sticky_q;

  uart_regs #(.DEPTH(DEPTH), .ADDR_W(12)) dut (
    .clk(pclk), .rst_n(rst_n), .psel(psel), .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .prdata(prdata),
    .pready(pready), .pslverr(pslverr), .tx_en(tx_en), .rx_en(rx_en),
    .parity_en(parity_en), .parity_odd(parity_odd), .stop2(stop2), .div(div),
    .tx_push(tx_push), .tx_wdata(tx_wdata), .tx_full(tx_full), .tx_empty(tx_empty),
    .rx_rd(rx_rd), .rx_rdata(rx_rdata), .rx_empty(rx_empty), .rx_full(rx_full),
    .rx_level(rx_level), .tx_idle(tx_idle), .tx_done(tx_done), .rx_idle(rx_idle),
    .rx_push(rx_push), .rx_push_err(rx_push_err), .rx_tmo_hit(rx_tmo_hit),
    .irq(irq), .formal_ctrl_o(ctrl_q), .formal_inten_o(inten_q),
    .formal_sticky_o(sticky_q)
  );

  wire [THR_W-1:0] threshold = ctrl_q[uart_regs_pkg::CTRL_RX_THR_LSB +: THR_W];
  wire [THR_W-1:0] rx_level_ext = THR_W'(rx_level);
  wire [2:0] live_ref = {rx_tmo_hit && !rx_empty, rx_level_ext >= threshold, tx_empty};
  wire [7:0] int_status_ref = {sticky_q, live_ref};
  wire irq_ref = |(int_status_ref & inten_q);

  reg reset_seen = 1'b0;
  always @(posedge pclk) begin
    if (!reset_seen) assume (!rst_n);
    reset_seen <= reset_seen || !rst_n;
    if (reset_seen && rst_n) assert (irq == irq_ref);
    cover (reset_seen && rst_n && inten_q[0] && tx_empty && !(|live_ref[2:1]) && !(|sticky_q));
    cover (reset_seen && rst_n && inten_q[1] && threshold != 0 && rx_level_ext == threshold && !tx_empty
           && !(rx_tmo_hit && !rx_empty) && !(|sticky_q));
    cover (reset_seen && rst_n && inten_q[1] && threshold != 0 && rx_level_ext + THR_W'(1) == threshold
           && !tx_empty && !(rx_tmo_hit && !rx_empty) && !(|sticky_q));
  end
endmodule
