// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
//
// Generated from rdl/uart_regs.rdl by scripts/rdl_gen.py (`make rdl`, D-108). Do not edit: `make check-docs`
// refuses a stale copy. VERSION_DEPTH_LOG2_RST is the default DEPTH 16; the RTL computes the field (D-104).
// A package of constants: each user takes a few, so the unused ones are not a fault (the one waiver here).
/* verilator lint_off UNUSEDPARAM */
`default_nettype none

package uart_regs_pkg;

  // TXDATA
  localparam logic [7:0]  TXDATA_OFF = 8'h00;
  localparam logic [31:0] TXDATA_DATA_MSK = 32'h000000FF;
  localparam int unsigned TXDATA_DATA_LSB = 0;
  localparam int unsigned TXDATA_DATA_W   = 8;
  localparam logic [31:0] TXDATA_DATA_RST = 32'h00000000;
  localparam logic [31:0] TXDATA_MASK = 32'h000000FF;
  localparam logic [31:0] TXDATA_RST  = 32'h00000000;

  // RXDATA
  localparam logic [7:0]  RXDATA_OFF = 8'h04;
  localparam logic [31:0] RXDATA_DATA_MSK = 32'h000000FF;
  localparam int unsigned RXDATA_DATA_LSB = 0;
  localparam int unsigned RXDATA_DATA_W   = 8;
  localparam logic [31:0] RXDATA_DATA_RST = 32'h00000000;
  localparam logic [31:0] RXDATA_FE_MSK = 32'h00000100;
  localparam int unsigned RXDATA_FE_LSB = 8;
  localparam int unsigned RXDATA_FE_W   = 1;
  localparam logic [31:0] RXDATA_FE_RST = 32'h00000000;
  localparam logic [31:0] RXDATA_PE_MSK = 32'h00000200;
  localparam int unsigned RXDATA_PE_LSB = 9;
  localparam int unsigned RXDATA_PE_W   = 1;
  localparam logic [31:0] RXDATA_PE_RST = 32'h00000000;
  localparam logic [31:0] RXDATA_MASK = 32'h000003FF;
  localparam logic [31:0] RXDATA_RST  = 32'h00000000;

  // STATUS
  localparam logic [7:0]  STATUS_OFF = 8'h08;
  localparam logic [31:0] STATUS_TX_EMPTY_MSK = 32'h00000001;
  localparam int unsigned STATUS_TX_EMPTY_LSB = 0;
  localparam int unsigned STATUS_TX_EMPTY_W   = 1;
  localparam logic [31:0] STATUS_TX_EMPTY_RST = 32'h00000001;
  localparam logic [31:0] STATUS_TX_FULL_MSK = 32'h00000002;
  localparam int unsigned STATUS_TX_FULL_LSB = 1;
  localparam int unsigned STATUS_TX_FULL_W   = 1;
  localparam logic [31:0] STATUS_TX_FULL_RST = 32'h00000000;
  localparam logic [31:0] STATUS_RX_EMPTY_MSK = 32'h00000004;
  localparam int unsigned STATUS_RX_EMPTY_LSB = 2;
  localparam int unsigned STATUS_RX_EMPTY_W   = 1;
  localparam logic [31:0] STATUS_RX_EMPTY_RST = 32'h00000001;
  localparam logic [31:0] STATUS_RX_FULL_MSK = 32'h00000008;
  localparam int unsigned STATUS_RX_FULL_LSB = 3;
  localparam int unsigned STATUS_RX_FULL_W   = 1;
  localparam logic [31:0] STATUS_RX_FULL_RST = 32'h00000000;
  localparam logic [31:0] STATUS_TX_IDLE_MSK = 32'h00000010;
  localparam int unsigned STATUS_TX_IDLE_LSB = 4;
  localparam int unsigned STATUS_TX_IDLE_W   = 1;
  localparam logic [31:0] STATUS_TX_IDLE_RST = 32'h00000001;
  localparam logic [31:0] STATUS_BAUD_PEND_MSK = 32'h00000020;
  localparam int unsigned STATUS_BAUD_PEND_LSB = 5;
  localparam int unsigned STATUS_BAUD_PEND_W   = 1;
  localparam logic [31:0] STATUS_BAUD_PEND_RST = 32'h00000000;
  localparam logic [31:0] STATUS_MASK = 32'h0000003F;
  localparam logic [31:0] STATUS_RST  = 32'h00000015;

  // CTRL
  localparam logic [7:0]  CTRL_OFF = 8'h0C;
  localparam logic [31:0] CTRL_TX_EN_MSK = 32'h00000001;
  localparam int unsigned CTRL_TX_EN_LSB = 0;
  localparam int unsigned CTRL_TX_EN_W   = 1;
  localparam logic [31:0] CTRL_TX_EN_RST = 32'h00000000;
  localparam logic [31:0] CTRL_RX_EN_MSK = 32'h00000002;
  localparam int unsigned CTRL_RX_EN_LSB = 1;
  localparam int unsigned CTRL_RX_EN_W   = 1;
  localparam logic [31:0] CTRL_RX_EN_RST = 32'h00000000;
  localparam logic [31:0] CTRL_PARITY_EN_MSK = 32'h00000004;
  localparam int unsigned CTRL_PARITY_EN_LSB = 2;
  localparam int unsigned CTRL_PARITY_EN_W   = 1;
  localparam logic [31:0] CTRL_PARITY_EN_RST = 32'h00000000;
  localparam logic [31:0] CTRL_PARITY_ODD_MSK = 32'h00000008;
  localparam int unsigned CTRL_PARITY_ODD_LSB = 3;
  localparam int unsigned CTRL_PARITY_ODD_W   = 1;
  localparam logic [31:0] CTRL_PARITY_ODD_RST = 32'h00000000;
  localparam logic [31:0] CTRL_STOP2_MSK = 32'h00000010;
  localparam int unsigned CTRL_STOP2_LSB = 4;
  localparam int unsigned CTRL_STOP2_W   = 1;
  localparam logic [31:0] CTRL_STOP2_RST = 32'h00000000;
  localparam logic [31:0] CTRL_LOOPBACK_MSK = 32'h00000020;
  localparam int unsigned CTRL_LOOPBACK_LSB = 5;
  localparam int unsigned CTRL_LOOPBACK_W   = 1;
  localparam logic [31:0] CTRL_LOOPBACK_RST = 32'h00000000;
  localparam logic [31:0] CTRL_RX_THR_MSK = 32'h0001FF00;
  localparam int unsigned CTRL_RX_THR_LSB = 8;
  localparam int unsigned CTRL_RX_THR_W   = 9;
  localparam logic [31:0] CTRL_RX_THR_RST = 32'h00000001;
  localparam logic [31:0] CTRL_MASK = 32'h0001FF3F;
  localparam logic [31:0] CTRL_RST  = 32'h00000100;

  // BAUDDIV
  localparam logic [7:0]  BAUDDIV_OFF = 8'h10;
  localparam logic [31:0] BAUDDIV_DIV_MSK = 32'h0000FFFF;
  localparam int unsigned BAUDDIV_DIV_LSB = 0;
  localparam int unsigned BAUDDIV_DIV_W   = 16;
  localparam logic [31:0] BAUDDIV_DIV_RST = 32'h00000036;
  localparam logic [31:0] BAUDDIV_MASK = 32'h0000FFFF;
  localparam logic [31:0] BAUDDIV_RST  = 32'h00000036;

  // INT_EN
  localparam logic [7:0]  INT_EN_OFF = 8'h14;
  localparam logic [31:0] INT_EN_TX_EMPTY_MSK = 32'h00000001;
  localparam int unsigned INT_EN_TX_EMPTY_LSB = 0;
  localparam int unsigned INT_EN_TX_EMPTY_W   = 1;
  localparam logic [31:0] INT_EN_TX_EMPTY_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_RX_THR_MSK = 32'h00000002;
  localparam int unsigned INT_EN_RX_THR_LSB = 1;
  localparam int unsigned INT_EN_RX_THR_W   = 1;
  localparam logic [31:0] INT_EN_RX_THR_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_RX_TIMEOUT_MSK = 32'h00000004;
  localparam int unsigned INT_EN_RX_TIMEOUT_LSB = 2;
  localparam int unsigned INT_EN_RX_TIMEOUT_W   = 1;
  localparam logic [31:0] INT_EN_RX_TIMEOUT_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_TX_OVF_MSK = 32'h00000008;
  localparam int unsigned INT_EN_TX_OVF_LSB = 3;
  localparam int unsigned INT_EN_TX_OVF_W   = 1;
  localparam logic [31:0] INT_EN_TX_OVF_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_RX_OVR_MSK = 32'h00000010;
  localparam int unsigned INT_EN_RX_OVR_LSB = 4;
  localparam int unsigned INT_EN_RX_OVR_W   = 1;
  localparam logic [31:0] INT_EN_RX_OVR_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_FE_MSK = 32'h00000020;
  localparam int unsigned INT_EN_FE_LSB = 5;
  localparam int unsigned INT_EN_FE_W   = 1;
  localparam logic [31:0] INT_EN_FE_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_PE_MSK = 32'h00000040;
  localparam int unsigned INT_EN_PE_LSB = 6;
  localparam int unsigned INT_EN_PE_W   = 1;
  localparam logic [31:0] INT_EN_PE_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_TX_DONE_MSK = 32'h00000080;
  localparam int unsigned INT_EN_TX_DONE_LSB = 7;
  localparam int unsigned INT_EN_TX_DONE_W   = 1;
  localparam logic [31:0] INT_EN_TX_DONE_RST = 32'h00000000;
  localparam logic [31:0] INT_EN_MASK = 32'h000000FF;
  localparam logic [31:0] INT_EN_RST  = 32'h00000000;

  // INT_STATUS
  localparam logic [7:0]  INT_STATUS_OFF = 8'h18;
  localparam logic [31:0] INT_STATUS_TX_EMPTY_MSK = 32'h00000001;
  localparam int unsigned INT_STATUS_TX_EMPTY_LSB = 0;
  localparam int unsigned INT_STATUS_TX_EMPTY_W   = 1;
  localparam logic [31:0] INT_STATUS_TX_EMPTY_RST = 32'h00000001;
  localparam logic [31:0] INT_STATUS_RX_THR_MSK = 32'h00000002;
  localparam int unsigned INT_STATUS_RX_THR_LSB = 1;
  localparam int unsigned INT_STATUS_RX_THR_W   = 1;
  localparam logic [31:0] INT_STATUS_RX_THR_RST = 32'h00000000;
  localparam logic [31:0] INT_STATUS_RX_TIMEOUT_MSK = 32'h00000004;
  localparam int unsigned INT_STATUS_RX_TIMEOUT_LSB = 2;
  localparam int unsigned INT_STATUS_RX_TIMEOUT_W   = 1;
  localparam logic [31:0] INT_STATUS_RX_TIMEOUT_RST = 32'h00000000;
  localparam logic [31:0] INT_STATUS_TX_OVF_MSK = 32'h00000008;
  localparam int unsigned INT_STATUS_TX_OVF_LSB = 3;
  localparam int unsigned INT_STATUS_TX_OVF_W   = 1;
  localparam logic [31:0] INT_STATUS_TX_OVF_RST = 32'h00000000;
  localparam logic [31:0] INT_STATUS_RX_OVR_MSK = 32'h00000010;
  localparam int unsigned INT_STATUS_RX_OVR_LSB = 4;
  localparam int unsigned INT_STATUS_RX_OVR_W   = 1;
  localparam logic [31:0] INT_STATUS_RX_OVR_RST = 32'h00000000;
  localparam logic [31:0] INT_STATUS_FE_MSK = 32'h00000020;
  localparam int unsigned INT_STATUS_FE_LSB = 5;
  localparam int unsigned INT_STATUS_FE_W   = 1;
  localparam logic [31:0] INT_STATUS_FE_RST = 32'h00000000;
  localparam logic [31:0] INT_STATUS_PE_MSK = 32'h00000040;
  localparam int unsigned INT_STATUS_PE_LSB = 6;
  localparam int unsigned INT_STATUS_PE_W   = 1;
  localparam logic [31:0] INT_STATUS_PE_RST = 32'h00000000;
  localparam logic [31:0] INT_STATUS_TX_DONE_MSK = 32'h00000080;
  localparam int unsigned INT_STATUS_TX_DONE_LSB = 7;
  localparam int unsigned INT_STATUS_TX_DONE_W   = 1;
  localparam logic [31:0] INT_STATUS_TX_DONE_RST = 32'h00000000;
  localparam logic [31:0] INT_STATUS_MASK = 32'h000000FF;
  localparam logic [31:0] INT_STATUS_RST  = 32'h00000001;

  // VERSION
  localparam logic [7:0]  VERSION_OFF = 8'h1C;
  localparam logic [31:0] VERSION_MINOR_MSK = 32'h000000FF;
  localparam int unsigned VERSION_MINOR_LSB = 0;
  localparam int unsigned VERSION_MINOR_W   = 8;
  localparam logic [31:0] VERSION_MINOR_RST = 32'h00000001;
  localparam logic [31:0] VERSION_MAJOR_MSK = 32'h0000FF00;
  localparam int unsigned VERSION_MAJOR_LSB = 8;
  localparam int unsigned VERSION_MAJOR_W   = 8;
  localparam logic [31:0] VERSION_MAJOR_RST = 32'h00000000;
  localparam logic [31:0] VERSION_DEPTH_LOG2_MSK = 32'h000F0000;
  localparam int unsigned VERSION_DEPTH_LOG2_LSB = 16;
  localparam int unsigned VERSION_DEPTH_LOG2_W   = 4;
  localparam logic [31:0] VERSION_DEPTH_LOG2_RST = 32'h00000004;
  localparam logic [31:0] VERSION_ID_MSK = 32'hFF000000;
  localparam int unsigned VERSION_ID_LSB = 24;
  localparam int unsigned VERSION_ID_W   = 8;
  localparam logic [31:0] VERSION_ID_RST = 32'h00000055;
  localparam logic [31:0] VERSION_MASK = 32'hFF0FFFFF;
  localparam logic [31:0] VERSION_RST  = 32'h55040001;

endpackage

`default_nettype wire
/* verilator lint_on UNUSEDPARAM */
