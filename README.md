<!--
SPDX-License-Identifier: Apache-2.0
SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
-->
# APB UART Subsystem

AMBA APB3-controlled UART peripheral with independent APB and UART clock domains, transmit and receive FIFOs, programmable serial framing, interrupt reporting, and optional loopback. The v1.0 release is intended for integration and evaluation against the interface, register map, and release evidence linked below.

## Release

**Current release: [v1.0](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v1.0)**
Qualified source: [`2606523b7ce31e42e20778213fe47a4428c6264c`](https://github.com/murugan-15/APB_UART_subsystem/tree/2606523b7ce31e42e20778213fe47a4428c6264c).

The hosted [`full.yml` run](https://github.com/murugan-15/APB_UART_subsystem/actions/runs/52580720567) passed the v1.0 release cut: 63 requirement rows, 128 of 130 method entries supported by evidence, and zero cut-check problems. The release includes the [evidence archive](https://github.com/murugan-15/APB_UART_subsystem/releases/download/v1.0/v1.0-cut-evidence-2606523.zip) (SHA-256 `5256fbb7249c02cd3ddbe238bd94669db3379f01c2f5a54623bd7f78e2b30fb5`). Two method entries are covered by approved, documented exclusions; see [`docs/cut_gaps.md`](docs/cut_gaps.md). The v1.0 release does not claim Vivado-qualified timing closure on the XC7A35T.

Earlier release artifacts are available for [v0.5](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v0.5) and [v0.1](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v0.1). The release notes are in [`CHANGELOG.md`](CHANGELOG.md).
The project's release-cut policy is recorded in decision D-003.

## Functional overview

- APB3 register interface with a 32-bit data path and configurable address width.
- Separate `pclk` and `clk_uart` domains, with asynchronous TX and RX FIFOs and documented clock-domain crossing mechanisms.
- Configurable power-of-two FIFO depth from 4 to 256 entries; default depth is 16.
- Programmable baud divisor, parity, stop-bit count, RX threshold, interrupt enables, sticky interrupt status, and loopback control.
- RX and TX status, error reporting, and interrupt output.
- Basys 3 functional bring-up captured at 9600, 19200, 38400, 57600, 115200, and 230400 baud.

The supported rates and their conditions are defined in [`docs/spec.md`](docs/spec.md). The register offsets, access behavior, reset values, and field definitions are in the generated [`register map`](docs/register_map.md), sourced from [`rdl/uart_regs.rdl`](rdl/uart_regs.rdl).

## Integration

The synthesizable top-level module is `apb_uart` in [`rtl/apb_uart.sv`](rtl/apb_uart.sv). Its interface includes:

| Group | Signals |
|---|---|
| Clocks and reset | `pclk`, `clk_uart`, `presetn` |
| APB3 | `psel`, `penable`, `pwrite`, `paddr`, `pwdata`, `prdata`, `pready`, `pslverr` |
| Serial and interrupt | `uart_rx`, `uart_tx`, `irq` |

`presetn` is the asynchronous active-low reset input; deassertion is synchronized in each clock domain. `pclk` clocks the APB/register domain. `clk_uart` clocks UART transmit, receive, and baud-generation logic. The v1.0 clock-domain and reset behavior, top-level parameters, and block structure are documented in [`docs/architecture.md`](docs/architecture.md).

## Verification and evidence

The v1.0 release cut combines directed simulation, assertions, formal checks, lint, elaboration, CDC and structural checks, mutation testing, synthesis/resource reports, board captures, and review records. The [release evidence archive](https://github.com/murugan-15/APB_UART_subsystem/releases/download/v1.0/v1.0-cut-evidence-2606523.zip) contains the source-bound reports and manifest. Evidence is associated with the qualified source SHA above; results from another checkout or commit should not be treated as equivalent without checking their recorded inputs and provenance.

The tool capability suite contains 30 small tests. Its pinned baseline is 59 PASS / 22 FAIL / 0 UNAVAIL over 81 checks; the known failures record tool limitations and are documented with the corresponding workarounds.

The approved release basis has two explicit limits:

- `REQ-NF-003`: open-flow timing results are indicative and do not establish target-valid Vivado timing closure for the XC7A35T. No Vivado result is claimed.
- `REQ-FUNC-002`: the documented same-interval RX FIFO read/push exception is excluded for v1.0 under decision D-114. The release evidence covers the defined cross-domain FIFO behavior and its overflow visibility; see [`docs/cut_gaps.md`](docs/cut_gaps.md).

## Build and checks

The pinned toolchain is documented in [`docs/conventions.md`](docs/conventions.md). On a supported Ubuntu 24.04 environment with the project tools installed, the common checks are:

```sh
make docs-env       # create or verify the pinned Python 3.12 documentation environment
make check-docs
make license
make lint
make elab
make sim-sweep
```

For a complete release qualification, use the documented release-cut target and its pinned environment. See [`docs/verification_plan.md`](docs/verification_plan.md) and [`docs/conventions.md`](docs/conventions.md) for target definitions, inputs, and evidence locations. These commands do not by themselves qualify a new source revision; release evidence must match the revision being evaluated.

## Repository map

| Path | Contents |
|---|---|
| [`rtl/`](rtl/) | Synthesizable RTL and board integration |
| [`rdl/`](rdl/) | Register description and generated integration artifacts |
| [`tb/`](tb/) | Directed tests, assertions, UVM sources, and mutation definitions |
| [`formal/`](formal/) | Formal harnesses and proof configurations |
| [`scripts/`](scripts/) | Build, checking, generation, and evidence utilities |
| [`docs/`](docs/) | Specification, architecture, register map, verification plan, decisions, and release status |
| [`release/`](release/) | Release manifests and report carriers |

## License

Licensed under Apache-2.0. See [`LICENSE`](LICENSE).
