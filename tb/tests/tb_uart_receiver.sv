// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_receiver: directed test of uart_receiver (D-017, D-062, D-065, D-073, D-078, D-089, D-093, D-106;
// REQ-FUNC-016, -020, -021, REQ-ERR-011, -012, REQ-TIM-004 at block level; the RX timeout count of D-107: REQ-TIM-001,
// -002 at block level).
// The testbench drives tick (one pulse every div cycles, div changed only while the line is idle), the CTRL fields
// (rx_en, parity_en, parity_odd, changed at a rising edge) and rx_s, the synchronized line, which changes 1 ns after
// a rising edge (no race at the edge, BUG-004). Two line drivers: one in ticks (a level held for n tick cycles,
// for the sample-point cases: spikes, false starts, the re-arm) and one in cycles with a real-number bit time (the
// far end's own time base, REQ-TIM-004). Three checks, written from the rows and decisions, not from the RTL:
//   reference   per cycle, at the falling edge: a frame starts on a tick with the previous tick's sample 1, rx_s 0
//               and rx_en 1 (D-017); each bit is the majority of rx_s at ticks 7, 8, 9 counted from that tick,
//               decided at tick 9 (D-078); a start majority of 1 ends the frame with no push (D-073); the push is
//               at the first stop bit's tick 9 with {parity error, framing error, byte} (D-062, REQ-ERR-011, -012);
//               in that tick a stop majority 1 with rx_s 0 and rx_en 1 starts the next frame (D-078), and so does
//               a start majority 1 with rx_s 0 and rx_en 1 (D-106); push,
//               push_data (when push) and idle are compared every cycle;
//   scoreboard  the driver queues what each frame it sends must give (byte and error bits, or nothing for a false
//               start or a frame sent with rx_en 0); every push is compared with the head (REQ-FUNC-016);
//   timeout     per cycle: a count of ticks, saturating at 1023, cleared by an expected push or by rx_read, and
//               tmo_hit = count >= 640, 704 (parity or two stop bits) or 768 (both), from CTRL now (D-047, D-061,
//               D-063); rx_read is driven by its own LFSR, stop2 changes with the format;
//   reset       a reset asserted mid-frame sets idle to 1 and push to 0 at once, with no clock edge (D-093).
// Scenarios (tb_cover): each parity format, two stop bits, every byte class of REQ-FUNC-016, div 1 and larger, a
// one-tick spike at ticks 7, 8, 9 of a data bit, the start bit, the parity bit and the first stop bit (outvoted),
// false starts of 1 to 7 ticks, a low pulse between two ticks (not seen, D-017), framing and parity errors, a break
// (one byte, then nothing until the line is high), the re-arm and its two refusals (framing error; rx_en 0), the
// re-arm at a false start (a low pulse of 1 to 7 ticks, then a frame whose start edge falls in ticks 6 to 10 after
// the pulse's detecting tick: rx_model.py part 6) and its refusal with rx_en 0, rx_en 0
// at an edge and during a frame (the frame finishes), a format change during a frame, a start edge at each cycle
// position between two ticks, far-end bursts at +-3 % (first edge 0, 1, 3, 4, 5 or 7 cycles after a tick cycle) at
// BAUDDIV 27 and 54 in each format, a reset mid-frame, the RX timeout at each of its three limits, cleared by a read and
// by a push, saturated, then random noise on the line (reference only). Must fail
// with each rx_* mutant of tb/mutants/mutants.txt.
`timescale 1ns / 1ps
`default_nettype none

module tb_uart_receiver;
`define TB_TIMEOUT_NS 64'd400_000_000
`include "tb_check.svh"

  logic       clk = 1'b0;
  logic       rst_n = 1'b0;
  logic       tick;
  logic       rx_en = 1'b0, parity_en = 1'b0, parity_odd = 1'b0;
  logic       rx_s = 1'b1;
  logic       stop2 = 1'b0, rx_read = 1'b0;
  logic       push, idle, tmo_hit;
  logic [9:0] push_data;

  uart_receiver u_dut (
    .clk(clk), .rst_n(rst_n), .tick(tick), .rx_en(rx_en), .parity_en(parity_en), .parity_odd(parity_odd),
    .stop2(stop2), .rx_s(rx_s), .rx_read(rx_read), .push(push), .push_data(push_data), .idle(idle), .tmo_hit(tmo_hit)
  );

  always #5 clk = ~clk;

  // ---- tick every div cycles ----
  int unsigned div = 3, tcnt = 0;
  assign tick = (tcnt == div - 1);
  always @(posedge clk) tcnt <= (tcnt >= div - 1) ? 0 : tcnt + 1;

  // ---- reference, from the rows ----
  bit          busy = 1'b0;                   // a frame is in flight (the state machine is not in IDLE)
  logic        r_prev = 1'b1;                 // rx_s at the previous tick
  int unsigned k = 0;                         // ticks since the detecting tick
  logic        vt[$];                         // the samples of the bit being voted
  logic        dec[$];                        // the bits decided: start, 8 data, [parity], first stop
  logic        r_pen = 1'b0, r_podd = 1'b0;   // the format taken at the detecting tick

  // ---- scoreboard ----
  logic [9:0]  sb[$];                         // expected push_data, oldest first
  int unsigned sb_tag[$];                     // per frame, for the covers: [3:0] spike code (0 none, 1 + 3 * kind +
                                              // tick - 7; kind 0 data, 1 start, 2 parity, 3 first stop), [4] two
                                              // stop bits, [5] far end; counted when its push equals the frame sent
  bit          sb_on = 1'b1;                  // off while random noise is on the line
  int unsigned n_push = 0, n_sb = 0;

  // ---- coverage counters ----
  int unsigned n_fmt[4];                      // frames pushed per {parity_odd, parity_en} taken
  int unsigned n_div1 = 0, n_divbig = 0, n_false = 0, n_rearm = 0, n_rearm_fe = 0, n_rearm_off = 0;
  int unsigned n_fe = 0, n_pe_even = 0, n_pe_odd = 0, n_en0_edge = 0, n_en0_mid = 0, n_fmt_mid = 0;
  int unsigned n_rst_mid = 0, n_phase[5], n_far = 0, n_spike[12], n_stop2 = 0, n_brk_quiet = 0;
  int unsigned n_between = 0, n_rearm_fs = 0, n_rearm_fs_off = 0;
  bit          idle_dropped = 1'b0;           // the DUT left IDLE since the flag was cleared
  bit          en0_seen = 1'b0, fmt_seen = 1'b0;   // this frame saw rx_en 0 / a format change
  int unsigned since_fall = 0;                // cycles since rx_s last fell (for the edge's cycle position)

  // ---- RX timeout (D-107): reference count and its covers ----
  int unsigned r_tmo = 0;                     // ticks since the last push or rx_read, saturating at 1023
  bit          hit_was = 1'b0;                // the expected tmo_hit of the previous cycle
  bit          rd_was = 1'b0, push_was = 1'b0; // the previous cycle restarted a count at its limit (read, push)
  int unsigned n_tmo_lim[3], n_tmo_read = 0, n_tmo_push = 0, n_tmo_sat = 0;
  bit          rd_on = 1'b0;                  // rx_read pulses from the LFSR
  bit          rd_force = 1'b0;               // one rx_read pulse on demand
  logic [15:0] rd_lfsr = 16'hACE1;
  always @(posedge clk) begin
    rd_lfsr <= {rd_lfsr[14:0], rd_lfsr[15] ^ rd_lfsr[13] ^ rd_lfsr[12] ^ rd_lfsr[10]};
    rx_read <= rd_force || (rd_on && (rd_lfsr[5:0] == 6'd0));
  end

  always @(negedge clk) begin
    bit         exp_push, start, b, fe, pe, busy_now;
    logic [7:0] byt;
    logic [9:0] exp_data;
    logic [5:0] tag;
    if (idle === 1'b0) idle_dropped = 1'b1;
    exp_push = 1'b0; start = 1'b0; exp_data = 10'h0;
    busy_now = busy;                                                    // the state as the cycle starts
    if (rst_n) begin
      if (tick) begin
        if (!busy) begin
          if (r_prev && !rx_s) begin
            if (rx_en) start = 1'b1;
            else       n_en0_edge = n_en0_edge + 1;
          end
        end else begin
          if (!rx_en) en0_seen = 1'b1;
          if ({parity_odd, parity_en} != {r_podd, r_pen}) fmt_seen = 1'b1;
          k = k + 1;
          if (k % 16 >= 7 && k % 16 <= 9) vt.push_back(rx_s);
          if (k % 16 == 9) begin
            b = (vt[0] & vt[1]) | (vt[0] & vt[2]) | (vt[1] & vt[2]);   // the majority of the three samples
            vt.delete();
            dec.push_back(b);
            if (dec.size() == 1 && b) begin
              busy = 1'b0;                                              // a false start (D-073)
              n_false = n_false + 1;
              if (!rx_s) begin                                          // the line already low at tick 9
                if (rx_en) begin start = 1'b1; n_rearm_fs = n_rearm_fs + 1; end   // the re-arm (D-106)
                else       n_rearm_fs_off = n_rearm_fs_off + 1;
              end
            end else if (dec.size() == 10 + 32'(r_pen)) begin
              byt = 8'h00;
              for (int i = 0; i < 8; i++) byt[i] = dec[1 + i];
              fe = !b;
              pe = r_pen && ((^byt) ^ dec[9] ^ r_podd);
              exp_push = 1'b1;
              exp_data = {pe, fe, byt};
              n_fmt[{r_podd, r_pen}] += 1;
              if (en0_seen) n_en0_mid = n_en0_mid + 1;
              if (fmt_seen) n_fmt_mid = n_fmt_mid + 1;
              if (fe) n_fe = n_fe + 1;
              if (pe && !r_podd) n_pe_even = n_pe_even + 1;
              if (pe && r_podd)  n_pe_odd = n_pe_odd + 1;
              if (div == 1) n_div1 = n_div1 + 1; else if (div >= 5) n_divbig = n_divbig + 1;
              busy = 1'b0;
              if (!rx_s) begin                                          // the line already low at tick 9
                if (b && rx_en) begin start = 1'b1; n_rearm = n_rearm + 1; end   // the re-arm (D-078)
                else if (!b)    n_rearm_fe = n_rearm_fe + 1;
                else            n_rearm_off = n_rearm_off + 1;
              end
            end
          end
        end
        if (start) begin
          busy = 1'b1; k = 0; vt.delete(); dec.delete(); en0_seen = 1'b0; fmt_seen = 1'b0;
          r_pen = parity_en; r_podd = parity_odd;
          if (div == 5 && !exp_push) n_phase[since_fall % 5] += 1;      // the edge's cycle position before the tick
        end
        r_prev = rx_s;
      end
      begin : timeout_ref                                               // D-047, D-061, D-063
        int unsigned lim;
        bit          exp_hit;
        lim = (parity_en && stop2) ? 768 : (parity_en || stop2) ? 704 : 640;
        exp_hit = (r_tmo >= lim);
        `TB_CHECK(tmo_hit === exp_hit, $sformatf("tmo_hit %b, expected %b (count %0d, limit %0d)", tmo_hit, exp_hit, r_tmo, lim))
        // covers on what the DUT showed (M156-08): tmo_hit rising at the limit, falling after a read or a push,
        // and high while saturated
        if (exp_hit && !hit_was && tmo_hit === 1'b1) n_tmo_lim[(lim - 640) / 64] += 1;
        if (rd_was && tmo_hit === 1'b0) n_tmo_read = n_tmo_read + 1;
        if (push_was && tmo_hit === 1'b0) n_tmo_push = n_tmo_push + 1;
        if (r_tmo == 1023 && tick && tmo_hit === 1'b1) n_tmo_sat = n_tmo_sat + 1;
        rd_was = exp_hit && rx_read;
        push_was = exp_hit && exp_push;
        hit_was = exp_hit;
        if (exp_push || rx_read)    r_tmo = 0;
        else if (tick && r_tmo < 1023) r_tmo = r_tmo + 1;
      end
      `TB_CHECK(push === exp_push, $sformatf("push %b, expected %b (busy %0b k %0d)", push, exp_push, busy, k))
      if (exp_push)
        `TB_CHECK(push_data === exp_data, $sformatf("push_data %h, expected %h", push_data, exp_data))
      `TB_CHECK(idle === !busy_now, $sformatf("idle %b while busy %0b", idle, busy_now))
      if (exp_push) begin
        n_push = n_push + 1;
        if (sb_on) begin
          `TB_CHECK(sb.size() != 0, $sformatf("scoreboard: push of %h with nothing sent", push_data))
          if (sb.size() != 0) begin
            exp_data = sb.pop_front();
            tag = 6'(sb_tag.pop_front());
            `TB_CHECK(push_data === exp_data, $sformatf("scoreboard: push_data %h, the frame sent %h", push_data, exp_data))
            n_sb = n_sb + 1;
            if (push_data === exp_data) begin                         // covers of what the DUT received
              if (tag[3:0] != 0) n_spike[tag[3:0] - 1] += 1;
              if (tag[4]) n_stop2 = n_stop2 + 1;
              if (tag[5]) n_far = n_far + 1;
            end
          end
        end
      end
    end else begin
      r_tmo = 0; hit_was = 1'b0;
    end
  end
  always @(posedge clk) since_fall <= since_fall + 1;

  // ---- line drivers: called 1 ns after a rising edge, return 1 ns after a rising edge ----
  task automatic line(input logic v);
    if (rx_s === 1'b1 && v === 1'b0) since_fall = 0;
    rx_s = v;
  endtask
  task automatic hold_ticks(input logic v, input int unsigned n);   // v seen by the next n ticks
    line(v);
    for (int unsigned i = 0; i < n; i++) begin
      @(negedge clk);
      while (tick !== 1'b1) @(negedge clk);
    end
    @(posedge clk); #1;
  endtask
  task automatic hold_cyc(input logic v, input int unsigned n);     // v for n cycles
    line(v);
    repeat (n) @(posedge clk);
    #1;
  endtask
  task automatic sync1();                                            // to 1 ns after a rising edge
    @(posedge clk); #1;
  endtask

  // The frame's bits into fb: start, data LSB first, [parity (inverted when bad_par)], stop bits (the first 0 when
  // bad_stop). A module-level queue, not a ref argument: Icarus takes no ref port on a function.
  // The drivers' working storage, at module level: Icarus 13.0 aborts at time 0 (vvp assertion in
  // vthread_get_rd_context_item) on a queue declared in an automatic task. One frame is sent at a time, so sharing
  // them is safe.
  logic fb[$], bits[$], all[$];
  logic [7:0] bs[3];
  function automatic void frame_bits(input logic [7:0] b, input bit pen, input bit podd, input bit two,
                                     input bit bad_par, input bit bad_stop);
    fb.delete();
    fb.push_back(1'b0);
    for (int i = 0; i < 8; i++) fb.push_back(b[i]);
    if (pen) fb.push_back((^b) ^ podd ^ bad_par);
    fb.push_back(!bad_stop);
    if (two) fb.push_back(1'b1);
  endfunction
  function automatic void expect_frame(input logic [7:0] b, input bit pen, input bit bad_par, input bit bad_stop,
                                       input logic [5:0] tag);
    sb.push_back({pen && bad_par, bad_stop, b});
    sb_tag.push_back(32'(tag));
  endfunction

  // A frame in ticks: each bit 16 ticks; the last stop bit last_ticks long (16 normally; 9 makes the next start
  // fall on its tick 9, the re-arm case); spike_bit/spike_at: one tick of the inverse level at tick spike_at
  // (7, 8 or 9, counted from the detecting tick) of that bit, 0 for none; spike_bit is the bit's index in the frame
  // (0 the start bit, 1 to 8 the data, then the parity bit when PARITY_EN is 1, then the stop bits).
  task automatic send_ticks(input logic [7:0] b, input bit two, input bit bad_par, input bit bad_stop,
                            input int unsigned last_ticks, input int unsigned spike_bit, input int unsigned spike_at,
                            input bit expect_it);
    logic [5:0] tag;
    int unsigned kind;
    frame_bits(b, parity_en, parity_odd, two, bad_par, bad_stop);
    bits = fb;
    kind = (spike_bit == 0) ? 1 : (spike_bit <= 8) ? 0 : (parity_en && spike_bit == 9) ? 2
         : (spike_bit == 9 + 32'(parity_en)) ? 3 : 4;                         // 4: the second stop bit, no cover
    tag = {1'b0, two, (spike_at != 0 && kind != 4) ? 4'(1 + 3 * kind + spike_at - 7) : 4'd0};
    if (expect_it) expect_frame(b, parity_en, bad_par, bad_stop, tag);
    for (int unsigned i = 0; i < bits.size(); i++) begin
      int unsigned len;
      len = (i == bits.size() - 1) ? last_ticks : 16;
      if (spike_at != 0 && i == spike_bit) begin
        hold_ticks(bits[i], spike_at);           // ticks 0 .. spike_at - 1 of the bit
        hold_ticks(!bits[i], 1);                 // tick spike_at
        hold_ticks(bits[i], len - spike_at - 1);
      end else begin
        hold_ticks(bits[i], len);
      end
    end
  endtask

  // A back-to-back burst in cycles at the far end's rate: each bit 100 MHz / (rate * (1 + x)) cycles (the clock
  // period is 10 ns) as a real number, rounded at each bit boundary (REQ-TIM-004's driver on its own time base).
  task automatic send_far(input logic [7:0] b0, input logic [7:0] b1, input logic [7:0] b2, input bit two,
                          input real rate, input real x);
    real t, tb_;
    int unsigned c, c_prev;
    bs[0] = b0; bs[1] = b1; bs[2] = b2;
    all.delete();
    for (int f = 0; f < 3; f++) begin
      frame_bits(bs[f], parity_en, parity_odd, two, 1'b0, 1'b0);
      foreach (fb[i]) all.push_back(fb[i]);
      expect_frame(bs[f], parity_en, 1'b0, 1'b0, {1'b1, two, 4'd0});
    end
    tb_ = 100.0e6 / (rate * (1.0 + x));
    t = 0.0; c_prev = 0;
    foreach (all[i]) begin
      t = t + tb_;
      c = $rtoi(t + 0.5);
      hold_cyc(all[i], c - c_prev);
      c_prev = c;
    end
  endtask

  function automatic string kind_name(input int kd);   // a string, not a ?: of literals (padded to the longest)
    case (kd)
      0:       kind_name = "a data";
      1:       kind_name = "the start";
      2:       kind_name = "the parity";
      default: kind_name = "the first stop";
    endcase
  endfunction

  task automatic set_fmt(input bit pen, input bit podd);
    @(posedge clk);
    parity_en <= pen; parity_odd <= podd;
    #1;
  endtask
  task automatic set_en(input bit en);
    @(posedge clk);
    rx_en <= en;
    #1;
  endtask
  task automatic set_div(input int unsigned d);
    @(posedge clk);
    div <= d;
    #1;
  endtask
  task automatic quiet(input int unsigned ticks);   // line high long enough for any frame in flight to end
    hold_ticks(1'b1, ticks);
  endtask

  initial begin
    int unsigned r;
    tb_seed_init();
    repeat (3) @(posedge clk);
    @(negedge clk);
    `TB_CHECK(idle === 1'b1 && push === 1'b0, "outputs in reset")
    @(posedge clk); rst_n <= 1'b1;
    rd_on = 1'b1;
    sync1();
    quiet(4);
    // rx_en 0: an edge and a whole frame give nothing.
    send_ticks(8'hA5, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b0);
    quiet(20);
    set_en(1'b1);
    // Each parity format, the byte classes of REQ-FUNC-016, div 3.
    for (int f = 0; f < 4; f++) begin
      if (f == 2) continue;                                  // odd without parity enable: as 8N1
      set_fmt(f[0], f[1]);
      send_ticks(8'h00, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
      send_ticks(8'hFF, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
      send_ticks(8'h55, 1'b1, 1'b0, 1'b0, 16, 0, 0, 1'b1);   // two stop bits: the second is not looked at
      send_ticks(8'hAA, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
      for (int i = 0; i < 8; i++) send_ticks(8'(1 << i), 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
      quiet(5);
    end
    // Parity errors, even and odd, and framing errors (the stop bit sent 0, then the line high).
    set_fmt(1'b1, 1'b0);
    send_ticks(8'h96, 1'b0, 1'b1, 1'b0, 16, 0, 0, 1'b1);
    set_fmt(1'b1, 1'b1);
    send_ticks(8'h69, 1'b0, 1'b1, 1'b0, 16, 0, 0, 1'b1);
    send_ticks(8'h3C, 1'b0, 1'b0, 1'b1, 16, 0, 0, 1'b1);
    quiet(20);
    set_fmt(1'b0, 1'b0);
    send_ticks(8'hC3, 1'b0, 1'b0, 1'b1, 16, 0, 0, 1'b1);
    quiet(20);
    // A one-tick spike at ticks 7, 8 and 9 of a data bit: outvoted (D-078; REQ-FUNC-016's 0x00 case).
    for (int unsigned s = 7; s <= 9; s++) begin
      send_ticks(8'h00, 1'b0, 1'b0, 1'b0, 16, 3, s, 1'b1);
      send_ticks(8'hFF, 1'b0, 1'b0, 1'b0, 16, 6, s, 1'b1);
    end
    quiet(5);
    // A one-tick spike at ticks 7, 8 and 9 of the start bit, the parity bit and the first stop bit: outvoted
    // (D-078 votes every bit; M134-10).
    set_fmt(1'b1, 1'b0);
    for (int unsigned s = 7; s <= 9; s++) begin
      send_ticks(8'hA5, 1'b0, 1'b0, 1'b0, 16, 0, s, 1'b1);       // start bit
      send_ticks(8'h5A, 1'b0, 1'b0, 1'b0, 16, 9, s, 1'b1);       // parity bit
      send_ticks(8'h3C, 1'b0, 1'b0, 1'b0, 16, 10, s, 1'b1);      // first stop bit
      quiet(12);   // a 0 at the stop bit's tick 9 re-arms (D-078) into a false start, over 9 ticks later
    end
    set_fmt(1'b0, 1'b0);
    // False starts: low pulses of 1 to 7 ticks (REQ-FUNC-020), each followed by a good frame.
    for (int unsigned w = 1; w <= 7; w++) begin
      hold_ticks(1'b0, w);
      quiet(12);
      send_ticks(8'h5A ^ 8'(w), 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
    end
    // The re-arm: the last stop bit 9 ticks long, the next start falls on its tick 9 (REQ-FUNC-021).
    send_ticks(8'h11, 1'b0, 1'b0, 1'b0, 9, 0, 0, 1'b1);
    send_ticks(8'h22, 1'b0, 1'b0, 1'b0, 9, 0, 0, 1'b1);
    send_ticks(8'h33, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
    set_fmt(1'b1, 1'b0);
    send_ticks(8'h44, 1'b0, 1'b0, 1'b0, 9, 0, 0, 1'b1);
    send_ticks(8'h55, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
    set_fmt(1'b0, 1'b0);
    // The re-arm at a false start (D-106, rx_model.py part 6): a low pulse of w ticks, the line high, then a frame
    // whose start edge is seen at tick e after the pulse's detecting tick (e = 9: only the re-arm receives it).
    for (int unsigned w = 1; w <= 7; w++)
      for (int unsigned e = (w < 6 ? 6 : w + 1); e <= 10; e++) begin
        hold_ticks(1'b0, w);
        hold_ticks(1'b1, e - w);
        send_ticks(8'hA3 ^ 8'(16 * w + e), 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
        quiet(3);
      end
    // ... and its refusal: rx_en cleared after the pulse's detecting tick, so the false start goes to IDLE and the
    // frame, whose edge falls on that tick 9, is not received (its start edge is never seen).
    fork
      begin
        hold_ticks(1'b0, 3);
        hold_ticks(1'b1, 6);
        send_ticks(8'h5C, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b0);
      end
      begin repeat (5 * div) @(negedge clk); set_en(1'b0); end   // after the detecting tick, before tick 9
    join
    quiet(20);
    set_en(1'b1);
    // A stop bit of 10 ticks: IDLE at its tick 9, the start seen by the edge on the next tick.
    send_ticks(8'h66, 1'b0, 1'b0, 1'b0, 10, 0, 0, 1'b1);
    send_ticks(8'h77, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
    // No re-arm with rx_en 0 at the stop bit's tick 9: the frame finishes, the next start is not seen
    // (the line stays low, the previous sample is 0, then high: nothing until a new edge).
    send_ticks(8'h88, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);       // an ordinary frame first
    fork
      send_ticks(8'h99, 1'b0, 1'b0, 1'b0, 9, 0, 0, 1'b1);
      begin repeat (40) @(negedge clk); set_en(1'b0); end      // rx_en cleared during the frame: it finishes
    join
    send_ticks(8'hAB, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b0);       // with rx_en 0: not received
    quiet(20);
    set_en(1'b1);
    // A format change during a frame: the frame keeps the format taken at its detecting tick (D-065).
    set_fmt(1'b1, 1'b0);
    fork
      send_ticks(8'hD2, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
      begin repeat (60) @(negedge clk); set_fmt(1'b0, 1'b1); end
    join
    quiet(5);
    set_fmt(1'b0, 1'b0);
    // A break: the line low for 30 bit times gives one byte 0x00 with its framing error, then nothing (UB-02).
    expect_frame(8'h00, 1'b0, 1'b0, 1'b1, 6'd0);
    hold_ticks(1'b0, 30 * 16);
    if (busy == 1'b0 && sb.size() == 0) n_brk_quiet = n_brk_quiet + 1;
    quiet(20);
    send_ticks(8'hE7, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
    // div 5: a start edge at each cycle position between two ticks, and a low pulse between two ticks (not seen).
    set_div(5);
    quiet(4);
    for (int unsigned p = 0; p < 5; p++) begin
      @(negedge clk); while (tick !== 1'b1) @(negedge clk);
      sync1();
      repeat (p) sync1();
      send_ticks(8'h3A + 8'(p), 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
      quiet(3);
    end
    for (int unsigned p = 0; p < 3; p++) begin
      @(negedge clk); while (tick !== 1'b1) @(negedge clk);
      sync1();                                                  // the cycle after a tick
      idle_dropped = 1'b0;
      hold_cyc(1'b0, 1 + p);                                    // low for 1 to 3 cycles, no tick inside
      hold_cyc(1'b1, 1);
      quiet(3);
      if (!idle_dropped) n_between = n_between + 1;             // the DUT stayed in IDLE: not seen
    end
    // div 1: a tick every cycle.
    set_div(1);
    quiet(4);
    send_ticks(8'hC3, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
    send_ticks(8'h3C, 1'b0, 1'b0, 1'b0, 9, 0, 0, 1'b1);
    send_ticks(8'h81, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b1);
    // The far end at +-3 % (REQ-TIM-004 at block level): BAUDDIV 27 (230400) and 54 (115200), each format,
    // a burst of three frames, back to back.
    for (int d = 0; d < 2; d++) begin
      set_div(d == 0 ? 27 : 54);                                 // round(100 MHz / (16 * rate))
      quiet(4);
      for (int f = 0; f < 8; f++) begin
        if (f[1:0] == 2'b10) continue;                          // odd without parity enable
        set_fmt(f[0], f[1]);
        repeat (f) sync1();                                     // the first edge f cycles after a tick cycle
        send_far(8'h55, 8'h00, 8'hFF, f[2], d == 0 ? 230400.0 : 115200.0, 0.03);
        quiet(3);
        send_far(8'hAA, 8'hFF, 8'h00, f[2], d == 0 ? 230400.0 : 115200.0, -0.03);
        quiet(3);
      end
    end
    set_fmt(1'b0, 1'b0);
    // Reset mid-frame: idle 1 and push 0 at once.
    set_div(3);
    quiet(4);
    fork
      send_ticks(8'h00, 1'b0, 1'b0, 1'b0, 16, 0, 0, 1'b0);
      begin
        repeat (100) @(negedge clk);
        tb_async(2.5);
        rst_n = 1'b0;
        #0.1;
        `TB_CHECK(idle === 1'b1 && push === 1'b0, "idle not 1 or push not 0 at once after a reset mid-frame")
        if (idle === 1'b1 && push === 1'b0) n_rst_mid = n_rst_mid + 1;
        busy = 1'b0; r_prev = 1'b1;
      end
    join
    repeat (2) @(posedge clk);
    rst_n <= 1'b1;
    sync1();
    quiet(20);
    // Random frames: byte, format, errors, spikes, the re-arm, div 1 to 6 between frames.
    repeat (300) begin
      r = tb_rand();
      if (r[3:0] == 0) begin
        quiet(20);
        set_div(1 + 32'(r[10:8]) % 6);
        quiet(2);
      end
      if (r[5:4] == 0) begin set_fmt(r[12], r[13]); stop2 = r[9]; end
      // a 9-tick last stop bit (the re-arm) only after a good stop bit; spikes in data bits 1, 3, 5 only
      send_ticks(r[23:16], r[14], r[24] && r[25], r[26] && r[27] && r[28],
                 (r[29] && !(r[26] && r[27] && r[28])) ? 9 : 16,
                 32'(r[31:30]) * 2, r[31:30] == 0 ? 0 : 6 + 32'(r[31:30]), 1'b1);
      if (r[26] && r[27] && r[28]) quiet(12);                    // after a framing error, the line high
      if (r[15]) quiet(1 + 32'(r[7:6]) + 4 * 32'(r[11]));   // an idle gap of 1 to 8 ticks
    end
    quiet(20);
    `TB_CHECK(sb.size() == 0, $sformatf("scoreboard: %0d frames sent were never pushed", sb.size()))
    // The RX timeout at each limit (div 1: a tick every cycle): reached, cleared by a read, saturated, cleared by a push.
    rd_on = 1'b0;
    set_div(1);
    for (int unsigned f = 0; f < 4; f++) begin
      set_fmt(f[0], 1'b0);
      stop2 = f[1];
      quiet(800);
      rd_force = 1'b1; sync1(); rd_force = 1'b0; sync1();
      quiet(1100);
      send_ticks(8'h5A, f[1], 1'b0, 1'b0, 16, 0, 0, 1'b1);
      quiet(4);
    end
    rd_on = 1'b1;
    stop2 = 1'b0;
    set_fmt(1'b0, 1'b0);
    // Random noise on the line, any cycle: the reference alone checks (scoreboard off).
    sb_on = 1'b0;
    set_div(2);
    repeat (20000) begin
      r = tb_rand();
      hold_cyc(r[0] | r[1], 1 + 32'(r[6:2]));
    end
    quiet(200);
    sb_on = 1'b1;
    repeat (40) @(negedge clk);

    `TB_CHECK(n_sb != 0 && n_sb <= n_push, $sformatf("scoreboard compared %0d of %0d pushes", n_sb, n_push))
    tb_cover("frame 8N1/8N2 taken (no parity)", n_fmt[2'b00]);
    tb_cover("frame 8E taken", n_fmt[2'b01]);
    tb_cover("frame 8O taken", n_fmt[2'b11]);
    tb_cover("two stop bits: pushed as sent (the second not looked at)", n_stop2);
    tb_cover("div 1: a tick every cycle", n_div1);
    tb_cover("div 5 or more", n_divbig);
    for (int kd = 0; kd < 4; kd++)
      for (int t = 7; t <= 9; t++)
        tb_cover($sformatf("spike at tick %0d of %s bit: outvoted, pushed as sent", t, kind_name(kd)),
                 n_spike[3 * kd + t - 7]);
    tb_cover("false start rejected", n_false);
    tb_cover("low pulse between two ticks: the DUT stayed in IDLE", n_between);
    tb_cover("framing error", n_fe);
    tb_cover("parity error, even", n_pe_even);
    tb_cover("parity error, odd", n_pe_odd);
    tb_cover("break: one byte, then nothing", n_brk_quiet);
    tb_cover("re-arm at the stop bit's tick 9", n_rearm);
    tb_cover("no re-arm: framing error with the line low", n_rearm_fe);
    tb_cover("no re-arm: rx_en 0", n_rearm_off);
    tb_cover("re-arm at a false start's tick 9", n_rearm_fs);
    tb_cover("no re-arm at a false start: rx_en 0", n_rearm_fs_off);
    tb_cover("rx_en 0 at a falling edge (no start)", n_en0_edge);
    tb_cover("frames pushed that saw rx_en 0 (each finishes)", n_en0_mid);
    tb_cover("frames pushed that saw a format change", n_fmt_mid);
    for (int p = 0; p < 5; p++)
      tb_cover($sformatf("line fell %0d cycles before the detecting tick's cycle (div 5)", p), n_phase[p]);
    tb_cover("far-end frames at +-3 % pushed as sent (BAUDDIV 27 and 54, each format)", n_far);
    tb_cover("reset mid-frame: idle 1, push 0 at once", n_rst_mid);
    tb_cover("RX timeout reached at 640 ticks (8N1)", n_tmo_lim[0]);
    tb_cover("RX timeout reached at 704 ticks (parity or two stop bits)", n_tmo_lim[1]);
    tb_cover("RX timeout reached at 768 ticks (parity and two stop bits)", n_tmo_lim[2]);
    tb_cover("RX timeout cleared by a read", n_tmo_read);
    tb_cover("RX timeout cleared by a push", n_tmo_push);
    tb_cover("RX timeout count saturated at 1023", n_tmo_sat);
    tb_finish();
  end

endmodule

`default_nettype wire
