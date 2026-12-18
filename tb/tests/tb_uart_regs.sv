// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_uart_regs: directed test of uart_regs at DEPTH 4, 16 and 256 side by side (one bench per DEPTH, each with its own
// clock, xorshift stream and FIFO and engine models; the register map from rdl/gen/uart_regs_pkg.sv, D-108).
// Rows at block level: REQ-IF-001 to -013, REQ-FUNC-001, -004 to -007, -013 (TX_DONE set), -017 to -019, -023,
// REQ-ERR-001, -002, -004 to -010, -013 to -016, REQ-RST-001 (registers), REQ-PAR-001 (DEPTH_LOG2).
// The bench drives APB3 transfers (Setup, then Access; random idle gaps; every offset, misaligned offsets, an offset
// with a high paddr bit set, the window above the map; ADDR_W 5, 12 and 32, D-079; PENABLE with PSEL low, another
// slave's Access cycle, D-032) and plays the FIFOs and engines at the ports: a TX FIFO
// (a queue: tx_full, tx_empty; tx_push stores, a random transmitter pop removes), an RX FIFO (a queue: rx_rdata 0
// when empty, rx_level, rx_full; rx_rd pops; a random receiver push is stored when not full or beside a pop), and
// random tx_idle, rx_idle, tx_done, rx_tmo_hit and rx_push with its error bits. All inputs change 1 ns after a rising
// edge. The reference takes every field position from rdl/gen/uart_regs_pkg.sv (M156-01). Covers count what the DUT
// showed: a sticky event when a later INT_STATUS read shows it, irq high, tx_push 0, rx_rd 1 (M156-08). One check, written from the rows and decisions, not from the RTL:
//   reference   per cycle, at the falling edge, every output from the state as the cycle starts and the inputs:
//               PSLVERR causes (D-027, D-030, D-033, D-044, D-048, D-057, D-079, D-104), pready 1 (D-028), prdata
//               (0 unless a read completes without error; STATUS order of D-071; INT_STATUS live [2:0], D-047,
//               D-048; VERSION with log2(DEPTH), D-104), the TX push gated by full as the cycle starts (D-029), the
//               RX read strobe, irq (D-046), the CTRL fields and the divisor in use (D-081); then the state update:
//               W1C with a set winning (D-042, D-043), TX_OVF, RX_OVR for a dropped push only, FE and PE for a stored
//               one (D-036, D-039, D-063), TX_DONE, the BAUDDIV pending register and load (D-045, D-081).
//   reset       out of reset every readable register reads its REQ-RST-001 value; a reset asserted between edges sets
//               the CTRL fields, the divisor and irq to their reset values at once (D-001, D-093).
// Must fail with each regs_* mutant of tb/mutants/mutants.txt.
`timescale 1ns / 1ps
`default_nettype none

module tb_uart_regs;
`define TB_TIMEOUT_NS 64'd200_000_000
`include "tb_check.svh"
  import uart_regs_pkg::*;

  localparam int unsigned NB = 3;
  localparam int unsigned CYCLES = 150000;   // random cycles per bench
  bit bench_done[NB];

  for (genvar g = 0; g < NB; g++) begin : g_bench
    localparam int unsigned DEPTH = (g == 0) ? 4 : (g == 1) ? 16 : 256;
    localparam int unsigned LVL_W = $clog2(DEPTH) + 1;
    localparam int unsigned AW = (g == 0) ? 5 : (g == 1) ? 12 : 32;   // D-079: both ends and the default

    logic clk = 1'b0, rst_n = 1'b0;
    always #5 clk = ~clk;

    logic             psel = 1'b0, penable = 1'b0, pwrite = 1'b0;
    logic [AW-1:0]    paddr = '0;
    logic [31:0]      pwdata = '0;
    logic [31:0]      prdata;
    logic             pready, pslverr, tx_en, rx_en, parity_en, parity_odd, stop2, tx_push, rx_rd, irq;
    logic [15:0]      div;
    logic [16:0]      ctrl_value;
    logic [7:0]       tx_wdata;
    logic             tx_full = 1'b0, tx_empty = 1'b1, rx_empty = 1'b1, rx_full = 1'b0;
    logic [9:0]       rx_rdata = '0;
    logic [LVL_W-1:0] rx_level = '0;
    logic             tx_idle = 1'b1, tx_done = 1'b0, rx_idle = 1'b1, rx_push = 1'b0, rx_tmo_hit = 1'b0;
    logic [1:0]       rx_push_err = '0;
    logic [7:0]       rx_push_byte = '0;
    logic             tx_pop = 1'b0;           // the transmitter model's pop of the TX FIFO this cycle

    uart_regs #(.DEPTH(DEPTH), .ADDR_W(AW)) u_dut (
      .clk(clk), .rst_n(rst_n), .psel(psel), .penable(penable), .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata),
      .prdata(prdata), .pready(pready), .pslverr(pslverr), .tx_en(tx_en), .rx_en(rx_en), .parity_en(parity_en),
      .parity_odd(parity_odd), .stop2(stop2), .div(div), .ctrl_value(ctrl_value),
      .baud_apply_done(1'b0), .tx_push(tx_push), .tx_wdata(tx_wdata), .tx_full(tx_full),
      .tx_empty(tx_empty), .rx_rd(rx_rd), .rx_rdata(rx_rdata), .rx_empty(rx_empty), .rx_full(rx_full),
      .rx_level(rx_level), .tx_idle(tx_idle), .tx_done(tx_done), .rx_idle(rx_idle), .rx_push(rx_push),
      .rx_push_err(rx_push_err), .event_rxovr(1'b0), .event_fe(1'b0), .event_pe(1'b0),
      .rx_tmo_hit(rx_tmo_hit), .irq(irq)
    );

    // ---- FIFO models (queues at module scope: Icarus 13.0, p29) ----
    logic [7:0] txq[$];
    logic [9:0] rxq[$];
    // The flags follow the queues; set after every queue change (a continuous assign on a queue: not on Icarus).
    function automatic void flags();
      tx_full  = (txq.size() == DEPTH);
      tx_empty = (txq.size() == 0);
      rx_full  = (rxq.size() == DEPTH);
      rx_empty = (rxq.size() == 0);
      rx_level = LVL_W'(rxq.size());
      rx_rdata = (rxq.size() == 0) ? 10'h0 : rxq[0];
    endfunction

    // ---- per-bench random stream ----
    int unsigned st = 32'h9E3779B9 + g;
    function automatic int unsigned rnd();
      st = st ^ (st << 13); st = st ^ (st >> 17); st = st ^ (st << 5);
      return st;
    endfunction

    // INT_STATUS's sticky bits, from the map (the RTL writes [7:3] by hand: the reference takes the package, M156-01)
    localparam logic [7:0] STICKY = 8'(INT_STATUS_TX_OVF_MSK | INT_STATUS_RX_OVR_MSK | INT_STATUS_FE_MSK
                                       | INT_STATUS_PE_MSK | INT_STATUS_TX_DONE_MSK);

    // ---- reference state, from the rows ----
    logic [31:0] r_ctrl, r_inten;
    logic [15:0] r_baud, r_div;
    logic        r_pend;
    logic [7:0]  r_sticky;                    // INT_STATUS bits [7:3] in place; [2:0] 0

    function automatic logic [31:0] version_exp();
      return (VERSION_ID_RST << VERSION_ID_LSB) | (32'($clog2(DEPTH)) << VERSION_DEPTH_LOG2_LSB)
           | (VERSION_MAJOR_RST << VERSION_MAJOR_LSB) | (VERSION_MINOR_RST << VERSION_MINOR_LSB);
    endfunction

    task automatic ref_reset();
      r_ctrl = CTRL_RST; r_inten = INT_EN_RST; r_baud = BAUDDIV_RST[15:0]; r_div = BAUDDIV_RST[15:0];
      r_pend = 1'b0; r_sticky = INT_STATUS_RST[7:0] & STICKY;
    endtask

    // ---- coverage counters ----
    int unsigned n_err[12];     // 0 unmapped, 1 misaligned, 2 high paddr bit, 3 wr RXDATA, 4 wr STATUS, 5 wr VERSION,
                                // 6 rd TXDATA, 7 BAUDDIV 0, 8 RX_THR 0, 9 RX_THR above DEPTH, 10 LOOPBACK 1, 11 RX_THR DEPTH ok
    int unsigned n_rd[8], n_wr[8];
    int unsigned n_ovf_pop = 0, n_keep_full = 0, n_w1c = 0, n_setwin = 0;
    int unsigned n_irq[8], n_ld = 0, n_ld_wr = 0, n_pend_rd1 = 0, n_ld_wait = 0, n_tmo_empty = 0, n_rx_empty_rd = 0;
    int unsigned n_thr_eq = 0, n_rst_mid = 0, n_other = 0, n_seen_set[8];
    logic [7:0]  pm_set = '0, pm_win = '0, pm_clr = '0;   // sticky events waiting for a read that shows them

    // ---- the per-cycle reference: called at the falling edge, before the inputs change ----
    task automatic check_cycle();
      logic        done, err, rd_ok, wr_ok, keep, sel_ok;
      logic [7:0]  off;
      logic [31:0] base;
      logic [31:0] e_prdata, live, status, is_read;
      logic [8:0]  thr;
      logic [7:0]  sets, clr;
      logic        e_push, e_rd, e_irq, ld;
      done = psel && penable;
      base = 32'(paddr);
      off = base[7:0];
      sel_ok = (base <= 32'(VERSION_OFF)) && (base[1:0] == 2'b00);           // every paddr bit decoded (D-079)
      thr = pwdata[CTRL_RX_THR_LSB +: 9];
      if (pwrite)
        err = !sel_ok || off == RXDATA_OFF || off == STATUS_OFF || off == VERSION_OFF
           || (off == BAUDDIV_OFF && pwdata[15:0] == 16'h0)
           || (off == CTRL_OFF && (thr == 0 || 32'(thr) > DEPTH || pwdata[CTRL_LOOPBACK_LSB]));
      else
        err = !sel_ok || off == TXDATA_OFF;
      rd_ok = done && !pwrite && !err;
      wr_ok = done && pwrite && !err;
      live = '0;
      live[INT_STATUS_TX_EMPTY_LSB]   = tx_empty;
      live[INT_STATUS_RX_THR_LSB]     = 32'(rxq.size()) >= 32'(r_ctrl[CTRL_RX_THR_LSB +: 9]);
      live[INT_STATUS_RX_TIMEOUT_LSB] = rx_tmo_hit && !rx_empty;
      status = '0;
      status[STATUS_TX_EMPTY_LSB]  = tx_empty;
      status[STATUS_TX_FULL_LSB]   = tx_full;
      status[STATUS_RX_EMPTY_LSB]  = rx_empty;
      status[STATUS_RX_FULL_LSB]   = rx_full;
      status[STATUS_TX_IDLE_LSB]   = tx_empty && tx_idle;
      status[STATUS_BAUD_PEND_LSB] = r_pend;
      is_read = 32'(r_sticky) | live;
      e_prdata = '0;
      if (rd_ok)
        case (off)
          RXDATA_OFF:     e_prdata = 32'(rx_rdata);
          STATUS_OFF:     e_prdata = status;
          CTRL_OFF:       e_prdata = r_ctrl;
          BAUDDIV_OFF:    e_prdata = 32'(r_baud);
          INT_EN_OFF:     e_prdata = r_inten;
          INT_STATUS_OFF: e_prdata = is_read;
          VERSION_OFF:    e_prdata = version_exp();
          default:        e_prdata = '0;
        endcase
      e_push = wr_ok && off == TXDATA_OFF && !tx_full;
      e_rd   = rd_ok && off == RXDATA_OFF;
      e_irq  = |(is_read[7:0] & r_inten[7:0]);
      `TB_CHECK(pready === 1'b1, $sformatf("[D%0d] pready %b", DEPTH, pready))
      `TB_CHECK(pslverr === (done && err), $sformatf("[D%0d] pslverr %b, expected %b (paddr %h pwrite %b pwdata %h)",
                DEPTH, pslverr, done && err, paddr, pwrite, pwdata))
      `TB_CHECK(prdata === e_prdata, $sformatf("[D%0d] prdata %h, expected %h (paddr %h)", DEPTH, prdata, e_prdata, paddr))
      `TB_CHECK(tx_push === e_push, $sformatf("[D%0d] tx_push %b, expected %b", DEPTH, tx_push, e_push))
      if (e_push) `TB_CHECK(tx_wdata === pwdata[7:0], $sformatf("[D%0d] tx_wdata %h, pwdata %h", DEPTH, tx_wdata, pwdata))
      `TB_CHECK(rx_rd === e_rd, $sformatf("[D%0d] rx_rd %b, expected %b", DEPTH, rx_rd, e_rd))
      `TB_CHECK(irq === e_irq, $sformatf("[D%0d] irq %b, expected %b (INT_STATUS %h INT_EN %h)", DEPTH, irq, e_irq,
                is_read, r_inten))
      `TB_CHECK({tx_en, rx_en, parity_en, parity_odd, stop2} === {r_ctrl[CTRL_TX_EN_LSB], r_ctrl[CTRL_RX_EN_LSB],
                r_ctrl[CTRL_PARITY_EN_LSB], r_ctrl[CTRL_PARITY_ODD_LSB], r_ctrl[CTRL_STOP2_LSB]},
                $sformatf("[D%0d] CTRL fields out differ from CTRL %h", DEPTH, r_ctrl))
      `TB_CHECK(div === r_div, $sformatf("[D%0d] div %0d, expected %0d", DEPTH, div, r_div))
      `TB_CHECK(ctrl_value === r_ctrl[16:0],
                $sformatf("[D%0d] CTRL mailbox value %h, expected %h", DEPTH, ctrl_value, r_ctrl[16:0]))
      // covers of this cycle
      if (done && err) begin
        if (!sel_ok) n_err[(base[1:0] != 0 && base < 32'h20) ? 1 : (base >= 32'h100) ? 2 : 0] += 1;
        else if (pwrite && off == RXDATA_OFF) n_err[3] += 1;
        else if (pwrite && off == STATUS_OFF) n_err[4] += 1;
        else if (pwrite && off == VERSION_OFF) n_err[5] += 1;
        else if (!pwrite) n_err[6] += 1;
        else if (off == BAUDDIV_OFF) n_err[7] += 1;
        else if (pwdata[CTRL_LOOPBACK_LSB]) n_err[10] += 1;
        else if (thr == 0) n_err[8] += 1;
        else n_err[9] += 1;
      end
      if (wr_ok && off == CTRL_OFF && 32'(thr) == DEPTH) n_err[11] += 1;
      if (rd_ok) n_rd[off[4:2]] += 1;
      if (wr_ok) n_wr[off[4:2]] += 1;
      if (e_rd && rx_empty) n_rx_empty_rd += 1;
      for (int i = 0; i < 8; i++) if (is_read[i] && r_inten[i] && irq === 1'b1) n_irq[i] += 1;
      if (penable && !psel) n_other += 1;
      // DUT-observed covers (M156-08): a pending event counts when an INT_STATUS read shows it
      if (rd_ok && off == INT_STATUS_OFF) begin
        for (int b = 3; b < 8; b++) begin
          if (pm_set[b] && prdata[b] === 1'b1) begin n_seen_set[b] += 1; pm_set[b] = 1'b0; end
          if (pm_win[b] && prdata[b] === 1'b1) begin n_setwin += 1; pm_win[b] = 1'b0; end
          if (pm_clr[b] && prdata[b] === 1'b0) begin n_w1c += 1; pm_clr[b] = 1'b0; end
        end
      end
      if (rx_tmo_hit && rx_empty && r_inten[2]) n_tmo_empty += 1;
      if (32'(rxq.size()) == 32'(r_ctrl[CTRL_RX_THR_LSB +: 9]) && is_read[1]) n_thr_eq += 1;
      if (rd_ok && off == STATUS_OFF && r_pend && tx_idle && rx_idle) n_pend_rd1 += 1;
      // state update, as at the coming rising edge
      keep = rx_push && (!rx_full || e_rd);
      sets = 8'h0;
      if (wr_ok && off == TXDATA_OFF && tx_full) begin
        sets[INT_STATUS_TX_OVF_LSB] = 1'b1;
        if (tx_pop && tx_push === 1'b0) n_ovf_pop += 1;                   // the DUT refused the push beside a pop
      end
      if (rx_push && !keep) sets[INT_STATUS_RX_OVR_LSB] = 1'b1;
      if (keep && rx_full && rx_rd === 1'b1) n_keep_full += 1;              // the DUT popped beside the kept push
      if (keep && rx_push_err[0]) sets[INT_STATUS_FE_LSB] = 1'b1;
      if (keep && rx_push_err[1]) sets[INT_STATUS_PE_LSB] = 1'b1;
      if (tx_done) sets[INT_STATUS_TX_DONE_LSB] = 1'b1;
      clr = (wr_ok && off == INT_STATUS_OFF) ? (pwdata[7:0] & STICKY) : 8'h0;
      // pending observations: a set waits for a read showing 1, a clear (with no set) for a read showing 0
      pm_set = (pm_set & ~(clr & ~sets)) | (sets & ~r_sticky);
      pm_win = (pm_win & ~(clr & ~sets)) | (clr & sets);
      pm_clr = (pm_clr & ~sets) | (clr & r_sticky & ~sets);
      r_sticky = (r_sticky & ~clr) | sets;
      ld = r_pend && tx_idle && rx_idle;
      if (r_pend && !ld) n_ld_wait += 1;
      if (ld) begin r_div = r_baud; n_ld += 1; end
      if (wr_ok && off == BAUDDIV_OFF) begin
        if (ld) n_ld_wr += 1;
        r_baud = pwdata[15:0]; r_pend = 1'b1;
      end else if (ld) r_pend = 1'b0;
      if (wr_ok && off == CTRL_OFF) r_ctrl = pwdata & CTRL_MASK;
      if (wr_ok && off == INT_EN_OFF) r_inten = pwdata & INT_EN_MASK;
      // the FIFO models at the edge: read before write (D-036)
      if (e_rd && rxq.size() != 0) void'(rxq.pop_front());
      if (keep) rxq.push_back({rx_push_err[1], rx_push_err[0], rx_push_byte});
      if (tx_pop && txq.size() != 0) void'(txq.pop_front());
      if (tx_push && (txq.size() < DEPTH)) txq.push_back(tx_wdata);
    endtask

    // ---- APB driver and the port models; every input changes 1 ns after a rising edge ----
    int unsigned phase = 0;                   // 0 idle, 1 Setup, 2 Access
    bit          slow = 1'b0;                 // the transmitter pops and the receiver pushes rarely

    task automatic new_transfer();
      int unsigned r, k;
      logic [4:0] off;                        // a register offset fits 5 bits (ADDR_W 5)
      r = rnd();
      k = r % 64;
      off = 5'((r >> 8) % 8) << 2;            // a register offset
      if (k == 0)      paddr = AW'(off) | AW'(1 + (r >> 12) % 3);      // misaligned
      else if (k == 1) paddr = (AW > 5) ? AW'(off) | (AW'(1) << (5 + (r >> 12) % (AW - 5)))   // a high paddr bit
                                         : AW'(off) | AW'(1 + (r >> 12) % 3);
      else if (k == 2) paddr = AW'(32'h20 + 4 * ((r >> 14) % 56));        // above the map, below 0x100
      else             paddr = AW'(off);
      pwrite = 1'(rnd());
      r = rnd();
      pwdata = rnd();
      if (paddr == AW'(CTRL_OFF)) begin       // mostly legal CTRL values, with each illegal kind
        pwdata[31:17] = (r % 16 == 0) ? pwdata[31:17] : '0;
        pwdata[CTRL_LOOPBACK_LSB] = (r % 20 == 1);
        case ((r >> 4) % 10)
          0:       pwdata[CTRL_RX_THR_LSB +: 9] = 9'd0;
          1:       pwdata[CTRL_RX_THR_LSB +: 9] = 9'(DEPTH + 1 + (r >> 8) % (511 - DEPTH));   // DEPTH + 1 to 511
          2:       pwdata[CTRL_RX_THR_LSB +: 9] = 9'(DEPTH);
          default: pwdata[CTRL_RX_THR_LSB +: 9] = 9'(1 + (r >> 8) % DEPTH);
        endcase
      end
      if (paddr == AW'(BAUDDIV_OFF) && r % 6 == 0) pwdata[15:0] = 16'h0;
      if (paddr == AW'(INT_EN_OFF) && r % 3 == 0) pwdata = 32'hFF;
      if (paddr == AW'(TXDATA_OFF) && r % 3 != 0) pwrite = 1'b1;            // fill the TX FIFO often
      if (paddr == AW'(RXDATA_OFF) && r % 4 == 0) pwrite = 1'b0;
    endtask

    task automatic drive();
      int unsigned r;
      flags();                                // the FIFO models' flags after the edge's update
      // APB: Setup and Access each one cycle (no wait states)
      case (phase)
        0: if (rnd() % 3 != 0) begin new_transfer(); psel = 1'b1; penable = 1'b0; phase = 1; end
           else begin                         // idle here; one in four, another slave's Access cycle (D-032)
             psel = 1'b0; penable = 1'(rnd() % 4 == 0);
             if (penable) new_transfer();
           end
        1: begin penable = 1'b1; phase = 2; end
        default: begin
          if (rnd() % 2 == 0) begin new_transfer(); psel = 1'b1; penable = 1'b0; phase = 1; end   // back to back
          else begin psel = 1'b0; penable = 1'b0; phase = 0; end                                   // idle
        end
      endcase
      // the ports' models
      r = rnd();
      if (r % 3000 == 7) slow = !slow;        // phases in which the TX FIFO fills and the RX FIFO drains, and back
      tx_pop = slow ? (r % 97 == 0) : (r % 8 == 0);
      if (r % 50 == 1) tx_idle = !tx_idle;
      if (r % 60 == 2) rx_idle = !rx_idle;
      tx_done = (r % 40 == 3);
      if ((r >> 8) % 90 == 4) rx_tmo_hit = !rx_tmo_hit;
      r = rnd();
      rx_push = slow ? (r % 40 == 0) : (r % 6 == 0);
      rx_push_err = 2'((r >> 4) % 8 == 0 ? (r >> 8) : 0);
      rx_push_byte = 8'(r >> 16);
    endtask

    initial begin : run
      int unsigned n;
      logic [31:0] rst_read[8];
      ref_reset();
      flags();
      repeat (3) @(posedge clk);
      // in reset: the outputs that do not depend on APB
      @(negedge clk);
      `TB_CHECK(div === BAUDDIV_RST[15:0] && irq === 1'b0 && {tx_en, rx_en} === 2'b00,
                $sformatf("[D%0d] outputs in reset", DEPTH))
      @(posedge clk); rst_n <= 1'b1;
      @(posedge clk); #1;
      // Out of reset, read every readable register once (REQ-RST-001).
      for (int i = 1; i < 8; i++) begin
        paddr = AW'(i * 4); pwrite = 1'b0; psel = 1'b1; penable = 1'b0;
        @(posedge clk); #1; penable = 1'b1;
        @(negedge clk);
        rst_read[i] = prdata;
        check_cycle();
        @(posedge clk); #1; psel = 1'b0; penable = 1'b0;
        @(negedge clk); check_cycle();
        @(posedge clk); #1;
      end
      `TB_CHECK(rst_read[1] === 32'h0, $sformatf("[D%0d] RXDATA after reset %h", DEPTH, rst_read[1]))
      `TB_CHECK(rst_read[2] === STATUS_RST, $sformatf("[D%0d] STATUS after reset %h, map %h", DEPTH, rst_read[2], STATUS_RST))
      `TB_CHECK(rst_read[3] === CTRL_RST, $sformatf("[D%0d] CTRL after reset %h", DEPTH, rst_read[3]))
      `TB_CHECK(rst_read[4] === BAUDDIV_RST, $sformatf("[D%0d] BAUDDIV after reset %h", DEPTH, rst_read[4]))
      `TB_CHECK(rst_read[5] === INT_EN_RST, $sformatf("[D%0d] INT_EN after reset %h", DEPTH, rst_read[5]))
      `TB_CHECK(rst_read[6] === INT_STATUS_RST, $sformatf("[D%0d] INT_STATUS after reset %h", DEPTH, rst_read[6]))
      `TB_CHECK(rst_read[7] === version_exp(), $sformatf("[D%0d] VERSION %h", DEPTH, rst_read[7]))
      if (DEPTH == 16)
        `TB_CHECK(rst_read[7] === VERSION_RST, $sformatf("VERSION at DEPTH 16 %h, map reset %h", rst_read[7], VERSION_RST))
      // Random cycles, with one reset between edges at the middle.
      for (n = 0; n < CYCLES; n++) begin
        drive();
        @(negedge clk);
        check_cycle();
        @(posedge clk); #1;
        if (n == CYCLES / 2) begin
          #2.5;                                // between edges (BUG-004)
          rst_n = 1'b0;
          #0.1;
          `TB_CHECK(div === BAUDDIV_RST[15:0] && {tx_en, rx_en, parity_en, parity_odd, stop2} === 5'b0,
                    $sformatf("[D%0d] CTRL fields or div not reset at once", DEPTH))
          psel = 1'b0; penable = 1'b0; phase = 0; tx_done = 1'b0; rx_push = 1'b0;
          txq.delete(); rxq.delete(); flags();
          #0.1;
          `TB_CHECK(irq === 1'b0, $sformatf("[D%0d] irq %b in reset with the FIFOs empty", DEPTH, irq))
          if (div === BAUDDIV_RST[15:0] && irq === 1'b0) n_rst_mid += 1;
          ref_reset();
          pm_set = '0; pm_win = '0; pm_clr = '0;
          @(posedge clk); @(posedge clk); rst_n <= 1'b1;
          @(posedge clk); #1;
        end
      end
      bench_done[g] = 1'b1;
    end
  end

  function automatic string nm(input int unsigned i);
    case (i)
      0: nm = "TXDATA"; 1: nm = "RXDATA"; 2: nm = "STATUS"; 3: nm = "CTRL";
      4: nm = "BAUDDIV"; 5: nm = "INT_EN"; 6: nm = "INT_STATUS"; default: nm = "VERSION";
    endcase
  endfunction

  function automatic string errn(input int unsigned i);
    case (i)
      0: errn = "unmapped offset"; 1: errn = "misaligned offset"; 2: errn = "a high paddr bit"; 3: errn = "write RXDATA";
      4: errn = "write STATUS"; 5: errn = "write VERSION"; 6: errn = "read TXDATA"; 7: errn = "BAUDDIV 0";
      8: errn = "RX_THR 0"; 9: errn = "RX_THR above DEPTH"; 10: errn = "LOOPBACK 1";
      default: errn = "(no error) RX_THR equal to DEPTH accepted";
    endcase
  endfunction

  initial begin
    tb_seed_init();
    wait (bench_done[0] && bench_done[1] && bench_done[2]);
    // covers, summed over the three benches unless a DEPTH is named
    begin
      int unsigned s;
      for (int i = 0; i < 12; i++) begin
        s = g_bench[0].n_err[i] + g_bench[1].n_err[i] + g_bench[2].n_err[i];
        tb_cover($sformatf("PSLVERR: %s", errn(i)), s);
      end
      for (int i = 1; i < 8; i++) tb_cover($sformatf("read %s", nm(i)), g_bench[0].n_rd[i] + g_bench[1].n_rd[i] + g_bench[2].n_rd[i]);
      for (int i = 0; i < 8; i++)
        if (i != 1 && i != 2 && i != 7)
          tb_cover($sformatf("write %s", nm(i)), g_bench[0].n_wr[i] + g_bench[1].n_wr[i] + g_bench[2].n_wr[i]);
      for (int i = 0; i < 8; i++)
        tb_cover($sformatf("irq high from INT_STATUS bit %0d", i), g_bench[0].n_irq[i] + g_bench[1].n_irq[i] + g_bench[2].n_irq[i]);
      for (int b = 3; b < 8; b++)
        tb_cover($sformatf("INT_STATUS bit %0d set, then read as 1", b),
                 g_bench[0].n_seen_set[b] + g_bench[1].n_seen_set[b] + g_bench[2].n_seen_set[b]);
      tb_cover("TX_OVF beside a transmitter pop: tx_push 0 (D-029)", g_bench[0].n_ovf_pop + g_bench[1].n_ovf_pop);
      tb_cover("RX push stored beside a read of a full RX FIFO (D-036)", g_bench[0].n_keep_full + g_bench[1].n_keep_full);
      tb_cover("W1C clears a set bit: read as 0", g_bench[0].n_w1c + g_bench[1].n_w1c + g_bench[2].n_w1c);
      tb_cover("W1C and a set of the same bit: read as 1 (the set wins)", g_bench[0].n_setwin + g_bench[1].n_setwin + g_bench[2].n_setwin);
      tb_cover("PENABLE with PSEL low (another slave's Access): no effect", g_bench[0].n_other + g_bench[1].n_other + g_bench[2].n_other);
      tb_cover("BAUDDIV load", g_bench[0].n_ld + g_bench[1].n_ld + g_bench[2].n_ld);
      tb_cover("BAUDDIV pending while a state machine is busy", g_bench[0].n_ld_wait + g_bench[1].n_ld_wait + g_bench[2].n_ld_wait);
      tb_cover("BAUDDIV write in the load cycle stays pending", g_bench[0].n_ld_wr + g_bench[1].n_ld_wr + g_bench[2].n_ld_wr);
      tb_cover("STATUS read in the load cycle: BAUD_PEND 1", g_bench[0].n_pend_rd1 + g_bench[1].n_pend_rd1 + g_bench[2].n_pend_rd1);
      tb_cover("RX timeout hit with the RX FIFO empty: no live bit", g_bench[0].n_tmo_empty + g_bench[1].n_tmo_empty + g_bench[2].n_tmo_empty);
      tb_cover("RXDATA read of an empty RX FIFO", g_bench[0].n_rx_empty_rd + g_bench[1].n_rx_empty_rd + g_bench[2].n_rx_empty_rd);
      tb_cover("RX level equal to RX_THR: live bit 1", g_bench[0].n_thr_eq + g_bench[1].n_thr_eq + g_bench[2].n_thr_eq);
      tb_cover("reset between edges: CTRL fields, div, irq at once", g_bench[0].n_rst_mid + g_bench[1].n_rst_mid + g_bench[2].n_rst_mid);
    end
    tb_finish();
  end

endmodule

`default_nettype wire
