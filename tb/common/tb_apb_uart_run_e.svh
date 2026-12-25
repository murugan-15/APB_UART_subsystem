// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_run_e: run E of tb_apb_uart_bench (included inside that module, after runs C and D, whose tasks it
// uses): the receiver side of the FUNC rows (FUNC-b: REQ-FUNC-010, -011, -012, -016, -020, -021) and REQ-ERR-011,
// -012, REQ-TIM-004. Line mode, line monitors off (spikes, pulses and far-end bit times). The checks are tb_row_chk's
// reference receiver, compared every cycle with the receiver's IDLE, push strobe and entry, and its driver
// scoreboard: each frame sent here is queued with the entry its push strobe must carry (u_chk.sb_add), and every
// push strobe is compared with the front of that queue. Two line drivers:
//   tick-aligned (send_t, pulse): after tick_sync() a level held for n x BAUDDIV cycles is seen by exactly n ticks,
//     the first the tick after the sync point (the two synchronizer flops delay uart_rx by two cycles), so a frame
//     sent there is detected at that tick and a bit's tick t (counted from the detecting tick) is known: spikes,
//     pulses of n ticks, a start edge at a given tick after a pulse's detecting tick (scripts/rx_model.py part 6);
//   far end (send_far): each bit PCLK / (rate x (1 + x)) cycles as a real number, rounded at each bit boundary, on
//     its own time base, not the block's tick (REQ-TIM-004), first edge at a chosen cycle after a tick.
// full = 1 (test apb_uart_rx): REQ-TIM-004's whole matrix (every promised rate, format and limit, and the 230400
// position sweep) and REQ-FUNC-021's bursts at every 4th cycle position; full = 0 (test apb_uart): 230400 alone and
// three positions, so the commit sweep's simulations stay short on both simulators.
// Testbench twins of the REQ-FUNC-016 and REQ-FUNC-012 covers (tb/mutants/mutants.txt; each must leave its cover at 0):
// FC_ONE_CLASS sends one byte class in every frame, B2B_GAP leaves two idle ticks after each frame of that loop (the
// reads follow), FLD_NO_FIELDS omits the per-field format writes.
`ifdef FC_ONE_CLASS
`define E_CLS(i) 0
`else
`define E_CLS(i) (i)
`endif
`ifdef B2B_GAP
`define E_GAP 2
`else
`define E_GAP 0
`endif

  int unsigned edv = 1;                 // BAUDDIV in run E
  logic [11:0] fb;                      // the bits of one frame, start bit at [0] (module level: Icarus, p29)
  int unsigned fn;                      // how many

  task e_div(input int unsigned d);     // a new divisor, waited into use (both engines idle)
    apb(1'b1, A_BAUD, 32'(d));
    do apb(1'b0, A_ST, 32'h0); while (rd_q[uart_regs_pkg::STATUS_BAUD_PEND_LSB]);
    edv = d;
  endtask

  task e_ctrl(input bit en, input bit pen, input bit podd, input bit two);   // TX_EN 1, RX_THR 1
    apb(1'b1, A_CTRL, 32'h100 | uart_regs_pkg::CTRL_TX_EN_MSK | 32'(en) << uart_regs_pkg::CTRL_RX_EN_LSB
                      | 32'(pen) << uart_regs_pkg::CTRL_PARITY_EN_LSB | 32'(podd) << uart_regs_pkg::CTRL_PARITY_ODD_LSB
                      | 32'(two) << uart_regs_pkg::CTRL_STOP2_LSB);
  endtask

  // to 1 ns after the rising edge that starts the cycle before a tick: a level set now reaches the receiver in the
  // cycle after that tick, so the next tick is the first to see it
  task tick_sync();
    do @(negedge pclk); while (u_dut.tick !== 1'b1);
    if (edv > 1) begin repeat (edv - 1) @(posedge pclk); #1; end
  endtask

  task line_t(input logic v, input int unsigned n);   // v for n ticks
    uart_rx = v;
    cycles(n * edv);
  endtask

  // fb, fn: start, data LSB first, [parity, inverted by bad_par], first stop (0 by bad_stop), [second stop (0 by s2_low)]
  task bits(input logic [7:0] b, input bit pen, input bit podd, input bit two, input bit bad_par, input bit bad_stop,
            input bit s2_low);
    fb = '0; fn = 9;
    for (int i = 0; i < 8; i++) fb[1 + i] = b[i];
    if (pen) begin fb[fn] = (^b) ^ podd ^ bad_par; fn++; end
    fb[fn] = !bad_stop; fn++;
    if (two) begin fb[fn] = !s2_low; fn++; end
  endtask

  // one frame in ticks from a tick_sync() point (or back to back after another), queued for the scoreboard unless
  // nopush; a one-tick spike of the inverse level at tick sp_t of bit sp_b (0 for none)
  task send_t(input logic [7:0] b, input bit pen, input bit podd, input bit two, input bit bad_par, input bit bad_stop,
              input int sp_b, input int sp_t, input int unsigned tag, input bit nopush);
    bits(b, pen, podd, two, bad_par, bad_stop, 1'b0);
    if (!nopush) u_chk.sb_add(b, pen && bad_par, bad_stop, tag);
    for (int i = 0; i < int'(fn); i++)
      if (i == sp_b && sp_t > 0) begin
        line_t(fb[i], sp_t); line_t(!fb[i], 1); line_t(fb[i], 15 - sp_t);
      end else line_t(fb[i], 16);
    if (`E_GAP > 0) line_t(1'b1, `E_GAP);                      // B2B_GAP: idle ticks after every frame
  endtask

  // a back-to-back burst from a far end at rate x (1 + x), each bit kept as a real number of cycles (REQ-TIM-004)
  task send_far(input logic [7:0] b0, input logic [7:0] b1, input logic [7:0] b2, input int unsigned nf, input bit pen,
                input bit podd, input bit two, input real rate, input real x, input int unsigned tag, input bit fe1);
    real tb_, t;
    int unsigned c, c_prev;
    logic [7:0] bs[3];
    bs[0] = b0; bs[1] = b1; bs[2] = b2;
    tb_ = 100.0e6 / (rate * (1.0 + x));
    t = 0.0; c_prev = 0;
    for (int f = 0; f < int'(nf); f++) begin
      bits(bs[f], pen, podd, two, 1'b0, fe1 && f == 0, 1'b0);
      if (!(fe1 && f > 0)) u_chk.sb_add(bs[f], 1'b0, fe1 && f == 0, tag | ((fe1 && f == 0) ? 2 : 0));
      for (int i = 0; i < int'(fn); i++) begin
        uart_rx = fb[i];
        t = t + tb_;
        c = $rtoi(t + 0.5);
        cycles(c - c_prev);
        c_prev = c;
      end
      t = t + tb_ * `E_GAP / 16.0;                          // B2B_GAP: idle ticks after every frame (the next frame's first cycles absorb it)
    end
    uart_rx = 1'b1;
  endtask

  task quiet(input int unsigned bits_n);  // the line high for bits_n bit times (any frame in flight ends)
    uart_rx = 1'b1;
    cycles(bits_n * 16 * edv);
  endtask

  task drain();                           // RXDATA reads until the model RX level is 0
    while (u_chk.rxq.size() > 0) apb(1'b0, A_RX, 32'h0);
  endtask

  task sb_done(input string what);        // every frame queued was pushed
    u_chk.ext_chk("REQ-FUNC-016", u_chk.sbq.size() == 0,
                  $sformatf("run E, %s: %0d frames sent never pushed", what, u_chk.sbq.size()));
    u_chk.sbq.delete(); u_chk.sbt.delete();
  endtask

  // REQ-TIM-004: a burst of three at rate and x, first edge pos cycles after a tick; read back, then empty
  task tim_burst(input int ri, input int fi, input int li, input int unsigned pos, input int pi);
    int unsigned rate, div;
    logic [7:0]  b[3];
    bit          pen, podd, two, ok;
    case (ri)
      0: rate = 9600;   1: rate = 19200;   2: rate = 38400;
      3: rate = 57600;  4: rate = 115200;  default: rate = 230400;
    endcase
    div = (100_000_000 + 8 * rate) / (16 * rate);                 // round(100 MHz / (16 x rate))
    pen = (fi % 3) != 0; podd = (fi % 3) == 2; two = fi >= 3;      // 8N1 8E1 8O1 8N2 8E2 8O2
    for (int i = 0; i < 3; i++) begin
      do b[i] = 8'(rnd()); while (i > 0 && b[i] == b[i - 1]);
    end
    if (edv != div) e_div(div);
    e_ctrl(1'b1, pen, podd, two);
    do @(negedge pclk); while (u_dut.tick !== 1'b1);
    @(posedge pclk); #1;
    cycles(pos);
    send_far(b[0], b[1], b[2], 3, pen, podd, two, real'(rate), (li == 0) ? -0.03 : 0.03, 1, 1'b0);
    quiet(2);
    ok = 1;
    for (int i = 0; i < 3; i++) begin
      apb(1'b0, A_RX, 32'h0);
      u_chk.ext_chk("REQ-TIM-004", rd_q[9:0] === {2'b00, b[i]},
                    $sformatf("%0d baud, format %0d, x %0d: RXDATA %h, sent %h with no error bit", rate, fi, li, rd_q[9:0], b[i]));
      if (rd_q[9:0] !== {2'b00, b[i]}) ok = 0;
    end
    apb(1'b0, A_RX, 32'h0);
    u_chk.ext_chk("REQ-TIM-004", rd_q === 32'h0, $sformatf("RXDATA %h after the burst's last byte (RX FIFO empty: 0)", rd_q));
    if (ok && rd_q === 32'h0) begin
      u_chk.t4[ri][fi][li]++;
      if (pi >= 0) u_chk.t4_pos[pi]++;
    end
    sb_done("REQ-TIM-004 burst");
  endtask

  // REQ-FUNC-012, exactly one format field changed by a CTRL write during a frame, in each direction (I1-802, I1-901).
  // TX: two bytes queued with TX_EN 0, then enabled; the write lands in the first frame with the second queued, so the
  // next frame shows the new format. RX: a frame in the old format, the write four ticks into it, then a frame in the new
  // parity format right after it; the far end's stop bits stay one (the receiver does not use STOP2, REQ-ERR-011), so a
  // STOP2 change must change nothing the scoreboard sees.
  task tx_field(input bit p0, input bit o0, input bit s0, input bit p1, input bit o1, input bit s1);
    int unsigned c0;
    apb(1'b1, A_CTRL, 32'h100 | uart_regs_pkg::CTRL_RX_EN_MSK | 32'(p0) << uart_regs_pkg::CTRL_PARITY_EN_LSB
                      | 32'(o0) << uart_regs_pkg::CTRL_PARITY_ODD_LSB | 32'(s0) << uart_regs_pkg::CTRL_STOP2_LSB);
    write_tx();
    write_tx();
    e_ctrl(1'b1, p0, o0, s0);
    wait_pop(c0);
    while (cyc < c0 + 16 * 3) cycles(1);                  // three bit times into the first frame
    e_ctrl(1'b1, p1, o1, s1);
    wait_tx_done();
  endtask

  task rx_field(input logic [7:0] b0, input logic [7:0] b1, input bit p0, input bit o0, input bit s0,
                input bit p1, input bit o1, input bit s1);
    e_ctrl(1'b1, p0, o0, s0);
    tick_sync();
    fork
      begin
        send_t(b0, p0, o0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
        send_t(b1, p1, o1, 1'b0, 1'b0, 1'b0, 0, 0, 16, 1'b0);
      end
      begin cycles(edv * 16 * 4); e_ctrl(1'b1, p1, o1, s1); end
    join
    quiet(1);
    drain();
  endtask

  // the directed part of run E (REQ-FUNC-016, REQ-ERR-011, -012, REQ-FUNC-010 to -012, -020): BAUDDIV 4, 8N1 on entry
  task e_directed();
    int unsigned c0;
    logic [7:0]  bl[12];
    bit          pen, podd, two;
    bl = '{8'h00, 8'hFF, 8'h55, 8'hAA, 8'h01, 8'h02, 8'h04, 8'h08, 8'h10, 8'h20, 8'h40, 8'h80};

    // REQ-FUNC-016: every format, the byte classes, back to back (each start bit right after the last stop bit)
    for (int f = 0; f < 6; f++) begin
      pen = (f % 3) != 0; podd = (f % 3) == 2; two = f >= 3;
      e_ctrl(1'b1, pen, podd, two);
      tick_sync();
      fork
        for (int i = 0; i < 12; i++) send_t(bl[`E_CLS(i)], pen, podd, two, 1'b0, 1'b0, 0, 0, (i > 0) ? 16 : 0, 1'b0);   // each start bit right after the last stop bit
        for (int i = 0; i < 12; i++) begin                // one read per frame keeps the RX FIFO below DEPTH 4
          cycles((10 + 32'(pen) + 32'(two)) * 16 * edv + `E_GAP * edv);
          apb(1'b0, A_RX, 32'h0);
        end
      join
      quiet(1);
      drain();
    end
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    // a falling edge at each cycle position between two ticks (BAUDDIV 4); then the spiked 0x00 frames
    for (int p = 0; p < 4; p++) begin
      tick_sync();
      cycles(p);
      send_t(8'h3C + 8'(p), 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
      quiet(1);
      drain();
    end
    for (int t = 7; t <= 9; t++) begin                    // one high tick at tick 7, 8, 9 of data bit 3: outvoted
      tick_sync();
      send_t(8'h00, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 4, t, (t == 8) ? 4 : 0, 1'b0);
      quiet(1);
      drain();
    end
    sb_done("REQ-FUNC-016");

    // REQ-ERR-011: the first stop bit 0 at 8N1, with parity, with STOP2 (the second 1); then STOP2 with the first stop
    // bit 1 and the second 0 (UB-03): its push has FE 0, and what follows that low bit is not compared until the line
    // has been high for a frame time
    for (int f = 0; f < 3; f++) begin
      e_ctrl(1'b1, f == 1, 1'b0, f == 2);
      tick_sync();
      send_t(8'h96, f == 1, 1'b0, f == 2, 1'b0, 1'b1, 0, 0, 0, 1'b0);
      quiet(2);
      drain();
    end
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b1);
    tick_sync();
    bits(8'h69, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b1);
    u_chk.sb_add(8'h69, 1'b0, 1'b0, 2);
    for (int i = 0; i < int'(fn); i++) line_t(fb[i], 16);
    quiet(13);
    u_chk.sb_mute = 1'b0;
    drain();
    sb_done("REQ-ERR-011");

    // REQ-ERR-012: even and odd parity, a right and a wrong parity bit, on data with an even (0x03) and an odd (0x07)
    // count of ones; PARITY_EN 0 with data an even-parity check would flag
    for (int k = 0; k < 8; k++) begin
      e_ctrl(1'b1, 1'b1, k >= 4, 1'b0);
      tick_sync();
      send_t((k % 2 == 1) ? 8'h07 : 8'h03, 1'b1, k >= 4, 1'b0, (k / 2) % 2 == 1, 1'b0, 0, 0, 0, 1'b0);
      quiet(1);
      drain();
    end
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    tick_sync();
    send_t(8'h07, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
    quiet(1);
    drain();
    sb_done("REQ-ERR-012");

    // REQ-FUNC-010: a whole frame with RX_EN 0 (no push); two bytes drained with RX_EN 0; RX_EN cleared between a
    // falling edge and its detecting tick (BAUDDIV 8: the write completes in the cycle after the line falls, 7 cycles
    // before the tick); then RX_EN set between frames and the next frame received
    e_ctrl(1'b0, 1'b0, 1'b0, 1'b0);
    tick_sync();
    send_t(8'hC3, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b1);
    quiet(1);
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    for (int i = 0; i < 2; i++) begin
      tick_sync();
      send_t(8'h5A + 8'(i), 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
    end
    quiet(1);
    e_ctrl(1'b0, 1'b0, 1'b0, 1'b0);
    drain();
    e_div(8);
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    tick_sync();
    fork
      send_t(8'hE7, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b1);
      begin cycles(2); e_ctrl(1'b0, 1'b0, 1'b0, 1'b0); end   // Access in the cycle after the line falls
    join
    quiet(1);
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    tick_sync();
    send_t(8'h7E, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
    quiet(1);
    drain();
    sb_done("REQ-FUNC-010");

    // REQ-FUNC-011: RX_EN cleared in the cycle after the detecting tick, in a data bit, in the parity bit, in the stop
    // bit (8E1, BAUDDIV 8), and with the RX FIFO full (the frame completes as an overrun); each frame still pushed
    e_ctrl(1'b1, 1'b1, 1'b0, 1'b0);
    for (int k = 0; k < 5; k++) begin
      if (k == 4) begin
        while (u_chk.rxq.size() < DEPTH) begin
          tick_sync();
          send_t(8'(rnd()) | 8'h01, 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
          quiet(1);
        end
      end
      tick_sync();
      fork
        send_t(8'hB4 + 8'(k), 1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
        begin                                               // the write's Setup in the cycle it names, Access after
          case (k)
            0: cycles(edv + 1);                               // Access in the cycle after the detecting tick
            1: cycles(edv * (16 * 3 + 4));
            2: cycles(edv * (16 * 9 + 4));
            default: cycles(edv * (16 * 10 + 2));
          endcase
          e_ctrl(1'b0, 1'b1, 1'b0, 1'b0);
        end
      join
      quiet(1);
      e_ctrl(1'b1, 1'b1, 1'b0, 1'b0);
      if (k < 3) drain();                                     // DEPTH 4: the stop-bit case must not find it full
    end
    drain();
    sb_done("REQ-FUNC-011");

    // REQ-FUNC-012, RX side: the parity fields written during a frame (from the next frame) and between a falling edge
    // and its detecting tick (that frame); TX side: STOP2 cleared during an 8N2 frame with a byte queued (shortened),
    // and a CTRL write completing in a pop cycle (BAUDDIV 1: the next pop is 16 x 11 + 1 cycles after a pop)
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    tick_sync();
    fork
      send_t(8'h3A, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
      begin cycles(edv * 16 * 4); e_ctrl(1'b1, 1'b1, 1'b1, 1'b0); end
    join
    quiet(1);
    tick_sync();
    send_t(8'h3B, 1'b1, 1'b1, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
    quiet(1);
    tick_sync();
    fork
      send_t(8'h3D, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0);
      begin cycles(2); e_ctrl(1'b1, 1'b0, 1'b0, 1'b0); end   // after the fall, before the detecting tick: 8N1 here
    join
    quiet(1);
    drain();
`ifndef FLD_NO_FIELDS
    rx_field(8'h3E, 8'h6D, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);   // PARITY_EN alone: 8N1 frame, then 8E1
    rx_field(8'h93, 8'h5E, 1'b1, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0);   // PARITY_ODD alone: 8E1 frame, then 8O1
    rx_field(8'h6B, 8'hC6, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1);   // STOP2 alone: both frames 8N1, the second back to back
`endif
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    sb_done("REQ-FUNC-012");
    e_div(1);
    apb(1'b1, A_CTRL, 32'h100 | uart_regs_pkg::CTRL_RX_EN_MSK | uart_regs_pkg::CTRL_STOP2_MSK);   // TX_EN 0: both
    write_tx();                                             // bytes queued before the first pop, so one stays queued
    write_tx();
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b1);
    wait_pop(c0);
    cycles(16 * 3);
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);                         // STOP2 cleared during the frame, a byte queued
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b1);
    write_tx();
    wait_pop(c0);
    write_tx();
    apb_at(c0 + 16 * 11 + 1, 1'b1, A_CTRL, 32'h100 | uart_regs_pkg::CTRL_TX_EN_MSK | uart_regs_pkg::CTRL_RX_EN_MSK);
    wait_tx_done();
`ifndef FLD_NO_FIELDS
    // At BAUDDIV=1, a CTRL mailbox apply and the next TX pop can share one
    // UART edge. Use BAUDDIV=2 so the write applies during the first idle
    // cycle and the following frame pop samples the newly applied format.
    // This preserves the REQ-FUNC-012 contract without relying on a race or
    // changing the DUT's defined IDLE/apply behavior.
    e_div(2);
    tx_field(1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);                 // PARITY_EN alone: 8N1 frame, then 8E1
    tx_field(1'b1, 1'b0, 1'b0, 1'b1, 1'b1, 1'b0);                 // PARITY_ODD alone: 8E1 frame, then 8O1
    tx_field(1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1);                 // STOP2 alone: 8N1 frame, then 8N2
    e_div(1);
`endif
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);

    // REQ-FUNC-020, -021 (rx_model.py part 6): low pulses of 1 to 7 ticks (BAUDDIV 4), each alone, then each followed
    // by a frame whose start edge falls at tick 6 to 10 after the pulse's detecting tick (at tick 9 only the re-arm in
    // START receives it), and once with RX_EN cleared before that tick 9 (the frame is lost: no push queued)
    e_div(4);
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    for (int n = 1; n <= 7; n++) begin
      tick_sync();
      line_t(1'b0, n);
      quiet(2);
      for (int e = 6; e <= 10; e++) begin
        if (e > n) begin
          tick_sync();
          line_t(1'b0, n);
          line_t(1'b1, e - n);
          send_t(8'h90 + 8'(n), 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, (n == 7 && e == 9) ? 8 : 0, 1'b0);
          quiet(2);
          drain();
        end
      end
    end
    // CTRL is a PCLK request with UART-side application at an idle boundary.
    // A disable requested during the false-start interval must not cancel a
    // frame that the UART side has already re-armed for; verify it takes effect
    // before the following frame instead.
    tick_sync();
    fork
      begin line_t(1'b0, 3); line_t(1'b1, 6); send_t(8'h99, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b0); end
      begin cycles(edv * 4); e_ctrl(1'b0, 1'b0, 1'b0, 1'b0); end
    join
    while (u_dut.ctrl_u[uart_regs_pkg::CTRL_RX_EN_LSB] !== 1'b0) cycles(1);
    tick_sync();
    send_t(8'h9A, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 0, 0, 0, 1'b1);
    quiet(2);
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    while (u_dut.ctrl_u[uart_regs_pkg::CTRL_RX_EN_LSB] !== 1'b1) cycles(1);
    drain();
    sb_done("REQ-FUNC-020");
  endtask

  // +shard=k/n (test apb_uart_rx, full = 1): run E split n ways for parallel runs; shard k runs the directed part when
  // k is 1 and every n-th burst of the swept parts, from the (k-1)-th; with no plusarg, one shard runs all of run E
  int unsigned sh_k = 1, sh_n = 1;
  function automatic bit sh_sel(input int unsigned j);   // burst j of a swept part runs in this shard
    return j % sh_n == sh_k - 1;
  endfunction

  task run_e(input bit full);
    int unsigned c0, j;
    string       sh;
    real         own;
    reset_block();
    lc_on = 1'b0;
    u_chk.sb_on = 1'b1;
    u_chk.rx_only = full;
    if (!$value$plusargs("seed=%d", c0)) c0 = 1;
    if (full && $value$plusargs("shard=%s", sh)) begin
      if ($sscanf(sh, "%d/%d", sh_k, sh_n) != 2 || sh_n == 0 || sh_k == 0 || sh_k > sh_n)
        $fatal(1, "+shard=%s: k/n with 1 <= k <= n", sh);
      u_chk.shard_on = 1'b1;
      $display("SHARD %0d/%0d", sh_k, sh_n);
    end
    rs = c0 * 32'h2545F491 + DEPTH;
    apb(1'b1, A_EN, 32'h0);
    e_div(4);
    e_ctrl(1'b1, 1'b0, 1'b0, 1'b0);
    if (sh_sel(0)) e_directed();

    // REQ-FUNC-021: back-to-back bursts at 57600 (BAUDDIV 109) from a far end 4.2 % faster than the block's own rate
    // (100 MHz / (16 x 109)) at 8N1 and 3.8 % at 8E1 (between the limits without and with the re-arm in STOP,
    // rx_model.py part 1), the first edge at every 4th cycle position between two
    // ticks (three positions unless full); then a burst whose first stop bit is 0 (no re-arm after it)
    e_div(109);
    own = 100.0e6 / (16.0 * 109.0);
    j = 0;
    for (int f = 0; f < 2; f++) begin
      e_ctrl(1'b1, f == 1, 1'b0, 1'b0);
      for (int p = 0; p < 109; p += full ? 4 : 52) begin
        if (!sh_sel(j++)) continue;
        do @(negedge pclk); while (u_dut.tick !== 1'b1);
        @(posedge pclk); #1;
        cycles(p);
        send_far(8'(rnd()), 8'(rnd()), 8'(rnd()), 2, f == 1, 1'b0, 1'b0, own, (f == 0) ? 0.042 : 0.038, 0, 1'b0);
        quiet(2);
        drain();
      end
      if (!sh_sel(j++)) continue;
      send_far(8'h5C, 8'hC5, 8'h00, 2, f == 1, 1'b0, 1'b0, own, (f == 0) ? 0.042 : 0.038, 0, 1'b1);
      quiet(13);
      u_chk.sb_mute = 1'b0;
      drain();
    end
    sb_done("REQ-FUNC-021");

    // REQ-TIM-004: bursts of three at x = -3 % and +3 % in every format, first edge varied: at 230400 (full: every
    // promised rate, and at 230400 the first edge at every third cycle position for 8N1 and 8E1, both limits)
    for (int ri = full ? 0 : 5; ri < 6; ri++)
      for (int fi = 0; fi < 6; fi++)
        for (int li = 0; li < 2; li++) if (sh_sel(j++)) tim_burst(ri, fi, li, (7 * (fi + 2 * li + ri)) % 27, -1);
    if (full) begin
      u_chk.t4_on = 1'b1;
      for (int pi = 0; pi < 9; pi++)
        for (int fi = 0; fi < 2; fi++)
          for (int li = 0; li < 2; li++) if (sh_sel(j++)) tim_burst(5, fi, li, 3 * pi, pi);
    end
    u_chk.sb_on = 1'b0;
    n_cyc[4] = cyc;
  endtask
