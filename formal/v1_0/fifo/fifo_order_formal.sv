`default_nettype none
module fifo_order_formal;
  localparam int DEPTH = 4;
  localparam int WIDTH = 2;
  localparam int AW = $clog2(DEPTH);
  localparam int PW = AW + 1;
  (* gclk *) logic gclk;
  logic wclk, rclk;
  (* anyseq *) logic push, pop;
  (* anyseq *) logic [WIDTH-1:0] wdata;
  logic [1:0] clk_div = 0;
  logic wrst_n = 1'b1, rrst_n = 1'b1;
  logic full, empty;
  logic [PW-1:0] wlevel, rlevel;
  logic [WIDTH-1:0] rdata;
  logic [WIDTH-1:0] ref_mem [DEPTH];
  logic [PW-1:0] ref_wptr = '0, ref_rptr = '0;
  logic [5:0] wgap = 0, rgap = 0;
  logic wclk_prev = 0, rclk_prev = 0;
  logic [3:0] reset_hold = 0;
  logic [3:0] warmup = 0;
  logic traffic_ready = 0;
  wire w_rise = wclk && !wclk_prev;
  wire r_rise = rclk && !rclk_prev;
  wire push_accept = push && !full;
  wire pop_accept = pop && !empty;

  always_ff @(posedge gclk)
    clk_div <= clk_div + 1'b1;
  assign wclk = clk_div[0];
  assign rclk = clk_div[1];

  // Pulse asynchronous reset low from an initially high value and hold it
  // across global steps. Both clocks progress during reset and traffic.
  always_ff @(posedge gclk) begin
    wclk_prev <= wclk;
    rclk_prev <= rclk;
    if (w_rise) wgap <= 0;
    else wgap <= wgap + 1;
    if (r_rise) rgap <= 0;
    else rgap <= rgap + 1;
    if (reset_hold == 0) begin
      wrst_n <= 0;
      rrst_n <= 0;
      reset_hold <= 1;
    end else if (reset_hold < 4'd12) begin
      reset_hold <= reset_hold + 1'b1;
      assume (wgap <= 5);
      assume (rgap <= 5);
    end else if (reset_hold == 4'd12) begin
      wrst_n <= 1;
      rrst_n <= 1;
      reset_hold <= 4'd13;
    end else begin
      assume (wgap <= 5);
      assume (rgap <= 5);
    end
    if (wrst_n && rrst_n && !traffic_ready) begin
      if (warmup == 4'd11) traffic_ready <= 1;
      else warmup <= warmup + 1'b1;
    end
    if (!traffic_ready) begin
      assume (!push);
      assume (!pop);
    end else begin
      assume (!(push && full));
      assume (!(pop && empty));
    end
    if (wrst_n && rrst_n) begin
      cover (full);
      cover (pop_accept);
    end
  end

  always_ff @(posedge wclk or negedge wrst_n) begin
    if (!wrst_n) ref_wptr <= '0;
    else if (push_accept) ref_wptr <= ref_wptr + PW'(1);
  end

  always_ff @(posedge wclk) begin
    if (wrst_n && push_accept) ref_mem[ref_wptr[AW-1:0]] <= wdata;
  end

  always_ff @(posedge rclk or negedge rrst_n) begin
    if (!rrst_n) ref_rptr <= '0;
    else if (pop_accept) ref_rptr <= ref_rptr + PW'(1);
  end

  // Check the current head on the consuming edge, before the read pointer
  // advances. PLANT_ORDER changes only the checked data path and must fail.
  logic [WIDTH-1:0] checked_data;
`ifdef PLANT_ORDER
  assign checked_data = rdata ^ {{(WIDTH-1){1'b0}},1'b1};
`else
  assign checked_data = rdata;
`endif
  always_ff @(posedge rclk) begin
    if (rrst_n && traffic_ready && pop_accept)
      assert (checked_data == ref_mem[ref_rptr[AW-1:0]]);
  end

  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(WIDTH)) dut (
    .wclk(wclk), .wrst_n(wrst_n), .push(push), .wdata(wdata),
    .full(full), .wlevel(wlevel), .rclk(rclk), .rrst_n(rrst_n),
    .pop(pop), .rdata(rdata), .empty(empty), .rlevel(rlevel)
  );
endmodule
`default_nettype wire
