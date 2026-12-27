#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Run requirement-level APB PREADY/PSLVERR proofs and covers."""
from pathlib import Path
import os
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
build = root / os.environ.get("BUILD_DIR", "build")
report = build / "reports/apb_formal.txt"
base = build / "formal/apb_transfer"
commit = os.environ.get("COMMIT", "")
if not commit:
    raise SystemExit("run_apb_formal: COMMIT=<exact source commit> is required")
report.parent.mkdir(parents=True, exist_ok=True)
results = []
ok_all = True

for name, task in (("prove", "prove"), ("cover", "cover")):
    work = base / name
    command = ["sby", "-f", "-d", str(work), "formal/v1_0/apb/apb_transfer_formal.sby", task]
    try:
        run = subprocess.run(command, cwd=root, capture_output=True, text=True, timeout=180)
        status_file = work / "status"
        status = status_file.read_text().strip().split()[0] if status_file.exists() else "MISSING"
        ok = run.returncode == 0 and status == "PASS"
        results.append(f"{task}: {status}, exit {run.returncode}, {'PASS' if ok else 'FAIL'}")
        if not ok:
            results.append(run.stdout[-2500:] + run.stderr[-1000:])
        ok_all = ok_all and ok
    except (OSError, subprocess.TimeoutExpired) as exc:
        ok_all = False
        results.append(f"{task}: ERROR: {exc}")

lines = [
    f"# commit: {commit}",
    "# command: gmake apb-formal COMMIT=<exact-source-commit>",
    "# toolchain: pinned OrbStack guest; Yosys 0.69 with read_slang; SBY 0.70",
    "# scope: actual uart_regs APB outputs; unconstrained APB/data inputs; prove and cover",
    *results,
    *(["# evidence: formal REQ-IF-001, REQ-IF-010, REQ-FUNC-007"] if ok_all else []),
    f"verdict {'PASS' if ok_all else 'FAIL'}",
]
report.write_text("\n".join(lines) + "\n")
print(report.read_text())
raise SystemExit(0 if ok_all else 1)
