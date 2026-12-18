#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Summarize requirement-linked Verilator cover-property counters."""
import pathlib
import sys


def main(paths):
    total = hit = 0
    for raw in paths:
        path = pathlib.Path(raw)
        if not path.is_file():
            print(f"FAIL: coverage data is missing: {path}")
            return 1
        rows = []
        for line in path.read_text(errors="replace").splitlines():
            if "t\x02user" in line and "o\x02cover" in line:
                try:
                    rows.append(int(line.rsplit(" ", 1)[1]))
                except ValueError:
                    print(f"FAIL: malformed cover counter in {path}")
                    return 1
        if not rows:
            print(f"FAIL: no SVA cover-property counters in {path}")
            return 1
        n_hit = sum(value > 0 for value in rows)
        total += len(rows)
        hit += n_hit
        print(f"COVER {path}: {n_hit}/{len(rows)} SVA cover points hit")
    if not paths or not total:
        print("FAIL: no coverage inputs")
        return 1
    print(f"COVER total: {hit}/{total} SVA cover points hit")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
