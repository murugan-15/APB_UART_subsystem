#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Validate the six owner-provided Basys 3 captures against the exact bitstream bytes."""
from hashlib import sha256
from pathlib import Path
import subprocess
import sys

BASE = "5b1b2a4f8365b33332fdae4861afe548480ccfb1"
BIT_SHA = "93c4fc20ead1ffb7f374db94058eea590e506868aaaa1f19ac60380ce9086862"
RATES = (9600, 19200, 38400, 57600, 115200, 230400)
EXPECTED = bytes.fromhex("55 a6 3c 5a")
IDENTITY = Path("build/openxc7_gate10/identity.txt")
BIT = Path("build/openxc7_gate10/basys3_uart.bit")
CAPTURE_DIR = Path("build/reports/bringup")
OUT = Path("build/reports/board.txt")


def main():
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    changed = subprocess.check_output(
        ["git", "diff", "--name-only", BASE, head, "--", "rtl/", "rdl/gen/", "scripts/openxc7/run_v1_0.sh"],
        text=True,
    ).splitlines()
    if changed:
        raise SystemExit("board evidence: hardware build inputs changed since captured artifact: " + ", ".join(changed))
    identity = dict(line.split("=", 1) for line in IDENTITY.read_text().splitlines() if "=" in line)
    if identity.get("source_sha") not in (BASE, head):
        raise SystemExit("board evidence: bitstream identity is neither this source nor the verified hardware-equivalent base")
    if identity.get("part") != "xc7a35tcpg236-1" or identity.get("top") != "basys3_uart":
        raise SystemExit("board evidence: wrong bitstream target")
    if identity.get("xdc_sha") != sha256(Path("rtl/board/basys3_uart.xdc").read_bytes()).hexdigest():
        raise SystemExit("board evidence: XDC digest changed")
    if identity.get("script_sha") != sha256(Path("scripts/openxc7/run_v1_0.sh").read_bytes()).hexdigest():
        raise SystemExit("board evidence: openXC7 build script digest changed")
    bit_sha = sha256(BIT.read_bytes()).hexdigest()
    if bit_sha != BIT_SHA:
        raise SystemExit(f"board evidence: bitstream SHA256 {bit_sha}, expected the captured artifact {BIT_SHA}")

    rows = []
    for rate in RATES:
        path = CAPTURE_DIR / f"{rate}.bin"
        data = path.read_bytes()
        digest = sha256(data).hexdigest()
        if data != EXPECTED:
            raise SystemExit(f"board evidence: {rate} capture has {data.hex(' ')}, expected 55 a6 3c 5a")
        rows.append((rate, digest))

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with OUT.open("w") as f:
        f.write("# command: python3 scripts/board_capture_report.py\n")
        f.write(f"# commit: {head}\n")
        f.write(f"# bitstream: {BIT}; sha256={bit_sha}; target={identity['part']}; top={identity['top']}\n")
        f.write(f"# build identity source: {identity['source_sha']}\n")
        f.write("# source equivalence: RTL, generated RDL package and openXC7 build script unchanged since artifact source\n")
        f.write("# capture contract: startup 55 followed by ordered echo a6 3c 5a\n")
        f.write("# evidence: board REQ-FUNC-015, REQ-FUNC-016, REQ-TIM-004\n")
        for rate, digest in rows:
            f.write(f"PASS {rate} baud bytes=55 a6 3c 5a sha256={digest}\n")
        f.write("# exit code 0; verdict PASS\n")
    print(f"board evidence: PASS ({len(rows)} rates; bitstream sha256 {bit_sha})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
