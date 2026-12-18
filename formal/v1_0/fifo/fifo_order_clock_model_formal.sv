`default_nettype none
module fifo_order_clock_model_formal(
  (* gclk *) input logic formal_gclk,
  input logic wclk,
  input logic rclk,
  input logic push,
  input logic pop,
  input logic [1:0] wdata
);
  localparam int DEPTH = 4;
  localparam int WIDTH = 2;
  localparam int AW = $clog2(DEPTH);
  localparam int PW = AW + 1;

  logic wrst_n = 1'b0, rrst_n = 1'b0;
  logic [2:0] reset_steps = 0;
  logic [5:0] wgap = 0, rgap = 0;
  logic wclk_prev = 0, rclk_prev = 0;
  logic [PW-1:0] ref_wptr = '0, ref_rptr = '0;
  logic [WIDTH-1:0] ref_mem [DEPTH];
  logic full, empty;
  logic [PW-1:0] wlevel, rlevel;
  logic [WIDTH-1:0] rdata;

  wire w_rise = wclk && !wclk_prev;
  wire r_rise = rclk && !rclk_prev;
  wire traffic_ready = wrst_n && rrst_n && (reset_steps == 3'd4);
  wire push_accept = push && !full;
  wire pop_accept = pop && !empty;
  logic [WIDTH-1:0] checked_data;

`ifdef PLANT_ORDER
  assign checked_data = rdata ^ {{(WIDTH-1){1'b0}}, 1'b1};
`else
  assign checked_data = rdata;
`endif

  // Reset is held asserted for four global steps, then released monotonically.
  always_ff @(posedge formal_gclk) begin
    if (reset_steps < 3'd4) begin
      reset_steps <= reset_steps + 1'b1;
      wrst_n <= 1'b0;
      rrst_n <= 1'b0;
    end else begin
      wrst_n <= 1'b1;
      rrst_n <= 1'b1;
    end

    wclk_prev <= wclk;
    rclk_prev <= rclk;
    if (!wrst_n || w_rise) wgap <= 0;
    else wgap <= wgap + 1'b1;
    if (!rrst_n || r_rise) rgap <= 0;
    else rgap <= rgap + 1'b1;

    if (wrst_n) assume (wgap <= 5);
    if (rrst_n) assume (rgap <= 5);
    if (!traffic_ready) begin
      assume (!push);
      assume (!pop);
    end else begin
      assume (!(push && full));
      assume (!(pop && empty));
    end

    if (!wrst_n) ref_wptr <= '0;
    else if (w_rise && push_accept) begin
      ref_mem[ref_wptr[AW-1:0]] <= wdata;
      ref_wptr <= ref_wptr + PW'(1);
    end

    if (!rrst_n) ref_rptr <= '0;
    else if (r_rise && pop_accept) begin
      assert (checked_data == ref_mem[ref_rptr[AW-1:0]]);
      ref_rptr <= ref_rptr + PW'(1);
    end

    cover (!wrst_n && reset_steps < 3'd4);
    cover (traffic_ready && w_rise);
    cover (traffic_ready && r_rise);
    cover (traffic_ready && w_rise && push_accept);
    cover (traffic_ready && r_rise && pop_accept);
  end

  uart_async_fifo #(.DEPTH(DEPTH), .WIDTH(WIDTH)) dut (
    .wclk(wclk), .wrst_n(wrst_n), .push(push), .wdata(wdata),
    .full(full), .wlevel(wlevel), .rclk(rclk), .rrst_n(rrst_n),
    .pop(pop), .rdata(rdata), .empty(empty), .rlevel(rlevel),
    .formal_gclk(formal_gclk)
  );
endmodule
`default_nettype wire
