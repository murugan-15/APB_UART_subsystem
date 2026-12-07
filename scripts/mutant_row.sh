#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# One row of tb/mutants/mutants.txt (make mutants runs the rows in parallel through this script; D-099, rule 21).
# Args: name plant test row expect [via]; SEED from the environment. via: the other rows (comma-separated) whose
# checks the row's verify cell names for this twin (e.g. REQ-IF-012's). Prints the row's report line; exits 0 when the outcome is the expected one.
# Outcomes: caught (built, ran, a behaviour FAIL line; for a row that names a spec row, REQ-*, a FAIL line must name
# that row or a via row: a twin counts only on its own row's check), caught-other (a REQ row's twin caught only under
# other rows),
# cover-only, MISSED, not-run (the build failed), not-run-other (a rule-3 row whose build log lacks the USERERROR).
set -u
name=$1 def=$2 test=$3 row=$4 expect=$5 via=${6:-} seed=${SEED:-}
if [ "$def" = patch ]; then a="MUT=$name"; tag=$name; else a="DEFS=$def"; tag=$def; fi
rpt=build/reports/sim_${test}_$tag.txt
rm -f "$rpt" "build/sim/${test}_$tag/build.log"
if make --no-print-directory sim TEST="$test" SEED="$seed" "$a" > /dev/null 2>&1; then r=MISSED
elif grep -q 'verdict FAIL' "$rpt" 2>/dev/null \
     && [ "$(grep '^FAIL' "$rpt" | grep -c -v -E 'scenario not reached|checks failed')" -gt 0 ]; then
  r=caught
  case "$row" in
    REQ-*) pat=" ($row${via:+|${via//,/|}}): "
           grep '^FAIL' "$rpt" | grep -v -E 'scenario not reached|checks failed' | grep -q -E "$pat" || r=caught-other;;
  esac
elif grep -q 'verdict FAIL' "$rpt" 2>/dev/null; then r=cover-only
else r=not-run
fi
if [ "$r" = not-run ] && [ "$row" = rule-3 ]; then
  grep -q 'USERERROR' "build/sim/${test}_$tag/build.log" || r=not-run-other
fi
printf '%-19s %-14s %-14s %-12s %-12s %s\n' "$name" "$def" "$test" "$row" "$expect" "$r"
[ "$r" = "$expect" ]
