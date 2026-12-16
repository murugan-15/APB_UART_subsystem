// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module if010_err_idle_top(input wire pclk);
  (* anyseq *) reg presetn;
  (* anyseq *) reg psel, penable, pwrite, uart_rx;
  (* anyseq *) reg [11:0] paddr;
  (* anyseq *) reg [31:0] pwdata;
  wire [31:0] prdata;
  wire pready, pslverr, uart_tx, irq;

  apb_uart #(.DEPTH(4), .ADDR_W(12)) dut (
    .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .prdata(prdata),
    .pready(pready), .pslverr(pslverr), .uart_rx(uart_rx),
    .uart_tx(uart_tx), .irq(irq)
  );

  reg error_seen = 1'b0;
  always @(posedge pclk) begin
    if (!(psel && penable && pready)) assert (!pslverr);
    if (psel && penable && pready && pslverr) error_seen <= 1'b1;
    cover (psel && !penable);
    cover (error_seen && !psel && !penable && !pslverr);
  end
endmodule
