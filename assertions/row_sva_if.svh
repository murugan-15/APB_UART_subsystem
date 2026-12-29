// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// Requirement-specific APB interface assertions whose reference values come
// from the checker-owned model or directly from the APB contract.  Include
// after row_sva_func_a.svh so x_run and x_rxlvl are available.  These are
// concurrent simulation assertions (Verilator only; docs/conventions.md rule 9).

  wire s_if_access = psel && penable;
  wire s_if_done   = psel && penable && pready;
  wire s_if_txdata_write = s_if_done && pwrite
                         && paddr == ADDR_W'(uart_regs_pkg::TXDATA_OFF);
  wire s_if_rxdata_read = s_if_done && !pwrite
                        && paddr == ADDR_W'(uart_regs_pkg::RXDATA_OFF);
  wire s_if_legal = s_if_done && legal_of(pwrite, reg_of(paddr), pwdata);

  // REQ-IF-001: all Access cycles are ready in this zero-wait-state slave.
  a_if001_ready: assert property (x_run && s_if_access |-> pready)
    else sva_fail("REQ-IF-001", $sformatf("PREADY %b in Access at %h", pready, paddr));

  // REQ-IF-002: completing TXDATA writes are never errored, including at full.
  a_if002_txdata_no_error: assert property (x_run && s_if_txdata_write |-> !pslverr)
    else sva_fail("REQ-IF-002", $sformatf("PSLVERR %b on TXDATA write %h", pslverr, pwdata[7:0]));

  // REQ-IF-003: empty is from the independent PCLK-visible RX model, not DUT flags.
  a_if003_empty_read_zero: assert property (x_run && s_if_rxdata_read && x_rxlvl == 0 |-> prdata == 32'h0)
    else sva_fail("REQ-IF-003", $sformatf("empty RXDATA read returned %h", prdata));

  // REQ-IF-004: every completing RXDATA read succeeds, including empty/full corners.
  a_if004_rxdata_no_error: assert property (x_run && s_if_rxdata_read |-> !pslverr)
    else sva_fail("REQ-IF-004", $sformatf("PSLVERR %b on RXDATA read", pslverr));

  // REQ-IF-006: the reference level is checker-owned; a nonempty completed
  // RXDATA read must issue the single FIFO read strobe for that transaction.
  a_if006_nonempty_read_pop: assert property (x_run && s_if_rxdata_read && x_rxlvl > 0 |-> rx_rd)
    else sva_fail("REQ-IF-006", $sformatf("nonempty RXDATA read at modeled level %0d did not issue rx_rd", x_rxlvl));
  // The read pointer must advance by exactly one on the following sample;
  // a single rx_rd strobe alone cannot detect a mutant that advances it twice.
  a_if006_exactly_one_pop: assert property (x_run && s_if_rxdata_read && x_rxlvl > 0
                                             |=> rx_rbin == ($past(rx_rbin) + 1'b1))
    else sva_fail("REQ-IF-006", $sformatf("RX read pointer %0d, expected one-entry advance from %0d",
                                           rx_rbin, $past(rx_rbin)));

  // REQ-IF-007: accepted TX bytes are checked against the independent frame
  // tracker at the serial output. Do not assert the PCLK-paced occupancy at
  // tx_pop: its pointer-crossing model updates on the checker edge and can be
  // one observation phase behind the UART-domain pop.
  a_if007_accepted_byte_frame: assert property (x_run && x_trk && x_tfon |-> tx_serial == x_tfbit)
    else sva_fail("REQ-IF-007", $sformatf("internal TX frame bit %b, independent reference bit %b", tx_serial, x_tfbit));

  // REQ-IF-008: an errored read has deterministic zero read data.
  a_if008_error_read_zero: assert property (x_run && s_if_done && !pwrite && pslverr |-> prdata == 32'h0)
    else sva_fail("REQ-IF-008", $sformatf("errored read of %h returned %h", paddr, prdata));

  // REQ-IF-009: independently decode legal offset, direction and value from APB pins.
  a_if009_legal_no_error: assert property (x_run && s_if_legal |-> !pslverr)
    else sva_fail("REQ-IF-009", $sformatf("PSLVERR %b on legal %s at %h", pslverr,
                                           pwrite ? "write" : "read", paddr));

  // REQ-IF-010: PSLVERR is asserted only on the completing cycle of a transfer.
  a_if010_error_only_on_completion: assert property (x_run && !s_if_done |-> !pslverr)
    else sva_fail("REQ-IF-010", $sformatf("PSLVERR %b outside transfer completion (PSEL %b PENABLE %b PREADY %b)",
                                           pslverr, psel, penable, pready));

  // REQ-IF-011: for each completed legal read, compare against the register
  // model's full readback value, including the RX queue head and live STATUS.
  a_if011_legal_readback: assert property (x_run && s_if_legal && !pwrite |-> prdata == x_rbx)
    else sva_fail("REQ-IF-011", $sformatf("read of %h returned %h, independent model %h", paddr, prdata, x_rbx));

  // REQ-IF-012: rx_rd is the completed RXDATA read request. The FIFO ignores
  // that request while empty; pointer movement is distinct from this strobe.
  a_if012_no_rx_pop_without_read: assert property (x_run |->
      (rx_rd == s_if_rxdata_read))
    else sva_fail("REQ-IF-012", $sformatf("rx_rd %b, completing RXDATA read request %b (PSEL %b PENABLE %b PREADY %b PWRITE %b PADDR %h)",
                                           rx_rd, s_if_rxdata_read,
                                           psel, penable, pready, pwrite, paddr));
  a_if012_no_tx_push_without_write: assert property (x_run && tx_push |-> s_if_txdata_write)
    else sva_fail("REQ-IF-012", $sformatf("tx_push %b outside a completing TXDATA write (PSEL %b PENABLE %b PREADY %b PWRITE %b PADDR %h)",
                                           tx_push, psel, penable, pready, pwrite, paddr));

  // REQ-IF-013: unnamed bits are zero on every legal read; rmask is generated
  // from the register-map masks and does not depend on DUT read data.
  a_if013_unnamed_zero: assert property (x_run && s_if_legal && !pwrite
                                         |-> (prdata & ~rmask(reg_of(paddr))) == 32'h0)
    else sva_fail("REQ-IF-013", $sformatf("legal read of %h returned nonzero unnamed bits %h",
                                           paddr, prdata & ~rmask(reg_of(paddr))));
