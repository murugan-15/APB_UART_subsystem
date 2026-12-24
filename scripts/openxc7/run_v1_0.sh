#!/usr/bin/env bash
set -euo pipefail

# Gate 10 native openXC7 implementation. This is a Tier 2 open-flow result,
# not Vivado timing evidence. The device and XDC are deliberately explicit.
root=$(cd "$(dirname "$0")/../.." && pwd)
toolroot=${OPENXC7_ROOT:-"$root/../v10_gate10_tools/openxc7_20261221"}
part=xc7a35tcpg236-1
top=basys3_uart
out=${OPENXC7_OUT:-"$root/build/openxc7_gate10"}
mkdir -p "$out"

test -x "$toolroot/bin/nextpnr-xilinx"
test -x "$toolroot/bin/fasm2frames"
test -x "$toolroot/bin/xc7frames2bit"
test -f "$root/rtl/board/basys3_uart.xdc"

sha=$(git -C "$root" rev-parse HEAD)
{
  echo "source_sha=$sha"
  echo "part=$part"
  echo "top=$top"
  echo "xdc_sha=$(shasum -a 256 "$root/rtl/board/basys3_uart.xdc" | awk '{print $1}')"
  echo "script_sha=$(shasum -a 256 "$0" | awk '{print $1}')"
  echo "yosys=$(yosys -V)"
  echo "nextpnr=$("$toolroot/bin/nextpnr-xilinx" --version 2>&1 | head -1)"
  echo "command=$0"
} > "$out/identity.txt"

yosys -p "read_verilog -sv $root/rdl/gen/uart_regs_pkg.sv $root/rtl/*.sv $root/rtl/board/basys3_uart.sv; synth_xilinx -family xc7 -top $top -flatten -json $out/$top.json" \
  2>&1 | tee "$out/yosys.log"

"$toolroot/bin/nextpnr-xilinx" \
  --device "$part" --json "$out/$top.json" --freq 100 --threads 2 \
  --log "$out/pnr.log" --report "$out/timing.json" --detailed-timing-report \
  --vopt "xdc=$root/rtl/board/basys3_uart.xdc" \
  --vopt "fasm=$out/$top.fasm" \
  --vopt "delay-matrix=on" --vopt "hold-fix=8" \
  2>&1 | tee "$out/nextpnr.stdout.log"

"$toolroot/bin/fasm2frames" \
  --db-root "$toolroot/share/nextpnr/external/prjxray-db/artix7" \
  --part "$part" "$out/$top.fasm" "$out/$top.frm"

"$toolroot/bin/xc7frames2bit" \
  --part_name="$part" \
  --part_file="$toolroot/share/nextpnr/external/prjxray-db/artix7/$part/part.yaml" \
  --frm_file="$out/$top.frm" \
  --output_file="$out/$top.bit"

shasum -a 256 "$out"/* > "$out/SHA256SUMS"
echo "OPENXC7_GATE10_PASS source=$sha part=$part"
