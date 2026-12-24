// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`default_nettype none

module basys3_uart (
  input  logic       CLK100MHZ,
  input  logic       btnC,
  input  logic       RsRx,
  output logic       RsTx,
  output logic [1:0] led
);
  typedef enum logic [2:0] {S_RESET, S_BAUD, S_CTRL, S_SEND, S_WAIT, S_READ, S_ECHO} state_t;
  state_t state_q;
  logic [31:0] prdata;
  logic        psel, penable, pwrite, pready, pslverr;
  logic [11:0] paddr;
  logic [31:0] pwdata;
  logic [7:0]  message_q;
  logic [23:0] delay_q;
  logic        irq;
  logic        led_pass;

  assign paddr   = (state_q == S_BAUD) ? 12'h010 :
                   (state_q == S_CTRL) ? 12'h00c :
                   (state_q == S_SEND) ? 12'h000 : 12'h004;
  assign pwdata  = (state_q == S_BAUD) ? 32'd54 :
                   (state_q == S_CTRL) ? 32'h00000123 : {24'h0, message_q};
  assign pwrite  = (state_q == S_BAUD) || (state_q == S_CTRL) || (state_q == S_SEND);
  assign psel    = (state_q != S_RESET) && (state_q != S_WAIT) && (state_q != S_READ) && (state_q != S_ECHO);
  assign penable = psel;

  always_ff @(posedge CLK100MHZ or posedge btnC) begin
    if (btnC) begin
      state_q   <= S_RESET;
      message_q <= "U";
      delay_q   <= 24'd0;
      led_pass  <= 1'b0;
    end else begin
      case (state_q)
        S_RESET: begin state_q <= S_BAUD; led_pass <= 1'b0; end
        S_BAUD:  if (pready) state_q <= S_CTRL;
        S_CTRL:  if (pready) state_q <= S_SEND;
        S_SEND:  if (pready) state_q <= S_WAIT;
        S_WAIT: begin
          if (delay_q == 24'd1000000) begin delay_q <= 0; state_q <= S_READ; end
          else delay_q <= delay_q + 1'b1;
        end
        S_READ: begin
          if (!prdata[2]) begin message_q <= prdata[7:0]; state_q <= S_ECHO; end
          else state_q <= S_WAIT;
        end
        S_ECHO: if (!prdata[1]) begin state_q <= S_SEND; led_pass <= 1'b1; end
        default: state_q <= S_RESET;
      endcase
    end
  end

  apb_uart #(.DEPTH(16), .ADDR_W(12)) u_uart (
    .pclk(CLK100MHZ), .clk_uart(CLK100MHZ), .presetn(!btnC),
    .psel(psel), .penable(penable), .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata),
    .prdata(prdata), .pready(pready), .pslverr(pslverr), .uart_rx(RsRx), .uart_tx(RsTx), .irq(irq)
  );
  assign led[0] = led_pass;
  assign led[1] = pslverr | irq;
endmodule

`default_nettype wire
