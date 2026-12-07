#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# make sim-sweep: the commit sweep's simulations, every test of tb/tests/ on Verilator and Icarus (owner, 2026-12-07,
# "I accept both" and "I accept the recommendation"). A passing report is reused, not rerun, when the inputs it was
# built from are byte-identical now: after each pass the hash of scripts/inputs_hash.sh (every file the test compiles,
# the Makefile, the vector model, the TX decoder, the simulator's and sigrok-cli's versions) is kept beside the report
# (build/reports/sim_<tag>.txt.inputs); any change to one of them reruns it. apb_uart and apb_uart_rx always run on
# Verilator. No waveform (WAVE=0, owner 2026-12-07): a failing test is rerun by hand with WAVE=1. make cut
# never reuses: it reruns every check (D-101).
# Exit 0 when every test passed or was reused; 1 at the first failure (its log: build/sim_sweep_<tag>.log).

sweep() {
  local f t s tag rpt h
  for f in tb/tests/tb_*.sv; do
    t=${f#tb/tests/tb_}; t=${t%.sv}
    for s in verilator icarus; do
      tag=$t; [ "$s" = icarus ] && tag=${t}_icarus
      rpt=build/reports/sim_$tag.txt
      h=$(scripts/inputs_hash.sh "$t" "$s")
      if ! { [ "$s" = verilator ] && { [ "$t" = apb_uart ] || [ "$t" = apb_uart_rx ]; }; } \
         && [ -f "$rpt.inputs" ] && [ "$(cat "$rpt.inputs")" = "$h" ] && grep -q 'verdict PASS' "$rpt"; then
        echo "sim $tag: REUSED (passed, inputs unchanged)"; continue
      fi
      rm -f "$rpt.inputs"
      if make --no-print-directory sim TEST="$t" SIM="$s" WAVE=0 > "build/sim_sweep_$tag.log" 2>&1; then
        echo "$h" > "$rpt.inputs"; echo "sim $tag: PASS"
      else
        echo "sim $tag: FAIL (build/sim_sweep_$tag.log)"; return 1
      fi
    done
  done
}

mkdir -p build/reports
sweep
