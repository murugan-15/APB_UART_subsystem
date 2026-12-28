# APB UART v1.0 closure ledger

Window start: 2026-12-23 18:11:32 IST / 12:41:32 UTC
Deadline: 2026-12-26 18:11:32 IST / 12:41:32 UTC
Starting checkpoint: `889443fc8dd573cc1ab86fe29bf6e4e7e90e7cec`; initial status contained only the untracked `gate10_commit_8ec8337/` and `gate10_commit_c4b61e7/` evidence directories. Both remain untouched. Current tested source: `4e8bbabd31760bddd19b3a208bc1a254082880a5`; final freeze awaits the complete exact-SHA cut.
Baseline: `codex/v10-recovery-20261218` at `2b970b2646ee3a57a3278ae266faab4fcffe9cc2`.
The historical 600-path identity is unresolved; this committed reconstruction is the qualification baseline.

| Requirement / gate | Class | Exact SHA; command; result | Artifact / scope | Owner / next action |
|---|---|---|---|---|
| Source identity | required | `4e8bbab`; `git rev-parse HEAD`, `git status --short`: matched; only two protected untracked directories | Durable candidate; pristine detached exact-SHA checkout `/private/tmp/apb_uart_v10_gate_4e8bbab_20261225` is clean | Agent: preserve both evidence directories; no further source edit without failed-gate evidence |
| Vector export and focused simulation | required | `199f10c`; vector export PASS; `gmake sim TEST=apb_uart SIM=verilator SEED=1 PLUSARGS=+stop_row=any WAVE=0`: PASS, 22/22 decoder runs | `build/reports/sim_apb_uart.txt`, SHA256 `c71056ba2ebfdc5247f86b3b1fec7fb083f6d77eb83346596b43aee9397f8484`; focused directed scope | Agent: complete cut in pristine checkout |
| Integrated APB UART / SVA, REQ-IF-005/007, REQ-ERR-008/009, REQ-TIM-002, CDC-CTRL/BAUD | required | `6d18499`; `scripts/project_make.sh cut CUT=v1.0`: integrated PASS, 35/45 generic counters, 15/15 top requirement-linked; later `199f10c` changes only testbench warning options | `/private/tmp/apb_uart_v10_cut_6d18499_20261225.log`, SHA256 `ddcae06730cba5794836320eedd059bb87ecb97b6e233fb0ae480850b7ca7e01`; ten misses mapped below | Agent: repeat at `199f10c`; do not credit primitive coverage as integrated hits |
| Timeout restart, REQ-TIM-002 / D-116 | required | `393b687` source-compatible primitive; `gmake tmo-cdc`: PASS, three restarts, overflow, drop-event plant caught | `build/reports/tmo_cdc.txt`, SHA256 `4f35858ccd6e0ef56f34fc70261a311c7dd5c4bf0db9c9acb617b1ad8599d413`; primitive only | Agent: retain separate from integrated coverage |
| Docs, license, lint, named plants, CDC, resource and full cut | required | `4e8bbab`; exact cut is running with pinned make/Python/UVM and `CXXFLAGS=-I/opt/homebrew/include LDFLAGS=-L/opt/homebrew/lib -llz4`. Prior `199f10c` run stopped only at missing `lz4.h`; explicit paths resolved that failure. | `/private/tmp/apb_uart_v10_cut_4e8bbab_20261225.log`; APB and RX targets have passed in the resumed loop; overall cut still open | Agent: collect final cut verdict; do not claim overall PASS until command exits 0 |
| FIFO formal | required | `889443fc` source-compatible FIFO inputs; `gmake fifo-formal`: prove and cover PASS, named plant caught | `build/reports/fifo_formal.txt`, SHA256 `9c4c7419ca19de6c5f102f5f2ed500f98317749a0053eb29c25a656e3b8d0482`; FIFO clock-assumption scope | Agent: retain scope; no top-level or physical CDC proof claim |
| Icarus RX shard / assertion reset | required | `a86f0c4` assertion guard; `gmake sim TEST=apb_uart_rx SEED=1 SIM=icarus SHARD=1/4 WAVE=0`: PASS, 22,796,691 checks | `build/reports/sim_apb_uart_rx_s1_icarus.txt`, SHA256 `a00d59622e8c9a4296f16ec505864bec86e678d68c530f579aa688d3b5f10d07`; one shard | Agent: finish other cut gates |
| Pinned UVM | required | `199f10c`; owner-terminal wrapper `uvm-apb`: PASS clean ordered loopback, error, reset and three named plants; Verilator 5.050, UVM 2020-3.2 | `outputs/v10_guest_evidence/199f10c*/b356c454a831/`; `SHA256SUMS` verified, `run.json` source archive SHA256 `bb007eeeb8f23193cb30d2b5ee012c47281e3b3ad022463282fe7b9bd93eb2b9` | Agent: retain exact source and artifact identity |
| Gate 10 physical / REQ-NF-003 | approved exclusion; requirement open | 24 Dec owner approved D-003/D-035 limited Tier 1/2 scope. `6d18499` openXC7 route and board sim passed; no `199f10c` bitstream yet | `build/openxc7_gate10_6d18499/`, bitstream SHA256 `e8746bc98d12723fb2b3ec9165492ebc127daf7897b84449fc5ccbe2cc31cecc`; xc7a50t delay model, no target-valid timing, hold, unconstrained-path, DRC, physical CDC/reset signoff | Agent: regenerate after final SHA; owner: review limits |
| Basys 3 release capture | unresolved | Diagnostic capture exists at older source; no final-SHA programming/capture | Historical evidence below is not release-bitstream evidence | Owner: artifact-specific approval and capture if required |
| Hosted workflow and publication | required | No final-SHA hosted result; configured `origin` is local | `.github/workflows/full.yml`; not run | Owner confirmed they will push and dispatch final reviewed SHA; evidence review and publication authorization pending |

The prior checkpoints below are historical. This table controls current credit; documentation-only commits do not change the frozen verification inputs.

### Stop handoff — 25 Dec 2026

The user requested progress be saved before stopping. Tested source is now `4e8bbabd31760bddd19b3a208bc1a254082880a5`; no complete exact-SHA cut, final archive, final bitstream, hosted result, owner evidence review or publication authorization is claimed. The pristine detached checkout at `/private/tmp/apb_uart_v10_gate_4e8bbab_20261225` is ready. The previous cut exposed two environment-only issues: missing Homebrew `lz4.h` and one known unused transmitter testbench signal. The first is resolved by explicit compiler/linker paths; the second is waived only for `uart_transmitter` in the committed Makefile change. The resumed cut is currently running with at most two concurrent builds. If it exits nonzero, record the first actionable failure and stop; if it passes, verify exact-SHA reports and hashes before regenerating release artifacts.

### Exact-SHA cut result — 25 Dec 2026

The resumed cut at `4e8bbab` passed docs/license/lint/elaboration, integrated SVA (35/45 generic, 15/15 top-linked), pinned UVM, and all directed Verilator/Icarus simulations. It exited `2` at `gmake mutants` with `MUTANTS FAIL`. Required rows include `MISSED` outcomes for FIFO push/pop/replay, `rx_fmt_live`, `fifo_tx_overwrite`, `regs_ovf_pop`, `fifo_pop_empty`, `fifo_rx_overwrite`, and reset-pointer mutants, plus `not-run` outcomes for required transmitter and register rows. The build logs show successful compilation for representative missed rows; the failure is activation/coverage evidence, not a compile failure. This remains an unresolved required gate; no v1.0 completion claim is allowed. Exact log: `/private/tmp/apb_uart_v10_cut_4e8bbab_20261225.log`, SHA256 `bea599785e50323182b2fc5a1c8fa03571b7524fdb9015b3e9d3c98d63154077`.

### Mutation blocker audit — candidate `ca593c8`

The bounded harness correction kept strict `--fuzz=0` by default and allowed fuzz 1 only for 11 named patches whose one-line context shifted; `stale_context` stayed strict. Clean APB control passed. Representative directed rows `tx_pop_any_phase`, `regs_clear_wins`, `fifo_push_full`, and `rx_fmt_live` all returned `caught`; `stale_context` returned the expected `not-run`.

Remaining top-level rows are grouped by demonstrated cause: `rst_rxptr` patch/SVA are misbound because the patch changes only `WIDTH==10` while APB top instances use 8-bit FIFOs; `fifo_push_full` replay compiles and runs but the replay does not exercise a full push without the compensating pop; `rx_fmt_live` patch/SVA replay runs with the existing format stimulus but produces no row failure. These are unresolved campaign binding or activation defects. No production RTL was changed, and no full campaign was repeated after the subset result.

The reset-pointer mutation definition was corrected in source `0f8c84c` to affect both `WIDTH==8` and `WIDTH==10`, preserving the directed FIFO target. Focused APB `M=rst_rxptr` then returned `MISSED` for both patch and SVA rows, proving the remaining issue is APB reset-replay activation/checker sensitivity. `fifo_push_full` and `rx_fmt_live` remain unresolved as recorded above. No v1.0 completion claim is allowed.

### Required mutant activation repair — 25 Dec 2026

This section supersedes the preceding mutation blocker audit. The repair started from candidate `0f8c84cd8c4796002ee5e65a12afc382a2a7458a` and ledger handoff `63292b8a5401508a1c4e8de0e2375257c6a10ded`. The changes are limited to mutation patches, mutant-row result classification and comments; production RTL is unchanged. Protected Gate 10 evidence directories remain untracked and untouched.

| Row | Binding and mutated source | Activation and expected detector | Clean control and targeted result |
|---|---|---|---|
| `rst_rxptr` | Patch SHA256 `4fb988279a653c9bf3018298bc3e1a49569b207495a126cc0651b7bdef5b1bbf`; applied source `build/mut/apb_uart_rst_rxptr/rtl/uart_async_fifo.sv` SHA256 `6c6245924cd0363211f3c9405a72d7d14f6eccdf70b0c48ab0bfa522324790e9`. The APB instance is `u_rx_fifo`, `WIDTH=10`; the patch sets its async write binary and Gray pointers to one on reset. | First post-reset STATUS read at `120000 ps`, D16: DUT `0x11`, reference `0x15`; `REQ-RST-001` detects nonempty/reset-pointer state. Patch and SVA mutant rows both `caught`. | Clean APB replay: PASS. Exact report `build/reports/sim_apb_uart.txt`, SHA256 `7737e9c1db9a4dea0db92560b085ec964b138169278b9d4906646e19077c4903`. |
| `fifo_push_full` | Patch SHA256 `078d680f95b564ad80da3e1fd9381aadbae7fcaafc2ce4158035e58b056ac72c`; it removes the full guard in `uart_fifo`, the async FIFO `push_act`, and the APB RX wrapper. Mutated APB source hashes: `rtl/uart_async_fifo.sv` `e39298f7b6ac7f456e13170e7523fca62e1ef2921dbbcf7d3f5e415ae26845f3`; `rtl/apb_uart.sv` `947a91e315161febc6edcf0368a39ca63f98502fd80c27f080e208a85b7ba14f`. | At `214965000 ps`, D4: recorded `wlevel=4 push=1 pop=0 full=1`; the unguarded write is followed by the depth invariant failure at `214975000 ps`. Named detector is `apb_uart.sv` assertion `rx_wlevel <= LVL_W'(DEPTH)`; classifier accepts only that exact invariant site. APB and standalone FIFO mutant rows both `caught`. | Clean APB replay PASS (`7737e9c1db9a4dea0db92560b085ec964b138169278b9d4906646e19077c4903`); clean `uart_fifo` PASS, 499446 checks, `build/reports/sim_uart_fifo.txt` SHA256 `b8c5c69094038f5fab5d8e21c2bd1cfe6dc44d82cfd8d6eed734dd651ef7488a`. |
| `rx_fmt_live` | Patch SHA256 `aed116ed08a2067f20dccd18021a9bd6a3be02c3049996576f81116eaf074f97`; receiver source SHA256 `0a3fdd164eacd2f9feef93df2ffcfd368c52ed3db1f49e9c93070bd1e1da96cc`, APB source SHA256 `475d68d2f92788d7aa9c00e40dc747c5619d9448bc0b3e2946e9a73707e9c48b`. The patch uses live parity in the receiver and connects its APB mutant input to PCLK `ctrl_p`, bypassing the normal idle-gated `parity_en_u` mailbox path. | Existing Run E `rx_field(0x3E,0x6D, 8N1 -> 8E1)` changes parity enable four bit times into the first RX frame. The altered live condition is exercised; `REQ-FUNC-012` fails at `706060000 ps` in D4, and its SVA twin at `706065000 ps`. APB patch/SVA and standalone receiver mutant rows all `caught`. | Clean APB replay PASS (`7737e9c1db9a4dea0db92560b085ec964b138169278b9d4906646e19077c4903`); clean receiver PASS, 3346115 checks, `build/reports/sim_uart_receiver.txt` SHA256 `e54d63dc4b8564b5c03f9ff1c443b0ab2a519069204f6a1ddc13aca095737902`. |

Targeted mutant reports (rerun under the current harness): reset patch `build/reports/sim_apb_uart_rst_rxptr.txt` SHA256 `ead0c3661d0cd23753305f129438973ca5ed99d49b7f9808339e4010a2bb779a`; reset SVA `sim_apb_uart_rst_rxptr_SVA_ONLY.txt` `15116204643d16a7db43b62e0813e4a3018ebeee2a834e9dcf79dda6aa26b263`; full APB `sim_apb_uart_fifo_push_full.txt` `743f1a48e9b8774e831d724567b571cb76f345e5dae0582c4308bc2f4b38b2d4`; format APB `sim_apb_uart_rx_fmt_live.txt` `a4cf6e903fd06cbdf82aa369996f1dbb083d13c3bb17cf3e1c47231fc2b87e38`; format SVA `sim_apb_uart_rx_fmt_live_SVA_ONLY.txt` `d72b9ce3c373820bb385eab94aa0b00039a1cdd493ea0c801919df216160315c`. The isolated standalone mutant rows also returned `caught`. The full campaign completed but the mutant gate remains failed as documented below. No v1.0 completion claim is made.

The one full campaign invocation on source `9d289cf65c9b9c521358b25919ba4a8c53264cba` was attempted with `JOBS=2 REUSE=0` and Verilator 5.050. It exited `2` because the filesystem ran out of space while writing row files 212–224 and the consolidated report; 184 row-result files were written, so this is an incomplete campaign and not a mutant verdict. Partial log SHA256: `9b3ccbbfffbea108ecabb2b86b37bef9d41aef9e1f8b7493f13733257092954d`; partial `build/reports/mutants.txt` SHA256: `cc46acf55a374587ea938ef47421d3103545a0e697e08653f846a28a2d06f2ed`. After preserving these reports, generated mutation compile directories under `build/sim/{apb_uart_*,uart_*}` and `build/mut/*` were removed, reclaiming about 16 GiB; normal clean-control reports and both Gate 10 evidence directories were preserved. The full campaign must be rerun once from adequate free space before the mutant gate can pass. The three target rows’ separate clean controls and mutant checks remain PASS as listed above; v1.0 remains open.

To keep the campaign within disk capacity, `scripts/mutant_row.sh` now supports opt-in `MUTANT_PRUNE=1`: after recording the row result and input hash, it removes only that row's generated Verilator and mutated-source directories. The harness SHA256 is `384f3094f5915b87a28c29b90d93ca1fa067a4d8c1c635ca6240b85aec987eb7`. All seven target mutant executions (three APB patch rows, two SVA twins, plus standalone FIFO and receiver rows) were rerun with pruning enabled and returned `caught`; clean control evidence above remains valid because the RTL and replay inputs did not change. Each row's report and input hash are retained. A fresh exact-SHA full campaign remains required; the storage-stopped campaign above is not credited.

### Full required mutant campaign — 26 Dec 2026

The complete campaign then ran on source `617af14c59b0deb2106f154da3e06fbdfbdfc0c3` with `MUTANT_PRUNE=1`, `JOBS=2`, `REUSE=0`, and Verilator 5.050. All 225 rows produced results and disk use stayed stable. The command exited `2` with `MUTANTS FAIL`: 144 `caught`, 16 `MISSED`, 5 `caught-other`, 6 expected `cover-only`, and 54 `not-run`. There are 68 outcomes different from their manifest expectation (16 MISSED, 3 caught-other where caught was expected, 49 not-run where caught was expected). The three repaired target groups all pass in this campaign: `rst_rxptr` patch/SVA, `fifo_push_full` APB and standalone, and `rx_fmt_live` APB patch/SVA and standalone receiver.

Full report `build/reports/mutants.txt` SHA256 `0e790f1bc27dca43128b743239925974c6bc64c24d978990dda2a178d3ed2374`; captured command log `/private/tmp/apb_uart_v10_mutants_617af14.log` SHA256 `48b717f40709485ae9dd0eb718e2d3db2f79e482dde79b031ae9f2bce2c4c3e8`. Remaining row failures span APB FIFO/replay, register and transmitter bindings/activation, and SVA twins; they are open and must be triaged before release. No dependent exact-SHA release gates or v1.0 completion claim are made.

```sh
PATH=/private/tmp/apb_uart_v10_makebin:$PATH APB_PYTHON_ENV=/Users/ramasubbubalamurugan/Documents/Codex/2026-12-16/apb-uart-v0-5-cloud-to/.apb-docs-env UVM_HOME=/private/tmp/apb_uart_uvm_2020_3_2/uvm-verilator JOBS=2 scripts/project_make.sh cut CUT=v1.0 > /private/tmp/apb_uart_v10_cut_199f10c_20261225.log 2>&1
```

The pinned make, Python environment and UVM kit were present at handoff. After a PASS, verify exact-SHA reports and hashes, regenerate Gate 10 limited-scope artifacts and release bundle from the final source, then obtain owner evidence review. The owner will push the final reviewed SHA and dispatch the hosted workflow. If any required gate remains open at the deadline, deliver an exact-SHA blocker handoff and do not claim v1.0 completion.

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

### Mutant campaign cause matrix and bounded repairs — 26 Dec 2026

Audit started from source `b0dc779dd7217cfd62959a15a04a7aa45a9f0458`; the 25 Dec full-campaign report had 68 unexpected row outcomes (16 `MISSED`, 3 `caught-other`, 49 `not-run`). No production RTL was changed. Protected Gate 10 evidence directories were not opened or modified.

| Outcome group | Classified cause | Repair / evidence | State |
|---|---|---|---|
| 49 `not-run` | Stale patch context: 36 register, 5 APB, 4 multi-hunk APB, 3 transmitter, 1 additional register hunk rejects. 18 patch names had exact surviving fault lines and were rebased with fuzz disabled; 11 names require semantic rebinding because their old fault sites no longer exist (`regs_load_now`, `regs_loop_ok`, `top_rx_store_corrupt`, `top_errbits_lost`, `regs_baud_now`, `top_done_early`, `top_full_early`, `regs_no_rxovr`, `regs_drop_sets_err`, `regs_no_err_flag`, `rx_tmo_drop`). | All 18 rebased patch files pass `patch --dry-run --fuzz=0`. Their affected row batch was run with GNU Make 4.4.1; the corrected-context rows were caught except two separately diagnosed cases below. | 18 patch bindings repaired; 11 semantic rebindings open. No full campaign rerun. |
| 14 APB FIFO `MISSED` rows | Shared wrong target: the patch changed `uart_fifo.sv`, while APB instantiates `uart_async_fifo.sv`; RX full acceptance also has a wrapper guard in `apb_uart.sv`. | Added corresponding async-FIFO fault bindings, plus the RX wrapper binding for `fifo_rx_overwrite`; all ten multi-file patches apply with fuzz disabled. `fifo_pop_empty` and `fifo_rdata_raw` APB patch rows were caught. | Partial. `fifo_empty_nolap` run was interrupted after the mutated replay ran for over four minutes without a verdict. Other APB FIFO twins remain unqualified. |
| `fifo_full_pop_drop` | Binding now reaches the APB RX acceptance wrapper, but the first variant tripped the FIFO depth assertion before the intended drain check; a narrower drop-at-full/read wrapper variant then failed under `REQ-ERR-008`, not `REQ-FUNC-002`. | Latest report `build/reports/sim_apb_uart_fifo_full_pop_drop.txt`, SHA256 `a58c30b0a781f5a5b6945a13ed08cf10d6e0233b6b18972663832b82ec34c6b0`: first mismatch at `603240000 ps`, `REQ-ERR-008`, so it is not credited as the expected detector. | Open; determine exact clean overlap acceptance and detector before another edit. |
| `regs_ovf_pop` patch/SVA | Patch applies but the APB replay does not activate the changed acceptance/pop condition. | No stimulus or checker change attempted. | Open activation gap. |
| 3 `caught-other` rows | `rx_odd_live` fails `REQ-ERR-012`; `tx_fmt_live` patch/SVA fail `REQ-FUNC-009`. These are wrong-detector classifications, not compilation failures. | Existing reports identify the first named checks; no row mapping was weakened. | Open; review mutant intent against requirement ownership and add/repair a named detector only if warranted. |
| `regs_baud_kept` | Rebased mutation widened BAUDDIV storage but caused width warnings in the new CDC divisor path before replay. | Mutant now slices the operational divisor to 16 bits while keeping the 32-bit write/readback fault. Targeted APB row: `caught`; report SHA256 `1bfa7daa328ebf356f4bf45004e00dc0a83a76281b988134eb1477066828389b`. | Targeted row passes; dependent campaign rows still require a clean rerun. |
| `rst_txlow` patch/SVA | Original patch changed internal `tx_q`, so patch was caught under `REQ-FUNC-008` and SVA missed; it did not mutate the `uart_tx` reset pin named by the row. | Mutant now changes `tx_pin_q` reset to 0. Targeted patch and SVA rows: both `caught`; report SHA256s `9134486585c47efcf91a1c2740ab70a31dca13d5e4000ab2273f5f16dafafba0` and `695f75f529f3b9561bacc59703d2a78e789df9266607001e1b9283432233004a`. | Targeted rows pass; dependent campaign rows still require a clean rerun. |

The per-row runner now accepts the parent GNU Make path (`MAKE`) instead of silently invoking macOS GNU Make 3.81; the top-level target passes `$(MAKE)`. This avoids parser errors before a mutant build. `scripts/mutant_row.sh` also retains command logs for `not-run` rows. `git diff --check` passes. Current source remains dirty at this checkpoint, so these results are diagnostic and not an exact-SHA full campaign verdict. The next bounded work is: finish affected FIFO rows with a replay watchdog; inspect the eleven semantic rebindings and two activation gaps; reconcile the three wrong-detector rows; run the full campaign once only after all required rows pass their clean control and mutant detector. No v1.0 completion claim is made.

### Targeted follow-up — 26 Dec 2026

This section supersedes the FIFO, semantic-rebind, activation, and wrong-detector `Open` states above for the rows listed here. No production RTL changed; both protected Gate 10 evidence directories remain untouched.

| Group | Evidence-backed repair | Targeted result |
|---|---|---|
| APB `fifo_full_pop_drop` | A bounded activation trace at `601365000 ps` showed `rx_full_u=0`, `rx_full_p=1`, `rx_push=1`, and `rx_rd=1`; the checker queue held two visible bytes. This is a valid UART-domain accepted push rejected by stale PCLK `full`, not the obsolete v0.1 same-domain full/pop exception. The APB twin is rebound from REQ-FUNC-002 to REQ-IF-005. RX queue entries now carry comparison provenance through the pointer-crossing pipeline so an earlier overrun cannot relabel this independent missing byte. | Clean `apb_uart` control: PASS. Patch and SVA-only mutants both stop at `603240000/603245000 ps` under REQ-IF-005. Reports: `build/reports/sim_apb_uart_fifo_full_pop_drop{,_SVA_ONLY}.txt`. |
| APB `fifo_empty_nolap` | The general APB replay watchdogs before its verdict. The row now uses the D16 RX-only replay, which reaches the pointer-lap/full read directly. | Clean `apb_uart_rx`: PASS, 84,289,856 checks. Mutant stops at `1038270000 ps`, REQ-ERR-008 (`PRDATA=00`, expected head `b7`). Report: `build/reports/sim_apb_uart_rx_fifo_empty_nolap.txt`. |
| Other APB FIFO rows | The provenance model preserves the overrun row for entries already present at an overrun. | `fifo_pop_empty`: REQ-ERR-003 caught; `fifo_rdata_raw`: replay caught; `fifo_rx_overwrite`: REQ-ERR-008 caught in patch and SVA-only runs. |
| Semantic rebindings and activation | The 11 stale sites are now rebound to surviving behavior. `regs_loop_ok` is included in this targeted batch. `regs_ovf_pop` has an exercised APB FIFO pop and the specified detector. | `regs_ovf_pop` patch/SVA: REQ-ERR-001 caught at `200730000/200735000 ps`. `regs_loop_ok` patch/SVA: REQ-ERR-016 caught at `173770000/173775000 ps`. The other semantic-rebind reports contain their expected row (`regs_load_now`, `top_rx_store_corrupt`, `top_errbits_lost`, `regs_baud_now`, `top_done_early`, `top_full_early`, `regs_no_rxovr`, `regs_drop_sets_err`, `regs_no_err_flag`, `rx_tmo_drop`). |
| Wrong-detector rows | The parity-live fault is owned by REQ-ERR-012. The live-format TX fault is owned by REQ-FUNC-012; checker priority and the corresponding SVA conditions now preserve that row when the same control write also clears TX_EN. | `rx_odd_live`: REQ-ERR-012 caught. `tx_fmt_live`: REQ-FUNC-012 caught in patch and SVA-only runs. |

`git diff --check` passes. No full mutant campaign was run; these results qualify only the listed targeted rows and their stated clean controls. The candidate must still receive a clean-cut/full-campaign pass and the remaining release gates before any v1.0 completion claim.

### Full campaign follow-up and binding closure — 26 Dec 2026

The cleanup-enabled campaign on `251f393b14c524731869dc74bbb7a26061ddfabf` completed without disk exhaustion, but exited 2 with two `MISSED` rows: primitive `regs_loop_ok` under `rule-18` and APB `fifo_write_first` under `REQ-IF-005`. The earlier fullpop, empty-nolap, overflow-pop, and wrong-detector rows were caught in that same run.

| Mutant | Evidence-based cause | Binding/control and targeted result |
|---|---|---|
| `regs_loop_ok` | The changed `!CDC_MODE` clause has no effect in the standalone `uart_regs` test (`CDC_MODE=0`). The behavior is the v1.0 APB contract with `CDC_MODE=1`, checked by REQ-ERR-016. | Removed the inactive primitive row and retained one APB patch row plus the APB SVA twin. Clean APB control passed; targeted patch and SVA rows each reported `REQ-ERR-016 caught`. |
| `fifo_write_first` | In the APB top, the wrapper masks a push while the UART FIFO is locally full, so the mutation's `full && push` mux condition is not reached through the async FIFO. The synchronous primitive has an actual same-edge full/push/pop case. | Rebound the row to `TEST=uart_fifo`, whose existing head-data comparison checks that case. Clean primitive passed 499,446 checks; mutant failed at 90,000 ps with `rdata 0xe7`, expected `0x3f`, count 4. |

The targeted command `gmake mutants M=fifo_write_first,regs_loop_ok JOBS=2 SEED=1` passed all three rows (FIFO patch, APB LOOPBACK patch, APB LOOPBACK SVA). Clean APB replay also passed. No production RTL changed. At the time this checkpoint was written, the corrected full campaign was pending; the completed result is recorded below.

### Corrected full mutant campaign — 26 Dec 2026

On exact source `6cfcfa6c961bf66fa6a6a9d076c0d8b542be8f2d`, the cleanup-enabled command `MUTANT_PRUNE=1 gmake mutants JOBS=2 SEED=1` exited 0: all 224 campaign rows matched their expected outcomes (`MUTANTS PASS`). Report: `build/reports/mutants.txt`; SHA-256 `ae4adedc82708bddaee54496345ae19affe9318b1773163e976106a5567682db`. This closes the mutant-campaign blocker. The campaign-tested source is the parent of this documentation-only ledger update; no RTL, checker, replay, patch, or mutant-table inputs changed afterward. The final exact-SHA clean cut and remaining release gates are still open.

## Owner disposition — 26 Dec 2026

- The documented Gate 10 Tier 1/2 physical limitation is accepted as the v1.0 release basis. `REQ-NF-003` remains an accepted exclusion/open item; this is not a target-valid timing pass. No xc7a35t timing, hold, unconstrained-path, DRC, or physical CDC/reset signoff is claimed.
- A final-SHA Basys 3 functional capture is required and must use volatile SRAM programming only; no flash operation is authorized.
- No authorized route exists for target-valid xc7a35t timing evidence.

## Exact-source formal and NF-002 latency update — 28 Dec 2026

The source-bound candidate `0dd9138a0898a46daf99961a52f4c739d6c583f5` passed the pinned guest's focused formal and integrated latency targets. The single command was:

```sh
python3 scripts/run_guest_checks.py v1-formal apb-uart-v1 \
  --output /private/tmp/apb_uart_0dd9138_qualification --timeout 900
```

Both targets returned 0. The archived `run.json` binds the run to the exact commit, guest machine and source archive SHA-256 `f3ea2edd075983d6962caf5730a9d8e5ea2e6c4e2987e941c56dc7d029737b5c`. Raw logs, formal task results, per-case coverage files and trace collateral are retained in `docs/v1_0_evidence/qualification_0dd9138/`; its manifest verifies the four retained evidence files. The formal report records passing prove/cover jobs and expected-failure named plants; each plant was accepted only when the intended assertion fired.

| Requirement row | Exact runner/report mapping and scope |
|---|---|
| REQ-ERR-007 | APB transfer and APB side-effect harnesses check rejected-access decode, register state and strobes; the FIFO component proof separately checks its stated safety invariants. The APB harness does not prove FIFO entries or pointer behavior. |
| REQ-FUNC-004 | APB transfer harness checks the independent BAUDDIV/pending ghost state; the config mailbox harness checks held payload and apply handshake; baud recurrence is separately proved by `baud_period`. |
| REQ-FUNC-007 | APB transfer harness checks the independently modeled masked live/sticky IRQ source equation. |
| REQ-IF-001, REQ-IF-010 | APB transfer harness proves and covers PREADY-on-Access and PSLVERR-only-on-completed-Access. |
| REQ-IF-012 | APB side-effect harness checks rejected/noncompleted APB state and strobes; FIFO storage and pointer effects remain separate obligations. |
| REQ-NF-002 | Structural CDC inventory, FIFO/config/event/timeout component proofs, reset-release proof, and the measured integrated timeout-restart transaction below. The formal no-loss scope remains conditional on clock progress and no overflow; no arbitrary-ratio no-loss theorem is claimed. |
| REQ-RST-001 | APB register reset checks, FIFO reset-state proof, and independent PCLK/UART two-edge reset-release proof. The reset harness proves synchronizer release behavior, not physical recovery/removal timing. |
| REQ-TIM-003 | `baud_period` proves and covers the independent baud counter recurrence for legal nonzero divisors; it does not prove APB/mailbox acceptance. |

The integrated test timestamps each accepted `u_dut.rx_rd` at the PCLK completion edge, queues it, counts only later UART rising edges, and retires it on the corresponding consumed `u_dut.rx_restart`. Six empty RXDATA reads were queued at divisor 64 before the first restart. In clock cases PCLK/UART half-period/phase `(5,7,2)`, `(5,3,1)`, and `(7,8,3)`, all six tokens restarted in order; there was no overflow or unmatched restart; measured maxima were 361, 335 and 358 UART cycles against the checked 450-cycle limit. The integrated command passed all three cases. These are measured observations for the listed ratios/phases, not a universal CDC latency bound. The source and artifact identity are in `docs/v1_0_evidence/qualification_0dd9138/`.

This qualifies the requested NF-002 timeout-restart transaction measurement at the cited source. It does not close unrelated open release items such as second-reader sign-offs, all-rate final-SHA Basys 3 evidence, hosted publication, or the full release cut. The formal task report carries component assumptions and limits; no top-level universal no-loss or physical CDC claim is made.

### Exact APB report command — 28 Dec 2026

The APB formal report emitter's command field was corrected to print the actual `COMMIT` value instead of a placeholder. The targeted APB prove/cover pair was then run on `43261c152a7b4c079947e32c517686f607652433`; both passed, and the archived report now prints `gmake apb-formal COMMIT=43261c152a7b4c079947e32c517686f607652433`. The exact run manifest and report are retained in `docs/v1_0_evidence/apb_formal_43261c1/`. This reporting-only change did not modify the RTL, harnesses or formal assumptions; the full mapped suite and integrated NF-002 run remain the passing `0dd9138` batch above.
