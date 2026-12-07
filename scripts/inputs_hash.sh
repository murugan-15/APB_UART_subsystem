#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# inputs_hash.sh <test> <simulator> [extra file...]: the SHA-256 of everything a test's result depends on: every file
# it compiles (rtl/, rdl/gen/, tb/common/, assertions/, the test), the Makefile, the vector model, the TX decoder, the
# versions of the simulator and sigrok-cli, and any extra file named (a mutant's patch and its row). make sim-sweep
# and make mutants (REUSE=1) reuse a passing result only when this hash is unchanged (owner, 2026-12-07).
t=$1 s=$2
shift 2
{ for f in rtl/*.sv rdl/gen/* tb/common/* assertions/* "tb/tests/tb_$t.sv" Makefile scripts/apb_slave_model.py \
           scripts/tx_decode.py "$@"; do
    echo "== $f"; cat "$f"
  done
  if [ "$s" = icarus ]; then iverilog -V 2>&1 | head -1; else verilator --version; fi
  sigrok-cli --version | head -1
} | sha256sum | cut -c1-64
