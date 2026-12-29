#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# inputs_hash.sh <test> <simulator> [extra file...]: the SHA-256 of everything a test's result depends on: every file
# it compiles (rtl/, rdl/gen/, the test and the files it includes, followed through tb/common/, assertions/ and
# rdl/gen/; tb/common/tb.vlt), the Makefile, for apb_uart the vector model (with its import baud_tolerance.py) and the TX decoder, the versions of the
# simulator and sigrok-cli (for apb_uart also its libsigrokdecode line), and any extra file named (a mutant's patch and its row, the shard merge). make sim-sweep and
# make mutants (REUSE=1) reuse a passing result only when this hash is unchanged (owner, 2026-12-07); only the files a
# test includes count, so an edit to the bench does not rerun the block tests (cut 1 of 2026-12-08).
t=$1 s=$2
shift 2
incs() {   # the test and every file it includes, recursively, each once; fails loudly on an include it cannot follow
  local todo=("tb/tests/tb_$t.sv") seen=" " f i d n m found
  while [ ${#todo[@]} -gt 0 ]; do
    f=${todo[0]}; todo=("${todo[@]:1}")
    case "$seen" in *" $f "*) continue;; esac
    seen="$seen$f "; echo "$f"
    n=$(grep -c '`include' "$f"); m=$(sed -n 's/^[[:space:]]*`include "\([^"]*\)".*/\1/p' "$f" | wc -l)
    [ "$n" -eq "$m" ] || { echo "inputs_hash: $f has an \`include its pattern does not match (the line must start with it and name a quoted file)" >&2; return 1; }
    while read -r i; do
      found=
      for d in tb/common assertions rdl/gen; do [ -f "$d/$i" ] && { todo+=("$d/$i"); found=1; break; }; done
      [ -n "$found" ] || { echo "inputs_hash: $f includes \"$i\", found in none of tb/common, assertions, rdl/gen" >&2; return 1; }
    done < <(sed -n 's/^[[:space:]]*`include "\([^"]*\)".*/\1/p' "$f")
  done
}
inc_list=$(incs) || exit 1
begin_count=$(grep -c '^# BEGIN REGRESSION ORCHESTRATION$' Makefile || true)
end_count=$(grep -c '^# END REGRESSION ORCHESTRATION$' Makefile || true)
[ "$begin_count" -eq 1 ] && [ "$end_count" -eq 1 ] || {
  echo "inputs_hash: Makefile regression-orchestration markers are missing or duplicated" >&2
  exit 1
}
begin_line=$(grep -n '^# BEGIN REGRESSION ORCHESTRATION$' Makefile | cut -d: -f1)
end_line=$(grep -n '^# END REGRESSION ORCHESTRATION$' Makefile | cut -d: -f1)
[ "$begin_line" -lt "$end_line" ] || {
  echo "inputs_hash: Makefile regression-orchestration markers are reversed" >&2
  exit 1
}
cache_begin_count=$(grep -c '^# BEGIN VERILATOR CACHE IDENTITY$' Makefile || true)
cache_end_count=$(grep -c '^# END VERILATOR CACHE IDENTITY$' Makefile || true)
[ "$cache_begin_count" -eq "$cache_end_count" ] && [ "$cache_begin_count" -le 1 ] || {
  echo "inputs_hash: Verilator cache-identity markers are malformed or duplicated" >&2
  exit 1
}
if [ "$cache_begin_count" -eq 1 ]; then
  cache_begin_line=$(grep -n '^# BEGIN VERILATOR CACHE IDENTITY$' Makefile | cut -d: -f1)
  cache_end_line=$(grep -n '^# END VERILATOR CACHE IDENTITY$' Makefile | cut -d: -f1)
  [ "$cache_begin_line" -lt "$cache_end_line" ] || {
    echo "inputs_hash: Verilator cache-identity markers are reversed" >&2
    exit 1
  }
fi
extra=()
[ "$t" = apb_uart ] && extra=(scripts/apb_slave_model.py scripts/baud_tolerance.py scripts/tx_decode.py)
{ for f in rtl/*.sv rdl/gen/* tb/common/tb.vlt $inc_list Makefile "${extra[@]}" "$@"; do
    echo "== $f"
    if [ "$f" = Makefile ]; then
      # The regression orchestration target does not change any simulation
      # recipe. Exclude only its marked block so adding the umbrella does not
      # invalidate otherwise byte-identical per-test evidence.
      sed \
        -e '/^# BEGIN REGRESSION ORCHESTRATION$/,/^# END REGRESSION ORCHESTRATION$/d' \
        -e '/^# BEGIN VERILATOR CACHE IDENTITY$/,/^# END VERILATOR CACHE IDENTITY$/d' \
        -e 's/-Mdir $(VLT_MDIR)/-Mdir $(SIM_DIR)/g' \
        -e 's|$(VLT_MDIR)/Vtb_$(TEST)|$(SIM_DIR)/Vtb_$(TEST)|g' \
        -e 's|/verilator-$(VLT_TOOL_ID)||g' "$f"
    else
      cat "$f"
    fi
  done
  echo "== run: seed ${SEED:-1}; plusargs ${PLUSARGS:-}"   # a report of another seed or plusargs is not a reusable one
  if [ "$s" = icarus ]; then iverilog -V 2>&1 | head -1; else verilator --version; fi
  sigrok-cli --version | head -1
  if [ "$t" = apb_uart ]; then sigrok-cli --version | grep -m1 libsigrokdecode; fi   # the decoder library that does the work (I1-1006)
} | sha256sum | cut -c1-64
