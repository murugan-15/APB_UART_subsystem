// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module d090_state_top(input wire pclk);
  (* anyseq *) reg presetn, tick, tx_en, parity_en, parity_odd, stop2, fifo_empty;
  (* anyseq *) reg [7:0] fifo_rdata;
  (* anyseq *) reg rx_en, rx_s, rx_read;
  wire tx_pop, uart_tx, tx_idle, tx_done;
  wire rx_push, rx_idle, rx_tmo_hit;
  wire [9:0] rx_push_data;
  uart_transmitter u_tx (
    .clk(pclk), .rst_n(presetn), .tick(tick), .tx_en(tx_en),
    .parity_en(parity_en), .parity_odd(parity_odd), .stop2(stop2),
    .fifo_empty(fifo_empty), .fifo_rdata(fifo_rdata), .pop(tx_pop),
    .tx(uart_tx), .idle(tx_idle), .done(tx_done), .formal_state(tx_state_tap)
  );
  uart_receiver u_rx (
    .clk(pclk), .rst_n(presetn), .tick(tick), .rx_en(rx_en),
    .parity_en(parity_en), .parity_odd(parity_odd), .stop2(stop2),
    .rx_s(rx_s), .rx_read(rx_read), .push(rx_push),
    .push_data(rx_push_data), .idle(rx_idle), .tmo_hit(rx_tmo_hit),
    .formal_state(rx_state_tap)
  );
  (* keep *) wire [2:0] tx_state_tap;
  (* keep *) wire [2:0] rx_state_tap;
  reg reset_seen = 1'b0;
  always @(posedge pclk) begin
    if (!reset_seen) assume(!presetn);
    reset_seen <= reset_seen || !presetn;
    if (reset_seen && presetn) begin
      assert(tx_state_tap <= 3'd4);
      assert(rx_state_tap <= 3'd4);
    end
  end
endmodule
