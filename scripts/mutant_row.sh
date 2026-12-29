#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# One row of tb/mutants/mutants.txt (make mutants runs the rows in parallel through this script; D-099, rule 21).
# Args: name plant (patch, sva or a define) test row expect [via]; SEED from the environment. via: the other rows (comma-separated) whose
# checks the row's verify cell names for this twin (e.g. REQ-IF-012's). Prints the row's report line; exits 0 when the outcome is the expected one.
# Outcomes: caught (built, ran, a behaviour FAIL line; for a row that names a spec row, REQ-*, a FAIL line must name
# that row or a via row: a twin counts only on its own row's check), caught-other (a REQ row's twin caught only under
# other rows),
# cover-only, MISSED, not-run (the build failed), not-run-other (a rule-3 row whose build log lacks the USERERROR).
set -u
name=$1 def=$2 test=$3 row=$4 expect=$5 via=${6:-} seed=${SEED:-}
make_cmd=${MAKE:-make}
# plant "sva": the patch with SVA_ONLY defined (the procedural checks silenced); only a FAIL line marked [sva] counts.
# plant "sigrok": the patch with SIGROK_ONLY defined (the procedural checks and the SVA silenced); only a FAIL line
# marked [sigrok] counts (REQ-FUNC-015's decoder, scripts/tx_decode.py).
b=""
case "$def" in
  patch)  set -- "MUT=$name"; tag=$name;;
  sva)    set -- "MUT=$name" DEFS=SVA_ONLY; tag=${name}_SVA_ONLY; b='\[sva\]';;
  sigrok) set -- "MUT=$name" DEFS=SIGROK_ONLY; tag=${name}_SIGROK_ONLY; b='\[sigrok\]';;
  *)     set -- "DEFS=$def"; tag=$def;;
esac
rpt=build/reports/sim_${test}_$tag.txt
# REUSE=1 (the commit chain, owner 2026-12-07): a row whose last outcome was the expected one is not rerun when the
# hash of its inputs (scripts/inputs_hash.sh, the row's patch, this script, the row itself) is unchanged; the line
# then ends in "reused". make cut runs with REUSE=0 and cut_check refuses a report with a reused row (D-101).
patch=tb/mutants/$name.patch; [ -f "$patch" ] || patch=
h=$(scripts/inputs_hash.sh "$test" verilator $patch scripts/mutant_row.sh \
    <(echo "row: $name $def $test $row $expect $via; seed: $seed"))
hf=build/reports/mutrow_${test}_$tag.inputs
runlog=build/reports/mutrow_${test}_$tag.command.log
if [ "${REUSE:-0}" = 1 ] && [ -f "$hf" ] && [ "$(cat "$hf")" = "$h" ]; then
  printf '%-19s %-14s %-14s %-12s %-12s %s reused\n' "$name" "$def" "$test" "$row" "$expect" "$expect"
  exit 0
fi
rm -f "$hf" "$rpt" "$runlog" "build/sim/${test}_$tag/build.log"
fails() { grep '^FAIL' "$rpt" | grep -v -E 'scenario not reached|checks failed' | grep -E "$b"; }
# no waveform (WAVE=0, owner 2026-12-07): a row that needs one is rerun by hand with WAVE=1. A row that names a spec row
# (and is not seen by the decoder, which runs after the simulation) stops at the first failure of that row or a via row
# (+stop_row, cut 2 of 2026-12-08); any other row at its first counted failure of any check (+stop_row=any: TB_CHECK,
# tb_row_chk, the bench's replay compare; a cover never stops; cut b of 2026-12-08). The outcome is the one the whole
# run gives: a run with no such failure runs whole.
case "$row:$def" in
  *:sigrok) ;;
  REQ-*) set -- "$@" "PLUSARGS=+stop_row=$row${via:+,$via}";;
  *)     set -- "$@" "PLUSARGS=+stop_row=any";;
esac
if "$make_cmd" --no-print-directory sim TEST="$test" SEED="$seed" WAVE=0 "$@" > "$runlog" 2>&1; then r=MISSED
elif grep -q 'verdict FAIL' "$rpt" 2>/dev/null && [ "$(fails | grep -c .)" -gt 0 ]; then
  r=caught
  case "$row" in
    REQ-*) pat=" ($row${via:+|${via//,/|}}): "
           fails | grep -q -E "$pat" || r=caught-other;;
  esac
elif [ "$name:$def:$test" = "fifo_push_full:patch:apb_uart" ] && grep -q 'Assertion failed in tb_apb_uart.*u_dut' "$rpt" 2>/dev/null; then
  # The APB full-push mutant can trip the existing write-side FIFO-depth assertion before any readback check.
  # Count only that exact invariant site as detection; unrelated assertion failures remain cover-only.
  assert_line=$(grep -nF "assert (rx_wlevel <= LVL_W'(DEPTH));" "build/mut/${test}_$tag/rtl/apb_uart.sv" | cut -d: -f1)
  if [ -n "$assert_line" ] && grep -Fq "apb_uart.sv:${assert_line}: Verilog \$stop" "$rpt"; then r=caught; else r=cover-only; fi
elif grep -q 'verdict FAIL' "$rpt" 2>/dev/null; then r=cover-only
else r=not-run
fi
if [ "$r" = not-run ] && [ "$row" = rule-3 ]; then
  grep -q 'USERERROR' "build/sim/${test}_$tag/build.log" || r=not-run-other
fi
if [ "$r" != not-run ] && [ "$r" != not-run-other ]; then rm -f "$runlog"; fi
printf '%-19s %-14s %-14s %-12s %-12s %s\n' "$name" "$def" "$test" "$row" "$expect" "$r"
[ "$r" = "$expect" ] && echo "$h" > "$hf"
row_rc=$?
# Full campaigns can otherwise retain one large Verilator tree per mutation until the filesystem fills.
# Opt-in pruning keeps the row report and input hash, then removes only this row's generated build trees.
if [ "${MUTANT_PRUNE:-0}" = 1 ]; then
  rm -rf -- "build/sim/${test}_$tag" "build/mut/${test}_$tag"
fi
exit "$row_rc"
