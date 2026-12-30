<!--
SPDX-License-Identifier: Apache-2.0
SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
-->
# APB UART subsystem

A UART peripheral with FIFOs, controlled over an AMBA APB3 bus, built in gated stages toward a
verified block that runs on a Basys 3 FPGA board.

**Status: v0.1, v0.5, and v1.0 are published.** The [v1.0 GitHub Release](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v1.0)
points to tested source SHA `2606523b7ce31e42e20778213fe47a4428c6264c`; its hosted full cut passed with 63 rows,
128/130 methods supported, and 0 problems. The release includes the cut reports and exact-source manifest.
The [v0.5 source tag](https://github.com/murugan-15/APB_UART_subsystem/tree/v0.5) points to
`997b7f672cf346445560dc1580f49c91a7038321`. Its [release](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v0.5)
includes the cut, hosted RTL, and hosted full evidence archives. The clean cut passed 59 requirement rows with
0 problems and current evidence for 112/126 method entries. The 260-report archive was committed separately
at `62883a35274020843862817a1e162133722514b3`; the release carries its cut evidence asset.
The tested source is [tag `v0.1`](https://github.com/murugan-15/APB_UART_subsystem/tree/v0.1) at
`f830fdafb378b7576ef980fffbab0a56916d51c4`. The [GitHub Release](https://github.com/murugan-15/APB_UART_subsystem/releases/tag/v0.1)
reports 59 requirement rows passed with 0 problems; 58/126 method entries had current evidence and 68 gaps were
documented. The [245-report archive](https://github.com/murugan-15/APB_UART_subsystem/tree/2b291a599210f982076fd4c2b58dfe7a4bc6fb38/release/v0.1)
is stamped with the tested source; a matching [v0.1 cut-evidence ZIP](https://github.com/murugan-15/APB_UART_subsystem/releases/download/v0.1/v0.1-cut-evidence-f830fda.zip)
is attached to the release. The hosted [v1.0 `full.yml` release cut](https://github.com/murugan-15/APB_UART_subsystem/actions/runs/52580720567)
passed on that SHA; its external-evidence preflight and `make cut CUT=v1.0` both passed. The v1.0 release archive is
[`v1.0-cut-evidence-2606523.zip`](https://github.com/murugan-15/APB_UART_subsystem/releases/download/v1.0/v1.0-cut-evidence-2606523.zip).
Its documented exclusions remain in [`docs/cut_gaps.md`](docs/cut_gaps.md). Current project state is in
[`docs/project_status.md`](docs/project_status.md).

## What exists today

| Piece | Where | What it gives |
|---|---|---|
| Pinned open-source toolchain | [`scripts/install_toolchain.sh`](scripts/install_toolchain.sh), [`requirements-tools.txt`](requirements-tools.txt) | The same tool versions on every machine: Verilator, Icarus Verilog, Yosys, SymbiYosys, Yices, Z3, and the tools for coverage reports, mutation coverage, equivalence, UVM, register generation and lint (versions in [`docs/conventions.md`](docs/conventions.md) §1.1) |
| Capability probes | [`tb/probes/`](tb/probes/README.md) | 30 small tests of what each tool can and cannot do. Most keep a run that must fail, so a tool that silently ignores a feature shows up |
| RTL, tests and mutants | [`rtl/`](rtl/), [`tb/tests/`](tb/tests/), [`tb/mutants/`](tb/mutants/) | The dual-clock block (APB3 register block, FIFOs, transmitter, receiver, baud generator, synchronizers); directed self-checking tests, on Verilator and, for the plain directed ones, on Icarus; and planted-bug mutants that a check must catch. Evidence is the stamped report each `make` target writes under `build/reports/`, not this table |
| Specification and plans | [`docs/spec.md`](docs/spec.md), [`docs/architecture.md`](docs/architecture.md), [`docs/register_map.md`](docs/register_map.md), [`docs/verification_plan.md`](docs/verification_plan.md) | The requirements (each with an ID and a way to verify it), the architecture, the register map generated from `rdl/uart_regs.rdl`, and the verification plan |
| Continuous integration | [`.github/workflows/`](.github/workflows/) | `checks` (documents, licenses, script lint), `rtl` (lint, elaboration, clock check, simulations and the mutant rows a change can affect) and `full` (by hand, weekly, release); D-111. A green run shows that these checks ran at that commit, not that a requirement is met (`docs/conventions.md` §8) |
| Context note | [`docs/context_note.md`](docs/context_note.md) | The Gate 1 deliverable: the facts about the block, each cited to a primary reference, the design choices and the open questions |
| Requirement checks and models | [`scripts/check_docs.py`](scripts/check_docs.py) (check 8), [`scripts/apb_slave_model.py`](scripts/apb_slave_model.py) | Every requirement must name its basis and a way to verify it (D-021, D-023); a cycle model of the decided APB behaviour, with planted bugs it must catch (D-024). The whole-block directed test replays the model's stimulus and compares the block's pins with it (D-094); the model alone is not evidence for a requirement |
| Conventions | [`docs/conventions.md`](docs/conventions.md) | Coding, testbench, assertion and formal rules, each backed by a probe or a bug-log entry |
| Decision log | [`docs/decisions.md`](docs/decisions.md) | One record per decision, with the alternatives that were rejected and why |
| Bug log | [`docs/bug_log.md`](docs/bug_log.md) | Real bugs only, each with its evidence and the check that now prevents it |
| Seed specification | [`docs/uart_spec_seed.md`](docs/uart_spec_seed.md) | The starting point for the requirements. Nothing in it is approved unless a decision names it; its open decisions were taken from D-025 onwards, and the requirements are in `docs/spec.md` (Gate 2 closed 2026-11-30, `docs/project_status.md`) |

## Reproduce it

On Ubuntu 24.04 with the pinned tools (the same targets on macOS have not been verified):

```sh
sudo make toolchain   # builds the pinned tools into /opt/eda (tens of minutes the first time; CI restores them from a cache afterwards)
make probe            # runs every probe and compares with tb/probes/expected.txt
make license          # every file carries SPDX license information
make check-docs       # the documents agree with each other and with the repository
make lint             # the three lint readers on rtl/, and their must-fail twins
make elab             # every legal and illegal DEPTH and ADDR_W
make clk-check        # every flop of apb_uart is on pclk, and no latch exists
make sim TEST=uart_fifo SEED=1 SIM=both   # one directed test, both simulators
make sim-sweep        # every test of tb/tests/ on both simulators
make mutants          # every row of tb/mutants/mutants.txt must give its expected outcome
```

Each target writes a stamped report to `build/reports/`; the targets are listed in `docs/conventions.md` §7.

`make probe` must end with `Probe results match baseline.` The baseline is
**59 PASS / 22 FAIL / 0 UNAVAIL** over 81 checks. Each FAIL is a known limitation of a tool, pinned
on purpose so that a tool update that changes it is noticed; the conventions say how the design
works around each one.

## Plan

The project advances through thirteen phases (0 to 12), from tool checks and requirements to FPGA bring-up and a design review,
and is released in three cuts (decision D-003):

| Cut | Adds | State |
|---|---|---|
| v0.1 | specification, architecture, RTL, directed self-checking tests, lint, resource report | published; see the linked source tag and release evidence above |
| v0.5 | constrained-random tests with logged seeds, assertions, coverage, CI | published; see the source tag, release, and report archive above |
| v1.0 | formal results, a UVM testbench on Verilator, FPGA bring-up evidence, design review | published at tested source `2606523`; see the release and attached cut evidence |

Two limits are known already and will be stated with the results: no free tool does CDC sign-off
(a written review and a structural script will stand in), and sign-off timing comes from Vivado, run
outside CI (first on the cloud host, else a rented x86 machine), so its reports will be committed rather than
regenerated in CI; with no Vivado host, v1.0 states its timing as indicative open-flow results (D-003, D-035).

## License

Apache-2.0. See [`LICENSE`](LICENSE).
