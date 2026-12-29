// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`default_nettype none

// Independent two-domain reset release model for REQ-RST-001 / REQ-NF-002.
// This proves only the reset synchronizers' local two-edge release contract;
// register reset values and FIFO-empty state are separate proof obligations.
module reset_release_formal(
  (* gclk *) input logic formal_gclk,
  input logic pclk,
  input logic uclk,
  input logic arst_n
);
  logic p_rst_n, u_rst_n;
  logic [1:0] p_edges = 0, u_edges = 0;
  logic formal_started = 1'b0;

  uart_rst_sync p_reset (.clk(pclk), .arst_n(arst_n), .rst_n(p_rst_n));
  uart_rst_sync u_reset (.clk(uclk), .arst_n(arst_n), .rst_n(u_rst_n));

  always_ff @(posedge formal_gclk) begin
    if (!formal_started) assume (!arst_n);
    formal_started <= 1'b1;
  end

  always_ff @(posedge pclk or negedge arst_n) begin
    if (!arst_n) p_edges <= 0;
    else if (p_edges < 2) p_edges <= p_edges + 1'b1;
  end
  always_ff @(posedge uclk or negedge arst_n) begin
    if (!arst_n) u_edges <= 0;
    else if (u_edges < 2) u_edges <= u_edges + 1'b1;
  end

  // Assertions sample before each local edge update: count 0/1 must still be
  // held in reset; count 2 must already have released on the preceding edge.
  always_ff @(posedge pclk) if (formal_started && arst_n) begin
    assert (!p_rst_n || p_edges == 2);
    if (p_edges == 2) assert (p_rst_n);
    if (p_edges == 2 && u_edges < 2) assert (!u_rst_n);
    cover (p_edges == 2 && u_edges < 2);
    cover (p_edges == 2 && u_edges == 2);
  end
  always_ff @(posedge uclk) if (formal_started && arst_n) begin
    assert (!u_rst_n || u_edges == 2);
    if (u_edges == 2) assert (u_rst_n);
    if (u_edges == 2 && p_edges < 2) assert (!p_rst_n);
    cover (u_edges == 2 && p_edges < 2);
    cover (p_edges == 2 && u_edges == 2);
  end
endmodule

`default_nettype wire
