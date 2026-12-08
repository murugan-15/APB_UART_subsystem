// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// clk_latch: the must-fail twin of the latch branch of scripts/clk_check.py (REQ-NF-004, conventions rule 18): one flop
// on clk_a and one latch. `make clk-check` requires the script to refuse it for the latch (--top clk_latch --clock clk_a).
`default_nettype none

module clk_latch (
  input  logic clk_a,
  input  logic en,
  input  logic d,
  output logic q,
  output logic ql
);

  always_ff @(posedge clk_a) q <= d;
  always_latch if (en) ql = d;

endmodule

`default_nettype wire
