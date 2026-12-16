// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module reset_public_top(input wire pclk);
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

  reg reset_seen = 1'b0;
  reg past_presetn = 1'b0;
  reg first_release_seen = 1'b0;
  reg reassert_seen = 1'b0;
  reg reassert_hold_seen = 1'b0;
  always @(posedge pclk) begin
    if (!reset_seen) assume(!presetn);
    reset_seen <= reset_seen || !presetn;
    past_presetn <= presetn;
    if (reset_seen && !past_presetn && presetn) first_release_seen <= 1'b1;
    if (first_release_seen && past_presetn && !presetn) reassert_seen <= 1'b1;
    if (reassert_seen && !presetn) reassert_hold_seen <= 1'b1;
    if (reset_seen && (!presetn || !past_presetn)) assert(uart_tx && !irq);
    if (reassert_hold_seen && !past_presetn && presetn) cover(1'b1);
  end
endmodule
