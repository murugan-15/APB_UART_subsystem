// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// lint_latch: the must-fail twin of `make lint` for REQ-NF-004 (conventions rule 18): `always_comb` that leaves y
// unassigned when en is 0, an inferred latch. Verilator -Wall reports it (LATCH); slang with its analysis pass and svlint
// with .svlint.toml do not (seen 2026-12-08), so `make lint` requires Verilator's LATCH here and fails without it.
`default_nettype none

module lint_latch (
  input  logic en,
  input  logic d,
  output logic y
);

  always_comb begin
    if (en) y = d;
  end

endmodule

`default_nettype wire
