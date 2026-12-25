// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_run_d: run D of tb_apb_uart_bench (included inside that module, after run C, whose tasks it uses): the
// same-cycle and ordering corners of the FUNC rows' covers that runs A to C do not reach. Line mode, line monitors off
// (the divisor and the format change while frames are in flight; the checker's TX frame tracker and model check every
// cycle). Corners are steered from the strobes and the frame lengths, never left to chance: at BAUDDIV 1 the baud tick
// comes in every cycle, so a frame of n bits popped in cycle c ends in cycle c + 16n, and the next pop is in the cycle
// after (D-082, D-088); at BAUDDIV 2 the ticks come every second cycle from the pop (D-074). The strobes only time the
// stimulus; the checks stay in tb_row_chk.

  task wait_pop(output int unsigned c);                  // the next shifter pop: its cycle number
    do @(negedge pclk); while (u_dut.tx_pop !== 1'b1);
    c = cyc;
    @(posedge pclk); #1;
  endtask

  task apb_at(input int unsigned t, input logic w, input logic [11:0] a, input logic [31:0] d);   // Access in cycle t
    `B_CHECK(cyc < t, $sformatf("run D: a transfer steered to cycle %0d, now %0d", t, cyc))
    while (cyc < t - 1) cycles(1);
    apb(w, a, d);
  endtask

  // a steered corner must land where it was aimed: its cover counter moved during the step (FA-06)
  task landed(input string what, input int unsigned n0, input int unsigned n1);   // the counter before, after
    `B_CHECK(n1 > n0, $sformatf("run D: the steered corner '%s' did not land", what))
  endtask

  task wait_tx_done();                                   // no frame in flight and nothing to send
    while (u_chk.tf_on || u_chk.tx_m != 0) cycles(1);
  endtask

  task run_d();
    int unsigned c0, q, e, k0, k1, k2;
    logic [7:0]  u;
    logic [31:0] v;
    reset_block();
    lc_on = 1'b0; lc_bit = 16; lc_par_en = 1'b0; lc_par_odd = 1'b0; lc_stop2 = 1'b0;

    // BAUDDIV (REQ-FUNC-005, -006): STATUS and BAUDDIV read before any BAUDDIV write; an errored write of 0 holds nothing
    apb(1'b0, A_ST, 32'h0);
    apb(1'b0, A_BAUD, 32'h0);
    apb(1'b1, A_BAUD, 32'hFFFF_0000);
    apb(1'b0, A_BAUD, 32'h0);
    apb(1'b0, A_ST, 32'h0);
    apb(1'b1, A_BAUD, 32'd1);                             // both engines idle: loads in the next cycle
    do apb(1'b0, A_ST, 32'h0); while (rd_q[uart_regs_pkg::STATUS_BAUD_PEND_LSB]);
    ctrl_val(1, 1'b0, v);                                 // 8N1, both directions enabled, RX_THR 1
    apb(1'b1, A_CTRL, v);
    apb(1'b1, A_EN, 32'hFF);

    // REQ-FUNC-004: a write of a new value while only the receiver is in a frame is held until the frame ends (a load
    // with the transmitter alone idle would change the divisor mid-frame); then back to 1
    k0 = u_chk.f4_wr[1];
    fork
      send(1'b0, 1'b0);
      begin cycles(5 * lc_bit); apb(1'b1, A_BAUD, 32'd3); end
    join
    landed("BAUDDIV write in an RX frame", k0, u_chk.f4_wr[1]);
    apb(1'b0, A_RX, 32'h0);
    apb(1'b1, A_BAUD, 32'd1);
    do apb(1'b0, A_ST, 32'h0); while (rd_q[uart_regs_pkg::STATUS_BAUD_PEND_LSB]);

    // REQ-FUNC-008: the TX FIFO filled with TX_EN 0, then TX_EN set: every byte sent in order
    ctrl_val(1, 1'b0, v);
    apb(1'b1, A_CTRL, v & ~uart_regs_pkg::CTRL_TX_EN_MSK);
    k0 = u_chk.f8_fill;
    while (u_chk.tx_m < DEPTH) write_tx();
    apb(1'b1, A_CTRL, v);
    wait_tx_done();
    landed("fill with TX_EN 0, enable, all sent", k0, u_chk.f8_fill);

    // REQ-FUNC-004, -006, -013: BAUDDIV 2 written during a frame with 0x55 queued; the frame ends in cycle e, the next
    // cycle is the load cycle, 0x55 is popped in it and sent at the new divisor (the checker times it); a STATUS read
    // completes in the load cycle (BAUD_PEND 1); a TXDATA write completes in the 0x55 frame's end cycle with the TX FIFO
    // empty (TX_DONE set)
    k0 = u_chk.f4_ldpop; k1 = u_chk.f6_rd[1]; k2 = u_chk.f13[2];
    write_tx();
    wait_pop(c0);
    apb(1'b1, A_BAUD, 32'd2);
    apb(1'b1, A_TX, 32'h55);
    e = c0 + 16 * 10;
    apb_at(e + 1, 1'b0, A_ST, 32'h0);
    landed("0x55 popped in the load cycle", k0, u_chk.f4_ldpop);
    landed("STATUS read in the load cycle", k1, u_chk.f6_rd[1]);
    e = e + 1 + 2 * 16 * 10;
    apb_at(e, 1'b1, A_TX, 32'hA5);
    landed("TXDATA write in the end cycle, TX FIFO empty", k2, u_chk.f13[2]);
    wait_tx_done();
    apb(1'b1, A_BAUD, 32'd1);
    do apb(1'b0, A_ST, 32'h0); while (rd_q[uart_regs_pkg::STATUS_BAUD_PEND_LSB]);

    // REQ-FUNC-009, -013: TX_EN cleared by a write that completes in the pop cycle of the last byte: that frame is
    // sent whole and sets TX_DONE at its end. Both bytes are queued with TX_EN 0, so the first pop follows the enable.
    ctrl_val(1, 1'b0, v);
    apb(1'b1, A_CTRL, v & ~uart_regs_pkg::CTRL_TX_EN_MSK);
    write_tx();
    write_tx();
    apb(1'b1, A_CTRL, v);
    k0 = u_chk.f9_clr[0]; k1 = u_chk.f13[4];
    wait_pop(c0);
    apb_at(c0 + 16 * 10 + 1, 1'b1, A_CTRL, v & ~uart_regs_pkg::CTRL_TX_EN_MSK);
    wait_tx_done();
    landed("TX_EN cleared in the pop cycle", k0, u_chk.f9_clr[0]);
    landed("TX_DONE set after TX_EN cleared in the last frame", k1, u_chk.f13[4]);
    apb(1'b1, A_CTRL, v);

    // REQ-FUNC-001, TX_DONE: its source event crosses two event-FIFO pointer
    // stages and is captured by INT_STATUS three PCLK edges after frame end.
    // Place the W1C completion on that PCLK-visible set edge.
    apb(1'b1, A_INT, 32'h78);
    apb(1'b0, A_INT, 32'h0);
    apb(1'b1, A_INT, 32'h80);
    apb(1'b0, A_INT, 32'h0);
    apb(1'b1, A_EN, 32'h80);                              // TX_DONE's INT_EN bit alone: irq marks the set (REQ-FUNC-013)
    k0 = u_chk.f13_irq; k1 = u_chk.f1_meet[7];
    write_tx();
    wait_pop(c0);
    apb_at(c0 + 16 * 10 + 3, 1'b1, A_INT, 32'h80);
    apb(1'b0, A_INT, 32'h0);
    landed("TX_DONE set with INT_EN 0x80", k0, u_chk.f13_irq);
    landed("TX_DONE set in its W1C clear cycle, then read", k1, u_chk.f1_meet[7]);
    apb(1'b1, A_EN, 32'hFF);

    // REQ-FUNC-001, PE and FE: a W1C write in the PCLK event-delivery cycle
    // (8E1; the UART push source reaches INT_STATUS three PCLK edges later).
    lc_par_en = 1'b1;
    ctrl_val(1, 1'b0, v);
    apb(1'b1, A_CTRL, v);
    do @(negedge pclk); while (u_dut.ctrl_u !== v[16:0]); // calibrate q only after the applied 8E1 format is active
    c0 = cyc;
    fork
      send(1'b0, 1'b0);
      begin do @(negedge pclk); while (u_dut.rx_push !== 1'b1); q = cyc - c0; end
    join
    apb(1'b0, A_RX, 32'h0);
    for (int k = 0; k < 2; k++) begin
      c0 = cyc;
      k0 = u_chk.f1_meet[(k == 0) ? 6 : 5];
      fork
        send(k == 0, k == 1);
        apb_at(c0 + q + 3, 1'b1, A_INT, (k == 0) ? 32'h40 : 32'h20);
      join
      apb(1'b0, A_INT, 32'h0);
      landed((k == 0) ? "PE set in its W1C clear cycle, then read" : "FE set in its W1C clear cycle, then read", k0,
             u_chk.f1_meet[(k == 0) ? 6 : 5]);
      apb(1'b0, A_RX, 32'h0);
    end

    // D-114 v1.0 CDC: a PCLK read does not release UART-local full early. The
    // overlapping push is dropped; the read returns the old head, then DEPTH-1
    // reads drain the remaining entries and RX_OVR is visible in INT_STATUS.
    while (u_chk.rxq.size() < DEPTH) send(1'b0, 1'b0);
    do u = 8'(rnd()); while (u == 8'h0 || u_chk.rxq_has(u));
    c0 = cyc;
    k0 = u_chk.ce8[5];
    fork
      send_b(u, 1'b0, 1'b0);
      apb_at(c0 + q, 1'b0, A_RX, 32'h0);
    join
    repeat (DEPTH - 1) apb(1'b0, A_RX, 32'h0);
    apb(1'b0, A_INT, 32'h0);
    landed("D-114 full/read/push follows UART-local full", k0, u_chk.ce8[5]);

    // REQ-FUNC-015's coverage (its cell): whole frames in 8N1, 8E1, 8O1, 8N2 and 8E2, each carrying 0x00, 0xFF, 0x55,
    // 0xAA and each one-hot byte, back to back at BAUDDIV 1 (the TX FIFO kept from running empty); then two frames at
    // BAUDDIV 109 (57600 baud at 100 MHz), the large divisor. The format changes only with the transmitter idle.
    for (int f = 0; f < 5; f++) begin
      wait_tx_done();
      lc_par_en = (f == 1 || f == 2 || f == 4); lc_par_odd = (f == 2); lc_stop2 = (f >= 3);
      ctrl_val(1, 1'b0, v);
      apb(1'b1, A_CTRL, v);
      for (int i = 0; i < 12; i++) begin
        case (i)
          0: u = 8'h00;
          1: u = 8'hFF;
          2: u = 8'h55;
          3: u = 8'hAA;
          default: u = 8'(1 << (i - 4));
        endcase
        while (u_chk.tx_m >= DEPTH) cycles(1);
        apb(1'b1, A_TX, {24'h0, u});
      end
    end
    wait_tx_done();
    apb(1'b1, A_BAUD, 32'd109);
    do apb(1'b0, A_ST, 32'h0); while (rd_q[uart_regs_pkg::STATUS_BAUD_PEND_LSB]);
    apb(1'b1, A_TX, 32'h55);
    apb(1'b1, A_TX, 32'hAA);
    wait_tx_done();
    n_cyc[3] = cyc;
  endtask
