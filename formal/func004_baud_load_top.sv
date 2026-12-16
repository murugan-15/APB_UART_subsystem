// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module func004_baud_load_top(input wire pclk);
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
  uart_regs #(.DEPTH(DEPTH), .ADDR_W(12)) regs (
    .clk(pclk), .rst_n(rst_n), .psel(psel), .penable(penable), .pwrite(pwrite),
    .paddr(paddr), .pwdata(pwdata), .prdata(prdata), .pready(pready), .pslverr(pslverr),
    .tx_en(tx_en), .rx_en(rx_en), .parity_en(parity_en), .parity_odd(parity_odd),
    .stop2(stop2), .div(div), .tx_push(tx_push), .tx_wdata(tx_wdata), .tx_full(tx_full),
    .tx_empty(tx_empty), .rx_rd(rx_rd), .rx_rdata(rx_rdata), .rx_empty(rx_empty),
    .rx_full(rx_full), .rx_level(rx_level), .tx_idle(tx_idle), .tx_done(tx_done),
    .rx_idle(rx_idle), .rx_push(rx_push), .rx_push_err(rx_data[9:8]), .rx_tmo_hit(rx_tmo_hit)
    , .formal_baud_q_iferr_o(baud_q), .formal_div_q_iferr_o(div_q), .formal_pend_q_iferr_o(pend_q)
  );
  uart_fifo #(.DEPTH(DEPTH), .WIDTH(8)) txfifo (
    .clk(pclk), .rst_n(rst_n), .push(tx_push), .wdata(tx_wdata),
    .full(tx_full), .wlevel(), .pop(tx_pop), .rdata(tx_data), .empty(tx_empty), .rlevel()
  );
  uart_fifo #(.DEPTH(DEPTH), .WIDTH(10)) rxfifo (
    .clk(pclk), .rst_n(rst_n), .push(rx_push), .wdata(rx_data),
    .full(rx_full), .wlevel(), .pop(rx_rd), .rdata(rx_rdata), .empty(rx_empty), .rlevel(rx_level)
  );
  reg reset_seen = 0;
  always @(posedge pclk) begin
    if (!reset_seen) assume(!rst_n);
    reset_seen <= reset_seen || !rst_n;
  end

  wire write_baud = psel && penable && pready && pwrite && !pslverr &&
                    paddr == uart_regs_pkg::BAUDDIV_OFF && pwdata[15:0] != 0;
  reg [15:0] held, active;
  reg pending;
  reg prev_write = 0;
  always @(posedge pclk) begin
    if (!rst_n) begin
      held <= uart_regs_pkg::BAUDDIV_RST[15:0];
      active <= uart_regs_pkg::BAUDDIV_RST[15:0];
      pending <= 0;
      prev_write <= 0;
    end else begin
      if (reset_seen) begin
        assert(baud_q == held);
        assert(div_q == active);
        assert(div == active);
        assert(pend_q == pending);
      end
      if (pending && tx_idle && rx_idle) active <= held;
      if (write_baud) begin held <= pwdata[15:0]; pending <= 1; end
      else if (pending && tx_idle && rx_idle) pending <= 0;
      prev_write <= write_baud && pending;
    end
    cover(reset_seen && rst_n && write_baud && !tx_idle && rx_idle);
    cover(reset_seen && rst_n && write_baud && tx_idle && !rx_idle);
    cover(reset_seen && rst_n && write_baud && !tx_idle && !rx_idle);
    cover(reset_seen && rst_n && write_baud && tx_idle && rx_idle);
    cover(reset_seen && rst_n && prev_write && write_baud);
    cover(reset_seen && rst_n && pending && tx_idle && rx_idle && tx_pop);
  end
endmodule
