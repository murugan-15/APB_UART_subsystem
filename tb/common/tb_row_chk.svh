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
//   RX: an expected queue of entries {PE, FE, byte}; its length is the model RX level of REQ-IF-003. In v1.0 CDC,
//       push acceptance follows UART-local full and only crossed PCLK read pointers release write capacity (D-114);
//       a simultaneous PCLK read does not waive local full. An accepted push is appended and a completing RXDATA read
//       with the level above 0 pops the front. D-036's same-domain exception is not applied across the v1.0 CDC.
//   TX: the model TX level of REQ-IF-007 counts each completing TXDATA write with the level below DEPTH up and each
//       shifter pop down; the written bytes wait in a queue for the line monitor on uart_tx.
//   Registers (REQ-IF-011): CTRL, BAUDDIV and INT_EN as the map stores a legal write (D-071), INT_STATUS's sticky
//       bits TX_OVF, RX_OVR, FE, PE and TX_DONE (the clear of a W1C write, then the sets of the cycle: a set wins,
//       D-042, D-049).
//   BAUDDIV (REQ-FUNC-004 to -006, D-115): the held value is captured when the PCLK mailbox sends its request;
//       the UART apply acknowledgement changes the modeled active divisor, and the later PCLK completion clears
//       the pending flag unless a new write completes in that cycle.
//   RX timeout (REQ-FUNC-019, the count of REQ-TIM-001): baud ticks since the last push strobe or completing RXDATA
//       read, against four character times of the format in CTRL now (640, 704, 768 ticks, D-061); the live source
//       is that count at its limit with the model RX level above 0 (D-047).
//   TX frame tracker (REQ-FUNC-008, -009, -012, -013, -015): started at each shifter pop with the front byte of the
//       accepted TX bytes and the format CTRL holds as the pop cycle starts (D-065); it counts the DUT's baud tick and
//       expects on uart_tx the start bit from the cycle after the pop, then each bit for 16 ticks (the pop cycle's own
//       tick not counted, D-082); the frame ends in the cycle of the last stop bit's 16th tick, where TX_DONE is set
//       if the model TX level is 0 as that cycle starts (D-020). With no frame in flight uart_tx is 1. Off in run A,
//       whose pops are the cycle model's stimulus.
//   Reference receiver (REQ-FUNC-010 to -012, -016, -020, -021, REQ-ERR-011, -012): on the synchronized line rx_s and
//       the DUT's tick, with the CTRL value as the cycle starts; a frame starts on a tick in IDLE with the previous
//       tick's sample 1, the line 0 and RX_EN 1 (D-017, D-050), takes the parity fields then (D-065), decides each bit
//       at its tick 9 as the majority of ticks 7, 8, 9 (D-078), ends a start majority of 1 as a false start (D-073),
//       pushes {PE, FE, byte} at the first stop bit's tick 9 (D-062), and re-arms at a false start's or a good stop
//       bit's tick 9 with the line 0 and RX_EN 1 (D-078, D-106). The receiver's IDLE, push strobe and entry are
//       compared with it every cycle; a mismatch names the row of what the frame saw (miss_row, extra_row). Off in
//       run A, whose push and IDLE are forced.
//   Driver scoreboard (run E): each frame the bench sends on uart_rx is queued with the entry its push must carry;
//       every push strobe is compared with the front (REQ-FUNC-016, REQ-ERR-011, -012; REQ-TIM-004 for a far-end
//       burst, whose RXDATA reads the bench also checks through ext_chk).
// Every read-back bit is compared under REQ-IF-011 and again under the row that owns it (STATUS [3:0] REQ-FUNC-017,
// [4] -018, [5] -006; INT_STATUS [2:0] REQ-FUNC-019, [7:3] -001, [7] also -013; BAUDDIV -005; VERSION -023).
// Line monitors (lc_on, run C only): the bench fixes the bit time and the frame format while frames are in flight;
// each monitor decodes a frame from its pin alone. In runs A and B the line is the model's (run B's uart_tx is
// compared cycle by cycle with the model by the bench).
// Covers count DUT-observed events (AGENTS.md section 8); report() prints them and fails a cover at 0 hits.
// The concurrent SVA the FUNC, ERR and TIM cells name (Verilator only, rule 9) is assertions/row_sva_func_a.svh,
// row_sva_func_b.svh and row_sva_err_tim.svh, included at the end of this module; they read the pins and the x_*
// expectations the model sets each cycle.
// Rows with their whole sim cell here: REQ-IF-001 to -009, -011 to -013 (REQ-IF-010 has no sim method); REQ-FUNC-001
// to -013, -016 to -021 (FUNC-a and FUNC-b of docs/gate6/v01_rows_progress.md, notes repository; REQ-FUNC-015 with its
// sigrok decode, scripts/tx_decode.py), REQ-ERR-001 to -016, REQ-TIM-001 to -004.
//   ERR and TIM (session 14): PSLVERR of each errored transfer under the row of its reason (-004 to -006, -014 to
//       -016); the first read of each register and irq after an errored transfer (-007); irq under the row whose
//       INT_EN bits alone are set; uart_tx and the pops after a TXDATA write at full until the queue gains a byte
//       (-001); STATUS and the next byte after an empty read (-003); the DEPTH reads after an overrun (-008); the baud
//       tick against the cycles since the last one and the divisor in use (REQ-TIM-003, D-074); uart_tx, irq and both
//       state machines in reset and in the first cycle after it, and the first read of each register after a reset
//       (REQ-RST-001, session 15); the PSLVERR of every unmapped offset of a 5-bit window (REQ-PAR-002); the VERSION
//       read at this DEPTH (REQ-FUNC-023). Parameter LITE: the bench that runs only reset, VERSION and that sweep.

module tb_row_chk #(
  parameter int unsigned DEPTH  = 16,
  parameter int unsigned ADDR_W = 12,
  parameter bit          LITE   = 1'b0     // the DEPTH 256, ADDR_W 5 bench: reset, VERSION and the unmapped sweep only (run_lite)
) (
  input  logic              pclk,
  input  logic              clk_uart,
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
  input  logic              tx_serial,    // UART-domain frame before the loopback pin hold-high mux
  input  logic              loopback_active,
  input  logic [16:0]       ctrl_applied, // UART-domain CTRL after CDC application
  input  logic              uart_rx,
  input  logic              irq,
  input  logic              event_rxovr_p, // PCLK-visible counted event CDC pulse
  input  logic              event_fe_p,
  input  logic              event_pe_p,
  // strobes and internal state (D-066, D-105)
  input  logic              tick,          // the baud tick
  input  logic [15:0]       div_use,       // the divisor in use, at the baud generator
  input  logic              baud_mailbox_req, // source request, sampled after its PCLK edge
  input  logic              baud_mailbox_ack, // destination apply acknowledgement
  input  logic              baud_mailbox_done, // PCLK-side four-phase acknowledge completion
  input  logic              tx_idle,       // the transmitter's state machine in IDLE
  input  logic              rx_idle,       // the receiver's state machine in IDLE
  input  logic              tx_pop,
  input  logic              tx_push,
  input  logic              rx_rd,
  input  logic              rx_push,
  input  logic [9:0]        rx_push_data,
  input  logic              rx_s,          // uart_rx after the synchronizer: the line the receiver samples
  input  logic [$clog2(DEPTH):0] tx_lvl,   // DUT TX FIFO level: covers only
  input  logic [$clog2(DEPTH):0] rx_lvl,   // DUT RX FIFO level: covers only
  input  logic [$clog2(DEPTH):0] rx_rbin,  // RX FIFO read pointer, used only for exact-pop SVA qualification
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
  // the concurrent SVA of assertions/ alone (conventions rule 18). SIGROK_ONLY (plant "sigrok"): the procedural checks
  // and the SVA report no failure, so a twin is seen by REQ-FUNC-015's decoder alone (scripts/tx_decode.py).
`ifdef SVA_ONLY
  localparam bit PROC_ON = 1'b0, SVA_ON = 1'b1;
`elsif SIGROK_ONLY
  localparam bit PROC_ON = 1'b0, SVA_ON = 1'b0;
`else
  localparam bit PROC_ON = 1'b1, SVA_ON = 1'b1;
`endif
  string       err_row[$];        // each row with a failure, and its count, printed whole by report() (queues:
  int unsigned err_n[$];          // Icarus 13.0 has no string-keyed associative array)
  // +stop_row=<row>[,<row>...] (make mutants, cut 2 of 2026-12-08): the run ends at the first failure of a named row,
  // which is all a mutant row expecting "caught" needs; a run with no such failure runs whole, so every outcome is the
  // one the whole run gives (caught-other, cover-only, MISSED). +stop_row=any (a row naming no spec row, cut b of
  // 2026-12-08): the first failure of any row, the bench's replay compare included; a cover never stops the run.
  string stop_rows = "";
  initial if ($value$plusargs("stop_row=%s", stop_rows)) stop_rows = {",", stop_rows, ","};
  function automatic bit stop_on(input string row);
    string r = {",", row, ","};
    if (stop_rows == ",any,") return 1'b1;
    for (int i = 0; i + r.len() <= stop_rows.len(); i++) if (stop_rows.substr(i, i + r.len() - 1) == r) return 1'b1;
    return 1'b0;
  endfunction
  function automatic void row_fail(input string row);
    if (stop_on(row)) begin
      if (PROC_ON || !SVA_ON) $display("FAIL %0t %s: [D%0d] first failure %s: run stopped (+stop_row)", $time, row,
                                       DEPTH, (stop_rows == ",any,") ? "of any row" : "of this row");
      else $display("FAIL %0t %s: [D%0d] [sva] first failure %s: run stopped (+stop_row)", $time, row, DEPTH,
                    (stop_rows == ",any,") ? "of any row" : "of this row");
      $fatal(1, "stop_row");
    end
    foreach (err_row[i]) if (err_row[i] == row) begin err_n[i] = err_n[i] + 1; return; end
    err_row.push_back(row);
    err_n.push_back(1);
  endfunction
`define R_CHECK(ROW, COND, MSG) \
  begin \
    n_chk = n_chk + 1; \
    if (!(COND) && PROC_ON) begin \
      n_err = n_err + 1; \
      if (n_err <= 30) $display("FAIL %0t %s: [D%0d] %s", $time, ROW, DEPTH, MSG); \
      row_fail(ROW); \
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

  function automatic int byte_class(input logic [7:0] b);   // REQ-FUNC-016's byte classes: 00, FF, 55, AA, then 01 02 04 .. 80
    case (b)
      8'h00: return 0;  8'hFF: return 1;  8'h55: return 2;  8'hAA: return 3;
      8'h01: return 4;  8'h02: return 5;  8'h04: return 6;  8'h08: return 7;
      8'h10: return 8;  8'h20: return 9;  8'h40: return 10; 8'h80: return 11;
      default: return -1;
    endcase
  endfunction

  function automatic int rb_bit(input int r);   // REQ-IF-011's read-back registers: every readable one but RXDATA
    case (r)
      R_ST: return 0;  R_CTRL: return 1;  R_BAUD: return 2;  R_EN: return 3;  R_INT: return 4;  R_VER: return 5;
      default: return -1;
    endcase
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
    if (w && r == R_NONE && d[31:17] == 15'h7fff) return 1'b0;
    if (w && r == R_BAUD && d[15:0] == 16'h0) return 1'b0;
    if (w && r == R_CTRL && (thr == 9'd0 || 32'(thr) > DEPTH)) return 1'b0;
    return 1'b1;
  endfunction

  // ---- reference model ----------------------------------------------------------------------------------------------
  logic [9:0]  rxq[$];          // expected RX FIFO entries
  localparam logic [1:0] RX_ROW_NORMAL = 2'd0, RX_ROW_OVERRUN = 2'd1,
                         RX_ROW_STALE_FULL = 2'd2, RX_ROW_FULL_POP = 2'd3;
  logic [1:0]  rxq_row[$];      // requirement provenance for each queued byte's first data comparison
  bit          rx_uart_read_s0 = 0, rx_uart_read_s1 = 0, rx_uart_read_s2 = 0;
  int unsigned rx_uart_writes = 0, rx_uart_reads = 0;
  int unsigned rx_pclk_visible = 0;
  bit [2:0]    rx_write_pipe = '0; // accepted UART pushes cross to PCLK before affecting timeout IRQ visibility
  logic [9:0]  rx_write_data_pipe[3]; // the corresponding accepted data, held through the same pointer-crossing delay
  logic [1:0]  rx_write_row_pipe[3];  // keep each accepted byte's comparison owner through that same crossing
  bit          rx_full_meta = 0, rx_full_pclk = 0; // UART-side full status crosses independently into PCLK
  logic [7:0]  txq[$];          // accepted TX bytes not yet seen on uart_tx
  int unsigned tx_m = 0;        // PCLK-visible TX occupancy
  int unsigned tx_uart_m = 0;   // UART-visible TX occupancy after the write-pointer crossing
  int unsigned tx_writes = 0, tx_pops_visible = 0;
  bit [1:0]    tx_write_pipe = '0; // accepted PCLK writes crossing into the UART domain
  bit [1:0]    tx_pop_pipe = '0;   // accepted UART reads crossing back to the PCLK domain
  logic [31:0] m_ctrl = uart_regs_pkg::CTRL_RST, m_baud = uart_regs_pkg::BAUDDIV_RST, m_en = 32'h0;
  logic [16:0] m_ctrl_u = 17'(uart_regs_pkg::CTRL_RST), m_ctrl_payload = 17'(uart_regs_pkg::CTRL_RST),
               m_ctrl_sent = 17'(uart_regs_pkg::CTRL_RST),
               m_ctrl_u_loopback = 17'(uart_regs_pkg::CTRL_RST), m_ctrl_u_pre = 17'(uart_regs_pkg::CTRL_RST);
  logic m_ctrl_req = 1'b0, m_ctrl_ack = 1'b0, m_ctrl_req_meta = 1'b0, m_ctrl_req_sync = 1'b0,
        m_ctrl_ack_meta = 1'b0, m_ctrl_ack_sync = 1'b0;
  logic [1:0] m_ctrl_cdc_state = 2'd0;
  localparam logic [1:0] CTRL_CDC_IDLE = 2'd0, CTRL_CDC_WAIT_ACK = 2'd1, CTRL_CDC_WAIT_ACK_LOW = 2'd2;
  logic [7:3]  m_sticky = '0;
  logic [2:0]  tx_done_event_pipe = '0; // UART TX_DONE event FIFO: two pointer-sync edges plus PCLK capture
  logic [7:0]  last_rd = '0;    // the byte the previous RXDATA read with the level above 0 returned
  bit          last_v = 0;
  // RX line monitor against the push strobe (REQ-IF-005): bytes from each side wait for the other
  logic [7:0]  mon_rx[$], str_rx[$];
  // BAUDDIV (REQ-FUNC-004 to -006) and the RX timeout count (REQ-FUNC-019)
  bit          m_pend = 0;
  logic [15:0] m_div = 16'(uart_regs_pkg::BAUDDIV_RST);
  logic [15:0] m_sent = 16'(uart_regs_pkg::BAUDDIV_RST), m_baud_payload = 16'(uart_regs_pkg::BAUDDIV_RST);
  logic        m_baud_req = 0, m_baud_ack = 0, m_baud_req_meta = 0, m_baud_req_sync = 0,
               m_baud_ack_meta = 0, m_baud_ack_sync = 0, m_baud_done = 0;
  logic [1:0]  m_baud_cdc_state = 2'd0;
  localparam logic [1:0] BAUD_CDC_IDLE = 2'd0, BAUD_CDC_WAIT_ACK = 2'd1, BAUD_CDC_WAIT_ACK_LOW = 2'd2;
  bit          tx_idle_prev = 1, rx_idle_prev = 1;
  bit          m_loopback = 0;     // independent held LOOPBACK model
  bit          lb_postclear_pending = 0;
  bit          lb_ctrl_read_pending = 0;
  bit          m_uart_rx_prev = 1'b1;
  logic        rx_pin_meta_m = 1'b1, rx_pin_sync_m = 1'b1;
  logic        m_tx_line_expected = 1'b1;
  int unsigned f14_formats[3], f14_noise_edges = 0, f14_postclear = 0;
  int unsigned f22_deferred = 0, f22_read_held = 0, f22_set_idle = 0, f22_clear_idle = 0;
  bit          loopback_cov_initialized = 0;
  int unsigned m_tmo = 0;
  bit          tmo_meta = 0, tmo_pclk = 0; // source timeout through the PCLK two-flop synchronizer
  bit          tmo_event_hold = 0;          // one PCLK comparison across a modeled timeout/restart overlap
  bit [2:0]    m_tmo_restart_pipe = '0;     // PCLK read token crossing to the UART restart queue
  int unsigned m_tmo_restart_pending = 0;   // accepted RXDATA read tokens awaiting a modeled UART-tick restart
  // TX frame tracker (REQ-FUNC-008, -009, -012, -013, -015)
  logic [7:0]  tq[$];           // accepted TX bytes not yet popped
  bit          tf_on = 0;       // a frame is in flight
  int unsigned tf_nt = 0;       // ticks counted since the pop cycle
  int unsigned tf_nb = 0;       // bits in the frame
  logic [11:0] tf_bits = '0;    // the frame's bits, start bit first
  bit          tf_par = 0;      // the frame has a parity bit
  bit          tf_en = 0;       // TX_EN cleared since the pop (the frame still finishes, REQ-FUNC-009)
  bit          tf_fmt = 0;      // a format field written since the pop (applies from the next frame, REQ-FUNC-012)
  // REQ-FUNC-015's independent decode (+txdec=<dir>, set by make sim TEST=apb_uart): uart_tx from the pin, as each
  // falling edge samples it, as a one-signal VCD, and one line per frame the tracker saw whole under REQ-FUNC-015
  // (neither TX_EN cleared nor a format field written since its pop); scripts/tx_decode.py decodes them with
  // sigrok-cli (p20), one run per format and divisor
  integer      dec_vcd = 0, dec_frm = 0;
  longint unsigned tf_t0 = 0;   // the pop cycle's falling edge (ns)
  logic [7:0]  tf_byte = '0;    // the popped byte
  bit [2:0]    tx_fp = '0, tf_fc = '0;   // the one field a CTRL write changed in the frame in flight (a byte queued), and the one the frame
                                         // popped since carries (REQ-FUNC-012, TX per field: counted when that frame passes its checks)
  logic [2:0]  tx_fcfg = '0;    // the {PARITY_EN, PARITY_ODD, STOP2} the next frame must show for tx_fp
  int unsigned tf_err0 = 0;     // n_err at that frame's pop
  logic [2:0]  tf_cfg = '0;     // {PARITY_EN, PARITY_ODD, STOP2} as the pop cycle starts
  logic [15:0] tf_div = '0;     // the divisor the model gives the frame: the held value when popped in the load cycle
  bit          tf_b2b = 0;      // the frame was popped at the first tick after the previous frame's end
  bit          tf_pin_loopback = 0; // any pin-suppressed cycle makes this frame ineligible for pin decoding
  bit          f15_arm = 0;     // a frame ended and no tick has passed without a pop since
  int unsigned f15_fmt[5], f15_byte[12], f15_div[2], f15_b2b = 0;   // covers of REQ-FUNC-015's whole frames
  // REQ-FUNC-004: a frame of 0x55 at 8N1 that starts in a load cycle, timed by the checker's own cycle count
  int unsigned ccyc = 0;        // cycles since reset
  bit          lt_on = 0;
  int unsigned lt_n = 0, lt_last = 0, lt_bit = 0;
  logic        lt_prev = 1'b1;
  // the reference receiver (REQ-FUNC-010 to -012, -016, -020, -021, REQ-ERR-011, -012): from the cells and D-017,
  // D-062, D-065, D-073, D-078, D-106, on the synchronized line and the DUT's tick
  int          rr_idle = 0, rr_thr = -1;   // reference ticks in IDLE since the last frame ended, and how many a frame sent right after it shows
  bit          rr_b2bf = 0;                // the frame in flight started with no idle time after the previous one (observed on the line)
  bit          rr_busy = 0;     // a frame in flight: the receiver's state machine out of IDLE
  logic        rr_prev = 1'b1;  // the synchronized line at the previous tick (D-017)
  int unsigned rr_k = 0;        // ticks since the detecting tick
  logic [1:0]  rr_v = '0;       // the samples at ticks 7 ([1]) and 8 ([0]) of the bit being voted
  int unsigned rr_nd = 0;       // bits decided: the start bit, 8 data, [parity], the first stop bit
  logic [9:1]  rr_dec = '0;     // the decided data bits [8:1] and the parity bit [9] (the bit's number in the frame)
  bit          rr_pen = 0, rr_podd = 0;   // the format taken at the detecting tick (D-065)
  int          rr_kind = 0;     // how the frame started: 0 an edge in IDLE, 1 the re-arm in STOP, 2 the re-arm in START
  int          rr_last = 0;     // how the last frame ended: 0 a good stop bit, 1 a false start, 2 a framing error
  bit          rr_en0 = 0;      // RX_EN 0 in a cycle since the detecting tick (the frame finishes, REQ-FUNC-011)
  bit          rr_fmt = 0;      // a format field written since the detecting tick (from the next frame, REQ-FUNC-012)
  bit [2:0]    rr_fmask = '0;   // which: {STOP2, PARITY_ODD, PARITY_EN}, each changed by a CTRL write since the detecting tick
  bit          rr_two = 0;      // the frame's STOP2 as the detecting tick starts (the receiver does not use it, REQ-ERR-011)
  int unsigned rr_cyc = 0;      // cycles since the detecting tick
  int unsigned rr_low = 0;      // ticks with the line 0 since the detecting tick (a false start's pulse length)
  int          rr_clr = -1;     // where RX_EN was cleared in this frame (a REQ-FUNC-011 cover bin), counted at its push
  bit          rr_fall_en = 0;  // RX_EN as the synchronized line fell (REQ-FUNC-010: cleared before the detecting tick)
  bit          rr_en_on = 0, rr_after_en = 0;   // RX_EN set between frames; the frame detected after it
  bit          rr_gap = 0, rr_gapf = 0;   // a parity field written between the line's fall and the detecting tick
                                // (REQ-FUNC-012); the frame it applies to
  logic        rs_d = 1'b1;     // rx_s in the previous cycle
  int unsigned rs_fall = 0;     // cycles since rx_s fell
  // the driver's scoreboard (run E): what each frame sent on uart_rx gives at its push strobe
  bit          sb_on = 0;       // compare every push strobe with the front of sbq (run E)
  logic [9:0]  sbq[$];          // expected entries {PE, FE, byte}
  int unsigned sbt[$];          // per entry: bit 0 a far-end burst (REQ-TIM-004), bit 1 mute after it (UB-03), bit 2 a spiked
                                // frame, bit 3 a frame after the false start (REQ-FUNC-020), bit 4 unused (back to back is read from the reference receiver's re-arm, rr_kind)
  bit          sb_mute = 0;     // pushes not compared until the bench clears it: after a second stop bit of 0 (REQ-ERR-011)
  // the ERR and TIM rows (session 14): what a later read, irq or tick is compared under
  bit          e1_arm = 0;      // a TXDATA write at full since the model TX queue last gained a byte (REQ-ERR-001)
  logic [1:0]  e1_kind = '0;    // the corners those writes met: [0] no shifter pop in the cycle, [1] a pop
  bit          e2_pend = 0;     // a TXDATA write at full since the last INT_STATUS read (REQ-ERR-002)
  bit          e2_clr = 0;      // TX_OVF cleared by a W1C write since it was last set
  int          e2_kind = -1;    // a write at full after such a clear, by corner, waiting for the read that shows it
  int          e3_kind = -1;    // an empty RXDATA read (0 no push, 1 a push in its cycle) waiting for its byte (REQ-ERR-003)
  bit          e3_st = 0;       // a STATUS read came after that empty read
  bit          e7_pend[9];      // an errored transfer since the last read of each register (REQ-ERR-007)
  bit          e7_irq = 0;      // an errored transfer and no legal one since: irq compared under REQ-ERR-007
  int unsigned e8_left = 0;     // reads left to the newest stored byte after an overrun (REQ-ERR-008)
  bit          e8_chain = 0, e8_prev = 0, e8_fp = 0;
  bit          e10_pend = 0;    // a dropped byte with an error bit since the last INT_STATUS read (REQ-ERR-010)
  bit          e10_irq = 0;     // the same, since the last INT_STATUS write: irq with FE, PE enabled under REQ-ERR-010
  int          e9_seq = 0;      // RX_OVR set, read, cleared, set again (REQ-ERR-009's cover)
  int          t2_last = 0;     // the last restart of the RX timeout count: 0 a stored byte, 1 a dropped byte, 2 a read
  bit          t1_fmt = 0;      // the limit changed by a CTRL write while counting (REQ-TIM-001's cover)
  bit          t1_prev = 0;     // the timeout condition in the previous cycle
  int unsigned t3_k = 0;        // cycles since the last baud tick (REQ-TIM-003)
  bit          t3_on = 0;       // a tick seen since reset: the intervals are compared from there
  bit          t3_int = 0;      // no load since the last tick: the interval is one divisor's
  localparam int unsigned E4_N = (ADDR_W < 12) ? (1 << ADDR_W) : 4096;   // REQ-ERR-004's swept window (D-079)
  bit          e4_rd[E4_N], e4_wr[E4_N];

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
  int unsigned f23_ver = 0, f23_rd = 0;
  // REQ-RST-001 (session 15): the cycles after a release, the first read of each register, the state a reset came on
  int          rs_age = 99;     // falling-edge samples with presetn high since the release; 0 in reset
  bit [8:0]    rs_pend = '0;    // per register: its first read after the reset is not yet made (a write clears all)
  bit          rs_xf = 1;       // the first Setup cycle after the release has been seen
  bit          rs_run = 0;      // the last sample was out of reset: rs_sn is its state
  bit [4:0]    rs_sn = '0;      // TX busy, RX busy, both FIFOs not empty, a sticky bit set, both lines high
  int unsigned crs[13], crs_mid = 0;   // the cover bins of REQ-RST-001 and the resets that came between clock edges
  bit [31:0]   p2_rd = '0, p2_wr = '0;   // REQ-PAR-002: the offsets (PADDR[4:0]) of errored reads and writes at no register
  bit          x_rst0 = 0, x_rrd = 0;    // SVA: in reset or its first cycle after; a first read after reset completes now
  logic [31:0] x_rexp = '0;              // and what it must return
  int unsigned g10[4];        // frame with RX_EN 0, drain read with RX_EN 0, cleared between edge and tick, set, received
  int unsigned g11[5];        // RX_EN cleared: cycle after the detecting tick, data, parity, stop bit, RX FIFO full
  int unsigned g12[5];        // TX frame, TX shortened with a byte queued, the pop cycle, RX frame, edge to tick
  int unsigned g12_tx[3], g12_rx[3];   // each format field {PARITY_EN, PARITY_ODD, STOP2} changed alone by a CTRL write during a TX frame (TX: counted when the next frame matches the reference)
                                       // with a byte queued, and during an RX frame whose push the reference and the scoreboard accept
  int unsigned g16_fc[72];    // REQ-FUNC-016: format (8N1 8E1 8O1 8N2 8E2 8O2) x byte class (00 FF 55 AA, one-hot 01..80) of the pushes
                              // the reference and the driver's scoreboard both accept
  int unsigned g16_b2b[6];    // the same pushes of frames sent with no idle time after the previous frame, per format
  int unsigned g16_pos[4];    // at BAUDDIV 4: cycles from the line's fall to its detecting tick
  int unsigned g16_spike = 0; // 0x00 with a one-tick high spike at tick 8 of a data bit, received as 0x00
  int unsigned g20[8], g20_then = 0;   // false starts by pulse length in ticks; a frame at once after the 7-tick pulse
  int unsigned g21[4];        // re-arm at 8N1, at 8E1, good stop bit with its tick-9 sample 1, re-arm at a false start
  int unsigned ge11[4];       // FE at 8N1, with parity, with STOP2; a second stop bit of 0 with FE 0 (UB-03)
  int unsigned ge12[2][2][2], ge12_off = 0;   // [odd parity][wrong parity bit][odd count of ones]; PARITY_EN 0
  int unsigned t4[6][6][2];   // REQ-TIM-004 bursts read back right: [rate][format][limit], counted by the bench
  int unsigned t4_pos[9];     // 230400 at 8N1 and 8E1: the first edge at every third cycle position between two ticks
  bit          t4_on = 0;     // REQ-TIM-004's matrix ran in this bench (its covers are reported)
  bit          rx_only = 0;   // run E alone ran in this bench (test apb_uart_rx): only its covers are reported
  bit          shard_on = 0;  // one shard of run E (+shard=k/n): raw bins (COVERBIN), judged on the union by shard_merge.py
  int unsigned ce1[2], ce2[2], ce3[2], ce5[6], ce6[2], ce7[12], ce8[6], ce9 = 0, ce10[3], ce13[4], ce14[4], ce15[3];
  int unsigned ct1[3], ct1s[3], ct1_rd = 0, ct1_fmt = 0, ct2[5], ct3[5];

  // cover bookkeeping across cycles
  bit          tag_head = 0;    // the head entry was pushed beside an empty read (REQ-IF-003)
  int          rd6_lvl = -1;    // level of the last RXDATA read, waiting for the next read (REQ-IF-006)
  bit          l2_push = 0;     // a read at level 2 was followed by a push (REQ-IF-006)
  int          rb_pair = -1;    // a pair under REQ-IF-011's state, waiting for its read-back
  bit [5:0]    rb_mask = '0;    // the readable registers but RXDATA read since the pair: STATUS, CTRL, BAUDDIV, INT_EN, INT_STATUS, VERSION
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
  wire         x_run = x_ok && presetn;   // what the SVA read: x_ok holds until the next falling edge, a reset may come before it
  bit          x_trk = 0;       // the TX frame tracker is on (not run A)
  logic [7:0]  x_int = '0, x_en = '0;
  logic [5:0]  x_st = '0;
  logic [31:0] x_baud = '0;
  logic [15:0] x_div = '0;
  bit          x_txen = 0, x_tfon = 0, x_tfbit = 1, x_pinbit = 1, x_tfen = 0, x_tffmt = 0, x_fp = 0;
  int unsigned x_rxlvl = 0;
  logic [9:0]  x_head = '0;
  bit          x_rx = 0, x_rb = 0, x_rxen = 0, x_rprev = 1, x_rp = 0, x_sp = 0;   // receiver (FUNC-b): reference on,
  int          x_rc = 0, x_re = 0;                // busy, RX_EN, previous sample, expected push, scoreboard compares;
  logic [9:0]  x_rd = '0, x_se = '0;              // the frame's class (miss_row, extra_row); expected entry, driver's
  bit          x_e1 = 0, x_e2 = 0, x_e3 = 0, x_e7 = 0, x_e7i = 0, x_e8 = 0, x_e10 = 0, x_e10i = 0, x_t2r = 0;   // ERR, TIM
  bit          x_t3 = 0, x_tick = 0;
  int unsigned x_txlvl = 0;
  logic [31:0] x_rbx = '0;      // the read-back an errored transfer must not have changed (REQ-ERR-007)

  function automatic int unsigned tmo_lim(input logic [31:0] c);   // four character times in ticks (D-061)
    return (c[uart_regs_pkg::CTRL_PARITY_EN_LSB] && c[uart_regs_pkg::CTRL_STOP2_LSB]) ? 768
         : (c[uart_regs_pkg::CTRL_PARITY_EN_LSB] || c[uart_regs_pkg::CTRL_STOP2_LSB]) ? 704 : 640;
  endfunction

  function automatic bit rxq_has(input logic [7:0] b);   // for the bench's stimulus (REQ-FUNC-002's unique byte)
    foreach (rxq[i]) if (8'(rxq[i]) == b) return 1'b1;
    return 1'b0;
  endfunction

  // run E's driver: a frame it sends and the entry its push strobe must carry; t: bit 0 a far-end burst, bit 1 mute
  // the scoreboard after it (UB-03), bit 2 the spiked 0x00, bit 3 the frame right after a 7-tick pulse
  function automatic void sb_add(input logic [7:0] b, input bit pe, input bit fe, input int unsigned t);
    sbq.push_back({pe, fe, b});
    sbt.push_back(t);
  endfunction
  // a check the bench makes on what it read (REQ-TIM-004's RXDATA reads), counted and reported under its row
  function automatic void ext_chk(input string row, input bit c, input string msg);
    `R_CHECK(row, c, msg)
  endfunction

  // the row of a receiver mismatch, from the class of the frame as the cycle starts (x_rc, x_re below): a frame the
  // reference has and the DUT lacks, by what that frame saw; a frame or push the DUT has and the reference lacks, by
  // what came before it
  function automatic string miss_row(input int c);
    case (c)
      1: return "REQ-FUNC-011";       // RX_EN 0 since the detecting tick
      2: return "REQ-FUNC-012";       // a parity field written since the detecting tick
      3: return "REQ-FUNC-021";       // started by a re-arm
      default: return "REQ-FUNC-016";
    endcase
  endfunction
  function automatic string extra_row(input int c);
    case (c)
      1: return "REQ-FUNC-010";       // RX_EN 0
      2: return "REQ-FUNC-020";       // after a false start
      3: return "REQ-FUNC-021";       // after a framing error
      default: return "REQ-FUNC-016";
    endcase
  endfunction

  function automatic int unsigned ones(input logic [7:0] v);
    int unsigned n = 0;
    for (int i = 0; i < 8; i++) n += int'(v[i]);
    return n;
  endfunction

  // Independent model of the external RX pin synchronizer. Clock it in the
  // UART domain, matching u_rx_pin_sync; its output is used after loopback
  // clears so a stuck DUT mux cannot become the expected value.
  always @(posedge clk_uart or negedge presetn) begin
    if (!presetn) begin rx_pin_meta_m <= 1'b1; rx_pin_sync_m <= 1'b1; end
    else begin rx_pin_meta_m <= uart_rx; rx_pin_sync_m <= rx_pin_meta_m; end
  end

  always @(negedge pclk) begin : cycle
    int          r, p, lvl, tlvl, wvl, thr, bi;
    logic        acc, done, legal, rd_rx, wr_tx, keep, uart_keep, ovr, ovf0, ld, tx_en_m, tf_end, done_ev, en_clr, fmt_chg, tx_full_m;
    logic        tx_write_accept, tx_pop_accept, rx_full_source;
    logic        m_tmo_restart_now;
    logic [9:0]  head;
    logic [7:0]  nxt, msk;
    logic [7:3]  sets;        // PCLK-visible TX_DONE, PE, FE, RX_OVR, TX_OVF sets this cycle
    logic [7:3]  clr;
    logic        tx_done_pclk;
    int          dt, dr;       // DUT TX and RX FIFO levels (covers only)
    logic        rx_en_m, busy0, xp, rb, rfmt, rclr;
    logic [2:0]  rfld;           // the format fields a completing CTRL write changes: {STOP2, PARITY_ODD, PARITY_EN}
    logic [9:0]  xd, se;
    logic [2:0]  xmask;                  // the pushed frame's format as the reference saw it at the push: fields written in it,
    bit          xtwo, xpen, xpodd, xb2b;   // its STOP2, PARITY_EN, PARITY_ODD, and whether it started by the re-arm in the previous frame's STOP (D-078)
    logic [7:0]  rbyte;
    int          st;
    logic [3:0]  stg;
    int          fc, bc;
    string       rrow;
    logic [31:0] exp, st_exp, int_exp;
    string       row;
    logic        e_un, e_ro, e_wo, e_b0, e_thr, e1_0, oth, rst_tmo;
    int unsigned lim;
    logic [31:0] rb_exp;
    logic ctrl_req_old, ctrl_ack_old, ctrl_req_meta_old, ctrl_req_sync_old, ctrl_ack_meta_old;
    logic baud_req_old, baud_ack_old, baud_req_meta_old, baud_req_sync_old, baud_ack_meta_old;
    logic loopback_next, rx_ref_line;
    if (presetn !== 1'b1) begin
      rxq.delete(); rxq_row.delete(); txq.delete(); mon_rx.delete(); str_rx.delete(); tq.delete();
      rx_uart_read_s0 = 0; rx_uart_read_s1 = 0; rx_uart_read_s2 = 0;
      rx_uart_writes = 0; rx_uart_reads = 0;
      rx_pclk_visible = 0; rx_write_pipe = '0;
      foreach (rx_write_data_pipe[i]) begin
        rx_write_data_pipe[i] = '0;
        rx_write_row_pipe[i] = RX_ROW_NORMAL;
      end
      rx_full_meta = 0; rx_full_pclk = 0;
      tx_m = 0; tx_uart_m = 0; tx_writes = 0; tx_pops_visible = 0;
      tx_write_pipe = '0; tx_pop_pipe = '0;
      m_ctrl = uart_regs_pkg::CTRL_RST; m_ctrl_u = 17'(uart_regs_pkg::CTRL_RST);
      m_ctrl_payload = 17'(uart_regs_pkg::CTRL_RST); m_ctrl_sent = 17'(uart_regs_pkg::CTRL_RST);
      m_ctrl_u_loopback = 17'(uart_regs_pkg::CTRL_RST); m_ctrl_u_pre = 17'(uart_regs_pkg::CTRL_RST);
      m_ctrl_req = 0; m_ctrl_ack = 0; m_ctrl_req_meta = 0; m_ctrl_req_sync = 0;
      m_ctrl_ack_meta = 0; m_ctrl_ack_sync = 0; m_ctrl_cdc_state = CTRL_CDC_IDLE;
      m_baud = uart_regs_pkg::BAUDDIV_RST; m_en = 32'h0;
      m_sticky = '0; tx_done_event_pipe = '0;
      last_v = 0; tag_head = 0; rd6_lvl = -1; l2_push = 0; rb_pair = -1; rb_mask = '0; unn_reg = -1;
      prev_done = 0; m_pend = 0; m_div = 16'(uart_regs_pkg::BAUDDIV_RST);
      m_sent = 16'(uart_regs_pkg::BAUDDIV_RST); m_baud_payload = 16'(uart_regs_pkg::BAUDDIV_RST);
      m_baud_req = 0; m_baud_ack = 0; m_baud_req_meta = 0; m_baud_req_sync = 0;
      m_baud_ack_meta = 0; m_baud_ack_sync = 0; m_baud_done = 0; m_baud_cdc_state = BAUD_CDC_IDLE;
      tx_idle_prev = 1; rx_idle_prev = 1; m_loopback = 0; lb_postclear_pending = 0;
      lb_ctrl_read_pending = 0; m_uart_rx_prev = 1'b1; tf_pin_loopback = 0;
      m_tx_line_expected = 1'b1;
      // Coverage belongs to the whole bench, not one reset epoch. Run F
      // executes before later directed resets, so initialize these counters
      // once and preserve them when the DUT is reset again.
      if (!loopback_cov_initialized) begin
        foreach (f14_formats[i]) f14_formats[i] = 0;
        f14_noise_edges = 0; f14_postclear = 0;
        f22_deferred = 0; f22_read_held = 0; f22_set_idle = 0; f22_clear_idle = 0;
        loopback_cov_initialized = 1;
      end
      m_tmo = 0; tmo_meta = 0; tmo_pclk = 0; tmo_event_hold = 0;
      m_tmo_restart_pipe = '0; m_tmo_restart_pending = 0;
      tf_on = 0; lt_on = 0; f15_arm = 0;
      ccyc = 0; fp_left = 0; rd_err = 0; baud_wr = 0; baud_zero = 0; baud_any = 0; f8_arm = 0; ver_wr = 0; live_w1 = 0; m_prev2 = 0;
      foreach (w1c_pend[i]) begin w1c_pend[i] = -1; meet_pend[i] = 0; end
      x_ok = 0;
      rr_busy = 0; rr_idle = 0; rr_thr = -1; rr_b2bf = 0; rr_prev = 1'b1; rr_last = 0; rr_en_on = 0; rs_d = 1'b1; rs_fall = 0; sbq.delete(); sbt.delete();
      sb_mute = 0;
      e1_arm = 0; e1_kind = '0; e2_pend = 0; e2_clr = 0; e2_kind = -1; e3_kind = -1; e3_st = 0; e7_irq = 0; e8_left = 0;
      e8_chain = 0; e8_prev = 0; e8_fp = 0; e10_pend = 0; e10_irq = 0; e9_seq = 0; t2_last = 0; t1_fmt = 0;
      t1_prev = 0; t3_k = 0; t3_on = 0; t3_int = 0;
      foreach (e7_pend[i]) e7_pend[i] = 0;
      x_e1 = 0; x_e2 = 0; x_e3 = 0; x_e7 = 0; x_e7i = 0; x_e8 = 0; x_e10 = 0; x_e10i = 0; x_t2r = 0; x_t3 = 0;
      // REQ-RST-001: in reset uart_tx is high, irq low and both state machines in IDLE; the state the reset came on
      if (rs_run) begin
        if (rs_sn[0]) crs[0]++;
        if (rs_sn[1]) crs[1]++;
        if (rs_sn[3]) crs[2]++;
        if (rs_sn[2]) crs[3]++;
        if (rs_sn[4] && !rs_sn[0] && !rs_sn[1] && rs_sn[2] && rs_sn[3]) crs[4]++;
      end
      rs_run = 0; rs_age = 0; rs_xf = 0; x_rst0 = 1; x_rrd = 0;
      rs_pend = '0;
      rs_pend[R_ST] = 1; rs_pend[R_CTRL] = 1; rs_pend[R_BAUD] = 1; rs_pend[R_EN] = 1; rs_pend[R_INT] = 1;
      `R_CHECK("REQ-RST-001", uart_tx === 1'b1 && irq === 1'b0 && tx_idle === 1'b1 && rx_idle === 1'b1,
               $sformatf("in reset: uart_tx %b, irq %b, TX IDLE %b, RX IDLE %b", uart_tx, irq, tx_idle, rx_idle))
    end else begin
      // The DUT loopback register samples the pre-edge applied CTRL value.
      // Keep that value separate because the mailbox model below can advance
      // m_ctrl_u on this PCLK checker edge, half a UART edge before ctrl_u's
      // nonblocking update is visible to loopback_q.
      m_ctrl_u_pre = m_ctrl_u;
      // loopback_q uses the old applied CTRL value and only updates when both
      // engines were IDLE as this UART edge began. Never sample the DUT output
      // as expected state.
      loopback_next = m_loopback;
      if (tx_idle_prev && rx_idle_prev)
        loopback_next = m_ctrl_u_loopback[uart_regs_pkg::CTRL_LOOPBACK_LSB];
      if (m_loopback && !loopback_next) lb_postclear_pending = 1;
      if (m_loopback != loopback_next) begin
        if (loopback_next) f22_set_idle++;
        else f22_clear_idle++;
      end
      m_loopback = loopback_next;
      `R_CHECK("REQ-FUNC-022", loopback_active === m_loopback,
               $sformatf("held LOOPBACK %b, model %b (applied CTRL %b, prior TX/RX IDLE %b%b)",
                         loopback_active, m_loopback, m_ctrl_u[uart_regs_pkg::CTRL_LOOPBACK_LSB],
                         tx_idle_prev, rx_idle_prev))
      assert (ctrl_applied === m_ctrl_u)
        else $fatal(1, "CTRL CDC reference mismatch: DUT %h, model %h", ctrl_applied, m_ctrl_u);
      acc   = psel && penable;
      done  = acc && pready;
      r     = reg_of(paddr);
      p     = pair_of(pwrite, r);
      legal = legal_of(pwrite, r, pwdata);
      // A byte enters the PCLK-visible queue only when its accepted write
      // pointer has completed the same three-checker-edge crossing.
      if (rx_write_pipe[2]) begin
        rxq.push_back(rx_write_data_pipe[2]);
        rxq_row.push_back(rx_write_row_pipe[2]);
      end
      assert (rxq_row.size() == rxq.size()) else $fatal(1, "RX model provenance queue size mismatch");
      lvl   = rxq.size();
      if (!strobe_run) m_tmo_restart_pending += int'(m_tmo_restart_pipe[2]);
      tlvl  = int'(tx_m);
      // Keep APB-visible occupancy separate from UART-side occupancy. A pop
      // affects STATUS only after its accepted read pointer crosses back.
      wvl = int'(tx_writes - tx_pops_visible);
      tx_m = wvl;
      tx_full_m = (wvl == DEPTH);
      ovf0  = m_sticky[3];      // TX_OVF as the cycle starts
      dt    = int'(tx_lvl);
      dr    = int'(rx_lvl);
      rd_rx = done && !pwrite && r == R_RX;
      rx_pclk_visible += int'(rx_write_pipe[2]);
      // RXDATA reads cross the PCLK/UART pointer synchronizer before the
      // independent model consumes one restart token at a baud tick.
      m_tmo_restart_now = strobe_run ? rd_rx : (tick && m_tmo_restart_pending > 0);
      // rx_uart_read_s2 is the read-pointer token visible to the UART write
      // domain on this edge. Include it before deciding whether the current
      // UART push is accepted, then consume it once in the state update below.
      uart_keep = rx_push && ((rx_uart_writes - rx_uart_reads - int'(rx_uart_read_s2)) < DEPTH);
      // Snapshot the independent UART full source before this checker edge
      // advances the read-pointer token. The RTL synchronizer samples this
      // pre-edge source with nonblocking semantics; its new q is visible later.
      rx_full_source = ((rx_uart_writes - (rx_uart_reads + int'(rx_uart_read_s2))) == DEPTH);
      wr_tx = done && pwrite && r == R_TX;
      tx_write_accept = wr_tx && !tx_full_m;
      tx_pop_accept = tx_pop && (tx_uart_m > 0);
      thr   = int'(m_ctrl[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]);
      tx_en_m = m_ctrl_u[uart_regs_pkg::CTRL_TX_EN_LSB];
      // Predict the upcoming UART-domain apply from the independent four-phase
      // mailbox state. The destination applies on this edge; its ack becomes
      // observable only afterward, so using the ack rise here labels the load
      // one checker cycle late.
      `R_CHECK("REQ-FUNC-004", baud_mailbox_req === m_baud_req && baud_mailbox_ack === m_baud_ack
               && baud_mailbox_done === m_baud_done,
               $sformatf("BAUD mailbox pins req/ack/done %b%b%b, model %b%b%b",
                         baud_mailbox_req, baud_mailbox_ack, baud_mailbox_done,
                         m_baud_req, m_baud_ack, m_baud_done))
      ld = m_baud_req_sync && !m_baud_ack && tx_idle && rx_idle;
      // the registers as the cycle starts (the model of REQ-FUNC-001, -006, -017 to -019)
      lim     = tmo_lim(32'(m_ctrl_u));                     // timeout format from UART-applied CTRL (D-061)
      tmo_event_hold = (m_tmo >= lim) && (rx_push || m_tmo_restart_now) && (rx_pclk_visible > 0);
      int_exp = 32'({m_sticky, (tmo_pclk || tmo_event_hold) && rx_pclk_visible > 0, rx_pclk_visible >= thr, wvl == 0});
      st_exp  = 32'({m_pend, wvl == 0 && tx_idle_prev, rx_full_pclk,
                     rx_pclk_visible == 0, tx_full_m, wvl == 0});
      msk     = int_exp[7:0] & m_en[7:0];
      // REQ-RST-001: the first cycle after the release is still in reset; the first Setup cycle after it; the first
      // read of each register returns its reset value (a write first ends the claim: the value is then the write's)
      if (rs_age < 8) rs_age++;
      x_rst0 = (rs_age == 1);
      if (rs_age == 1)
        `R_CHECK("REQ-RST-001", uart_tx === 1'b1 && irq === 1'b0 && tx_idle === 1'b1 && rx_idle === 1'b1,
                 $sformatf("first cycle after reset: uart_tx %b, irq %b, TX IDLE %b, RX IDLE %b", uart_tx, irq, tx_idle, rx_idle))
      if (psel && !penable && !rs_xf) begin
        rs_xf = 1;
        if (rs_age == 3) crs[pwrite ? 7 : 6]++;               // Setup at the second edge with presetn high (D-098)
      end
      x_rrd = 0;
      if (done && pwrite) rs_pend = '0;
      else if (done && !pwrite && r < R_NONE && rs_pend[r]) begin
        rs_pend[r] = 1'b0;
        case (r)
          R_ST:    x_rexp = 32'h15;
          R_CTRL:  x_rexp = 32'(1) << uart_regs_pkg::CTRL_RX_THR_LSB;
          R_BAUD:  x_rexp = 32'd54;
          R_EN:    x_rexp = 32'h0;
          default: x_rexp = 32'h01;                              // INT_STATUS
        endcase
        x_rrd = 1;
        crs[(r == R_ST) ? 8 : (r == R_CTRL) ? 9 : (r == R_BAUD) ? 10 : (r == R_EN) ? 11 : 12]++;
        `R_CHECK("REQ-RST-001", prdata === x_rexp, $sformatf("first read of %h after reset: %h, expected %h", paddr, prdata, x_rexp))
      end
      rs_run = 1;
      rs_sn = {uart_tx === 1'b1 && uart_rx === 1'b1, rxq.size() > 0 && int'(tx_m) > 0, |m_sticky, !rx_idle, !tx_idle};
      // REQ-PAR-002: the offsets of PADDR[4:0] with no register, read and written, each errored
      if (done && r == R_NONE && ADDR_W == 5) begin
        if (pwrite) p2_wr[paddr[4:0]] = 1'b1; else p2_rd[paddr[4:0]] = 1'b1;
        `R_CHECK("REQ-PAR-002", pslverr === 1'b1, $sformatf("PSLVERR %b at %h, an offset of 5 bits with no register", pslverr, paddr))
      end
      if (done && !pwrite && r == R_VER) f23_rd++;
      x_ok = 1; x_trk = !strobe_run; x_int = int_exp[7:0]; x_en = m_en[7:0]; x_st = st_exp[5:0]; x_baud = m_baud;
      x_div = m_div; x_txen = tx_en_m; x_tfon = tf_on; x_tfbit = tf_on ? tf_bits[int'(tf_nt / 16)] : 1'b1;
      x_pinbit = m_loopback || x_tfbit;
      x_tfen = tf_en; x_tffmt = tf_fmt; x_fp = fp_left > 0; x_rxlvl = lvl; x_head = (lvl > 0) ? rxq[0] : 10'h0;

      // REQ-FUNC-007: irq is the OR of the eight sources, each masked by its INT_EN bit
      `R_CHECK("REQ-FUNC-007", irq === |msk, $sformatf("irq %b, sources %b, INT_EN %b", irq, int_exp[7:0], m_en[7:0]))
      // Keep the sampled PCLK-visible stage for this check, then model the
      // next independent source/synchronizer state for the following edge.
      // The held source was included only for this comparison; apply restart
      // to the following expected state.
      tmo_event_hold = 1'b0;
      tmo_pclk = tmo_meta;
      tmo_meta = (m_tmo >= tmo_lim(32'(m_ctrl_u)));
      // REQ-FUNC-004: the divisor in use is the held value from the cycle after each load cycle, and changes at no other
      `R_CHECK("REQ-FUNC-004", div_use === m_div, $sformatf("divisor in use %0d, model %0d (held %0d, pending %b)",
               div_use, m_div, m_baud[15:0], m_pend))

      // ---- the ERR and TIM rows, from their cells (session 14) ----
      // the reasons a completing transfer is errored, decoded from the pins; each one's PSLVERR under its own row
      e_un  = done && r == R_NONE;                                          // REQ-ERR-004, offsets with PADDR[1:0] not 0 too
      e_ro  = done && pwrite && (r == R_RX || r == R_ST || r == R_VER);    // REQ-ERR-005
      e_wo  = done && !pwrite && r == R_TX;                                 // REQ-ERR-006
      e_b0  = done && pwrite && r == R_BAUD && pwdata[15:0] == 16'h0;       // REQ-ERR-014
      e_thr = done && pwrite && r == R_CTRL && (pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9] == 9'd0 || 32'(pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]) > DEPTH);   // REQ-ERR-015
      if (e_un)  `R_CHECK("REQ-ERR-004", pslverr === 1'b1, $sformatf("PSLVERR %b on a %s of %h, an offset with no register",
                          pslverr, pwrite ? "write" : "read", paddr))
      if (e_ro)  `R_CHECK("REQ-ERR-005", pslverr === 1'b1, $sformatf("PSLVERR %b on a write to read-only %h", pslverr, paddr))
      if (e_wo)  `R_CHECK("REQ-ERR-006", pslverr === 1'b1, $sformatf("PSLVERR %b on a TXDATA read", pslverr))
      if (e_b0)  `R_CHECK("REQ-ERR-014", pslverr === 1'b1, $sformatf("PSLVERR %b on a BAUDDIV write of %h (DIV 0)", pslverr, pwdata))
      if (e_thr) `R_CHECK("REQ-ERR-015", pslverr === 1'b1, $sformatf("PSLVERR %b on a CTRL write of %h (RX_THR %0d)", pslverr,
                          pwdata, pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]))
      // REQ-ERR-007: the first read of each register after an errored transfer returns what the model holds (the model
      // makes no change for an errored transfer); irq likewise until the next legal transfer completes
      case (r)
        R_RX:   rb_exp = (lvl > 0) ? 32'(rxq[0]) : 32'h0;
        R_ST:   rb_exp = st_exp;
        R_CTRL: rb_exp = m_ctrl;
        R_BAUD: rb_exp = m_baud;
        R_EN:   rb_exp = m_en;
        R_INT:  rb_exp = int_exp;
        R_VER:  rb_exp = VER_EXP;
        default: rb_exp = 32'h0;
      endcase
      x_e7 = done && !pwrite && legal && e7_pend[r]; x_rbx = rb_exp; x_e7i = e7_irq;
      if (x_e7) `R_CHECK("REQ-ERR-007", prdata === rb_exp, $sformatf("read of %h after an errored transfer: %h, model %h",
                         paddr, prdata, rb_exp))
      if (done && !pwrite && legal) e7_pend[r] = 0;
      if (e7_irq) `R_CHECK("REQ-ERR-007", irq === |msk, $sformatf("irq %b after an errored transfer, sources %b, INT_EN %b",
                           irq, int_exp[7:0], m_en[7:0]))
      // irq with only one row's INT_EN bits set, under that row (REQ-ERR-002, -009, -010, -013, REQ-TIM-001, -002)
      x_e10i = m_en[7:0] == 8'h60 && e10_irq; x_t2r = t2_last != 0;
      case (m_en[7:0])
        8'h08: `R_CHECK("REQ-ERR-002", irq === int_exp[3], $sformatf("irq %b, TX_OVF %b (INT_EN 0x08)", irq, int_exp[3]))
        8'h10: `R_CHECK("REQ-ERR-009", irq === int_exp[4], $sformatf("irq %b, RX_OVR %b (INT_EN 0x10)", irq, int_exp[4]))
        8'h20, 8'h40, 8'h60:
          if (x_e10i) `R_CHECK("REQ-ERR-010", irq === |msk, $sformatf("irq %b after a dropped byte with an error, FE PE %b",
                                irq, int_exp[6:5]))
          else `R_CHECK("REQ-ERR-013", irq === |msk, $sformatf("irq %b, FE PE %b, INT_EN %b", irq, int_exp[6:5], m_en[7:0]))
        8'h04:
          if (x_t2r) `R_CHECK("REQ-TIM-002", irq === int_exp[2], $sformatf("irq %b, timeout %b (count %0d of %0d, RX level %0d; last restart %s)",
                               irq, int_exp[2], m_tmo, tmo_lim(32'(m_ctrl_u)), lvl, (t2_last == 1) ? "a dropped byte" : "a read"))
          else `R_CHECK("REQ-TIM-001", irq === int_exp[2], $sformatf("irq %b, timeout %b (count %0d of %0d, RX level %0d)",
                         irq, int_exp[2], m_tmo, tmo_lim(32'(m_ctrl_u)), lvl))
        default: ;
      endcase
      // INT_STATUS reads: TX_OVF after a write at full, RX_OVR, and FE, PE (REQ-ERR-010 after a dropped byte with an
      // error, else REQ-ERR-013)
      x_e2 = e2_pend; x_e10 = e10_pend;
      if (done && !pwrite && legal && r == R_INT) begin
        if (e2_pend) `R_CHECK("REQ-ERR-002", prdata[3] === int_exp[3], $sformatf("INT_STATUS.TX_OVF %b after a write at full, model %b",
                              prdata[3], int_exp[3]))
        `R_CHECK("REQ-ERR-009", prdata[4] === int_exp[4], $sformatf("INT_STATUS.RX_OVR %b, model %b", prdata[4], int_exp[4]))
        if (e10_pend) `R_CHECK("REQ-ERR-010", prdata[6:5] === int_exp[6:5], $sformatf("INT_STATUS PE FE %b after a dropped byte, model %b",
                               prdata[6:5], int_exp[6:5]))
        else `R_CHECK("REQ-ERR-013", prdata[6:5] === int_exp[6:5], $sformatf("INT_STATUS PE FE %b, model %b", prdata[6:5], int_exp[6:5]))
        if (e2_kind >= 0 && int_exp[3]) begin ce2[e2_kind]++; e2_kind = -1; end
        if (e9_seq == 1 && int_exp[4]) e9_seq = 2;
        e2_pend = 0; e10_pend = 0;
      end
      // REQ-ERR-003: after an empty RXDATA read, the STATUS read's RX flags and the read of the next byte
      x_e3 = e3_kind >= 0;
      if (done && !pwrite && legal && r == R_ST && e3_kind >= 0) begin
        `R_CHECK("REQ-ERR-003", prdata[3:2] === st_exp[3:2], $sformatf("STATUS RX full, empty %b after an empty read, model %b (RX level %0d)",
                 prdata[3:2], st_exp[3:2], lvl))
        e3_st = 1;
      end
      if (rd_rx && lvl > 0 && e3_kind >= 0) begin
        `R_CHECK("REQ-ERR-003", prdata[9:0] === rxq[0], $sformatf("RXDATA %h after an empty read, model %h", prdata[9:0], rxq[0]))
        if (e3_st) ce3[e3_kind]++;
        e3_kind = -1;
      end
      // REQ-TIM-003: a tick when the cycles since the last tick reach the divisor in use (between loads every N cycles;
      // across a load after max(N, c + 1), D-074), from the first tick after reset
      x_t3 = t3_on; x_tick = t3_on && (t3_k + 1 >= 32'(m_div));
      if (t3_on) `R_CHECK("REQ-TIM-003", tick === x_tick, $sformatf("baud tick %b, expected %b (cycle %0d since the last tick, divisor in use %0d)",
                          tick, x_tick, t3_k + 1, m_div))
      // Count a load-to-lower-divisor at the mailbox-apply edge, before a
      // coincident tick resets t3_k. m_div is still the pre-edge divisor here.
      if (ld && t3_on && m_sent < m_div && t3_k + 1 > 32'(m_sent)) ct3[4]++;
      if (tick) begin
        if (t3_on && t3_int) begin
          if (m_div == 16'd1) ct3[0]++;
          if (m_div == 16'd2) ct3[1]++;
          if (m_div >= 16'd1000 && m_div < 16'hFFFF) ct3[2]++;
          if (m_div == 16'hFFFF) ct3[3]++;
        end
        t3_k = 0; t3_on = 1; t3_int = 1;
      end else t3_k++;
      if (ld) t3_int = 0;
      e1_0 = e1_arm; x_e1 = e1_arm; x_txlvl = tlvl;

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

      // RX: REQ-IF-003, -005, -006, REQ-FUNC-002, -003, REQ-ERR-008
      x_e8 = (lvl > 0 && rxq_row[0] == RX_ROW_OVERRUN);
      if (rd_rx && lvl == 0) e3_kind = rx_push ? 1 : 0;      // REQ-ERR-003: an empty read (its STATUS read and byte follow)
      if (rd_rx && lvl == 0) e3_st = 0;
      if (rd_rx) begin
        if (lvl == 0) begin
          `R_CHECK("REQ-IF-003", prdata === 32'h0, $sformatf("empty RXDATA read returned %h", prdata))
          if (!rx_push) c3_nopush++;
          if (last_v && last_rd != 8'h0) c3_after_nz++;
          if (rx_push) c4_emptypush++;
        end else begin
          head = rxq[0];
          nxt  = (lvl >= 2) ? 8'(rxq[1]) : 8'h0;      // a cast, not a select: Icarus 13.0 selects no bits of an element
          if (fp_left > 0 || rxq_row[0] == RX_ROW_FULL_POP) row = "REQ-FUNC-002";
          else if (rxq_row[0] == RX_ROW_OVERRUN) row = "REQ-ERR-008";
          else row = "REQ-IF-005";
          if (prdata[7:0] === head[7:0]) `R_CHECK(row, 1'b1, "")
          else if (fp_left == 0 && e8_left == 0 && ((lvl >= 2 && prdata[7:0] === nxt) || (last_v && prdata[7:0] === last_rd)))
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
          if (e8_left > 0) e8_left--;
          void'(rxq.pop_front());
          void'(rxq_row.pop_front());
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
      // One UART-domain acceptance result drives all consequences of this
      // push. PCLK-visible occupancy/full is a separate synchronized view.
      ovr  = rx_push && !uart_keep;
      keep = uart_keep;
      // REQ-ERR-008 to -010, -013: an overrun (the next DEPTH reads are compared under REQ-ERR-008) and the stored errors
      if (ovr) begin
        ce8[0]++;
        if (e8_chain) ce8[1]++;                               // several in a row: no read and no stored byte between
        if (rx_push_data[7:0] != 8'(rxq[DEPTH-1])) ce8[2]++;  // a cast (Icarus 13.0)
        if (e8_fp) ce8[4]++;                                  // the first completion after a read of a full FIFO with a push
        e8_left = DEPTH; e8_chain = 1;
        // Attribute preservation checks to the bytes already accepted before
        // this overrun. Later accepted writes keep their own normal data-row
        // provenance and cannot make an unrelated dropped write look like an
        // overrun overwrite.
        foreach (rxq_row[i])
          if (rxq_row[i] == RX_ROW_NORMAL) rxq_row[i] = RX_ROW_OVERRUN;
        foreach (rx_write_row_pipe[i])
          if (rx_write_pipe[i] && rx_write_row_pipe[i] == RX_ROW_NORMAL)
            rx_write_row_pipe[i] = RX_ROW_OVERRUN;
        if (rx_push_data[9:8] != 2'b00) begin
          e10_pend = 1; e10_irq = 1;
          if (m_sticky[6:5] == 2'b00) ce10[int'(rx_push_data[9:8]) - 1]++;
        end
        if (e9_seq == 3) ce9++;
        if (e9_seq == 0 || e9_seq == 3) e9_seq = 1;
      end
      if (e8_prev && rd_rx) ce8[3]++;                          // an overrun in the cycle before a completing read
      e8_prev = ovr;
      if (rx_push) e8_fp = 0;
      if (rd_rx && lvl == DEPTH && rx_push) begin e8_fp = 1; ce8[5]++; end   // full/read/push overlap; CDC mode overruns
      if (keep || rd_rx) e8_chain = 0;
      if (keep && rx_push_data[9:8] != 2'b00) begin
        if (rx_push_data[9:8] == 2'b01) ce13[0]++;
        if (rx_push_data[9:8] == 2'b10) ce13[1]++;
        if (rx_push_data[9:8] == 2'b11) ce13[2]++;
        if ((rx_push_data[9:8] & {m_sticky[6], m_sticky[5]}) != 2'b00) ce13[3]++;   // a set while the bit is set
      end
      if (rx_push && fp_left > 0) fp_push = 1;
      if (uart_keep) rx_uart_writes++;
      if (keep) begin
        // REQ-FUNC-002: a push beside a read at full, nonzero and unlike every entry: the next DEPTH reads drain to it
        if (rd_rx && lvl == DEPTH && rx_push_data[7:0] != 8'h0) begin
          fp_left = DEPTH; fp_push = 0;
          foreach (rxq[i]) if (8'(rxq[i]) == rx_push_data[7:0]) fp_left = 0;   // a cast (Icarus 13.0)
        end
        if (rd_rx && lvl == 0) tag_head = 1;
        if (rd6_lvl == 2) l2_push = 1;
      end
      begin
        rx_uart_reads += int'(rx_uart_read_s2);
        rx_uart_read_s2 = rx_uart_read_s1;
        rx_uart_read_s1 = rx_uart_read_s0;
        rx_uart_read_s0 = rd_rx && lvl > 0;
        m_tmo_restart_pipe = {m_tmo_restart_pipe[1:0], rd_rx};
      end
      rx_write_pipe = {rx_write_pipe[1:0], keep};
      if (rd_rx && rx_pclk_visible > 0) rx_pclk_visible--;
      rx_full_pclk = rx_full_meta;
      rx_full_meta = rx_full_source;
      rx_write_data_pipe[2] = rx_write_data_pipe[1];
      rx_write_data_pipe[1] = rx_write_data_pipe[0];
      rx_write_data_pipe[0] = keep ? rx_push_data : '0;
      rx_write_row_pipe[2] = rx_write_row_pipe[1];
      rx_write_row_pipe[1] = rx_write_row_pipe[0];
      if (keep && rd_rx && rx_full_pclk && !rx_full_source)
        rx_write_row_pipe[0] = RX_ROW_STALE_FULL;
      else if (keep && rd_rx && lvl == DEPTH)
        rx_write_row_pipe[0] = RX_ROW_FULL_POP;
      else
        rx_write_row_pipe[0] = RX_ROW_NORMAL;
      if (rx_push && lc_on) str_rx.push_back(rx_push_data[7:0]);

      // TX: REQ-IF-007
      if (e1_0) rrow = "REQ-ERR-001"; else rrow = "REQ-IF-007";
      if (tx_pop && !strobe_run) `R_CHECK(rrow, tx_pop_accept, $sformatf("shifter pop with no UART-visible model entry (DUT level %0d)", dt))
      if (wr_tx) begin
        c2_bin[(dt == 0) ? 0 : (dt < int'(DEPTH) - 1) ? 1 : (dt == DEPTH - 1) ? 2 : 3]++;
        // a cover counts only where its checks run (I1-501): REQ-IF-001/-002 off run A (tx_pop there is the bench's forced
        // stimulus and the pop check is under !strobe_run), REQ-IF-007's levels and its pop corner with the line
        // monitors that compare the pin (lc_on, run C)
        if (dt == DEPTH && !strobe_run) c1_txfull++;
        if (dt == DEPTH && tx_pop && !strobe_run) c2_fullpop++;
        if (!tx_full_m) begin
          txq.push_back(pwdata[7:0]);
          tq.push_back(pwdata[7:0]);
          if (lc_on) c7_lvl[tlvl]++;
          if (tlvl == DEPTH - 1 && tx_pop && lc_on) c7_pop++;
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
      if (tf_fmt) row = "REQ-FUNC-012";
      else if (tf_en) row = "REQ-FUNC-009";
      else if (e1_0) row = "REQ-ERR-001";                    // after a write at full, before the queue gains a byte
      else row = "REQ-FUNC-015";
      if (!strobe_run) begin
        if (tf_on) begin
          bi = int'(tf_nt / 16);
          `R_CHECK(row, tx_serial === tf_bits[bi], $sformatf("internal TX %b in bit %0d of %0d of the frame %b (tick %0d)",
                   tx_serial, bi, tf_nb, tf_bits, tf_nt))
          if (m_loopback) tf_pin_loopback = 1;
          `R_CHECK(row, uart_tx === (m_loopback ? 1'b1 : tf_bits[bi]),
                   $sformatf("uart_tx %b in bit %0d of %0d (loopback %b, expected frame %b)",
                             uart_tx, bi, tf_nb, m_loopback, tf_bits[bi]))
          if (m_loopback)
            `R_CHECK("REQ-FUNC-014", uart_tx === 1'b1,
                     $sformatf("uart_tx %b while modeled loopback is active", uart_tx))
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
          if (!tx_en_m && !tx_pop) rrow = "REQ-FUNC-008"; else if (e1_0) rrow = "REQ-ERR-001"; else rrow = "REQ-FUNC-015";
          `R_CHECK(rrow, tx_serial === 1'b1 && uart_tx === 1'b1,
                   $sformatf("TX internal %b, pin %b with no frame in flight (TX_EN %b)", tx_serial, uart_tx, tx_en_m))
        end
        if (tick && !tx_pop && !tf_on) f15_arm = 0;
        if (tf_end) begin                                   // the frame's last cycle (D-020)
          done_ev = (tlvl == 0);
          if (tlvl == 0 && e1_arm) begin                    // REQ-ERR-001: the TX FIFO drained after writes at full
            if (e1_kind[0]) ce1[0]++;
            if (e1_kind[1]) ce1[1]++;
            e1_kind = '0;
          end
          if (tlvl == 0) f13[0]++; else f13[1]++;
          if (tlvl == 0 && wr_tx) f13[2]++;
          if (tlvl == 0 && tf_en) f13[4]++;
          if (tlvl == 0 && m_en[7:0] == 8'h80) f13_irq++;
          if (!tf_en && !tf_fmt) begin                      // a whole REQ-FUNC-015 frame: covers, decoder log
            case (tf_cfg)                                   // {PARITY_EN, PARITY_ODD, STOP2}; 8O2 is not a bin
              3'b000: f15_fmt[0]++;
              3'b100: f15_fmt[1]++;
              3'b110: f15_fmt[2]++;
              3'b001: f15_fmt[3]++;
              3'b101: f15_fmt[4]++;
              default: ;
            endcase
            case (tf_byte)
              8'h00: f15_byte[0]++;
              8'hFF: f15_byte[1]++;
              8'h55: f15_byte[2]++;
              8'hAA: f15_byte[3]++;
              default: for (int i = 0; i < 8; i++) if (tf_byte == 8'(1 << i)) f15_byte[4 + i]++;
            endcase
            if (tf_div == 16'd1) f15_div[0]++;
            if (tf_div == 16'd109) f15_div[1]++;
            if (tf_b2b) f15_b2b++;
            if (tf_fc != '0 && n_err == tf_err0)           // the frame carrying the changed field matched the reference in every cycle
              for (int f = 0; f < 3; f++) if (tf_fc == 3'(1 << f)) g12_tx[f]++;
            if (dec_frm != 0 && !tf_pin_loopback)
              $fwrite(dec_frm, "%0d %0d %02h %0d %0d %0d %0d\n", tf_t0, $time, tf_byte, tf_cfg[2], tf_cfg[1], tf_cfg[0],
                      tf_div);
          end
          f15_arm = 1;
          tf_on = 0;
        end
        if (tx_pop) begin
          `R_CHECK(tf_fmt ? "REQ-FUNC-012" : "REQ-FUNC-009", !tf_on, "shifter pop while a frame is in flight")
          `R_CHECK("REQ-FUNC-015", tick === 1'b1, "shifter pop in a cycle with no baud tick")
          `R_CHECK("REQ-FUNC-008", tx_en_m === 1'b1, "shifter pop with TX_EN 0")
          if (tlvl == 1) f13[3]++;
          if (tlvl == 1 && f8_arm && !wr_tx) begin f8_fill++; f8_arm = 0; end   // the last filled byte leaves (in order: the tracker)
          if (en_clr) f9_clr[0]++;
          tf_on  = 1; tf_nt = 0; tf_en = en_clr; tf_fmt = fmt_chg; tf_pin_loopback = 0;
          tf_nb  = 10 + int'(m_ctrl_u[uart_regs_pkg::CTRL_PARITY_EN_LSB]) + int'(m_ctrl_u[uart_regs_pkg::CTRL_STOP2_LSB]);
          nxt    = (tq.size() > 0) ? tq[0] : 8'h0;
          tf_par = m_ctrl_u[uart_regs_pkg::CTRL_PARITY_EN_LSB];
          tf_t0  = $time; tf_byte = nxt; tf_div = ld ? m_baud[15:0] : m_div; tf_b2b = f15_arm;
          tf_cfg = {m_ctrl_u[uart_regs_pkg::CTRL_PARITY_EN_LSB], m_ctrl_u[uart_regs_pkg::CTRL_PARITY_ODD_LSB],
                    m_ctrl_u[uart_regs_pkg::CTRL_STOP2_LSB]};
          tf_fc = (tx_fp != '0 && tf_cfg == tx_fcfg) ? tx_fp : 3'b000; tx_fp = '0; tf_err0 = n_err;
          if (tf_par) tf_bits = {2'b11, (^nxt) ^ m_ctrl_u[uart_regs_pkg::CTRL_PARITY_ODD_LSB], nxt, 1'b0};
          else        tf_bits = {3'b111, nxt, 1'b0};             // stop bits above the data (a second one unused at 8N1)
          // REQ-FUNC-004: a frame of 0x55 at 8N1 that starts in a load cycle
          if (ld && nxt == 8'h55 && tf_nb == 10) begin
            lt_on = 1; lt_n = 0; lt_last = ccyc; lt_bit = 16 * int'(m_baud[15:0]); f4_ldpop++;
          end
        end
      end
      if (tx_pop_accept && tq.size() > 0) void'(tq.pop_front());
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

      // the reference receiver (FUNC-b), on the CTRL value as the cycle starts: a frame starts on a tick in IDLE with
      // the previous tick's sample 1, the line 0 and RX_EN 1 (D-017, D-050); each bit is the majority of the samples at
      // ticks 7, 8, 9 from the detecting tick, decided at tick 9 (D-078); a start majority of 1 is a false start, no
      // push (D-073); the push is at the first stop bit's tick 9 with {PE, FE, byte} (D-062); at a false start's or a
      // good stop bit's tick 9 with the line 0 and RX_EN 1 the next frame starts (D-078, D-106); the parity fields are
      // taken at the detecting tick (D-065). Off in run A, whose push and IDLE are forced.
      // The receiver consumes the UART-domain CTRL mailbox, not the PCLK
      // shadow.  Keep the APB model independent for readback while using the
      // applied value for receiver start/format expectations.
      rx_en_m = m_ctrl_u[uart_regs_pkg::CTRL_RX_EN_LSB];
      rfmt = done && legal && pwrite && r == R_CTRL
             && ((pwdata ^ m_ctrl) & (uart_regs_pkg::CTRL_PARITY_EN_MSK | uart_regs_pkg::CTRL_PARITY_ODD_MSK)) != 0;
      rfld = (done && legal && pwrite && r == R_CTRL)
             ? {(pwdata[uart_regs_pkg::CTRL_STOP2_LSB] != m_ctrl[uart_regs_pkg::CTRL_STOP2_LSB]),
                (pwdata[uart_regs_pkg::CTRL_PARITY_ODD_LSB] != m_ctrl[uart_regs_pkg::CTRL_PARITY_ODD_LSB]),
                (pwdata[uart_regs_pkg::CTRL_PARITY_EN_LSB] != m_ctrl[uart_regs_pkg::CTRL_PARITY_EN_LSB])} : 3'b000;
      rclr = done && legal && pwrite && r == R_CTRL && rx_en_m && !pwdata[uart_regs_pkg::CTRL_RX_EN_LSB];
      busy0 = rr_busy;
      // Use the expected TX frame during modeled loopback. After clear, use
      // the independent pin synchronizer so a stuck DUT mux remains visible.
      rx_ref_line = m_loopback ? m_tx_line_expected
                               : (lb_postclear_pending ? rx_pin_sync_m : rx_s);
      if (m_loopback && uart_rx != m_uart_rx_prev) f14_noise_edges++;
      if (rr_busy && !rx_en_m) rr_en0 = 1;
      x_rx = !strobe_run; x_rb = busy0; x_rxen = rx_en_m; x_rprev = rr_prev;
      x_rc = rr_en0 ? 1 : rr_fmt ? 2 : (rr_kind != 0) ? 3 : 0;
      x_re = !rx_en_m ? 1 : (rr_last == 1) ? 2 : (rr_last == 2) ? 3 : 0;
      xp = 1'b0; xd = '0; st = -1;
      if (rs_d && !rx_ref_line) begin rs_fall = 0; rr_fall_en = rx_en_m; end else rs_fall++;
      if (tick) begin
        if (!rr_busy) begin
          if (rr_prev && !rx_ref_line) begin
            if (rx_en_m) st = 0;
            else begin
              g10[0]++;                                       // an edge, and its frame, with RX_EN 0
              if (rr_fall_en) g10[2]++;                       // RX_EN cleared between the edge and this tick
            end
          end else rr_idle++;
        end else begin
          rr_k++;
          if (!rx_ref_line) rr_low++;
          if (rr_k % 16 == 7 || rr_k % 16 == 8) rr_v = {rr_v[0], rx_ref_line};
          if (rr_k % 16 == 9) begin
            rb = (rr_v[1] & rr_v[0]) | (rr_v[1] & rx_ref_line) | (rr_v[0] & rx_ref_line);
            if (rr_nd >= 1 && rr_nd <= 9) rr_dec[rr_nd] = rb;
            rr_nd++;
            if (rr_nd == 1 && rb) begin                       // a false start (D-073)
              rr_busy = 0; rr_last = 1; rr_idle = 0; rr_thr = -1;   // a false start ends no frame to follow back to back
              if (rr_low >= 1 && rr_low <= 7) g20[rr_low]++;
              if (!rx_ref_line && rx_en_m) begin st = 2; g21[3]++; end   // the re-arm in START (D-106)
            end else if (rr_nd == 10 + 32'(rr_pen)) begin     // the first stop bit: the push (D-062)
              rbyte = rr_dec[8:1];
              xp = 1'b1;
              xmask = rr_fmask; xtwo = rr_two; xpen = rr_pen; xpodd = rr_podd; xb2b = rr_b2bf;
              xd = {rr_pen && ((^rbyte) ^ rr_dec[9] ^ rr_podd), !rb, rbyte};
              rr_busy = 0; rr_last = rb ? 0 : 2; rr_idle = 0; rr_thr = rr_two ? 23 : 7;   // seen 6 (+16 for STOP2) with no gap, 8 (+16) with two idle ticks; one tick of margin
              if (rb && !rx_ref_line && rx_en_m) begin st = 1; g21[int'(rr_pen)]++; end   // the re-arm in STOP (D-078)
              if (rb && rx_ref_line) g21[2]++;
            end
          end
        end
        rr_prev = rx_ref_line;
      end
      if (!rr_busy && !tick && rfmt && !rx_ref_line && rr_prev) rr_gap = 1;   // between the line's fall and its tick
      if (rr_busy && rfld != 3'b000) begin rr_fmt = 1; rr_fmask |= rfld; end
      if (rr_busy && rclr && rr_clr < 0)
        rr_clr = (rr_cyc == 0) ? 0 : (rr_k < 16) ? -1 : (rr_k < 144) ? 1 : (rr_pen && rr_k < 160) ? 2 : 3;
      if (rr_busy && rclr && lvl == DEPTH) rr_clr = 4;
      if (rr_busy) rr_cyc++;
      m_tx_line_expected = tf_on ? tf_bits[int'(tf_nt / 16)] : 1'b1;
      if (!rx_en_m && done && legal && pwrite && r == R_CTRL && pwdata[uart_regs_pkg::CTRL_RX_EN_LSB] && !rr_busy)
        rr_en_on = 1;                                         // RX_EN set between frames
      if (st >= 0) begin
        rr_b2bf = (st != 0) ? 1'b0 : (rr_idle <= rr_thr); rr_busy = 1; rr_k = 0; rr_nd = 0; rr_kind = st; rr_en0 = 0; rr_fmt = 0; rr_fmask = '0; rr_cyc = 0; rr_low = rx_ref_line ? 0 : 1; rr_clr = -1;
        rr_pen  = m_ctrl_u[uart_regs_pkg::CTRL_PARITY_EN_LSB];
        rr_podd = m_ctrl_u[uart_regs_pkg::CTRL_PARITY_ODD_LSB];
        rr_two  = m_ctrl_u[uart_regs_pkg::CTRL_STOP2_LSB];
        rr_after_en = rr_en_on; rr_en_on = 0;
        rr_gapf = rr_gap; rr_gap = 0;
        if (st == 0 && div_use == 16'd4 && rs_fall < 4) g16_pos[rs_fall]++;
      end
      x_rp = xp; x_rd = xd;
      x_sp = sb_on && !sb_mute && sbq.size() > 0; x_se = (sbq.size() > 0) ? sbq[0] : 10'h0;
      if (!strobe_run) begin
        if (rx_idle !== !busy0) begin
          if (busy0) rrow = miss_row(x_rc); else rrow = extra_row(x_re);
          `R_CHECK(rrow, 1'b0, $sformatf("receiver IDLE %b, the reference %b (tick %0d of the frame, %0d bits decided)",
                   rx_idle, !busy0, rr_k, rr_nd))
        end else `R_CHECK("REQ-FUNC-016", 1'b1, "")
        if (rx_push !== xp) begin
          if (m_loopback || lb_postclear_pending) rrow = "REQ-FUNC-014";
          else if (xp) rrow = miss_row(x_rc); else rrow = extra_row(x_re);
          `R_CHECK(rrow, 1'b0, $sformatf("push strobe %b, the reference %b", rx_push, xp))
        end else `R_CHECK("REQ-FUNC-016", 1'b1, "")
        if (xp && rx_push === 1'b1) begin
          if (m_loopback || lb_postclear_pending) rrow = "REQ-FUNC-014";
          else if (x_rc == 2) rrow = "REQ-FUNC-012"; else rrow = "REQ-FUNC-016";
          `R_CHECK(rrow, rx_push_data[7:0] === xd[7:0], $sformatf("pushed byte %h, the reference %h", rx_push_data[7:0], xd[7:0]))
          if (m_loopback || lb_postclear_pending) rrow = "REQ-FUNC-014"; else rrow = "REQ-ERR-011";
          `R_CHECK(rrow, rx_push_data[8] === xd[8], $sformatf("pushed FE %b, the reference %b (byte %h)",
                   rx_push_data[8], xd[8], xd[7:0]))
          if (m_loopback || lb_postclear_pending) rrow = "REQ-FUNC-014";
          else if (x_rc == 2) rrow = "REQ-FUNC-012"; else rrow = "REQ-ERR-012";
          `R_CHECK(rrow, rx_push_data[9] === xd[9], $sformatf("pushed PE %b, the reference %b (byte %h, parity %b%b)",
                   rx_push_data[9], xd[9], xd[7:0], rr_pen, rr_podd))
          if (rx_push_data === xd) begin                       // covers of what the DUT pushed
            if (m_loopback) begin
              if (!rr_pen && !rr_two) f14_formats[0]++;
              if (rr_pen && !rr_two) f14_formats[1]++;
              if (rr_two) f14_formats[2]++;
            end
            if (!m_loopback && lb_postclear_pending) begin
              f14_postclear++;
              lb_postclear_pending = 0;
            end
            if (rr_clr >= 0) g11[rr_clr]++;
            if (rr_after_en) g10[3]++;
            if (rr_fmt && rr_fmask != 3'b000) g12[3]++;
            if (rr_gapf) g12[4]++;
            if (xd[8] && !rr_pen && !m_ctrl[uart_regs_pkg::CTRL_STOP2_LSB]) ge11[0]++;
            if (xd[8] && rr_pen) ge11[1]++;
            if (xd[8] && !rr_pen && m_ctrl[uart_regs_pkg::CTRL_STOP2_LSB]) ge11[2]++;
            if (rr_pen) ge12[int'(rr_podd)][int'(rr_dec[9] != ((^xd[7:0]) ^ rr_podd))][int'(^xd[7:0])]++;
            else if (^xd[7:0]) ge12_off++;                    // data an even-parity check would flag
          end
        end
      end
      // the driver's scoreboard (run E): each push strobe against the frame the driver sent (REQ-FUNC-016, REQ-ERR-011,
      // -012; REQ-TIM-004 for a far-end burst)
      if (sb_on && rx_push === 1'b1 && !sb_mute) begin
        if (sbq.size() == 0) `R_CHECK(extra_row(x_re), 1'b0, $sformatf("push of %h with no frame sent", rx_push_data))
        else begin
          se = sbq.pop_front();
          stg = 4'(sbt.pop_front());
          if (stg[0]) rrow = "REQ-TIM-004"; else rrow = "REQ-FUNC-016";   // if/else: Icarus pads a ?: of strings
          `R_CHECK(rrow, rx_push_data[7:0] === se[7:0],
                   $sformatf("pushed byte %h, the driver sent %h", rx_push_data[7:0], se[7:0]))
          if (stg[0]) rrow = "REQ-TIM-004"; else rrow = "REQ-ERR-011";
          `R_CHECK(rrow, rx_push_data[8] === se[8],
                   $sformatf("pushed FE %b, the driver's frame %b (byte %h)", rx_push_data[8], se[8], se[7:0]))
          if (stg[0]) rrow = "REQ-TIM-004"; else rrow = "REQ-ERR-012";
          `R_CHECK(rrow, rx_push_data[9] === se[9],
                   $sformatf("pushed PE %b, the driver's frame %b (byte %h)", rx_push_data[9], se[9], se[7:0]))
          if (rx_push_data === se) begin
            if (stg[1]) ge11[3]++;
            if (stg[2]) g16_spike++;
            if (stg[3]) g20_then++;
            // REQ-FUNC-012 (RX, per field) and REQ-FUNC-016 (format x byte class, back to back): counted only for a push the
            // reference receiver and the driver's scoreboard both accept (the pushed byte and error bits equal both)
            if (!stg[0] && xp && rx_push_data === xd) begin
              for (int f = 0; f < 3; f++) if (xmask == 3'(1 << f) && (f != 1 || xpen)) g12_rx[f]++;   // that field alone changed in the frame
              fc = (xtwo ? 3 : 0) + (xpen ? (xpodd ? 2 : 1) : 0);
              bc = byte_class(se[7:0]);
              if (bc >= 0) g16_fc[fc * 12 + bc]++;
              if (xb2b) g16_b2b[fc]++;
            end
          end
          if (stg[1]) sb_mute = 1;
        end
      end
      if (rd_rx && lvl > 0 && !rx_en_m) g10[1]++;            // a read that drains with RX_EN 0
      // REQ-FUNC-012, TX side: a format field written during a frame, shortening it with a byte queued, in the pop cycle
      if (!strobe_run && fmt_chg && x_tfon && !tf_end) begin
        g12[0]++;
        tx_fp = '0;
        if (tlvl > 0) for (int f = 0; f < 3; f++)
          if (rfld == 3'(1 << f) && (f != 1 || m_ctrl[uart_regs_pkg::CTRL_PARITY_EN_LSB])) begin   // that field alone, a byte queued
            tx_fp = 3'(1 << f); tx_fcfg = tf_cfg ^ 3'(1 << (2 - f));
          end
        if (tlvl > 0 && (m_ctrl & ~pwdata & (uart_regs_pkg::CTRL_PARITY_EN_MSK | uart_regs_pkg::CTRL_STOP2_MSK)) != 0) g12[1]++;
      end
      if (!strobe_run && fmt_chg && tx_pop) g12[2]++;
      rs_d = rx_ref_line;
      // Advance the same two-domain transition used by the Python exporter:
      // consume only an accepted UART pop, apply the matured crossings, then
      // enqueue this accepted APB write and shift both pointer pipelines.
      tx_uart_m = tx_uart_m + int'(tx_write_pipe[1]) - int'(tx_pop_accept);
      tx_pops_visible += int'(tx_pop_pipe[1]);
      if (tx_write_accept) tx_writes++;
      tx_m = int'(tx_writes - tx_pops_visible);
      tx_write_pipe = {tx_write_pipe[0], tx_write_accept};
      tx_pop_pipe = {tx_pop_pipe[0], tx_pop_accept};
      if (tx_uart_m > tx_m || tx_m > DEPTH || tx_pops_visible > tx_writes)
        $fatal(1, "TX FIFO model conservation failed: uart=%0d pclk=%0d writes=%0d returned_reads=%0d",
               tx_uart_m, tx_m, tx_writes, tx_pops_visible);
      if (wr_tx && tx_full_m) begin                       // REQ-ERR-001, -002: a write at full, by corner
        e1_arm = 1; e2_pend = 1;
        if (tx_pop) e1_kind[1] = 1'b1; else e1_kind[0] = 1'b1;
        if (e2_clr && !ovf0) begin e2_kind = tx_pop ? 1 : 0; e2_clr = 0; end
      end
      if (wr_tx && tlvl < DEPTH) begin e1_arm = 0; e1_kind = '0; end

      // registers: the clears of an INT_STATUS write, then the sets of the cycle (a set wins, D-042, D-049)
      // UART-domain overrun is transported through the counted event CDC;
      // model the PCLK sticky set when that event arrives, not at rx_push.
      // TX_DONE originates in the UART domain and reaches INT_STATUS through
      // the counted event FIFO. `done_ev` is the independent frame model's
      // source event; expose it only after the same three PCLK-edge latency.
      tx_done_pclk = tx_done_event_pipe[2];
      tx_done_event_pipe = {tx_done_event_pipe[1:0], done_ev};
      sets = {tx_done_pclk, event_pe_p, event_fe_p, event_rxovr_p, wr_tx && tlvl == DEPTH};
      clr  = (done && legal && pwrite && r == R_INT) ? pwdata[7:3] : 5'b0;
      if (done && legal && pwrite && r == R_INT)
        for (int i = 3; i < 8; i++) begin
          w1c_pend[i] = pwdata[i] ? (m_sticky[i] ? 0 : 2) : (m_sticky[i] ? 1 : -1);
          // The W1C/set collision is defined at the PCLK register edge, so
          // coverage uses the same PCLK-visible event that feeds the sticky model.
          meet_pend[i] = pwdata[i] && sets[i];
        end
      if (done && legal && pwrite && r == R_INT) begin
        if (pwdata[3] && m_sticky[3]) e2_clr = 1;             // TX_OVF cleared (REQ-ERR-002's cover)
        if (pwdata[4] && m_sticky[4] && e9_seq == 2) e9_seq = 3;
        e10_irq = 0;
      end
      m_sticky = (m_sticky & ~clr) | sets;
      // A completed PCLK acknowledge clears pending unless this cycle writes a newer value.
      if (done && legal && pwrite && r == R_BAUD) m_pend = 1;
      else if (m_baud_done) m_pend = 0;
      if ((wr_tx && tx_en_m) || en_clr) f8_arm = 0;        // a write with TX_EN 1, or TX_EN cleared: not the cell's
                                                           // fill, enable and drain (FAF-01)
      // Independently model uart_cfg_cdc for CTRL. `m_ctrl` is the PCLK
      // source shadow; this transition uses its pre-write value and old
      // synchronizer state, matching the RTL's nonblocking edge semantics.
      ctrl_req_old = m_ctrl_req; ctrl_ack_old = m_ctrl_ack;
      ctrl_req_meta_old = m_ctrl_req_meta; ctrl_req_sync_old = m_ctrl_req_sync;
      ctrl_ack_meta_old = m_ctrl_ack_meta;
      case (m_ctrl_cdc_state)
        CTRL_CDC_IDLE: if (!m_ctrl_ack_sync && m_ctrl[16:0] != m_ctrl_sent) begin
          m_ctrl_payload = m_ctrl[16:0]; m_ctrl_sent = m_ctrl[16:0]; m_ctrl_req = 1'b1;
          m_ctrl_cdc_state = CTRL_CDC_WAIT_ACK;
        end
        CTRL_CDC_WAIT_ACK: if (m_ctrl_ack_sync) begin
          m_ctrl_req = 1'b0; m_ctrl_cdc_state = CTRL_CDC_WAIT_ACK_LOW;
        end
        CTRL_CDC_WAIT_ACK_LOW: if (!m_ctrl_ack_sync) m_ctrl_cdc_state = CTRL_CDC_IDLE;
        default: m_ctrl_cdc_state = CTRL_CDC_IDLE;
      endcase
      if (ctrl_req_sync_old && !ctrl_ack_old && tx_idle && rx_idle) begin
        m_ctrl_u = m_ctrl_payload; m_ctrl_ack = 1'b1;
      end else if (!ctrl_req_sync_old && ctrl_ack_old) m_ctrl_ack = 1'b0;
      m_ctrl_req_meta = ctrl_req_old; m_ctrl_req_sync = ctrl_req_meta_old;
      m_ctrl_ack_meta = ctrl_ack_old; m_ctrl_ack_sync = ctrl_ack_meta_old;
      // Independently model the BAUDDIV uart_cfg_cdc instance. `ld` is the
      // destination apply on this edge; the active divisor becomes visible to
      // checks on the next checker edge. All sync stages use pre-edge values.
      baud_req_old = m_baud_req; baud_ack_old = m_baud_ack;
      baud_req_meta_old = m_baud_req_meta; baud_req_sync_old = m_baud_req_sync;
      baud_ack_meta_old = m_baud_ack_meta;
      m_baud_done = 1'b0;
      case (m_baud_cdc_state)
        BAUD_CDC_IDLE: if (!m_baud_ack_sync && m_baud[15:0] != m_sent) begin
          m_baud_payload = m_baud[15:0]; m_sent = m_baud[15:0]; m_baud_req = 1'b1;
          m_baud_cdc_state = BAUD_CDC_WAIT_ACK;
        end
        BAUD_CDC_WAIT_ACK: if (m_baud_ack_sync) begin
          m_baud_req = 1'b0; m_baud_cdc_state = BAUD_CDC_WAIT_ACK_LOW;
        end
        BAUD_CDC_WAIT_ACK_LOW: if (!m_baud_ack_sync) begin
          m_baud_cdc_state = BAUD_CDC_IDLE; m_baud_done = (m_baud[15:0] == m_sent);
        end
        default: m_baud_cdc_state = BAUD_CDC_IDLE;
      endcase
      if (baud_req_sync_old && !baud_ack_old && tx_idle && rx_idle) begin
        m_baud_ack = 1'b1;
        m_div = m_baud_payload;
      end else if (!baud_req_sync_old && baud_ack_old) m_baud_ack = 1'b0;
      m_baud_req_meta = baud_req_old; m_baud_req_sync = baud_req_meta_old;
      m_baud_ack_meta = baud_ack_old; m_baud_ack_sync = baud_ack_meta_old;
      // Compare CTRL error/loopback coverage against the value held before
      // this APB edge. The model write below uses blocking assignments, so
      // deriving `oth` afterward would compare the write against itself.
      oth = ((pwdata ^ m_ctrl) & 32'h1F) == 32'h1F;
      if (done && legal && pwrite && r == R_CTRL
          && pwdata[uart_regs_pkg::CTRL_LOOPBACK_LSB] != m_loopback
          && (!tx_idle_prev || !rx_idle_prev)) begin
        f22_deferred++;
        lb_ctrl_read_pending = 1;
      end
      if (done && legal && !pwrite && r == R_CTRL && lb_ctrl_read_pending) begin
        `R_CHECK("REQ-FUNC-022", m_ctrl[uart_regs_pkg::CTRL_LOOPBACK_LSB] != m_loopback,
                 "CTRL read during deferred LOOPBACK change did not show the written value")
        if (m_ctrl[uart_regs_pkg::CTRL_LOOPBACK_LSB] != m_loopback) f22_read_held++;
        lb_ctrl_read_pending = 0;
      end
      if (done && legal && pwrite) begin
        if (r == R_CTRL) m_ctrl = pwdata & uart_regs_pkg::CTRL_MASK;
        if (r == R_BAUD) m_baud = {16'h0, pwdata[15:0]};
        if (r == R_EN)   m_en   = {24'h0, pwdata[7:0]};
      end
      // REQ-ERR-007: every register's next read and irq until the next legal transfer are compared under the row
      if (done && !legal) begin
        foreach (e7_pend[i]) e7_pend[i] = 1;
        e7_irq = 1;
      end else if (done) e7_irq = 0;
      // covers of the errored transfers (REQ-ERR-004 to -007, -014 to -016)
      // `oth` was sampled against pre-edge CTRL above (before m_ctrl updates).
      if (e_un && 32'(paddr) < E4_N) begin
        if (pwrite) e4_wr[int'(paddr)] = 1; else e4_rd[int'(paddr)] = 1;
      end
      if (e_ro) begin
        bi = (r == R_RX) ? 0 : (r == R_ST) ? 1 : 2;
        if (lvl == 0) ce5[bi]++;
        if (lvl > 0 && tlvl == DEPTH) ce5[3 + bi]++;
      end
      if (e_wo && tlvl == 0) ce6[0]++;
      if (e_wo && tlvl == DEPTH) ce6[1]++;
      if (e_b0) begin
        if (pwdata == 32'h0) ce14[0]++;
        if (pwdata[31:16] != 16'h0) ce14[1]++;
        if (m_pend) ce14[3]++;
      end
      if (e_thr && oth) begin
        if (pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9] == 9'd0) ce15[0]++;
        if (32'(pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]) == DEPTH + 1) ce15[1]++;
        if (pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9] == 9'h1FF) ce15[2]++;
      end
      if (done && !legal && tlvl == DEPTH && lvl > 0 && !ovf0) begin
        bi = -1;
        if (e_un) bi = ((paddr[1:0] != 2'b00) ? 2 : 0) + (pwrite ? 1 : 0);
        else if (e_ro) bi = (r == R_RX) ? 4 : (r == R_ST) ? 5 : 6;
        else if (e_wo) bi = 7;
        else if (e_b0) bi = 8;
        else if (e_thr && oth) bi = (pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9] == 9'd0) ? 9 :
                                      (32'(pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9]) == DEPTH + 1) ? 10 :
                                      (pwdata[uart_regs_pkg::CTRL_RX_THR_LSB +: 9] == 9'h1FF) ? 11 : -1;
        else bi = -1;
        if (bi >= 0) ce7[bi]++;
      end
      // REQ-TIM-001, -002: the timeout reached by counting, one tick short, emptied at the limit, the limit changed
      rst_tmo = rx_push || m_tmo_restart_now;
      // The independent PCLK source passes through two synchronizer stages;
      // by the time int_exp observes it, the UART tick count can be above the
      // limit. Count the first visible timeout event, not an exact-count edge.
      if (int_exp[2] && !t1_prev && m_tmo >= lim) begin
        ct1[(lim - 640) / 64]++;
        ct2[t2_last]++;
        if (t1_fmt) ct1_fmt++;
      end
      // This bin is the APB read made one baud tick before timeout; the
      // queued UART-side restart is intentionally modeled later.
      if (rd_rx && lvl > 0 && m_tmo == lim - 1) ct1s[(lim - 640) / 64]++;
      if (rd_rx && lvl == 1 && int_exp[2]) ct1_rd++;
      if (rd_rx && lvl == 0 && !rx_push) ct2[3]++;
      if (rd_rx && rx_push) ct2[4]++;
      if (done && legal && pwrite && r == R_CTRL && lvl > 0 && m_tmo > 0 && tmo_lim(pwdata) != lim && m_tmo < lim
          && m_tmo < tmo_lim(pwdata)) t1_fmt = 1;
      if (rst_tmo) t1_fmt = 0;
      if (rx_push) t2_last = ovr ? 1 : 0;
      else if (rd_rx) t2_last = 2;
      t1_prev = int_exp[2];
      // the RX timeout count: a push strobe or a completing RXDATA read restarts it; each tick adds one
      if (m_tmo_restart_now && !strobe_run && m_tmo_restart_pending > 0)
        m_tmo_restart_pending--;
      if (rx_push || m_tmo_restart_now) m_tmo = 0;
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
        // REQ-IF-011's read-back (I1-504): the pair counts when every readable register but RXDATA has been read after it,
        // in transfers that are all such reads; anything else (a write, an RXDATA read, an errored read) ends the
        // sequence uncounted and may itself be the next pair. The values read are compared by the every-read check.
        if (rb_pair >= 0 && legal && !pwrite && rb_bit(r) >= 0) begin
          rb_mask[rb_bit(r)] = 1'b1;
          if (rb_mask == 6'h3F) begin c11_pair[rb_ovf][rb_pair]++; rb_pair = -1; end
        end else begin
          rb_pair = (legal && tlvl > 0 && tlvl < DEPTH && lvl > 0) ? p : -1;
          rb_ovf  = ovf0;                 // TX_OVF as the pair starts
          rb_mask = '0;
        end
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
      // A two-flop PCLK synchronizer exposes the UART idle sample one
      // checker cycle later when both clocks share this bench's source.
      m_ctrl_u_loopback = m_ctrl_u_pre;
      tx_idle_prev = tx_idle; rx_idle_prev = rx_idle; m_uart_rx_prev = uart_rx;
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
    if (shard_on) begin $display("COVERBIN %s D%0d - %0d %s", row, DEPTH, n, name); return; end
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
    if (shard_on) begin
      for (int unsigned i = lo; i <= hi; i++) $display("COVERBIN %s D%0d %0d %0d %s", row, DEPTH, i, sb[i], name);
      return;
    end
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
    if (dec_vcd != 0) begin                               // closed here, not in a final block: $fatal skips final
      $fwrite(dec_vcd, "#%0d\n", $time);                 // the end time (Verilator), so a failing run's files are whole
      $fwrite(dec_frm, "END %0d\n", $time);              // the completion marker, written here only: tx_decode.py judges a
      $fclose(dec_vcd);                                  // file without it NOT JUDGED, not failed (I1-1001)
      $fclose(dec_frm);
      dec_vcd = 0;
      dec_frm = 0;
    end
    // under SVA_ONLY every counted failure is a concurrent SVA's, so the summary carries its [sva] mark (make mutants)
    foreach (err_row[k]) $display("FAIL %0t %s: [D%0d]%s %0d failed checks of this row in all", $time, err_row[k], DEPTH,
                                  PROC_ON ? "" : SVA_ON ? " [sva]" : "", err_n[k]);
   if (!rx_only && !LITE) begin                           // runs A to D's covers (test apb_uart_rx runs run E alone)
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
    cov("REQ-FUNC-014", "loopback TX-to-RX 8N1 frame", f14_formats[0]);
    cov("REQ-FUNC-014", "loopback TX-to-RX frame with parity", f14_formats[1]);
    cov("REQ-FUNC-014", "loopback TX-to-RX frame with two stop bits", f14_formats[2]);
    cov("REQ-FUNC-014", "external RX noise edges ignored in loopback", f14_noise_edges);
    cov("REQ-FUNC-014", "external RX frame received after loopback clear", f14_postclear);
    cov("REQ-FUNC-022", "LOOPBACK set while both engines idle", f22_set_idle);
    cov("REQ-FUNC-022", "LOOPBACK cleared while both engines idle", f22_clear_idle);
    cov("REQ-FUNC-022", "LOOPBACK clear deferred through an active frame", f22_deferred);
    cov("REQ-FUNC-022", "CTRL read shows requested LOOPBACK while held", f22_read_held);
    for (int i = 0; i < 5; i++) sb[i] = f15_fmt[i];
    cov_bins("REQ-FUNC-015", "whole frames: 8N1, 8E1, 8O1, 8N2, 8E2", 0, 4);
    for (int i = 0; i < 12; i++) sb[i] = f15_byte[i];
    cov_bins("REQ-FUNC-015", "bytes 00, FF, 55, AA, one-hot bit 0 to 7", 0, 11);
    for (int i = 0; i < 2; i++) sb[i] = f15_div[i];
    cov_bins("REQ-FUNC-015", "BAUDDIV 1, BAUDDIV 109", 0, 1);
    cov("REQ-FUNC-015", "popped at the first tick after a frame's end", f15_b2b);
    for (int i = 0; i < 5; i++) sb[i] = f17_rd[i];
    cov_bins("REQ-FUNC-017", "STATUS read: TX full, TX D-1, TX empty, RX full, RX empty", 0, 4);
    for (int i = 0; i < 3; i++) sb[i] = f18_rd[i];
    cov_bins("REQ-FUNC-018", "STATUS read: empty mid-frame, empty idle, waiting TX_EN 0", 0, 2);
    for (int i = 0; i < 4; i++) sb[i] = f19_rd[i];
    cov_bins("REQ-FUNC-019", "INT_STATUS read: each live bit, after a write of 1", 0, 3);
    // the ERR and TIM rows (session 14); a bin's count is of DUT-observed events (transfers completed at the pins,
    // strobes, the tick), each cell's coverage list in order
    for (int i = 0; i < 2; i++) sb[i] = ce1[i];
    cov_bins("REQ-ERR-001", "write at full, no pop; with a pop; each then drained", 0, 1);
    for (int i = 0; i < 2; i++) sb[i] = ce2[i];
    cov_bins("REQ-ERR-002", "TX_OVF cleared, write at full (no pop, pop), read set", 0, 1);
    for (int i = 0; i < 2; i++) sb[i] = ce3[i];
    cov_bins("REQ-ERR-003", "empty read (no push, push), STATUS read, byte read", 0, 1);
    begin : e4_cov
      int unsigned n_un, k_rd, k_wr;
      n_un = 0; k_rd = 0; k_wr = 0;
      for (int i = 0; i < int'(E4_N); i++) if (reg_of(ADDR_W'(i)) == R_NONE) begin
        n_un++;
        if (e4_rd[i]) k_rd++;
        if (e4_wr[i]) k_wr++;
      end
      cov("REQ-ERR-004", $sformatf("read of each offset with no register: %0d of %0d", k_rd, n_un), (k_rd == n_un) ? k_rd : 0);
      cov("REQ-ERR-004", $sformatf("write of each offset with no register: %0d of %0d", k_wr, n_un), (k_wr == n_un) ? k_wr : 0);
    end
    for (int i = 0; i < 6; i++) sb[i] = ce5[i];
    cov_bins("REQ-ERR-005", "write RX, STATUS, VERSION: RX empty; RX not, TX full", 0, 5);
    for (int i = 0; i < 2; i++) sb[i] = ce6[i];
    cov_bins("REQ-ERR-006", "TXDATA read: TX empty, TX full", 0, 1);
    for (int i = 0; i < 12; i++) sb[i] = ce7[i];
    cov_bins("REQ-ERR-007", "each error kind, TX full, RX not empty, TX_OVF 0", 0, 11);
    for (int i = 0; i < 6; i++) sb[i] = ce8[i];
    cov_bins("REQ-ERR-008", "one, in a row, new byte, before read, after rd+push; rd+push", 0, 5);
    sb[0] = ce9; sb[1] = f1_meet[4];
    cov_bins("REQ-ERR-009", "RX_OVR set, read, cleared, set again; set in its clear", 0, 1);
    for (int i = 0; i < 3; i++) sb[i] = ce10[i];
    cov_bins("REQ-ERR-010", "overrun of a byte with FE, PE, both (both bits 0 before)", 0, 2);
    for (int i = 0; i < 4; i++) sb[i] = ce13[i];
    sb[4] = f1_meet[5] + f1_meet[6];
    cov_bins("REQ-ERR-013", "FE alone, PE alone, both, set while set, set in its clear", 0, 4);
    for (int i = 0; i < 4; i++) sb[i] = ce14[i];
    sb[2] = c9_baud1;
    cov_bins("REQ-ERR-014", "BAUDDIV write of 0, DIV 0 high bits set, of 1, 0 held", 0, 3);
    for (int i = 0; i < 3; i++) sb[i] = ce15[i];
    cov_bins("REQ-ERR-015", "CTRL RX_THR 0, DEPTH + 1, 511, other fields differ", 0, 2);
    // REQ-ERR-016 is a pre-v1.0 rule: LOOPBACK=1 is legal in this build.
    // The v1.0 loopback behavior is qualified by REQ-FUNC-014/022.
    for (int i = 0; i < 3; i++) sb[i] = ct1[i];
    for (int i = 0; i < 3; i++) sb[3 + i] = ct1s[i];
    sb[6] = ct1_rd; sb[7] = ct1_fmt;
    cov_bins("REQ-TIM-001", "reached 640 704 768; one short of each; read at it; format", 0, 7);
    for (int i = 0; i < 5; i++) sb[i] = ct2[i];
    cov_bins("REQ-TIM-002", "restart: stored, dropped, read, then reached; empty rd; rd+push", 0, 4);
    for (int i = 0; i < 4; i++) sb[i] = (ct3[i] >= 3) ? ct3[i] : 0;
    sb[4] = ct3[4];
    cov_bins("REQ-TIM-003", "3+ intervals at N 1, 2, 1000+, 65535; load below the count", 0, 4);
    cov("line", "frames decoded on uart_tx", n_frames_tx);
    cov("line", "frames decoded on uart_rx", n_frames_rx);
   end
   if (!rx_only) begin
    cov("REQ-FUNC-023", "VERSION read, this build's DEPTH", f23_rd);
    cov("REQ-FUNC-023", "VERSION read after a write to VERSION", f23_ver);
    if (ADDR_W == 5) begin
      for (int i = 0; i < 32; i++) sb[i] = (i % 4 != 0) ? 32'(p2_rd[i]) : 1;
      cov_bins("REQ-PAR-002", "read at each offset of 5 bits with no register: PSLVERR", 0, 31);
      for (int i = 0; i < 32; i++) sb[i] = (i % 4 != 0) ? 32'(p2_wr[i]) : 1;
      cov_bins("REQ-PAR-002", "write at each offset of 5 bits with no register: PSLVERR", 0, 31);
    end
   end
   if (!LITE) begin
    for (int i = 0; i < 4; i++) sb[i] = g10[i];
    cov_bins("REQ-FUNC-010", "RX_EN 0: frame, drain read, cleared edge to tick; set", 0, 3);
    for (int i = 0; i < 5; i++) sb[i] = g11[i];
    cov_bins("REQ-FUNC-011", "RX_EN cleared: after the tick, data, parity, stop, full", 0, 4);
    for (int i = 0; i < 5; i++) sb[i] = g12[i];
    cov_bins("REQ-FUNC-012", "format written: TX frame, TX shortened, pop, RX, edge", 0, 4);
    for (int i = 0; i < 3; i++) sb[i] = g12_tx[i];
    cov_bins("REQ-FUNC-012", "field written alone in a TX frame with a byte queued, the next frame shows it and matches the reference: PARITY_EN, PARITY_ODD, STOP2", 0, 2);
    for (int i = 0; i < 3; i++) sb[i] = g12_rx[i];
    cov_bins("REQ-FUNC-012", "field written alone in an RX frame, push checked: PARITY_EN, PARITY_ODD, STOP2", 0, 2);
    for (int i = 0; i < 72; i++) sb[i] = g16_fc[i];
    cov_bins("REQ-FUNC-016", "format x byte class, push the reference and the scoreboard accept", 0, 71);
    for (int i = 0; i < 6; i++) sb[i] = g16_b2b[i];
    cov_bins("REQ-FUNC-016", "back-to-back frame accepted, per format", 0, 5);
    for (int i = 0; i < 4; i++) sb[i] = g16_pos[i];
    cov_bins("REQ-FUNC-016", "falling edge at each cycle position, BAUDDIV 4", 0, 3);
    cov("REQ-FUNC-016", "0x00 with a high spike at tick 8, received 0x00", g16_spike);
    for (int i = 1; i < 8; i++) sb[i] = g20[i];
    cov_bins("REQ-FUNC-020", "false start of 1 to 7 ticks", 1, 7);
    cov("REQ-FUNC-020", "a frame at once after a 7-tick pulse", g20_then);
    for (int i = 0; i < 4; i++) sb[i] = g21[i];
    cov_bins("REQ-FUNC-021", "re-arm 8N1, 8E1; good stop no re-arm; at a false start", 0, 3);
    for (int i = 0; i < 4; i++) sb[i] = ge11[i];
    cov_bins("REQ-ERR-011", "FE: 8N1, parity, STOP2; second stop bit 0 (UB-03)", 0, 3);
    for (int i = 0; i < 8; i++) sb[i] = ge12[i / 4][(i / 2) % 2][i % 2];
    cov_bins("REQ-ERR-012", "PE: [odd][wrong][odd ones]", 0, 7);
    cov("REQ-ERR-012", "PARITY_EN 0, data a check would flag", ge12_off);
    if (t4_on) begin
      for (int i = 0; i < 72; i++) sb[i] = t4[i / 12][(i / 2) % 6][i % 2];
      cov_bins("REQ-TIM-004", "bursts read back: rate x format x limit", 0, 71);
      for (int i = 0; i < 9; i++) sb[i] = t4_pos[i];
      cov_bins("REQ-TIM-004", "230400 8N1/8E1: first edge, every third position", 0, 8);
    end
   end
   if (!rx_only && !LITE) begin                           // REQ-RST-001 (session 15)
    sb[0] = crs[0]; sb[1] = crs[1]; sb[2] = crs[2]; sb[3] = crs[3]; sb[4] = crs[4]; sb[5] = crs_mid;
    for (int i = 6; i < 13; i++) sb[i] = crs[i];
    cov_bins("REQ-RST-001", "reset in a TX frame, an RX frame, both FIFOs not empty, a sticky bit set, idle after traffic, between edges", 0, 5);
    cov_bins("REQ-RST-001", "Setup at the second edge: read, write; first read of STATUS, CTRL, BAUDDIV, INT_EN, INT_STATUS", 6, 12);
   end
  endtask
  initial begin : dec_open
    string d;
    if (!LITE && $value$plusargs("txdec=%s", d)) begin   // the lite bench sends no frame
      dec_vcd = $fopen($sformatf("%s/tx_D%0d.vcd", d, DEPTH), "w");
      dec_frm = $fopen($sformatf("%s/tx_D%0d.frames", d, DEPTH), "w");
      $fwrite(dec_vcd, "$timescale 1ns $end\n$scope module top $end\n$var wire 1 ! tx $end\n$upscope $end\n");
      $fwrite(dec_vcd, "$enddefinitions $end\n#0\n1!\n");
    end
  end
  logic dec_prev = 1'b1;
  always @(negedge presetn) if ($time % 10 != 0 && $time % 10 != 5) crs_mid++;   // between two clock edges
  always @(negedge pclk) if (dec_vcd != 0 && uart_tx !== dec_prev) begin   // uart_tx as each falling edge samples it
    $fwrite(dec_vcd, "#%0d\n%b!\n", $time, uart_tx);
    dec_prev = uart_tx;
  end
`undef R_CHECK
`ifdef VERILATOR
`include "row_sva_func_a.svh"
`include "row_sva_if.svh"
`include "row_sva_func_b.svh"
`include "row_sva_err_tim.svh"
`include "row_sva_rst.svh"
`endif

endmodule
