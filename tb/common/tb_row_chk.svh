// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_row_chk: the row checkers of D-094 for the whole block, written from the verify cells of docs/spec.md, not from
// the cycle model or the RTL. Instantiated in each replay bench (tb_apb_uart_bench.svh); its ports are the block's
// pins and the strobes the cells name, by hierarchical reference (D-105): the shifter's pop (D-038), the receiver's
// push and its entry (D-037), the baud tick, the divisor in use and each state machine's IDLE (D-066), and the DUT
// FIFO levels, which feed covers only, never a check.
// Every check is made at the falling edge, on the cycle's inputs and the state before the cycle's rising edge; a
// failure prints "FAIL <time> <row>: ..." with the row whose cell names the check. The reference model:
//   RX: an expected queue of entries {PE, FE, byte}; its length is the model RX level of REQ-IF-003: a push seen at
//       the push strobe is appended unless it meets the level at DEPTH with no completing RXDATA read in its cycle
//       (an overrun, D-039); a completing RXDATA read with the level above 0 pops the front (the pop is taken before
//       a push of the same cycle, D-036).
//   TX: the model TX level of REQ-IF-007 counts each completing TXDATA write with the level below DEPTH up and each
//       shifter pop down; the written bytes wait in a queue for the line monitor on uart_tx.
//   Registers (REQ-IF-011): CTRL, BAUDDIV and INT_EN as the map stores a legal write (D-071), INT_STATUS's sticky
//       bits TX_OVF, RX_OVR, FE, PE and TX_DONE (the clear of a W1C write, then the sets of the cycle: a set wins,
//       D-042, D-049).
//   BAUDDIV (REQ-FUNC-004 to -006, D-081): the held value (the last legal write), the pending flag (set by that write,
//       cleared in the load cycle: the first cycle with the flag set and both state machines in IDLE as it starts,
//       unless a write completes in it) and the divisor in use (the held value from the cycle after the load cycle).
//   RX timeout (REQ-FUNC-019, the count of REQ-TIM-001): baud ticks since the last push strobe or completing RXDATA
//       read, against four character times of the format in CTRL now (640, 704, 768 ticks, D-061); the live source
//       is that count at its limit with the model RX level above 0 (D-047).
//   TX frame tracker (REQ-FUNC-008, -009, -012, -013, -015): started at each shifter pop with the front byte of the
//       accepted TX bytes and the format CTRL holds as the pop cycle starts (D-065); it counts the DUT's baud tick and
//       expects on uart_tx the start bit from the cycle after the pop, then each bit for 16 ticks (the pop cycle's own
//       tick not counted, D-082); the frame ends in the cycle of the last stop bit's 16th tick, where TX_DONE is set
//       if the model TX level is 0 as that cycle starts (D-020). With no frame in flight uart_tx is 1. Off in run A,
//       whose pops are the cycle model's stimulus.
// Every read-back bit is compared under REQ-IF-011 and again under the row that owns it (STATUS [3:0] REQ-FUNC-017,
// [4] -018, [5] -006; INT_STATUS [2:0] REQ-FUNC-019, [7:3] -001, [7] also -013; BAUDDIV -005; VERSION -023).
// Line monitors (lc_on, run C only): the bench fixes the bit time and the frame format while frames are in flight;
// each monitor decodes a frame from its pin alone. In runs A and B the line is the model's (run B's uart_tx is
// compared cycle by cycle with the model by the bench).
// Covers count DUT-observed events (AGENTS.md section 8); report() prints them and fails a cover at 0 hits.
// The concurrent SVA the FUNC-a cells name (Verilator only, rule 9) is assertions/row_sva_func_a.svh, included at the
// end of this module; it reads the x_* expectations the model sets each cycle.
// Rows with their whole sim cell here: REQ-IF-001 to -009, -011 to -013 (REQ-IF-010 has no sim method); REQ-FUNC-001
// to -009, -013, -017 to -019 (the FUNC-a part of docs/gate6/v01_rows_progress.md, notes repository).

module tb_row_chk #(
  parameter int unsigned DEPTH  = 16,
  parameter int unsigned ADDR_W = 12
) (
  input  logic              pclk,
  input  logic              presetn,
  input  logic              psel,
  input  logic              penable,
  input  logic              pwrite,
  input  logic [ADDR_W-1:0] paddr,
  input  logic [31:0]       pwdata,
  input  logic [31:0]       prdata,
  input  logic              pready,
  input  logic              pslverr,
  input  logic              uart_tx,
  input  logic              uart_rx,
  input  logic              irq,
  // strobes and internal state (D-066, D-105)
  input  logic              tick,          // the baud tick
  input  logic [15:0]       div_use,       // the divisor in use, at the baud generator
  input  logic              tx_idle,       // the transmitter's state machine in IDLE
  input  logic              rx_idle,       // the receiver's state machine in IDLE
  input  logic              tx_pop,
  input  logic              rx_push,
  input  logic [9:0]        rx_push_data,
  input  logic [$clog2(DEPTH):0] tx_lvl,   // DUT TX FIFO level: covers only
  input  logic [$clog2(DEPTH):0] rx_lvl,   // DUT RX FIFO level: covers only
  // the bench's run: strobe_run in run A (the strobes are the cycle model's stimulus, which may pop an empty FIFO,
  // D-102); the line configuration in run C
  input  logic              strobe_run,
  input  logic              lc_on,
  input  int unsigned       lc_bit,        // cycles per bit: 16 x BAUDDIV.DIV
  input  logic              lc_par_en,
  input  logic              lc_par_odd,
  input  logic              lc_stop2
);
  int unsigned n_chk = 0, n_err = 0;
  // SVA_ONLY (make mutants, plant "sva"): the procedural checks count but report no failure, so a twin is seen to fire
  // the concurrent SVA of assertions/ alone (conventions rule 18)
`ifdef SVA_ONLY
  localparam bit PROC_ON = 1'b0;
`else
  localparam bit PROC_ON = 1'b1;
`endif
  string       err_row[$];        // each row with a failure, and its count, printed whole by report() (queues:
  int unsigned err_n[$];          // Icarus 13.0 has no string-keyed associative array)
  function automatic void row_fail(input string row);
    foreach (err_row[i]) if (err_row[i] == row) begin err_n[i] = err_n[i] + 1; return; end
    err_row.push_back(row);
    err_n.push_back(1);
  endfunction
`define R_CHECK(ROW, COND, MSG) \
  begin \
    n_chk = n_chk + 1; \
    if (!(COND) && PROC_ON) begin \
      n_err = n_err + 1; \
      row_fail(ROW); \
      if (n_err <= 30) $display("FAIL %0t %s: [D%0d] %s", $time, ROW, DEPTH, MSG); \
    end \
  end

  // ---- register map (rdl/gen/uart_regs_pkg.sv) --------------------------------------------------------------------
  localparam int R_TX = 0, R_RX = 1, R_ST = 2, R_CTRL = 3, R_BAUD = 4, R_EN = 5, R_INT = 6, R_VER = 7, R_NONE = 8;
  localparam logic [31:0] VER_EXP = uart_regs_pkg::VERSION_ID_RST << uart_regs_pkg::VERSION_ID_LSB
                                  | 32'($clog2(DEPTH)) << uart_regs_pkg::VERSION_DEPTH_LOG2_LSB
                                  | uart_regs_pkg::VERSION_MAJOR_RST << uart_regs_pkg::VERSION_MAJOR_LSB
                                  | uart_regs_pkg::VERSION_MINOR_RST << uart_regs_pkg::VERSION_MINOR_LSB;

  function automatic int reg_of(input logic [ADDR_W-1:0] a);
    if (a == ADDR_W'(uart_regs_pkg::TXDATA_OFF))     return R_TX;
    if (a == ADDR_W'(uart_regs_pkg::RXDATA_OFF))     return R_RX;
    if (a == ADDR_W'(uart_regs_pkg::STATUS_OFF))     return R_ST;
    if (a == ADDR_W'(uart_regs_pkg::CTRL_OFF))       return R_CTRL;
    if (a == ADDR_W'(uart_regs_pkg::BAUDDIV_OFF))    return R_BAUD;
    if (a == ADDR_W'(uart_regs_pkg::INT_EN_OFF))     return R_EN;
    if (a == ADDR_W'(uart_regs_pkg::INT_STATUS_OFF)) return R_INT;
    if (a == ADDR_W'(uart_regs_pkg::VERSION_OFF))    return R_VER;
    return R_NONE;
  endfunction

  function automatic logic [31:0] rmask(input int r);   // the named bits of a register (REQ-IF-013)
    case (r)
      R_RX:   return uart_regs_pkg::RXDATA_MASK;
      R_ST:   return uart_regs_pkg::STATUS_MASK;
      R_CTRL: return uart_regs_pkg::CTRL_MASK;
      R_BAUD: return uart_regs_pkg::BAUDDIV_MASK;
      R_EN:   return uart_regs_pkg::INT_EN_MASK;
      R_INT:  return uart_regs_pkg::INT_STATUS_MASK;
      R_VER:  return uart_regs_pkg::VERSION_MASK;
      default: return 32'h0;
    endcase
  endfunction

  // the 12 legal offset and direction pairs: reads 0 to 6 (RXDATA to VERSION), writes 7 to 11 (TXDATA, CTRL,
  // BAUDDIV, INT_EN, INT_STATUS); -1 for a direction the map refuses
  function automatic int pair_of(input logic w, input int r);
    if (!w) return (r >= R_RX && r <= R_VER) ? r - 1 : -1;
    case (r)
      R_TX: return 7;  R_CTRL: return 8;  R_BAUD: return 9;  R_EN: return 10;  R_INT: return 11;
      default: return -1;
    endcase
  endfunction

  // the legal decode of REQ-IF-009, from the pins
  function automatic logic legal_of(input logic w, input int r, input logic [31:0] d);
    logic [8:0] thr;
    thr = d[uart_regs_pkg::CTRL_RX_THR_LSB +: 9];
    if (pair_of(w, r) < 0) return 1'b0;
    if (w && r == R_BAUD && d[15:0] == 16'h0) return 1'b0;
    if (w && r == R_CTRL && (thr == 9'd0 || 32'(thr) > DEPTH || d[uart_regs_pkg::CTRL_LOOPBACK_LSB])) return 1'b0;
    return 1'b1;
  endfunction

  // ---- reference model ----------------------------------------------------------------------------------------------
  logic [9:0]  rxq[$];          // expected RX FIFO entries
  logic [7:0]  txq[$];          // accepted TX bytes not yet seen on uart_tx
  int unsigned tx_m = 0;        // model TX level
  logic [31:0] m_ctrl = uart_regs_pkg::CTRL_RST, m_baud = uart_regs_pkg::BAUDDIV_RST, m_en = 32'h0;
  logic [7:3]  m_sticky = '0;
  logic [7:0]  last_rd = '0;    // the byte the previous RXDATA read with the level above 0 returned
  bit          last_v = 0;
  // RX line monitor against the push strobe (REQ-IF-005): bytes from each side wait for the other
  logic [7:0]  mon_rx[$], str_rx[$];
  // BAUDDIV (REQ-FUNC-004 to -006) and the RX timeout count (REQ-FUNC-019)
  bit          m_pend = 0;
  logic [15:0] m_div = 16'(uart_regs_pkg::BAUDDIV_RST);
  int unsigned m_tmo = 0;
  // TX frame tracker (REQ-FUNC-008, -009, -012, -013, -015)
  logic [7:0]  tq[$];           // accepted TX bytes not yet popped
  bit          tf_on = 0;       // a frame is in flight
  int unsigned tf_nt = 0;       // ticks counted since the pop cycle
  int unsigned tf_nb = 0;       // bits in the frame
  logic [11:0] tf_bits = '0;    // the frame's bits, start bit first
  bit          tf_par = 0;      // the frame has a parity bit
  bit          tf_en = 0;       // TX_EN cleared since the pop (the frame still finishes, REQ-FUNC-009)
  bit          tf_fmt = 0;      // a format field written since the pop (applies from the next frame, REQ-FUNC-012)
  // REQ-FUNC-004: a frame of 0x55 at 8N1 that starts in a load cycle, timed by the checker's own cycle count
  int unsigned ccyc = 0;        // cycles since reset
  bit          lt_on = 0;
  int unsigned lt_n = 0, lt_last = 0, lt_bit = 0;
  logic        lt_prev = 1'b1;

  // ---- covers -------------------------------------------------------------------------------------------------------
  int unsigned c1_txfull = 0, c1_rxempty = 0, c1_rxfull = 0;
  int unsigned c2_bin[4], c2_fullpop = 0;                    // bins 0, 1..D-2, D-1, D
  int unsigned c3_nopush = 0, c3_push_then = 0, c3_after_nz = 0;
  int unsigned c4_lvl[DEPTH+1], c4_fullpush = 0, c4_emptypush = 0;
  int unsigned c6_lvl[DEPTH+1], c6_l2push = 0;
  int unsigned c7_lvl[DEPTH], c7_pop = 0;
  int unsigned c8_kind[3];                                   // no register, PADDR[1:0] not 0, TXDATA
  int unsigned c9_pair[12], c9_baud1 = 0, c9_thr1 = 0, c9_thrd = 0;
  int unsigned c11_pair[2][12];                              // [TX_OVF clear, set][pair]
  int unsigned c12_idle = 0, c12_setup[12], c12_b2b = 0;
  int unsigned c13_wr[4], c13_errbits = 0, c13_ver = 0;      // CTRL, BAUDDIV, INT_EN, INT_STATUS
  int unsigned n_frames_tx = 0, n_frames_rx = 0;
  int unsigned f1_w1c[8][3], f1_meet[8];                     // [bit][write 1 set, write 0 set, write 1 clear]
  int unsigned f2_drain = 0;
  int unsigned f3_err[4];                                    // FE only, PE only, both, clean after an error
  int unsigned f4_wr[4], f4_two = 0, f4_ldpop = 0, f4_brk = 0;  // write in TX frame, RX frame, both, both idle
  int unsigned f5_rd[4];                                     // before any write, held, after the load, after a 0
  int unsigned f6_rd[5];                                     // held in a frame, in a load cycle, after, after a 0, no write
  int unsigned f7_alone[8], f7_off[8], f7_thr[2], f7_two = 0;
  int unsigned f8_fill = 0, f8_clr = 0;
  int unsigned f9_clr[4];                                    // pop cycle, data bit with a 0 to come, parity, last stop
  int unsigned f13_irq = 0;
  int unsigned f13[5];                                       // empty, bytes left, write in the end cycle, last pop, TX_EN 0
  int unsigned f17_rd[5];                                    // TX full, TX D-1, TX empty, RX full, RX empty
  int unsigned f18_rd[3];                                    // empty mid-frame, empty idle, bytes waiting TX_EN 0
  int unsigned f19_rd[4];                                    // each live bit, a write of 1 then a read with all low
  int unsigned f23_ver = 0;

  // cover bookkeeping across cycles
  bit          tag_head = 0;    // the head entry was pushed beside an empty read (REQ-IF-003)
  int          rd6_lvl = -1;    // level of the last RXDATA read, waiting for the next read (REQ-IF-006)
  bit          l2_push = 0;     // a read at level 2 was followed by a push (REQ-IF-006)
  int          rb_pair = -1;    // a pair under REQ-IF-011's state, waiting for a read-back
  bit          rb_ovf = 0;
  int          unn_reg = -1;    // a write with unnamed bits set, waiting for a read of that register (REQ-IF-013)
  bit          prev_done = 0;
  int          w1c_pend[8];     // a W1C case per bit, waiting for the next INT_STATUS read (-1: none)
  int unsigned fp_left = 0;     // REQ-FUNC-002: reads left until the byte pushed beside a full read
  bit          fp_push = 0;     // a push came during that drain
  bit          rd_err = 0;      // the previous RXDATA read returned an entry with an error bit
  bit          f8_arm = 0, baud_any = 0;
  bit          meet_pend[8];   // a set met its W1C clear: counted at the next INT_STATUS read (REQ-FUNC-001)
  bit          baud_wr = 0, baud_zero = 0, ver_wr = 0, live_w1 = 0;
  int unsigned m_prev2 = 0;     // masked irq sources in the previous cycle (REQ-FUNC-007)

  // the model's expectations for the cycle, set at its falling edge from the state as the cycle starts and read by the
  // concurrent SVA of assertions/row_sva_func_a.svh at the next rising edge (proposal 4, 2026-12-07)
  bit          x_ok = 0;        // out of reset
  bit          x_trk = 0;       // the TX frame tracker is on (not run A)
  logic [7:0]  x_int = '0, x_en = '0;
  logic [5:0]  x_st = '0;
  logic [31:0] x_baud = '0;
  logic [15:0] x_div = '0;
  bit          x_txen = 0, x_tfon = 0, x_tfbit = 1, x_tfen = 0, x_tffmt = 0, x_fp = 0;
  int unsigned x_rxlvl = 0;
  logic [9:0]  x_head = '0;

  function automatic int unsigned tmo_lim(input logic [31:0] c);   // four character times in ticks (D-061)
    return (c[uart_regs_pkg::CTRL_PARITY_EN_LSB] && c[uart_regs_pkg::CTRL_STOP2_LSB]) ? 768
         : (c[uart_regs_pkg::CTRL_PARITY_EN_LSB] || c[uart_regs_pkg::CTRL_STOP2_LSB]) ? 704 : 640;
  endfunction

  function automatic bit rxq_has(input logic [7:0] b);   // for the bench's stimulus (REQ-FUNC-002's unique byte)
    foreach (rxq[i]) if (8'(rxq[i]) == b) return 1'b1;
    return 1'b0;
  endfunction

  function automatic int unsigned ones(input logic [7:0] v);
    int unsigned n = 0;
    for (int i = 0; i < 8; i++) n += int'(v[i]);
    return n;
  endfunction

  always @(negedge pclk) begin : cycle
    int          r, p, lvl, tlvl, thr, bi;
    logic        acc, done, legal, rd_rx, wr_tx, keep, ovr, ovf0, ld, tx_en_m, tf_end, done_ev, en_clr, fmt_chg;
    logic [9:0]  head;
    logic [7:0]  nxt, msk;
    logic [7:3]  sets;        // TX_DONE, PE, FE, RX_OVR, TX_OVF set this cycle
    logic [7:3]  clr;
    int          dt, dr;       // DUT TX and RX FIFO levels (covers only)
    logic [31:0] exp, st_exp, int_exp;
    string       row;
    if (presetn !== 1'b1) begin
      rxq.delete(); txq.delete(); mon_rx.delete(); str_rx.delete(); tq.delete();
      tx_m = 0; m_ctrl = uart_regs_pkg::CTRL_RST; m_baud = uart_regs_pkg::BAUDDIV_RST; m_en = 32'h0;
      m_sticky = '0; last_v = 0; tag_head = 0; rd6_lvl = -1; l2_push = 0; rb_pair = -1; unn_reg = -1;
      prev_done = 0; m_pend = 0; m_div = 16'(uart_regs_pkg::BAUDDIV_RST); m_tmo = 0; tf_on = 0; lt_on = 0;
      ccyc = 0; fp_left = 0; rd_err = 0; baud_wr = 0; baud_zero = 0; baud_any = 0; f8_arm = 0; ver_wr = 0; live_w1 = 0; m_prev2 = 0;
      foreach (w1c_pend[i]) begin w1c_pend[i] = -1; meet_pend[i] = 0; end
      x_ok = 0;
    end else begin
      acc   = psel && penable;
      done  = acc && pready;
      r     = reg_of(paddr);
      p     = pair_of(pwrite, r);
      legal = legal_of(pwrite, r, pwdata);
      lvl   = rxq.size();
      tlvl  = int'(tx_m);
      ovf0  = m_sticky[3];      // TX_OVF as the cycle starts
      dt    = int'(tx_lvl);
      dr    = int'(rx_lvl);
      rd_rx = done && !pwrite && r == R_RX;
      wr_tx = done && pwrite && r == R_TX;
      thr   = int'(m_ctrl[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]);
      tx_en_m = m_ctrl[uart_regs_pkg::CTRL_TX_EN_LSB];
      ld    = m_pend && tx_idle && rx_idle;                 // the load cycle (D-081)
      // the registers as the cycle starts (the model of REQ-FUNC-001, -006, -017 to -019)
      int_exp = 32'({m_sticky, m_tmo >= tmo_lim(m_ctrl) && lvl > 0, lvl >= thr, tlvl == 0});
      st_exp  = 32'({m_pend, tlvl == 0 && tx_idle, lvl == DEPTH, lvl == 0, tlvl == DEPTH, tlvl == 0});
      msk     = int_exp[7:0] & m_en[7:0];
      x_ok = 1; x_trk = !strobe_run; x_int = int_exp[7:0]; x_en = m_en[7:0]; x_st = st_exp[5:0]; x_baud = m_baud;
      x_div = m_div; x_txen = tx_en_m; x_tfon = tf_on; x_tfbit = tf_on ? tf_bits[int'(tf_nt / 16)] : 1'b1;
      x_tfen = tf_en; x_tffmt = tf_fmt; x_fp = fp_left > 0; x_rxlvl = lvl; x_head = (lvl > 0) ? rxq[0] : 10'h0;

      // REQ-FUNC-007: irq is the OR of the eight sources, each masked by its INT_EN bit
      `R_CHECK("REQ-FUNC-007", irq === |msk, $sformatf("irq %b, sources %b, INT_EN %b", irq, int_exp[7:0], m_en[7:0]))
      // REQ-FUNC-004: the divisor in use is the held value from the cycle after each load cycle, and changes at no other
      `R_CHECK("REQ-FUNC-004", div_use === m_div, $sformatf("divisor in use %0d, model %0d (held %0d, pending %b)",
               div_use, m_div, m_baud[15:0], m_pend))

      // REQ-IF-001: PREADY in every Access cycle
      if (acc) `R_CHECK("REQ-IF-001", pready === 1'b1, $sformatf("PREADY %b in an Access cycle (paddr %h)", pready, paddr))
      if (done) begin
        // REQ-IF-002, -004, -009: a legal transfer completes with PSLVERR low
        if (legal)
          `R_CHECK((wr_tx ? "REQ-IF-002" : rd_rx ? "REQ-IF-004" : "REQ-IF-009"), pslverr === 1'b0,
                   $sformatf("PSLVERR %b on a legal %s of %h", pslverr, pwrite ? "write" : "read", paddr))
        // REQ-IF-008: an errored read returns 0
        if (!pwrite && pslverr === 1'b1)
          `R_CHECK("REQ-IF-008", prdata === 32'h0, $sformatf("errored read of %h returned %h", paddr, prdata))
        // REQ-IF-013: unnamed bits read 0
        if (!pwrite && pslverr === 1'b0)
          `R_CHECK("REQ-IF-013", (prdata & ~rmask(r)) === 32'h0,
                   $sformatf("read of %h returned %h, unnamed bits %h", paddr, prdata, prdata & ~rmask(r)))
        // REQ-IF-011: read-back of every readable register but RXDATA, every named bit
        if (!pwrite && legal && r != R_RX) begin
          case (r)
            R_ST:   exp = st_exp;
            R_CTRL: exp = m_ctrl;
            R_BAUD: exp = m_baud;
            R_EN:   exp = m_en;
            R_INT:  exp = int_exp;
            default: exp = VER_EXP;
          endcase
          `R_CHECK("REQ-IF-011", prdata === exp, $sformatf("read-back of %h: %h, model %h", paddr, prdata, exp))
          // the same bits under the rows that own them
          if (r == R_ST) begin
            `R_CHECK("REQ-FUNC-017", prdata[3:0] === st_exp[3:0], $sformatf("STATUS[3:0] %b, model %b (RX level %0d, TX level %0d)",
                     prdata[3:0], st_exp[3:0], lvl, tlvl))
            `R_CHECK("REQ-FUNC-018", prdata[4] === st_exp[4], $sformatf("STATUS.TX_IDLE %b, model %b (TX level %0d, IDLE %b)",
                     prdata[4], st_exp[4], tlvl, tx_idle))
            `R_CHECK("REQ-FUNC-006", prdata[5] === st_exp[5], $sformatf("STATUS.BAUD_PEND %b, model %b", prdata[5], st_exp[5]))
          end
          if (r == R_INT) begin
            `R_CHECK("REQ-FUNC-019", prdata[2:0] === int_exp[2:0], $sformatf("INT_STATUS[2:0] %b, model %b (timeout count %0d)",
                     prdata[2:0], int_exp[2:0], m_tmo))
            `R_CHECK("REQ-FUNC-001", prdata[7:3] === int_exp[7:3], $sformatf("INT_STATUS[7:3] %b, model %b", prdata[7:3], int_exp[7:3]))
            `R_CHECK("REQ-FUNC-013", prdata[7] === int_exp[7], $sformatf("INT_STATUS.TX_DONE %b, model %b", prdata[7], int_exp[7]))
          end
          if (r == R_BAUD)
            `R_CHECK("REQ-FUNC-005", prdata === m_baud, $sformatf("BAUDDIV read %h, last legal write %h (in use %0d)",
                     prdata, m_baud, m_div))
          if (r == R_VER) `R_CHECK("REQ-FUNC-023", prdata === VER_EXP, $sformatf("VERSION %h, expected %h", prdata, VER_EXP))
        end
      end

      // RX: REQ-IF-003, -005, -006, REQ-FUNC-002, -003
      if (rd_rx) begin
        if (lvl == 0) begin
          `R_CHECK("REQ-IF-003", prdata === 32'h0, $sformatf("empty RXDATA read returned %h", prdata))
          if (!rx_push) c3_nopush++;
          if (last_v && last_rd != 8'h0) c3_after_nz++;
          if (rx_push) c4_emptypush++;
        end else begin
          head = rxq[0];
          nxt  = (lvl >= 2) ? 8'(rxq[1]) : 8'h0;      // a cast, not a select: Icarus 13.0 selects no bits of an element
          row  = (fp_left > 0) ? "REQ-FUNC-002" : "REQ-IF-005";
          if (prdata[7:0] === head[7:0]) `R_CHECK(row, 1'b1, "")
          else if (fp_left == 0 && ((lvl >= 2 && prdata[7:0] === nxt) || (last_v && prdata[7:0] === last_rd)))
            `R_CHECK("REQ-IF-006", 1'b0, $sformatf("RXDATA read at level %0d returned %h: the next entry %h or the previous byte %h (pop count)",
                     lvl, prdata[7:0], nxt, last_rd))
          else `R_CHECK(row, 1'b0, $sformatf("RXDATA read at level %0d returned %h, head %h", lvl, prdata[7:0], head[7:0]))
          `R_CHECK("REQ-FUNC-003", prdata[9:8] === head[9:8], $sformatf("RXDATA read of %h: error bits %b, pushed %b",
                   head[7:0], prdata[9:8], head[9:8]))
          if (tag_head) begin c3_push_then++; tag_head = 0; end
          if (head[9:8] == 2'b11) c13_errbits++;
          if (lvl >= 2 && head[9:8] != 2'b00) f3_err[int'(head[9:8]) - 1]++;
          if (lvl >= 2 && head[9:8] == 2'b00 && rd_err) f3_err[3]++;
          rd_err = (head[9:8] != 2'b00);
          if (lvl == DEPTH && rx_push) c4_fullpush++;
          last_rd = prdata[7:0]; last_v = 1;
          void'(rxq.pop_front());
        end
        if (fp_left > 0) begin
          fp_left--;
          if (fp_left == 0 && !fp_push && lvl == 1) f2_drain++;
        end
        c4_lvl[dr]++;
        if (rd6_lvl >= 3) c6_lvl[rd6_lvl]++;
        if (rd6_lvl == 2 && l2_push && lvl > 0) c6_l2push++;
        rd6_lvl = lvl; l2_push = 0;
      end
      ovr  = rx_push && lvl == DEPTH && !rd_rx;
      keep = rx_push && !ovr;
      if (rx_push && fp_left > 0) fp_push = 1;
      if (keep) begin
        // REQ-FUNC-002: a push beside a read at full, nonzero and unlike every entry: the next DEPTH reads drain to it
        if (rd_rx && lvl == DEPTH && rx_push_data[7:0] != 8'h0) begin
          fp_left = DEPTH; fp_push = 0;
          foreach (rxq[i]) if (8'(rxq[i]) == rx_push_data[7:0]) fp_left = 0;   // a cast (Icarus 13.0)
        end
        rxq.push_back(rx_push_data);
        if (rd_rx && lvl == 0) tag_head = 1;
        if (rd6_lvl == 2) l2_push = 1;
      end
      if (rx_push && lc_on) str_rx.push_back(rx_push_data[7:0]);

      // TX: REQ-IF-007
      if (tx_pop && !strobe_run) `R_CHECK("REQ-IF-007", tlvl > 0, $sformatf("shifter pop at model TX level 0 (DUT level %0d)", dt))
      if (wr_tx) begin
        c2_bin[(dt == 0) ? 0 : (dt < int'(DEPTH) - 1) ? 1 : (dt == DEPTH - 1) ? 2 : 3]++;
        if (dt == DEPTH) c1_txfull++;
        if (dt == DEPTH && tx_pop) c2_fullpop++;
        if (tlvl < DEPTH) begin
          txq.push_back(pwdata[7:0]);
          tq.push_back(pwdata[7:0]);
          c7_lvl[tlvl]++;
          if (tlvl == DEPTH - 1 && tx_pop) c7_pop++;
          if (tlvl == DEPTH - 1 && !tx_en_m && !strobe_run) f8_arm = 1;   // the TX FIFO filled with TX_EN 0
        end
      end

      // the TX frame tracker (REQ-FUNC-008, -009, -012, -013, -015)
      en_clr  = done && legal && pwrite && r == R_CTRL && tx_en_m && !pwdata[uart_regs_pkg::CTRL_TX_EN_LSB];
      fmt_chg = done && legal && pwrite && r == R_CTRL
                && ((pwdata ^ m_ctrl) & (uart_regs_pkg::CTRL_PARITY_EN_MSK | uart_regs_pkg::CTRL_PARITY_ODD_MSK
                                         | uart_regs_pkg::CTRL_STOP2_MSK)) != 0;
      tf_end  = 1'b0;
      done_ev = 1'b0;
      row = tf_en ? "REQ-FUNC-009" : tf_fmt ? "REQ-FUNC-012" : "REQ-FUNC-015";
      if (!strobe_run) begin
        if (tf_on) begin
          bi = int'(tf_nt / 16);
          `R_CHECK(row, uart_tx === tf_bits[bi], $sformatf("uart_tx %b in bit %0d of %0d of the frame %b (tick %0d)",
                   uart_tx, bi, tf_nb, tf_bits, tf_nt))
          if (en_clr) begin
            if (bi >= 1 && bi <= 8 && (tf_bits[8:1] >> bi) != (8'hFF >> bi)) f9_clr[1]++;   // a data bit, a 0 to come
            if (tf_par && bi == 9) f9_clr[2]++;                                                // the parity bit
            if (bi == int'(tf_nb) - 1 && tlvl > 0) f9_clr[3]++;                              // the last stop bit
          end
          if (en_clr) tf_en = 1;
          if (fmt_chg) tf_fmt = 1;
          if (tick) begin
            tf_nt++;
            if (tf_nt == 16 * tf_nb) tf_end = 1'b1;
          end
        end else begin
          `R_CHECK((!tx_en_m && !tx_pop) ? "REQ-FUNC-008" : "REQ-FUNC-015", uart_tx === 1'b1,
                   $sformatf("uart_tx %b with no frame in flight (TX_EN %b)", uart_tx, tx_en_m))
        end
        if (tf_end) begin                                   // the frame's last cycle (D-020)
          done_ev = (tlvl == 0);
          if (tlvl == 0) f13[0]++; else f13[1]++;
          if (tlvl == 0 && wr_tx) f13[2]++;
          if (tlvl == 0 && tf_en) f13[4]++;
          if (tlvl == 0 && m_en[7:0] == 8'h80) f13_irq++;
          tf_on = 0;
        end
        if (tx_pop) begin
          `R_CHECK((tf_fmt && !tf_en) ? "REQ-FUNC-012" : "REQ-FUNC-009", !tf_on, "shifter pop while a frame is in flight")
          `R_CHECK("REQ-FUNC-015", tick === 1'b1, "shifter pop in a cycle with no baud tick")
          `R_CHECK("REQ-FUNC-008", tx_en_m === 1'b1, "shifter pop with TX_EN 0")
          if (tlvl == 1) f13[3]++;
          if (tlvl == 1 && f8_arm && !wr_tx) begin f8_fill++; f8_arm = 0; end   // the last filled byte leaves (in order: the tracker)
          if (en_clr) f9_clr[0]++;
          tf_on  = 1; tf_nt = 0; tf_en = en_clr; tf_fmt = fmt_chg;
          tf_nb  = 10 + int'(m_ctrl[uart_regs_pkg::CTRL_PARITY_EN_LSB]) + int'(m_ctrl[uart_regs_pkg::CTRL_STOP2_LSB]);
          nxt    = (tq.size() > 0) ? tq[0] : 8'h0;
          tf_par = m_ctrl[uart_regs_pkg::CTRL_PARITY_EN_LSB];
          if (tf_par) tf_bits = {2'b11, (^nxt) ^ m_ctrl[uart_regs_pkg::CTRL_PARITY_ODD_LSB], nxt, 1'b0};
          else        tf_bits = {3'b111, nxt, 1'b0};             // stop bits above the data (a second one unused at 8N1)
          // REQ-FUNC-004: a frame of 0x55 at 8N1 that starts in a load cycle
          if (ld && nxt == 8'h55 && tf_nb == 10) begin
            lt_on = 1; lt_n = 0; lt_last = ccyc; lt_bit = 16 * int'(m_baud[15:0]); f4_ldpop++;
          end
        end
      end
      if (tx_pop && tq.size() > 0) void'(tq.pop_front());
      // the checker's own timing of that frame: the start bit from the cycle after the pop, then each interval between
      // uart_tx transitions 16 times the held value, to the stop bit's rising edge
      if (lt_on && uart_tx !== lt_prev) begin
        `R_CHECK("REQ-FUNC-004", ccyc - lt_last == ((lt_n == 0) ? 1 : lt_bit),
                 $sformatf("0x55 frame from a load cycle: transition %0d after %0d cycles, expected %0d", lt_n, ccyc - lt_last,
                           (lt_n == 0) ? 1 : lt_bit))
        lt_last = ccyc; lt_n++;
        if (lt_n == 10) lt_on = 0;
      end
      lt_prev = uart_tx;
      tx_m = tx_m + ((wr_tx && tlvl < DEPTH) ? 1 : 0) - ((tx_pop && tlvl > 0) ? 1 : 0);

      // registers: the clears of an INT_STATUS write, then the sets of the cycle (a set wins, D-042, D-049)
      sets = {done_ev, keep && rx_push_data[9], keep && rx_push_data[8], ovr, wr_tx && tlvl == DEPTH};
      clr  = (done && legal && pwrite && r == R_INT) ? pwdata[7:3] : 5'b0;
      if (done && legal && pwrite && r == R_INT)
        for (int i = 3; i < 8; i++) begin
          w1c_pend[i] = pwdata[i] ? (m_sticky[i] ? 0 : 2) : (m_sticky[i] ? 1 : -1);
          meet_pend[i] = pwdata[i] && sets[i];
        end
      m_sticky = (m_sticky & ~clr) | sets;
      // BAUDDIV: the load cycle moves the held value into use; a write in it stays held (the last write wins)
      if (ld) m_div = m_baud[15:0];
      if (done && legal && pwrite && r == R_BAUD) m_pend = 1;
      else if (ld) m_pend = 0;
      if ((wr_tx && tx_en_m) || en_clr) f8_arm = 0;        // a write with TX_EN 1, or TX_EN cleared: not the cell's
                                                           // fill, enable and drain (FAF-01)
      if (done && legal && pwrite) begin
        if (r == R_CTRL) m_ctrl = pwdata & uart_regs_pkg::CTRL_MASK;
        if (r == R_BAUD) m_baud = {16'h0, pwdata[15:0]};
        if (r == R_EN)   m_en   = {24'h0, pwdata[7:0]};
      end
      // the RX timeout count: a push strobe or a completing RXDATA read restarts it; each tick adds one
      if (rx_push || rd_rx) m_tmo = 0;
      else if (tick && m_tmo < 100000) m_tmo++;

      // covers of the FUNC rows (DUT-observed: completed reads, the pins and the strobes)
      if (done && !pwrite && legal && r == R_INT) begin
        for (int i = 3; i < 8; i++) if (w1c_pend[i] >= 0) begin f1_w1c[i][w1c_pend[i]]++; w1c_pend[i] = -1; end
        for (int i = 3; i < 8; i++) if (meet_pend[i]) begin f1_meet[i]++; meet_pend[i] = 0; end   // the read that follows
        for (int i = 0; i < 3; i++) if (int_exp[i]) f19_rd[i]++;
        if (live_w1 && int_exp[2:0] == 3'b000) f19_rd[3]++;
        live_w1 = 0;
      end
      if (done && legal && pwrite && r == R_INT && pwdata[2:0] == 3'b111 && int_exp[2:0] == 3'b000) live_w1 = 1;
      if (done && !pwrite && legal && r == R_ST) begin
        if (tlvl == DEPTH) f17_rd[0]++;
        if (tlvl == DEPTH - 1) f17_rd[1]++;
        if (tlvl == 0) f17_rd[2]++;
        if (lvl == DEPTH) f17_rd[3]++;
        if (lvl == 0) f17_rd[4]++;
        if (tlvl == 0 && !tx_idle) f18_rd[0]++;
        if (tlvl == 0 && tx_idle) f18_rd[1]++;
        if (tlvl > 0 && tx_idle && !tx_en_m) f18_rd[2]++;
        if (m_pend && !ld && !(tx_idle && rx_idle)) f6_rd[0]++;
        if (ld) f6_rd[1]++;
        if (!m_pend && baud_wr && !baud_zero) f6_rd[2]++;
        if (!m_pend && baud_zero) f6_rd[3]++;
        if (!baud_any) f6_rd[4]++;
      end
      if (done && !pwrite && legal && r == R_BAUD) begin
        if (!baud_any) f5_rd[0]++;
        if (m_pend && m_baud[15:0] != div_use) f5_rd[1]++;
        if (!m_pend && baud_wr && !baud_zero) f5_rd[2]++;
        if (baud_zero) f5_rd[3]++;
      end
      if (done && pwrite && r == R_BAUD) begin
        if (legal) begin
          if (!tx_idle && rx_idle) f4_wr[0]++;
          if (tx_idle && !rx_idle) f4_wr[1]++;
          if (!tx_idle && !rx_idle) f4_wr[2]++;
          if (tx_idle && rx_idle) f4_wr[3]++;
          if (m_pend && !ld) f4_two++;
          baud_wr = 1;
        end
        baud_zero = !legal;
        baud_any = 1;
      end
      if (ld && uart_rx === 1'b0 && rx_idle) f4_brk++;
      if (done && pwrite && r == R_VER) ver_wr = 1;
      if (done && !pwrite && legal && r == R_VER && ver_wr) f23_ver++;
      if (en_clr && tlvl > 0 && !strobe_run) f8_clr++;
      for (int i = 0; i < 8; i++) begin
        if (irq && msk == (8'h1 << i)) f7_alone[i]++;
        if (int_exp[i] && !m_en[i]) f7_off[i]++;
      end
      if (m_en[1] && thr >= 1 && lvl == thr) f7_thr[0]++;
      if (m_en[1] && thr >= 1 && lvl == thr - 1) f7_thr[1]++;
      if (m_prev2 >= 2 && ones(msk) == 1 && irq) f7_two++;
      m_prev2 = ones(msk);
      ccyc++;

      // covers of the pins and the DUT levels
      if (done && dr == 0) c1_rxempty++;
      if (done && dr == DEPTH) c1_rxfull++;
      if (done && !pwrite && pslverr === 1'b1 && m_ctrl != 0 && m_baud != 0 && m_en != 0 && tlvl > 0 && lvl > 0
          && m_sticky[3]) begin
        if (r == R_TX) c8_kind[2]++;
        else if (paddr[1:0] != 2'b00) c8_kind[1]++;
        else if (r == R_NONE) c8_kind[0]++;
      end
      if (done && legal) begin
        c9_pair[p]++;
        if (pwrite && r == R_BAUD && pwdata[15:0] == 16'd1) c9_baud1++;
        if (pwrite && r == R_CTRL && pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9] == 9'd1) c9_thr1++;
        if (pwrite && r == R_CTRL && 32'(pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]) == DEPTH) c9_thrd++;
      end
      if (done) begin
        if (rb_pair >= 0 && legal && !pwrite && r != R_RX) c11_pair[rb_ovf][rb_pair]++;
        rb_pair = (legal && tlvl > 0 && tlvl < DEPTH && lvl > 0) ? p : -1;
        rb_ovf  = ovf0;                   // TX_OVF as the pair starts
        if (unn_reg >= 0 && !pwrite && r == unn_reg && legal) begin
          c13_wr[(r == R_CTRL) ? 0 : (r == R_BAUD) ? 1 : (r == R_EN) ? 2 : 3]++;
          unn_reg = -1;
        end
        if (legal && pwrite && (r == R_CTRL || r == R_BAUD || r == R_EN || r == R_INT) && (pwdata & ~rmask(r)) != 0)
          unn_reg = r;
        if (legal && !pwrite && r == R_VER) c13_ver++;
      end
      if (!psel && dt == DEPTH && !m_sticky[3]) c12_idle++;
      if (psel && !penable && p >= 0 && legal_of(pwrite, r, pwdata)
          && (r != R_RX || lvl > 0) && (r != R_TX || tlvl < DEPTH)) c12_setup[p]++;
      if (prev_done && psel && !penable) c12_b2b++;
      prev_done = done;

      // REQ-IF-005: the strobe's bytes against the RX line monitor's, in order
      while (mon_rx.size() > 0 && str_rx.size() > 0) begin
        `R_CHECK("REQ-IF-005", mon_rx[0] === str_rx[0],
                 $sformatf("receiver pushed %h, the line carried %h", str_rx[0], mon_rx[0]))
        void'(mon_rx.pop_front()); void'(str_rx.pop_front());
      end
    end
  end

  // ---- line monitors (run C): one frame from the pin alone, sampled at the middle of each bit -----------------------
  task automatic frame(input bit tx_side, output logic [7:0] b);
    logic par;
    repeat (lc_bit / 2) @(posedge pclk);                  // the middle of the start bit
    for (int i = 0; i < 8; i++) begin
      repeat (lc_bit) @(posedge pclk);
      b[i] = tx_side ? uart_tx : uart_rx;
    end
    par = ^b ^ lc_par_odd;
    if (lc_par_en) begin
      repeat (lc_bit) @(posedge pclk);
      if (tx_side) `R_CHECK("REQ-IF-007", uart_tx === par, $sformatf("frame %h: parity bit %b, expected %b", b, uart_tx, par))
    end
    repeat (lc_bit) @(posedge pclk);
    if (tx_side) `R_CHECK("REQ-IF-007", uart_tx === 1'b1, $sformatf("frame %h: stop bit 0", b))
    if (lc_stop2) begin
      repeat (lc_bit) @(posedge pclk);
      if (tx_side) `R_CHECK("REQ-IF-007", uart_tx === 1'b1, $sformatf("frame %h: second stop bit 0", b))
    end
  endtask

  initial begin : mon_tx
    logic [7:0] b;
    forever begin
      @(posedge pclk);
      if (lc_on && presetn && uart_tx === 1'b0) begin
        frame(1'b1, b);
        n_frames_tx++;
        if (txq.size() == 0) `R_CHECK("REQ-IF-007", 1'b0, $sformatf("frame %h on uart_tx with no byte written", b))
        else begin
          `R_CHECK("REQ-IF-007", b === txq[0], $sformatf("frame %h on uart_tx, written %h", b, txq[0]))
          void'(txq.pop_front());
        end
        wait (uart_tx === 1'b1 || !lc_on);
      end
    end
  end

  initial begin : mon_rx_line
    logic [7:0] b;
    forever begin
      @(posedge pclk);
      if (lc_on && presetn && uart_rx === 1'b0) begin
        frame(1'b0, b);
        n_frames_rx++;
        mon_rx.push_back(b);
        wait (uart_rx === 1'b1 || !lc_on);
      end
    end
  end

  // ---- end of run C: REQ-IF-007's drain check --------------------------------------------------------------------
  task drain_check();
    int unsigned budget;
    budget = (DEPTH + 2) * 13 * lc_bit;                   // DEPTH frames of at most 12 bits, and margin
    while (tx_m != 0 && budget != 0) begin @(posedge pclk); budget--; end
    `R_CHECK("REQ-IF-007", tx_m == 0, $sformatf("model TX level %0d after the drain time", tx_m))
    repeat (13 * lc_bit) @(posedge pclk);                 // one more frame time: nothing more may appear
    `R_CHECK("REQ-IF-007", txq.size() == 0 && uart_tx === 1'b1,
             $sformatf("%0d written bytes never sent (uart_tx %b)", txq.size(), uart_tx))
    `R_CHECK("REQ-IF-005", mon_rx.size() == 0 && str_rx.size() == 0,
             $sformatf("unmatched RX bytes: %0d on the line, %0d pushed", mon_rx.size(), str_rx.size()))
  endtask

  // ---- report ------------------------------------------------------------------------------------------------------
  task automatic cov(input string row, input string name, input int unsigned n);
    $display("COVER %-12s D%-3d %-52s %0d", row, DEPTH, name, n);
    n_chk++;
    if (n == 0) begin
      n_err++;
      $display("FAIL %0t scenario not reached: %s D%0d %s", $time, row, DEPTH, name);
    end
  endtask
  int unsigned sb[0:256];                                 // the bins of one cover group, filled by report()
  task automatic cov_bins(input string row, input string name, input int unsigned lo, input int unsigned hi);
    int unsigned k = 0;
    string miss = "";
    for (int unsigned i = lo; i <= hi; i++) if (sb[i] != 0) k++; else miss = {miss, $sformatf(" %0d", i)};
    if (miss != "") miss = {" missing:", miss};
    $display("COVER %-12s D%-3d %-52s %0d of %0d%s", row, DEPTH, name, k, hi - lo + 1, miss);
    n_chk++;
    if (k != hi - lo + 1) begin
      n_err++;
      $display("FAIL %0t scenario not reached: %s D%0d %s:%s", $time, row, DEPTH, name, miss);
    end
  endtask

  task automatic report();
    foreach (err_row[k]) $display("FAIL %0t %s: [D%0d] %0d failed checks of this row in all", $time, err_row[k], DEPTH, err_n[k]);
    cov("REQ-IF-001", "TXDATA write, TX FIFO full", c1_txfull);
    cov("REQ-IF-001", "transfer, RX FIFO empty", c1_rxempty);
    cov("REQ-IF-001", "transfer, RX FIFO full", c1_rxfull);
    for (int i = 0; i < $size(c2_bin); i++) sb[i] = c2_bin[i];
    cov_bins("REQ-IF-002", "TXDATA write at TX level 0, mid, D-1, D", 0, 3);
    cov("REQ-IF-002", "TXDATA write, TX full, shifter pop", c2_fullpop);
    cov("REQ-IF-003", "empty read, no push", c3_nopush);
    cov("REQ-IF-003", "empty read with a push, then that byte read", c3_push_then);
    cov("REQ-IF-003", "empty read after a nonzero pop", c3_after_nz);
    for (int i = 0; i < $size(c4_lvl); i++) sb[i] = c4_lvl[i];
    cov_bins("REQ-IF-004", "RXDATA read at RX level 0 to D", 0, DEPTH);
    cov("REQ-IF-004", "RXDATA read, RX full, push", c4_fullpush);
    cov("REQ-IF-004", "RXDATA read, RX empty, push", c4_emptypush);
    cov_bins("REQ-IF-005", "RXDATA read at RX level 1 to D", 1, DEPTH);
    cov("REQ-IF-005", "RXDATA read, RX full, push", c4_fullpush);
    for (int i = 0; i < $size(c6_lvl); i++) sb[i] = c6_lvl[i];
    cov_bins("REQ-IF-006", "read at model level 3 to D, then a read", 3, DEPTH);
    cov("REQ-IF-006", "read at level 2, a push, then a read", c6_l2push);
    cov("REQ-IF-006", "RXDATA read, RX full, push", c4_fullpush);
    for (int i = 0; i < $size(c7_lvl); i++) sb[i] = c7_lvl[i];
    cov_bins("REQ-IF-007", "TXDATA write at model level 0 to D-1", 0, DEPTH - 1);
    cov("REQ-IF-007", "TXDATA write at D-1, shifter pop", c7_pop);
    for (int i = 0; i < $size(c8_kind); i++) sb[i] = c8_kind[i];
    cov_bins("REQ-IF-008", "errored read: no register, PADDR[1:0], TXDATA", 0, 2);
    for (int i = 0; i < $size(c9_pair); i++) sb[i] = c9_pair[i];
    cov_bins("REQ-IF-009", "legal offset and direction pairs", 0, 11);
    cov("REQ-IF-009", "BAUDDIV write of 1", c9_baud1);
    cov("REQ-IF-009", "CTRL write, RX_THR 1", c9_thr1);
    cov("REQ-IF-009", "CTRL write, RX_THR DEPTH", c9_thrd);
    for (int i = 0; i < 12; i++) sb[i] = c11_pair[0][i];
    cov_bins("REQ-IF-011", "pair then read-back, TX_OVF clear", 0, 11);
    for (int i = 0; i < 12; i++) sb[i] = c11_pair[1][i];
    cov_bins("REQ-IF-011", "pair then read-back, TX_OVF set", 0, 11);
    cov("REQ-IF-012", "idle cycle, TX full, TX_OVF clear", c12_idle);
    for (int i = 0; i < 12; i++) sb[i] = c12_setup[i];
    cov_bins("REQ-IF-012", "Setup cycle of each legal pair", 0, 11);
    cov("REQ-IF-012", "transfers back to back", c12_b2b);
    for (int i = 0; i < $size(c13_wr); i++) sb[i] = c13_wr[i];
    cov_bins("REQ-IF-013", "unnamed bits written, then read: CTRL BAUD EN INT", 0, 3);
    cov("REQ-IF-013", "RXDATA read of a byte with FE and PE", c13_errbits);
    cov("REQ-IF-013", "VERSION read", c13_ver);
    for (int b = 3; b < 8; b++) begin
      for (int i = 0; i < 3; i++) sb[i] = f1_w1c[b][i];
      cov_bins("REQ-FUNC-001", $sformatf("INT_STATUS[%0d]: write 1 set, 0 set, 1 clear; read", b), 0, 2);
    end
    for (int b = 4; b < 8; b++) cov("REQ-FUNC-001", $sformatf("INT_STATUS[%0d] set in its W1C clear cycle, then read", b), f1_meet[b]);
    cov("REQ-FUNC-002", "read at full beside a push, then DEPTH reads to it", f2_drain);
    for (int i = 0; i < 4; i++) sb[i] = f3_err[i];
    cov_bins("REQ-FUNC-003", "read with entries behind: FE, PE, both, clean after", 0, 3);
    for (int i = 0; i < 4; i++) sb[i] = f4_wr[i];
    cov_bins("REQ-FUNC-004", "BAUDDIV write: TX frame, RX frame, both, idle", 0, 3);
    cov("REQ-FUNC-004", "BAUDDIV write while one is held", f4_two);
    cov("REQ-FUNC-004", "0x55 8N1 frame popped in a load cycle", f4_ldpop);
    cov("REQ-FUNC-004", "load cycle during a break on uart_rx", f4_brk);
    for (int i = 0; i < 4; i++) sb[i] = f5_rd[i];
    cov_bins("REQ-FUNC-005", "BAUDDIV read: reset, held, loaded, after a 0", 0, 3);
    for (int i = 0; i < 5; i++) sb[i] = f6_rd[i];
    cov_bins("REQ-FUNC-006", "STATUS read: held, load cycle, loaded, after 0, none", 0, 4);
    for (int i = 0; i < 8; i++) sb[i] = f7_alone[i];
    cov_bins("REQ-FUNC-007", "irq raised by each source alone", 0, 7);
    for (int i = 0; i < 8; i++) sb[i] = f7_off[i];
    cov_bins("REQ-FUNC-007", "each source active with its INT_EN bit 0", 0, 7);
    for (int i = 0; i < 2; i++) sb[i] = f7_thr[i];
    cov_bins("REQ-FUNC-007", "RX level at RX_THR, at RX_THR - 1", 0, 1);
    cov("REQ-FUNC-007", "two sources, one cleared, irq stays high", f7_two);
    cov("REQ-FUNC-008", "filled with TX_EN 0, enabled, all sent", f8_fill);
    cov("REQ-FUNC-008", "TX_EN cleared with bytes in the TX FIFO", f8_clr);
    for (int i = 0; i < 4; i++) sb[i] = f9_clr[i];
    cov_bins("REQ-FUNC-009", "TX_EN cleared: pop cycle, data, parity, last stop", 0, 3);
    for (int i = 0; i < 5; i++) sb[i] = f13[i];
    cov_bins("REQ-FUNC-013", "end empty, end bytes left, write at end, last pop, TX_EN 0", 0, 4);
    cov("REQ-FUNC-013", "TX_DONE set with INT_EN 0x80 (irq marks the cycle)", f13_irq);
    for (int i = 0; i < 5; i++) sb[i] = f17_rd[i];
    cov_bins("REQ-FUNC-017", "STATUS read: TX full, TX D-1, TX empty, RX full, RX empty", 0, 4);
    for (int i = 0; i < 3; i++) sb[i] = f18_rd[i];
    cov_bins("REQ-FUNC-018", "STATUS read: empty mid-frame, empty idle, waiting TX_EN 0", 0, 2);
    for (int i = 0; i < 4; i++) sb[i] = f19_rd[i];
    cov_bins("REQ-FUNC-019", "INT_STATUS read: each live bit, after a write of 1", 0, 3);
    cov("REQ-FUNC-023", "VERSION read after a write to VERSION", f23_ver);
    cov("line", "frames decoded on uart_tx", n_frames_tx);
    cov("line", "frames decoded on uart_rx", n_frames_rx);
  endtask
`undef R_CHECK
`ifdef VERILATOR
`include "row_sva_func_a.svh"
`endif

endmodule
