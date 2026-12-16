// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_receiver: the serial receiver (D-089 state machine, D-017, D-062, D-065, D-073, D-078, D-090, D-091, D-093,
// D-106, D-107).
// Domain: clk (pclk before v1.0, clk_uart from v1.0, D-051); rst_n the domain's synchronized reset.
// rx_s is the synchronized line (after the 2-flop synchronizer and, at v1.0, the loopback mux, D-083); this block
// looks at it only on ticks. IDLE starts a frame on a tick with the previous sample 1, rx_s 0 and rx_en 1 (D-017);
// that is the detecting tick, and the frame format (parity_en, parity_odd) is taken in it (D-065). Each bit (start,
// data LSB first, parity, the first stop bit) is the majority of rx_s at ticks 7, 8 and 9 of the bit counted from
// the detecting tick, decided at tick 9 (D-078). A start bit whose majority is 1 is a false start: no push, back
// to IDLE (D-073) unless the re-arm below applies (D-106). The byte is pushed at the first stop bit's tick 9 with its
// framing error (that bit's majority 0, D-062; a second stop bit is never looked at) and its parity error (D-078,
// D-062). In that same tick the receiver re-arms into START when the stop bit's majority is 1, rx_s is 0 and rx_en
// is 1 (D-078), else goes to IDLE; a false start re-arms the same way at its tick 9 (D-106). Either way ticks 7 and
// 8 sampled 1 and tick 9 samples 0: a falling edge at tick 9, which IDLE, entered a tick later with the previous
// sample 0, would miss.
// rx_en gates only a frame's start (detection and re-arm); a frame in flight finishes (D-050). idle is the state
// machine's IDLE (D-060). The previous sample is updated on every tick, in every state (D-017), and resets to 1
// (D-093), so after a break the receiver waits in IDLE for the line to go high (one byte per break, UB-02, D-089).
// The RX timeout count (D-047, D-061, D-063, D-091, D-107) counts ticks, saturating at its top, and restarts on every
// completed character (push, kept or dropped by an overrun) and on every completed RXDATA read (rx_read). tmo_hit is
// the count at or above four character times of the format CTRL selects now: 640 ticks at 8N1, 704 with parity or
// two stop bits, 768 with both (scripts/rx_timeout_ticks.py); uart_regs ANDs it with the RX FIFO not empty (D-047).
// No parameters.
`default_nettype none

module uart_receiver (
  input  logic       clk,
  input  logic       rst_n,
  input  logic       tick,        // one-cycle baud strobe, 16 per bit (uart_baud)
  input  logic       rx_en,       // CTRL.RX_EN: gates a frame's start only (D-050)
  input  logic       parity_en,   // CTRL.PARITY_EN, taken at the detecting tick (D-065)
  input  logic       parity_odd,  // CTRL.PARITY_ODD, taken at the detecting tick
  input  logic       stop2,       // CTRL.STOP2, live: only the RX timeout's limit reads it (D-061, D-062)
  input  logic       rx_s,        // the synchronized serial input
  input  logic       rx_read,     // a RXDATA read completes: restarts the RX timeout count (D-047)
  output logic       push,        // RX FIFO push strobe, combinational: the first stop bit's tick 9
  output logic [9:0] push_data,   // {parity error, framing error, byte}, valid with push (RX FIFO entry, D-071)
  output logic       idle,        // the state machine is in IDLE (D-060)
  output logic       tmo_hit      // the RX timeout count has reached the limit of the format in CTRL (D-061)
`ifdef FORMAL
  , output logic [2:0] formal_state // D-090 proof tap; absent from simulation and synthesis interfaces
`endif
);

  localparam int unsigned TICKS  = 16;               // ticks per bit (16x oversampling, REQ-FUNC-015, -016)
  localparam int unsigned BITS   = 8;                // data bits per frame
  localparam int unsigned TCNT_W = $clog2(TICKS);    // tick in a bit, 0 to 15: 4 bits (D-091)
  localparam int unsigned BIDX_W = $clog2(BITS);     // data index, 0 to 7: 3 bits (D-091)
  localparam int unsigned TMO_MAX = 768;             // the longest limit: 4 frames of 12 bits, 16 ticks each (D-061)
  localparam int unsigned TMO_W  = $clog2(TMO_MAX + 1); // 0 to 768 and beyond, saturating at 1023: 10 bits (D-091)

  typedef enum logic [2:0] {
    IDLE   = 3'd0,
    START  = 3'd1,
    DATA   = 3'd2,
    PARITY = 3'd3,
    STOP   = 3'd4
  } state_t;                              // codes 5 to 7 unused: they go to IDLE (D-090)

  state_t            state_q, state_d;
`ifdef FORMAL
  assign formal_state = state_q;
`endif
  logic [TCNT_W-1:0] tick_cnt_q, tick_cnt_d;  // ticks counted since the detecting tick, modulo 16 (D-091)
  logic [BIDX_W-1:0] bit_idx_q, bit_idx_d;    // data bit being received, 0 to 7
  logic              prev_q, prev_d;          // rx_s at the previous tick (D-017), reset 1 (D-093)
  logic [1:0]        vote_q, vote_d;          // rx_s at ticks 7 ([1]) and 8 ([0]) of the bit (not reset, D-093)
  logic [7:0]        shift_q, shift_d;        // the byte, shifted in from the top, LSB first (not reset)
  logic              pe_q, pe_d;              // the frame's parity error, written before the push (not reset)
  logic              par_en_q, par_en_d;      // the frame's PARITY_EN, taken at the detecting tick (not reset)
  logic              par_odd_q, par_odd_d;    // the frame's PARITY_ODD, taken at the detecting tick (not reset)
  logic [TMO_W-1:0]  tmo_q;                   // ticks since the last character or RXDATA read, saturating (D-091)

  logic [TCNT_W-1:0] tick_nxt;                // the tick count this tick makes
  logic              in_frame;                // the state machine is not in IDLE
  logic              keep_pt;                 // a tick that keeps a vote sample: ticks 7 and 8 of a bit
  logic              decide;                  // a tick that decides a bit: tick 9 of a bit
  logic              maj;                     // the bit's majority: samples of ticks 7, 8 and rx_s now (tick 9)
  logic              start_edge;              // IDLE sees a falling edge on a tick with rx_en 1 (D-017)
  logic              rearm;                   // re-arm into START at a start or first stop bit's tick 9 (D-078, D-106)
  logic              start_det;               // the detecting tick: start_edge or rearm (D-066)
  logic              par_calc;                // the parity error of the data in shift_q with parity bit maj
  logic [1:0]        vote_in;                 // vote_q with rx_s shifted in
  logic [7:0]        shift_in;                // shift_q with maj shifted in at the top

  assign in_frame   = (state_q != IDLE);
  assign tick_nxt   = tick_cnt_q + TCNT_W'(1);   // wraps 15 to 0 at each bit end
  assign keep_pt    = tick && in_frame && ((tick_nxt == TCNT_W'(7)) || (tick_nxt == TCNT_W'(8)));
  assign decide     = tick && in_frame && (tick_nxt == TCNT_W'(9));
  assign maj        = (vote_q[1] & vote_q[0]) | (vote_q[1] & rx_s) | (vote_q[0] & rx_s);
  assign start_edge = (state_q == IDLE) && tick && prev_q && !rx_s && rx_en;
  assign rearm      = ((state_q == START) || (state_q == STOP)) && decide && maj && !rx_s && rx_en;
  assign start_det  = start_edge || rearm;
  assign par_calc   = (^shift_q) ^ maj ^ par_odd_q;   // even: odd count of ones is an error; odd: the inverse
  assign vote_in    = {vote_q[0], rx_s};   // outside always_comb: Icarus does not support constant selects in one
  assign shift_in   = {maj, shift_q[7:1]};
  assign push       = (state_q == STOP) && decide;   // the first stop bit's tick 9 (D-062)
  assign push_data  = {pe_q, !maj, shift_q};
  assign idle       = (state_q == IDLE);

  // The limit is a mux of three constants on the live format (D-061); >= so a count that saturated still compares.
  always_comb begin
    if (parity_en && stop2)      tmo_hit = (tmo_q >= TMO_W'(768));
    else if (parity_en || stop2) tmo_hit = (tmo_q >= TMO_W'(704));
    else                         tmo_hit = (tmo_q >= TMO_W'(640));
  end

  // A character (push) or a read restarts the count; otherwise each tick adds one up to the top (D-047, D-063).
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)                       tmo_q <= '0;
    else if (push || rx_read)         tmo_q <= '0;
    else if (tick && (tmo_q != '1))   tmo_q <= tmo_q + TMO_W'(1);
  end

  always_comb begin
    state_d    = state_q;
    tick_cnt_d = tick_cnt_q;
    bit_idx_d  = bit_idx_q;
    vote_d     = vote_q;
    shift_d    = shift_q;
    pe_d       = pe_q;
    par_en_d   = par_en_q;
    par_odd_d  = par_odd_q;
    prev_d     = tick ? rx_s : prev_q;                         // on ticks only, in every state (D-017)
    if (in_frame && tick) tick_cnt_d = tick_nxt;
    if (keep_pt) vote_d = vote_in;
    case (state_q)
      IDLE: begin
        // the detecting tick: handled with the re-arm below
      end
      START: begin
        if (decide) begin
          if (maj) begin
            state_d = IDLE;                                    // a false start: no push (D-073); the re-arm overrides
          end else begin
            state_d   = DATA;
            bit_idx_d = '0;
            pe_d      = 1'b0;                                  // no parity error unless PARITY finds one
          end
        end
      end
      DATA: begin
        if (decide) begin
          shift_d   = shift_in;                                  // LSB first: after 8 bits the first is in [0]
          bit_idx_d = bit_idx_q + BIDX_W'(1);
          if (bit_idx_q == BIDX_W'(BITS - 1)) begin
            if (par_en_q) state_d = PARITY;                     // if/else, not ?: (Icarus needs a cast on an enum ?:)
            else          state_d = STOP;
          end
        end
      end
      PARITY: begin
        if (decide) begin
          state_d = STOP;
          pe_d    = par_calc;
        end
      end
      STOP: begin
        if (decide) state_d = IDLE;                            // the push; the re-arm below overrides
      end
      default: begin
        state_d = IDLE;                                        // an unused code (D-090)
      end
    endcase
    if (start_det) begin                                       // IDLE's edge or the re-arm (D-017, D-078, D-106)
      state_d    = START;
      tick_cnt_d = '0;
      par_en_d   = parity_en;                                  // the format taken at the detecting tick (D-065)
      par_odd_d  = parity_odd;
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q    <= IDLE;
      tick_cnt_q <= '0;
      bit_idx_q  <= '0;
      prev_q     <= 1'b1;                                      // the idle line: no false start at release
    end else begin
      state_q    <= 3'd5; // forced unused-state negative control
      tick_cnt_q <= tick_cnt_d;
      bit_idx_q  <= bit_idx_d;
      prev_q     <= prev_d;
    end
  end

  // Written in the frame before they are read: not reset (D-093).
  always_ff @(posedge clk) begin
    vote_q    <= vote_d;
    shift_q   <= shift_d;
    pe_q      <= pe_d;
    par_en_q  <= par_en_d;
    par_odd_q <= par_odd_d;
  end

endmodule

`default_nettype wire
