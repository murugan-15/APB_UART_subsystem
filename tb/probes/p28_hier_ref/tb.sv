// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// p28 — strobe access by hierarchical reference (D-105). The testbench top connects internal signals of a
// sub-instance to the checker's ports. Pass: the checker sees exactly the strobes the DUT makes (one in four cycles
// after reset, so 10 in 40 cycles) with the right byte at each. Twin (-DTWIN): the reference names a signal that does
// not exist, and elaboration must stop on both simulators (a wrong path is never silently left unconnected).

module p28_tb;
  logic clk = 1'b0;
  logic rst_n = 1'b0;
  always #5 clk = ~clk;

  p28_dut dut (.clk(clk), .rst_n(rst_n));
`ifdef TWIN
  p28_chk u_chk (.clk(clk), .strobe(dut.u_core.strobe_nope), .data(dut.u_core.byte_q));
`else
  p28_chk u_chk (.clk(clk), .strobe(dut.u_core.strobe_q), .data(dut.u_core.byte_q));
`endif

  initial begin
    repeat (2) @(posedge clk);
    rst_n <= 1'b1;
    repeat (40) @(posedge clk);
    @(negedge clk);
    #1;                                           // after the checker's update at this edge (no race, rule 5)
    if (u_chk.n_strobe == 10 && u_chk.n_bad == 0)
      $display("PROBE_PASS checker saw %0d strobes, %0d bad bytes", u_chk.n_strobe, u_chk.n_bad);
    else
      $display("PROBE_FAIL checker saw %0d strobes (10 expected), %0d bad bytes", u_chk.n_strobe, u_chk.n_bad);
    $finish;
  end
endmodule
