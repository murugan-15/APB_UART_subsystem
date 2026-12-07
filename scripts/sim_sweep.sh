#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# make sim-sweep: the commit sweep's simulations, every test of tb/tests/ on Verilator and Icarus (owner, 2026-12-07,
# "I accept both" and "I accept the recommendation"). A passing report is reused, not rerun, when the inputs it was
# built from are byte-identical now: after each pass its SHA-256 over every file the test compiles (rtl/, rdl/gen/,
# tb/common/, assertions/, the test), the Makefile, the vector model, the TX decoder and the versions of the simulator
# and sigrok-cli is kept beside the report (build/reports/sim_<tag>.txt.inputs); any change to one of them reruns it. apb_uart and apb_uart_rx always
# run on Verilator. make cut never reuses: it reruns every check (D-101).
# Exit 0 when every test passed or was reused; 1 at the first failure (its log: build/sim_sweep_<tag>.log).

inputs() {   # test, simulator -> the SHA-256 of its inputs
  { for f in rtl/*.sv rdl/gen/* tb/common/* assertions/* "tb/tests/tb_$1.sv" Makefile scripts/apb_slave_model.py scripts/tx_decode.py; do
      echo "== $f"; cat "$f"
    done
    if [ "$2" = icarus ]; then iverilog -V 2>&1 | head -1; else verilator --version; fi
    sigrok-cli --version | head -1
  } | sha256sum | cut -c1-64
}

sweep() {
  local f t s tag rpt h
  for f in tb/tests/tb_*.sv; do
    t=${f#tb/tests/tb_}; t=${t%.sv}
    for s in verilator icarus; do
      tag=$t; [ "$s" = icarus ] && tag=${t}_icarus
      rpt=build/reports/sim_$tag.txt
      h=$(inputs "$t" "$s")
      if ! { [ "$s" = verilator ] && { [ "$t" = apb_uart ] || [ "$t" = apb_uart_rx ]; }; } \
         && [ -f "$rpt.inputs" ] && [ "$(cat "$rpt.inputs")" = "$h" ] && grep -q 'verdict PASS' "$rpt"; then
        echo "sim $tag: REUSED (passed, inputs unchanged)"; continue
      fi
      rm -f "$rpt.inputs"
      if make --no-print-directory sim TEST="$t" SIM="$s" > "build/sim_sweep_$tag.log" 2>&1; then
        echo "$h" > "$rpt.inputs"; echo "sim $tag: PASS"
      else
        echo "sim $tag: FAIL (build/sim_sweep_$tag.log)"; return 1
      fi
    done
  done
}

mkdir -p build/reports
sweep
