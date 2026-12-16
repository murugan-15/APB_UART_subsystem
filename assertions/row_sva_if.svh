// SPDX-License-Identifier: Apache-2.0
function automatic void if_sva_fail(input string row, input string msg);
  if (!SVA_ON) return;
  n_err++;
  if (n_err <= 30 || stop_on(row)) $display("FAIL %0t %s: [D%0d] [sva] %s", $time, row, DEPTH, msg);
  row_fail(row);
endfunction
// Draft IF checks. Pin-level properties sampled on the APB rising edge.
wire if_acc = psel && penable;
wire if_done = if_acc && pready;
wire if_txwr = if_done && pwrite && paddr == ADDR_W'(uart_regs_pkg::TXDATA_OFF);
wire if_rxrd = if_done && !pwrite && paddr == ADDR_W'(uart_regs_pkg::RXDATA_OFF);
a_if001: assert property (@(posedge pclk) if_acc |-> pready)
  else if_sva_fail("REQ-IF-001", "PREADY low in Access");
a_if002: assert property (@(posedge pclk) if_txwr |-> !pslverr)
  else if_sva_fail("REQ-IF-002", "PSLVERR on TXDATA write");
a_if004: assert property (@(posedge pclk) if_rxrd |-> !pslverr)
  else if_sva_fail("REQ-IF-004", "PSLVERR on RXDATA read");
a_if008: assert property (@(posedge pclk) if_done && !pwrite && pslverr |-> prdata == 32'h0)
  else if_sva_fail("REQ-IF-008", "nonzero errored read");
a_if010: assert property (@(posedge pclk) (!psel || !penable || !pready) |-> !pslverr)
  else if_sva_fail("REQ-IF-010", "PSLVERR outside completing transfer");
a_if013: assert property (@(posedge pclk) if_done && !pwrite && !pslverr |-> (prdata & ~rmask(reg_of(paddr))) == 32'h0)
  else if_sva_fail("REQ-IF-013", "unnamed read bits nonzero");

// Independent queue snapshots for the RX data and pop-count comparisons.
wire if_rx_nonempty = if_rxrd && x_run && x_rxlvl > 0;
wire if_skip_repeat = (if_next_valid && prdata[7:0] == if_next && if_next != x_head[7:0])
                   || (if_last_valid && prdata[7:0] == if_last && if_last != x_head[7:0]);
a_if003: assert property (@(posedge pclk) if_rxrd && x_run && x_rxlvl == 0 |-> prdata == 32'h0)
  else if_sva_fail("REQ-IF-003", "empty RXDATA read nonzero");
a_if005: assert property (@(posedge pclk) if_rx_nonempty && !if_skip_repeat |-> prdata[7:0] == x_head[7:0])
  else if_sva_fail("REQ-IF-005", "RXDATA differs from expected head");
a_if006: assert property (@(posedge pclk) if_rx_nonempty |-> !if_skip_repeat)
  else if_sva_fail("REQ-IF-006", "RXDATA repeats or skips a byte");
a_if007: assert property (@(posedge pclk) if_frame_ready |-> if_frame_has_byte && if_frame_observed == if_frame_expected)
  else if_sva_fail("REQ-IF-007", "TX frame differs from expected queue");
wire if_legal = legal_of(pwrite, reg_of(paddr), pwdata);
a_if009: assert property (@(posedge pclk) if_done && if_legal && !if_txwr && !if_rxrd |-> !pslverr)
  else if_sva_fail("REQ-IF-009", "PSLVERR on another legal transfer");
// The read-back model advances only on completing legal transfers.
wire if_rb_read = if_done && !pwrite && if_legal && !if_rxrd && x_run;
a_if011: assert property (@(posedge pclk) if_rb_read |-> prdata == if_readback)
  else if_sva_fail("REQ-IF-011", "register read-back differs from model");
// Eventual read-back can expose effects of earlier non-completing cycles.
// The separate formal checker covers otherwise unobservable internal changes.
a_if012: assert property (@(posedge pclk) if_rb_read && if_readback_after_gap |-> prdata == if_readback)
  else if_sva_fail("REQ-IF-012", "read-back after non-completing cycles differs from model");
