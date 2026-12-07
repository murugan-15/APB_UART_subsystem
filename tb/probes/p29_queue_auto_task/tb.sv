// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// p29: the size of a queue used as working storage of an automatic task. With -DAUTO the queue is declared inside
// the automatic task; without it, at module level (the form the M1.4 testbench uses). Icarus 13.0 aborts at time 0
// on q.size() in the first form (a vvp assertion in vthread_get_rd_context_item, found building tb_uart_receiver,
// M1.4; foreach over the same queue runs); the second form runs on both simulators.
`timescale 1ns / 1ps
module p29_tb;
  int unsigned sum = 0;
`ifndef AUTO
  logic q[$];
`endif
  task automatic fill_sum(input logic [7:0] b);
`ifdef AUTO
    logic q[$];
`endif
    q.delete();
    for (int i = 0; i < 8; i++) q.push_back(b[i]);
    for (int unsigned i = 0; i < q.size(); i++) sum = sum + 32'(q[i]);
  endtask
  initial begin
    fill_sum(8'hA5);
    fill_sum(8'h0F);
    if (sum == 8) $display("PROBE_PASS sum %0d", sum);
    else          $display("PROBE_FAIL sum %0d, expected 8", sum);
    $finish;
  end
endmodule
