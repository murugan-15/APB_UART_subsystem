#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# make sim-sweep: the commit sweep's simulations, every test of tb/tests/ on Verilator and Icarus (owner, 2026-12-07,
# "I accept both" and "I accept the recommendation"). A passing report is reused, not rerun, when the inputs it was
# built from are byte-identical now: after each pass the hash of scripts/inputs_hash.sh (every file the test compiles,
# the Makefile, the vector model, the TX decoder, the simulator's and sigrok-cli's versions, the shard merge, as each
# test uses them) is kept beside the report (build/reports/sim_<tag>.txt.inputs); any change to one of them reruns it.
# Every test is reused alike (cut 4 of 2026-12-08: apb_uart and apb_uart_rx no longer rerun unchanged). No waveform
# (WAVE=0, owner 2026-12-07): a failing test is rerun by hand with WAVE=1. make cut never reuses: it reruns every check (D-101).
# Parallel (owner, 2026-12-08, "I accept both A and B"): the runs go to a pool of JOBS (default 4) processes, the
# longest first; apb_uart_rx runs as 4 shards of run E per simulator (SHARD=k/4), which scripts/shard_merge.py merges
# into sim_apb_uart_rx[_icarus].txt, judging every cover bin on the union of the shards.
# Exit 0 when every test passed or was reused; 1 when any failed (its log: build/sim_sweep_<tag>.log).
export NSH=4

run() {   # one run: test simulator [shard]; a report left from an earlier run is removed first
  local t=$1 s=$2 k=${3:-} tag sfx=
  [ "$s" = icarus ] && sfx=_icarus
  tag=$t${k:+_s$k}$sfx
  rm -f "build/reports/sim_$tag.txt"
  if make --no-print-directory sim TEST="$t" SIM="$s" WAVE=0 ${k:+SHARD=$k/$NSH} > "build/sim_sweep_$tag.log" 2>&1; then
    if [ -n "$k" ]; then echo "sim $tag: PASS"
    elif [ "$(scripts/inputs_hash.sh "$t" "$s")" = "$(cat "build/sim_sweep_$tag.hash")" ]; then   # unchanged since queued
      mv "build/sim_sweep_$tag.hash" "build/reports/sim_$tag.txt.inputs"; echo "sim $tag: PASS"
    else
      rm -f "build/sim_sweep_$tag.hash"; echo "sim $tag: PASS (inputs changed during the run: not kept for reuse)"
    fi
  else
    echo "sim $tag: FAIL (build/sim_sweep_$tag.log)"; return 1
  fi
}
export -f run

sweep() {
  local f t s k sfx tag rpt h rc=0 jobs=() rx=() sh=()
  for f in tb/tests/tb_*.sv; do
    t=${f#tb/tests/tb_}; t=${t%.sv}
    for s in verilator icarus; do
      sfx=; [ "$s" = icarus ] && sfx=_icarus
      tag=$t$sfx
      rpt=build/reports/sim_$tag.txt
      if [ "$t" = apb_uart_rx ]; then h=$(scripts/inputs_hash.sh "$t" "$s" scripts/shard_merge.py)
      else h=$(scripts/inputs_hash.sh "$t" "$s"); fi
      if [ -f "$rpt.inputs" ] && [ "$(cat "$rpt.inputs")" = "$h" ] && grep -q 'verdict PASS' "$rpt"; then
        echo "sim $tag: REUSED (passed, inputs unchanged)"; continue
      fi
      rm -f "$rpt.inputs" "$rpt"
      echo "$h" > "build/sim_sweep_$tag.hash"
      if [ "$t" = apb_uart_rx ]; then
        rx+=("$s")
        for k in $(seq 1 $NSH); do jobs+=("$t $s $k"); done
      else
        jobs+=("$t $s")
      fi
    done
  done
  # the longest first: apb_uart_rx's shards on Icarus, then on Verilator, then apb_uart, then the rest
  printf '%s\n' "${jobs[@]}" | awk 'NF { p = ($1 == "apb_uart_rx") ? ($2 == "icarus" ? 0 : 1) : ($1 == "apb_uart" ? 2 : 3);
                                         print p "\t" $0 }' | sort -s -n -k1,1 | cut -f2 | \
    xargs -r -P "${JOBS:-4}" -L 1 bash -c 'run "$@"' _ || rc=1
  for s in "${rx[@]}"; do
    sfx=; [ "$s" = icarus ] && sfx=_icarus
    tag=apb_uart_rx$sfx
    sh=(); for k in $(seq 1 $NSH); do sh+=("build/reports/sim_apb_uart_rx_s$k$sfx.txt"); done
    if python3 scripts/shard_merge.py --out "build/reports/sim_$tag.txt" "${sh[@]}" > "build/sim_sweep_$tag.log" 2>&1; then
      if [ "$(scripts/inputs_hash.sh apb_uart_rx "$s" scripts/shard_merge.py)" = "$(cat "build/sim_sweep_$tag.hash")" ]; then
        mv "build/sim_sweep_$tag.hash" "build/reports/sim_$tag.txt.inputs"; echo "sim $tag: PASS (shards merged)"
      else
        rm -f "build/sim_sweep_$tag.hash"; echo "sim $tag: PASS (shards merged; inputs changed during the run: not kept for reuse)"
      fi
    else
      echo "sim $tag: FAIL (build/sim_sweep_$tag.log)"; rc=1
    fi
  done
  return $rc
}

mkdir -p build/reports
bash scripts/inputs_hash_selftest.sh || exit 1   # the reuse decision is trusted only while it refuses planted changes
sweep
