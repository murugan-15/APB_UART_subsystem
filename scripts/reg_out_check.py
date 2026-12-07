#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Registered-output check (M134-04): each output a decision says is registered must be driven, bit for bit, by the
Q output of a flip-flop cell, after Yosys `proc; opt_clean` (no logic between the flop and the port). A simulation
cannot see the difference: a decoded output and its flop agree at every sampling point.

Usage: reg_out_check.py [--rtl DIR]   (default rtl/). Prints one line per output; exits 1 if any is not a flop's Q.
"""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

# (module, output port, the decision that makes it registered)
REGISTERED = [
    ("uart_transmitter", "tx", "D-085: uart_tx registered"),
]


def drivers(rtl: Path, module: str, port: str) -> list[str]:
    """Cell type and port driving each bit of `port`, e.g. ['$adff.Q']."""
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "n.json"
        cmd = f"read_verilog -sv {rtl / (module + '.sv')}; hierarchy -top {module}; proc; opt_clean; write_json {out}"
        subprocess.run(["yosys", "-q", "-p", cmd], check=True)
        mod = json.loads(out.read_text())["modules"][module]
    bits = mod["ports"][port]["bits"]
    found = {b: [] for b in bits}
    for cell in mod["cells"].values():
        for pname, conn in cell["connections"].items():
            if cell.get("port_directions", {}).get(pname) != "output":
                continue
            for b in conn:
                if b in found:
                    found[b].append(f"{cell['type']}.{pname}")
    return [",".join(found[b]) or "none" for b in bits]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl", default="rtl")
    rtl = Path(ap.parse_args().rtl)
    rc = 0
    for module, port, why in REGISTERED:
        d = drivers(rtl, module, port)
        ok = all(x.endswith(".Q") and "dff" in x and "," not in x for x in d)
        print(f"{'pass' if ok else 'FAIL'}: {module}.{port} driven by {' '.join(d)} ({why})")
        rc |= 0 if ok else 1
    return rc


if __name__ == "__main__":
    sys.exit(main())
