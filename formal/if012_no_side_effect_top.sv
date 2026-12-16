// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module if012_no_side_effect_top(input wire pclk);
  localparam DEPTH=4;
  (* anyseq *) reg rst_n, psel, penable, pwrite;
  (* anyseq *) reg [11:0] paddr;
  (* anyseq *) reg [31:0] pwdata;
  (* anyseq *) reg tx_idle, rx_idle, tx_done, rx_push, rx_tmo_hit;
  (* anyseq *) reg tx_pop;
  (* anyseq *) reg [9:0] rx_data;
  wire [31:0] prdata;
  wire pready, pslverr, tx_en, rx_en, parity_en, parity_odd, stop2, tx_push, rx_rd, irq;
  wire [15:0] div, baud_q, div_q;
  wire pend_q;
  wire [7:0] tx_wdata, tx_data;
  wire [9:0] rx_rdata;
  wire tx_full, tx_empty, rx_full, rx_empty;
  wire [2:0] rx_level;
  wire [16:0] ctrl;
  wire [15:0] baud;
  wire [7:0] inten;
  wire [7:3] sticky;
  wire [2:0] txwr, txrd, rxwr, rxrdptr;
  wire [31:0] txmem;
  wire [39:0] rxmem;
  uart_regs #(.DEPTH(DEPTH), .ADDR_W(12)) regs (
    .clk(pclk), .rst_n(rst_n), .psel(psel), .penable(penable), .pwrite(pwrite),
    .paddr(paddr), .pwdata(pwdata), .prdata(prdata), .pready(pready), .pslverr(pslverr),
    .tx_en(tx_en), .rx_en(rx_en), .parity_en(parity_en), .parity_odd(parity_odd),
    .stop2(stop2), .div(div), .tx_push(tx_push), .tx_wdata(tx_wdata), .tx_full(tx_full),
    .tx_empty(tx_empty), .rx_rd(rx_rd), .rx_rdata(rx_rdata), .rx_empty(rx_empty),
    .rx_full(rx_full), .rx_level(rx_level), .tx_idle(tx_idle), .tx_done(tx_done),
    .rx_idle(rx_idle), .rx_push(rx_push), .rx_push_err(rx_data[9:8]), .rx_tmo_hit(rx_tmo_hit), .formal_ctrl_if012_o(ctrl), .formal_baud_if012_o(baud),
    .formal_inten_if012_o(inten), .formal_sticky_if012_o(sticky)

  );
  uart_fifo #(.DEPTH(DEPTH), .WIDTH(8)) txfifo (
    .clk(pclk), .rst_n(rst_n), .push(tx_push), .wdata(tx_wdata),
    .full(tx_full), .wlevel(), .pop(tx_pop), .rdata(tx_data), .empty(tx_empty), .rlevel(),
    .formal_wr_o(txwr), .formal_rd_o(txrd), .formal_mem_o(txmem)
  );
  uart_fifo #(.DEPTH(DEPTH), .WIDTH(10)) rxfifo (
    .clk(pclk), .rst_n(rst_n), .push(rx_push), .wdata(rx_data),
    .full(rx_full), .wlevel(), .pop(rx_rd), .rdata(rx_rdata), .empty(rx_empty), .rlevel(rx_level),
    .formal_wr_o(rxwr), .formal_rd_o(rxrdptr), .formal_mem_o(rxmem)
  );
  reg reset_seen = 0;
  always @(posedge pclk) begin
    if (!reset_seen) assume(!rst_n);
    reset_seen <= reset_seen || !rst_n;
  end


  wire done = psel && penable && pready;
  always @(posedge pclk) begin
    cover(reset_seen && rst_n && !psel && !penable && tx_full && !sticky[3]);
    cover(reset_seen && rst_n && psel && !penable && paddr == uart_regs_pkg::RXDATA_OFF && !rx_empty);
    cover(reset_seen && rst_n && psel && !penable && paddr == uart_regs_pkg::TXDATA_OFF && !tx_full);
    cover(reset_seen && rst_n && $past(done) && psel && !penable);
  end

  reg past_valid = 0;
  always @(posedge pclk) begin
    past_valid <= 1;
    if (past_valid && rst_n && $past(rst_n) && (!( $past(done) ))) begin
      assert(ctrl == $past(ctrl));
      assert(baud == $past(baud));
      assert(inten == $past(inten));
      assert(txwr == $past(txwr));
      assert(txmem == $past(txmem));
      assert(rxrdptr == $past(rxrdptr));
      assert(sticky == ($past(sticky) | $past({tx_done,
        (rx_push && (!rx_full || rx_rd) && rx_data[9]),
        (rx_push && (!rx_full || rx_rd) && rx_data[8]),
        (rx_push && rx_full && !rx_rd), 1'b0})));

    end
  end
  for (genvar a = 0; a < 8; a = a + 1) begin : g_offset
    for (genvar d = 0; d < 2; d = d + 1) begin : g_dir
      always @(posedge pclk)
        cover(reset_seen && rst_n && psel && !penable && paddr == a*4 && pwrite == d);
    end
  end
endmodule
