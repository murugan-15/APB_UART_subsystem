// SPDX-License-Identifier: Apache-2.0
`timescale 1ns/1ps
module tb_basys3_uart;
  logic clk=0, reset=1, rx=1, tx; logic [1:0] led;
  integer setup_count=0, access_count=0, errors=0;
  basys3_uart dut(.CLK100MHZ(clk), .btnC(reset), .RsRx(rx), .RsTx(tx), .led(led));
  always #5 clk = ~clk;
  always @(posedge clk) begin
    if (dut.psel && !dut.penable) setup_count <= setup_count + 1;
    if (dut.psel && dut.penable) access_count <= access_count + 1;
    if (dut.penable && !dut.psel) errors <= errors + 1;
    if (dut.paddr === 12'h004 && dut.pwrite) errors <= errors + 1;
  end
  task automatic capture_frame(output logic [7:0] value);
    @(negedge tx);
    repeat (1296) @(posedge clk);
    for (int b = 0; b < 8; b++) begin
      value[b] = tx;
      repeat (864) @(posedge clk);
    end
    if (tx !== 1'b1) errors = errors + 1;
  endtask
  task automatic capture_two(output logic [7:0] first, output logic [7:0] second);
    capture_frame(first);
    capture_frame(second);
    if ($test$plusargs("BOARD_ECHO_PLANT")) second = second ^ 8'h01;
  endtask
  initial begin
    logic [7:0] txbyte, frame0, frame1;
    txbyte = 8'hA6;
    fork capture_two(frame0, frame1); join_none
    repeat (4) @(posedge clk); #1 reset = 0;
    repeat (1200000) @(posedge clk);
    rx = 0; repeat (864) @(posedge clk);
    for (int i = 0; i < 8; i++) begin rx = txbyte[i]; repeat (864) @(posedge clk); end
    rx = 1; repeat (864) @(posedge clk);
    repeat (5000000) @(posedge clk);
    if (setup_count == 0 || access_count == 0 || setup_count < access_count || setup_count > access_count + 1) errors = errors + 1;
    if (frame0 != 8'h55 || frame1 != txbyte) errors = errors + 1;
    if (errors != 0) $fatal(1, "BOARD_FAIL setup=%0d access=%0d errors=%0d frame0=%02h frame1=%02h", setup_count, access_count, errors, frame0, frame1);
    $display("BOARD_PASS setup=%0d access=%0d captured=%02h/%02h", setup_count, access_count, frame0, frame1);
    $finish;
  end
endmodule
