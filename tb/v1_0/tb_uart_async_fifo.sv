// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`timescale 1ns/1ps
`default_nettype none

module tb_uart_async_fifo #(
  parameter int unsigned DEPTH = 4,
  parameter int unsigned WIDTH = 8,
  parameter int unsigned W_HALF = 5,
  parameter int unsigned R_HALF = 7
);

  localparam int unsigned LVL_W = $clog2(DEPTH) + 1;

  logic wclk;
  logic rclk;
  logic wrst_n = 1'b0;
  logic rrst_n = 1'b0;
  logic push = 1'b0;
  logic [WIDTH-1:0] wdata = '0;
  logic full;
  logic [LVL_W-1:0] wlevel;
  logic pop = 1'b0;
  logic [WIDTH-1:0] rdata;
  logic empty;
  logic [LVL_W-1:0] rlevel;

  function automatic logic [WIDTH-1:0] make_data(input integer n, input logic [7:0] base);
    integer k;
    begin
      make_data = WIDTH'(base) + WIDTH'(n);
      for (k = 8; k < WIDTH; k = k + 1)
        make_data[k] = ((n >> (k - 8)) & 1) != 0;
    end
  endfunction

  initial begin
    wclk = 1'b0;
    forever #(W_HALF) wclk = ~wclk;
  end
  initial begin
    rclk = 1'b0;
    #2;
    forever #(R_HALF) rclk = ~rclk;
  end

  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(WIDTH)) dut (
    .wclk(wclk), .wrst_n(wrst_n), .push(push), .wdata(wdata), .full(full), .wlevel(wlevel),
    .rclk(rclk), .rrst_n(rrst_n), .pop(pop), .rdata(rdata), .empty(empty), .rlevel(rlevel)
  );

  task automatic send(input logic [WIDTH-1:0] value);
    begin
      @(negedge wclk);
      while (full) @(negedge wclk);
      wdata = value;
      push = 1'b1;
      @(posedge wclk);
      #1;
      push = 1'b0;
    end
  endtask

  task automatic receive(input logic [WIDTH-1:0] expected);
    begin
      @(negedge rclk);
      while (empty) @(negedge rclk);
      if (rdata !== expected) $fatal(1, "read %02x expected %02x", rdata, expected);
      pop = 1'b1;
      @(posedge rclk);
      #1;
      pop = 1'b0;
    end
  endtask

  initial begin
    integer i;
    logic [WIDTH-1:0] expected;
    repeat (3) @(posedge wclk);
    repeat (3) @(posedge rclk);
    #1;
    wrst_n = 1'b1;
    rrst_n = 1'b1;
    repeat (2) @(posedge wclk);
    repeat (2) @(posedge rclk);
    if (!empty || full || (wlevel != '0) || (rlevel != '0))
      $fatal(1, "reset release did not initialize both domains");

    // Fill exactly to capacity and attempt a blocked extra write.
    for (i = 0; i < DEPTH; i = i + 1) begin
      expected = make_data(i, 8'h10);
      send(expected);
    end
    #1;
    if (!full || (wlevel != LVL_W'(DEPTH))) $fatal(1, "full boundary not reported");
    @(negedge wclk);
    wdata = WIDTH'(8'hee);
    push = 1'b1;
    @(posedge wclk);
    #1;
    push = 1'b0;
    if (!full || (wlevel != LVL_W'(DEPTH))) $fatal(1, "blocked push changed full FIFO");
    for (i = 0; i < DEPTH; i = i + 1) begin
      expected = make_data(i, 8'h10);
      receive(expected);
    end
    #1;
    if (!empty) $fatal(1, "FIFO not empty after ordered drain");
    while (full) @(negedge wclk);

    // Repeated fill/drain crosses both memory and Gray-pointer wrap positions.
    for (i = 0; i < (2 * DEPTH + 2); i = i + 1) begin
      expected = make_data(i, 8'h51);
      send(expected);
      receive(expected);
    end

    // Reset with a live entry; neither stale pointer may make data visible.
    send(WIDTH'(8'hc7));
    #1;
    wrst_n = 1'b0;
    rrst_n = 1'b0;
    #1;
    if (!empty || full || (wlevel != '0) || (rlevel != '0))
      $fatal(1, "asynchronous reset did not clear FIFO control state");
    repeat (3) @(posedge wclk);
    repeat (3) @(posedge rclk);
    #1;
    wrst_n = 1'b1;
    rrst_n = 1'b1;
    repeat (2) @(posedge wclk);
    repeat (2) @(posedge rclk);
    if (!empty || full || (wlevel != '0) || (rlevel != '0))
      $fatal(1, "post-reset FIFO state is not empty");

    $display("PASS uart_async_fifo depth=%0d W_HALF=%0d R_HALF=%0d", DEPTH, W_HALF, R_HALF);
    $finish;
  end

endmodule

`default_nettype wire
