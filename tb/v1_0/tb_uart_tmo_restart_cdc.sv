// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`timescale 1ns/1ps
`default_nettype none

module tb_uart_tmo_restart_cdc;
  logic pclk, uclk;
  logic prst_n = 1'b0, urst_n = 1'b0;
  logic rx_read = 1'b0, tick = 1'b0, restart;
  logic overflow;
  logic [1:0] restart_count;

  initial begin pclk = 1'b0; forever #5 pclk = ~pclk; end
  initial begin uclk = 1'b0; #3; forever #17 uclk = ~uclk; end

  uart_tmo_restart_cdc #(.DEPTH(4), .ASSERT_ON_OVERFLOW(1'b0)) u_dut (
    .pclk(pclk), .prst_n(prst_n), .rx_read(rx_read),
    .uclk(uclk), .urst_n(urst_n), .tick(tick), .restart(restart), .overflow(overflow)
  );

  always_ff @(posedge uclk or negedge urst_n) begin
    if (!urst_n) restart_count <= '0;
    else if (restart) restart_count <= restart_count + 2'd1;
  end

  task automatic read_rxdata;
    @(negedge pclk); rx_read = 1'b1;
    @(negedge pclk); rx_read = 1'b0;
  endtask

  task automatic make_tick;
    @(negedge uclk); tick = 1'b1;
    @(negedge uclk); tick = 1'b0;
  endtask

  initial begin
    repeat (3) @(posedge pclk);
    prst_n = 1'b1;
    repeat (3) @(posedge uclk);
    urst_n = 1'b1;
    read_rxdata();
    read_rxdata();
    read_rxdata();
    wait (u_dut.rlevel == 3);
    repeat (3) make_tick();
    wait (restart_count == 3);

    // Fill the finite queue without UART ticks, then verify the next read is
    // explicitly reported as overflow instead of being silently coalesced.
    read_rxdata();
    read_rxdata();
    read_rxdata();
    read_rxdata();
    read_rxdata();
    wait (overflow);
    if (u_dut.wlevel != 4) $fatal(1, "restart queue level expected 4, got %0d", u_dut.wlevel);
    $display("PASS uart_tmo_restart_cdc restarts=%0d overflow=%0b", restart_count, overflow);
    $finish;
  end

  initial begin
    #5000;
    $fatal(1, "timeout restart crossing timed out");
  end
endmodule

`default_nettype wire
