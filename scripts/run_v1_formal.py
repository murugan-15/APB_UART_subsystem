#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Run the source-bound v1.0 requirement formal suite and emit row mappings."""
from pathlib import Path
import os
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / os.environ.get("BUILD_DIR", "build")
REPORT_DIR = BUILD / "reports/v1_formal"
REPORT_DIR.mkdir(parents=True, exist_ok=True)
COMMIT = os.environ.get("COMMIT", "")
if not COMMIT:
    raise SystemExit("run_v1_formal: COMMIT=<exact-source-commit> is required")

lines = [
    f"# commit: {COMMIT}",
    "# scope: exact-source formal suite; component assumptions are stated by each harness",
]
failed = False

def run_script(name, command):
    global failed
    try:
        env = os.environ.copy()
        script_dir = str(ROOT / "scripts")
        env["PYTHONPATH"] = script_dir + os.pathsep + env.get("PYTHONPATH", "")
        run = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True, timeout=240)
        out = run.stdout + run.stderr
        (REPORT_DIR / f"{name}.log").write_text(out)
        ok = run.returncode == 0
        lines.append(f"{name}: {'PASS' if ok else 'FAIL'} exit={run.returncode}")
        failed |= not ok
    except (OSError, subprocess.TimeoutExpired) as exc:
        lines.append(f"{name}: ERROR {exc}")
        failed = True

def run_sby(name, config, tasks):
    global failed
    task_results = []
    for task, expected in tasks:
        work = BUILD / "formal/v1_formal" / name / task
        command = ["sby", "-f", "-d", str(work), config, task]
        try:
            run = subprocess.run(command, cwd=ROOT, text=True, capture_output=True, timeout=240)
            status_file = work / "status"
            status = status_file.read_text().strip().split()[0] if status_file.exists() else "MISSING"
            ok = (status == expected) and (run.returncode == 0 if expected == "PASS" else run.returncode != 0)
            out = run.stdout + run.stderr
            if expected == "FAIL":
                logfile = work / "engine_0/logfile.txt"
                if logfile.exists():
                    out += "\n" + logfile.read_text(errors="replace")
                ok = ok and "Assert failed" in out
            (REPORT_DIR / f"{name}_{task}.log").write_text(out)
            task_results.append(f"{task}={status}/{run.returncode}/{'PASS' if ok else 'FAIL'}")
            failed |= not ok
        except (OSError, subprocess.TimeoutExpired) as exc:
            task_results.append(f"{task}=ERROR/{exc}")
            failed = True
    lines.append(f"{name}: " + ", ".join(task_results))

run_script("apb_core", [sys.executable, "scripts/run_apb_formal.py"])
run_script("fifo_core", [sys.executable, "scripts/run_fifo_formal.py"])
run_sby("apb_side_effects", "formal/v1_0/req_rows/apb_side_effects.sby",
        [("prove", "PASS"), ("cover", "PASS")])
run_sby("cfg_mailbox", "formal/v1_0/cdc/cfg_mailbox_formal.sby",
        [("prove", "PASS"), ("cover", "PASS"), ("plant", "FAIL")])
run_sby("event_cdc", "formal/v1_0/cdc/event_cdc_formal.sby",
        [("prove", "PASS"), ("cover", "PASS"), ("plant", "FAIL")])
run_sby("tmo_restart", "formal/v1_0/cdc/tmo_restart_formal.sby",
        [("prove", "PASS"), ("cover", "PASS"), ("plant", "FAIL")])
run_sby("tmo_overflow", "formal/v1_0/cdc/tmo_overflow_formal.sby",
        [("prove", "PASS"), ("cover", "PASS"), ("plant", "FAIL")])
run_sby("baud_period", "formal/v1_0/req_rows/baud_period.sby",
        [("prove", "PASS"), ("cover", "PASS")])
run_sby("reset_release", "formal/v1_0/req_rows/reset_release.sby",
        [("prove", "PASS"), ("cover", "PASS")])
run_script("cdc_structure", [sys.executable, "scripts/cdc_check.py"])

lines.extend([
    "# row mapping (conditional scope is documented in the harnesses):",
    "REQ-ERR-007: APB rejection state/strobe proof plus FIFO component safety proof",
    "REQ-IF-012: noncompleted APB state/strobe proof plus FIFO component safety proof",
    "REQ-FUNC-004: APB BAUDDIV/pending ghost model plus held-payload/apply mailbox proof; baud recurrence separate",
    "REQ-NF-002: structural CDC inventory plus FIFO, config, event, timeout-restart and reset-release component proofs",
    "REQ-RST-001: APB register reset values, FIFO reset-empty assertions and per-domain two-edge reset release",
    "REQ-TIM-003: independent baud-cycle ghost recurrence with legal nonzero divisor",
    "# evidence: formal REQ-ERR-007, REQ-IF-012, REQ-FUNC-004, REQ-NF-002, REQ-RST-001, REQ-TIM-003",
    "# limits: no universal no-loss claim for arbitrary clock ratios; bounded component proofs retain each harness assumption",
    f"verdict {'FAIL' if failed else 'PASS'}",
])
report = BUILD / "reports/v1_formal.txt"
report.parent.mkdir(parents=True, exist_ok=True)
report.write_text("\n".join(lines) + "\n")
print(report.read_text())
raise SystemExit(1 if failed else 0)
