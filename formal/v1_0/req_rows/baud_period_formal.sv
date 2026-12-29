// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`default_nettype none

// Independent cycle model for REQ-TIM-003. The model keeps elapsed UART
// cycles since the last tick and preserves that count across divisor changes.
// This proves the counter recurrence, including an immediate tick when a new
// nonzero divisor is already reached; it does not prove APB/mailbox acceptance.
module baud_period_formal(
  (* gclk *) input logic clk,
  input logic rst_n,
  input logic [15:0] div
);
  logic [16:0] model_count = '0;
  wire [16:0] model_next = model_count + 17'd1;
  wire model_tick = model_next >= {1'b0, div};
  logic tick;
  logic started = 1'b0;

  uart_baud dut (.clk(clk), .rst_n(rst_n), .div(div), .tick(tick));

  // Constrain reset at the first sampled clock edge. This avoids both the
  // unsupported $initstate name and input reads in an initial block.
  always_ff @(posedge clk) begin
    if (!started) assume (!rst_n);
    started <= 1'b1;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      model_count <= '0;
    end else begin
      assume (div != 16'd0);
      assert (tick == model_tick);
      if (model_tick) model_count <= '0;
      else model_count <= model_next;
      cover (div == 16'd1 && tick);
      cover (div == 16'd64 && tick);
    end
  end
endmodule

`default_nettype wire
