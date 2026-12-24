# Basys 3 capture procedure — artifact approval required

This is a source-bound procedure, not authorization to program hardware. If Gate 10 timing remains unqualified, the result must be labeled **experimental functional demonstration**, not timing closure.

## Current bitstream identity

The rebuilt bitstream in `build/openxc7_gate10/basys3_uart.bit` has SHA256 `ecb4b7d100b101f6e9d592a4e35c93b8a16c1d8e788487f018c3a0284b84a292`. Its `identity.txt` binds it to current source `8e32e4b4a04dbbc58056550b5faf141933dbe348`, exact part `xc7a35tcpg236-1`, top `basys3_uart`, XDC SHA256 `2b49cc60296ff5267c1bfa21a0b20851dc01861868ddc43a005475b4f4de4c89`, script SHA256 `75b944b6ce5275c3878fc13beabffbd8ae8ffee54508ed9a4d99dc94d19b8a6a`, Yosys 0.69, nextpnr revision `8f0c4902`, and command `scripts/openxc7/run_v1_0.sh`. RTL, generated package, board top, and XDC were unchanged from the prior `e6c820da` implementation; the script provenance discrepancy was resolved by this source-bound rebuild. The result remains indicative open-flow evidence only.

The reviewed XDC maps `CLK100MHZ=W5`, `btnC=U18`, `RsRx=B18`, `RsTx=A18`, `led[0]=U16`, and `led[1]=E19`; both core clocks use the board 100 MHz oscillator. The open-flow timing result is indicative only.

## Owner-approved Mac Terminal procedure

1. Owner explicitly approves this experimental scope and volatile SRAM programming. Never use an openFPGALoader flash option (`-f` or equivalent).
2. In the owner’s ordinary Mac Terminal, record tool version and detect the board:

   `openFPGALoader --version`

   `openFPGALoader -b basys3 --detect`

   Record the JTAG IDCODE (expected previously: `0x362d093`, Xilinx Artix A7 35T) and timestamp.
3. Verify the final bitstream SHA256, source SHA, exact part, XDC, script, and manifest immediately before programming. Use the volatile SRAM load command only:

   `openFPGALoader -b basys3 /absolute/path/to/reviewed.bit`

4. Capture UART TX/RX using the owner’s approved USB-UART/scope setup. Record raw bytes, decoder settings, baud rate, timestamp, board IDCODE, command transcript, and bitstream SHA. Expected functional observations are startup byte `55` and external-RX echo `a6`.
5. Preserve the raw capture, decoded output, tool versions, commands, and a SHA256 manifest. Report this as physical functional evidence separate from setup/hold, unconstrained-path, DRC, CDC, reset, and bundled-data closure.

No programming or capture was performed by this checkpoint.
