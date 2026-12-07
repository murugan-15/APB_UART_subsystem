// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// yosys_twin: the planted file of `make lint`'s rule-1 step (conventions rule 1, BUG-009): an RTL module with a header
// import, which Verilator, slang and svlint accept and Yosys must refuse (p03). Never in rtl/.
`default_nettype none
package yosys_twin_pkg;
  localparam logic [7:0] K = 8'h5A;
endpackage
module yosys_twin import yosys_twin_pkg::*; (
  output logic [7:0] q
);
  assign q = K;
endmodule
`default_nettype wire
