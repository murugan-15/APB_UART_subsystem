# Basys 3 capture procedure — artifact approval required

This is a source-bound procedure, not authorization to program hardware. If Gate 10 timing remains unqualified, the result must be labeled **experimental functional demonstration**, not timing closure.

## Source-bound build and rate selection

Build `scripts/openxc7/run_v1_0.sh` from the exact source worktree. Record the source SHA,
tool versions, exact part, XDC digest, bitstream digest, and load result in the generated
`build/openxc7_gate10/identity.txt` and `SHA256SUMS`; do not copy an older identity into
this source document. The exact target is `xc7a35tcpg236-1`. The open-flow timing result
is indicative only and is not target-valid Vivado timing closure.

Set SW[2:0] before pressing and releasing the center button. The sequencer synchronizes
the switches and applies the selected BAUDDIV during startup; changing rate requires
another center-button reset.

| SW[2:0] | Rate | BAUDDIV |
|---|---:|---:|
| 000 | 9600 | 651 |
| 001 | 19200 | 326 |
| 010 | 38400 | 163 |
| 011 | 57600 | 109 |
| 100 | 115200 | 54 |
| 101 | 230400 | 27 |

The XDC maps `CLK100MHZ=W5`, `btnC=U18`, `RsRx=B18`, `RsTx=A18`, SW[0]=V17,
SW[1]=V16, SW[2]=W16, `led[0]=U16`, and `led[1]=E19`.

## Owner-approved Mac Terminal procedure

1. Owner explicitly approves this experimental scope and volatile SRAM programming. Never use an openFPGALoader flash option (`-f` or equivalent).
2. In the owner’s ordinary Mac Terminal, record tool version and detect the board:

   `openFPGALoader --version`

   `openFPGALoader -b basys3 --detect`

   Record the JTAG IDCODE (expected previously: `0x362d093`, Xilinx Artix A7 35T) and timestamp.
3. Verify the final bitstream SHA256, source SHA, exact part, XDC, script, and manifest immediately before programming. Use the volatile SRAM load command only:

   `openFPGALoader -b basys3 /absolute/path/to/reviewed.bit`

4. At each switch code, run `python3 scripts/basys3_capture.py /dev/cu.usbserial-PORT RATE build/reports/bringup/RATE.bin`. Record the raw bytes, baud, timestamp, board IDCODE, command transcript, source SHA, bitstream SHA, and capture digest. Each run must observe startup `55` followed by the ordered `a6 3c 5a` echo burst.
5. Preserve the raw capture, decoded output, tool versions, commands, and a SHA256 manifest. Report this as physical functional evidence separate from setup/hold, unconstrained-path, DRC, CDC, reset, and bundled-data closure.

Each of the six rates is a separate physical functional capture. Keep this evidence separate from setup/hold, unconstrained-path, DRC, CDC, reset, and bundled-data closure.
