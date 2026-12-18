#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Run the source-bound FIFO order proof, cover and named fault control."""
from pathlib import Path
import os
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
build = root / os.environ.get("BUILD_DIR", "build")
base = build / "formal/fifo_order"
report = build / "reports/fifo_formal.txt"
base.mkdir(parents=True, exist_ok=True)
report.parent.mkdir(parents=True, exist_ok=True)
results = []
for name, config, task, expected in (
    ("prove", "fifo_order_clock_model_pdr.sby", "prove", "PASS"),
    ("cover", "fifo_order_clock_model.sby", "cover", "PASS"),
    ("plant", "fifo_order_clock_model_plant.sby", "plant", "FAIL"),
):
    work = base / name
    command = ["sby", "-f", "-d", str(work), f"formal/v1_0/fifo/{config}", task]
    try:
        run = subprocess.run(command, cwd=root, capture_output=True, text=True, timeout=180)
        status_file = work / "status"
        status = status_file.read_text().strip().split()[0] if status_file.exists() else "MISSING"
        ok = status == expected and (run.returncode == 0 if expected == "PASS" else run.returncode != 0)
        if name == "plant" and ok:
            ok = "Assert failed" in run.stdout and "fifo_order_clock_model_formal" in run.stdout
        results.append(f"{name}: {status}, exit {run.returncode}, {'PASS' if ok else 'FAIL'}")
        if not ok:
            results.append(run.stdout[-3000:] + run.stderr[-1000:])
    except (OSError, subprocess.TimeoutExpired) as exc:
        ok = False
        results.append(f"{name}: {exc}")
    if not ok:
        report.write_text("\n".join(results) + "\n")
        print(report.read_text())
        sys.exit(1)
report.write_text("\n".join(results) + "\n")
print(report.read_text())
