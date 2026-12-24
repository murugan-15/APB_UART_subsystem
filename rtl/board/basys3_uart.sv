// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`default_nettype none
module basys3_uart (
  input logic CLK100MHZ, input logic btnC, input logic RsRx,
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

  assign psel = (state_q == B_SETUP) || (state_q == B_ACCESS);
  assign penable = state_q == B_ACCESS;
  assign paddr = paddr_q;
  assign pwdata = pwdata_q;
  assign pwrite = psel && write_q;

  always_ff @(posedge CLK100MHZ or posedge btnC) begin
    if (btnC) begin
      state_q <= B_RESET; return_q <= B_RESET; paddr_q <= 0; pwdata_q <= 0; write_q <= 1'b0;
      rx_byte_q <= 0; delay_q <= 0;
    end else begin
      case (state_q)
        B_RESET: begin paddr_q <= 12'h010; pwdata_q <= 32'd54; write_q <= 1'b1; return_q <= B_CTRL; state_q <= B_SETUP; end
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
