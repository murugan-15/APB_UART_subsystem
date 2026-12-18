// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// uart_cfg_cdc: four-phase bundled-data crossing for a changing register value
// (D-084). The source holds payload through acknowledgement; changes while a
// transfer is in flight are coalesced and the newest value is sent afterward.
// Each reset input is synchronized in its own clock domain by the caller.
`default_nettype none

module uart_cfg_cdc #(
  parameter int unsigned WIDTH = 1,
  parameter logic [WIDTH-1:0] RESET_VALUE = '0
) (
  input  logic             sclk,
  input  logic             srst_n,
  input  logic [WIDTH-1:0] source_value,
  output logic             source_done,
  input  logic             dclk,
  input  logic             drst_n,
  input  logic             apply_enable,
  output logic [WIDTH-1:0] dest_value
`ifdef FORMAL_GCLK_MODEL
  , input logic            formal_gclk
`endif
);

  typedef enum logic [1:0] {IDLE, WAIT_ACK, WAIT_ACK_LOW} state_t;
  state_t state_q;
  logic [WIDTH-1:0] payload_q, sent_q;
  logic req_q, ack_q;

  (* ASYNC_REG = "TRUE" *) logic req_meta_sync_q, req_sync_sync_q;
  (* ASYNC_REG = "TRUE" *) logic ack_meta_sync_q, ack_sync_sync_q;

`ifdef FORMAL_GCLK_MODEL
  logic sclk_prev_formal = 1'b0, dclk_prev_formal = 1'b0;
  logic sclk_step, dclk_step;
  assign sclk_step = sclk && !sclk_prev_formal;
  assign dclk_step = dclk && !dclk_prev_formal;
  always_ff @(posedge formal_gclk) begin
    sclk_prev_formal <= sclk;
    dclk_prev_formal <= dclk;
  end
`endif

  // Source-domain four-phase controller. payload_q cannot change until ack is
  // observed, and source_value is sampled again after the return-to-zero phase.
`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (!srst_n) begin
      state_q   <= IDLE;
      payload_q <= RESET_VALUE;
      sent_q    <= RESET_VALUE;
      req_q     <= 1'b0;
      source_done <= 1'b0;
      ack_meta_sync_q <= 1'b0;
      ack_sync_sync_q <= 1'b0;
    end else if (sclk_step) begin
      source_done <= 1'b0;
      ack_meta_sync_q <= ack_q;
      ack_sync_sync_q <= ack_meta_sync_q;
      case (state_q)
        IDLE: if (!ack_sync_sync_q && (source_value != sent_q)) begin
          payload_q <= source_value;
          sent_q    <= source_value;
          req_q     <= 1'b1;
          state_q   <= WAIT_ACK;
        end
        WAIT_ACK: if (ack_sync_sync_q) begin
          req_q   <= 1'b0;
          state_q <= WAIT_ACK_LOW;
        end
        WAIT_ACK_LOW: if (!ack_sync_sync_q) begin
          state_q <= IDLE;
          if (source_value == sent_q) source_done <= 1'b1;
        end
        default: state_q <= IDLE;
      endcase
    end
  end
`else
  always_ff @(posedge sclk or negedge srst_n) begin
    if (!srst_n) begin
      state_q   <= IDLE;
      payload_q <= RESET_VALUE;
      sent_q    <= RESET_VALUE;
      req_q     <= 1'b0;
      source_done <= 1'b0;
      ack_meta_sync_q <= 1'b0;
      ack_sync_sync_q <= 1'b0;
    end else begin
      source_done <= 1'b0;
      ack_meta_sync_q <= ack_q;
      ack_sync_sync_q <= ack_meta_sync_q;
      case (state_q)
        IDLE: if (!ack_sync_sync_q && (source_value != sent_q)) begin
          payload_q <= source_value;
          sent_q    <= source_value;
          req_q     <= 1'b1;
          state_q   <= WAIT_ACK;
        end
        WAIT_ACK: if (ack_sync_sync_q) begin
          req_q   <= 1'b0;
          state_q <= WAIT_ACK_LOW;
        end
        WAIT_ACK_LOW: if (!ack_sync_sync_q) begin
          state_q <= IDLE;
          if (source_value == sent_q) source_done <= 1'b1;
        end
        default: state_q <= IDLE;
      endcase
    end
  end
`endif

  // Destination synchronizes only the request level; bundled data remains
  // stable for the two request-flop cycles and throughout acknowledgement.
`ifdef FORMAL_GCLK_MODEL
  always_ff @(posedge formal_gclk) begin
    if (!drst_n) begin
      req_meta_sync_q <= 1'b0;
      req_sync_sync_q <= 1'b0;
      ack_q           <= 1'b0;
      dest_value      <= RESET_VALUE;
    end else if (dclk_step) begin
      req_meta_sync_q <= req_q;
      req_sync_sync_q <= req_meta_sync_q;
      if (req_sync_sync_q && !ack_q && apply_enable) begin
`ifdef PLANT_CFG_PAYLOAD
        dest_value <= payload_q ^ WIDTH'(1);
`else
        dest_value <= payload_q;
`endif
        ack_q      <= 1'b1;
      end else if (!req_sync_sync_q && ack_q) begin
        ack_q <= 1'b0;
      end
    end
  end
`else
  always_ff @(posedge dclk or negedge drst_n) begin
    if (!drst_n) begin
      req_meta_sync_q <= 1'b0;
      req_sync_sync_q <= 1'b0;
      ack_q           <= 1'b0;
      dest_value      <= RESET_VALUE;
    end else begin
      req_meta_sync_q <= req_q;
      req_sync_sync_q <= req_meta_sync_q;
      if (req_sync_sync_q && !ack_q && apply_enable) begin
        dest_value <= payload_q;
        ack_q      <= 1'b1;
      end else if (!req_sync_sync_q && ack_q) begin
        ack_q <= 1'b0;
      end
    end
  end
`endif

  // D-084 control contract: the bundled payload cannot change during either
  // request/acknowledge return phase, and destination acceptance waits for the
  // request plus its explicit apply permission.
`ifdef FORMAL
  assert property (@(posedge sclk) disable iff (!srst_n)
    (state_q != IDLE && $past(state_q != IDLE)) |-> $stable(payload_q));
  assert property (@(posedge dclk) disable iff (!drst_n)
    $rose(ack_q) |-> $past(req_sync_sync_q && !ack_q && apply_enable));
  cover property (@(posedge sclk) disable iff (!srst_n)
    state_q == WAIT_ACK && source_value != sent_q);
`endif

endmodule

`default_nettype wire
