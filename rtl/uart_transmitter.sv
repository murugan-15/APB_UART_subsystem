// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_transmitter: the serial transmitter (D-088 state machine, D-082, D-065, D-050, D-020, D-093).
// Domain: clk (pclk before v1.0, clk_uart from v1.0, D-051); rst_n the domain's synchronized reset.
// IDLE pops the TX FIFO only in a tick cycle with tx_en 1 and the FIFO not empty (D-050, D-082), and takes
// the byte and the frame format (parity_en, parity_odd, stop2) in that cycle (D-065). START, DATA, PARITY
// and STOP put that bit on tx for 16 ticks each; data LSB first; PARITY is skipped when the taken
// parity_en is 0; STOP sends one stop bit, or two when the taken stop2 is 1, then returns to IDLE at the
// last stop bit's 16th tick. The next pop needs a later tick, so back-to-back frames are one tick apart
// (D-088). tx is a register (D-085), reset to 1, whose value in each cycle is the bit of the state in that
// cycle. done is high for one cycle, the frame's last cycle, when the TX FIFO is empty in it (D-020).
// idle is the state machine's IDLE (D-060), not the FIFO's empty flag. No parameters.
`default_nettype none

module uart_transmitter (
  input  logic       clk,
  input  logic       rst_n,
  input  logic       tick,        // one-cycle baud strobe, 16 per bit (uart_baud)
  input  logic       tx_en,       // CTRL.TX_EN: gates the pop only; a frame in flight finishes (D-050)
  input  logic       parity_en,   // CTRL.PARITY_EN, taken at the pop (D-065)
  input  logic       parity_odd,  // CTRL.PARITY_ODD, taken at the pop
  input  logic       stop2,       // CTRL.STOP2, taken at the pop
  input  logic       loopback,    // hold the external pin high while internal loopback is active (D-052, D-083)
  input  logic       fifo_empty,  // TX FIFO empty flag (D-092)
  input  logic [7:0] fifo_rdata,  // TX FIFO head, combinational (D-072)
  output logic       pop,         // TX FIFO pop strobe, combinational
  output logic       tx,          // serial output, registered, 1 when no frame is in flight
  output logic       tx_internal, // raw registered serial stream for the internal loopback mux
  output logic       idle,        // the state machine is in IDLE (D-060)
  output logic       done         // the frame's last cycle with the TX FIFO empty (TX_DONE set, D-020)
);

  localparam int unsigned TICKS  = 16;               // ticks per bit (16x oversampling, REQ-FUNC-015, -016)
  localparam int unsigned BITS   = 8;                // data bits per frame
  localparam int unsigned TCNT_W = $clog2(TICKS);    // tick in a bit, 0 to 15: 4 bits (D-091)
  localparam int unsigned BIDX_W = $clog2(BITS);     // data index, 0 to 7: 3 bits (D-091)

  typedef enum logic [2:0] {
    IDLE   = 3'd0,
    START  = 3'd1,
    DATA   = 3'd2,
    PARITY = 3'd3,
    STOP   = 3'd4
  } state_t;                              // codes 5 to 7 unused: they go to IDLE (D-090)

  state_t            state_q, state_d;
  logic [TCNT_W-1:0] tick_cnt_q, tick_cnt_d;  // ticks of the current bit already counted, 0 to 15 (D-091)
  logic [BIDX_W-1:0] bit_idx_q, bit_idx_d;    // data bit on tx, 0 to 7 (D-088)
  logic              stop_idx_q, stop_idx_d;  // stop bit on tx: 0 the first, 1 the second (D-088)
  logic [7:0]        shift_q, shift_d;        // the byte, shifted right one place per data bit (not reset, D-093)
  logic              par_bit_q, par_bit_d;    // the frame's parity bit, taken at the pop (not reset)
  logic              par_en_q, par_en_d;      // the frame's PARITY_EN, taken at the pop (not reset)
  logic              stop2_q, stop2_d;        // the frame's STOP2, taken at the pop (not reset)
  logic              tx_q, tx_d;              // the serial output register, reset 1
  logic              tx_pin_q;

  logic              bit_end;                 // the 16th tick of the bit on tx
  logic              data_bit;                // the data bit the next cycle puts on tx: shift_d[0]

  assign bit_end = tick && (tick_cnt_q == TCNT_W'(TICKS - 1));
  assign pop     = (state_q == IDLE) && tick && tx_en && !fifo_empty;
  assign idle    = (state_q == IDLE);
  assign done    = (state_q == STOP) && bit_end && (stop_idx_q == stop2_q) && fifo_empty;
  assign tx      = tx_pin_q;
  assign tx_internal = tx_q;
  assign data_bit = shift_d[0];   // outside always_comb: Icarus does not support constant selects in one

  always_comb begin
    state_d    = state_q;
    tick_cnt_d = tick_cnt_q;
    bit_idx_d  = bit_idx_q;
    stop_idx_d = stop_idx_q;
    shift_d    = shift_q;
    par_bit_d  = par_bit_q;
    par_en_d   = par_en_q;
    stop2_d    = stop2_q;
    if (state_q != IDLE && tick) tick_cnt_d = tick_cnt_q + TCNT_W'(1);   // wraps 15 to 0 at each bit end
    case (state_q)
      IDLE: begin
        if (pop) begin
          state_d    = START;
          tick_cnt_d = '0;
          shift_d    = fifo_rdata;
          par_bit_d  = (^fifo_rdata) ^ parity_odd;   // even: the data's XOR; odd: its inverse
          par_en_d   = parity_en;
          stop2_d    = stop2;
        end
      end
      START: begin
        if (bit_end) state_d = DATA;                     // bit_idx_q is 0 here: 8 steps in DATA wrap it to 0
      end
      DATA: begin
        if (bit_end) begin
          shift_d   = shift_q >> 1;
          bit_idx_d = bit_idx_q + BIDX_W'(1);
          if (bit_idx_q == BIDX_W'(BITS - 1)) begin
            if (par_en_q) state_d = PARITY;               // if/else, not ?: (Icarus needs a cast on an enum ?:)
            else          state_d = STOP;
          end
        end
      end
      PARITY: begin
        if (bit_end) state_d = STOP;
      end
      STOP: begin
        if (bit_end) begin
          if (stop_idx_q == stop2_q) begin              // the last stop bit: the first, or the second with STOP2
            state_d    = IDLE;
            stop_idx_d = 1'b0;                          // 0 outside STOP, as from reset: the one clear (M156-03)
          end else begin
            stop_idx_d = 1'b1;
          end
        end
      end
      default: begin
        state_d = IDLE;                                  // an unused code (D-090)
      end
    endcase
  end

  // The serial output follows the next state, so tx_q holds in each cycle the bit of state_q in that cycle.
  always_comb begin
    case (state_d)
      START:   tx_d = 1'b0;
      DATA:    tx_d = data_bit;
      PARITY:  tx_d = par_bit_d;
      default: tx_d = 1'b1;                              // IDLE and STOP
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q    <= IDLE;
      tick_cnt_q <= '0;
      bit_idx_q  <= '0;
      stop_idx_q <= 1'b0;
      tx_q       <= 1'b1;
      tx_pin_q   <= 1'b1;
    end else begin
      state_q    <= state_d;
      tick_cnt_q <= tick_cnt_d;
      bit_idx_q  <= bit_idx_d;
      stop_idx_q <= stop_idx_d;
      tx_q       <= tx_d;
      tx_pin_q   <= loopback ? 1'b1 : tx_d;
    end
  end

  // Written at the pop before they are read in the frame: not reset (D-093).
  always_ff @(posedge clk) begin
    shift_q   <= shift_d;
    par_bit_q <= par_bit_d;
    par_en_q  <= par_en_d;
    stop2_q   <= stop2_d;
  end

endmodule

`default_nettype wire
