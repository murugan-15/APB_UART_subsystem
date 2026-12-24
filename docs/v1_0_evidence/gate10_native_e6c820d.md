# Gate 10 native openXC7 attempt

Captured 2026-12-24 18:10 IST from source `e6c820da5c75033ebe5c8ef7f8c01e65e038727d` in this worktree. The fixed deadline is 2026-12-26 18:11:32 IST; the live margin at the initial checkpoint was 173160.989 seconds (2 days, 0:06:00.989), not a restarted window.

## Binding

- Target: `xc7a35tcpg236-1`, Basys 3 XDC `rtl/board/basys3_uart.xdc`, SHA256 `2b49cc60296ff5267c1bfa21a0b20851dc01861868ddc43a005475b4f4de4c89`.
- RTL top: `basys3_uart`; both `pclk` and `clk_uart` are tied to `CLK100MHZ` in `rtl/board/basys3_uart.sv`.
- Tools: Yosys 0.69+post (`143eb14f...`), nextpnr-xilinx 8f0c4902, native `darwin-arm64` package `openxc7_20261221` (`BUILD-INFO.json`).
- Command: `scripts/openxc7/run_v1_0.sh`; one placement/route attempt, two threads, 100 MHz, reviewed XDC, delay matrix on, hold-fix 8. No seed sweep.

## Result

Synthesis, placement, routing, FASM, frame conversion, and bitstream conversion completed after one path-only correction to the FASM database root (`.../prjxray-db/artix7`). The bitstream is `build/openxc7_gate10/basys3_uart.bit`; its SHA256 is recorded in `build/openxc7_gate10/SHA256SUMS`.

The route log reports:

- setup: maximum frequency `112.25 MHz`, PASS at `100.00 MHz`;
- hold: `Hold-fix: no hold violations to fix`;
- clock application: derived `100.0 MHz` constraints for the input clock and `u_uart.clk_uart`;
- route/DRC: nextpnr finished with `3 warnings, 0 errors`; openXC7 does not provide a Vivado-equivalent DRC report in this harness;
- unconstrained paths: no independent openXC7 count/report was emitted by this tool invocation.

## Limitation and verdict

This is not a target-valid timing-closure result. The same route log explicitly says `clock-tree: no clock delays measured for xc7a50t` and `bram-place: no clock delays measured for xc7a50t`; the package’s selected delay model is therefore the known-invalid `xc7a50t` model even though the device argument and part database are `xc7a35tcpg236-1`. The exact target database is present and passes the architecture integrity test, but the installed package does not establish target-valid measured delay data, physical hold coverage, a complete unconstrained-path report, or Vivado-equivalent DRC.

Gate 10 timing closure remains OPEN against REQ-NF-003 and D-003/D-035 Tier 1/2 acceptance. The 112.25 MHz number is retained as diagnostic open-flow evidence only; it must not be presented as Basys 3 XC7A35T target closure. No exception was added.

The committed Vivado Tcl deliverable was repaired minimally: the unsupported `get_timing_paths -quiet -unconstrained` query now uses Vivado’s `report_timing -report_unconstrained -return_string` form and fails if a report is returned instead of `No paths found`. This was a script-only correction; no Vivado run was attempted.

Physical programming was not performed. Any use of the generated bitstream requires owner approval, volatile SRAM only, and a separate hardware result with JTAG IDCODE and actual UART capture; it cannot close timing.
