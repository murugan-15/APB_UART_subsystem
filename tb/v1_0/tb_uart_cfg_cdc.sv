// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// Directed check for D-084's bundled-data four-phase configuration crossing.
`default_nettype none

module tb_uart_cfg_cdc;
  logic sclk, dclk;
  logic srst_n = 1'b0, drst_n = 1'b0;
  logic [7:0] source_value = 8'h00, dest_value;
  logic source_done;

  initial begin sclk = 1'b0; forever #5 sclk = ~sclk; end
  initial begin dclk = 1'b0; forever #13 dclk = ~dclk; end

  uart_cfg_cdc #(.WIDTH(8), .RESET_VALUE(8'h00)) u_dut (
    .sclk(sclk), .srst_n(srst_n), .source_value(source_value), .source_done(source_done),
    .dclk(dclk), .drst_n(drst_n), .apply_enable(1'b1), .dest_value(dest_value)
  );

  initial begin
    repeat (3) @(posedge sclk);
    srst_n = 1'b1;
    repeat (3) @(posedge dclk);
    drst_n = 1'b1;
    @(negedge sclk);
    source_value = 8'h12;
    wait (dest_value == 8'h12);
    // Change the source repeatedly while the first acknowledgement is still
    // returning. The pending mailbox must deliver the newest value afterward.
    @(negedge sclk); source_value = 8'h23;
    @(negedge sclk); source_value = 8'h34;
    wait (dest_value == 8'h34);
    wait (source_done);
    if (dest_value !== 8'h34) $fatal(1, "configuration did not settle to the latest value");
    $display("PASS uart_cfg_cdc first=12 latest=34");
    $finish;
  end

  initial begin
    #5000;
    $fatal(1, "configuration handshake timed out");
  end
endmodule

`default_nettype wire
