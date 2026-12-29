// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`default_nettype none
module basys3_uart (
  input logic CLK100MHZ, input logic btnC, input logic RsRx, input logic [2:0] sw,
  output logic RsTx, output logic [1:0] led
);
  typedef enum logic [3:0] {B_RESET, B_CTRL, B_TX, B_STATUS, B_RX, B_TXWAIT, B_SETUP, B_ACCESS} state_t;
  state_t state_q, return_q;
  logic [31:0] prdata, pwdata_q;
  logic [11:0] paddr_q, paddr;
  logic [31:0] pwdata;
  logic psel, penable, pwrite, pready, pslverr, irq;
  logic write_q;
  logic [7:0] rx_byte_q;
  logic [23:0] delay_q;
  (* ASYNC_REG = "TRUE" *) logic [2:0] sw_meta_q;
  (* ASYNC_REG = "TRUE" *) logic [2:0] sw_sync_q;
  logic [1:0] sw_settle_q;

  function automatic logic [15:0] bauddiv_for_switch(input logic [2:0] code);
    case (code)
      3'b000: bauddiv_for_switch = 16'd651; // 9600 baud
      3'b001: bauddiv_for_switch = 16'd326; // 19200 baud
      3'b010: bauddiv_for_switch = 16'd163; // 38400 baud
      3'b011: bauddiv_for_switch = 16'd109; // 57600 baud
      3'b100: bauddiv_for_switch = 16'd54;  // 115200 baud
      3'b101: bauddiv_for_switch = 16'd27;  // 230400 baud
      default: bauddiv_for_switch = 16'd54; // reserved codes default to 115200 baud
    endcase
  endfunction

  assign psel = (state_q == B_SETUP) || (state_q == B_ACCESS);
  assign penable = state_q == B_ACCESS;
  assign paddr = paddr_q;
  assign pwdata = pwdata_q;
  assign pwrite = psel && write_q;

  always_ff @(posedge CLK100MHZ or posedge btnC) begin
    if (btnC) begin
      state_q <= B_RESET; return_q <= B_RESET; paddr_q <= 0; pwdata_q <= 0; write_q <= 1'b0;
      rx_byte_q <= 0; delay_q <= 0;
      sw_meta_q <= '0; sw_sync_q <= '0; sw_settle_q <= '0;
    end else begin
      sw_meta_q <= sw;
      sw_sync_q <= sw_meta_q;
      case (state_q)
        // Wait for both switch synchronizer stages before selecting the boot rate.
        // Change SW[2:0], then press/release btnC to apply the new BAUDDIV.
        B_RESET: begin
          if (sw_settle_q < 2) sw_settle_q <= sw_settle_q + 1'b1;
          else begin
            paddr_q <= 12'h010; pwdata_q <= {16'b0, bauddiv_for_switch(sw_sync_q)};
            write_q <= 1'b1; return_q <= B_CTRL; state_q <= B_SETUP;
          end
        end
        B_CTRL: begin paddr_q <= 12'h00c; pwdata_q <= 32'h00000103; write_q <= 1'b1; return_q <= B_TX; state_q <= B_SETUP; end
        B_TX: begin paddr_q <= 12'h000; pwdata_q <= 32'h00000055; write_q <= 1'b1; return_q <= B_STATUS; state_q <= B_SETUP; end
        B_STATUS: begin
          if (delay_q != 24'd1000000) delay_q <= delay_q + 1'b1;
          else begin paddr_q <= 12'h008; pwdata_q <= 0; write_q <= 1'b0; return_q <= B_STATUS; state_q <= B_SETUP; delay_q <= 0; end
        end
        B_RX: begin paddr_q <= 12'h004; pwdata_q <= 0; write_q <= 1'b0; return_q <= B_TXWAIT; state_q <= B_SETUP; end
        B_TXWAIT: begin paddr_q <= 12'h008; pwdata_q <= 0; write_q <= 1'b0; return_q <= B_TXWAIT; state_q <= B_SETUP; end
        B_SETUP: state_q <= B_ACCESS;
        B_ACCESS: if (pready) begin
          if (pslverr) state_q <= B_RESET;
          else if (return_q == B_STATUS && !pwrite && !prdata[2]) state_q <= B_RX;
          else if (return_q == B_TXWAIT && !pwrite && paddr_q == 12'h004) begin rx_byte_q <= prdata[7:0]; paddr_q <= 12'h008; pwdata_q <= 0; write_q <= 1'b0; return_q <= B_TXWAIT; state_q <= B_SETUP; end
          else if (return_q == B_TXWAIT && !pwrite && paddr_q == 12'h008 && !prdata[1]) begin paddr_q <= 12'h000; pwdata_q <= {24'h0, rx_byte_q}; write_q <= 1'b1; return_q <= B_STATUS; state_q <= B_SETUP; end
          else state_q <= return_q;
        end
        default: state_q <= B_RESET;
      endcase
    end
  end

  apb_uart #(.DEPTH(16), .ADDR_W(12)) u_uart (
    .pclk(CLK100MHZ), .clk_uart(CLK100MHZ), .presetn(!btnC), .psel(psel), .penable(penable),
    .pwrite(pwrite), .paddr(paddr_q), .pwdata(pwdata_q), .prdata(prdata), .pready(pready),
    .pslverr(pslverr), .uart_rx(RsRx), .uart_tx(RsTx), .irq(irq)
  );
  assign led[0] = (state_q == B_TXWAIT);
  assign led[1] = pslverr | irq;
endmodule
`default_nettype wire
