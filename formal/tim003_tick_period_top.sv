// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
module tim003_tick_period_top(input wire pclk);
  (* anyseq *) reg rst_n;
  (* anyseq *) reg [15:0] div;
  wire tick;
  wire [15:0] dut_count;

  uart_baud dut (.clk(pclk), .rst_n(rst_n), .div(div), .tick(tick), .formal_count_o(dut_count));

  reg f_past_valid = 1'b0;
  reg [16:0] cycles_since_tick = 17'd0;
  wire [16:0] next_cycle_count = cycles_since_tick + 17'd1;

  always @(posedge pclk) begin
    if (!f_past_valid) assume (!rst_n);
    f_past_valid <= 1'b1;
    if (!rst_n) begin
      cycles_since_tick <= 17'd0;
    end else begin
      // D-074: a divisor change uses the current count and does not restart it.
      assert (cycles_since_tick[15:0] == dut_count);
      assert (tick == (next_cycle_count >= {1'b0, div}));
      if (tick) cycles_since_tick <= 17'd0;
      else      cycles_since_tick <= next_cycle_count;
    end

    cover (rst_n && div == 16'd1 && tick);
    cover (rst_n && div == 16'd2 && tick);
    cover (rst_n && div < cycles_since_tick && tick);
  end
endmodule
