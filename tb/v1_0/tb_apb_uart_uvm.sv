// SPDX-License-Identifier: Apache-2.0
// SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
`timescale 1ns/1ps
`default_nettype none

module tb_apb_uart_uvm;
  import uvm_pkg::*;

  apb_uart_uvm_if bus();

  initial begin bus.pclk = 0; forever #5 bus.pclk = ~bus.pclk; end
  initial begin bus.clk_uart = 0; #2; forever #7 bus.clk_uart = ~bus.clk_uart; end

  initial begin
    bus.presetn = 0;
    bus.psel = 0; bus.penable = 0; bus.pwrite = 0;
    bus.paddr = '0; bus.pwdata = '0; bus.uart_rx = 1;
    repeat (4) @(posedge bus.pclk);
    #1 bus.presetn = 1;
  end

  apb_uart #(.DEPTH(16), .ADDR_W(12)) dut (
    .pclk(bus.pclk), .clk_uart(bus.clk_uart), .presetn(bus.presetn),
    .psel(bus.psel), .penable(bus.penable), .pwrite(bus.pwrite),
    .paddr(bus.paddr), .pwdata(bus.pwdata), .prdata(bus.prdata),
    .pready(bus.pready), .pslverr(bus.pslverr), .uart_rx(bus.uart_rx),
    .uart_tx(bus.uart_tx), .irq(bus.irq)
  );

  class apb_uart_uvm_item extends uvm_sequence_item;
    rand bit write;
    rand bit [11:0] addr;
    rand bit [31:0] data;
    bit [31:0] read_data;
    bit slverr;
    `uvm_object_utils(apb_uart_uvm_item)
    function new(string name = "apb_uart_uvm_item"); super.new(name); endfunction
  endclass

  class apb_uart_uvm_driver extends uvm_driver #(apb_uart_uvm_item);
    `uvm_component_utils(apb_uart_uvm_driver)
    virtual apb_uart_uvm_if vif;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual apb_uart_uvm_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "APB interface was not configured")
    endfunction
    task run_phase(uvm_phase phase);
      apb_uart_uvm_item item;
      vif.psel = 0; vif.penable = 0; vif.pwrite = 0;
      forever begin
        seq_item_port.get_next_item(item);
        @(negedge vif.pclk);
        vif.psel = 1; vif.penable = 0; vif.pwrite = item.write;
        vif.paddr = item.addr; vif.pwdata = item.data;
        @(negedge vif.pclk);
        vif.penable = 1;
        do @(posedge vif.pclk); while (vif.pready !== 1'b1);
        #1;
        item.read_data = vif.prdata;
        item.slverr = vif.pslverr;
        @(negedge vif.pclk);
        vif.psel = 0; vif.penable = 0; vif.pwrite = 0;
        seq_item_port.item_done();
      end
    endtask
  endclass

  class apb_uart_uvm_monitor extends uvm_component;
    `uvm_component_utils(apb_uart_uvm_monitor)
    virtual apb_uart_uvm_if vif;
    uvm_analysis_port #(apb_uart_uvm_item) observed;
    function new(string name, uvm_component parent);
      super.new(name, parent); observed = new("observed", this);
    endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual apb_uart_uvm_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "APB interface was not configured")
    endfunction
    task run_phase(uvm_phase phase);
      apb_uart_uvm_item item;
      forever begin
        @(posedge vif.pclk);
        if (vif.psel && vif.penable && vif.pready) begin
          item = apb_uart_uvm_item::type_id::create("observed_item");
          item.write = vif.pwrite; item.addr = vif.paddr; item.data = vif.pwdata;
          item.read_data = vif.prdata; item.slverr = vif.pslverr;
          if ($test$plusargs("UVM_SCOREBOARD_PLANT") && !item.write && item.addr == 12'h004)
            item.read_data[0] = ~item.read_data[0];
          observed.write(item);
        end
      end
    endtask
  endclass

  class apb_uart_uvm_scoreboard extends uvm_component;
    `uvm_component_utils(apb_uart_uvm_scoreboard)
    uvm_analysis_imp #(apb_uart_uvm_item, apb_uart_uvm_scoreboard) input_port;
    bit [7:0] expected_rx[$];
    function new(string name, uvm_component parent);
      super.new(name, parent); input_port = new("input_port", this);
    endfunction
    function void write(apb_uart_uvm_item item);
      bit [7:0] expected_byte;
      if (item.slverr) `uvm_error("APB", $sformatf("PSLVERR at %03h", item.addr))
      if (item.write && item.addr == 12'h000) begin
        expected_rx.push_back(item.data[7:0]);
      end else if (!item.write && item.addr == 12'h004) begin
        if (expected_rx.size() == 0) begin
          `uvm_error("SCOREBOARD", "RXDATA read without a queued TX loopback byte")
        end else begin
          expected_byte = expected_rx.pop_front();
          if (item.read_data[7:0] !== expected_byte || item.read_data[9:8] !== 2'b00)
            `uvm_error("SCOREBOARD", $sformatf("RXDATA expected %02h/00 got %03h", expected_byte, item.read_data[9:0]))
        end
      end
    endfunction
    function void check_phase(uvm_phase phase);
      super.check_phase(phase);
      if (expected_rx.size() != 0)
        `uvm_error("SCOREBOARD", $sformatf("%0d loopback byte(s) were not read", expected_rx.size()))
    endfunction
  endclass

  class apb_uart_uvm_env extends uvm_env;
    `uvm_component_utils(apb_uart_uvm_env)
    uvm_sequencer #(apb_uart_uvm_item) sequencer;
    apb_uart_uvm_driver driver;
    apb_uart_uvm_monitor monitor;
    apb_uart_uvm_scoreboard scoreboard;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      sequencer = uvm_sequencer#(apb_uart_uvm_item)::type_id::create("sequencer", this);
      driver = apb_uart_uvm_driver::type_id::create("driver", this);
      monitor = apb_uart_uvm_monitor::type_id::create("monitor", this);
      scoreboard = apb_uart_uvm_scoreboard::type_id::create("scoreboard", this);
    endfunction
    function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      driver.seq_item_port.connect(sequencer.seq_item_export);
      monitor.observed.connect(scoreboard.input_port);
    endfunction
  endclass

  class apb_uart_uvm_loopback_seq extends uvm_sequence #(apb_uart_uvm_item);
    `uvm_object_utils(apb_uart_uvm_loopback_seq)
    virtual apb_uart_uvm_if vif;
    function new(string name = "apb_uart_uvm_loopback_seq"); super.new(name); endfunction
    task write_reg(bit [11:0] addr, bit [31:0] data);
      apb_uart_uvm_item item = apb_uart_uvm_item::type_id::create("write_item");
      start_item(item); item.write = 1; item.addr = addr; item.data = data; finish_item(item);
      if (item.slverr) `uvm_fatal("APB", $sformatf("write PSLVERR at %03h", addr))
    endtask
    task read_reg(bit [11:0] addr, output bit [31:0] data);
      apb_uart_uvm_item item = apb_uart_uvm_item::type_id::create("read_item");
      start_item(item); item.write = 0; item.addr = addr; item.data = 0; finish_item(item);
      if (item.slverr) `uvm_fatal("APB", $sformatf("read PSLVERR at %03h", addr))
      data = item.read_data;
    endtask
    task body();
      bit [31:0] value;
      bit [7:0] bytes[16] = '{8'hA5,8'h3C,8'hC3,8'h96,8'h5A,8'h69,8'hF0,8'h0F,
                              8'h12,8'h21,8'h34,8'h43,8'h55,8'hAA,8'h87,8'h78};
      wait (vif.presetn === 1'b1);
      repeat (4) @(posedge vif.pclk);
      write_reg(12'h010, 32'd2);
      value = 32'h20;
      for (int i = 0; i < 100 && value[5]; i++) read_reg(12'h008, value);
      if (value[5]) `uvm_fatal("BAUD", "BAUD_PEND did not clear after apply acknowledgement")
      write_reg(12'h00C, 32'h00000123); // TX/RX enable, loopback, RX threshold 1
      write_reg(12'h014, 32'h00000098); // enable TX_DONE, RX_OVR and TX_OVF IRQ sources
      read_reg(12'h01C, value);          // VERSION/configuration visibility
      read_reg(12'h008, value);          // STATUS/IRQ-independent idle observation
      #1000;
      foreach (bytes[i]) begin
        bit found;
        write_reg(12'h000, {24'h0, bytes[i]});
        found = 0;
        for (int n = 0; n < 1000 && !found; n++) begin
          read_reg(12'h008, value);
          found = !value[2];
        end
        if (!found) `uvm_fatal("RX", $sformatf("timeout waiting for loopback byte %02h", bytes[i]))
        read_reg(12'h004, value);
      end
      `uvm_info("UVM_APB", "LOOPBACK_SEQUENCE_COMPLETE", UVM_NONE)
    endtask
  endclass

  class apb_uart_uvm_test extends uvm_test;
    `uvm_component_utils(apb_uart_uvm_test)
    apb_uart_uvm_env env;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = apb_uart_uvm_env::type_id::create("env", this);
    endfunction
    task run_phase(uvm_phase phase);
      apb_uart_uvm_loopback_seq seq;
      phase.raise_objection(this);
      seq = apb_uart_uvm_loopback_seq::type_id::create("loopback_seq");
      if (!uvm_config_db#(virtual apb_uart_uvm_if)::get(this, "", "vif", seq.vif))
        `uvm_fatal("NOVIF", "APB interface was not configured on the sequence")
      seq.start(env.sequencer);
      phase.drop_objection(this);
    endtask
  endclass

  initial begin
    uvm_config_db#(virtual apb_uart_uvm_if)::set(null, "*", "vif", bus);
    run_test("apb_uart_uvm_test");
  end
endmodule

`default_nettype wire
