#!/usr/bin/env python3
"""Capture the Basys 3 startup byte and an ordered three-byte UART echo burst."""

# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan

import argparse
import hashlib
import os
from pathlib import Path
import select
import termios
import time

TX_BURST = b"\xa6\x3c\x5a"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("port", help="macOS USB-UART device, such as /dev/cu.usbserial-...")
    parser.add_argument("baud", type=int, choices=(9600, 19200, 38400, 57600, 115200, 230400))
    parser.add_argument("output", type=Path, help="raw capture output file")
    args = parser.parse_args()

    speed = getattr(termios, f"B{args.baud}", None)
    if speed is None:
        parser.error(f"this macOS termios build does not support {args.baud} baud")

    fd = os.open(args.port, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    data = bytearray()
    try:
        attrs = termios.tcgetattr(fd)
        attrs[0] = 0
        attrs[1] = 0
        attrs[2] = termios.CS8 | termios.CREAD | termios.CLOCAL
        attrs[3] = 0
        attrs[4] = speed
        attrs[5] = speed
        attrs[6][termios.VMIN] = 0
        attrs[6][termios.VTIME] = 0
        termios.tcsetattr(fd, termios.TCSANOW, attrs)
        termios.tcflush(fd, termios.TCIOFLUSH)
        input("Set the matching SW[2:0] code, press/release center button, then press Enter to capture and send the 3-byte burst... ")
        started = time.monotonic()
        sent = False
        while time.monotonic() - started < 5.0:
            if not sent and time.monotonic() - started >= 0.25:
                pending = memoryview(TX_BURST)
                while pending:
                    try:
                        written = os.write(fd, pending)
                        pending = pending[written:]
                    except BlockingIOError:
                        select.select([], [fd], [], 0.1)
                sent = True
            ready, _, _ = select.select([fd], [], [], 0.1)
            if ready:
                try:
                    data.extend(os.read(fd, 256))
                except BlockingIOError:
                    pass
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(data)
    finally:
        os.close(fd)

    print(f"PORT={args.port}")
    print(f"BAUD={args.baud} 8N1; TX_SENT={TX_BURST.hex(' ')}")
    print("RX_BYTES=" + data.hex(" "))
    print(f"CAPTURE={args.output}")
    print(f"SHA256={hashlib.sha256(data).hexdigest()}")
    startup = data.find(b"\x55")
    burst = data.find(TX_BURST, startup + 1) if startup >= 0 else -1
    ok = startup >= 0 and burst >= 0
    print(
        "CAPTURE_PASS=0x55 startup and ordered 0xA6 0x3C 0x5A echo burst observed"
        if ok else "CAPTURE_INCOMPLETE"
    )
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
