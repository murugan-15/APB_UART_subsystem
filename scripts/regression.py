#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Run the reproducible simulation regression and produce merged RTL/functional coverage."""

from __future__ import annotations

import argparse
import hashlib
import inspect
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "build" / "regression"
REPORT = ROOT / "build" / "reports" / "regression.txt"
MANIFEST = ROOT / "build" / "reports" / "regression_manifest.json"
SEEDED_TESTS = ("apb_uart", "apb_uart_rx", "uart_fifo", "uart_rst_sync")
REQUIRED_TOOLS = ("make", "python3", "c++", "verilator", "verilator_coverage", "iverilog", "vvp", "sigrok-cli", "lcov", "genhtml")


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_sha(path: Path) -> str:
    return sha256(path.read_bytes())


def paths_sha(paths: list[Path]) -> str:
    digest = hashlib.sha256()
    for path in sorted(paths, key=lambda item: str(item)):
        digest.update(str(path.relative_to(ROOT)).encode())
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def run_capture(argv: list[str], *, cwd: Path = ROOT, env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
    return subprocess.run(argv, cwd=cwd, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)


def tool_version(name: str) -> str:
    commands = {
        "make": ["make", "--version"],
        "python3": ["python3", "--version"],
        "c++": ["c++", "--version"],
        "verilator": ["verilator", "--version"],
        "verilator_coverage": ["verilator_coverage", "--version"],
        "iverilog": ["iverilog", "-V"],
        "icarus": ["iverilog", "-V"],
        "vvp": ["vvp", "-V"],
        "sigrok-cli": ["sigrok-cli", "--version"],
        "lcov": ["lcov", "--version"],
        "genhtml": ["genhtml", "--version"],
    }
    result = run_capture(commands[name])
    first = next((line.strip() for line in result.stdout.splitlines() if line.strip()), "unreported")
    if result.returncode:
        raise RuntimeError(f"{name} version probe failed ({result.returncode}): {first}")
    if name == "sigrok-cli":
        decode = next((line.strip() for line in result.stdout.splitlines() if "libsigrokdecode" in line), "")
        if decode:
            first = f"{first}; {decode}"
    return first


def source_identity() -> dict[str, object]:
    head = run_capture(["git", "rev-parse", "HEAD"]).stdout.strip()
    diff = run_capture(["git", "diff", "--binary", "HEAD", "--", "rtl", "tb", "assertions", "scripts", "Makefile", ".svlint.toml"]).stdout
    dirty = bool(run_capture(["git", "status", "--porcelain", "--", "rtl", "tb", "assertions", "scripts", "Makefile", ".svlint.toml"]).stdout.strip())
    return {"head": head, "relevant_tree_dirty": dirty, "relevant_diff_sha256": sha256(diff.encode()), "regression_driver_sha256": file_sha(ROOT / "scripts/regression.py")}


def command_fingerprint(*, input_hash: str, command: list[str], tools: dict[str, str], extra: dict[str, object] | None = None) -> str:
    payload = {"input_hash": input_hash, "command": command, "tools": tools, "extra": extra or {}}
    return sha256(json.dumps(payload, sort_keys=True, separators=(",", ":")).encode())


def passing_report(path: Path) -> bool:
    if not path.is_file():
        return False
    text = path.read_text(errors="replace")
    return bool(re.search(r"(?m)^PASS(?:\s|$)", text)) and not re.search(r"(?m)^FAIL(?:\s|$)", text) and "verdict PASS" in text


def functional_bins_complete(summary: str) -> bool:
    return bool(re.search(r"covergroup\s*:\s*100\.0%\s*\(\s*9\s*/\s*9\s*\)", summary, re.IGNORECASE))


def reusable_outputs(meta_path: Path, fingerprint: str, outputs: list[Path], *, report: Path | None = None) -> bool:
    try:
        meta = json.loads(meta_path.read_text())
        if meta.get("fingerprint") != fingerprint or not outputs:
            return False
        hashes = meta.get("outputs", {})
        if not all(path.is_file() and hashes.get(str(path)) == file_sha(path) for path in outputs):
            return False
        return report is None or (report.is_file() and passing_report(report))
    except (OSError, ValueError, TypeError):
        return False


def save_meta(path: Path, fingerprint: str, outputs: list[Path], **details: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "fingerprint": fingerprint,
        "outputs": {str(output): file_sha(output) for output in outputs},
        "details": details,
    }
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n")


def discover_tests() -> list[str]:
    return sorted(path.stem.removeprefix("tb_") for path in (ROOT / "tb/tests").glob("tb_*.sv"))


def default_coverage_tests(tests: list[str]) -> list[str]:
    """Use supported unit benches; APB coverage is collected by the integrated top."""
    return [test for test in tests if not test.startswith("apb_uart")]


def coverage_warning_flags(test: str) -> list[str]:
    """Suppress only Verilator 5.050's unsupported queue-method coverage warning."""
    return ["-Wno-COVERIGN"] if test == "uart_transmitter" else []


def expanded_vl_tb(test: str) -> str:
    """Ask Make for the exact normal testbench flags before adding a local waiver."""
    marker = "__REGRESSION_VL_TB__"
    expression = f"__regression_show_vl_tb:;@printf '%s\\n' '{marker}$(VL_TB){marker}'"
    result = run_capture(["make", "--no-print-directory", "--eval", expression,
                         "__regression_show_vl_tb", f"TEST={test}", "WAVE=0"])
    match = re.search(re.escape(marker) + r"(.*)" + re.escape(marker), result.stdout)
    if result.returncode or not match:
        raise RuntimeError(f"could not resolve the Makefile's VL_TB flags for {test}: {result.stdout.strip()}")
    return match.group(1).strip()


def checked_input_hash(test: str, simulator: str, seed: int) -> str:
    env = os.environ.copy()
    env["SEED"] = str(seed)
    env["PLUSARGS"] = ""
    extra = ["scripts/shard_merge.py"] if test == "apb_uart_rx" else []
    result = run_capture(["bash", "scripts/inputs_hash.sh", test, simulator, *extra], env=env)
    if result.returncode or not re.fullmatch(r"[0-9a-f]{64}\s*", result.stdout):
        raise RuntimeError(f"inputs_hash failed for {test}/{simulator}/seed{seed}: {result.stdout.strip()}")
    return result.stdout.strip()


def report_has_current_inputs(report: Path, test: str, simulator: str, seed: int) -> bool:
    stamp = report.with_name(report.name + ".inputs")
    try:
        return passing_report(report) and stamp.read_text().strip() == checked_input_hash(test, simulator, seed)
    except OSError:
        return False


def make_run(args: list[str], *, env: dict[str, str] | None = None, label: str) -> tuple[int, str]:
    print(f"\n== {label}: {shlex.join(args)}", flush=True)
    proc = subprocess.run(args, cwd=ROOT, env=env, text=True, check=False)
    verdict = "PASS" if proc.returncode == 0 else "FAIL"
    print(f"== {label}: {verdict} (exit {proc.returncode})", flush=True)
    return proc.returncode, verdict


def parse_seed_list(raw: str) -> list[int]:
    try:
        values = [int(item.strip()) for item in raw.split(",") if item.strip()]
    except ValueError as exc:
        raise argparse.ArgumentTypeError("seeds must be comma-separated positive integers") from exc
    if not values or any(value <= 0 for value in values) or len(values) != len(set(values)):
        raise argparse.ArgumentTypeError("seeds must be a non-empty list of unique positive integers")
    return values


def preflight() -> dict[str, str]:
    missing = [tool for tool in REQUIRED_TOOLS if shutil.which(tool) is None]
    if missing:
        raise RuntimeError("missing regression report tools: " + ", ".join(missing) + "; run this target in the project's pinned EDA environment or set PATH to the approved tools")
    versions = {name: tool_version(name) for name in REQUIRED_TOOLS}
    return versions


def run_seed_matrix(seeds: list[int], tests: list[str]) -> tuple[list[dict[str, object]], bool]:
    records: list[dict[str, object]] = []
    failed = False
    for test in tests:
        for seed in seeds:
            for simulator in ("verilator", "icarus"):
                if seed == 1:
                    canonical = ROOT / "build/reports" / f"sim_{test}{'_icarus' if simulator == 'icarus' else ''}.txt"
                    if report_has_current_inputs(canonical, test, simulator, seed):
                        print(f"seed {test}/{simulator}/{seed}: REUSED {canonical.relative_to(ROOT)}")
                        records.append({"test": test, "seed": seed, "simulator": simulator, "result": "REUSED", "report": str(canonical.relative_to(ROOT)), "command": "sim-sweep canonical seed-1 report"})
                        continue
                run_dir = ROOT / "build/regression/seeds" / test / simulator / f"seed-{seed}"
                report = ROOT / "build/reports/regression/seeds" / test / simulator / f"seed-{seed}.txt"
                meta = report.with_name(report.name + ".json")
                input_hash = checked_input_hash(test, simulator, seed)
                command = ["make", "--no-print-directory", "sim", f"TEST={test}", f"SEED={seed}", f"SIM={simulator}", "WAVE=0", f"SIM_DIR={run_dir.relative_to(ROOT)}", f"SIM_RPT={report.relative_to(ROOT)}"]
                tools = {"simulator": tool_version(simulator)}
                if simulator == "verilator":
                    tools["c++"] = tool_version("c++")
                fp = command_fingerprint(input_hash=input_hash, command=command, tools=tools, extra={"runner_schema": "sim-v1", "full_makefile_sha256": file_sha(ROOT / "Makefile")})
                if reusable_outputs(meta, fp, [report], report=report):
                    result = "REUSED"
                    rc = 0
                else:
                    report.parent.mkdir(parents=True, exist_ok=True)
                    rc, result = make_run(command, label=f"seed {test}/{simulator}/{seed}")
                    if rc == 0:
                        if not passing_report(report):
                            rc, result = 1, "FAIL (missing PASS verdict)"
                        else:
                            save_meta(meta, fp, [report], test=test, seed=seed, simulator=simulator, command=command)
                records.append({"test": test, "seed": seed, "simulator": simulator, "result": result, "report": str(report.relative_to(ROOT)), "fingerprint": fp, "command": shlex.join(command)})
                failed |= rc != 0
    return records, failed


def coverage_matrix(tests: list[str], versions: dict[str, str]) -> tuple[list[dict[str, object]], list[Path], bool]:
    records: list[dict[str, object]] = []
    coverage_files: list[Path] = []
    failed = False
    for test in tests:
        run_dir = ROOT / "build/regression/coverage" / test
        report = ROOT / "build/reports/regression/coverage" / f"{test}.txt"
        coverage = run_dir / "coverage.dat"
        meta = report.with_name(report.name + ".json")
        coverage_warn_flags = coverage_warning_flags(test)
        if coverage_warn_flags:
            coverage_warn_flags = [f"VL_TB={expanded_vl_tb(test)} {' '.join(coverage_warn_flags)}"]
        command = ["make", "--no-print-directory", "regression-coverage-sim", f"TEST={test}", "SEED=1", "WAVE=0", *coverage_warn_flags, f"SIM_DIR={run_dir.relative_to(ROOT)}", f"SIM_RPT={report.relative_to(ROOT)}", f"COVERAGE_FILE={coverage.relative_to(ROOT)}"]
        input_hash = checked_input_hash(test, "verilator", 1)
        fp = command_fingerprint(input_hash=input_hash, command=command, tools={"verilator": versions["verilator"], "verilator_coverage": versions["verilator_coverage"], "c++": versions["c++"]}, extra={"coverage_flags": "Verilator line/toggle/branch coverage", "runner_schema": "coverage-v1", "full_makefile_sha256": file_sha(ROOT / "Makefile")})
        if reusable_outputs(meta, fp, [report, coverage], report=report):
            result, rc = "REUSED", 0
        else:
            report.parent.mkdir(parents=True, exist_ok=True)
            rc, result = make_run(command, label=f"coverage {test}")
            if rc == 0:
                if not passing_report(report) or not coverage.is_file() or coverage.stat().st_size == 0:
                    rc, result = 1, "FAIL (missing passing report or coverage data)"
                else:
                    save_meta(meta, fp, [report, coverage], test=test, seed=1, simulator="verilator", command=command)
        records.append({"test": test, "result": result, "report": str(report.relative_to(ROOT)), "coverage_data": str(coverage.relative_to(ROOT)), "fingerprint": fp, "command": shlex.join(command)})
        if not rc:
            coverage_files.append(coverage)
        else:
            failed = True
    return records, coverage_files, failed


def integrated_coverage(versions: dict[str, str]) -> tuple[dict[str, object], list[Path] | None, bool]:
    report = ROOT / "build/reports/apb_uart_v1.txt"
    data_files = sorted((ROOT / "build/apb_uart_v1").glob("p*_u*_x*/coverage.dat"))
    meta = ROOT / "build/reports/regression/apb_uart_v1.coverage.json"
    command = ["make", "--no-print-directory", "apb-uart-v1"]
    integrated_inputs = list((ROOT / "rtl").glob("*.sv")) + [ROOT / "rdl/gen/uart_regs_pkg.sv", ROOT / "tb/v1_0/tb_apb_uart_v1.sv", ROOT / "scripts/cdc_coverage_summary.py", ROOT / "Makefile"]
    fp = command_fingerprint(input_hash=paths_sha(integrated_inputs), command=command, tools={"verilator": versions["verilator"], "verilator_coverage": versions["verilator_coverage"], "c++": versions["c++"]}, extra={"configs": ["5:7:2", "5:3:1", "7:8:3"], "runner_schema": "integrated-v1"})
    required_count = 3
    cached = len(data_files) == required_count and reusable_outputs(meta, fp, [report, *data_files], report=report)
    if cached:
        return ({"result": "REUSED", "report": str(report.relative_to(ROOT)), "coverage_data": [str(p.relative_to(ROOT)) for p in data_files], "fingerprint": fp}, data_files, False)
    rc, result = make_run(command, label="integrated APB functional covergroups / CDC scenarios")
    if rc == 0:
        data_files = sorted((ROOT / "build/apb_uart_v1").glob("p*_u*_x*/coverage.dat"))
        if not passing_report(report) or len(data_files) != required_count or any(p.stat().st_size == 0 for p in data_files):
            return ({"result": "FAIL (missing passing report or three coverage files)", "report": str(report.relative_to(ROOT)), "fingerprint": fp}, None, True)
        save_meta(meta, fp, [report, *data_files], command=command, configs=["5:7:2", "5:3:1", "7:8:3"])
    return ({"result": result, "report": str(report.relative_to(ROOT)), "coverage_data": [str(p.relative_to(ROOT)) for p in data_files], "fingerprint": fp}, (data_files if rc == 0 else None), rc != 0)


def build_coverage_reports(data_files: list[Path], versions: dict[str, str]) -> tuple[bool, dict[str, object]]:
    if not data_files:
        raise RuntimeError("no coverage data files were produced")
    out = ROOT / "build/reports/regression"
    out.mkdir(parents=True, exist_ok=True)
    merged = ROOT / "build/regression/coverage/merged.dat"
    info = out / "verilator_all.info"
    rtl_info = out / "rtl.info"
    summary = out / "coverage_summary.txt"
    functional = out / "functional_coverage.txt"
    html = out / "rtl_html"
    meta = out / "coverage_report.json"
    merged.parent.mkdir(parents=True, exist_ok=True)
    cmds = [
        ["verilator_coverage", "--write", str(merged), *map(str, data_files)],
        ["verilator_coverage", "--write-info", str(info), str(merged)],
        ["lcov", "--extract", str(info), "rtl/*", "--output-file", str(rtl_info)],
        ["genhtml", str(rtl_info), "--output-directory", str(html)],
        ["verilator_coverage", "--report", "summary,hier", str(merged)],
        ["lcov", "--summary", str(rtl_info)],
    ]
    input_fp = command_fingerprint(
        input_hash=paths_sha(data_files),
        command=[shlex.join(cmd) for cmd in cmds],
        tools={name: versions[name] for name in ("verilator_coverage", "lcov", "genhtml")},
        extra={"report_code_sha256": sha256(inspect.getsource(build_coverage_reports).encode())},
    )
    expected = [merged, info, rtl_info, summary, functional, html / "index.html"]
    try:
        prior = json.loads(meta.read_text())
        prior_outputs = [Path(name) for name in prior.get("outputs", {})]
        if prior_outputs and reusable_outputs(meta, input_fp, prior_outputs):
            print("coverage report merge: REUSED (input data, tools and generated output digests match)")
            return True, prior["details"]["coverage_summary"]
    except (OSError, ValueError, KeyError, TypeError):
        pass
    for cmd in cmds[:4]:
        if cmd[0] == "genhtml":
            shutil.rmtree(html, ignore_errors=True)
        proc = run_capture(cmd)
        if proc.returncode:
            print(proc.stdout, end="")
            raise RuntimeError(f"coverage report command failed ({proc.returncode}): {shlex.join(cmd)}")
    coverage_proc = run_capture(cmds[4])
    lcov_proc = run_capture(cmds[5])
    if coverage_proc.returncode or lcov_proc.returncode:
        raise RuntimeError(f"coverage summary failed: verilator_coverage={coverage_proc.returncode}, lcov={lcov_proc.returncode}\n{coverage_proc.stdout}\n{lcov_proc.stdout}")
    summary.write_text("# Verilator aggregate coverage summary\n" + coverage_proc.stdout + "\n# RTL lcov summary\n" + lcov_proc.stdout)
    group_lines = [line for line in coverage_proc.stdout.splitlines() if re.search(r"apb_reg_cov|apb_regression_cg|cp_register|cp_direction|covergroup", line, re.IGNORECASE)]
    group_pass = functional_bins_complete(coverage_proc.stdout)
    functional.write_text("# APB transaction covergroup bins: seven register classes and two transfer directions\n" +
                          ("FUNCTIONAL_COVERAGE=PASS (9/9 bins hit)\n" if group_pass else "FUNCTIONAL_COVERAGE=FAIL (expected 9/9 bins hit)\n") +
                          ("\n".join(group_lines) + "\n" if group_lines else "NO_FUNCTIONAL_COVERGROUP_ROWS\n"))
    if not group_lines or not group_pass:
        raise RuntimeError("merged APB functional coverage must hit all 9 register/direction bins; see " + str(summary.relative_to(ROOT)))
    html_index = html / "index.html"
    if not html_index.is_file():
        raise RuntimeError("genhtml returned success but did not create the RTL coverage index")
    coverage_summary = {
        "merged_data": str(merged.relative_to(ROOT)),
        "merged_info": str(info.relative_to(ROOT)),
        "rtl_info": str(rtl_info.relative_to(ROOT)),
        "html_index": str(html_index.relative_to(ROOT)),
        "summary": str(summary.relative_to(ROOT)),
        "functional_coverage": str(functional.relative_to(ROOT)),
        "verilator_coverage": versions["verilator_coverage"],
        "artifact_sha256": {
            str(path.relative_to(ROOT)): file_sha(path)
            for path in (merged, info, rtl_info, html_index, summary, functional)
        },
    }
    html_outputs = sorted(path for path in html.rglob("*") if path.is_file())
    save_meta(meta, input_fp, [*expected, *[path for path in html_outputs if path not in expected]], coverage_summary=coverage_summary)
    return True, coverage_summary


def write_top_report(identity: dict[str, object], versions: dict[str, str], records: list[dict[str, object]], coverage_summary: dict[str, object] | None, status: str, error: str | None) -> None:
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    lines = ["# APB UART regression umbrella", f"# generated_utc: {datetime.now(timezone.utc).isoformat()}", f"# source: {json.dumps(identity, sort_keys=True)}", "# tools:"]
    lines.extend(f"#   {key}: {value}" for key, value in versions.items())
    lines.append(f"# verdict: {status}")
    if error:
        lines.append(f"# error: {error}")
    lines.append("# stage | result | input fingerprint | command | evidence")
    lines.extend(f"{row.get('stage', 'run')} | {row.get('result')} | {row.get('fingerprint', 'managed by sim-sweep')} | {row.get('command', '')} | {row.get('report', row.get('coverage_data', ''))}" for row in records)
    if coverage_summary:
        lines.append("# coverage artifacts: " + json.dumps(coverage_summary, sort_keys=True))
    REPORT.write_text("\n".join(lines) + "\n")
    manifest = {
        "verdict": status,
        "source": identity,
        "tools": versions,
        "records": records,
        "coverage_artifacts": coverage_summary,
        "error": error,
    }
    MANIFEST.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")


def selftest() -> int:
    checks = 0
    failures: list[str] = []

    def check(name: str, condition: bool) -> None:
        nonlocal checks
        checks += 1
        if not condition:
            failures.append(name)

    with tempfile.TemporaryDirectory(prefix="apb-regression-selftest-") as tmp:
        root = Path(tmp)
        rpt = root / "pass.txt"
        data = root / "coverage.dat"
        meta = root / "pass.json"
        rpt.write_text("PASS smoke\n# exit code 0; verdict PASS\n")
        data.write_bytes(b"coverage fixture\n")
        save_meta(meta, "fp-a", [rpt, data], command=["fixture"])
        check("matching fingerprints and output hashes reuse", reusable_outputs(meta, "fp-a", [rpt, data], report=rpt))
        check("all functional covergroup bins pass", functional_bins_complete("apb_regression_cg\n  covergroup : 100.0% (9/9)\n"))
        check("an uncovered functional bin fails", not functional_bins_complete("apb_regression_cg\n  covergroup : 88.9% (8/9)\n"))
        check("changed input fingerprint invalidates", not reusable_outputs(meta, "fp-b", [rpt, data], report=rpt))
        data.write_bytes(b"changed coverage fixture\n")
        check("changed output digest invalidates", not reusable_outputs(meta, "fp-a", [rpt, data], report=rpt))
        data.write_bytes(b"coverage fixture\n")
        rpt.write_text("FAIL smoke\n# exit code 1; verdict FAIL\n")
        check("failed verdict cannot be reused", not reusable_outputs(meta, "fp-a", [rpt, data], report=rpt))
        rpt.unlink()
        check("missing evidence cannot be reused", not reusable_outputs(meta, "fp-a", [rpt, data], report=rpt))
    check("COVERIGN suppression is limited to transmitter coverage", coverage_warning_flags("uart_transmitter") == ["-Wno-COVERIGN"] and coverage_warning_flags("uart_fifo") == [])
    check("default coverage excludes APB benches covered by the integrated top", default_coverage_tests(["apb_uart", "uart_fifo", "apb_uart_rx"]) == ["uart_fifo"])
    print(f"regression self-test: {checks - len(failures)} of {checks} checks passed")
    for failure in failures:
        print(f"regression self-test: {failure}: FAIL")
    return 1 if failures else 0


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selftest", action="store_true", help="run local cache/provenance self-tests without EDA tools")
    parser.add_argument("--plan", action="store_true", help="show the selected matrix and commands without running tests")
    parser.add_argument("--stage", choices=("all", "sweep", "seeds", "coverage"), default="all")
    parser.add_argument("--seeds", type=parse_seed_list, default=parse_seed_list("1,2,3"), help="deterministic seed matrix (default: 1,2,3)")
    parser.add_argument("--coverage-tests", default="supported", help="comma-separated test names, supported (default), or all; all APB rows may hit a Verilator 5.050 SVA/coverage internal error")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    if args.selftest:
        return selftest()
    tests = discover_tests()
    if args.coverage_tests == "all":
        coverage_tests = tests
    elif args.coverage_tests == "supported":
        coverage_tests = default_coverage_tests(tests)
    else:
        coverage_tests = [name.strip() for name in args.coverage_tests.split(",") if name.strip()]
        unknown = sorted(set(coverage_tests) - set(tests))
        if not coverage_tests or unknown:
            print(f"invalid --coverage-tests; unknown names: {', '.join(unknown) or '(empty)'}", file=sys.stderr)
            return 2
    seed_tests = list(SEEDED_TESTS)
    if not set(seed_tests).issubset(tests):
        print("seeded test list does not match tb/tests: " + ", ".join(sorted(set(seed_tests) - set(tests))), file=sys.stderr)
        return 2
    print("Regression scope: directed Verilator/Icarus sweep, seed matrix for explicitly seeded benches, Verilator line coverage for supported benches, and integrated APB functional covergroups. APB row benches use the assertion-enabled directed sweep; Verilator 5.050 has an internal error when their SVA is combined with coverage instrumentation. Formal proofs and mutation campaign remain separate targets.")
    if args.plan:
        print(f"plan: stage={args.stage}; seed tests={','.join(seed_tests)}; seeds={','.join(map(str, args.seeds))}; coverage tests={','.join(coverage_tests)}; sweep tests={len(tests)} on two simulators; integrated APB configs=3")
        return 0
    versions: dict[str, str] = {}
    try:
        versions = preflight()
        identity = source_identity()
        records: list[dict[str, object]] = []
        coverage_summary: dict[str, object] | None = None
        if args.stage in ("all", "sweep"):
            command = ["make", "--no-print-directory", "sim-sweep", "JOBS=2"]
            rc, result = make_run(command, label="cached directed Verilator/Icarus sweep")
            records.append({"stage": "sim-sweep", "result": result, "report": "build/reports/sim_*.txt", "command": shlex.join(command)})
            if rc:
                raise RuntimeError("directed simulator sweep failed; see build/sim_sweep_*.log and existing per-test reports")
        if args.stage in ("all", "seeds"):
            seed_records, failed = run_seed_matrix(args.seeds, seed_tests)
            records.extend({"stage": "seed matrix", **row} for row in seed_records)
            if failed:
                raise RuntimeError("one or more seeded simulator rows failed; inspect the row-specific report")
        if args.stage in ("all", "coverage"):
            cov_records, data_files, failed = coverage_matrix(coverage_tests, versions)
            records.extend({"stage": "Verilator coverage", **row} for row in cov_records)
            if failed:
                raise RuntimeError("one or more coverage-instrumented tests failed; inspect the row-specific report")
            integrated, integrated_files, failed = integrated_coverage(versions)
            integrated["command"] = "make --no-print-directory apb-uart-v1"
            records.append({"stage": "integrated functional coverage", **integrated})
            if failed or integrated_files is None:
                raise RuntimeError("integrated APB coverage target failed or did not produce all three config data files")
            data_files.extend(integrated_files)
            _, coverage_summary = build_coverage_reports(data_files, versions)
        write_top_report(identity, versions, records, coverage_summary, "PASS", None)
        print(f"regression umbrella: PASS; report {REPORT.relative_to(ROOT)}")
        return 0
    except Exception as exc:
        try:
            write_top_report(source_identity(), versions, locals().get("records", []), locals().get("coverage_summary"), "FAIL", str(exc))
        except OSError:
            pass
        print(f"regression umbrella: FAIL: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
