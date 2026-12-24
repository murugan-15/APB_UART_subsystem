# Gate 10 Vivado runbook

The batch is tied to the clean source SHA printed by `git rev-parse HEAD`. It targets the exact Basys 3 part `xc7a35tcpg236-1`, reads `rtl/board/basys3_uart.xdc`, and uses both `pclk` and `clk_uart` tied to the board's 100 MHz oscillator as required by D-075. No false paths or CDC exceptions are introduced by the batch.

On a supported x86-64 Ubuntu host with Vivado ML Standard 2025.2 and Artix-7 support installed:

```sh
uname -m
vivado -version
git status --short
vivado -mode batch -source scripts/vivado/run_v1_0.tcl
```

The script refuses a missing reviewed XDC, a clock count other than one, or any unconstrained timing path. It writes utilization, clock interaction, exceptions, setup, hold, DRC, route-status and bitstream reports under `build/vivado_gate10/`. Archive the reports with the source SHA, XDC hash, Tcl hash, Vivado version, command line and bitstream SHA256. The existing openXC7 result is diagnostic and cannot substitute for this target-valid run.
