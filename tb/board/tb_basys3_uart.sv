// SPDX-License-Identifier: Apache-2.0
`timescale 1ns/1ps
module tb_basys3_uart;
  logic clk=0, reset=1, rx=1, tx; logic [2:0] sw=0; logic [1:0] led;
  integer setup_count=0, access_count=0, baud_write_count=0, errors=0;
  integer expected_div=54, observed_div=0;
  logic [7:0] frame0, frame1, frame2, frame3;
  basys3_uart dut(.CLK100MHZ(clk), .btnC(reset), .RsRx(rx), .sw(sw), .RsTx(tx), .led(led));
  always #5 clk = ~clk;
  always @(posedge clk) begin
    if (dut.psel && !dut.penable) setup_count = setup_count + 1;
    if (dut.psel && dut.penable) access_count = access_count + 1;
    if (dut.penable && !dut.psel) errors = errors + 1;
    if (dut.paddr === 12'h004 && dut.pwrite) errors = errors + 1;
    if (dut.psel && dut.penable && dut.pready && dut.pwrite && dut.paddr_q == 12'h010) begin
      baud_write_count = baud_write_count + 1;
      observed_div = dut.pwdata_q[15:0];
      if (observed_div != expected_div) errors = errors + 1;
    end
  end
  function automatic integer divisor_for(input logic [2:0] code);
    case (code)
      3'b000: divisor_for = 651;
      3'b001: divisor_for = 326;
      3'b010: divisor_for = 163;
      3'b011: divisor_for = 109;
      3'b100: divisor_for = 54;
      3'b101: divisor_for = 27;
      default: divisor_for = 54;
    endcase
  endfunction
  task automatic capture_frame(output logic [7:0] value, input integer bit_cycles);
    @(negedge tx);
    repeat ((3 * bit_cycles) / 2) @(posedge clk);
    for (int b = 0; b < 8; b++) begin
      value[b] = tx;
      repeat (bit_cycles) @(posedge clk);
    end
    if (tx !== 1'b1) errors = errors + 1;
  endtask
  task automatic send_frame(input logic [7:0] value, input integer bit_cycles);
    rx = 1'b0;
    repeat (bit_cycles) @(posedge clk);
    for (int b = 0; b < 8; b++) begin
      rx = value[b];
      repeat (bit_cycles) @(posedge clk);
    end
    rx = 1'b1;
    repeat (bit_cycles) @(posedge clk);
  endtask
  initial begin
    for (int code = 0; code < 6; code++) begin
      integer bit_cycles, count_before;
      logic [2:0] code_bits;
      code_bits = code[2:0];
      expected_div = divisor_for(code_bits);
      bit_cycles = 16 * expected_div;
      count_before = baud_write_count;
      sw = code_bits;
      reset = 1'b1;
      repeat (4) @(posedge clk);
      #1 reset = 1'b0;
      frame0 = 'x; frame1 = 'x; frame2 = 'x; frame3 = 'x;
      fork : rate_capture
        begin
          capture_frame(frame0, bit_cycles);
          capture_frame(frame1, bit_cycles);
          capture_frame(frame2, bit_cycles);
          capture_frame(frame3, bit_cycles);
        end
      join_none
      repeat (1200000) @(posedge clk);
      send_frame(8'hA6, bit_cycles);
      send_frame(8'h3C, bit_cycles);
      send_frame(8'h5A, bit_cycles);
      repeat (3500000) @(posedge clk);
      disable rate_capture;
      if (code == 0 && $test$plusargs("BOARD_ECHO_PLANT")) frame1 = frame1 ^ 8'h01;
      if (baud_write_count != count_before + 1 || observed_div != expected_div) errors = errors + 1;
      if (frame0 != 8'h55 || frame1 != 8'hA6 || frame2 != 8'h3C || frame3 != 8'h5A) errors = errors + 1;
    end
    if (setup_count == 0 || access_count == 0 || setup_count < access_count || setup_count > access_count + 6) errors = errors + 1;
    if (errors != 0) $fatal(1, "BOARD_FAIL setup=%0d access=%0d errors=%0d frame0=%02h frame1=%02h", setup_count, access_count, errors, frame0, frame1);
    $display("BOARD_PASS rates=6 setup=%0d access=%0d bauddiv=%0d last_frames=%02h/%02h/%02h/%02h", setup_count, access_count, observed_div, frame0, frame1, frame2, frame3);
    $finish;
  end
endmodule
