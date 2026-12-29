// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// tb_apb_uart_bench: one replay bench of tb_apb_uart (tb/tests/tb_apb_uart.sv, which describes it), included there.
// In its own file so the module and file names agree (Verilator DECLFILENAME).

module tb_apb_uart_bench #(
  parameter int unsigned DEPTH   = 16,
  parameter int unsigned ADDR_W  = 12,
  parameter bit          RX_FULL = 1'b0,  // 1: run E alone, whole (test apb_uart_rx); 0: runs A to E, run E short
  parameter bit          LITE    = 1'b0   // 1: the DEPTH 256, ADDR_W 5 bench: runs G's reset and VERSION and the unmapped sweep only
);
  int unsigned n_chk = 0, n_err = 0;
  bit          done = 1'b0;
`define B_CHECK(COND, MSG) \
  begin \
    n_chk = n_chk + 1; \
    if (!(COND)) begin \
      n_err = n_err + 1; \
      if (n_err <= 20) $display("FAIL %0t %s", $time, MSG); \
      if (u_chk.stop_rows == ",any,") begin \
        $display("FAIL %0t replay: first failure: run stopped (+stop_row=any)", $time); \
        $fatal(1, "stop_row"); \
      end \
    end \
  end

  logic        pclk = 1'b0, presetn = 1'b0;
  always #5 pclk = ~pclk;
  logic        psel = 1'b0, penable = 1'b0, pwrite = 1'b0, uart_rx = 1'b1;
  logic [11:0] paddr = '0;
  logic [31:0] pwdata = '0;
  logic [31:0] prdata;
  logic        pready, pslverr, uart_tx, irq;
  // run A's strobes, forced onto the block's nets
  logic        f_sp = 1'b0, f_rpv = 1'b0;
  logic [9:0]  f_rp = '0;
  logic        f_one = 1'b1, f_zero = 1'b0;   // forced values held in variables (as in p30)

  apb_uart #(.DEPTH(DEPTH), .ADDR_W(ADDR_W)) u_dut (
    .pclk(pclk), .clk_uart(pclk), .presetn(presetn), .psel(psel), .penable(penable), .pwrite(pwrite), .paddr(paddr[ADDR_W-1:0]), .pwdata(pwdata),
    .prdata(prdata), .pready(pready), .pslverr(pslverr), .uart_rx(uart_rx), .uart_tx(uart_tx), .irq(irq)
  );

  int unsigned n_cyc[5];

  // Row checkers (D-094), on the pins and the strobes their cells name (D-105); line monitors in run C only.
  logic        strobe_run = 1'b0;   // run A: the pop and push strobes are the model's stimulus, not the engines'
  logic        lc_on = 1'b0, lc_par_en = 1'b0, lc_par_odd = 1'b0, lc_stop2 = 1'b0;
  int unsigned lc_bit = 16;
  tb_row_chk #(.DEPTH(DEPTH), .ADDR_W(ADDR_W), .LITE(LITE)) u_chk (
    .pclk(pclk), .clk_uart(pclk), .presetn(presetn), .psel(psel), .penable(penable), .pwrite(pwrite), .paddr(paddr[ADDR_W-1:0]), .pwdata(pwdata),
    .prdata(prdata), .pready(pready), .pslverr(pslverr), .uart_tx(uart_tx), .event_rxovr_p(u_dut.evt_ovr_p),
    .event_fe_p(u_dut.evt_fe_p), .event_pe_p(u_dut.evt_pe_p),
    .tx_serial(u_dut.tx_line), .loopback_active(u_dut.loopback_q), .ctrl_applied(u_dut.ctrl_u), .uart_rx(uart_rx), .irq(irq),
    .tick(u_dut.tick), .div_use(u_dut.u_baud.div), .baud_mailbox_req(u_dut.u_baud_cdc.req_q),
    .baud_mailbox_ack(u_dut.u_baud_cdc.ack_q), .baud_mailbox_done(u_dut.baud_mailbox_done),
    .tx_idle(u_dut.tx_idle), .rx_idle(u_dut.rx_idle),
    .tx_pop(u_dut.tx_pop), .tx_push(u_dut.tx_push), .rx_rd(u_dut.rx_rd),
    .rx_push(u_dut.rx_push), .rx_push_data(u_dut.rx_wdata), .rx_s(u_dut.rx_line),
    .tx_lvl(u_dut.u_tx_fifo.wlevel), .rx_lvl(u_dut.u_rx_fifo.rlevel),
    .rx_rbin(u_dut.u_rx_fifo.rbin_q),
    .strobe_run(strobe_run), .lc_on(lc_on), .lc_bit(lc_bit), .lc_par_en(lc_par_en), .lc_par_odd(lc_par_odd), .lc_stop2(lc_stop2)
  );

  task reset_block();                  // static: Verilator resolves the hierarchical reference here
    presetn = 1'b0;
    psel = 1'b0; penable = 1'b0; pwrite = 1'b0; paddr = '0; pwdata = '0; uart_rx = 1'b1;
    repeat (3) @(posedge pclk);
    #1 presetn = 1'b1;
    do begin
      @(posedge pclk); #1;
    end while (u_dut.p_rst_n !== 1'b1); // the synchronized PCLK reset rose at this edge: the next edge is counted
  endtask

  // One run: r 0 is A (strobe mode), 1 is B (line mode).
  task automatic replay(input int unsigned r);
    int          fd, n;
    string       fname, line;
    string       s_run, s_mode;
    int          h_depth, h_seed, n_hdr;
    logic [31:0] v[14];
    fname = $sformatf("build/vectors/run_%s_d%0d.vec", (r == 0) ? "a" : "b", DEPTH);
    fd = $fopen(fname, "r");
    `B_CHECK(fd != 0, $sformatf("cannot open %s (run make sim TEST=apb_uart, which writes it)", fname))
    if (fd == 0) return;
    f_sp = 1'b0; f_rpv = 1'b0; f_rp = '0;
    reset_block();
    n_hdr = 0;
    while ($fgets(line, fd) != 0) begin
      if (line.substr(0, 1) == "# " && $sscanf(line, "# run %s (%s mode), DEPTH %d, seed %d, %d cycles", s_run, s_mode,
                                                 h_depth, h_seed, n_hdr) == 5) continue;   // the export's length
      if (line.len() == 0 || line.substr(0, 0) == "#") continue;
      n = $sscanf(line, "%h %h %h %h %h %h %h %h %h %h %h %h %h %h", v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7],
                  v[8], v[9], v[10], v[11], v[12], v[13]);
      `B_CHECK(n == 14, $sformatf("%s: a line with %0d fields: %s", fname, n, line))
      // inputs of this cycle, 1 ns after its rising edge
      psel = v[0][0]; penable = v[1][0]; pwrite = v[2][0]; paddr = v[3][11:0]; pwdata = v[4]; uart_rx = v[5][0];
      f_sp = v[6][0]; f_rpv = v[7][0]; f_rp = v[8][9:0];
      @(negedge pclk);
      `B_CHECK(pready === v[9][0], $sformatf("[D%0d run %s cycle %0d] pready %b, model %b", DEPTH, (r == 1) ? "B" : "A",
                n_cyc[r], pready, v[9][0]))
      `B_CHECK(pslverr === v[10][0], $sformatf("[D%0d run %s cycle %0d] pslverr %b, model %b (paddr %h pwrite %b)",
                DEPTH, (r == 1) ? "B" : "A", n_cyc[r], pslverr, v[10][0], paddr, pwrite))
      `B_CHECK(prdata === v[11], $sformatf("[D%0d run %s cycle %0d] prdata %h, model %h (paddr %h)", DEPTH,
                (r == 1) ? "B" : "A", n_cyc[r], prdata, v[11], paddr))
      `B_CHECK(irq === v[12][0], $sformatf("[D%0d run %s cycle %0d] irq %b, model %b", DEPTH, (r == 1) ? "B" : "A",
                n_cyc[r], irq, v[12][0]))
      if (r == 1)
        `B_CHECK(uart_tx === v[13][0], $sformatf("[D%0d run B cycle %0d] uart_tx %b, model %b", DEPTH, n_cyc[r],
                  uart_tx, v[13][0]))
      n_cyc[r] += 1;
      @(posedge pclk); #1;
    end
    $fclose(fd);
    `B_CHECK(n_hdr != 0 && n_cyc[r] == n_hdr && h_depth == DEPTH && h_seed == 1,
             $sformatf("%s: replayed %0d cycles at DEPTH %0d; its header says run %s (%s mode), DEPTH %0d, seed %0d, %0d cycles",
                       fname, n_cyc[r], DEPTH, s_run, s_mode, h_depth, h_seed, n_hdr))
  endtask

  // Run A's forces are in this initial block, not in a task: Icarus 13.0 rejects force in a task (p30).
  initial begin : run
   if (LITE) begin
    run_lite();
   end else begin
   if (!RX_FULL) begin
    run_g();                        // first: REQ-RST-001's twins stop early (make mutants)
    run_f();                        // first: its rows' twins stop early (make mutants); its 65535 tail runs last
    force u_dut.tx_pop = f_sp;      force u_dut.u_tx.pop = f_sp;
    force u_dut.rx_push = f_rpv;    force u_dut.u_rx.push = f_rpv;
    force u_dut.rx_wdata = f_rp;    force u_dut.u_rx.push_data = f_rp;
    force u_dut.tx_idle = f_one;    force u_dut.u_tx.idle = f_one;
    force u_dut.rx_idle = f_one;    force u_dut.u_rx.idle = f_one;
    force u_dut.tx_done = f_zero;   force u_dut.u_tx.done = f_zero;
    strobe_run = 1'b1;
    replay(0);
    strobe_run = 1'b0;
    release u_dut.tx_pop;   release u_dut.u_tx.pop;
    release u_dut.rx_push;  release u_dut.u_rx.push;
    release u_dut.rx_wdata; release u_dut.u_rx.push_data;
    release u_dut.tx_idle;  release u_dut.u_tx.idle;
    release u_dut.rx_idle;  release u_dut.u_rx.idle;
    release u_dut.tx_done;  release u_dut.u_tx.done;
    replay(1);
    run_c();
    run_d();
   end
    run_e(RX_FULL);
    if (!RX_FULL) run_f_tail();
   end
    u_chk.report();
    n_chk = n_chk + u_chk.n_chk;
    n_err = n_err + u_chk.n_err;
    done = 1'b1;
  end
`include "tb_apb_uart_run_c.svh"
`include "tb_apb_uart_run_d.svh"
`include "tb_apb_uart_run_e.svh"
`include "tb_apb_uart_run_f.svh"
`include "tb_apb_uart_run_g.svh"
endmodule
