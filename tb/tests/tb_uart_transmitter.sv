// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_transmitter: directed test of uart_transmitter (D-088, D-082, D-065, D-050, D-020, D-093;
// REQ-FUNC-008, -009, -012, -013, -015).
// The testbench drives tick (one pulse every div cycles, div changed only between frames), the CTRL fields
// and a queue that stands for the TX FIFO (empty flag, head on rdata, 0 when empty as D-103; a pop takes the
// head at the rising edge, a push from the test lands at the same edge, after the flags of that cycle were
// read). Three checks, written from the rows and decisions, not from the RTL:
//   reference   per cycle, at the falling edge: pop must be high exactly in an IDLE tick cycle with tx_en 1
//               and the FIFO not empty (D-082, D-050); tx must be 1 outside a frame and, from the cycle after
//               the pop, the frame's bits: start 0, data LSB first, the parity bit when the format taken at the
//               pop has parity (even: XOR of the data; odd: its inverse), one or two stop bits, each 16 ticks
//               long (D-088, D-065); done must be high exactly in the last stop bit's 16th tick cycle when the
//               FIFO is empty in it (D-020); idle must be high exactly outside a frame (D-060);
//   monitor     from the tx pin and tick alone, told no format: a falling edge outside a frame starts one;
//               each bit is read at the middle tick of its 16 (the 8th): the start bit, the 8 data bits, then up
//               to 3 more (parity and stop bits, or idle); a falling edge after the data bits ends the frame and
//               starts the next, except at bit 9's start, where it is a parity bit 0 (every frame has a stop bit
//               before the next start). After decoding, each frame is compared with the byte and format popped
//               (the scoreboard): start 0, the data, the parity bit, and the line high through every stop bit.
//               An extra stop bit reads as idle time on the pin; the reference checks each bit's length;
//   reset       a reset asserted mid-frame sets tx to 1 and idle to 1 at once, with no clock edge (D-093).
// Scenarios (tb_cover): every frame format 8N1 to 8O2, each one-hot byte, div 1 and larger, a back-to-back burst
// (the next pop one tick after the frame's end, D-088), a push between ticks (the pop waits for a tick, D-082),
// TX_EN 0 with bytes waiting (no pop) and cleared mid-frame (the frame finishes, D-050), a format change
// mid-frame (the frame keeps the format taken at the pop, D-065), done with the FIFO empty and no done with bytes
// waiting, a push in the done cycle (done still set: the flag is read before the push), a reset mid-frame, then
// random frames. Must fail with each tx_* mutant of tb/mutants/mutants.txt.
`timescale 1ns / 1ps
`default_nettype none

module tb_uart_transmitter;
`define TB_TIMEOUT_NS 64'd200_000_000
`include "tb_check.svh"

  logic       clk = 1'b0;
  logic       rst_n = 1'b0;
  logic       tick;
  logic       tx_en = 1'b0, parity_en = 1'b0, parity_odd = 1'b0, stop2 = 1'b0;
  logic       fifo_empty;
  logic [7:0] fifo_rdata;
  logic       pop, tx, tx_internal, idle, done;

  uart_transmitter u_dut (
    .clk(clk), .rst_n(rst_n), .tick(tick), .tx_en(tx_en), .parity_en(parity_en), .parity_odd(parity_odd),
    .stop2(stop2), .loopback(1'b0), .fifo_empty(fifo_empty), .fifo_rdata(fifo_rdata),
    .pop(pop), .tx(tx), .tx_internal(tx_internal), .idle(idle), .done(done)
  );

  always #5 clk = ~clk;

  // ---- stimulus: tick every div cycles; the FIFO as a queue ----
  int unsigned n_push_done = 0;               // coverage: a push landing at the edge that closes a done cycle
  int unsigned div = 3, tcnt = 0;
  assign tick = (tcnt == div - 1);
  always @(posedge clk) tcnt <= (tcnt >= div - 1) ? 0 : tcnt + 1;

  logic [7:0] q[$];
  logic [7:0] push_q[$];                      // bytes the test pushes at the next rising edge
  logic       empty_r = 1'b1;
  logic [7:0] head_r = 8'h00;
  assign fifo_empty = empty_r;
  assign fifo_rdata = head_r;
  task automatic q_flags();                   // the queue's empty flag and head (0 when empty, D-103)
    empty_r = (q.size() == 0);
    if (q.size() == 0) head_r = 8'h00;
    else               head_r = q[0];
  endtask
  // The queue changes 1 ns after the rising edge, after the DUT has sampled it (no race at the edge, BUG-004);
  // pop and done are taken at the falling edge, where they are settled for the cycle.
  bit pop_seen = 1'b0, done_seen = 1'b0;
  always @(negedge clk) begin
    pop_seen  = (pop === 1'b1);
    done_seen = (done === 1'b1);
  end
  always @(posedge clk) begin
    #1;
    if (pop_seen && q.size() != 0) void'(q.pop_front());
    if (done_seen && push_q.size() != 0) n_push_done = n_push_done + 1;   // a push lands in the done cycle's edge
    while (push_q.size() != 0) q.push_back(push_q.pop_front());
    q_flags();
  end

  // ---- reference, from the rows ----
  bit          busy = 1'b0;                   // a frame is in flight (the state machine is not in IDLE)
  logic        bits[$];                       // the frame's bits, start bit first
  int unsigned idx = 0, cnt = 0;              // bit on tx, ticks of it counted
  // the scoreboard: each popped byte with its format, for the monitor
  logic [7:0]  sb_byte[$];
  logic [2:0]  sb_fmt[$];                     // {stop2, parity_odd, parity_en}
  logic [2:0]  cur_fmt = 3'b000;              // the format taken at the pop of the frame in flight

  // ---- coverage counters ----
  int unsigned n_fmt[8];                      // frames per format code {stop2, odd, en}
  int unsigned n_div1 = 0, n_divbig = 0, n_b2b = 0, n_wait_tick = 0, n_txen0_wait = 0, n_txen_mid = 0;
  int unsigned n_fmt_mid = 0, n_done = 0, n_nodone = 0, n_rst_mid = 0, n_frames = 0;
  int unsigned since_end = 0;                 // ticks since the last frame end, while idle
  bit          ended = 1'b0;

  always @(negedge clk) begin
    bit exp_pop, exp_done, last;
    if (rst_n) begin
      exp_pop  = !busy && tick && tx_en && !fifo_empty;
      last     = busy && (idx == bits.size() - 1);
      exp_done = last && tick && (cnt == 15) && fifo_empty;
      `TB_CHECK(pop === exp_pop, $sformatf("pop %b, expected %b (busy %0b tick %b tx_en %b empty %b)",
                                           pop, exp_pop, busy, tick, tx_en, fifo_empty))
      `TB_CHECK(tx === (busy ? bits[idx] : 1'b1), $sformatf("tx %b, expected %b (bit %0d of %0d, tick %0d)",
                                                           tx, busy ? bits[idx] : 1'b1, idx, bits.size(), cnt))
      `TB_CHECK(done === exp_done, $sformatf("done %b, expected %b", done, exp_done))
      `TB_CHECK(idle === !busy, $sformatf("idle %b while busy %0b", idle, busy))
      // coverage of the conditions this cycle
      if (!busy && !fifo_empty && tx_en && !tick) n_wait_tick = n_wait_tick + 1;
      if (!busy && !fifo_empty && !tx_en && tick) n_txen0_wait = n_txen0_wait + 1;
      if (busy && !tx_en) n_txen_mid = n_txen_mid + 1;
      if (busy && {stop2, parity_odd, parity_en} != cur_fmt) n_fmt_mid = n_fmt_mid + 1;
      if (last && tick && cnt == 15) begin
        if (fifo_empty) n_done = n_done + 1; else n_nodone = n_nodone + 1;
      end
      if (exp_pop && ended && since_end == 0) n_b2b = n_b2b + 1;      // the first tick after the frame end
      if (!busy && tick && ended) since_end = since_end + 1;
      // next state
      if (exp_pop) begin
        bits.delete();
        bits.push_back(1'b0);
        cur_fmt = {stop2, parity_odd, parity_en};
        for (int i = 0; i < 8; i++) bits.push_back(fifo_rdata[i]);
        if (parity_en) bits.push_back((^fifo_rdata) ^ parity_odd);
        bits.push_back(1'b1);
        if (stop2) bits.push_back(1'b1);
        sb_byte.push_back(fifo_rdata);
        sb_fmt.push_back({stop2, parity_odd, parity_en});
        n_fmt[{stop2, parity_odd, parity_en}] += 1;
        if (div == 1) n_div1 = n_div1 + 1; else if (div >= 5) n_divbig = n_divbig + 1;
        busy = 1'b1; idx = 0; cnt = 0; ended = 1'b0;
      end else if (busy && tick) begin
        cnt = cnt + 1;
        if (cnt == 16) begin
          cnt = 0;
          idx = idx + 1;
          if (idx == bits.size()) begin
            busy = 1'b0; ended = 1'b1; since_end = 0; n_frames = n_frames + 1;
          end
        end
      end
    end
  end

  // ---- monitor: tx pin and tick only; the frame decoded with no format, then compared (M134-05) ----
  localparam int unsigned M_DATA_END = 9 * 16;  // ticks from the start edge to the end of data bit 7
  localparam int unsigned M_TAIL_END = 11 * 16 + 8;  // the middle of the third bit after the data
  bit          m_busy = 1'b0;
  logic        m_prev = 1'b1;
  int unsigned m_cnt = 0;                     // ticks counted since the start edge
  logic        m_bits[$];                     // the bits read at their middles, start bit first
  int unsigned n_mon = 0, n_onehot = 0;
  // A static task: Icarus 13.0 aborts on a queue in an automatic task (probe p29).
  task m_close();                             // compare the decoded frame with the oldest pop; end it
    logic [7:0]  b;
    logic [2:0]  f;                           // {stop2, parity_odd, parity_en}
    int unsigned p, ns;
    bit          ok;
    if (sb_byte.size() == 0) begin
      `TB_CHECK(1'b0, "monitor: a frame on tx with no pop")
    end else begin
      f  = sb_fmt.pop_front();
      b  = sb_byte.pop_front();
      p  = 32'(f[0]);
      ns = 1 + 32'(f[2]);
      `TB_CHECK(m_bits[0] === 1'b0, "monitor: start bit read 1 at its middle")
      ok = 1'b1;
      for (int i = 0; i < 8; i++) begin
        `TB_CHECK(m_bits[1 + i] === b[i], $sformatf("monitor: data bit %0d of %h read %b", i, b, m_bits[1 + i]))
        if (m_bits[1 + i] !== b[i]) ok = 1'b0;
      end
      if (ok && b != 8'h00 && (b & (b - 8'h01)) == 8'h00) n_onehot = n_onehot + 1;   // a one-hot byte decoded
      `TB_CHECK(m_bits.size() >= 9 + p + ns,
                $sformatf("monitor: the line fell %0d bits after the start of %h, before its %0d stop bits ended",
                          m_bits.size(), b, ns))
      if (f[0] && m_bits.size() > 9)
        `TB_CHECK(m_bits[9] === ((^b) ^ f[1]), $sformatf("monitor: parity of %h read %b", b, m_bits[9]))
      for (int i = 9 + p; i < 9 + p + ns && i < m_bits.size(); i++)
        `TB_CHECK(m_bits[i] === 1'b1, $sformatf("monitor: stop bit %0d of %h read 0", i - 9 - p, b))
      n_mon = n_mon + 1;
    end
    m_busy = 1'b0;
  endtask
  always @(negedge clk) begin
    if (!rst_n) begin
      m_busy = 1'b0; m_prev = 1'b1;
    end else begin
      if (m_prev === 1'b1 && tx === 1'b0) begin                  // a falling edge in this cycle
        if (m_busy && m_cnt > M_DATA_END) m_close();             // after the data, not at bit 9's start: a new start
        if (!m_busy) begin
          m_busy = 1'b1; m_cnt = 0; m_bits.delete();
        end
      end
      if (m_busy && tick) begin
        m_cnt = m_cnt + 1;
        if (m_cnt % 16 == 8) m_bits.push_back(tx);                // the middle tick of each bit
        if (m_cnt == M_TAIL_END) m_close();
      end
      m_prev = tx;
    end
  end

  // ---- helpers ----
  task automatic push(input logic [7:0] b);
    @(negedge clk);
    push_q.push_back(b);
  endtask
  task automatic set_fmt(input logic [2:0] f);   // {stop2, parity_odd, parity_en}, changed at a rising edge
    @(posedge clk);
    {stop2, parity_odd, parity_en} <= f;
  endtask
  task automatic wait_idle_empty();
    int unsigned n = 0;
    @(negedge clk);
    while ((busy || q.size() != 0 || push_q.size() != 0) && n < 2_000_000) begin
      @(negedge clk);
      n = n + 1;
    end
    `TB_CHECK(n < 2_000_000, "the transmitter did not drain the FIFO")
  endtask
  task automatic wait_busy_ticks(input int unsigned t);  // wait until a frame has run t ticks
    while (!(busy && idx * 16 + cnt >= t)) @(negedge clk);
  endtask

  initial begin
    /* verilator lint_off UNUSEDSIGNAL */
    int unsigned r;                    // a random word, used in parts
    /* verilator lint_on UNUSEDSIGNAL */
    tb_seed_init();
    repeat (3) @(posedge clk);
    // In reset: tx 1, idle 1, no pop.
    @(negedge clk);
    `TB_CHECK(tx === 1'b1 && idle === 1'b1 && done === 1'b0, "outputs in reset")
    @(posedge clk); rst_n <= 1'b1;
    // Bytes but TX_EN 0: no pop for many ticks.
    push(8'hA5); push(8'h3C);
    repeat (200) @(negedge clk);
    `TB_CHECK(q.size() == 2, "a pop with TX_EN 0")
    // Each format, one frame each, with div 3.
    @(posedge clk); tx_en <= 1'b1;
    wait_idle_empty();
    for (int f = 0; f < 8; f++) begin
      if (f == 2 || f == 6) continue;                 // odd without parity enable: same frames as 8N1/8N2
      set_fmt(3'(f));
      push(8'h5A ^ 8'(f));
      wait_idle_empty();
    end
    // Each one-hot byte (REQ-FUNC-015's coverage), 8N1.
    set_fmt(3'b000);
    for (int i = 0; i < 8; i++) push(8'(1 << i));
    wait_idle_empty();
    // A push between ticks waits for a tick (div 5).
    @(posedge clk); div <= 5;
    repeat (2) @(negedge clk);
    push(8'h81);
    wait_idle_empty();
    // Back-to-back burst, 8E2, then done only after the last.
    set_fmt(3'b101);
    push(8'h00); push(8'hFF); push(8'h55); push(8'hAA);
    wait_idle_empty();
    // A format change mid-frame: the frame keeps the format taken at the pop.
    set_fmt(3'b000);
    push(8'h96);
    wait_busy_ticks(40);
    set_fmt(3'b111);
    wait_idle_empty();
    // TX_EN cleared mid-frame with a byte waiting: the frame finishes, the next does not start.
    push(8'h11); push(8'h22);
    wait_busy_ticks(20);
    @(posedge clk); tx_en <= 1'b0;
    while (busy) @(negedge clk);
    repeat (300) @(negedge clk);
    `TB_CHECK(q.size() == 1 && !busy, "a frame started with TX_EN 0")
    @(posedge clk); tx_en <= 1'b1;
    wait_idle_empty();
    // A push in the cycle of done (the last stop bit's 16th tick with the FIFO empty): done is still set.
    push(8'h3E);
    while (!(busy && idx == bits.size() - 1 && cnt == 15 && tick === 1'b0)) @(negedge clk);
    while (tick !== 1'b1) @(negedge clk);            // the done cycle
    #1 push_q.push_back(8'h7E);                      // lands at the edge that closes it
    wait_idle_empty();
    // div 1: a tick every cycle.
    @(posedge clk); div <= 1;
    push(8'hC3); push(8'h3C);
    wait_idle_empty();
    // Reset mid-frame: tx and idle return to 1 at once.
    @(posedge clk); div <= 3;
    push(8'h00);
    wait_busy_ticks(30);
    tb_async(2.5);
    rst_n = 1'b0;
    #0.1;
    `TB_CHECK(tx === 1'b1 && idle === 1'b1, "tx or idle not 1 at once after a reset mid-frame")
    if (tx === 1'b1 && idle === 1'b1) n_rst_mid = n_rst_mid + 1;
    busy = 1'b0; sb_byte.delete(); sb_fmt.delete(); q.delete(); push_q.delete(); q_flags();
    repeat (2) @(posedge clk);
    rst_n <= 1'b1;
    // Random frames: byte, format, div 1 to 6 between frames, sometimes a burst, sometimes TX_EN toggled.
    repeat (400) begin
      r = tb_rand();
      if (r[3:0] == 0) begin
        wait_idle_empty();
        @(posedge clk); div <= 1 + 32'(r[10:8]) % 6;
      end
      if (r[5:4] == 0) set_fmt(r[14:12]);
      push(r[23:16]);
      if (r[7:6] == 0) push(r[31:24]);
      if (r[27:26] == 0) begin
        @(posedge clk); tx_en <= 1'b0;
        repeat (1 + r[20:18] * 7) @(negedge clk);
        @(posedge clk); tx_en <= 1'b1;
      end
      if (r[29:28] == 0) wait_idle_empty();
    end
    wait_idle_empty();
    while (m_busy) @(negedge clk);                    // the monitor closes the last frame at its tail's end

    `TB_CHECK(n_mon == n_frames && sb_byte.size() == 0, $sformatf("monitor decoded %0d frames of %0d", n_mon, n_frames))
    tb_cover("frame 8N1", n_fmt[3'b000]);
    tb_cover("frame 8E1", n_fmt[3'b001]);
    tb_cover("frame 8O1", n_fmt[3'b011]);
    tb_cover("frame 8N2", n_fmt[3'b100]);
    tb_cover("frame 8E2", n_fmt[3'b101]);
    tb_cover("frame 8O2", n_fmt[3'b111]);
    tb_cover("div 1: a tick every cycle", n_div1);
    tb_cover("div 5 or more", n_divbig);
    tb_cover("back-to-back: the pop on the first tick after a frame end", n_b2b);
    tb_cover("a byte waiting in a non-tick cycle (the pop waits for a tick)", n_wait_tick);
    tb_cover("a byte waiting on a tick with TX_EN 0 (no pop)", n_txen0_wait);
    tb_cover("TX_EN 0 during a frame (the frame finishes)", n_txen_mid);
    tb_cover("a format change during a frame", n_fmt_mid);
    tb_cover("done: frame end with the FIFO empty", n_done);
    tb_cover("no done: frame end with bytes waiting", n_nodone);
    tb_cover("a push in the done cycle (done still set)", n_push_done);
    tb_cover("reset mid-frame: tx and idle 1 at once", n_rst_mid);
    tb_cover("one-hot bytes decoded by the monitor", n_onehot);
    tb_finish();
  end

endmodule

`default_nettype wire
