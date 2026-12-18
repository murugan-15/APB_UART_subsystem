#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Source-bound structural check for the approved APB/UART CDC topology."""
import argparse
import glob
import os
import sys

from clk_check import LATCHES, netlist


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl", default="rtl")
    ap.add_argument("--top", default="apb_uart")
    ap.add_argument("files", nargs="*")
    args = ap.parse_args()
    files = args.files or ["rdl/gen/uart_regs_pkg.sv"] + sorted(glob.glob(os.path.join(args.rtl, "*.sv")))
    mod = netlist(files, args.top)

    clock_bits = {port: mod["ports"][port]["bits"][0] for port in ("pclk", "clk_uart")
                  if port in mod["ports"] and len(mod["ports"][port]["bits"]) == 1}
    if set(clock_bits) != {"pclk", "clk_uart"}:
        print("FAIL: apb_uart must expose one-bit pclk and clk_uart ports")
        return 1

    q_bits, q_clock, clock_counts, violations = set(), {}, {b: 0 for b in clock_bits.values()}, []
    for name, cell in mod["cells"].items():
        typ = cell["type"]
        if typ in LATCHES:
            violations.append(f"{name} is a latch ({typ})")
        if typ not in {"$dff", "$adff", "$dffe", "$adffe"}:
            continue
        q_bits.update(bit for bit in cell["connections"].get("Q", []) if isinstance(bit, int))
        clocks = cell["connections"].get("CLK", [])
        if len(clocks) != 1 or clocks[0] not in clock_counts:
            violations.append(f"{name} has a clock outside pclk/clk_uart: {clocks}")
        else:
            clock_counts[clocks[0]] += 1
            for bit in cell["connections"].get("Q", []):
                if isinstance(bit, int):
                    q_clock[bit] = clocks[0]
    if not q_bits:
        violations.append("no sequential cells found")

    # The names are the CDC contract: two reset synchronizers, four active
    # level/pin synchronizers, two bundled-data mailboxes, seven async FIFOs (TX, RX,
    # timeout restart and four UART event classes). Every first/second stage
    # below must remain a real flop after elaboration and optimization.
    required = {}
    for inst in ("u_ctrl_cdc", "u_baud_cdc"):
        required.update({f"{inst}.{stage}": "clk_uart" for stage in ("req_meta_sync_q", "req_sync_sync_q")})
        required.update({f"{inst}.{stage}": "pclk" for stage in ("ack_meta_sync_q", "ack_sync_sync_q")})
    fifo_domains = {"u_tx_fifo": ("pclk", "clk_uart"), "u_rx_fifo": ("clk_uart", "pclk"),
                    "u_tmo_restart_cdc.u_read_events": ("pclk", "clk_uart")}
    fifo_domains.update({f"u_evt_{kind}.u_event_fifo": ("clk_uart", "pclk")
                         for kind in ("ovr", "fe", "pe", "done")})
    for inst, (wclk, rclk) in fifo_domains.items():
        required.update({f"{inst}.rgray_wmeta_q": wclk, f"{inst}.rgray_wsync_q": wclk,
                         f"{inst}.wgray_rmeta_q": rclk, f"{inst}.wgray_rsync_q": rclk})

    netnames = mod.get("netnames", {})
    for path, domain in required.items():
        net = netnames.get(path)
        if net is None:
            violations.append(f"required CDC stage {path} is missing")
        elif not net.get("bits") or any(bit not in q_bits for bit in net["bits"] if isinstance(bit, int)):
            violations.append(f"required CDC stage {path} is not driven by a flop Q")
        elif any(q_clock.get(bit) != clock_bits[domain] for bit in net["bits"] if isinstance(bit, int)):
            violations.append(f"required CDC stage {path} is not clocked by {domain}")

    # Yosys aliases second-stage outputs to their instance output or consuming
    # reset pin, so count the source-attributed flops within each instance.
    domain_instances = [("u_pclk_reset", "uart_rst_sync.sv", "pclk"),
                        ("u_uart_reset", "uart_rst_sync.sv", "clk_uart"),
                        ("u_rx_pin_sync", "uart_sync2.sv", "clk_uart"),
                        ("u_rx_full_status_sync", "uart_sync2.sv", "pclk"),
                        ("u_tx_idle_sync", "uart_sync2.sv", "pclk"),
                        ("u_rx_tmo_sync", "uart_sync2.sv", "pclk")]
    for inst, source, domain in domain_instances:
        cells = [(name, cell) for name, cell in mod["cells"].items()
                 if inst in name and source in cell.get("attributes", {}).get("src", "")
                 and cell["type"] in {"$dff", "$adff", "$dffe", "$adffe"}]
        count = len(cells)
        if count != 2:
            violations.append(f"{inst} must retain two {source} flops, found {count}")
        if any(cell["connections"].get("CLK") != [clock_bits[domain]] for _name, cell in cells):
            violations.append(f"{inst} stages must be clocked by {domain}")

    for bit, count in clock_counts.items():
        if count == 0:
            violations.append(f"no sequential cells are clocked by {next(p for p, b in clock_bits.items() if b == bit)}")
        else:
            port = next(p for p, b in clock_bits.items() if b == bit)
            print(f"clock {port}: {count} sequential clock pins")
    if violations:
        for item in violations:
            print(f"FAIL: {item}")
        return 1
    print(f"cdc_check: {args.top}: {len(required)} required CDC stages are flops in their owning domains; 0 violation(s)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
