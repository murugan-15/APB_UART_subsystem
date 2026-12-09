// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_run_c: run C of tb_apb_uart_bench (included inside that module), the stimulus of the row checkers'
// covers that runs A and B do not reach. Line mode: every input is a pin; the bench's line driver sends frames on
// uart_rx and the checker's line monitors decode uart_tx and uart_rx (tb_row_chk.svh). The bit time and the frame
// format are set once, before lc_on, and never change while a frame is in flight. Every APB transfer goes through
// apb(): Setup, then Access until PREADY, inputs 1 ns after a rising edge; a following call starts its Setup in the
// next cycle (back to back). Same-cycle corners are steered, not left to chance: a write is timed to the shifter's
// next pop (period measured from two pops) and a read to the receiver's push of a frame the driver starts (delay
// measured from one frame); the strobes only time the stimulus here, the checks stay in tb_row_chk.
// Bytes written and sent each differ from the two before them and are nonzero (REQ-IF-006, -007; REQ-IF-003's read
// after a nonzero pop). Randomness: a xorshift32 stream from +seed (rule 7).

  int unsigned cyc = 0;                 // rising edges since time 0, to time steered transfers
  always @(posedge pclk) cyc <= cyc + 1;
  int unsigned rs = 1;                  // xorshift32 state
  logic [31:0] rd_q;                    // the last apb() read data

  logic [7:0]  h_tx[2], h_rx[2];        // the last two bytes written and sent

  localparam logic [11:0] A_TX = 12'(uart_regs_pkg::TXDATA_OFF), A_RX = 12'(uart_regs_pkg::RXDATA_OFF),
                          A_ST = 12'(uart_regs_pkg::STATUS_OFF), A_CTRL = 12'(uart_regs_pkg::CTRL_OFF),
                          A_BAUD = 12'(uart_regs_pkg::BAUDDIV_OFF), A_EN = 12'(uart_regs_pkg::INT_EN_OFF),
                          A_INT = 12'(uart_regs_pkg::INT_STATUS_OFF), A_VER = 12'(uart_regs_pkg::VERSION_OFF);

  function automatic int unsigned rnd();
    rs = rs ^ (rs << 13);
    rs = rs ^ (rs >> 17);
    rs = rs ^ (rs << 5);
    return rs;
  endfunction

  task cycles(input int unsigned n);    // n rising edges, then 1 ns
    repeat (n) @(posedge pclk);
    #1;
  endtask

  task apb(input logic w, input logic [11:0] a, input logic [31:0] d);
    psel = 1'b1; penable = 1'b0; pwrite = w; paddr = a; pwdata = d;
    @(posedge pclk); #1 penable = 1'b1;
    @(negedge pclk);
    while (pready !== 1'b1) begin @(posedge pclk); @(negedge pclk); end
    rd_q = prdata;
    @(posedge pclk); #1 psel = 1'b0; penable = 1'b0;
  endtask

  task next_tx(output logic [7:0] b);
    do b = 8'(rnd()); while (b == 8'h0 || b == h_tx[0] || b == h_tx[1]);
    h_tx[1] = h_tx[0]; h_tx[0] = b;
  endtask

  task write_tx();
    logic [7:0] b;
    next_tx(b);
    apb(1'b1, A_TX, {8'(rnd()), 8'(rnd()), 8'(rnd()), b});   // random upper bits: TXDATA[31:8] (REQ-IF-013)
  endtask

  // one frame on uart_rx in the bench's format; bad_par, bad_stop plant a parity or framing error
  task send(input logic bad_par, input logic bad_stop);
    logic [7:0] b;
    do b = 8'(rnd()); while (b == 8'h0 || b == h_rx[0] || b == h_rx[1]);
    send_b(b, bad_par, bad_stop);
  endtask

  task send_b(input logic [7:0] b, input logic bad_par, input logic bad_stop);
    h_rx[1] = h_rx[0]; h_rx[0] = b;
    uart_rx = 1'b0; cycles(lc_bit);
    for (int i = 0; i < 8; i++) begin uart_rx = b[i]; cycles(lc_bit); end
    if (lc_par_en) begin uart_rx = (^b) ^ lc_par_odd ^ bad_par; cycles(lc_bit); end
    uart_rx = !bad_stop; cycles(lc_bit);
    if (lc_stop2) begin uart_rx = 1'b1; cycles(lc_bit); end
    uart_rx = 1'b1; cycles(lc_bit);                         // one idle bit between frames
  endtask

  task ctrl_val(input int unsigned thr, input logic junk, output logic [31:0] v);
    v = 32'(thr) << uart_regs_pkg::CTRL_RX_THR_LSB | 32'(lc_stop2) << uart_regs_pkg::CTRL_STOP2_LSB
      | 32'(lc_par_odd) << uart_regs_pkg::CTRL_PARITY_ODD_LSB | 32'(lc_par_en) << uart_regs_pkg::CTRL_PARITY_EN_LSB
      | uart_regs_pkg::CTRL_RX_EN_MSK | uart_regs_pkg::CTRL_TX_EN_MSK;
    if (junk) v = v | (rnd() & ~uart_regs_pkg::CTRL_MASK);   // bits no field names (REQ-IF-013)
  endtask

  // the transfer of one legal pair k (as tb_row_chk numbers them), with random bits no field names in the writes
  task pair(input int k);
    logic [31:0] v;
    case (k)
      0: apb(1'b0, A_RX, 32'h0);           1: apb(1'b0, A_ST, 32'h0);    2: apb(1'b0, A_CTRL, 32'h0);
      3: apb(1'b0, A_BAUD, 32'h0);         4: apb(1'b0, A_EN, 32'h0);    5: apb(1'b0, A_INT, 32'h0);
      6: apb(1'b0, A_VER, 32'h0);          7: write_tx();
      8: begin ctrl_val((u_chk.c9_thr1 == 0) ? 1 : DEPTH, 1'b1, v); apb(1'b1, A_CTRL, v); end
      9: apb(1'b1, A_BAUD, (rnd() & 32'hFFFF_0000) | 32'd1);              // the divisor in use stays 1
      10: apb(1'b1, A_EN, rnd() | 32'hFF);
      default: apb(1'b1, A_INT, (rnd() & ~32'h8) | 32'h100);             // leaves TX_OVF as it is
    endcase
  endtask

  // the read-back after a pair (REQ-IF-011): every readable register but RXDATA, so a stray change to any is seen at once
  // (RB_SKIP_VER, a testbench twin: VERSION left out, so the checker must not count the pair)
  task readback();
    apb(1'b0, A_ST, 32'h0);  apb(1'b0, A_CTRL, 32'h0);  apb(1'b0, A_BAUD, 32'h0);
    apb(1'b0, A_EN, 32'h0);  apb(1'b0, A_INT, 32'h0);
`ifndef RB_SKIP_VER
    apb(1'b0, A_VER, 32'h0);
`endif
  endtask

  task wait_tx_below(input int unsigned n);              // the model TX level below n (the shifter drains)
    while (u_chk.tx_m >= n) cycles(1);
  endtask

  // a TXDATA write whose Access cycle is the shifter's next pop, with the model TX level at lvl as that cycle starts
  task write_on_pop(input int unsigned lvl, input int unsigned per);
    int unsigned c0;
    do @(negedge pclk); while (u_dut.tx_pop !== 1'b1);
    c0 = cyc;                                             // the pop cycle: its rising edge is number c0
    @(posedge pclk); #1;
    while (u_chk.tx_m < lvl) write_tx();
    while (cyc < c0 + per - 1) cycles(1);                 // Setup in the cycle before the next pop
    write_tx();
  endtask

  // a RXDATA read whose Access cycle is the receiver's push of a frame started now (delay q from the frame start)
  task read_on_push(input int unsigned q);
    int unsigned c0;
    c0 = cyc;
    fork
      send(1'b0, 1'b0);
      begin
        while (cyc < c0 + q - 1) cycles(1);
        apb(1'b0, A_RX, 32'h0);
      end
    join
  endtask

`ifdef RC_STEER_MISS
  localparam bit RC_MISS = 1'b1;
`else
  localparam bit RC_MISS = 1'b0;
`endif
`ifdef RC_NO_STEER
  localparam bit RC_OFF = 1'b1;
`else
  localparam bit RC_OFF = 1'b0;
`endif

  task run_c();
    int unsigned s, per, q, c0, k7, k2;
    logic [31:0] v;
    if (!$value$plusargs("seed=%d", s)) s = 1;
    rs = (s == 0) ? 32'h9E37 + DEPTH : s * 32'h9E3779B1 + DEPTH;
    h_tx[0] = 8'h0; h_tx[1] = 8'h0; h_rx[0] = 8'h0; h_rx[1] = 8'h0;
    reset_block();
    lc_bit = 16; lc_par_en = 1'b1; lc_par_odd = (DEPTH > 4); lc_stop2 = (DEPTH > 4);
    apb(1'b1, A_BAUD, 32'd1);                             // bit time 16 cycles; loads at once (both engines idle)
    do apb(1'b0, A_ST, 32'h0); while (rd_q[uart_regs_pkg::STATUS_BAUD_PEND_LSB]);
    ctrl_val(1, 1'b0, v);
    apb(1'b1, A_CTRL, v);
    apb(1'b1, A_EN, 32'hFF);
    lc_on = 1'b1;

    // TX: fill to full, idle there with TX_OVF clear, the shifter's period, writes timed to a pop at D-1 and at D
    while (u_chk.tx_m < DEPTH) write_tx();
    cycles(3);
    do @(negedge pclk); while (u_dut.tx_pop !== 1'b1);
    c0 = cyc;
    @(posedge pclk); #1;
    while (u_chk.tx_m < DEPTH) write_tx();
    do @(negedge pclk); while (u_dut.tx_pop !== 1'b1);
    per = cyc - c0;
    @(posedge pclk); #1;
    // each steered write must land: its cover moved in this step (the covers count only here and off run A, I1-501);
    // RC_STEER_MISS (a twin) aims the first write at the wrong level, which the landed check must refuse; RC_NO_STEER
    // (a twin) does not steer, so the pop corners stay unreached (covers 0)
    k7 = u_chk.c7_pop; k2 = u_chk.c2_fullpop;
    for (int i = 0; i < 3 && !RC_OFF && u_chk.c7_pop == k7; i++) write_on_pop(RC_MISS ? 1 : DEPTH - 1, per);
    if (!RC_OFF) landed("TXDATA write at D-1 in a shifter pop cycle", k7, u_chk.c7_pop);
    for (int i = 0; i < 3 && !RC_OFF && u_chk.c2_fullpop == k2; i++) write_on_pop(DEPTH, per);
    if (!RC_OFF) landed("TXDATA write at full in a shifter pop cycle", k2, u_chk.c2_fullpop);
    write_tx();                                           // a write at full: TX_OVF

    // RX: a frame with both errors first, then fill past full (overrun), then drain one read per level
    send(1'b1, 1'b1);
    for (int i = 0; i < DEPTH + 1; i++) send(1'b0, 1'b0);
    for (int i = 0; i < DEPTH + 1; i++) begin apb(1'b0, A_RX, 32'h0); cycles(2); end

    // RX coincidences: the push delay of one frame, then reads timed to pushes at empty, at full, and level 2
    c0 = cyc;
    fork
      send(1'b0, 1'b0);
      begin do @(negedge pclk); while (u_dut.rx_push !== 1'b1); q = cyc - c0; end
    join
    apb(1'b0, A_RX, 32'h0);                               // empty again
    read_on_push(q);                                      // an empty read beside a push
    apb(1'b0, A_RX, 32'h0);                               // returns that byte
    for (int i = 0; i < DEPTH; i++) send(1'b0, 1'b0);
    read_on_push(q);                                      // a full read beside a push
    while (u_chk.rxq.size() > 2) apb(1'b0, A_RX, 32'h0);
    apb(1'b0, A_RX, 32'h0);                               // a read at level 2
    send(1'b0, 1'b0);                                     // a push
    apb(1'b0, A_RX, 32'h0);                               // the next read: a double pop would show here

    // the legal pairs with their read-back, TX FIFO neither empty nor full, RX FIFO not empty, TX_OVF clear, then set
    apb(1'b1, A_INT, 32'hF8);                             // clear every sticky bit
    for (int o = 0; o < 2; o++) begin
      if (o == 1) begin                                   // TX_OVF set, then back below full
        while (u_chk.tx_m < DEPTH) write_tx();
        write_tx();
        wait_tx_below(DEPTH);
        while (u_chk.rxq.size() < 2) send(1'b0, 1'b0);
        apb(1'b0, 12'h020, 32'h0);                        // errored reads (REQ-IF-008): an offset with no register,
        apb(1'b0, A_ST | 12'h1, 32'h0);                   // PADDR[1:0] not 0,
        apb(1'b0, A_TX, 32'h0);                           // and TXDATA
      end
      for (int k = 0; k < 12; k++) begin
        while (u_chk.rxq.size() < 2) send(1'b0, 1'b0);
        while (u_chk.tx_m < 2) write_tx();
        wait_tx_below(DEPTH - 1);
        apb(1'b0, 12'h020, 32'h0);                        // an errored read: no legal pair, so it ends the read-back window of the
        pair(k);                                          // transfer before and pair(k), a read of one of the six too, starts its own
        readback();
      end
    end
    apb(1'b1, A_INT, 32'hF8);
    while (u_chk.rxq.size() > 0) apb(1'b0, A_RX, 32'h0);
    u_chk.drain_check();
    lc_on = 1'b0;
    n_cyc[2] = cyc;
  endtask
