// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_regs: the APB3 slave and the register file of the map rdl/uart_regs.rdl (D-071, D-104), with the constants of
// the generated package rdl/gen/uart_regs_pkg.sv (D-108), by package-qualified names (conventions rule 1: Yosys
// reads no import, p03). Domain: clk (pclk), rst_n the synchronized reset (D-001).
// No wait states: pready is 1 (D-028); an access completes in its Access cycle (psel and penable). PSLVERR (D-027,
// D-030, D-033, D-044, D-048, D-057, D-104): an offset with no register (every paddr bit decoded, D-079), a write to
// RXDATA, STATUS or VERSION, a read of TXDATA, a BAUDDIV write with DIV 0, a CTRL write with RX_THR 0 or above DEPTH
// or with LOOPBACK 1 (before v1.0): no side effect, nothing stored, PRDATA 0. prdata is 0 outside a completing read.
// TXDATA: a write pushes its byte; a write that finds the TX FIFO full as the cycle starts is dropped and sets TX_OVF
// (D-025, D-029), even beside a pop by the transmitter in the same cycle. RXDATA: a read pops the RX FIFO (the FIFO
// ignores a pop of an empty FIFO and its rdata reads 0 then, D-026, D-102, D-103) and restarts the RX timeout (rx_rd,
// D-047).
// INT_STATUS: [2:0] the live sources (TX FIFO empty; RX level at or above RX_THR; the RX timeout with the RX FIFO not
// empty, D-047, D-048), [7:3] sticky, cleared by a write of 1, a set in the same cycle wins (D-042, D-043, D-049).
// An RX push that the FIFO stores (not full, or a pop beside it, D-036) sets FE and PE from its entry; one it drops
// sets RX_OVR only (D-039, D-063). irq: the OR over every bit of INT_STATUS AND INT_EN (D-046), from registers and
// FIFO flags only. BAUDDIV (D-045, D-081): a legal write stores the value and sets the pending register; the load is
// the first later cycle with the pending register 1 and both state machines in IDLE as the cycle starts: div takes
// the held value and the pending register clears; a write in the load cycle stays pending (the last write wins).
// STATUS.BAUD_PEND is the pending register. VERSION is a constant; DEPTH_LOG2 is log2 of DEPTH (D-104).
// Parameters: DEPTH (D-040), ADDR_W (D-079), checked at elaboration.
`default_nettype none

module uart_regs #(
  parameter int unsigned DEPTH  = 16,                 // FIFO entries: a power of two, 4 to 256 (D-040)
  parameter int unsigned ADDR_W = 12,                 // paddr bits: 5 to 32 (D-079)
  localparam int unsigned LVL_W = $clog2(DEPTH) + 1   // FIFO level, 0 to DEPTH (D-091)
) (
  input  logic              clk,
  input  logic              rst_n,
  // APB3 (A-01)
  input  logic              psel,
  input  logic              penable,
  input  logic              pwrite,
  input  logic [ADDR_W-1:0] paddr,
  input  logic [31:0]       pwdata,
  output logic [31:0]       prdata,
  output logic              pready,
  output logic              pslverr,
  // CTRL fields and the divisor in use, to the engines
  output logic              tx_en,
  output logic              rx_en,
  output logic              parity_en,
  output logic              parity_odd,
  output logic              stop2,
  output logic [15:0]       div,
  // TX FIFO write side
  output logic              tx_push,
  output logic [7:0]        tx_wdata,
  input  logic              tx_full,
  input  logic              tx_empty,
  // RX FIFO read side
  output logic              rx_rd,                    // a RXDATA read completes: RX FIFO pop, RX timeout restart
  input  logic [9:0]        rx_rdata,                 // {PE, FE, byte}, 0 when empty (D-103)
  input  logic              rx_empty,
  input  logic              rx_full,
  input  logic [LVL_W-1:0]  rx_level,
  // the engines
  input  logic              tx_idle,                  // the transmitter state machine is in IDLE (D-060)
  input  logic              tx_done,                  // TX_DONE set (D-020)
  input  logic              rx_idle,                  // the receiver state machine is in IDLE (D-060)
  input  logic              rx_push,                  // the receiver completes a character (D-037)
  input  logic [1:0]        rx_push_err,              // {PE, FE} of that character
  input  logic              rx_tmo_hit,               // the RX timeout count has reached its limit (D-107)
  output logic              irq
`ifdef FORMAL
  , output logic [16:0]      formal_ctrl_o // D-034: CTRL threshold for REQ-FUNC-007 reference
  , output logic [7:0]       formal_inten_o // D-034: interrupt masks for REQ-FUNC-007 reference
  , output logic [7:3]       formal_sticky_o // D-034: stored interrupt sources for REQ-FUNC-007 reference
  , output logic [16:0]      formal_ctrl_if012_o
  , output logic [15:0]      formal_baud_if012_o
  , output logic [7:0]       formal_inten_if012_o
  , output logic [7:3]       formal_sticky_if012_o
  , output logic [15:0]      formal_baud_q_iferr_o
  , output logic [15:0]      formal_div_q_iferr_o
  , output logic            formal_pend_q_iferr_o
`endif
);

  if (DEPTH < 4 || DEPTH > 256 || (DEPTH & (DEPTH - 1)) != 0) begin : g_chk_depth
    $error("uart_regs: DEPTH must be a power of two from 4 to 256 (D-040)");
  end
  if (ADDR_W < 5 || ADDR_W > 32) begin : g_chk_addr_w
    $error("uart_regs: ADDR_W must be 5 to 32 (D-079)");
  end

  localparam int unsigned THR_W = uart_regs_pkg::CTRL_RX_THR_W;      // RX_THR: 9 bits hold DEPTH 256 (D-040)
  localparam logic [31:0] VERSION_VAL = uart_regs_pkg::VERSION_ID_RST << uart_regs_pkg::VERSION_ID_LSB
                                      | 32'($clog2(DEPTH)) << uart_regs_pkg::VERSION_DEPTH_LOG2_LSB
                                      | uart_regs_pkg::VERSION_MAJOR_RST << uart_regs_pkg::VERSION_MAJOR_LSB
                                      | uart_regs_pkg::VERSION_MINOR_RST << uart_regs_pkg::VERSION_MINOR_LSB;

  // CTRL [16:0]: its named fields at their map positions; the unnamed bits [7:6] and, before v1.0, LOOPBACK stay 0.
  logic [uart_regs_pkg::CTRL_RX_THR_LSB+THR_W-1:0] ctrl_q;
  logic [15:0] baud_q;       // BAUDDIV: the last legal value written (read back, REQ-FUNC-005)
  logic        pend_q;       // a written BAUDDIV value waits for the load (STATUS.BAUD_PEND, D-081)
  logic [15:0] div_q;        // the divisor in use (D-045)
  logic [7:0]  inten_q;      // INT_EN
  logic [7:3]  sticky_q;     // INT_STATUS's sticky events

  logic        done;         // an access completes this cycle (no wait states)
  logic        sel_tx, sel_rx, sel_st, sel_ctrl, sel_baud, sel_en, sel_int, sel_ver;
  logic        err;          // this completing access gets PSLVERR
  logic        err_wr, err_rd;  // err for a write, for a read
  logic [THR_W-1:0] thr_w;   // RX_THR in pwdata
  logic        wr_ok;        // a legal write completes
  logic        ld;           // the BAUDDIV load cycle
  logic        rx_keep;      // the RX FIFO stores this cycle's push
  logic [2:0]  live;         // INT_STATUS[2:0]
  logic [7:3]  sets;         // sticky events raised this cycle
  logic [31:0] int_status;   // INT_STATUS as read
  logic [31:0] status;       // STATUS as read

  assign done     = psel && penable;
  logic stall_q;
  always_ff @(posedge clk) stall_q <= done && pwrite && sel_tx && tx_full && !stall_q;
  assign pready   = !(done && pwrite && sel_tx && tx_full) || stall_q;
  assign sel_tx   = (paddr == ADDR_W'(uart_regs_pkg::TXDATA_OFF));
  assign sel_rx   = (paddr == ADDR_W'(uart_regs_pkg::RXDATA_OFF));
  assign sel_st   = (paddr == ADDR_W'(uart_regs_pkg::STATUS_OFF));
  assign sel_ctrl = (paddr == ADDR_W'(uart_regs_pkg::CTRL_OFF));
  assign sel_baud = (paddr == ADDR_W'(uart_regs_pkg::BAUDDIV_OFF));
  assign sel_en   = (paddr == ADDR_W'(uart_regs_pkg::INT_EN_OFF));
  assign sel_int  = (paddr == ADDR_W'(uart_regs_pkg::INT_STATUS_OFF));
  assign sel_ver  = (paddr == ADDR_W'(uart_regs_pkg::VERSION_OFF));
  assign thr_w    = pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: THR_W];

  // Assigns, not always_comb: Icarus 13.0 does not support constant selects of pwdata in one (as in uart_receiver).
  assign err_wr = !(sel_tx || sel_ctrl || sel_baud || sel_en || sel_int)                  // D-027, D-033, D-104
               || (sel_baud && (pwdata[15:0] == '0))                                       // D-044
               || (sel_ctrl && ((thr_w == '0) || (thr_w > THR_W'(DEPTH))                   // D-048
                                || pwdata[uart_regs_pkg::CTRL_LOOPBACK_LSB]));                            // D-057
  assign err_rd = !(sel_rx || sel_st || sel_ctrl || sel_baud || sel_en || sel_int || sel_ver);   // D-027, D-030
  assign err    = pwrite ? err_wr : err_rd;

  assign pslverr  = done && err;
  assign wr_ok    = done && pwrite && !err;
  assign rx_rd    = done && !pwrite && !err && sel_rx;
  assign tx_push  = wr_ok && sel_tx && !tx_full;                                          // D-029
  assign tx_wdata = pwdata[7:0];

  // Live sources and the sticky sets (D-042, D-046 to D-049, D-063).
  assign live[0]  = tx_empty;
  assign live[1]  = (THR_W'(rx_level) >= ctrl_q[uart_regs_pkg::CTRL_RX_THR_LSB +: THR_W]);
  assign live[2]  = rx_tmo_hit && !rx_empty;
  assign rx_keep  = rx_push && (!rx_full || rx_rd);                                       // D-036
  assign sets[3]  = wr_ok && sel_tx && tx_full;                                           // TX_OVF
  assign sets[4]  = rx_push && !rx_keep;                                                  // RX_OVR
  assign sets[5]  = rx_keep && rx_push_err[0];                                            // FE
  assign sets[6]  = rx_keep && rx_push_err[1];                                            // PE
  assign sets[7]  = tx_done;                                                              // TX_DONE
  assign int_status = 32'({sticky_q, live});
  assign irq      = |(int_status[7:0] & inten_q);

  assign status   = 32'({pend_q, tx_empty && tx_idle, rx_full, rx_empty, tx_full, tx_empty});   // D-071 order

  always_comb begin
    prdata = '0;
    if (done && !pwrite && !err) begin
      unique case (1'b1)
        sel_rx:   prdata = 32'(rx_rdata);
        sel_st:   prdata = status;
        sel_ctrl: prdata = 32'(ctrl_q);
        sel_baud: prdata = 32'(baud_q);
        sel_en:   prdata = 32'(inten_q);
        sel_int:  prdata = int_status;
        sel_ver:  prdata = VERSION_VAL;
        default:  ;                     // unreachable: no error means one select is 1; prdata stays 0 (M156-02)
      endcase
    end
  end

  assign ld = pend_q && tx_idle && rx_idle;                                               // D-060, D-081

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ctrl_q   <= uart_regs_pkg::CTRL_RST[$bits(ctrl_q)-1:0];
      baud_q   <= uart_regs_pkg::BAUDDIV_RST[15:0];
      pend_q   <= 1'b0;
      div_q    <= uart_regs_pkg::BAUDDIV_RST[15:0];
      inten_q  <= uart_regs_pkg::INT_EN_RST[7:0];
      sticky_q <= uart_regs_pkg::INT_STATUS_RST[7:3];
    end else begin
      if (wr_ok && sel_ctrl) ctrl_q <= pwdata[$bits(ctrl_q)-1:0] & uart_regs_pkg::CTRL_MASK[$bits(ctrl_q)-1:0];
      if (wr_ok && sel_en)   inten_q <= pwdata[7:0];
      if (ld)                div_q <= baud_q;                                             // the value held before
      if (wr_ok && sel_baud) begin                                                        // this cycle's write
        baud_q <= pwdata[15:0];
        pend_q <= 1'b1;
      end else if (ld) begin
        pend_q <= 1'b0;
      end
      sticky_q <= (sticky_q & ~((wr_ok && sel_int) ? pwdata[7:3] : 5'b0)) | sets;          // a set wins (D-042)
    end
  end

`ifdef FORMAL
  assign formal_ctrl_o   = ctrl_q;
  assign formal_inten_o  = inten_q;
  assign formal_sticky_o = sticky_q;
  assign formal_ctrl_if012_o = ctrl_q;
  assign formal_baud_if012_o = baud_q;
  assign formal_inten_if012_o = inten_q;
  assign formal_sticky_if012_o = sticky_q;
  assign formal_baud_q_iferr_o = baud_q;
  assign formal_div_q_iferr_o = div_q;
  assign formal_pend_q_iferr_o = pend_q;
  assign formal_ctrl_iferr_o = ctrl_q;
  assign formal_inten_iferr_o = inten_q;
  assign formal_sticky_iferr_o = sticky_q;
`endif

  assign tx_en      = ctrl_q[uart_regs_pkg::CTRL_TX_EN_LSB];
  assign rx_en      = ctrl_q[uart_regs_pkg::CTRL_RX_EN_LSB];
  assign parity_en  = ctrl_q[uart_regs_pkg::CTRL_PARITY_EN_LSB];
  assign parity_odd = ctrl_q[uart_regs_pkg::CTRL_PARITY_ODD_LSB];
  assign stop2      = ctrl_q[uart_regs_pkg::CTRL_STOP2_LSB];
  assign div        = div_q;

endmodule

`default_nettype wire
