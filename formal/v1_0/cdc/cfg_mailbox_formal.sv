`default_nettype none
module cfg_mailbox_formal(
  (* gclk *) input logic formal_gclk,
  input logic sclk,
  input logic dclk,
  input logic [3:0] source_next,
  input logic apply_next
);
  localparam int WIDTH = 4;
  localparam logic [WIDTH-1:0] RESET_VALUE = 4'h0;

  logic [2:0] reset_steps = 0;
  logic srst_n = 1'b0, drst_n = 1'b0;
  logic sclk_prev = 1'b0, dclk_prev = 1'b0;
  logic [5:0] sgap = 0, dgap = 0;
  logic [WIDTH-1:0] source_value = RESET_VALUE;
  logic apply_enable = 1'b0;
  logic source_done, dut_sclk_step, dut_dclk_step;

  logic req_prev = 1'b0, ack_prev = 1'b0;
  logic prev_sclk_step = 1'b0, prev_dclk_step = 1'b0;
  logic txn_pending = 1'b0, dest_check_pending = 1'b0;
  logic payload_hold_active = 1'b0;
  logic [WIDTH-1:0] txn_payload = RESET_VALUE;
  logic [WIDTH-1:0] accepted_payload = RESET_VALUE;
  logic [WIDTH-1:0] held_payload = RESET_VALUE;
  logic [WIDTH-1:0] dest_value;

  wire sclk_rise = sclk && !sclk_prev;
  wire dclk_rise = dclk && !dclk_prev;
  wire traffic_ready = (reset_steps >= 3'd4) && srst_n && drst_n;
  wire request_rise = dut.req_q && !req_prev;
  wire dest_accept = dut_dclk_step && dut.req_sync_sync_q && !dut.ack_q && apply_enable;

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

    // Model source and destination controls as domain registers. They change
    // only on their own sampled rising edges, as synchronous inputs do.
    if (!srst_n) source_value <= RESET_VALUE;
    else if (sclk_rise) source_value <= source_next;
    if (!drst_n) apply_enable <= 1'b0;
    else if (dclk_rise) apply_enable <= apply_next;

    if (!traffic_ready) begin
      assume (source_next == RESET_VALUE);
      assume (!apply_next);
    end

    req_prev <= dut.req_q;
    ack_prev <= dut.ack_q;
    prev_sclk_step <= dut_sclk_step;
    prev_dclk_step <= dut_dclk_step;

    if (!srst_n || !drst_n) begin
      txn_pending <= 1'b0;
      dest_check_pending <= 1'b0;
      payload_hold_active <= 1'b0;
      txn_payload <= RESET_VALUE;
      accepted_payload <= RESET_VALUE;
      held_payload <= RESET_VALUE;
      if (reset_steps >= 3'd1) begin
        if (!srst_n) begin
          assert (!dut.req_q);
          assert (dut.payload_q == RESET_VALUE);
          assert (dut.sent_q == RESET_VALUE);
          assert (!source_done);
          assert (!dut.ack_meta_sync_q && !dut.ack_sync_sync_q);
        end
        if (!drst_n) begin
          assert (!dut.ack_q);
          assert (dut.dest_value == RESET_VALUE);
          assert (!dut.req_meta_sync_q && !dut.req_sync_sync_q);
        end
      end
    end else begin
      // A one-entry monitor checks the mailbox's single outstanding request.
      if (request_rise) begin
        assert (!txn_pending);
        txn_pending <= 1'b1;
        txn_payload <= dut.payload_q;
        held_payload <= dut.payload_q;
        payload_hold_active <= 1'b1;
      end
      if (dest_accept) begin
        assert (txn_pending);
        assert (dut.payload_q == txn_payload);
        txn_pending <= 1'b0;
        accepted_payload <= dut.payload_q;
      end

      // Destination data must equal the accepted bundled payload on the next
      // global sample. The PLANT_CFG_PAYLOAD fault corrupts that RTL transfer.
      if (dest_check_pending) assert (dut.dest_value == accepted_payload);
      dest_check_pending <= dest_accept;

      // Hold the bundled payload from request launch through ack return.
      if (payload_hold_active) begin
        assert (dut.payload_q == held_payload);
        if (!dut.req_q && !dut.ack_sync_sync_q)
          payload_hold_active <= 1'b0;
      end

      // The handshake controls may change only after an edge in their owner
      // domain; the delayed edge flags account for nonblocking sampling.
      if ((dut.req_q != req_prev) && !prev_sclk_step) assert (1'b0);
      if ((dut.ack_q != ack_prev) && !prev_dclk_step) assert (1'b0);

    end

    cover (!srst_n && reset_steps >= 3'd1);
    cover (traffic_ready && request_rise);
    cover (traffic_ready && dest_accept);
    cover (traffic_ready && dest_check_pending);
    cover (traffic_ready && dut.req_q && (source_value != dut.sent_q));
  end

  uart_cfg_cdc #(.WIDTH(WIDTH), .RESET_VALUE(RESET_VALUE)) dut (
    .sclk(sclk), .srst_n(srst_n), .source_value(source_value),
    .source_done(source_done), .dclk(dclk), .drst_n(drst_n),
    .apply_enable(apply_enable), .dest_value(dest_value), .formal_gclk(formal_gclk)
  );
  assign dut_sclk_step = dut.sclk_step;
  assign dut_dclk_step = dut.dclk_step;
endmodule
`default_nettype wire
