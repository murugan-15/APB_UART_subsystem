# Owner Terminal batch — exact actions pending execution

The following are two independent actions in one ordinary Mac Terminal session. The UVM command must be run first and must use the explicit current candidate export; the hardware action requires separate approval for this exact bitstream and volatile SRAM only.

## UVM

```sh
APB_V10_SOURCE=/Users/ramasubbubalamurugan/APB_UART/apb_uart_notes/v10_candidate_b03109f_work \
/Users/ramasubbubalamurugan/Documents/Codex/2026-12-16/apb-uart-v0-5-cloud-to/outputs/run_v10_guest_from_terminal.sh uvm-apb
```

Before running, the wrapper checks OrbStack, Verilator 5.050, and `/opt/eda/share/uvm-verilator/src/uvm_pkg.sv`; `run_guest_checks.py` archives the exact exported source SHA, guest logs, reports, `run.json`, and `SHA256SUMS` under `outputs/v10_guest_evidence/<SHA>/<run-id>/`. The guest command sets `UVM_HOME=/opt/eda/share/uvm-verilator`, uses the Makefile's `-DUVM_NO_MALLOC`, and executes clean loopback, scoreboard plant, error, error-response plant, reset, and reset-read plant checks in order. A transport or missing-kit stop before compilation is infrastructure evidence, not a DUT failure.

## Hardware approval and capture

Owner approval requested for this exact artifact: `build/openxc7_gate10/basys3_uart.bit`, SHA256 `ecb4b7d100b101f6e9d592a4e35c93b8a16c1d8e788487f018c3a0284b84a292`, source `8e32e4b4a04dbbc58056550b5faf141933dbe348`, part `xc7a35tcpg236-1`. If approved, use only volatile SRAM:

```sh
openFPGALoader --version
openFPGALoader -b basys3 --detect
openFPGALoader -b basys3 /absolute/path/to/basys3_uart.bit
```

Never use `-f` or any flash-writing option. Record IDCODE (expected `0x362d093`), timestamp, commands, tool versions, raw TX/RX capture, decoder settings, baud/framing, and decoded startup `0x55` and external echo `0xA6`. This is experimental functional evidence and does not close timing, unconstrained paths, DRC, or physical CDC/reset/bundled-data obligations.
