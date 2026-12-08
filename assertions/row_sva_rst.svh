// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// row_sva_rst: the concurrent SVA of REQ-RST-001 (concurrent SVA, Verilator only: conventions rule 9). Included inside
// tb_row_chk after row_sva_err_tim.svh. x_rst0 is set at the falling edge when presetn is low or the cycle is the first
// after the release (the block is still in reset: its synchronizer needs two edges, D-080); x_rrd when a first read
// of a register after the reset completes, x_rexp the reset value it must return. The reset values are the cell's own
// (CTRL RX_THR 1 and the rest 0, BAUDDIV 54, INT_EN 0, STATUS 0x15, INT_STATUS 0x01), never read from the DUT.
// Each is seen failing on its row's must-fail twin with the procedural checks silenced (make mutants, plant "sva").
// Defining from v0.5 (the assertion method, docs/cut_gaps.md).

  // in reset and in the first cycle after: uart_tx high, irq low, both state machines in IDLE
  a_r001_pins: assert property (x_rst0 |-> uart_tx && !irq && tx_idle && rx_idle)
    else sva_fail("REQ-RST-001", $sformatf("in reset: uart_tx %b, irq %b, TX IDLE %b, RX IDLE %b", uart_tx, irq, tx_idle, rx_idle));
  // the first read of CTRL, BAUDDIV, INT_EN, STATUS and INT_STATUS after a reset returns the reset value
  a_r001_rd: assert property (x_rrd |-> prdata == x_rexp)
    else sva_fail("REQ-RST-001", $sformatf("first read after reset %h, expected %h (paddr %h)", prdata, x_rexp, paddr));
