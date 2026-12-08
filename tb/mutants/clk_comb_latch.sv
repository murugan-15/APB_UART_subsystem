// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// clk_comb_latch: the must-fail twin of the Yosys-stop branch of scripts/clk_check.py (REQ-NF-004, conventions rule 18):
// one flop on clk_a and a latch inferred from always_comb, which makes Yosys's `proc` abort. `make clk-check` requires
// the script to refuse it with the FAIL line "yosys stopped on clk_comb_latch" naming the inferred latch
// (--top clk_comb_latch --clock clk_a).
`default_nettype none

module clk_comb_latch (
  input  logic clk_a,
  input  logic en,
  input  logic d,
  output logic q,
  output logic ql
);

  always_ff @(posedge clk_a) q <= d;
  always_comb if (en) ql = d;

endmodule

`default_nettype wire
