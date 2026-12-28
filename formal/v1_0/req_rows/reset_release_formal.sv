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
  logic pclk_prev = 1'b0, uclk_prev = 1'b0;
  logic [1:0] p_edges = 0, u_edges = 0;
  logic model_valid = 1'b0;
  wire pclk_rise = pclk && !pclk_prev;
  wire uclk_rise = uclk && !uclk_prev;
  wire p_expected_release = arst_n && (p_edges == 2'd2);
  wire u_expected_release = arst_n && (u_edges == 2'd2);

  uart_rst_sync p_reset (.clk(pclk), .arst_n(arst_n), .rst_n(p_rst_n));
  uart_rst_sync u_reset (.clk(uclk), .arst_n(arst_n), .rst_n(u_rst_n));

  always_ff @(posedge formal_gclk) begin
    if (!model_valid) assume (!arst_n);
    model_valid <= 1'b1;
    pclk_prev <= pclk;
    uclk_prev <= uclk;
    if (!arst_n) begin
      p_edges <= 0;
      u_edges <= 0;
    end else begin
      if (pclk_rise && p_edges < 2) p_edges <= p_edges + 1'b1;
      if (uclk_rise && u_edges < 2) u_edges <= u_edges + 1'b1;
    end
  end

  always_comb if (model_valid) begin
    assert (p_rst_n == p_expected_release);
    assert (u_rst_n == u_expected_release);
    if (p_edges == 2 && u_edges < 2) assert (p_rst_n && !u_rst_n);
    if (u_edges == 2 && p_edges < 2) assert (u_rst_n && !p_rst_n);
    cover (p_edges == 2 && u_edges < 2);
    cover (u_edges == 2 && p_edges < 2);
    cover (p_edges == 2 && u_edges == 2);
  end
endmodule

`default_nettype wire
