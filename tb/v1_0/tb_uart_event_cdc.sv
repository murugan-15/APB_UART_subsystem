// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`timescale 1ns/1ps
`default_nettype none

module tb_uart_event_cdc;

  localparam int unsigned DEPTH = 4;

  logic sclk;
  logic dclk;
  logic srst_n = 1'b0;
  logic drst_n = 1'b0;
  logic event_in = 1'b0;
  logic overflow;
  logic event_out;
  integer delivered;

  initial begin
    sclk = 1'b0;
    forever #5 sclk = ~sclk;
  end
  initial begin
    dclk = 1'b0;
    #3;
    forever #50 dclk = ~dclk;
  end

  uart_event_cdc #(.DEPTH(DEPTH), .ASSERT_ON_OVERFLOW(1'b0)) dut (
    .sclk(sclk), .srst_n(srst_n), .event_in(event_in), .overflow(overflow),
    .dclk(dclk), .drst_n(drst_n), .event_out(event_out)
  );

  always @(posedge dclk) begin
    if (event_out) delivered <= delivered + 1;
  end

  task automatic send_event;
    begin
      @(negedge sclk);
      event_in = 1'b1;
      @(posedge sclk);
      #1;
      event_in = 1'b0;
    end
  endtask

  initial begin
    repeat (3) @(posedge sclk);
    repeat (3) @(posedge dclk);
    #1;
    srst_n = 1'b1;
    drst_n = 1'b1;
    repeat (2) @(posedge sclk);

    // Fill the source side before the slow destination can acknowledge a token.
    repeat (DEPTH) send_event();
    #1;
    if (overflow) $fatal(1, "overflow asserted before queue became full");
    send_event();
    #1;
    if (!overflow) $fatal(1, "full event queue did not flag overflow");

    // The four queued tokens must arrive once each; the fifth was explicitly flagged.
    wait (delivered == DEPTH);
    repeat (3) @(posedge dclk);
    if (delivered != DEPTH) $fatal(1, "event count mismatch: delivered=%0d", delivered);
    if (!overflow) $fatal(1, "overflow flag did not remain sticky");

    $display("PASS uart_event_cdc delivered=%0d overflow=1", delivered);
    $finish;
  end

endmodule

`default_nettype wire
