// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_run_f: run F of tb_apb_uart_bench (included inside that module, after runs C to E, whose tasks it uses;
// the bench runs it first and its tail last, so the twins of its rows stop early in make mutants, +stop_row): the stimulus of the ERR and TIM rows' covers (REQ-ERR-001 to -010, -013 to -016, REQ-TIM-001 to -003) that runs A to
// E do not reach. Line mode, line monitors off. BAUDDIV 1 but in REQ-TIM-003's part: a tick every cycle, so a frame at
// 8N1 is 160 cycles and the RX timeout 640 to 768 cycles. Same-cycle corners are steered from the measured push delay
// of a frame (f_q, from the frame's start) and the pop period (161 cycles at 8N1, run D), and each is checked to have
// landed (landed(), run D). The checks stay in tb_row_chk; the strobes only time the stimulus. Bytes: every TX byte
// queued differs from the dropped 0xEE; every RX byte differs from the one before it.

  int unsigned f_q = 0;                 // cycles from a frame's start on uart_rx to its push strobe, in the format now

  task f_ctrl(input bit txen, input bit pen, input bit podd, input bit two, input int unsigned thr);   // RX_EN 1
    lc_par_en = pen; lc_par_odd = podd; lc_stop2 = two;
    apb(1'b1, A_CTRL, 32'(thr) << uart_regs_pkg::CTRL_RX_THR_LSB | 32'(txen) | uart_regs_pkg::CTRL_RX_EN_MSK
                      | 32'(pen) << uart_regs_pkg::CTRL_PARITY_EN_LSB | 32'(podd) << uart_regs_pkg::CTRL_PARITY_ODD_LSB
                      | 32'(two) << uart_regs_pkg::CTRL_STOP2_LSB);
  endtask

  // one frame of byte b on uart_rx in the format of lc_par_en, lc_par_odd, lc_stop2 (send_b, run C); its push delay
  // into f_q (a frame that is never pushed gives up after 4000 cycles: the checks report it)
  task f_frame(input logic [7:0] b, input bit bad_par, input bit bad_stop);
    int unsigned c0, k;
    c0 = cyc;
    fork
      send_b(b, bad_par, bad_stop);
      begin
        k = 0;
        do begin @(negedge pclk); k++; end while (u_dut.rx_push !== 1'b1 && k < 4000);
        f_q = cyc - c0;
      end
    join
  endtask

  task f_loopback_ctrl(input bit loopback, input bit pen, input bit podd, input bit two);
    logic [31:0] v;
    v = uart_regs_pkg::CTRL_TX_EN_MSK | uart_regs_pkg::CTRL_RX_EN_MSK
      | (32'd1 << uart_regs_pkg::CTRL_RX_THR_LSB)
      | (32'(pen) << uart_regs_pkg::CTRL_PARITY_EN_LSB)
      | (32'(podd) << uart_regs_pkg::CTRL_PARITY_ODD_LSB)
      | (32'(two) << uart_regs_pkg::CTRL_STOP2_LSB)
      | (loopback ? uart_regs_pkg::CTRL_LOOPBACK_MSK : 32'h0);
    apb(1'b1, A_CTRL, v);
  endtask

  task f_loopback_wait(input bit want);
    int unsigned budget;
    budget = 2000;
    while (u_chk.m_loopback !== want && budget != 0) begin cycles(1); budget--; end
    `B_CHECK(u_chk.m_loopback === want,
             $sformatf("run F: independent LOOPBACK model did not reach %b", want))
  endtask

  task f_loopback_frame(input logic [7:0] b, input int unsigned format_bin);
    int unsigned before_count, budget;
    before_count = u_chk.f14_formats[format_bin];
    apb(1'b1, A_TX, {24'h0, b});
    wait_tx_done();
    budget = 1000;
    while (u_chk.rxq.size() == 0 && budget != 0) begin cycles(1); budget--; end
    `B_CHECK(u_chk.rxq.size() != 0, $sformatf("run F: loopback byte %02h did not reach RX queue", b))
    apb(1'b0, A_RX, 32'h0);
    `B_CHECK(rd_q[7:0] === b, $sformatf("run F: loopback RXDATA %02h, expected %02h", rd_q[7:0], b))
    `B_CHECK(u_chk.f14_formats[format_bin] > before_count,
             $sformatf("run F: loopback format bin %0d did not land", format_bin))
  endtask

  // a frame of byte b and a transfer whose Access cycle comes off cycles after the frame's push (f_q measured before)
  task f_on_push(input logic [7:0] b, input bit bad_par, input bit bad_stop, input int unsigned off, input logic w,
                 input logic [11:0] a, input logic [31:0] d);
    int unsigned c0;
    c0 = cyc;
    fork
      send_b(b, bad_par, bad_stop);
      begin
        while (cyc < c0 + f_q + off - 1) cycles(1);
        apb(w, a, d);
      end
    join
  endtask

  task f_reads(input int unsigned n);   // n RXDATA reads
    repeat (n) apb(1'b0, A_RX, 32'h0);
  endtask

  task f_regs();                        // a read of every readable register but RXDATA
    apb(1'b0, A_ST, 32'h0);   apb(1'b0, A_CTRL, 32'h0); apb(1'b0, A_BAUD, 32'h0);
    apb(1'b0, A_EN, 32'h0);   apb(1'b0, A_INT, 32'h0);  apb(1'b0, A_VER, 32'h0);
  endtask

  task f_reach(input int unsigned n);   // the RX timeout count (the checker's) to at least n
    while (u_chk.m_tmo < n) cycles(1);
  endtask

  task run_f();
    int unsigned c, k0, lb_drain_budget;
    reset_block();
    lc_on = 1'b0; lc_bit = 16; lc_par_en = 1'b0; lc_par_odd = 1'b0; lc_stop2 = 1'b0;
    e_div(1);

    // REQ-FUNC-014/022: independent expected loopback state, TX-frame-derived
    // RX scoreboard, external RX noise rejection, and deferred clear/readback.
    f_loopback_ctrl(1'b1, 1'b0, 1'b0, 1'b0);   // 8N1 set while both engines idle
    f_loopback_wait(1'b1);
    uart_rx = 1'b0; cycles(6); uart_rx = 1'b1; cycles(6);
    f_loopback_frame(8'hA6, 0);

    f_loopback_ctrl(1'b1, 1'b1, 1'b0, 1'b0);   // 8E1
    f_loopback_wait(1'b1);
    f_loopback_frame(8'h3C, 1);

    f_loopback_ctrl(1'b1, 1'b0, 1'b0, 1'b1);   // 8N2
    f_loopback_wait(1'b1);
    f_loopback_frame(8'h5A, 2);

    f_loopback_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    f_loopback_wait(1'b1);
    apb(1'b1, A_TX, {24'h0, 8'hD3});
    begin
      int unsigned budget;
      budget = 1000;
      while (!u_chk.tf_on && budget != 0) begin cycles(1); budget--; end
      `B_CHECK(u_chk.tf_on, "run F: TX frame did not start before deferred LOOPBACK clear")
    end
    f_loopback_ctrl(1'b0, 1'b0, 1'b0, 1'b0);   // requested while TX/RX frame is active
    apb(1'b0, A_CTRL, 32'h0);                  // software sees new value before held mux changes
    `B_CHECK(!rd_q[uart_regs_pkg::CTRL_LOOPBACK_LSB], "run F: CTRL read did not show deferred LOOPBACK clear")
    wait_tx_done();
    f_loopback_wait(1'b0);
    // LOOPBACK remains active until the in-flight D3 frame finishes, so its
    // expected RX byte is queued before the external post-clear frame.
    lb_drain_budget = 1000;
    while (u_chk.rxq.size() == 0 && lb_drain_budget != 0) begin cycles(1); lb_drain_budget--; end
    `B_CHECK(u_chk.rxq.size() != 0, "run F: deferred-clear D3 loopback byte did not reach RX queue")
    if (u_chk.rxq.size() != 0) begin
      apb(1'b0, A_RX, 32'h0);
      `B_CHECK(rd_q[7:0] === 8'hD3, $sformatf("run F: deferred-clear loopback RXDATA %02h, expected D3", rd_q[7:0]))
    end
    f_frame(8'h69, 1'b0, 1'b0);                // external RX selected after both engines are idle
    apb(1'b0, A_RX, 32'h0);
    `B_CHECK(rd_q[7:0] === 8'h69, "run F: external frame after LOOPBACK clear was not received")

    // REQ-ERR-004: a write and a read of every offset of the 4 KB window with no register (all but 0x00 to 0x1C in
    // steps of 4, D-071)
    for (int a = 0; a < 4096; a++) if (a >= 32 || a % 4 != 0) begin
      apb(1'b1, 12'(a), rnd());
      apb(1'b0, 12'(a), 32'h0);
    end
    // REQ-ERR-005, -006 with both FIFOs empty
    apb(1'b1, A_RX, rnd()); apb(1'b1, A_ST, rnd()); apb(1'b1, A_VER, rnd()); apb(1'b0, A_TX, 32'h0);

    // REQ-ERR-014: DIV 0 with all bits 0 and with the bits above it set; a 0 while a written value is held (a TX
    // frame in flight holds it, D-081)
    apb(1'b1, A_BAUD, 32'h0);
    apb(1'b1, A_BAUD, 32'h5A5A_0000);
    f_ctrl(1'b1, 1'b0, 1'b0, 1'b0, 1);
    apb(1'b1, A_TX, 32'h41);
    apb(1'b1, A_BAUD, 32'd2);
    apb(1'b1, A_BAUD, 32'h0);
    apb(1'b0, A_BAUD, 32'h0);
    e_div(1);

    // REQ-ERR-015, -016: CTRL writes with RX_THR 0, DEPTH + 1, 511 and with LOOPBACK 1 (RX_THR 1, then 0), every other
    // field the inverse of CTRL's (TX_EN 1, RX_EN 1, 8N1 now: 0x1C), each read back
    apb(1'b1, A_CTRL, 32'h1C);                                  apb(1'b0, A_CTRL, 32'h0);
    apb(1'b1, A_CTRL, 32'h1C | 32'(DEPTH + 1) << 8);            apb(1'b0, A_CTRL, 32'h0);
    apb(1'b1, A_CTRL, 32'h1C | 32'h1FF << 8);                   apb(1'b0, A_CTRL, 32'h0);
    apb(1'b1, A_CTRL, 32'h11C | uart_regs_pkg::CTRL_LOOPBACK_MSK); apb(1'b0, A_CTRL, 32'h0);
    apb(1'b1, A_CTRL, 32'h1C | uart_regs_pkg::CTRL_LOOPBACK_MSK);  apb(1'b0, A_CTRL, 32'h0);

    // REQ-ERR-007 (and -005, -006 with the FIFOs in use): each error kind with the TX FIFO full (TX_EN 0), one RX byte
    // held and TX_OVF clear, then a read of every register; INT_EN 0x02 with RX_THR DEPTH, so a stored RX_THR 0 shows
    // at irq. The errored CTRL writes invert every field but RX_THR and LOOPBACK (CTRL 8N1 with RX_EN 1: 0x1D)
    wait_tx_done();
    f_ctrl(1'b0, 1'b0, 1'b0, 1'b0, DEPTH);
    apb(1'b1, A_EN, 32'h02);
    for (int i = 0; i < int'(DEPTH); i++) apb(1'b1, A_TX, 32'h11 + 32'(i));
    f_frame(8'h5A, 1'b0, 1'b0);
    for (int k = 0; k < 12; k++) begin
      case (k)
        0: apb(1'b0, 12'h020, 32'h0);              1: apb(1'b1, 12'h020, rnd());
        2: apb(1'b0, 12'h005, 32'h0);              3: apb(1'b1, 12'h001, rnd());   // 0x01: the TXDATA word
        4: apb(1'b1, A_RX, rnd());                 5: apb(1'b1, A_ST, rnd());
        6: apb(1'b1, A_VER, rnd());                7: apb(1'b0, A_TX, 32'h0);
        8: apb(1'b1, A_BAUD, 32'hFFFF_0000);       9: apb(1'b1, A_CTRL, 32'h1D);
        10: apb(1'b1, A_CTRL, 32'h1D | 32'(DEPTH + 1) << 8);
        // RX_THR=511 is the final REQ-ERR-007 bin. LOOPBACK=1 is legal in
        // v1.0 and is exercised by REQ-FUNC-014, so it cannot stand in for
        // this errored-transfer scenario.
        default: apb(1'b1, A_CTRL, (32'h11D | uart_regs_pkg::CTRL_LOOPBACK_MSK)
                                      | (32'h1FF << uart_regs_pkg::CTRL_RX_THR_LSB));
      endcase
      f_regs();
    end
    apb(1'b0, A_RX, 32'h0);
    apb(1'b1, A_EN, 32'h0);
    f_ctrl(1'b1, 1'b0, 1'b0, 1'b0, 1);
    wait_tx_done();

    // REQ-ERR-001, -002: TX_OVF set by a write at full, cleared by a W1C write; then a write at full with no pop
    // (TX_EN 0), its INT_STATUS read, and the drain with no write. Again with the write in a pop's cycle (TX_EN 1).
    f_ctrl(1'b0, 1'b0, 1'b0, 1'b0, 1);
    for (int i = 0; i < int'(DEPTH); i++) apb(1'b1, A_TX, 32'h11 + 32'(i));
    apb(1'b1, A_TX, 32'hEE);
    apb(1'b1, A_INT, 32'h08);
    apb(1'b1, A_TX, 32'hEE);
    apb(1'b0, A_INT, 32'h0);
    f_ctrl(1'b1, 1'b0, 1'b0, 1'b0, 1);
    wait_tx_done();
    cycles(200);                                                // a frame more would show here
    apb(1'b1, A_INT, 32'h08);
    apb(1'b1, A_TX, 32'h21);
    wait_pop(c);                                                // first frame starts, leaving the write side empty
    for (int i = 0; i < int'(DEPTH); i++) apb(1'b1, A_TX, 32'h22 + 32'(i)); // fill before the next pop
    apb_at(c + 161, 1'b1, A_TX, 32'hEE);                        // full at the next pop: remote pointer not yet visible
    `B_CHECK(u_chk.e1_kind[1] == 1'b1, "run F: the TXDATA write at full did not land in a pop's cycle")
    apb(1'b0, A_INT, 32'h0);
    wait_tx_done();
    cycles(200);

    // REQ-ERR-003: an empty read with no push, STATUS, a byte, its read; an empty read beside a push, STATUS, its read
    apb(1'b0, A_RX, 32'h0); apb(1'b0, A_ST, 32'h0);
    f_frame(8'h6B, 1'b0, 1'b0);
    apb(1'b0, A_RX, 32'h0);
    k0 = u_chk.ce3[1];
    f_on_push(8'h7C, 1'b0, 1'b0, 0, 1'b0, A_RX, 32'h0);
    apb(1'b0, A_ST, 32'h0); apb(1'b0, A_RX, 32'h0);
    landed("REQ-ERR-003 empty read beside a push", k0, u_chk.ce3[1]);

    // REQ-ERR-008, -009 (INT_EN 0x10): overruns of a full RX FIFO: one, one more in a row; RX_OVR read, cleared, set
    // again; one in the cycle before a read; one in the cycle of RX_OVR's W1C clear; the DEPTH reads; then a read of a
    // full FIFO beside a push and the overrun at the next completion
    apb(1'b1, A_EN, 32'h10);
    for (int i = 0; i < int'(DEPTH); i++) f_frame(8'h80 + 8'(i), 1'b0, 1'b0);
    f_frame(8'hC1, 1'b0, 1'b0);
    f_frame(8'hC2, 1'b0, 1'b0);
    apb(1'b0, A_INT, 32'h0);
    apb(1'b1, A_INT, 32'h10);
    f_frame(8'hC3, 1'b0, 1'b0);
    k0 = u_chk.ce8[3];
    f_on_push(8'hC4, 1'b0, 1'b0, 1, 1'b0, A_RX, 32'h0);
    landed("REQ-ERR-008 overrun in the cycle before a read", k0, u_chk.ce8[3]);
    f_frame(8'hC5, 1'b0, 1'b0);
    // RX_OVR is sticky-set after its counted event crosses into PCLK. Aim the
    // W1C completion at the checker edge that samples that PCLK event.
    f_on_push(8'hC6, 1'b0, 1'b0, 3, 1'b1, A_INT, 32'h10);
    `B_CHECK(u_chk.meet_pend[4] == 1'b1, "run F: RX_OVR's W1C clear did not land in an overrun's cycle")
    apb(1'b0, A_INT, 32'h0);
    f_reads(DEPTH);
    for (int i = 0; i < int'(DEPTH); i++) f_frame(8'h90 + 8'(i), 1'b0, 1'b0);
    k0 = u_chk.ce8[5];
    f_on_push(8'hD1, 1'b0, 1'b0, 0, 1'b0, A_RX, 32'h0);
    landed("REQ-ERR-008 read of a full RX FIFO beside a push", k0, u_chk.ce8[5]);
    f_frame(8'hD2, 1'b0, 1'b0);
    f_reads(DEPTH);

    // REQ-ERR-010 (INT_EN 0x60, 8E1): with FE and PE clear, overruns of a byte with FE, with PE, with both
    f_ctrl(1'b1, 1'b1, 1'b0, 1'b0, 1);
    apb(1'b1, A_EN, 32'h60);
    apb(1'b1, A_INT, 32'h60);
    for (int i = 0; i < int'(DEPTH); i++) f_frame(8'hA0 + 8'(i), 1'b0, 1'b0);
    f_frame(8'h01, 1'b0, 1'b1);
    apb(1'b0, A_INT, 32'h0);
    f_frame(8'h02, 1'b1, 1'b0);
    f_frame(8'h03, 1'b1, 1'b1);
    apb(1'b0, A_INT, 32'h0);
    f_reads(DEPTH);

    // REQ-ERR-013 (INT_EN 0x60, 8E1): a stored byte with FE alone, PE alone, both; FE again while set; FE set in the
    // cycle of its W1C clear; each read
    f_frame(8'hB1, 1'b0, 1'b1); apb(1'b0, A_INT, 32'h0); apb(1'b1, A_INT, 32'h60);
    f_frame(8'hB2, 1'b1, 1'b0); apb(1'b0, A_INT, 32'h0); apb(1'b1, A_INT, 32'h60);
    f_frame(8'hB3, 1'b1, 1'b1); apb(1'b0, A_INT, 32'h0);
    f_reads(3);                                                 // room for two more at DEPTH 4
    f_frame(8'hB4, 1'b0, 1'b1); apb(1'b0, A_INT, 32'h0);
    // FE uses the same counted event CDC as RX_OVR; aim W1C at its PCLK set.
    f_on_push(8'hB5, 1'b0, 1'b1, 3, 1'b1, A_INT, 32'h20);
    `B_CHECK(u_chk.meet_pend[5] == 1'b1, "run F: FE's W1C clear did not land in its push's cycle")
    apb(1'b0, A_INT, 32'h0);
    f_reads(2);
    apb(1'b1, A_INT, 32'h60);

    // REQ-TIM-001, -002 (INT_EN 0x04): at 8N1, 8E1 and 8E2 a stored byte's timeout reached and the read at it, then a
    // read one tick short; the format changed while counting (640 to 768); a dropped byte's timeout; a read's with a
    // byte left
    apb(1'b1, A_EN, 32'h04);
    for (int fm = 0; fm < 3; fm++) begin
      f_ctrl(1'b1, fm > 0, 1'b0, fm == 2, 1);
      f_frame(8'hE0 + 8'(fm), 1'b0, 1'b0);
      f_reach(642 + 64 * fm);
      apb(1'b0, A_RX, 32'h0);
      f_frame(8'hE4 + 8'(fm), 1'b0, 1'b0);
      k0 = u_chk.ct1s[fm];
      while (u_chk.m_tmo != 638 + 64 * fm) cycles(1);           // Setup now, Access with the count at the limit - 1
      apb(1'b0, A_RX, 32'h0);
      landed("REQ-TIM-001 read one tick short", k0, u_chk.ct1s[fm]);
    end
    f_ctrl(1'b1, 1'b0, 1'b0, 1'b0, 1);
    f_frame(8'hE8, 1'b0, 1'b0);
    cycles(300);
    f_ctrl(1'b1, 1'b1, 1'b0, 1'b1, 1);
    f_reach(770);
    apb(1'b0, A_RX, 32'h0);
    f_ctrl(1'b1, 1'b0, 1'b0, 1'b0, 1);
    for (int i = 0; i < int'(DEPTH); i++) f_frame(8'hF0 - 8'(i), 1'b0, 1'b0);
    f_frame(8'h3C, 1'b0, 1'b0);
    f_reach(642);
    apb(1'b0, A_RX, 32'h0);
    f_reach(642);
    f_reads(DEPTH - 1);
    apb(1'b1, A_EN, 32'h0);

    // REQ-TIM-003: intervals at BAUDDIV 1 (all of run F so far), 2 and 1000 (65535: run_f_tail); a load to 100 with the
    // count at about 500 (past it: a tick in the cycle the new divisor is first in use, D-074)
    e_div(2);
    cycles(10);
    e_div(1000);
    cycles(3500);
    do @(negedge pclk); while (u_dut.tick !== 1'b1);
    @(posedge pclk); #1;
    cycles(500);
    k0 = u_chk.ct3[4];
    e_div(100);
    landed("REQ-TIM-003 load to a divisor below the count", k0, u_chk.ct3[4]);
    e_div(1);
  endtask

  // REQ-TIM-003 at the field's largest divisor, 65535: three whole intervals after the one the load cuts (262 k cycles);
  // the bench's last step, so a make mutants row that stops at its first failure seldom pays for it
  task run_f_tail();
    e_div(65535);
    cycles(4 * 65535 + 100);
    e_div(1);
  endtask
