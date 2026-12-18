# Multi-clock memory formal diagnostic

This folder records an exploratory backend qualification attempt. It is not a
passing verification target and is not included in `make cut`.

## Minimal lowering comparison

Using Yosys 0.72+2 / `read_slang`:

```sh
yosys -p 'read_slang --std 1800-2017 formal/v1_0/diagnostics/async_mem_min.sv; prep -top async_mem_min; clk2fflogic; write_rtlil build/formal/async_mem_min.rtlil'
yosys -p 'read_slang --std 1800-2017 formal/v1_0/diagnostics/async_mem_min.sv; prep -top async_mem_min; memory_map; clk2fflogic; write_rtlil build/formal/async_mem_mapped.rtlil'
yosys -p 'read_slang --std 1800-2017 formal/v1_0/diagnostics/async_mem_min.sv; prep -top async_flops_min; clk2fflogic; write_rtlil build/formal/async_flops_min.rtlil'
```

Without `memory_map`, the dual-clock `$mem_v2` emitted after `clk2fflogic`
has `RD_CLK=1'x`. The simple two-clock flop control retains `wclk` and
`rclk`. Mapping first expands the memory to four write-clock DFFs and a
combinational read mux, removing the unknown memory clock.

## Source-bound order attempt

`../fifo/fifo_order_formal.sv` compares consumed FIFO words against a ghost
queue. The harness uses DEPTH=4, WIDTH=2, a fixed generated clock ratio,
asynchronous reset asserted for 12 global steps, 11 global warmup steps, and
assumptions that requests are blocked by local full/empty. The configuration
tries `memory_map` before `clk2fflogic`.

The proof fails at step 13 with DUT and reference pointer histories diverged.
This counterexample has not been reduced to a sound RTL failure or isolated as
a formal-model artifact. Therefore it is not an ordering proof, and the
`PLANT_ORDER` must-fail task is not qualified. Keep the existing pointer-only
proof and dual-clock directed scoreboard results separate. Do not enable this
exploratory SBY file as a release gate until the counterexample and clock/reset
model are resolved.

### Saved step-13 trace inspection (17 Dec 2026)

The retained trace is `build/formal/fifo_order/prove/engine_0/trace.vcd`;
`logfile_basecase.txt` identifies assertion `fifo_order_formal.sv:92` at step
13. The VCD timescale is 1 ns and formal steps are 10 ns apart. At steps 12
and 13 the reset sequencer reports `wrst_n=rrst_n=1`; `reset_hold` is 4, so
the intended reset pulse never appears in the counterexample. By the first
`traffic_ready` sample at step 12, DUT write/read binary pointers are 001/011
while reference pointers are 101/111. At step 13 they are 010/100 versus
110/000.

At the failing check, `push_act=pop_act=1`, the DUT read index is 0, DUT
`mem_q[0]=2'b10`, and reference `ref_mem[0]=2'b00`; `checked_data=2'b10` and
the assertion fails. The low address bits agree at this point, but the stored
values already diverged. The VCD does not expose `wclk`, `rclk`, `push`,
`pop`, or `wdata`; it exposes only internal accepted-operation signals and
the derived `w_rise`/`r_rise` flags. Both rise flags are 0 at steps 12 and 13,
so the failing read cannot be assigned to a modeled read-clock edge from this
trace. Treat the reported operation flags and apparent memory contents as
debug data only, not a transaction-level RTL counterexample.

This is a harness/backend failure, not a proven RTL ordering bug and not a
qualified backend false positive. The saved preparation log
`build/formal/fifo_order/prove/model/design_prep.log` is decisive: after
`memory_map; clk2fflogic`, Yosys replaces the DUT pointer and synchronizer
flops, both reference pointers, reset sequencer, and both DUT/reference
memories with `$ff` cells whose clock is `1'x`. The minimal diagnostic also
shows the dual-clock `$mem_v2` read clock as `1'x` unless mapped first.
Mapping removes the memory cell but does not recover either clock domain and
does not produce a sound dual-clock RAM model. Do not retry the clean order
proof or `PLANT_ORDER` against this lowering.

For FIFO data ordering, retain only the source-matched directed dual-clock
scoreboard evidence and primitive scope already recorded in the verification
reports. Pointer-only formal proof remains separate and receives no data-order
credit. A backend that preserves the two clock domains and RAM write/read
semantics, or an independently justified formal abstraction, is required
before a one-transaction proof and its clean/plant pair can be run.
