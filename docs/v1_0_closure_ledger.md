# APB UART v1.0 closure ledger

Window start: 2026-12-23 18:11:32 IST / 12:41:32 UTC
Deadline: 2026-12-26 18:11:32 IST / 12:41:32 UTC
Starting checkpoint: `889443fc8dd573cc1ab86fe29bf6e4e7e90e7cec`; initial status contained only the untracked `gate10_commit_8ec8337/` and `gate10_commit_c4b61e7/` evidence directories. Preserve both. Current source fix: `a86f0c4` (reset-qualified simulation assertions); final freeze awaits dependent gates.
Baseline: `codex/v10-recovery-20261218` at `2b970b2646ee3a57a3278ae266faab4fcffe9cc2`.
The historical 600-path identity is unresolved; this committed reconstruction is the qualification baseline.

| Requirement / gate | Class | Source SHA; command; result | Artifact / scope | Owner / next action |
|---|---|---|---|---|
| Source identity | required | `889443fc`; `git rev-parse HEAD`, `git status --porcelain=v1 -uall`: matched supplied SHA; only the two named untracked evidence directories | Live durable candidate; one later assertion-only fix at `a86f0c4` | Agent: freeze final source only after dependent gates |
| APB directed, REQ-ERR-007, REQ-TIM-001/002, REQ-FUNC-012 | required | `7f69f6b` input-compatible with `889443fc`; `gmake sim TEST=apb_uart SEED=1 PLUSARGS=+stop_row=any`: PASS, 16,018,456 checks; now historical after `a86f0c4` | `build/reports/sim_apb_uart.txt`, SHA256 `a9bb8ed1f34d048ca3e72973266deddb9ec2beebcbd9fd0505681b7da9821c01`; directed D4/D16 and D256-lite scope | Agent: repeat in final cut |
| Integrated APB UART, REQ-IF-005/007, REQ-ERR-008/009, REQ-TIM-002, CDC-CTRL/BAUD | required | `7f69f6b` input-compatible with `889443fc`; `gmake apb-uart-v1`: PASS 3/3 clock cases, 35/45 generic SVA counters, 15/15 top requirement-linked; now historical after `a86f0c4` | `build/reports/apb_uart_v1.txt`, SHA256 `e0ad16e5c5809da9c2b012f400baac68a54b9d3a655cd208bebff0de2293cdc8`; raw coverage files checked below | Agent: repeat in final cut; retain explicit ten-miss disposition |
| Timeout restart, REQ-TIM-002 / D-116 | required | `393b687` input-compatible with `889443fc`; `gmake tmo-cdc`: PASS, 3 distinct restarts, explicit overflow, `tmo_cdc_drop_event` caught | `build/reports/tmo_cdc.txt`, SHA256 `4f35858ccd6e0ef56f34fc70261a311c7dd5c4bf0db9c9acb617b1ad8599d413`; primitive scope only | Agent: do not count primitive hit as integrated hit |
| Docs, license, named plants, structural CDC, resource, full cut | required | `889443fc`; `scripts/project_make.sh cut CUT=v1.0` in pristine exact-SHA clone: docs, license, lint, elab and `depth_any`, CDC, resource and plant, four primitive/integrated targets PASS; outer exit 2 at UVM setup before compilation | `/private/tmp/apb_uart_v10_cut_889443f_20261225.log`, SHA256 `0ad22af6f37a152ae6bdc3681f5c044133f85491ff51cd893f602e980cd7147b`; partial cut only | Agent: use pinned guest UVM, then rerun complete cut; remaining directed/mutant gates in progress |
| FIFO formal | required | `889443fc` input; `PATH=<OSS CAD Suite 2026-12-21>/bin:$PATH gmake fifo-formal`: prove PASS, cover PASS, named plant failed as intended | `build/reports/fifo_formal.txt`, SHA256 `9c4c7419ca19de6c5f102f5f2ed500f98317749a0053eb29c25a656e3b8d0482`; explicit clock assumptions, FIFO order scope | Agent: retain named proof limits; no top-level CDC proof claim |
| Icarus RX shard / assertion reset | required | `889443fc`; `JOBS=2 gmake sim-sweep` reached `ERROR` at `rtl/apb_uart.sv:168-170` at 5 ns; stopped. `a86f0c4`; vector export PASS, `gmake sim TEST=apb_uart_rx SEED=1 SIM=icarus SHARD=1/4 WAVE=0`: PASS 22,796,691 checks, no assertion errors | Focused report `build/reports/sim_apb_uart_rx_s1_icarus.txt`, SHA256 `a00d59622e8c9a4296f16ec505864bec86e678d68c530f579aa688d3b5f10d07`; one shard only | Agent: run remaining directed and named mutant gates at final SHA |
| Pinned UVM | unresolved | `77e8ee7` guest PASS at historical source; RTL changed since then. `889443fc` host cut stopped at missing host kit. Guest has Verilator 5.050 and pinned UVM kit; first owner wrapper export timed out before compile because full Git archive exceeded 3.2 GB `/tmp` | Hashed failure `outputs/v10_guest_evidence/889443fc*/e25037116190/run.json`; `targets` empty; wrapper-created guest scratch removed | Agent: use bounded committed-input export and rerun at final SHA |
| Gate 10 physical qualification / REQ-NF-003 | approved exclusion; requirement open | 24 Dec owner approved D-003/D-035 Tier 1/2 limited release. `889443fc`; `scripts/openxc7/run_v1_0.sh`: generated exact-device bitstream; reported indicative 112.25 MHz and no hold fix | `build/openxc7_gate10_889443f/`, SHA256SUMS all nine files verified; bitstream SHA256 `c50eb4d19f0ae661809823e45b76dfa30a49a7e8686e626a2b1f541fe08fb35c`; uses xc7a50t delays, no target-valid unconstrained/DRC | Agent: regenerate from final SHA; owner: review explicit limitation |
| Basys 3 functional capture | unresolved | JTAG detect `0x362d093` only; no source-bound final bitstream programming/capture | `docs/v1_0_evidence/hardware_capture_procedure_20261224.md`; no board result | Owner: artifact-specific SRAM-only approval and capture |
| Hosted workflow and publication | required | `889443fc`; configured `origin` is local, `gh` unavailable; no final-SHA hosted result or publication approval | `.github/workflows/full.yml`; not run | Owner confirmed they will push and dispatch the final reviewed SHA; await local gates, evidence review, and publication decision |

The prior checkpoints below are historical. This table controls current credit; documentation-only commits do not change the frozen verification inputs.

### Integrated SVA counter map at `7f69f6b`

Raw `coverage.dat` SHA256: `p5_u3_x1` `8e49729c109763b3eb2fd937878517c8aa1fc58be15479ba27e3b1f768e67e07`; `p5_u7_x2` `15c4a132ac25418076e4bdb926c2b4b3bfa1c76b8ca7980eb3efa8d8cbafb89e`; `p7_u8_x3` `f3e427752f74ba23540a6ffa46f791d9fa1f6955b8829b66f5ec78bdb1f52a70`.

| Predicate (source) | Requirement / scope | Hits / opportunities | Disposition |
|---|---|---:|---|
| Top TX full write, RX full completion, framing error, BAUD request busy, timeout backlog (`rtl/apb_uart.sv:176-187`) | REQ-IF-007, REQ-ERR-008/009, REQ-ERR-013, REQ-FUNC-004/006, REQ-TIM-002 | 15/15 | Requirement-linked integration hits; checkers provide the verdict |
| TX/RX D4 FIFO full and wrap (`rtl/uart_async_fifo.sv:211-212`) | REQ-IF-005/006/007, FIFO instance scope | 12/12 | Both instantiated D4 FIFOs hit; no claim for other depths |
| `u_*` W1 FIFO full and wrap (`rtl/uart_async_fifo.sv:211-212`) | Generic generated event/timeout FIFO aggregate; `u_*` is not a literal instantiated hierarchy | 0/6 | Collapsed wildcard counter; no per-instance coverage claim |
| CTRL and BAUD mailbox pending update (`rtl/uart_cfg_cdc.sv:168`) | CDC-CTRL/BAUD, REQ-FUNC-004/006/012 | 6/6 | Both instantiated mailboxes hit |
| Timeout queued restart (`rtl/uart_tmo_restart_cdc.sv:86`) | REQ-TIM-002, D-116 | 2/3 | One integrated clock case open; dedicated primitive restart delivery PASS is separate |
| Timeout full plus read (`rtl/uart_tmo_restart_cdc.sv:88`) | REQ-TIM-002, D-116 finite overflow | 0/3 | Intentionally absent from no-overflow integrated traffic; dedicated primitive overflow PASS is separate |

## Tool-path checkpoint

- Host: macOS ARM64; Verilator 5.050 and Yosys 0.69 available; `nextpnr-xilinx` absent.
- Owner ordinary-terminal JTAG evidence (23 Dec 2026): `openFPGALoader -b basys3 --detect` succeeded at 6.00 MHz; index 0, IDCODE `0x362d093`, manufacturer Xilinx, family Artix A7 35T, model `xc7a35`, IR length 6. This is detection only; no programming or UART capture occurred. The agent-runtime FTDI failure is an environment limitation and is not retried while this path remains available.
- Guest probe: `orbctl list` failed in agent runtime while starting OrbStack due to daemon log rename permission/transport failure. This is not a verification verdict. The pinned guest path remains `/opt/eda/bin` with UVM under `/opt/eda/share/uvm-verilator`, pending one evidence-based retry.

## Gate 10 host feasibility — 23 Dec 2026

- Target confirmed from owner JTAG evidence and the Basys 3 board inventory: AMD-Xilinx Artix-7 `xc7a35tcpg236-1` (package CPG236, speed grade -1). The IDCODE alone identifies the family only; the board marking and exact-part chip database bind the implementation target.
- Host is macOS ARM64, so it is not a supported x86-64 Vivado host. The official openXC7 2026-12-21 darwin-arm64 package and matching OSS CAD Suite are now installed under the durable notes tool directory and their archive hashes are recorded in `docs/v1_0_evidence/uvm_12abe9b/`; this is an open-flow preflight, not Vivado timing evidence.
- A bounded native openXC7 attempt from source SHA `50fafb9` used the exact `xc7a35tcpg236-1` device and reviewed `rtl/board/basys3_uart.xdc`. Synthesis passed; placement/route failed the 100 MHz setup target with maximum frequency 91.14 MHz. The tool also reports an xc7a50t delay matrix, so this is diagnostic open-flow evidence and not target timing closure. Logs, JSON, FASM and hashes are in `docs/v1_0_evidence/gate10_50fafb9/`. No bitstream or board programming is credited.
- Source SHA `0ab71b1` adds an explicit Setup/Access APB board master and a focused board simulation. The test passes protocol sequencing and no-duplicate-access checks (`setup=1402880`, `access=1402879`), but its external UART frame helper captured `00/00`; no echoed-byte closure is claimed. Evidence is a local development result pending a corrected UART stimulus/decoder and final source rerun.
- Repository workflows use public `ubuntu-24.04` runners for software checks, but the existing EDA action explicitly bootstraps `/opt/eda` with `SKIP_OPENXC7=1` and contains no Vivado implementation job. GitHub API/CLI access was unavailable in this runtime, so runner entitlement and actual free capacity were not claimed.
- Host filesystem reports 281 GiB available, but this does not establish an authorized Vivado installer or supported execution host. No installer was downloaded and no billable compute was started.
- Two source-bound checks (`make cdc-check`, `make apb-uart-v1`) did not execute because the recovery worktree's ignored `build/` path cannot be opened by the agent runtime; both stopped before command execution. This is an environment failure, not a verification verdict. Do not count these as PASS or FAIL.

Owner access request: provide one of (a) an authorized x86-64 Linux host with Vivado ML Standard 2025.2 and Artix-7 device support already installed, (b) the authorized AMD 2025.2 installer/download entitlement plus a supported host, or (c) an approved hosted runner/remote host where the owner can execute the prepared batch. Without one, valid xc7a35t Vivado timing and implementation evidence cannot be produced.

## Completed batch — dependency and host documentation execution

- `requirements-tools.txt` already declares `systemrdl-compiler==1.33.0`.
- `scripts/project_make.sh` now prints the selected interpreter and rejects a missing or wrong SystemRDL compiler version before invoking Make.
- Existing pinned environment: `/Users/ramasubbubalamurugan/Documents/Codex/2026-12-16/apb-uart-v0-5-cloud-to/.apb-docs-env`.
- `APB_PYTHON_ENV=<above> scripts/project_make.sh check-docs`: PASS; self-test 50/50, docs 117 decisions/30 probes/23 rules, RDL 8 registers/38 fields/54 constants, cut-check 40/40, cut-gaps 6/6. Commit `80ba0d75f5e03534427fdd62e2f765704f200c3b`; runtime was under one minute.

## First release blocker

Gate 10 has owner-confirmed board connectivity and a usable native openXC7 implementation flow, but the installed package selects an unmeasured `xc7a50t` delay model for the exact `xc7a35t` target and lacks target-valid unconstrained/DRC evidence. Software verification continues independently; no route result is credited as closure and no flash operation is authorized by this ledger.

## Current Gate 10 checkpoint — 24 Dec 2026 18:12:49 IST

- Exact source `41c61cfcf1065f3e22550ec53fc1ea63ce3bd42c` is clean. The native `darwin-arm64` openXC7 package passed the exact-device database integrity test for `xc7a35tcpg236-1`; one source-bound implementation attempt synthesized, placed, routed, converted FASM/frames, and generated a bitstream.
- The route reports setup `112.25 MHz` at the 100 MHz target and `Hold-fix: no hold violations to fix`. It also states `clock-tree: no clock delays measured for xc7a50t` and `bram-place: no clock delays measured for xc7a50t`. Therefore the result is diagnostic only, not target-valid REQ-NF-003 closure. The route has no independent unconstrained-path count and no Vivado-equivalent DRC report.
- The reviewed Vivado Tcl defect was repaired in the smallest script-only change: unsupported `get_timing_paths -quiet -unconstrained` was replaced by `report_timing -report_unconstrained -return_string`. No Vivado run was attempted.
- Current focused board simulation is `BOARD_PASS setup=12 access=12 captured=55/a6`; the named echo plant is detected. This is functional simulation evidence and does not prove timing closure.
- Gate 10 is OPEN. Do not run the final clean cut or hosted workflows until the mandatory Gate 10 disposition is decided and the final source is frozen. Do not claim v1.0 completion at the deadline if this obligation remains open.
