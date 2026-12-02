// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// p28 — the checker reads only its ports (D-105): it never names a path into the DUT.

module p28_chk (
  input logic       clk,
  input logic       strobe,
  input logic [7:0] data
);
  int unsigned n_strobe = 0;
  int unsigned n_bad = 0;
  always @(negedge clk) begin                     // check at the opposite edge (rule 5)
    if (strobe) begin
      if (data != n_strobe[7:0]) n_bad++;         // the byte seen with the k-th strobe is k
      n_strobe++;
    end
  end
endmodule
