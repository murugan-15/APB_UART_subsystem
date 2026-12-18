`default_nettype none
module async_mem_min(
  (* gclk *) input logic gclk,
  (* anyseq *) input logic wclk, rclk, we,
  (* anyseq *) input logic [1:0] wa, ra, wd,
  output logic [1:0] q
);
  (* keep *) logic [1:0] mem [4];

  always_ff @(posedge wclk)
    if (we) mem[wa] <= wd;

  always_ff @(posedge rclk)
    q <= mem[ra];

endmodule

module async_flops_min(
  (* gclk *) input logic gclk,
  (* anyseq *) input logic wclk, rclk, we, wd,
  output logic rq
);
  logic wq;
  always_ff @(posedge wclk)
    if (we) wq <= wd;
  always_ff @(posedge rclk)
    rq <= wq;
endmodule
`default_nettype wire
