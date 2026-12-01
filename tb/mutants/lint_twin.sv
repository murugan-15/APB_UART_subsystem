// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// lint_twin: the must-fail twin of `make lint` (conventions rule 18). Each of the three readers of rule 16
// must reject this file; `make lint` runs them on it after the real run and fails if any reader accepts it.
// Planted, one per reader, and `make lint` requires each reader's own code in its output: a truncating
// assignment (Verilator -Wall: WIDTHTRUNC; it also reports other warnings here, which do not count), a
// variable driven by always_comb and by a continuous assignment (slang's analysis pass: "cannot mix
// continuous and procedural assignments", -Wmixed-var-assigns), a blocking assignment in always_ff
// (svlint: blocking_assignment_in_always_ff).
`default_nettype none

module lint_twin (
  input  logic       clk,
  input  logic [7:0] a,
  output logic [3:0] y,
  output logic       z
);

  logic t;

  always_ff @(posedge clk) begin
    t = a[0];
  end

  assign y = a;

  always_comb z = t;
  assign z = ~t;

endmodule

`default_nettype wire
