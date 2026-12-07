// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// p30 — force on nets driven by a sub-instance's output (the run A replay of M1.6 drives the transmitter's pop and the
// receiver's push this way). The testbench forces both the parent's net and the maker's own port net to a testbench
// variable, every cycle (one in two), for 40 cycles. Pass: the sibling and the maker each counted 20 strobes (the
// forced pattern, not the maker's one in four), and after release the maker's own strobes reach both again. Twin
// (-DTWIN): no force; the counts are the maker's 10 and the check must report PROBE_FAIL. -DTASK: the same forces from
// a task: Verilator runs it; Icarus 13.0 stops elaboration ("Variable ... cannot be driven by a continuous assignment"),
// a known limit (FAIL in the baseline), so a testbench forces from an initial block.
module p30_tb;
  logic clk = 1'b0;
  logic rst_n = 1'b0;
  logic pat = 1'b0;
  always #5 clk = ~clk;

  p30_dut dut (.clk(clk), .rst_n(rst_n));
`ifdef TASK
  task do_force();
    force dut.s = pat;
    force dut.u_core.strobe = pat;
  endtask
`endif

  initial begin
    repeat (2) @(posedge clk);
    rst_n <= 1'b1;
`ifdef TASK
    do_force();
`elsif TWIN
`else
    force dut.s = pat;
    force dut.u_core.strobe = pat;
`endif
    repeat (40) begin
      @(posedge clk); #1;
      pat = !pat;
    end
    @(posedge clk); #1;
    if (dut.u_sink.n_q == 8'd20 && dut.u_core.n_self_q == 8'd20) begin
`ifndef TWIN
      release dut.s;
      release dut.u_core.strobe;
`endif
      repeat (8) @(posedge clk);
      #1;
      if (dut.u_sink.n_q == 8'd22 && dut.u_core.n_self_q == 8'd22)
        $display("PROBE_PASS forced: sibling and maker 20 each; released: 2 more each");
      else
        $display("PROBE_FAIL after release: sibling %0d, maker %0d (22 expected)", dut.u_sink.n_q, dut.u_core.n_self_q);
    end else
      $display("PROBE_FAIL forced: sibling %0d, maker %0d (20 expected)", dut.u_sink.n_q, dut.u_core.n_self_q);
    $finish;
  end
endmodule
