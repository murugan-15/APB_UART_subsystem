// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// clk_two: the must-fail twin of scripts/clk_check.py (REQ-NF-001, conventions rule 18): one flop on clk_a, one on a
// second clock clk_b. `make clk-check` requires the script to refuse it (--top clk_two --clock clk_a).
`default_nettype none

module clk_two (
  input  logic clk_a,
  input  logic clk_b,
  input  logic d,
  output logic qa,
  output logic qb
);

  always_ff @(posedge clk_a) qa <= d;
  always_ff @(posedge clk_b) qb <= d;

endmodule

`default_nettype wire
