// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module func004_integrated_top(input wire pclk);
  reg [8:0] cycle = 0;
  wire presetn = cycle >= 3;
  always @(posedge pclk) if (cycle < 300) cycle <= cycle + 1'b1;

  wire setup1 = cycle == 4 || cycle == 8 || cycle == 12 || cycle == 28;
  wire access1 = cycle == 5 || cycle == 9 || cycle == 13 || cycle == 29;
  wire psel = setup1 || access1;
  wire penable = access1;
  wire pwrite = 1'b1;
  wire [11:0] paddr = (cycle == 4 || cycle == 5 || cycle == 28 || cycle == 29) ? 12'h10 :
                      (cycle == 8 || cycle == 9) ? 12'h0c : 12'h00;
  wire [31:0] pwdata = (cycle == 4 || cycle == 5) ? 32'd1 :
                       (cycle == 8 || cycle == 9) ? 32'h101 :
                       (cycle == 28 || cycle == 29) ? 32'd2 : 32'h55;
  wire [31:0] prdata;
  wire pready, pslverr, uart_tx, irq;
  wire rst_n, tx_idle, rx_idle, tx_empty, rx_empty;
  wire [16:0] ctrl;
  wire [15:0] baud_q, div_active;
  wire [7:0] inten;
  wire [7:3] sticky;

  apb_uart #(.DEPTH(4), .ADDR_W(12)) dut (
    .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .prdata(prdata),
    .pready(pready), .pslverr(pslverr), .uart_rx(1'b1), .uart_tx(uart_tx), .irq(irq),
    .formal_rst_n(rst_n), .formal_tx_idle(tx_idle), .formal_rx_idle(rx_idle),
    .formal_tx_empty(tx_empty), .formal_rx_empty(rx_empty), .formal_ctrl(ctrl),
    .formal_baud(baud_q), .formal_inten(inten), .formal_sticky(sticky),
    .formal_div_active(div_active)
  );

  reg wrote_during_frame = 1'b0;
  reg [15:0] held_active = 16'd54;
  always @(posedge pclk) begin
    if (cycle == 29 && psel && penable && pready && pwrite && !tx_idle && !pslverr) begin
      wrote_during_frame <= 1'b1;
      held_active <= div_active;
    end
    if (cycle == 29) assert (!tx_idle);
    if (wrote_during_frame && !tx_idle) assert (div_active == held_active);
    cover (cycle > 29 && wrote_during_frame && !tx_idle && baud_q == 16'd2 && held_active == 16'd1 && div_active == held_active);
  end
endmodule
