// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_run_g: run G of tb_apb_uart_bench (included inside that module, after run F, whose tasks it uses; run first
// so its rows' twins stop early in make mutants, +stop_row): the stimulus of REQ-RST-001's covers (reset asserted with the
// block idle after traffic, in a TX frame and in an RX frame, each with both FIFOs not empty and INT_STATUS.TX_DONE set;
// asserted between clock edges; the first read of each register and the first Setup cycle after each release). And the
// DEPTH 256, ADDR_W 5 bench's run (run_lite): REQ-FUNC-023's VERSION reads and REQ-PAR-002's unmapped-offset sweep. Line
// mode, BAUDDIV 1 (a frame at 8N1 is 160 cycles). The checks stay in tb_row_chk; reset_block (the bench) holds presetn
// low for three edges and returns when the synchronized reset has risen, so the next transfer's Setup cycle begins at the
// second edge with presetn sampled high, the first that UB-09 allows (D-098).

  task g_first();                       // the first read of each register after a reset (before any write)
    apb(1'b0, A_CTRL, 32'h0); apb(1'b0, A_BAUD, 32'h0); apb(1'b0, A_EN, 32'h0);
    apb(1'b0, A_ST, 32'h0);   apb(1'b0, A_INT, 32'h0);
  endtask

  // idle after traffic: TX_DONE set (one byte sent), one received byte unread, two bytes queued with TX_EN 0, uart_tx and
  // uart_rx high
  task g_build();
    reset_block();
    lc_on = 1'b0; lc_bit = 16; lc_par_en = 1'b0; lc_par_odd = 1'b0; lc_stop2 = 1'b0;
    e_div(1);
    f_ctrl(1'b1, 1'b0, 1'b0, 1'b0, 1);
    write_tx();
    send_b(8'hC3, 1'b0, 1'b0);          // 176 cycles: the TX frame (160) ends, TX_DONE is set
    f_ctrl(1'b0, 1'b0, 1'b0, 1'b0, 1);
    write_tx();
    write_tx();
  endtask

  task run_g();
    reset_block();
    g_first();                          // the reset the run starts with
    g_build();
    cycles(3);
    reset_block();                      // idle after traffic
    g_first();
    g_build();
    f_ctrl(1'b1, 1'b0, 1'b0, 1'b0, 1);  // a TX frame starts, a byte stays queued
    cycles(40);
    #2 reset_block();                   // in a TX frame, asserted in the high phase of pclk
    g_first();
    g_build();
    uart_rx = 1'b0;                     // a start bit and the first data bits of an RX frame
    cycles(40);
    reset_block();                      // in an RX frame
    g_first();
    apb(1'b1, A_CTRL, 32'h1 << uart_regs_pkg::CTRL_RX_THR_LSB | uart_regs_pkg::CTRL_RX_EN_MSK);   // a write first
    apb(1'b0, A_CTRL, 32'h0);
    reset_block();
    apb(1'b1, A_EN, 32'h0);             // another write at the second edge
    apb(1'b0, A_EN, 32'h0);
  endtask

  // the DEPTH 256, ADDR_W 5 bench: VERSION in this build, then the unmapped-offset sweep of the 32-byte window
  task run_lite();
    reset_block();
    g_first();
    apb(1'b0, A_VER, 32'h0);
    apb(1'b1, A_VER, rnd());            // errored: VERSION is read-only
    apb(1'b0, A_VER, 32'h0);            // and unchanged
    for (int a = 0; a < 32; a++) if (a % 4 != 0) begin
      apb(1'b1, 12'(a), rnd());
      apb(1'b0, 12'(a), 32'h0);
    end
    apb(1'b0, A_VER, 32'h0);
  endtask
