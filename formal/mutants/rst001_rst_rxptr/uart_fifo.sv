// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_fifo: the synchronous FIFO of v0.1 and v0.5, used as the TX FIFO (WIDTH 8) and the RX FIFO (WIDTH 10: the
// byte and its framing and parity error bits, D-041). Interface of D-092; storage of D-072; resets of D-093.
// Domain: clk (pclk), rst_n the synchronized reset (D-001).
// DEPTH: a power of two from 4 to 256 (D-040), checked at elaboration. Pointers count 0 to 2*DEPTH - 1 (a lap bit
// above the index), so the level is their difference and reaches DEPTH without an extra flag.
// A push is stored when the FIFO is not full, or when a pop acts in the same cycle (read before write, D-036); a pop
// acts only when the FIFO is not empty (D-102). The flags are the levels at the start of the cycle. rdata is the head
// entry, read combinationally, and 0 while the FIFO is empty (D-103, D-026).
`default_nettype none

module uart_fifo #(
  parameter int unsigned DEPTH = 16,                  // entries: a power of two, 4 to 256 (D-040)
  parameter int unsigned WIDTH = 8,                   // bits per entry: 8 (TX) or 10 (RX)
  localparam int unsigned LVL_W = $clog2(DEPTH) + 1   // level 0 to DEPTH; pointer 0 to 2*DEPTH - 1
) (
  input  logic             clk,
  input  logic             rst_n,
  // write side
  input  logic             push,
  input  logic [WIDTH-1:0] wdata,
  output logic             full,
  output logic [LVL_W-1:0] wlevel,
  // read side
  input  logic             pop,
  output logic [WIDTH-1:0] rdata,
  output logic             empty,
  output logic [LVL_W-1:0] rlevel
`ifdef FORMAL
  , output logic [LVL_W-1:0] formal_wr_o
  , output logic [LVL_W-1:0] formal_rd_o
  , output logic [WIDTH*DEPTH-1:0] formal_mem_o
`endif
);

  if (DEPTH < 4 || DEPTH > 256 || (DEPTH & (DEPTH - 1)) != 0) begin : g_chk_depth
    $error("uart_fifo: DEPTH must be a power of two from 4 to 256 (D-040)");
  end
  if (WIDTH < 1) begin : g_chk_width
    $error("uart_fifo: WIDTH must be at least 1");
  end

  localparam int unsigned AW = LVL_W - 1;             // index bits: log2(DEPTH), at least 2

  logic [WIDTH-1:0] mem_q [DEPTH];   // storage: written before read, no reset (D-072, D-093)
  logic [LVL_W-1:0] wr_q;            // write pointer: index wr_q[AW-1:0], lap bit wr_q[AW]
  logic [LVL_W-1:0] rd_q;            // read pointer: the head entry's index and lap bit
  logic [LVL_W-1:0] level;           // entries held, 0 to DEPTH: the pointers' difference modulo 2*DEPTH
  logic             push_act;        // the push is stored this cycle
  logic             pop_act;         // the pop removes the head this cycle

  assign level    = wr_q - rd_q;
  assign empty    = (wr_q == rd_q);
  assign full     = (level == LVL_W'(DEPTH));
  assign wlevel   = level;
  assign rlevel   = level;

  // D-102: a pop of an empty FIFO does nothing; a push into a full FIFO is stored only beside a pop, which frees the
  // head's slot in the same edge (the write goes to the index the head leaves: full means wr and rd share an index).
  assign pop_act  = pop && !empty;
  assign push_act = push && (!full || pop_act);

  // D-103: 0 while empty, so unwritten or stale storage never reaches the port.
  assign rdata    = empty ? '0 : mem_q[rd_q[AW-1:0]];

`ifdef FORMAL
  assign formal_wr_o = wr_q;
  assign formal_rd_o = rd_q;
  genvar gi;
  generate for (gi = 0; gi < DEPTH; gi = gi + 1) begin : g_formal_mem
    assign formal_mem_o[gi*WIDTH +: WIDTH] = mem_q[gi];
  end endgenerate
`endif

  always_ff @(posedge clk) begin
    if (push_act) mem_q[wr_q[AW-1:0]] <= wdata;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      wr_q <= (WIDTH == 10) ? LVL_W'(1) : '0;
      rd_q <= '0;
    end else begin
      if (push_act) wr_q <= wr_q + LVL_W'(1);
      if (pop_act)  rd_q <= rd_q + LVL_W'(1);
    end
  end

endmodule

`default_nettype wire
