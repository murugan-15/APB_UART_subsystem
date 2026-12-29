// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`timescale 1ns/1ps
`default_nettype none

module tb_apb_uart_v1 #(
  parameter int unsigned P_HALF = 5,
  parameter int unsigned U_HALF = 7,
  parameter int unsigned U_PHASE = 2
);
  logic pclk, clk_uart;
  logic presetn = 1'b0;
  logic psel = 1'b0, penable = 1'b0, pwrite = 1'b0, uart_rx = 1'b1;
  logic [11:0] paddr = '0;
  logic [31:0] pwdata = '0, prdata;
  logic pready, pslverr, uart_tx, irq;
  logic [31:0] read_value;
  logic [7:0] expected [0:3];
  logic failed = 1'b0;

  // Functional coverage for the integrated APB regression. Keep this separate
  // from the requirement-specific checker counters below: these bins show that
  // each register class and both transfer directions were exercised by this
  // integrated scenario, while the row counters retain the detailed corners.
  function automatic int unsigned regression_addr_class(input logic [11:0] addr);
    case (addr)
      12'h000: return 0; // TXDATA
      12'h004: return 1; // RXDATA
      12'h008: return 2; // STATUS
      12'h00C: return 3; // CTRL
      12'h010: return 4; // BAUDDIV
      12'h014: return 5; // INT_EN
      12'h018: return 6; // INT_STATUS
      default: return 7; // unclassified address; intentionally visible as a bin
    endcase
  endfunction

  // Generated covergroup bookkeeping triggers UNUSEDSIGNAL under -Wall;
  // keep the waiver local to this instrumentation only.
  /* verilator lint_off UNUSEDSIGNAL */
  /* verilator lint_off VARHIDDEN */
  covergroup apb_regression_cg with function sample(int unsigned sampled_addr_class, bit sampled_is_write);
    option.per_instance = 1;
    cp_register: coverpoint sampled_addr_class {
      bins txdata = {0};
      bins rxdata = {1};
      bins status = {2};
      bins ctrl = {3};
      bins bauddiv = {4};
      bins int_en = {5};
      bins int_status = {6};
    }
    cp_direction: coverpoint sampled_is_write {
      bins read = {0};
      bins write = {1};
    }
  endgroup
  /* verilator lint_on VARHIDDEN */
  /* verilator lint_on UNUSEDSIGNAL */

  apb_regression_cg apb_reg_cov = new();

  always @(posedge pclk) begin
    if (presetn && psel && penable && pready)
      apb_reg_cov.sample(regression_addr_class(paddr), pwrite);
  end

  // NF-002 / D-116 evidence: queue each accepted PCLK RXDATA read and retire
  // it only when the UART-domain restart pulse is consumed. Latency counts
  // clk_uart rising edges strictly after the completed read through restart.
  integer mon_tmo_reads = 0, mon_tmo_restarts = 0;
  wire signed [31:0] mon_tmo_pending = mon_tmo_reads - mon_tmo_restarts;
  integer mon_tmo_head = 0, mon_tmo_tail = 0, mon_tmo_max = 0;
  integer mon_tmo_age [0:15];
  time mon_tmo_read_time [0:15];
  bit mon_tmo_overflow = 1'b0, mon_tmo_unmatched = 1'b0;

  always @(posedge pclk) begin
    if (u_dut.rx_rd) begin
      if (mon_tmo_pending == 16) begin
        mon_tmo_overflow = 1'b1;
      end else begin
        mon_tmo_read_time[mon_tmo_tail] = $time;
        mon_tmo_age[mon_tmo_tail] = 0;
        mon_tmo_tail = (mon_tmo_tail + 1) % 16;
        mon_tmo_reads = mon_tmo_reads + 1;
      end
    end
  end

  always @(posedge clk_uart) begin
    for (int q = 0; q < 16; q++) begin
      if ((q < mon_tmo_pending) && ($time > mon_tmo_read_time[(mon_tmo_head + q) % 16]))
        mon_tmo_age[(mon_tmo_head + q) % 16] = mon_tmo_age[(mon_tmo_head + q) % 16] + 1;
    end
    if (u_dut.rx_restart) begin
      if (mon_tmo_pending == 0) begin
        mon_tmo_unmatched = 1'b1;
      end else begin
        if (mon_tmo_age[mon_tmo_head] > mon_tmo_max)
          mon_tmo_max = mon_tmo_age[mon_tmo_head];
        $display("NF002_TMO_TOKEN read=%0d latency=%0d_UART_CYCLES", mon_tmo_restarts + 1,
                 mon_tmo_age[mon_tmo_head]);
        mon_tmo_head = (mon_tmo_head + 1) % 16;
        mon_tmo_restarts = mon_tmo_restarts + 1;
      end
    end
  end

  initial begin pclk = 1'b0; forever #(P_HALF) pclk = ~pclk; end
  initial begin clk_uart = 1'b0; #(U_PHASE); forever #(U_HALF) clk_uart = ~clk_uart; end

  apb_uart #(.DEPTH(4), .ADDR_W(12)) u_dut (
    .pclk(pclk), .clk_uart(clk_uart), .presetn(presetn), .psel(psel), .penable(penable),
    .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .prdata(prdata), .pready(pready),
    .pslverr(pslverr), .uart_rx(uart_rx), .uart_tx(uart_tx), .irq(irq)
  );

  task automatic apb_write(input logic [11:0] addr, input logic [31:0] data);
    @(negedge pclk); psel = 1'b1; penable = 1'b0; pwrite = 1'b1; paddr = addr; pwdata = data;
    @(negedge pclk); penable = 1'b1;
    #1;
    if (pready !== 1'b1) begin $display("FAIL PREADY low on write"); failed = 1'b1; end
    if (pslverr !== 1'b0) begin
      $display("FAIL APB write addr=%h data=%h PSLVERR=%b", addr, data, pslverr);
      failed = 1'b1;
    end
    @(negedge pclk); psel = 1'b0; penable = 1'b0; pwrite = 1'b0;
  endtask

  task automatic apb_read(input logic [11:0] addr, output logic [31:0] data);
    @(negedge pclk); psel = 1'b1; penable = 1'b0; pwrite = 1'b0; paddr = addr;
    @(negedge pclk); penable = 1'b1;
    #1;
    if (pready !== 1'b1) begin $display("FAIL PREADY low on read"); failed = 1'b1; end
    data = prdata;
    if (pslverr !== 1'b0) begin
      $display("FAIL APB read addr=%h PSLVERR=%b", addr, pslverr);
      failed = 1'b1;
    end
    @(negedge pclk); psel = 1'b0; penable = 1'b0;
  endtask

  task automatic wait_status(input logic [31:0] mask, input logic [31:0] expected_mask, input integer limit);
    integer i;
    logic [31:0] status_word;
    begin
      status_word = '0;
      for (i = 0; i < limit; i++) begin
        apb_read(12'h008, status_word);
        if ((status_word & mask) == expected_mask) i = limit;
      end
      if ((status_word & mask) != expected_mask) begin
        $display("FAIL STATUS mask=%h expected=%h actual=%h", mask, expected_mask, status_word);
        failed = 1'b1;
      end
    end
  endtask

  task automatic wait_int_status(input logic [31:0] mask, input logic [31:0] expected_mask, input integer limit);
    integer i;
    logic [31:0] value;
    begin
      value = '0;
      for (i = 0; i < limit; i++) begin
        apb_read(12'h018, value);
        if ((value & mask) == expected_mask) i = limit;
      end
      if ((value & mask) != expected_mask) begin
        $display("FAIL INT_STATUS mask=%h expected=%h actual=%h", mask, expected_mask, value);
        failed = 1'b1;
      end
    end
  endtask

  task automatic reset_block;
    presetn = 1'b0;
    psel = 1'b0; penable = 1'b0; pwrite = 1'b0; paddr = '0; pwdata = '0; uart_rx = 1'b1;
    repeat (3) @(posedge pclk);
    #1 presetn = 1'b1;
    wait (u_dut.p_rst_n && u_dut.u_rst_n);
    @(negedge pclk);
  endtask

  // Send a real external 8N1 frame with an invalid low stop bit.
  task automatic send_bad_stop(input logic [7:0] data);
    @(negedge clk_uart); uart_rx = 1'b0;
    repeat (16 * u_dut.div_u) @(negedge clk_uart);
    for (int bit_index = 0; bit_index < 8; bit_index++) begin
      uart_rx = data[bit_index];
      repeat (16 * u_dut.div_u) @(negedge clk_uart);
    end
    uart_rx = 1'b0;
    repeat (16 * u_dut.div_u) @(negedge clk_uart);
    uart_rx = 1'b1;
    repeat (16 * u_dut.div_u) @(negedge clk_uart);
  endtask

  initial begin
    integer i;
    integer tmo_read_base, tmo_restart_base;
    expected[0] = 8'hA5; expected[1] = 8'h3C; expected[2] = 8'hC3; expected[3] = 8'h96;
    reset_block();
    $display("stage reset complete");

    // BAUDDIV must remain pending until its UART-domain apply acknowledgement
    // has crossed back to PCLK (D-115).
    apb_write(12'h010, 32'd2);
    wait_status(32'h20, 32'h00, 80);
    $display("stage BAUDDIV acknowledged div=%0d", u_dut.div_u);
    // Update twice while the mailbox is carrying a request.
    apb_write(12'h010, 32'd3);
    apb_write(12'h010, 32'd4);
    wait_status(32'h20, 32'h00, 80);
    if (u_dut.div_u !== 16'd4) begin
      $display("FAIL BAUDDIV latest value not applied: %0d", u_dut.div_u);
      failed = 1'b1;
    end
    // Two legal CTRL writes without waiting for the first mailbox transfer to
    // finish. The second value must supersede the first while WAIT_ACK is active.
    apb_write(12'h00C, 32'h122); // RX_EN, LOOPBACK, RX_THR=1; TX disabled
    apb_write(12'h00C, 32'h222); // RX_EN, LOOPBACK, RX_THR=2; TX remains disabled
    wait (u_dut.ctrl_u == 17'h00222 && u_dut.loopback_q);
    $display("stage CTRL applied");
    apb_write(12'h014, 32'h00000098); // enable TX_OVF, RX_OVR and TX_DONE irq sources
    for (i = 0; i < 4; i++) apb_write(12'h000, {24'h0, expected[i]});
    apb_write(12'h000, 32'h000000EE); // full at PCLK: drop and set TX_OVF
    wait_status(32'h02, 32'h02, 10);
    $display("stage TX FIFO full");
    apb_write(12'h00C, 32'h123); // enable transmitter after FIFO fill

    wait (u_dut.rx_level == 4);
    $display("stage RX FIFO full count=%0d", u_dut.rx_level);
    wait_status(32'h11, 32'h11, 2000); // TX FIFO empty and transmitter IDLE
    wait (u_dut.rx_idle);
    $display("stage first four frames received");
    apb_write(12'h018, 32'h00000080); // clear first batch's TX_DONE before next frame
    apb_write(12'h000, 32'h00000055);
    wait_int_status(32'h90, 32'h90, 2000); // RX_OVR and a new TX_DONE prove the fifth frame completed
    $display("stage overrun frame complete");

    apb_read(12'h018, read_value);
    if (!read_value[3] || !read_value[4] || !read_value[7]) begin
      $display("FAIL event status expected TX_OVF/RX_OVR/TX_DONE, got %h", read_value);
      failed = 1'b1;
    end
    if (irq !== 1'b1) begin
      $display("FAIL IRQ did not reflect enabled sticky event sources");
      failed = 1'b1;
    end
    for (i = 0; i < 4; i++) begin
      apb_read(12'h004, read_value);
      if (read_value[7:0] !== expected[i] || read_value[9:8] !== 2'b00) begin
        $display("FAIL RXDATA[%0d] expected=%h/00 actual=%h", i, expected[i], read_value[9:0]);
        failed = 1'b1;
      end
    end

    // Receive a malformed frame on the public RX pin after draining the FIFO.
    apb_write(12'h00C, 32'h103); // TX/RX enabled, loopback off
    wait (!u_dut.loopback_q);
    send_bad_stop(8'h5A);
    wait_status(32'h04, 32'h00, 200); // RX FIFO gained the malformed frame
    apb_read(12'h004, read_value);
    if (!read_value[8]) begin
      $display("FAIL external bad stop did not flag framing error: %h", read_value);
      failed = 1'b1;
    end
    $display("stage external framing error received");

    // Six empty reads are legal RXDATA reads and each must enqueue a distinct
    // timeout-restart token. At divisor 64 all six fit before the next tick.
    wait (mon_tmo_pending == 0);
    apb_write(12'h010, 32'd64);
    wait_status(32'h20, 32'h00, 200);
    tmo_read_base = mon_tmo_reads;
    tmo_restart_base = mon_tmo_restarts;
    for (i = 0; i < 6; i++) apb_read(12'h004, read_value);
    if (mon_tmo_reads != tmo_read_base + 6 || mon_tmo_pending != 6 || mon_tmo_overflow) begin
      $display("FAIL NF-002 timeout queue did not accept six reads: reads=%0d pending=%0d overflow=%b",
               mon_tmo_reads - tmo_read_base, mon_tmo_pending, mon_tmo_overflow);
      failed = 1'b1;
    end
    if (mon_tmo_restarts != tmo_restart_base) begin
      $display("FAIL NF-002 reads were not queued before the first timeout tick");
      failed = 1'b1;
    end
    for (i = 0; i < 512 && mon_tmo_restarts < tmo_restart_base + 6; i++) begin
      @(posedge clk_uart);
      #1ps;
    end
    if (mon_tmo_restarts != tmo_restart_base + 6 || mon_tmo_pending != 0 ||
        mon_tmo_overflow || mon_tmo_unmatched || mon_tmo_max > 450) begin
      $display("FAIL NF-002 restart delivery: reads=%0d restarts=%0d pending=%0d overflow=%b unmatched=%b max=%0d",
               mon_tmo_reads - tmo_read_base, mon_tmo_restarts - tmo_restart_base,
               mon_tmo_pending, mon_tmo_overflow, mon_tmo_unmatched, mon_tmo_max);
      failed = 1'b1;
    end else begin
      $display("NF002_TMO_SUMMARY divisor=64 queued=6 restarted=6 max_latency=%0d_UART_CYCLES limit=450",
               mon_tmo_max);
    end

    // Reset during a live TX frame must asynchronously clear the UART output
    // and release both domains on their own clock edges.
    apb_write(12'h000, 32'h000000A5);
    wait (!u_dut.tx_idle);
    #1 presetn = 1'b0;
    #1;
    if (uart_tx !== 1'b1) begin
      $display("FAIL uart_tx did not return high on asynchronous reset assertion");
      failed = 1'b1;
    end
    reset_block();
    apb_read(12'h008, read_value);
    if (read_value !== 32'h15) begin
      $display("FAIL reset STATUS expected 0x15, got %h", read_value);
      failed = 1'b1;
    end
    if (failed) $fatal(1, "integrated APB UART v1.0 checks failed");
    $display("PASS apb_uart_v1 P_HALF=%0d U_HALF=%0d phase=%0d", P_HALF, U_HALF, U_PHASE);
    $finish;
  end

  initial begin
    #500000;
    $fatal(1, "integrated APB UART v1.0 timed out");
  end
endmodule

`default_nettype wire
