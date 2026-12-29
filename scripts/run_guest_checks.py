#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Run selected checks on an exact Git archive in an OrbStack guest."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import uuid

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("targets", nargs="+", choices=("uvm-apb", "fifo-formal", "apb-formal", "apb-uart-v1", "v1-formal"))
parser.add_argument("--machine", default="apb-uart-v01")
parser.add_argument("--output", type=Path, required=True)
parser.add_argument("--timeout", type=int, default=900, help="seconds per guest command")
args = parser.parse_args()
if args.timeout < 1:
    parser.error("timeout must be positive")

def git(*command):
    return subprocess.check_output(["git", *command], cwd=root)

# The guest receives `git archive HEAD`, not the live worktree. Include
# untracked files in this guard so newly added proof collateral cannot be
# silently omitted from an apparently successful exact-SHA run.
if git("status", "--porcelain", "--untracked-files=all").strip():
    raise SystemExit("Commit all source changes, including new files, before running guest checks.")
sha = git("rev-parse", "HEAD").decode().strip()
# Export only the committed inputs used by the selected targets. Release
# evidence archives under docs/ are too large for the guest's /tmp filesystem.
export_paths = {"Makefile", "rtl", "rdl/gen", "tb/v1_0"}
if "fifo-formal" in args.targets:
    export_paths.update(("formal/v1_0/fifo", "scripts/run_fifo_formal.py"))
if "apb-formal" in args.targets:
    export_paths.update(("formal/v1_0/apb", "scripts/run_apb_formal.py"))
if "v1-formal" in args.targets:
    export_paths.update(("formal/v1_0", "scripts/run_v1_formal.py", "scripts/run_apb_formal.py",
                         "scripts/run_fifo_formal.py", "scripts/cdc_check.py", "scripts/clk_check.py"))
if "apb-uart-v1" in args.targets:
    export_paths.add("scripts/cdc_coverage_summary.py")
export_paths = sorted(export_paths)
output = args.output.resolve() / sha / uuid.uuid4().hex[:12]
output.mkdir(parents=True, exist_ok=False)
remote = "/tmp/apb-uart-check-" + uuid.uuid4().hex
orb = ["orb", "-m", args.machine, "bash", "-lc"]

def guest(command, data=None, timeout=None):
    return subprocess.run([*orb, command], input=data, capture_output=True,
                          timeout=timeout or args.timeout)

results = {"commit": sha, "machine": args.machine, "guest_dir": remote,
           "export_paths": export_paths, "targets": {}}
exit_code = 0
try:
    probe = guest("true", timeout=15)
    if probe.returncode:
        raise RuntimeError(probe.stderr.decode(errors="replace"))
    archive = git("archive", "--format=tar", sha, *export_paths)
    results["source_archive_sha256"] = hashlib.sha256(archive).hexdigest()
    unpack = guest(f"mkdir -p {remote} && tar -xf - -C {remote}", archive, 60)
    if unpack.returncode:
        raise RuntimeError(unpack.stderr.decode(errors="replace"))
    for target in dict.fromkeys(args.targets):
        command = (f"cd {remote} && export PATH=/opt/eda/bin:$PATH "
                   f"UVM_HOME=/opt/eda/share/uvm-verilator && "
                   f"gmake {target} COMMIT={sha}")
        try:
            run = guest(command)
            (output / f"{target}.log").write_bytes(run.stdout + run.stderr)
            results["targets"][target] = run.returncode
            if run.returncode:
                exit_code = 1
                break
        except subprocess.TimeoutExpired as exc:
            (output / f"{target}.log").write_bytes((exc.stdout or b"") + (exc.stderr or b""))
            results["targets"][target] = "timeout"
            exit_code = 1
            break
except (OSError, RuntimeError, subprocess.TimeoutExpired) as exc:
    results["error"] = str(exc)
    exit_code = 1
finally:
    try:
        bundle = guest(fr"cd {remote} && if [ -d build ]; then find build -type f \( -path 'build/reports/*' -o -path 'build/uvm_apb/*.log' -o -path 'build/apb_uart_v1/*/coverage.dat' -o -path 'build/formal/fifo_order/*/status' -o -path 'build/formal/fifo_order/*/logfile.txt' -o -path 'build/formal/fifo_order/*/engine_0/*.vcd' -o -path 'build/formal/apb_transfer/*/status' -o -path 'build/formal/apb_transfer/*/logfile.txt' -o -path 'build/formal/apb_transfer/*/engine_0/*.vcd' \) -print0 | tar --null -T - -cf -; else tar -cf - --files-from /dev/null; fi", timeout=30)
        if bundle.returncode == 0:
            (output / "reports.tar").write_bytes(bundle.stdout)
        else:
            results["artifact_error"] = bundle.stderr.decode(errors="replace")
            exit_code = 1
    except (OSError, subprocess.TimeoutExpired) as exc:
        results["artifact_error"] = str(exc)
        exit_code = 1
    (output / "run.json").write_text(json.dumps(results, indent=2) + "\n")
    # Paths are relative to the manifest directory so bundles can be moved.
    files = sorted(p for p in output.iterdir() if p.is_file() and p.name != "SHA256SUMS")
    (output / "SHA256SUMS").write_text("".join(
        f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in files))
print(output)
raise SystemExit(exit_code)
