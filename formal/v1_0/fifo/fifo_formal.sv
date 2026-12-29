`default_nettype none
module fifo_formal;
  localparam int DEPTH = 4;
  localparam int WIDTH = 2;
  localparam int AW = $clog2(DEPTH);
  localparam int LVL_W = $clog2(DEPTH) + 1;
  (* gclk *) logic gclk;
  (* anyseq *) logic wclk, rclk;
  (* anyseq *) logic push, pop;
  (* anyseq *) logic [WIDTH-1:0] wdata;
  logic wrst_n = 1'b0;
  logic rrst_n = 1'b0;
  logic full, empty;
  logic [LVL_W-1:0] wlevel, rlevel;
  logic [WIDTH-1:0] rdata;
  logic [5:0] wgap = 0, rgap = 0;
  logic past_valid = 0;
  logic wclk_prev = 0, rclk_prev = 0;
  wire w_rise = wclk && !wclk_prev;
  wire r_rise = rclk && !rclk_prev;
  logic [LVL_W-1:0] prev_wgray = '0, prev_rgray = '0;
  logic wgray_valid = 0, rgray_valid = 0;

  // Each domain has a rising edge at least once every six global steps. The
  // phase and edge spacing otherwise remain unconstrained.
  always_ff @(posedge gclk) begin
    past_valid <= 1;
    wclk_prev <= wclk;
    rclk_prev <= rclk;
    if (!wrst_n) begin
      assert (dut.wbin_q == '0 && dut.wgray_q == '0 && wlevel == '0);
    end
    if (!rrst_n) begin
      assert (dut.rbin_q == '0 && dut.rgray_q == '0 && rlevel == '0);
    end
    if (!wrst_n && !rrst_n) assert (empty && !full);
    if (!wrst_n) wgap <= 0;
    else if (w_rise) wgap <= 0;
    else wgap <= wgap + 1;
    if (!rrst_n) rgap <= 0;
    else if (r_rise) rgap <= 0;
    else rgap <= rgap + 1;
    if ($past(!wrst_n) && past_valid) wrst_n <= 1;
    if ($past(!rrst_n) && past_valid) rrst_n <= 1;
    if (wrst_n) assume (wgap <= 5);
    if (rrst_n) assume (rgap <= 5);
    if (wrst_n && rrst_n) begin
      assume (!(push && full));
      assume (!(pop && empty));
      // clk2fflogic schedules the modeled domain update across global steps;
      // sample on every high phase so the assertion sees post-edge pointer state.
      if (wclk) begin
        if (wgray_valid) assert ($onehot0(dut.wgray_q ^ prev_wgray));
        prev_wgray <= dut.wgray_q;
        wgray_valid <= 1;
      end
      if (rclk) begin
        if (rgray_valid) assert ($onehot0(dut.rgray_q ^ prev_rgray));
        prev_rgray <= dut.rgray_q;
        rgray_valid <= 1;
      end
      assert (dut.wbin_q <= {1'b1,{(LVL_W-1){1'b1}}});
      assert (dut.rbin_q <= {1'b1,{(LVL_W-1){1'b1}}});
`ifdef PLANT_POINTER_FAULT
      assert (dut.wbin_q == 0); // PLANT_POINTER_FAULT_EXPECTED
`endif
      cover (full);
      cover (empty);
    end
  end

  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(WIDTH)) dut (
    .wclk(wclk), .wrst_n(wrst_n), .push(push), .wdata(wdata), .full(full), .wlevel(wlevel),
    .rclk(rclk), .rrst_n(rrst_n), .pop(pop), .rdata(rdata), .empty(empty), .rlevel(rlevel)
  );
endmodule
`default_nettype wire
