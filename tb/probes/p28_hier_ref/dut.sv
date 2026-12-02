// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// p28 — the DUT for the strobe-access probe (D-105). strobe_q and byte_q live inside the sub-instance u_core and
// are no port of p28_dut, as the receiver's push strobe and byte (D-037) live inside the block.

`default_nettype none
module p28_core (
  input  wire logic clk,
  input  wire logic rst_n
);
  logic [1:0] cnt_q;
  logic       strobe_q;
  logic [7:0] byte_q;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cnt_q    <= 2'd0;
      strobe_q <= 1'b0;
      byte_q   <= 8'd0;
    end else begin
      cnt_q    <= cnt_q + 2'd1;
      strobe_q <= (cnt_q == 2'd3);            // one cycle in four
      if (strobe_q) byte_q <= byte_q + 8'd1;  // the byte moves on after each strobe
    end
  end
endmodule

module p28_dut (
  input  wire logic clk,
  input  wire logic rst_n
);
  p28_core u_core (.clk(clk), .rst_n(rst_n));
endmodule
`default_nettype wire
