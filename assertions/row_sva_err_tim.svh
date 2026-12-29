// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// row_sva_err_tim: the concurrent SVA that the verify cells of REQ-ERR-001 to -010, -013 to -016 and REQ-TIM-001 to
// -003 name (concurrent SVA, Verilator only: conventions rule 9). Included inside tb_row_chk after row_sva_func_a.svh,
// whose sva_fail and s_rd_* it uses. The PSLVERR properties decode the pins alone, as their cells write them; the others
// read the checker's x_* expectations, set at the falling edge from the state as the cycle starts (row_sva_func_a.svh).
// Each is seen failing on its row's must-fail twin with the procedural checks silenced (make mutants, plant "sva").
// Defining from v0.5 (the assertion method, docs/cut_gaps.md).

  wire s_acc   = psel && penable && pready;
  wire s_un    = s_acc && reg_of(paddr) == R_NONE;
  wire s_wr    = s_acc && pwrite;
  wire [8:0] s_thr = pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9];
  wire s_ctrl  = s_wr && paddr == ADDR_W'(uart_regs_pkg::CTRL_OFF);

  // REQ-ERR-004 to -006, -014 to -016: each errored transfer completes with PSLVERR high
  a_e004: assert property (s_un |-> pslverr)
    else sva_fail("REQ-ERR-004", $sformatf("PSLVERR 0 at %h, an offset with no register", paddr));
  a_e005: assert property (s_wr && (paddr == ADDR_W'(uart_regs_pkg::RXDATA_OFF) || paddr == ADDR_W'(uart_regs_pkg::STATUS_OFF)
                                    || paddr == ADDR_W'(uart_regs_pkg::VERSION_OFF)) |-> pslverr)
    else sva_fail("REQ-ERR-005", $sformatf("PSLVERR 0 on a write to read-only %h", paddr));
  a_e006: assert property (s_acc && !pwrite && paddr == ADDR_W'(uart_regs_pkg::TXDATA_OFF) |-> pslverr)
    else sva_fail("REQ-ERR-006", "PSLVERR 0 on a TXDATA read");
  a_e014: assert property (s_wr && paddr == ADDR_W'(uart_regs_pkg::BAUDDIV_OFF) && pwdata[15:0] == 16'h0 |-> pslverr)
    else sva_fail("REQ-ERR-014", $sformatf("PSLVERR 0 on a BAUDDIV write of %h", pwdata));
  a_e015: assert property (s_ctrl && (s_thr == 9'd0 || 32'(s_thr) > DEPTH) |-> pslverr)
    else sva_fail("REQ-ERR-015", $sformatf("PSLVERR 0 on a CTRL write with RX_THR %0d", s_thr));
  // D-057 was the pre-v1.0 rule. D-083 makes LOOPBACK a legal v1.0 CTRL
  // field; its in-use mux value is deferred, while the register readback is
  // the held written value. Keep a must-fail assertion for the stale error
  // mutant without rejecting the v1.0 contract.
  a_e016: assert property (s_ctrl && pwdata[uart_regs_pkg::CTRL_LOOPBACK_LSB] && s_thr != 9'd0 && 32'(s_thr) <= DEPTH |-> !pslverr)
    else sva_fail("REQ-ERR-016", "PSLVERR 1 on a legal v1.0 CTRL.LOOPBACK write");

  // REQ-ERR-001: after a write at full, until the queue gains a byte, uart_tx and each pop follow the model's queue
  a_e001_bit:  assert property (x_run && x_trk && x_tfon && !x_tfen && !x_tffmt && x_e1 |-> uart_tx == x_tfbit)
    else sva_fail("REQ-ERR-001", $sformatf("uart_tx %b, expected %b (after a write at full)", uart_tx, x_tfbit));
  a_e001_line: assert property (x_run && x_trk && !x_tfon && (x_txen || tx_pop) && x_e1 |-> uart_tx)
    else sva_fail("REQ-ERR-001", "uart_tx 0 with no frame in flight (after a write at full)");
  a_e001_pop:  assert property (x_run && x_trk && x_e1 && tx_pop |-> x_txlvl > 0)
    else sva_fail("REQ-ERR-001", "shifter pop at model TX level 0 (after a write at full)");
  // REQ-ERR-002, -009: the read after a write at full shows TX_OVF; each read shows RX_OVR; irq with only that bit enabled
  a_e002_rd:  assert property (x_run && s_rd_in && x_e2 |-> prdata[3] == x_int[3])
    else sva_fail("REQ-ERR-002", $sformatf("INT_STATUS.TX_OVF %b, model %b", prdata[3], x_int[3]));
  a_e002_irq: assert property (x_run && x_en == 8'h08 |-> irq == x_int[3])
    else sva_fail("REQ-ERR-002", $sformatf("irq %b, TX_OVF %b", irq, x_int[3]));
  a_e009_rd:  assert property (x_run && s_rd_in |-> prdata[4] == x_int[4])
    else sva_fail("REQ-ERR-009", $sformatf("INT_STATUS.RX_OVR %b, model %b", prdata[4], x_int[4]));
  a_e009_irq: assert property (x_run && x_en == 8'h10 |-> irq == x_int[4])
    else sva_fail("REQ-ERR-009", $sformatf("irq %b, RX_OVR %b", irq, x_int[4]));
  // REQ-ERR-010, -013: FE and PE at each read and at irq with only their enables set (-010 after a dropped byte)
  a_e010_rd:  assert property (x_run && s_rd_in && x_e10 |-> prdata[6:5] == x_int[6:5])
    else sva_fail("REQ-ERR-010", $sformatf("INT_STATUS PE FE %b after a dropped byte, model %b", prdata[6:5], x_int[6:5]));
  a_e010_irq: assert property (x_run && x_e10i |-> irq == |x_int[6:5])
    else sva_fail("REQ-ERR-010", $sformatf("irq %b after a dropped byte, PE FE %b", irq, x_int[6:5]));
  a_e013_rd:  assert property (x_run && s_rd_in && !x_e10 |-> prdata[6:5] == x_int[6:5])
    else sva_fail("REQ-ERR-013", $sformatf("INT_STATUS PE FE %b, model %b", prdata[6:5], x_int[6:5]));
  a_e013_irq: assert property (x_run && !x_e10i && (x_en == 8'h20 || x_en == 8'h40 || x_en == 8'h60) |-> irq == |(x_int & x_en))
    else sva_fail("REQ-ERR-013", $sformatf("irq %b, PE FE %b, INT_EN %b", irq, x_int[6:5], x_en));
  // REQ-ERR-003: after an empty read, STATUS's RX flags and the next byte read follow the model level and queue
  a_e003_st: assert property (x_run && s_rd_st && x_e3 |-> prdata[3:2] == x_st[3:2])
    else sva_fail("REQ-ERR-003", $sformatf("STATUS RX full, empty %b after an empty read, model %b", prdata[3:2], x_st[3:2]));
  a_e003_rx: assert property (x_run && s_rd_rx && x_e3 && x_rxlvl > 0 |-> prdata[9:0] == x_head)
    else sva_fail("REQ-ERR-003", $sformatf("RXDATA %h after an empty read, model %h", prdata[9:0], x_head));
  // REQ-ERR-007: the first read of a register after an errored transfer, and irq until the next legal one
  a_e007_rd:  assert property (x_run && x_e7 |-> prdata == x_rbx)
    else sva_fail("REQ-ERR-007", $sformatf("read of %h after an errored transfer: %h, model %h", paddr, prdata, x_rbx));
  a_e007_irq: assert property (x_run && x_e7i |-> irq == |(x_int & x_en))
    else sva_fail("REQ-ERR-007", $sformatf("irq %b after an errored transfer", irq));
  // REQ-ERR-008: the DEPTH reads after an overrun return the stored bytes in order
  a_e008: assert property (x_run && s_rd_rx && x_e8 && x_rxlvl > 0 |-> prdata[7:0] == x_head[7:0])
    else sva_fail("REQ-ERR-008", $sformatf("RXDATA %h after an overrun, model %h", prdata[7:0], x_head[7:0]));
  // REQ-TIM-001, -002: with only the timeout's INT_EN bit set, irq is the timeout condition (count at the limit of the
  // format in CTRL, RX level above 0); under -002 when the last restart was a dropped byte or a read
  a_t001: assert property (x_run && x_en == 8'h04 && !x_t2r |-> irq == x_int[2])
    else sva_fail("REQ-TIM-001", $sformatf("irq %b, timeout %b", irq, x_int[2]));
  a_t002: assert property (x_run && x_en == 8'h04 && x_t2r |-> irq == x_int[2])
    else sva_fail("REQ-TIM-002", $sformatf("irq %b, timeout %b (last restart a dropped byte or a read)", irq, x_int[2]));
  // REQ-TIM-003: the tick when the cycles since the last tick reach the divisor in use (across a load, D-074)
  a_t003: assert property (x_run && x_t3 |-> tick == x_tick)
    else sva_fail("REQ-TIM-003", $sformatf("baud tick %b, expected %b", tick, x_tick));
