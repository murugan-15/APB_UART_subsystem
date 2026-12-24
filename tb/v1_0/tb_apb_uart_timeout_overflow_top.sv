// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`timescale 1ns/1ps
`default_nettype none
module tb_apb_uart_timeout_overflow_top #(parameter bit ASSERT_ON_OVERFLOW=1'b0);
  logic pclk=0,clk_uart=0,presetn=0,psel=0,penable=0,pwrite=0,uart_rx=1;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [11:0] paddr='0; logic [31:0] pwdata='0,prdata; logic pready,pslverr,uart_tx,irq;
  logic failed=0; integer accepted=0,restarts;
  initial forever #5 pclk=~pclk;
  initial begin #1; forever #100 clk_uart=~clk_uart; end
  apb_uart #(.DEPTH(4),.ADDR_W(12),.TMO_ASSERT_ON_OVERFLOW(ASSERT_ON_OVERFLOW)) u_dut
    (.pclk,.clk_uart,.presetn,.psel,.penable,.pwrite,.paddr,.pwdata,.prdata,.pready,.pslverr,.uart_rx,.uart_tx,.irq);
  always @(posedge clk_uart) if(u_dut.u_tmo_restart_cdc.restart) restarts<=restarts+1;
  task automatic reset_block; presetn=0; repeat(3)@(posedge pclk); #1 presetn=1; wait(u_dut.p_rst_n&&u_dut.u_rst_n); repeat(3)@(posedge pclk); endtask
  task automatic wr(input logic [11:0] a,input logic [31:0] d); @(negedge pclk);psel=1;pwrite=1;paddr=a;pwdata=d;@(negedge pclk);penable=1;#1;if(pready!==1||pslverr!==0)failed=1;@(negedge pclk);psel=0;penable=0;pwrite=0; endtask
  task automatic rd; @(negedge pclk);psel=1;pwrite=0;paddr=12'h004;@(negedge pclk);penable=1;#1;if(pready!==1||pslverr!==0||prdata!==0)failed=1;accepted++;@(negedge pclk);psel=0;penable=0; endtask
  initial begin restarts=0;reset_block();wr(12'h010,32'd1);wait(u_dut.div_u==16'd1);repeat(17)rd();if(accepted!=17||u_dut.u_tmo_restart_cdc.u_read_events.wlevel!=16)failed=1;if(!ASSERT_ON_OVERFLOW&&!u_dut.rx_restart_overflow)failed=1;repeat(40)@(posedge clk_uart);if(!ASSERT_ON_OVERFLOW&&restarts!=16)failed=1;reset_block();if(u_dut.u_tmo_restart_cdc.u_read_events.wlevel!=0||u_dut.rx_restart_overflow)failed=1;if(failed)$fatal(1,"APB timeout overflow failed");$display("PASS APB timeout overflow accepted=%0d restarts=%0d",accepted,restarts);$finish;end
  initial begin #200000;$fatal(1,"APB timeout overflow timed out");end
endmodule
`default_nettype wire
