// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`timescale 1ns/1ps
`default_nettype none

interface apb_uart_uvm_if;
  logic pclk;
  logic clk_uart;
  logic presetn;
  logic psel, penable, pwrite;
  logic [11:0] paddr;
  logic [31:0] pwdata, prdata;
  logic pready, pslverr;
  logic uart_rx, uart_tx, irq;
endinterface

`default_nettype wire
