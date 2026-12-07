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
rm -f "$rpt" "build/sim/${test}_$tag/build.log"
fails() { grep '^FAIL' "$rpt" | grep -v -E 'scenario not reached|checks failed' | grep -E "$b"; }
if make --no-print-directory sim TEST="$test" SEED="$seed" "$@" > /dev/null 2>&1; then r=MISSED
elif grep -q 'verdict FAIL' "$rpt" 2>/dev/null && [ "$(fails | grep -c .)" -gt 0 ]; then
  r=caught
  case "$row" in
    REQ-*) pat=" ($row${via:+|${via//,/|}}): "
           fails | grep -q -E "$pat" || r=caught-other;;
  esac
elif grep -q 'verdict FAIL' "$rpt" 2>/dev/null; then r=cover-only
else r=not-run
fi
if [ "$r" = not-run ] && [ "$row" = rule-3 ]; then
  grep -q 'USERERROR' "build/sim/${test}_$tag/build.log" || r=not-run-other
fi
printf '%-19s %-14s %-14s %-12s %-12s %s\n' "$name" "$def" "$test" "$row" "$expect" "$r"
[ "$r" = "$expect" ]
