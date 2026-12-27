// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// row_sva_func_b: the concurrent SVA that the verify cells of REQ-FUNC-010, -011, -012 (its RX half), -016, -020,
// -021 and REQ-ERR-011, -012 name ("an assertion on checker-module signals", concurrent SVA, Verilator only:
// conventions rule 9). Included inside tb_row_chk after row_sva_func_a.svh (whose sva_fail and clocking it uses);
// each property reads the block's pins and strobes and the checker's x_r* signals, which its reference receiver sets
// at the falling edge from the state as the cycle starts (x_rb the frame in flight, x_rc its class, x_re the class of
// what came before when no frame is in flight, x_rp and x_rd the push and entry expected in the cycle), and x_sp, x_se
// for the driver scoreboard's next entry (run E). A row's properties are seen failing on the row's must-fail twins with
// the procedural checks silenced (make mutants, plant "sva", define SVA_ONLY: conventions rule 18), per row: a twin's
// run stops at the first failure of its row, so one property of the row is shown, and no report shows a_f016_edge
// failing alone (I1-701; a twin per property comes with the v0.5 assertion batch). Defining from v0.5 (the assertion
// method, docs/cut_gaps.md).

  // REQ-FUNC-010: the receiver leaves IDLE only in a cycle with RX_EN 1 (the CTRL value as the cycle starts)
  a_f010: assert property (x_run && x_rx && rx_idle && !x_rxen |=> rx_idle)
    else sva_fail("REQ-FUNC-010", "the receiver left IDLE in a cycle with RX_EN 0");
  // REQ-FUNC-011: a frame with RX_EN 0 since its detecting tick still runs and ends with its one push
  a_f011: assert property (x_run && x_rx && x_rb && x_rc == 1 |-> !rx_idle && rx_push == x_rp)
    else sva_fail("REQ-FUNC-011", $sformatf("RX_EN cleared in the frame: IDLE %b, push %b, the reference %b", rx_idle, rx_push, x_rp));
  // REQ-FUNC-012: a frame with a parity field written since its detecting tick keeps the format taken there
  a_f012_rx: assert property (x_run && x_rx && x_rb && x_rc == 2 |-> !rx_idle && rx_push == x_rp && (!x_rp || rx_push_data == x_rd))
    else sva_fail("REQ-FUNC-012", $sformatf("format written in the RX frame: IDLE %b, push %b %h, the reference %b %h",
                  rx_idle, rx_push, rx_push_data, x_rp, x_rd));
  // REQ-FUNC-016: the edge rule (IDLE is left only on a tick with RX_EN 1, the line 0 and the previous sample 1), and
  // each frame (or no frame) as the reference has it: one push at the first stop bit's tick 9 with the byte voted
  a_f016_edge: assert property (x_run && x_rx && !m_loopback && rx_idle && !(tick && x_rxen && !rx_s && x_rprev) |=> rx_idle)
    else sva_fail("REQ-FUNC-016", "the receiver left IDLE in a cycle that is not a detecting tick");
  a_f016: assert property (x_run && x_rx && !m_loopback && (x_rb ? x_rc == 0 : x_re == 0)
                           |-> rx_idle == !x_rb && rx_push == x_rp && (!x_rp || rx_push_data[7:0] == x_rd[7:0]))
    else sva_fail("REQ-FUNC-016", $sformatf("IDLE %b, push %b %h; the reference %b, %b %h", rx_idle, rx_push,
                  rx_push_data[7:0], !x_rb, x_rp, x_rd[7:0]));
  a_f016_sb: assert property (x_run && x_sp && rx_push |-> rx_push_data[7:0] == x_se[7:0])
    else sva_fail("REQ-FUNC-016", $sformatf("pushed byte %h, the driver sent %h", rx_push_data[7:0], x_se[7:0]));
  // REQ-FUNC-020: after a false start the receiver is in IDLE (or re-armed, a frame in flight) and pushes nothing
  a_f020: assert property (x_run && x_rx && !x_rb && x_re == 2 |-> rx_idle && !rx_push)
    else sva_fail("REQ-FUNC-020", $sformatf("after a false start: IDLE %b, push %b", rx_idle, rx_push));
  // REQ-FUNC-021: a frame started by a re-arm runs with its push; no re-arm after a framing error
  a_f021: assert property (x_run && x_rx && x_rb && x_rc == 3 |-> !rx_idle && rx_push == x_rp)
    else sva_fail("REQ-FUNC-021", $sformatf("re-armed frame: IDLE %b, push %b, the reference %b", rx_idle, rx_push, x_rp));
  a_f021_fe: assert property (x_run && x_rx && !x_rb && x_re == 3 |-> rx_idle)
    else sva_fail("REQ-FUNC-021", "out of IDLE after a framing error (a re-arm the stop majority forbids)");

  // REQ-FUNC-014: the checker-owned held LOOPBACK state forces the external
  // TX pin high and routes the independently tracked TX frame into the RX
  // reference. A missing or altered RX push is checked against x_rp/x_rd.
  a_f014_pin: assert property (x_run && m_loopback |-> uart_tx)
    else sva_fail("REQ-FUNC-014", $sformatf("uart_tx %b while modeled LOOPBACK is active", uart_tx));
  a_f014_rx: assert property (x_run && x_rx && m_loopback
                              |-> rx_push == x_rp && (!x_rp || rx_push_data == x_rd))
    else sva_fail("REQ-FUNC-014", $sformatf("loopback RX push %b/%h, TX-derived reference %b/%h",
                                              rx_push, rx_push_data, x_rp, x_rd));

  // REQ-FUNC-022: a change observed in the held loopback mux must have been
  // preceded by both engines being idle at the UART edge that applied it.
  a_f022_apply_idle: assert property (@(posedge clk_uart) x_run && $changed(loopback_active)
                                      |-> $past(tx_idle && rx_idle))
    else sva_fail("REQ-FUNC-022", $sformatf("LOOPBACK changed without prior joint idle (TX %b RX %b)",
                                              tx_idle, rx_idle));

  // REQ-ERR-011, -012: the push's FE and PE as the reference decides them, and as the driver's frame gives them
  a_e011: assert property (x_run && x_rx && x_rp && rx_push |-> rx_push_data[8] == x_rd[8])
    else sva_fail("REQ-ERR-011", $sformatf("pushed FE %b, the reference %b", rx_push_data[8], x_rd[8]));
  a_e011_sb: assert property (x_run && x_sp && rx_push |-> rx_push_data[8] == x_se[8])
    else sva_fail("REQ-ERR-011", $sformatf("pushed FE %b, the driver's frame %b", rx_push_data[8], x_se[8]));
  a_e012: assert property (x_run && x_rx && x_rp && rx_push && x_rc != 2 |-> rx_push_data[9] == x_rd[9])
    else sva_fail("REQ-ERR-012", $sformatf("pushed PE %b, the reference %b", rx_push_data[9], x_rd[9]));
  a_e012_sb: assert property (x_run && x_sp && rx_push |-> rx_push_data[9] == x_se[9])
    else sva_fail("REQ-ERR-012", $sformatf("pushed PE %b, the driver's frame %b", rx_push_data[9], x_se[9]));
