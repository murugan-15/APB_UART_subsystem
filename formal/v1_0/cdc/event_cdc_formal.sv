`default_nettype none
module event_cdc_formal(
  (* gclk *) input logic formal_gclk,
  input logic sclk,
  input logic dclk,
  input logic event_pulse
);
  localparam int DEPTH = 4;
  logic [2:0] reset_steps = 0;
  logic srst_n = 1'b0, drst_n = 1'b0;
  logic sclk_prev = 1'b0, dclk_prev = 1'b0;
  logic [5:0] sgap = 0, dgap = 0;
  logic [2:0] accepted_count = 0, delivered_count = 0;
  logic overflow_prev = 1'b0, overflow_attempt_pending = 1'b0;
  logic overflow, event_out;
  wire sclk_rise = sclk && !sclk_prev;
  wire dclk_rise = dclk && !dclk_prev;
  wire traffic_ready = (reset_steps >= 3'd4) && srst_n && drst_n;
  wire [2:0] occupancy = accepted_count - delivered_count;

  always_ff @(posedge formal_gclk) begin
    if (reset_steps < 3'd4) begin
      reset_steps <= reset_steps + 1'b1;
      srst_n <= 1'b0;
      drst_n <= 1'b0;
    end else begin
      srst_n <= 1'b1;
      drst_n <= 1'b1;
    end
    sclk_prev <= sclk;
    dclk_prev <= dclk;
    if (!srst_n || sclk_rise) sgap <= 0;
    else sgap <= sgap + 1'b1;
    if (!drst_n || dclk_rise) dgap <= 0;
    else dgap <= dgap + 1'b1;
    if (srst_n) assume (sgap <= 5);
    if (drst_n) assume (dgap <= 5);

    if (!traffic_ready) assume (!event_pulse);
    if (event_pulse) begin
      assume (sclk_rise);
`ifndef FORMAL_OVERFLOW_CASE
      assume (!dut.full && (dut.wlevel < 3'(DEPTH)));
`endif
    end

    if (!srst_n || !drst_n) begin
      accepted_count <= 0;
      delivered_count <= 0;
      overflow_prev <= 1'b0;
      overflow_attempt_pending <= 1'b0;
    end else begin
      if (sclk_rise && dut.u_event_fifo.push_act)
        accepted_count <= accepted_count + 3'd1;
      if (dclk_rise && dut.u_event_fifo.pop_act)
        delivered_count <= delivered_count + 3'd1;
      overflow_prev <= overflow;
      overflow_attempt_pending <= event_pulse && sclk_rise && dut.full;
    end

    if (reset_steps >= 3'd1) begin
`ifdef FORMAL_OVERFLOW_CASE
      if (srst_n && overflow_prev) assert (overflow);
      if (srst_n && overflow_attempt_pending) assert (overflow);
`else
      assert (!overflow); // this task assumes no source attempt while full
`endif
      assert (occupancy <= 3'(DEPTH));
      if (dclk_rise) assert (event_out == dut.pop);
      if (event_out) assert (!dut.empty && dut.token_out);
    end

`ifndef FORMAL_OVERFLOW_CASE
    cover (!srst_n && reset_steps >= 3'd1);
    cover (traffic_ready && event_pulse && dut.push);
    cover (traffic_ready && dclk_rise && event_out);
    cover (traffic_ready && dut.full);
`else
    cover (!srst_n && reset_steps >= 3'd1);
    cover (traffic_ready && dut.full);
    cover (traffic_ready && event_pulse && sclk_rise && dut.full);
    cover (traffic_ready && overflow);
`endif
  end

  uart_event_cdc #(.DEPTH(DEPTH), .ASSERT_ON_OVERFLOW(1'b0)) dut (
    .sclk(sclk), .srst_n(srst_n), .event_in(event_pulse), .overflow(overflow),
    .dclk(dclk), .drst_n(drst_n), .event_out(event_out), .formal_gclk(formal_gclk)
  );
endmodule
`default_nettype wire
