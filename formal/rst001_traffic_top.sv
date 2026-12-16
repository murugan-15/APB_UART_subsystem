// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module rst001_full_top(input wire pclk);

  reg [7:0] cycle = 0;
  localparam integer goal = `GOAL;
  wire request_reset = 1'b1;
  always @(posedge pclk) if (cycle < 240) cycle <= cycle + 1'b1;
  wire presetn = cycle >= 3 && !(request_reset && (cycle == (goal == 3 ? 190 : 218)));
  wire psel = cycle == 5 || cycle == 6 || cycle == 9 || cycle == 10 ||
              cycle == 11 || cycle == 12 || cycle == 13 || cycle == 14 ||
              cycle == 15 || cycle == 16 || cycle == 199 || cycle == 200;
  wire penable = cycle == 6 || cycle == 10 || cycle == 12 || cycle == 14 || cycle == 16 || cycle == 200;
  wire pwrite = 1'b1;
  wire [11:0] paddr = cycle == 5 || cycle == 6 ? 12'h10 :
                      cycle == 9 || cycle == 10 || cycle == 199 || cycle == 200 ? 12'h0c : 12'h00;
  wire [31:0] pwdata = cycle == 5 || cycle == 6 ? 32'd1 :
                       cycle == 9 || cycle == 10 ? 32'h102 :
                       cycle == 199 || cycle == 200 ? 32'h103 : 32'h55;
  wire [3:0] bitnum = (cycle - 8'd24) >> 4;
  wire uart_rx = cycle >= 204 && cycle < 240 ? 1'b0 : cycle >= 24 && cycle < 184 ?
                 (bitnum >= 1 && bitnum <= 8 ? ((8'h55 >> (bitnum-1)) & 1'b1) : 1'b0) : 1'b1;

  wire [31:0] prdata;
  wire pready, pslverr, uart_tx, irq, rst_n, tx_idle, rx_idle, tx_empty, rx_empty;
  wire [16:0] ctrl;
  wire [15:0] baud;
  wire [7:0] inten;
  wire [7:3] sticky;
  apb_uart #(.DEPTH(4), .ADDR_W(12)) dut (
    .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .prdata(prdata),
    .pready(pready), .pslverr(pslverr), .uart_rx(uart_rx), .uart_tx(uart_tx), .irq(irq),
    .formal_rst_n(rst_n), .formal_tx_idle(tx_idle), .formal_rx_idle(rx_idle),
    .formal_tx_empty(tx_empty), .formal_rx_empty(rx_empty), .formal_ctrl(ctrl),
    .formal_baud(baud), .formal_inten(inten), .formal_sticky(sticky)
  );
  reg past_valid = 0;
  reg quiet = 0;
  wire done = psel && penable && pready;
  always @(posedge pclk) begin
    if (!past_valid) assume(!presetn);
    past_valid <= 1;
    if (!rst_n) quiet <= 1;
    else if ((done && pwrite && !pslverr) || !tx_idle || !rx_idle) quiet <= 0;
    if (past_valid && (!presetn || !$past(presetn))) begin
      assert(uart_tx && !irq && tx_idle && rx_idle);
    end
    if (past_valid && !rst_n) begin
      assert(ctrl == uart_regs_pkg::CTRL_RST[16:0]);
      assert(baud == uart_regs_pkg::BAUDDIV_RST[15:0]);
      assert(inten == uart_regs_pkg::INT_EN_RST[7:0]);
      assert(sticky == uart_regs_pkg::INT_STATUS_RST[7:3]);
      assert(tx_empty && rx_empty);
    end
    if (past_valid && rst_n && quiet) begin
      assert(ctrl == uart_regs_pkg::CTRL_RST[16:0]);
      assert(baud == uart_regs_pkg::BAUDDIV_RST[15:0]);
      assert(inten == uart_regs_pkg::INT_EN_RST[7:0]);
      assert(sticky == uart_regs_pkg::INT_STATUS_RST[7:3]);
      assert(tx_empty && rx_empty && tx_idle && rx_idle);
    end
    if (past_valid && rst_n && quiet && done && !pwrite && !pslverr) begin
      if (paddr == uart_regs_pkg::CTRL_OFF) assert(prdata == uart_regs_pkg::CTRL_RST);
      if (paddr == uart_regs_pkg::BAUDDIV_OFF) assert(prdata == uart_regs_pkg::BAUDDIV_RST);
      if (paddr == uart_regs_pkg::INT_EN_OFF) assert(prdata == uart_regs_pkg::INT_EN_RST);
      if (paddr == uart_regs_pkg::STATUS_OFF) assert(prdata == 32'h15);
      if (paddr == uart_regs_pkg::INT_STATUS_OFF) assert(prdata == 32'h01);
    end
    if (goal == 1) cover(past_valid && $past(presetn && !tx_idle && !tx_empty && !rx_empty && (|sticky)) && !presetn);
    if (goal == 2) cover(past_valid && $past(presetn && !rx_idle && !tx_empty && !rx_empty && (|sticky)) && !presetn);
    if (goal == 3) cover(past_valid && $past(presetn && tx_idle && rx_idle && uart_tx && uart_rx && !tx_empty && !rx_empty && (|sticky)) && !presetn);
  end
endmodule
