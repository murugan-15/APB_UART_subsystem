#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# inputs_hash.sh <test> <simulator> [extra file...]: the SHA-256 of everything a test's result depends on: every file
# it compiles (rtl/, rdl/gen/, the test and the files it includes, followed through tb/common/, assertions/ and
# rdl/gen/; tb/common/tb.vlt), the Makefile, for apb_uart the vector model and the TX decoder, the versions of the
# simulator and sigrok-cli, and any extra file named (a mutant's patch and its row, the shard merge). make sim-sweep and
# make mutants (REUSE=1) reuse a passing result only when this hash is unchanged (owner, 2026-12-07); only the files a
# test includes count, so an edit to the bench does not rerun the block tests (cut 1 of 2026-12-08).
t=$1 s=$2
shift 2
incs() {   # the test and every file it includes, recursively, each once
  local todo=("tb/tests/tb_$t.sv") seen=" " f i d
  while [ ${#todo[@]} -gt 0 ]; do
    f=${todo[0]}; todo=("${todo[@]:1}")
    case "$seen" in *" $f "*) continue;; esac
    seen="$seen$f "; echo "$f"
    while read -r i; do
      for d in tb/common assertions rdl/gen; do [ -f "$d/$i" ] && { todo+=("$d/$i"); break; }; done
    done < <(sed -n 's/^[[:space:]]*`include "\([^"]*\)".*/\1/p' "$f")
  done
}
extra=()
[ "$t" = apb_uart ] && extra=(scripts/apb_slave_model.py scripts/tx_decode.py)
{ for f in rtl/*.sv rdl/gen/* tb/common/tb.vlt $(incs) Makefile "${extra[@]}" "$@"; do
    echo "== $f"; cat "$f"
  done
  if [ "$s" = icarus ]; then iverilog -V 2>&1 | head -1; else verilator --version; fi
  sigrok-cli --version | head -1
} | sha256sum | cut -c1-64
