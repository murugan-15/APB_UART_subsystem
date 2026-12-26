// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// row_sva_func_a: the concurrent SVA that the verify cells of REQ-FUNC-001 to -009, -013, -017 to -019 and -023 name
// ("an assertion on checker-module signals", concurrent SVA, Verilator only: conventions rule 9). Included inside
// tb_row_chk (tb/common/tb_row_chk.svh) under VERILATOR; each property reads the block's pins and strobes and the
// checker's x_* signals, which the reference model sets at the falling edge from the state as the cycle starts, so a
// property sampled at the next rising edge sees the cycle's pins and the cycle's expectation together.
// A failure prints "FAIL <time> <row>: [D<DEPTH>] [sva] ..." and counts in n_err like a procedural check.
// A row's properties are seen failing on the row's must-fail twins with the procedural checks silenced (make mutants,
// plant "sva", define SVA_ONLY: conventions rule 18), per row: a twin's run stops at the first failure of its row, so
// one property of the row is shown, and no report shows a_f008_line or a_f015_line failing (I1-701; a twin per property
// comes with the v0.5 assertion batch). Defining from v0.5 (the assertion method, docs/cut_gaps.md).

  function automatic void sva_fail(input string row, input string msg);
    if (!SVA_ON) return;                      // SIGROK_ONLY: the decoder alone (make mutants, plant "sigrok")
    n_err = n_err + 1;
    if (n_err <= 30) $display("FAIL %0t %s: [D%0d] [sva] %s", $time, row, DEPTH, msg);   // before row_fail, which may stop the run (I1-702)
    row_fail(row);
  endfunction

  // a completing read of one register, from the pins
  wire s_rd    = psel && penable && pready && !pwrite;
  wire s_rd_st = s_rd && paddr == ADDR_W'(uart_regs_pkg::STATUS_OFF);
  wire s_rd_in = s_rd && paddr == ADDR_W'(uart_regs_pkg::INT_STATUS_OFF);
  wire s_rd_rx = s_rd && paddr == ADDR_W'(uart_regs_pkg::RXDATA_OFF);

  default clocking s_cb @(posedge pclk); endclocking

  // REQ-FUNC-001: each INT_STATUS read returns the model's sticky bits [7:3] (W1C clear before the set, D-042, D-049)
  a_f001: assert property (x_run && s_rd_in |-> prdata[7:3] == x_int[7:3])
    else sva_fail("REQ-FUNC-001", $sformatf("INT_STATUS[7:3] %b, model %b", prdata[7:3], x_int[7:3]));
  // REQ-FUNC-002: during the drain after a push beside a read at full, each RXDATA read returns the model head
  a_f002: assert property (x_run && s_rd_rx && x_fp && x_rxlvl > 0 |-> prdata[7:0] == x_head[7:0])
    else sva_fail("REQ-FUNC-002", $sformatf("RXDATA %h in the drain, model head %h", prdata[7:0], x_head[7:0]));
  // REQ-IF-005: an ordinary nonempty RXDATA read returns the expected head byte.
  a_if005: assert property (x_run && s_rd_rx && x_rxlvl > 0 && !x_fp && !x_e8 |-> prdata[7:0] == x_head[7:0])
    else sva_fail("REQ-IF-005", $sformatf("RXDATA %h, expected head %h", prdata[7:0], x_head[7:0]));
  // REQ-FUNC-003: RXDATA preserves the stored framing and parity error bits.
  a_f003: assert property (x_run && s_rd_rx && x_rxlvl > 0 |-> prdata[9:8] == x_head[9:8])
    else sva_fail("REQ-FUNC-003", $sformatf("RXDATA error bits %b, model %b", prdata[9:8], x_head[9:8]));
  // REQ-FUNC-004: the divisor in use is the model's: the held value from the cycle after each load cycle, else unchanged
  a_f004: assert property (x_run |-> div_use == x_div)
    else sva_fail("REQ-FUNC-004", $sformatf("divisor in use %0d, model %0d", div_use, x_div));
  // REQ-FUNC-005: a BAUDDIV read returns the last legal write
  a_f005: assert property (x_run && s_rd && paddr == ADDR_W'(uart_regs_pkg::BAUDDIV_OFF) |-> prdata == x_baud)
    else sva_fail("REQ-FUNC-005", $sformatf("BAUDDIV read %h, last legal write %h", prdata, x_baud));
  // REQ-FUNC-006: STATUS.BAUD_PEND is the model's pending flag as the cycle starts
  a_f006: assert property (x_run && s_rd_st |-> prdata[5] == x_st[5])
    else sva_fail("REQ-FUNC-006", $sformatf("STATUS.BAUD_PEND %b, model %b", prdata[5], x_st[5]));
  // REQ-FUNC-007: irq is the OR of the eight sources, each masked by its INT_EN bit, every cycle
  a_f007: assert property (x_run |-> irq == |(x_int & x_en))
    else sva_fail("REQ-FUNC-007", $sformatf("irq %b, sources %b, INT_EN %b", irq, x_int, x_en));
  // REQ-FUNC-008: no pop with TX_EN 0; uart_tx high with TX_EN 0 and no frame in flight
  a_f008_pop:  assert property (x_run && x_trk && tx_pop |-> x_txen)
    else sva_fail("REQ-FUNC-008", "shifter pop with TX_EN 0");
  a_f008_line: assert property (x_run && x_trk && !x_txen && !x_tfon |-> uart_tx)
    else sva_fail("REQ-FUNC-008", "uart_tx 0 with TX_EN 0 and no frame in flight");
  // REQ-FUNC-009: the frame in flight is sent whole whatever TX_EN does; no pop while a frame is in flight. The uart_tx
  // compare and the pop check name the row whose condition holds (TX_EN cleared since the pop: -009; a format field
  // written: -012; after a TXDATA write at full until the queue gains a byte: REQ-ERR-001, row_sva_err_tim.svh; else
  // -015, or -009 for the pop), as the procedural checks do.
  a_f009_bit:  assert property (x_run && x_trk && x_tfon && x_tfen && !x_tffmt
                             |-> tx_serial == x_tfbit && uart_tx == x_pinbit)
    else sva_fail("REQ-FUNC-009", $sformatf("TX internal %b, pin %b, expected raw %b, pin %b (TX_EN cleared)",
                                             tx_serial, uart_tx, x_tfbit, x_pinbit));
  a_f012_bit:  assert property (x_run && x_trk && x_tfon && x_tffmt
                             |-> tx_serial == x_tfbit && uart_tx == x_pinbit)
    else sva_fail("REQ-FUNC-012", $sformatf("TX internal %b, pin %b, expected raw %b, pin %b (format written)",
                                             tx_serial, uart_tx, x_tfbit, x_pinbit));
  a_f015_bit:  assert property (x_run && x_trk && x_tfon && !x_tfen && !x_tffmt && !x_e1
                             |-> tx_serial == x_tfbit && uart_tx == x_pinbit)
    else sva_fail("REQ-FUNC-015", $sformatf("TX internal %b, pin %b, expected raw %b, pin %b",
                                             tx_serial, uart_tx, x_tfbit, x_pinbit));
  // REQ-FUNC-015: every pop strobe comes in a cycle with a baud tick (D-082); uart_tx is 1 with no frame in flight
  // (with TX_EN 0 and no pop that is REQ-FUNC-008's a_f008_line)
  a_f015_pop:  assert property (x_run && x_trk && tx_pop |-> tick)
    else sva_fail("REQ-FUNC-015", "shifter pop in a cycle with no baud tick");
  a_f015_line: assert property (x_run && x_trk && !x_tfon && (x_txen || tx_pop) && !x_e1 |-> uart_tx)
    else sva_fail("REQ-FUNC-015", "uart_tx 0 with no frame in flight");
  a_f009_pop:  assert property (x_run && x_trk && tx_pop && !x_tffmt |-> !x_tfon)
    else sva_fail("REQ-FUNC-009", "shifter pop while a frame is in flight");
  a_f012_pop:  assert property (x_run && x_trk && tx_pop && x_tffmt |-> !x_tfon)
    else sva_fail("REQ-FUNC-012", "shifter pop while a frame is in flight (format written since its pop)");
  // REQ-FUNC-013: INT_STATUS.TX_DONE as the model sets it (the irq property of REQ-FUNC-007 gives the cycle of the set)
  a_f013: assert property (x_run && s_rd_in |-> prdata[7] == x_int[7])
    else sva_fail("REQ-FUNC-013", $sformatf("INT_STATUS.TX_DONE %b, model %b", prdata[7], x_int[7]));
  // REQ-FUNC-017: STATUS[3:0] from the model levels, never the DUT's flags (D-066)
  a_f017: assert property (x_run && s_rd_st |-> prdata[3:0] == x_st[3:0])
    else sva_fail("REQ-FUNC-017", $sformatf("STATUS[3:0] %b, model %b", prdata[3:0], x_st[3:0]));
  // REQ-FUNC-018: STATUS.TX_IDLE is the model TX level 0 and the transmitter's IDLE (D-066, D-105)
  a_f018: assert property (x_run && s_rd_st |-> prdata[4] == x_st[4])
    else sva_fail("REQ-FUNC-018", $sformatf("STATUS.TX_IDLE %b, model %b", prdata[4], x_st[4]));
  // REQ-FUNC-019: INT_STATUS[2:0] are the live sources of the model
  a_f019: assert property (x_run && s_rd_in |-> prdata[2:0] == x_int[2:0])
    else sva_fail("REQ-FUNC-019", $sformatf("INT_STATUS[2:0] %b, model %b", prdata[2:0], x_int[2:0]));
  // REQ-FUNC-023: VERSION from the testbench's DEPTH and the RDL reset values, never read from the DUT
  a_f023: assert property (x_run && s_rd && paddr == ADDR_W'(uart_regs_pkg::VERSION_OFF) |-> prdata == VER_EXP)
    else sva_fail("REQ-FUNC-023", $sformatf("VERSION %h, expected %h", prdata, VER_EXP));
