#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Emit exact-commit assertion-method evidence from the named SVA-only mutants."""
from pathlib import Path
import re
import subprocess
import sys

MANIFEST = Path("tb/mutants/mutants.txt")
REPORT = Path("build/reports/mutants.txt")
OUT = Path("build/reports/assertions_sva.txt")


def main():
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    raw = REPORT.read_text() if REPORT.exists() else ""
    if not re.search(r"^# commit: " + re.escape(head) + r"$", raw, re.M):
        raise SystemExit("assertion evidence: mutants report missing or stamped for another commit")
    if not re.search(r"^MUTANTS PASS \(every outcome as expected\)$", raw, re.M):
        raise SystemExit("assertion evidence: full mutant campaign did not pass")

    expected = {}
    for line in MANIFEST.read_text().splitlines():
        fields = line.split()
        if not fields or fields[0].startswith("#") or len(fields) < 5 or fields[1] != "sva":
            continue
        name, _, test, row, outcome, *via = fields
        if outcome != "caught" or not row.startswith("REQ-"):
            continue
        key = (name, test, row)
        if key in expected:
            raise SystemExit(f"assertion evidence: duplicate SVA manifest key {key}")
        expected[key] = (outcome, via[0] if via else "")

    actual = {}
    for line in raw.splitlines():
        fields = line.split()
        if len(fields) < 6 or fields[1] != "sva":
            continue
        name, _, test, row, want, got = fields[:6]
        actual[(name, test, row)] = (want, got)

    problems = []
    for key, (want, _) in expected.items():
        got = actual.get(key)
        if got != (want, want):
            problems.append(f"{key}: expected {want}, observed {got}")
    extras = sorted(set(actual) - set(expected))
    if extras:
        problems.append(f"unexpected SVA report rows: {extras}")
    if problems:
        raise SystemExit("assertion evidence: " + "; ".join(problems))

    rows = set()
    for (_, _, row), (_, via) in expected.items():
        rows.add(row)
        rows.update(x for x in via.split(",") if x.startswith("REQ-"))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with OUT.open("w") as f:
        f.write("# command: python3 scripts/assertion_subset_report.py\n")
        f.write(f"# commit: {head}\n")
        f.write("# scope: each listed requirement has a named SVA-only mutant with its intended [sva] detector; ")
        f.write("the same full campaign includes the clean directed test controls\n")
        f.write(f"# SVA-only rows expected and detected: {len(expected)}/{len(expected)}\n")
        f.write("# evidence: assertion " + ", ".join(sorted(rows)) + "\n")
        f.write("# exit code 0; verdict PASS\n")
    print(f"assertions_sva: PASS ({len(expected)} SVA-only twins; {len(rows)} requirement rows)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
