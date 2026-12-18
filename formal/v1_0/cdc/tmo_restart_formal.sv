`default_nettype none
module tmo_restart_formal(
  (* gclk *) input logic formal_gclk,
  input logic pclk,
  input logic uclk,
  input logic rx_read,
  input logic tick
);
  localparam int DEPTH = 4;
  logic [2:0] reset_steps = 0;
  logic prst_n = 1'b0, urst_n = 1'b0;
  logic pclk_prev = 1'b0, uclk_prev = 1'b0;
  logic [5:0] pgap = 0, ugap = 0;
  logic [2:0] accepted_count = 0, restarted_count = 0;
  logic overflow_prev = 1'b0, overflow_attempt_pending = 1'b0;
  logic restart, overflow;
  wire pclk_rise = pclk && !pclk_prev;
  wire uclk_rise = uclk && !uclk_prev;
  wire traffic_ready = (reset_steps >= 3'd4) && prst_n && urst_n;
  wire [2:0] occupancy = accepted_count - restarted_count;

  always_ff @(posedge formal_gclk) begin
    if (reset_steps < 3'd4) begin
      reset_steps <= reset_steps + 1'b1;
      prst_n <= 1'b0;
      urst_n <= 1'b0;
    end else begin
      prst_n <= 1'b1;
      urst_n <= 1'b1;
    end
    pclk_prev <= pclk;
    uclk_prev <= uclk;
    if (!prst_n || pclk_rise) pgap <= 0;
    else pgap <= pgap + 1'b1;
    if (!urst_n || uclk_rise) ugap <= 0;
    else ugap <= ugap + 1'b1;
    if (prst_n) assume (pgap <= 5);
    if (urst_n) assume (ugap <= 5);

    if (!traffic_ready) begin
      assume (!rx_read);
      assume (!tick);
    end
    if (rx_read) begin
      assume (pclk_rise);
`ifndef FORMAL_OVERFLOW_CASE
      assume (!dut.full && (dut.wlevel < 3'(DEPTH)));
`endif
    end
    if (tick) assume (uclk_rise);

    if (!prst_n || !urst_n) begin
      accepted_count <= 0;
      restarted_count <= 0;
      overflow_prev <= 1'b0;
      overflow_attempt_pending <= 1'b0;
    end else begin
      if (pclk_rise && dut.u_read_events.push_act)
        accepted_count <= accepted_count + 3'd1;
      if (uclk_rise && dut.u_read_events.pop_act)
        restarted_count <= restarted_count + 3'd1;
      overflow_prev <= overflow;
      overflow_attempt_pending <= rx_read && pclk_rise && dut.full;
    end

    if (reset_steps >= 3'd1) begin
`ifdef FORMAL_OVERFLOW_CASE
      if (prst_n && overflow_prev) assert (overflow);
      if (prst_n && overflow_attempt_pending) assert (overflow);
`else
      assert (!overflow); // this task models bounded no-overflow traffic
`endif
      assert (occupancy <= 3'(DEPTH));
      if (uclk_rise) assert (restart == dut.pop);
      if (restart) assert (tick && !dut.empty && dut.token_out);
    end

`ifndef FORMAL_OVERFLOW_CASE
    cover (!prst_n && reset_steps >= 3'd1);
    cover (traffic_ready && rx_read && dut.push);
    cover (traffic_ready && uclk_rise && restart);
    cover (traffic_ready && dut.full);
    cover (traffic_ready && dut.rlevel > 3'd1 && uclk_rise && restart);
`else
    cover (!prst_n && reset_steps >= 3'd1);
    cover (traffic_ready && dut.full);
    cover (traffic_ready && rx_read && pclk_rise && dut.full);
    cover (traffic_ready && overflow);
`endif
  end

  uart_tmo_restart_cdc #(.DEPTH(DEPTH), .ASSERT_ON_OVERFLOW(1'b0)) dut (
    .pclk(pclk), .prst_n(prst_n), .rx_read(rx_read), .uclk(uclk),
    .urst_n(urst_n), .tick(tick), .restart(restart), .overflow(overflow),
    .formal_gclk(formal_gclk)
  );
endmodule
`default_nettype wire
