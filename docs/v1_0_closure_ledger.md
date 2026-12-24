# APB UART v1.0 closure ledger

Window start: 2026-12-23 18:11:32 IST / 12:41:32 UTC
Deadline: 2026-12-26 18:11:32 IST / 12:41:32 UTC
Current candidate: `41c61cfcf1065f3e22550ec53fc1ea63ce3bd42c` (clean at checkpoint 2026-12-24 18:12:49 IST; 172722.692 seconds remain).
Baseline: `codex/v10-recovery-20261218` at `2b970b2646ee3a57a3278ae266faab4fcffe9cc2`.
The historical 600-path identity is unresolved; this committed reconstruction is the qualification baseline.

| Requirement / gate | Existing evidence and source binding | Next action | Acceptance criterion |
|---|---|---|---|
| Source identity and durable manifest | Candidate is clean at `41c61cfc`; checked bundle/archive/manifest/SHA are under `docs/v1_0_evidence/gate10_commit_c0b14f7/` | Freeze only after owner decision on open gates | Candidate SHA, inventory, byte digests and manifest verify from documented root |
| Integrated simulation / coverage | Existing source-bound 35/45 generic covers and focused timeout/overflow evidence retained; reconciliation in `docs/v1_0_evidence/software_reconciliation_20261224.md` preserves 15/15 requirement-linked covers, 36/45 generic scope, no-overflow versus intentional-overflow separation, and `u_*` elaboration misses | Preserve separate integrated/primitive scope and resolve remaining generic/UVM gaps | PASS reports, checker comparisons, and explicit primitive/integrated dispositions |
| UVM scenarios | Owner archive `outputs/v10_guest_evidence/77e8ee7ed983d54e389f8f25dda9db77810b30f8/9eed844433a6` hashes pass; exact source `77e8ee7`; clean loopback, invalid APB, reset, scoreboard, error-response, and reset-read plant verdicts are reviewed in `docs/v1_0_evidence/evidence_review_20261224.md` | Preserve exact input scope; broader randomized/full requirement coverage remains separate | Independent scoreboard PASS and attributable planted failures for the executed scenarios |
| CDC and formal | Module-level proofs/controls are historical leads; top-level obligations remain open | Inventory crossings and run source-compatible checks; inspect counterexamples | Named controls PASS, assumptions recorded, top-level obligations scoped; no physical claims from digital proofs |
| Resource budget | D-117 grouped mapped check is historical; old OI-14 limits remain unresolved | Verify candidate synthesis or obtain owner decision | Target/resource result is source-bound and accepted, with no silent budget change |
| Gate 10 timing and constraints | Owner approved the documented D-003/D-035 Tier 1/2 limitation on 24 Dec 2026. Exact-source native route reports 112.25 MHz at 100 MHz, but uses xc7a50t delay data and lacks target-valid unconstrained/DRC proof; 112.25 MHz is indicative only | Preserve the approved limitation and visibly retain full timing qualification as open | Limited release explicitly excludes target-qualified XC7A35T-1 setup/hold, complete unconstrained-path/DRC, and physical CDC/reset/bundled-data closure |
| Basys 3 capture | Detection evidence is `idcode 0x362d093`; exact reviewed bitstream is `ecb4b7d1...` bound to source `8e32e4b`; no programming or capture yet | Obtain artifact-specific approval for experimental SRAM-only capture, then bind final source/bitstream manifest and capture | Capture binds board, source SHA, bitstream hash, constraints, tools, procedure and UART output |
| Clean cut and hosted workflows | License correction committed as `a2cd2f1`; native `svlint 0.9.5` restored. Cut at frozen `ffa2f6b` passes REUSE, lint, and 102/102 legal plus 24/24 illegal elaboration values, then stops on the `depth_any` self-test binding defect. No hosted dispatch because configured origin is local and `gh` is unavailable. Details: `docs/v1_0_evidence/clean_cut_review_20261224.md` | Owner-reviewed harness correction or explicit disposition, then rerun affected cut; obtain authorized hosted dispatch path | All required jobs pass against identical final SHA; artifacts hashed and manifested |
| Sign-off and publication | Tier 1/2 scope approved 24 Dec 2026; no concrete bitstream-programming approval, evidence review, or publication authorization recorded | Obtain artifact-specific hardware approval and final evidence/publication authorization | Recorded owner sign-off; tag, source, reports and release assets identify one SHA |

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
