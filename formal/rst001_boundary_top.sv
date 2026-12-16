// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module rst001_full_top(input wire pclk);

  localparam integer goal = `GOAL;
  reg [4:0] cycle = 0;
  always @(posedge pclk) if (cycle < 20) cycle <= cycle + 1'b1;
  wire presetn = cycle >= 3 && cycle != 8;
  wire psel = cycle == 10 || cycle == 11 || cycle == 13 || cycle == 14;
  wire penable = cycle == 11 || cycle == 14;
  wire pwrite = goal == 2 && (cycle == 10 || cycle == 11);
  wire [11:0] paddr = 12'h00c;
  wire [31:0] pwdata = 32'h101;
  wire uart_rx = 1'b1;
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
  reg first_done = 0;
  always @(posedge pclk) begin
    if (cycle == 11 && psel && penable && pready && !pslverr &&
        ((goal == 1 && !pwrite && prdata == 32'h100) || (goal == 2 && pwrite))) first_done <= 1;
    if (goal == 1) cover(cycle == 11 && psel && penable && pready && !pslverr && !pwrite && prdata == 32'h100);
    if (goal == 2) cover(first_done && cycle == 14 && psel && penable && pready && !pslverr && !pwrite && prdata == 32'h101);
  end
endmodule
