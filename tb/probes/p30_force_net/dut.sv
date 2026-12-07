// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// p30 — the DUT for the force probe (M1.6 run A replay). As in apb_uart, a strobe made by one sub-instance (an assign
// on its output port) is read by a sibling, and the maker reads its own strobe internally (the receiver's push restarts
// its RX timeout count, D-107).

`default_nettype none
module p30_core (
  input  wire logic clk,
  input  wire logic rst_n,
  output logic      strobe
);
  logic [1:0] cnt_q;
  logic [7:0] n_self_q;                       // strobes the maker saw on its own output
  assign strobe = (cnt_q == 2'd3);            // one cycle in four when not forced
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cnt_q    <= 2'd0;
      n_self_q <= 8'd0;
    end else begin
      cnt_q <= cnt_q + 2'd1;
      if (strobe) n_self_q <= n_self_q + 8'd1;
    end
  end
endmodule

module p30_sink (
  input  wire logic clk,
  input  wire logic rst_n,
  input  wire logic strobe
);
  logic [7:0] n_q;                            // strobes the sibling saw
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)      n_q <= 8'd0;
    else if (strobe) n_q <= n_q + 8'd1;
  end
endmodule

module p30_dut (
  input  wire logic clk,
  input  wire logic rst_n
);
  logic s;
  p30_core u_core (.clk(clk), .rst_n(rst_n), .strobe(s));
  p30_sink u_sink (.clk(clk), .rst_n(rst_n), .strobe(s));
endmodule
`default_nettype wire
