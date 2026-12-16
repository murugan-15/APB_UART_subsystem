#!/usr/bin/env python3
"""Run the 13 interface SVA controls and optionally emit current-commit evidence."""
import argparse
import re
import subprocess
from pathlib import Path

CASES = [
    ("a_if001", "REQ-IF-001", "regs_stall"),
    ("a_if002", "REQ-IF-002", "regs_err_full"),
    ("a_if003", "REQ-IF-003", "fifo_stale_read"),
    ("a_if004", "REQ-IF-004", "regs_err_rxread"),
    ("a_if005", "REQ-IF-005", "regs_head_wrong"),
    ("a_if006", "REQ-IF-006", "fifo_pop_two"),
    ("a_if007", "REQ-IF-007", "regs_push_corrupt"),
    ("a_if008", "REQ-IF-008", "regs_err_data"),
    ("a_if009", "REQ-IF-009", "regs_err_ctrl"),
    ("a_if010", "REQ-IF-010", "regs_err_idle"),
    ("a_if011", "REQ-IF-011", "regs_status_pop"),
    ("a_if012", "REQ-IF-012", "regs_setup_push"),
    ("a_if013", "REQ-IF-013", "regs_unnamed_kept"),
]


def checked_run(command, root, log):
    log.parent.mkdir(parents=True, exist_ok=True)
    with log.open("w") as stream:
        result = subprocess.run(command, cwd=root, stdout=stream, stderr=subprocess.STDOUT)
    if result.returncode:
        raise SystemExit(f"command failed ({result.returncode}); see {log}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    root = args.root.resolve()
    source = root / "assertions/row_sva_if.svh"
    labels = set(re.findall(r"\b(a_if\d{3})\s*:\s*assert\s+property", source.read_text()))
    if labels != {case[0] for case in CASES}:
        raise SystemExit("IF assertion inventory mismatch")

    commit = subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], cwd=root, text=True).strip()
    if args.report:
        dirty = subprocess.check_output(["git", "status", "--porcelain"], cwd=root, text=True).strip()
        if dirty:
            raise SystemExit("release report requires clean source")

    details = root / "build/reports/assertion_if_details"
    clean_log = details / "clean_sva_only.log"
    checked_run(["make", "sim", "TEST=apb_uart", "SEED=1", "WAVE=0", "DEFS=SVA_ONLY"], root, clean_log)
    clean_report = root / "build/reports/sim_apb_uart_SVA_ONLY.txt"
    text = clean_report.read_text()
    if f"# commit: {commit}" not in text or "# exit code 0; verdict PASS" not in text or re.search(r"^FAIL\b", text, re.M):
        raise SystemExit(f"clean SVA-only report is not a current passing report; see {clean_report}")

    names = ",".join(case[2] for case in CASES)
    plant_log = details / "sva_plants.log"
    mutant_report = details / "sva_mutants.txt"
    checked_run(["make", "mutants", f"M={names}", "SEED=1", "JOBS=2", "REUSE=1",
                 f"MUTANTS_REPORT={mutant_report.relative_to(root)}"], root, plant_log)
    observed = {}
    for line in mutant_report.read_text().splitlines():
        fields = line.split()
        if len(fields) >= 6 and fields[1:3] == ["sva", "apb_uart"]:
            observed[fields[0]] = fields[3:6]
    for _, requirement, name in CASES:
        if observed.get(name) != [requirement, "caught", "caught"]:
            raise SystemExit(f"missing named SVA plant verdict for {name} {requirement}")

    if args.report:
        report = args.report if args.report.is_absolute() else root / args.report
        report.parent.mkdir(parents=True, exist_ok=True)
        rows = ", ".join(case[1] for case in CASES)
        report.write_text(f"# commit: {commit}\n# evidence: assertion {rows}\nverdict PASS\n")
        details.mkdir(parents=True, exist_ok=True)
        (details / "source_commit.txt").write_text(f"{commit}\n")
    print(f"PASS {len(CASES)} IF assertions with clean SVA and named plants")


if __name__ == "__main__":
    main()
