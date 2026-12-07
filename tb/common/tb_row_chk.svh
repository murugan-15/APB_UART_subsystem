// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_row_chk: the row checkers of D-094 for the whole block, written from the verify cells of docs/spec.md, not from
// the cycle model or the RTL. Instantiated in each replay bench (tb_apb_uart_bench.svh); its ports are the block's
// pins and the strobes the cells name, by hierarchical reference (D-105): the shifter's pop (D-038), the receiver's
// push and its entry (D-037), and the DUT FIFO levels, which feed covers only, never a check.
// Every check is made at the falling edge, on the cycle's inputs and the state before the cycle's rising edge; a
// failure prints "FAIL <time> <row>: ..." with the row whose cell names the check. The reference model:
//   RX: an expected queue of entries {PE, FE, byte}; its length is the model RX level of REQ-IF-003: a push seen at
//       the push strobe is appended unless it meets the level at DEPTH with no completing RXDATA read in its cycle
//       (an overrun, D-039); a completing RXDATA read with the level above 0 pops the front (the pop is taken before
//       a push of the same cycle, D-036).
//   TX: the model TX level of REQ-IF-007 counts each completing TXDATA write with the level below DEPTH up and each
//       shifter pop down; the written bytes wait in a queue for the line monitor on uart_tx.
//   Registers (REQ-IF-011): CTRL, BAUDDIV and INT_EN as the map stores a legal write (D-071), INT_STATUS's sticky
//       bits TX_OVF, RX_OVR, FE and PE (a set wins over a clear of the same cycle, D-042).
// Read-back compares leave out the bits other rows own, because they need state no pin shows: STATUS.TX_IDLE (the
// transmitter's state machine, REQ-FUNC-018), STATUS.BAUD_PEND (the load waits for both state machines, REQ-FUNC-004
// to -006), INT_STATUS.RX_TIMEOUT (REQ-TIM-001, -002) and INT_STATUS.TX_DONE (REQ-FUNC-013).
// Line monitors (lc_on, run C only): the bench fixes the bit time and the frame format while frames are in flight;
// each monitor decodes a frame from its pin alone. In runs A and B the line is the model's (run B's uart_tx is
// compared cycle by cycle with the model by the bench).
// Covers count DUT-observed events (AGENTS.md section 8); report() prints them and fails a cover at 0 hits.
// Rows with their whole sim cell here: REQ-IF-001 to -009, -011 to -013 (REQ-IF-010 has no sim method).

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
  // strobes (D-105)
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
`define R_CHECK(ROW, COND, MSG) \
  begin \
    n_chk = n_chk + 1; \
    if (!(COND)) begin \
      n_err = n_err + 1; \
      if (n_err <= 30) $display("FAIL %0t %s: [D%0d] %s", $time, ROW, DEPTH, MSG); \
    end \
  end

  // ---- register map (rdl/gen/uart_regs_pkg.sv) --------------------------------------------------------------------
  localparam int R_TX = 0, R_RX = 1, R_ST = 2, R_CTRL = 3, R_BAUD = 4, R_EN = 5, R_INT = 6, R_VER = 7, R_NONE = 8;
  localparam logic [31:0] VER_EXP = uart_regs_pkg::VERSION_ID_RST << uart_regs_pkg::VERSION_ID_LSB
                                  | 32'($clog2(DEPTH)) << uart_regs_pkg::VERSION_DEPTH_LOG2_LSB
                                  | uart_regs_pkg::VERSION_MAJOR_RST << uart_regs_pkg::VERSION_MAJOR_LSB
                                  | uart_regs_pkg::VERSION_MINOR_RST << uart_regs_pkg::VERSION_MINOR_LSB;
  // the bits of STATUS and INT_STATUS that REQ-IF-011 compares (the others: see the header)
  localparam logic [31:0] ST_CMP  = uart_regs_pkg::STATUS_MASK & ~uart_regs_pkg::STATUS_TX_IDLE_MSK
                                  & ~uart_regs_pkg::STATUS_BAUD_PEND_MSK;
  localparam logic [31:0] INT_CMP = uart_regs_pkg::INT_STATUS_MASK & ~uart_regs_pkg::INT_STATUS_RX_TIMEOUT_MSK
                                  & ~uart_regs_pkg::INT_STATUS_TX_DONE_MSK;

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

  // cover bookkeeping across cycles
  bit          tag_head = 0;    // the head entry was pushed beside an empty read (REQ-IF-003)
  int          rd6_lvl = -1;    // level of the last RXDATA read, waiting for the next read (REQ-IF-006)
  bit          l2_push = 0;     // a read at level 2 was followed by a push (REQ-IF-006)
  int          rb_pair = -1;    // a pair under REQ-IF-011's state, waiting for a read-back
  bit          rb_ovf = 0;
  int          unn_reg = -1;    // a write with unnamed bits set, waiting for a read of that register (REQ-IF-013)
  bit          prev_done = 0;

  always @(negedge pclk) begin : cycle
    int          r, p, lvl, tlvl;
    logic        acc, done, legal, rd_rx, wr_tx, keep, ovr, ovf0;
    logic [9:0]  head;
    logic [7:0]  nxt;
    logic [6:3]  sets;        // PE, FE, RX_OVR, TX_OVF set this cycle
    logic [7:3]  clr;
    int          dt, dr;       // DUT TX and RX FIFO levels (covers only)
    logic [31:0] exp;
    if (presetn !== 1'b1) begin
      rxq.delete(); txq.delete(); mon_rx.delete(); str_rx.delete();
      tx_m = 0; m_ctrl = uart_regs_pkg::CTRL_RST; m_baud = uart_regs_pkg::BAUDDIV_RST; m_en = 32'h0;
      m_sticky = '0; last_v = 0; tag_head = 0; rd6_lvl = -1; l2_push = 0; rb_pair = -1; unn_reg = -1;
      prev_done = 0;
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
        // REQ-IF-011: read-back of every readable register but RXDATA
        if (!pwrite && legal && r != R_RX) begin
          case (r)
            R_ST:   exp = 32'({lvl == DEPTH, lvl == 0, tlvl == DEPTH, tlvl == 0});
            R_CTRL: exp = m_ctrl;
            R_BAUD: exp = m_baud;
            R_EN:   exp = m_en;
            R_INT:  exp = 32'({m_sticky, 1'b0, lvl >= int'(m_ctrl[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]), tlvl == 0});
            default: exp = VER_EXP;
          endcase
          `R_CHECK("REQ-IF-011", ((prdata ^ exp) & ((r == R_ST) ? ST_CMP : (r == R_INT) ? INT_CMP : 32'hFFFF_FFFF)) == 0,
                   $sformatf("read-back of %h: %h, model %h", paddr, prdata, exp))
        end
      end

      // RX: REQ-IF-003, -005, -006
      if (rd_rx) begin
        if (lvl == 0) begin
          `R_CHECK("REQ-IF-003", prdata === 32'h0, $sformatf("empty RXDATA read returned %h", prdata))
          if (!rx_push) c3_nopush++;
          if (last_v && last_rd != 8'h0) c3_after_nz++;
          if (rx_push) c4_emptypush++;
        end else begin
          head = rxq[0];
          nxt  = (lvl >= 2) ? 8'(rxq[1]) : 8'h0;      // a cast, not a select: Icarus 13.0 selects no bits of an element
          if (prdata[7:0] === head[7:0]) `R_CHECK("REQ-IF-005", 1'b1, "")
          else if ((lvl >= 2 && prdata[7:0] === nxt) || (last_v && prdata[7:0] === last_rd))
            `R_CHECK("REQ-IF-006", 1'b0, $sformatf("RXDATA read at level %0d returned %h: the next entry %h or the previous byte %h (pop count)",
                     lvl, prdata[7:0], nxt, last_rd))
          else `R_CHECK("REQ-IF-005", 1'b0, $sformatf("RXDATA read at level %0d returned %h, head %h", lvl, prdata[7:0], head[7:0]))
          if (tag_head) begin c3_push_then++; tag_head = 0; end
          if (head[9:8] == 2'b11) c13_errbits++;
          if (lvl == DEPTH && rx_push) c4_fullpush++;
          last_rd = prdata[7:0]; last_v = 1;
          void'(rxq.pop_front());
        end
        c4_lvl[dr]++;
        if (rd6_lvl >= 3) c6_lvl[rd6_lvl]++;
        if (rd6_lvl == 2 && l2_push && lvl > 0) c6_l2push++;
        rd6_lvl = lvl; l2_push = 0;
      end
      ovr  = rx_push && lvl == DEPTH && !rd_rx;
      keep = rx_push && !ovr;
      if (keep) begin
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
          c7_lvl[tlvl]++;
          if (tlvl == DEPTH - 1 && tx_pop) c7_pop++;
        end
      end
      tx_m = tx_m + ((wr_tx && tlvl < DEPTH) ? 1 : 0) - ((tx_pop && tlvl > 0) ? 1 : 0);

      // registers: sticky sets beside the clears of an INT_STATUS write (a set wins, D-042)
      sets = {keep && rx_push_data[9], keep && rx_push_data[8], ovr, wr_tx && tlvl == DEPTH};
      clr  = (done && legal && pwrite && r == R_INT) ? pwdata[7:3] : 5'b0;
      m_sticky = (m_sticky & ~clr) | {1'b0, sets};
      if (done && legal && pwrite) begin
        if (r == R_CTRL) m_ctrl = pwdata & uart_regs_pkg::CTRL_MASK;
        if (r == R_BAUD) m_baud = {16'h0, pwdata[15:0]};
        if (r == R_EN)   m_en   = {24'h0, pwdata[7:0]};
      end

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
    cov("line", "frames decoded on uart_tx", n_frames_tx);
    cov("line", "frames decoded on uart_rx", n_frames_rx);
  endtask
`undef R_CHECK
endmodule
