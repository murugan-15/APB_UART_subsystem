# v1.0 blocker review — 17 Dec 2026

## Verified in isolated checkout

- Added D-008/D-086 Basys 3 sequencer/top and constraints. Both clocks use the
  100 MHz board oscillator per D-075. Pins follow
  https://github.com/Digilent/digilent-xdc/blob/master/Basys-3-Master.xdc
  (rev B). Confirm the physical board revision before programming.
- `gmake board-sim` passed the self-test LEDs, serial ASCII message and
  external echo. The first attempt exposed a missing RX threshold in CTRL;
  the sequencer now includes CTRL_RST. This is simulation evidence only.
- `gmake fifo-formal` passed standalone pointer proof and covers; the
  marked fault failed at the intended assertion. The original SBY config
  enabled the plant for every run; separate tasks now prevent that mistake.
  This harness does not prove FIFO data ordering or integrated CDC.
- `gmake board-route` **failed**. The XC7A35T CPG236 open flow routed and
  reported 144.93 MHz setup Fmax against 100 MHz. It also reported 14
  hold/min-time errors. The script rejects error diagnostics even when
  nextpnr returns zero. A separate hold-fix attempt still reported errors;
  it is not a timing PASS. Logs: `build/board/pnr.log`,
  `build/board/timing.json`, `build/board/holdfix.log`.
  Open-flow XDC parsing ignored -name and current_design commands. No
  bitstream was programmed and no board capture was obtained here.
- Original resource check remains FAIL: DEPTH16 492 LUT/470 FF against
  300/190; DEPTH256 658 LUT/534 FF against 450/210. A scratch Gray-only
  pointer experiment reduced DEPTH16 to 414 FF, still over budget, and
  increased combinational cost. It was not promoted. OI-14 limits remain
  unchanged. The existing limits date from v0.1; any revision needs owner
  approval and an engineering basis.

## Remaining

1. D-117 resolves the v1.0 resource direction and its grouped mapped check
   passes. Preserve the historical v0.1 limits/evidence.
2. Resolve the FIFO-order formal counterexample or qualify a sound backend
   model; prove integrated mailbox/event/timeout safety and overflow bounds.
   Retain directed and primitive evidence at their actual scope.
3. Close the remaining integrated coverage qualification and expand UVM
   beyond its three-byte smoke before claiming Gate 7 closure.
4. Gate 10 remains blocked by the final open-flow hold violation, unvalidated
   physical CDC/reset/bundled-data constraints and xc7a50t delay model for the
   xc7a35t target. Run a route only after a tool- and constraint-supported
   fix is reviewed; obtain real Basys 3 serial capture when timing and JTAG
   access permit.
5. After source stabilizes and gates pass, run one clean-commit full cut and
   hosted workflows, then complete owner review. No release-completion claim.

No commit, push, programming, flash or publication was performed.

## Batch 16 — source-bound mailbox, event and timeout global-step proofs (17 Dec 2026, 22:53 IST)

- Checkout HEAD remains `bb2e33dc457e91f52ddfd5eff77b94367b83bc5c`, uncommitted. Actual time 22:53 IST; deadline 20 Dec 17:13 IST, about 66 h 20 min remain. Original worktrees, protected releases and retained reports remain preserved. Local formal tools: Yosys 0.72+2, SBY 0.71, ABC PDR, Z3 4.15.5.
- Reused the final mailbox-only tasks already bound to the same mailbox RTL/harness source: `cfg_mailbox_prove_v3` PASS (~1 s), `cfg_mailbox_cover_v2` PASS (~2 s; reset step 3, request/coalescing step 17, accept step 25, checked destination value step 27), `PLANT_CFG_PAYLOAD` FAIL at the intended destination-value assertion, step 27 (~13 s). Primitive source recovery is separate: host Verilator 5.050 `cfg-cdc` clean PASS plus production-sclk named corruption control caught in `build/reports/cfg_cdc.txt`; pinned guest retry remains open because OrbStack stalled. No rerun of this pair.
- Added formal-only `FORMAL_GCLK_MODEL` plumbing for `uart_event_cdc` and `uart_tmo_restart_cdc`, preserving ordinary production branches. Each minimal DEPTH4 harness asserts reset for four global steps, blocks traffic until release, assumes independent source/destination clocks each rise within six steps, and samples event/read/tick controls only on owning sampled rising edges. Both assume no source attempt while the bounded FIFO is full and prove three-bit modulo accepted-minus-consumed occupancy stays within depth. Event ABC PDR `event_cdc_prove_v3` PASS (~12 s); covers PASS (~7 s): reset step 3, push step 11, delivery step 21, full step 25 with no overflow attempt; named `PLANT_EVENT_DROP` fails output/pop correspondence at step 21. Timeout ABC PDR `tmo_restart_prove_v2` PASS (~23 s); covers PASS (~9 s): reset step 3, read push step 11, restart step 21, full and backlog-plus-restart step 25; named `PLANT_TMO_DROP_RESTART` fails restart/pop correspondence at step 21. Final artifacts are `build/formal/{event_cdc_prove_v3,event_cdc_cover_v2,event_cdc_plant_v2,tmo_restart_prove_v2,tmo_restart_cover_v2,tmo_restart_plant_v2}`.
- An initial event clean attempt failed at step 1 because assertions checked uninitialized overflow state before reset was sampled; harness now gates assertions until the first reset step and the final task passes. An earlier event proof/cover/plant set omitted queue-accounting invariants and is superseded. The final counted-event/timeout proofs cover bounded queue accounting and output correspondence, but not eventual no-loss under all legal traffic, overflow behavior or sticky-overflow behavior. Existing event/timeout primitive directed/coverage evidence retains overflow scope. No overflow attempt was inserted into integrated no-overflow traffic.
- Mailbox/event/timeout proofs are module-level digital abstraction evidence, not top-level APB integration or analog CDC/timing proofs. Their macro branch models resets only at global steps and does not model metastability or arbitrary-time reset assertion. Per-file RTL SHA256s: mailbox `48f8cb5b7e3a5f8266ea5ffe91c29e8aae9f50c4184c93d3fa3ad6750de8063e`, FIFO `f0f8dc601fa02d7abca7299977bfb3cb0e0e90a39b7d20d8af8f4fc5b21ba111`, event `06cefcc25353fd3bfffb174ff5d35f4322a2f7ae55df8eb42ec9417a84487d4f`, timeout `326b020a7b8e04871f551efaf9885e2751146d01e15fd90142f202d13039a24a`. The mailbox harness SHA256 is `104439763cc0706b79cb832ede9893e4726aa41c019875dabdb4975950780f41`, event harness `444253320ee612f8b2e7987dff3621de515332bdd1af6692b1ddef97b42358de`, timeout harness `677daf3d69e06c1090505dee4baacac6486b478f1aac2c10a46fb7b9bcc66acf`.
- Reused only matching-scope UVM seeded 16-byte clean/plant, 15/15 requirement-linked covers, 36/45 integrated generic coverage, primitive controls, FIFO order and pointer proofs, D-117 synth, and docs evidence. Verilator's collapsed repeated child cover and no-overflow timeout full-plus-read remain the two generic integrated misses. No integrated scenario was modified to attempt overflow. Broader randomized UVM scenario coverage remains open.
- Gate 10 remains blocked by the saved -0.29 ns hold arc, xc7a50t timing data used for xc7a35t, unsupported/unreviewed physical CDC/reset/bundled-data constraints, no validated fix, and no real Basys 3 capture. Do not route yet; owner Mac JTAG check/programming remains separate and flash writes are prohibited. No route, board programming, full cut, hosted workflow, commit, push or owner sign-off was performed. Next: update private handoff; target only open integrated/UVM coverage obligations and Gate 10 evidence, seek supported timing constraints/model, and check deadline risk at each batch.

## Batch 11 — UVM APB loopback smoke (17 Dec 2026, 20:56 IST)

- Added a scoped D-012 UVM 2020 APB smoke environment in `tb/v1_0/`: APB
  sequence items, driver, passive monitor, ordered RX scoreboard, independent
  PCLK/UART clocks, and a three-byte internal-loopback sequence. `make
  uvm-apb` is part of the full cut. A narrow Verilator waiver covers only
  unused class/interface references and the one-file class naming convention.
- First build reached the pinned guest but failed on `DECLFILENAME` due to
  the interface sharing a file with the test. Splitting the interface fixed
  that warning; the next run found the top test class filename warning. A
  file-scoped waiver fixed it. Final pinned run used Verilator 5.050 and
  uvm-2020-3.2: clean three-byte ordered loopback PASS with zero UVM
  warnings/errors/fatals; sequence completed at 14.75 us. The named
  `UVM_SCOREBOARD_PLANT` altered observed RXDATA and generated three intended
  scoreboard errors (`a5->a4`, `3c->3d`, `c3->c2`); target PASS confirms the
  clean controls and plant detection. Report: `build/reports/uvm_apb.txt`;
  logs: `build/uvm_apb/{build,clean,plant}.log`.
- This is a functional smoke only; it does not provide randomized traffic,
  full v1.0 scenario coverage, functional coverage closure, or Gate 7 sign-off.
  Integrated CDC formal/order proofs, required remaining coverage, and Gate 10
  timing/board evidence remain open. The earlier attempted guest invocation
  timed out before starting and is not treated as a test result. No route,
  programming, flash, commit or publication was performed.

## Batch 12 — formal memory diagnostic and hold-arc review (17 Dec 2026, 21:12 IST)

- Actual clock at batch close: 21:12 IST, 17 Dec 2026; about 68 h remain to
  the 20 Dec 17:13 IST deadline. The approved resource budget and unchanged
  resource/UVM/docs/pointer-proof evidence were reused.
- Minimal dual-clock memory diagnostic on Yosys 0.72+2: a tiny 4x2 `$mem_v2`
  with write clock `wclk` and registered read clock `rclk` produces
  `RD_CLK=1'x` after `clk2fflogic`. A two-flop/no-memory control keeps both
  clock nets. `memory_map` before `clk2fflogic` turns the memory into four
  write-clock flops plus read muxes; this removes the unknown memory clock.
  These are lowering observations, not a data-order proof.
- A source-bound DEPTH=4 ordering harness was then attempted with a ghost
  queue, local full/empty request assumptions, reset held low for 12 global
  steps, 11-step post-reset warmup and a fixed generated clock ratio. Its
  `memory_map; clk2fflogic` proof fails at step 13 with a trace where the
  reference and DUT pointer histories diverge. Earlier direct/alternate
  conversion attempts also failed. The counterexample is unresolved: this
  run cannot be claimed as either a valid RTL failure or a backend false
  positive. The named `PLANT_ORDER` mode has not been qualified because the
  clean proof is not soundly established. No integrated mailbox/event/timeout
  proof was attempted after this actionable formal failure. Keep the prior
  pointer-only proof and directed FIFO order test as separate evidence.
- Existing integrated coverage evidence was reviewed, not rerun: requirement-
  linked top covers are 5/5 per case (15/15), while generic aggregate
  coverage is 12/15 per case. Timeout full-plus-read and a repeated lower-level
  FIFO's generic full/wrap remain zero in the ordinary no-overflow top test;
  source-matched timeout/FIFO primitive tests cover those states separately.
  No new integrated scenario was added because forcing timeout overflow would
  violate the current no-overflow operating condition; the primitive test is
  the evidence for overflow behavior.
- Read-only analysis of `build/board/holdfix.log`: the final remaining
  -0.29 ns hold path terminates at FF slice `$auto$ff.cc:337:slice$5010`
  at (10,95). `build/board/top.json` maps its Q bit 576 through LUT4
  `$auto$abc_ops_reintegrate.cc:772:reintegrate$46989` to its own D bit 823.
  The reported path has -0.98 ns clock skew, 0.30 ns clk-to-Q, 0.12 ns logic,
  and a short routed feedback arc; the next candidate is -0.04 ns at slice
  5156. Hold-fix passes leave one violation because the source slice has no
  output mux available for another detour. The synthesized signal name is
  lost in this mapped netlist, so no RTL register identity is asserted.
  Existing route diagnostics end with errors despite normal tool completion;
  the setup-only 144.93 MHz result is not closure. No justified constraint or
  implementation fix is available in this open flow, whose XDC parser lacks
  required commands and uses xc7a50t delay data. No route rerun or board
  programming/capture was attempted.
- No source RTL behavior changed. Formal diagnostic files are exploratory
  and not included in `make cut`; they do not add gate credit. No commit,
  push, flash, programming, publication, full cut or hosted workflow.

## Batch 7 — resource and route blocker analysis (17 Dec 2026, 20:07 IST)

- Ran the required current-source `PATH=build/oss-cad-suite/oss-cad-suite/bin:$PATH gmake synth` once. Tool: Yosys 0.72+2. Inputs digest in the report: `e2bddbb4467a8fe5`. Checker self-test 25/25 passed; the resource gate failed at OI-14. `git diff --check` passed before the run.
- Mapped results: DEPTH16 logic LUT=431, INV=25, distributed-RAM LUT cost=36 (9 RAM32M), total=492, FF=470 (425 FDCE, 21 FDPE, 24 FDRE); OI-14 is 300 LUT/190 FF. DEPTH256 logic LUT=497, INV=29, RAM LUT cost=132 (5 RAM32M + 28 RAM64M), total=658, FF=534 (489 FDCE, 21 FDPE, 24 FDRE); OI-14 is 450/210. No BRAM or latches. Logic LUTs alone exceed the limits by 131 at D16 and 47 at D256.
- Pointer/synchronizer register attribution from the current RTL structure: seven depth-16 async FIFOs at DEPTH16 (TX, RX, timeout, four event classes) use 40 pointer/sync FFs each = 280. Remaining engine/APB/mailbox/control state is about 190 FF. At DEPTH256, five fixed depth-16 queues account for 200 pointer/sync FFs and the TX/RX depth-256 pointers account for 144, plus about 190 other state = 534. This is structural attribution, not a separately synthesized hierarchical breakdown.
- Existing measured alternative: the scratch Gray-only pointer variant reduces DEPTH16 FF from 470 to 414, still 224 above OI-14, and increases LUTs. Do not promote. Any depth reduction, shared event queue, counter-based replacement, or architectural consolidation changes capacity/overflow behavior and requires owner review while preserving D-114/D-116 semantics. The other route is an owner-approved v1.0 budget revision based on measured mapping and device resource/headroom evidence; no limits were changed.
- No new route run. Read of existing `build/board/pnr.log`, `timing.json`, `holdfix.log`: main route reports setup Fmax 144.93 MHz at a nominal 100 MHz target but has 7 hold/min violations, worst reported hold slack about -0.29 ns, with clock skew -0.50 to -0.98 ns and very short 0.10–0.22 ns data logic paths. Critical setup path is about 6.9 ns, with about 1.01 ns clock skew, seven LUT stages, and routing-dominated delay. These are openXC7 timing model observations, not timing closure.
- Existing hold-fix pass reduced remaining violations from 7 to 1 but still ends with error diagnostics; the last arc was left unbuffered because its source slice had no output mux available. Script rejects those diagnostics even if nextpnr exits 0. Do not claim pass.
- Route constraint audit: `rtl/board/basys3_uart.xdc` supplies pin mappings and a 10 ns clock declaration, but nextpnr logged that `create_clock -name` is unsupported and ignored both `current_design` commands. It derived only `u_uart.clk_uart` at 100 MHz from `--freq`; board top ties PCLK and UART clock to the same oscillator, so the route does not exercise independent async clocks. No verified clock-group/false-path, Gray max-delay/skew, bundled-data settling, reset recovery/removal, or UART I/O-delay constraints exist in the open flow. FIFO/config synchronizer attributes are incomplete on `uart_sync2` and reset synchronizers; actual placement attributes are not demonstrated. The route's device delay matrix also states it uses xc7a50t characterization for the xc7a35t target. These are tool/constraint limitations requiring resolution before any route claim.
- The `make synth` FIFO-in-flops must-fail is stale: `tb/mutants/fifo_flops.patch` still targets `uart_fifo.sv`, which is not instantiated by the v1.0 APB top; the v1.0 memory is in `uart_async_fifo.sv`. The target consequently reports that the plant was not rejected. This is a verification binding failure, separate from the measured OI-14 excess. It needs a v1.0-specific planted implementation and focused recheck before Gate 10 credit.
- Resource gate is the first actionable failure for this batch. No source redesign, OI-14 budget change, additional route, board programming or formal batch was started. The board JTAG check remains pending in owner Mac Terminal; no programming was attempted.
- Next action: obtain owner direction on preserving OI-14 versus reviewing a revised resource budget, and obtain exact `openFPGALoader -b basys3 --detect` output from the user's ordinary Mac Terminal if the board-capture path is to proceed. After direction, plan a bounded resource alternative and a justified hold/constraint route fix; do not run route until a reviewed fix and constraints are available.

## Batch 8 — 20:20 IST

The FIFO-in-flops control now patches the instantiated `uart_async_fifo.sv` storage.
A fresh `make synth` run caught the planted missing distributed RAM at both
DEPTH 16 and 256. The ordinary resource gate still fails at 492/470 and
658/534 against the approved limits. The control repair changes no core RTL.

## Batch 9 — measured v1.0 resource budget (17 Dec 2026, 20:20 IST)

- Owner authorized a v1.0 budget revision while preserving v0.1 limits.
  D-117 sets D16 to 600 total LUT / 570 FF and D256 to 800 / 650 in the new
  `scripts/synth_limits_v1.json`; `scripts/synth_limits.json` is unchanged.
  The measured baselines are 492/470 and 658/534. Per-resource headroom is
  21.28–21.95%. No BRAM, distributed FIFO RAM, and no latches/unmapped cells
  remain mandatory.
- AMD UG474 lists 20,800 six-input LUTs and 41,600 FF for XC7A35T. Core
  measured use is 2.37%/1.13% at D16 and 3.16%/1.28% at D256. This is only
  capacity context, not placed utilization or timing evidence.
- Focused optimization review did not promote an RTL change. The prior
  Gray-only pointer trial cut D16 FF to 414 but increased LUT cost and still
  exceeded the historical FF ceiling. Combinational Gray derivation risks
  CDC glitches; depth or queue sharing changes D-114/D-116 semantics.
- `scripts/synth_check.py` and `make synth` now select v1.0 ceilings by
  default; explicit `SYNTH_LIMITS=scripts/synth_limits.json` reproduces v0.1
  limits. The FIFO-in-flops plant binds the active `uart_async_fifo.sv`.
  Grouped validation PASS at 20:24 IST, 17 Dec: Yosys 0.72+2, 25/25
  self-tests; D16 492/470 and D256 658/534 under the new limits, with
  distributed RAM present, zero BRAM/latches, and the planted FIFO-in-flops
  implementation refused. Report `build/reports/synth.txt`, SHA256
  `b3aa3ed22f770bb65423deedf4cfd0a23c05ee0d2fc8a529e92fde7670389532`,
  tool input digest `e5b844024d3ce952`, about 30 seconds elapsed.
- `git diff --check` passed before the synthesis run. The docs checker has
  not yet been rerun against D-117 and the revised limit binding.
- Gate 10 remains blocked by hold errors, incomplete physical CDC/reset/bundle
  constraints, open-flow timing-model limitations, runtime FTDI access and no
  real board capture. Do not route again before a reviewed physical fix.
  Integrated formal proofs/order, remaining covers/UVM, clean cut/hosted
  workflows and release review remain open.
- Work remains uncommitted at HEAD `bb2e33dc457e91f52ddfd5eff77b94367b83bc5c`.
  The exact dirty-tree source digest is in the private handoff checkpoint.

## Batch 10 — integrated CDC coverage bindings (17 Dec 2026, 20:36 IST)

- Added top-level cover bindings for a BAUD mailbox update while a request is
  outstanding and for timeout-restart queue backlog (`wlevel >= 2`). This is
  needed because the pinned Verilator report omits child-module cover
  properties from integrated coverage; the raw primitive coverage is kept
  as a separate evidence scope.
- First focused build failed because a comment began with the Verilator
  pragma prefix; second failed on a width expansion in the timeout-level
  comparison. Both were test-source issues and corrected. Final
  `gmake apb-uart-v1` in pinned Ubuntu guest, Verilator 5.050: all three
  unrelated clock/phase cases PASS. The new BAUD and timeout covers hit in
  every case. Integrated aggregate SVA coverage is 12/15 per case (36/45):
  5/5 top-level requirement-linked covers hit; TX/RX full/wrap hits; one
  repeated lower-level FIFO full/wrap instance is collapsed as `u_*` and
  remains unhit; timeout full-plus-read is unhit in the no-overflow integrated
  scenario. Source-matched `tmo-cdc` primitive evidence is 4/4 and reaches
  full-plus-read; FIFO primitive coverage separately reaches full/wrap.
- Current report: `build/reports/apb_uart_v1.txt`; per-case data:
  `build/apb_uart_v1/{p5_u7_x2,p5_u3_x1,p7_u8_x3}/coverage.dat`. Maximum
  latency observations are unchanged within prior measured values. Primitive
  reports remain source-compatible; no primitive rerun was needed.
- Data-order formal experiment failed because Yosys 0.72+2 `clk2fflogic`
  models the dual-clock memories at `CLK=1'x`; a simple ghost memory then
  mismatches although the directed dual-clock scoreboard passes. The ghost
  model was removed. `gmake fifo-formal` passes again for pointer range,
  local Gray transition, full/empty covers and the intended pointer-fault
  control, under one rising edge per domain at least every six formal steps.
  No FIFO data-order formal proof or integrated mailbox/event/timeout proof
  is claimed. Those remain release blockers alongside UVM and Gate 10.
- After updating the CDC coverage review, pinned `gmake check-docs` passed
  end-to-end at 20:42 IST: 50/50 self-test controls, 117 decisions, 30 probes,
  23 rules, baud/reset/RDL consistency, cut-check 40/40 and cut-gap 6/6.
  `git diff --check` also passes. Current source digest is recorded in
  `/private/tmp/apb_uart_v10_handoff/docs/session_state.md`.

## Batch 13 — FIFO order trace resolution (17 Dec 2026, 21:33 IST)

- Inspected `build/formal/fifo_order/prove/engine_0/trace.vcd` and its
  basecase log. The step-13 assertion compares DUT `rdata=2'b10` at read index
  0 with reference `ref_mem[0]=2'b00`; both internal accepted-operation flags
  are high. At step 12, before `traffic_ready`, DUT pointers are write/read
  001/011 while reference pointers are 101/111. At step 13 they are 010/100
  versus 110/000. `wrst_n` and `rrst_n` stay high; the intended reset pulse
  never appears in this trace.
- The trace does not contain `wclk`, `rclk`, `push`, `pop`, or `wdata`; both
  derived edge flags `w_rise` and `r_rise` are zero at steps 12 and 13. It
  cannot support a sampled-edge transaction reconstruction. Preparation log
  shows `memory_map; clk2fflogic` changes DUT pointer/synchronizer flops,
  reference pointers, reset-control flops, and both memories to `$ff` cells
  with `CLK=1'x`. Mapping removes `$mem_v2`, but does not restore clock-domain
  semantics.
- Classification: unsound harness/backend result, neither RTL defect nor
  qualified false positive. No clean order retry, one-transaction proof or
  `PLANT_ORDER` task was run because the current backend model cannot establish
  meaningful sampled clock edges. No failing or vacuous run receives proof
  credit. The limitation and trace values are documented in
  `formal/v1_0/diagnostics/README.md`. Reuse source-matched directed dual-clock
  FIFO scoreboard and primitive evidence only for their simulation scope;
  retain pointer proof separately.
- No source RTL changed and protected artifacts remain untouched. No
  mailbox/event/timeout formal batch was attempted: independently clocked
  state is lowered to unknown clocks, while event and timeout paths also
  include the unsupported dual-clock RAM. A compatible backend or reviewed
  abstraction is still needed before those safety claims can be established.
- Gate 10 remains blocked by the saved -0.29 ns hold arc, xc7a50t delay data
  applied to xc7a35t, unvalidated physical CDC/reset/bundled-data constraints,
  and no real board capture. No justified physical fix is available; no route
  was run. No full cut or hosted workflow was started.
- Current clock 21:33 IST, 17 Dec; deadline 20 Dec 17:13 IST, about 67 h 40
  min remain. Next: establish a formal method that preserves separate clock
  edges without mapping dual-clock RAM to unknown-clock state. If unavailable,
  keep the proof gates open and credit only properly scoped simulation
  evidence. Continue with source-matched open integrated coverage/UVM
  obligations; re-evaluate deadline risk before the clean-cut window.

## Batch 14 — expanded UVM FIFO boundary exercise (17 Dec 2026, 21:42 IST)

- Expanded `make uvm-apb` from a three-byte loopback to 16 distinct bytes
  queued through TX, received into the DEPTH16 RX FIFO, polled until STATUS
  reports RX_FULL, then drained and checked in order through the passive APB
  monitor/scoreboard. This exercises the integrated full boundary without an
  overflow attempt. The one-bit RXDATA corruption plant remains enabled as a
  separate named control.
- Pinned guest command `orb -m apb-uart-v01 ... gmake UVM_HOME=/opt/eda/share/uvm-verilator uvm-apb` completed PASS in about 62 seconds. Tool versions: Verilator 5.050, uvm-2020-3.2. Clean UVM run completed at 73.79 us with zero warnings, errors, or fatals; all 16 ordered bytes drained. The planted run produced 16 intended RXDATA scoreboard errors and zero warnings/fatals. Report: `build/reports/uvm_apb.txt`; logs: `build/uvm_apb/{build,clean,plant}.log`.
- The first host invocation failed before compilation because host `/opt/eda/share/uvm-verilator` is absent; it is not verification evidence. The pinned guest has the required package. `gmake check-docs` was rerun after updating the UVM target description and passed: 50/50 self-test controls, 117 decisions, 30 probes, 23 rules, and the existing baud/RX/reset/RDL/cut checks. `git diff --check` passes.
- The testbench array now defines 16 payload patterns; the sequence first writes all entries, polls STATUS bit 3 with a bounded timeout, then reads 16 RXDATA entries. This is verification stimulus only and does not change hardware behavior. Broader randomized scenario/coverage qualification remains open.
- Integrated RTL 15/15 requirement-linked covers remain source-matched and reused. Generic integrated total is 12/15 per clock case (36/45); its remaining hits are a repeated child FIFO point collapsed by Verilator and timeout full-plus-read, which would require attempting overflow in the no-overflow integrated scenario. Matching primitive coverage remains separate; do not merge scopes.
- No formal mailbox/event/timeout proof is credited: the backend clock-lowering limitation from Batch 13 remains. Gate 10 still has no justified hold/CDC/reset/bundled-data fix, uses xc7a50t timing data for xc7a35t, and has no real board capture. Deadline remains at risk with roughly 67 h 30 min left. No route, full cut, hosted workflow, commit, push, programming or publication was run.

## Batch 17 — finite-queue sticky overflow and docs retry (17 Dec 2026, 23:22 IST)

- On source-bound event and timeout modules, separate global-step proofs establish sticky overflow after a rejected full-queue push/read. Event ABC PDR `event_overflow_prove_v1` PASS (~10 s), cover PASS (~22 s: reset 3, full 25, rejected attempt 27, overflow 29), named `PLANT_EVENT_OVERFLOW_CLEAR` fails at step 31 (~46 s). Timeout `tmo_overflow_prove_v1` PASS (~14 s), cover PASS (~24 s with the same milestones), named `PLANT_TMO_OVERFLOW_CLEAR` fails at step 31 (~47 s). Final-source no-overflow clean/cover/output-drop control pairs were also rerun: event 21/7/2 s and timeout 31/11/2 s. The four-step reset, traffic-after-release, independent clock progress within six steps, source-edge acceptance, destination-edge consumption, DEPTH=4 and modulo occupancy assumptions are recorded in `formal/v1_0/diagnostics/README.md`. These are module-level digital model results; integrated APB propagation and an all-class no-overflow envelope remain open. Primitive scoreboards remain separate.
- The recovered `make guest-check-docs` target was tried against the updated docs. Both bounded `orbctl` probes timed out at 15 s; wrapper returned transport status 125. No guest docs check ran, so the earlier pinned guest PASS is not claimed for these changed inputs. `make docs-host` then completed exit 0 in about 31 s (host Python with pinned SystemRDL/PeakRDL requirements): check_docs 50/50, RDL generator 6/6, cut-check 40/40 and cut-gaps 6/6, plus baud, RX-model and reset-release checks. This is host documentation evidence only. Log `build/reports/docs_host_target.txt`.
- Updated diagnostics and CDC ledger wording; corrected the overflow results date to 17 Dec and clarified that integrated-top properties remain open. Host/source digest at 23:22 IST: `231b1e35d1659ad5f6887b196301505fcf46fa6d675ae57fc437e35d73250d89` over 600 tracked/nonignored paths; HEAD `bb2e33dc457e91f52ddfd5eff77b94367b83bc5c`, worktree remains uncommitted. Relevant final RTL hashes: event `d8d03e840ad1687b3e375e12f7f9a43acee8ef77a7814921d45e378f991c6c58`; timeout `7582ed600c4200ed8ca25cc373f955dc2ba7d3182dfcfc822968ccf36e336e0a`. Original worktrees and protected releases remain untouched.
- Actual time 23:22 IST, 17 Dec; deadline 20 Dec 17:13 IST, about 65 h 51 min remains. Integrated generic coverage remains 36/45 (15/15 requirement-linked), with child FIFO coverage collapsed by Verilator and timeout full-plus-read outside the no-overflow scenario; no overflow stimulus was added there. Seeded 16-byte UVM loopback/plant remains source-matched at its documented scope; broader UVM scenario coverage is open. Gate 10 remains blocked by the saved -0.29 ns hold path, xc7a50t timing data applied to xc7a35t, unsupported/unreviewed physical constraints, and no board capture. Read-only host `openFPGALoader -b basys3 --detect` exited 1: FTDI device not found; no programming or flash write. Do not route until a supported xc7a35t model, reviewed constraints and a specific hold fix are available. Clean cut and hosted workflows remain unrun. Deadline risk is high.
- After the final wording correction, `make docs-host` was rerun at 23:23 IST and exited 0; output confirms 50/50 docs controls, RDL 6/6, cut-check 40/40, cut-gaps 6/6, baud, RX-model and reset-release checks. `git diff --check` passed at 23:23:56 IST. The target prints to stdout and does not refresh `build/reports/docs_host_target.txt`; the older report file must not be represented as this rerun's log. The global working-source digest at 23:23:56 IST is `569b292eec6caea021bbdcb7a71279c08fe6c2d7b6aba7d665783a19b2138472` across 600 tracked/nonignored paths.

## Batch 15 — explicit FIFO clock model and seeded UVM (17 Dec 2026, 22:11 IST)

- Checkout `/Users/ramasubbubalamurugan/.codex/worktrees/v10_recovery/APB_UART_subsystem`, HEAD `bb2e33dc457e91f52ddfd5eff77b94367b83bc5c`, remains uncommitted. Original worktrees, protected releases, frozen coverage artifacts and MCY data remain untouched. Actual time 22:11 IST; deadline 20 Dec 17:13 IST, about 67 h remains. Deadline risk is high because integrated mailbox/event/timeout safety and Gate 10 still lack closure.
- The original `memory_map; clk2fflogic` step-13 result remains unusable and was not rerun. Added an experimental `FORMAL_GCLK_MODEL` branch and global-step harness. Yosys prep places all DUT and reference state/RAM on `formal_gclk`; per-domain sampled `wclk`/`rclk` rising enables remain visible, with reset held for four steps, legal requests, and a maximum six-step clock gap. Cover task PASS (exit 0): reset at step 1, write and accepted push at step 11, read at step 11, accepted pop at step 21. ABC PDR clean order proof PASS (exit 0, 6 s). Named `PLANT_ORDER` BMC failed its intended data-order assertion at step 21 (exit 2): before the read edge, DUT/reference indices both 0, actual data both `2'b00`, planted `checked_data=2'b01`; one checked read is attributable. No plant or proof credit is attached to the old trace. This is a discrete digital model; no analog metastability or between-step asynchronous reset behavior is modeled.
- A separate SMTBMC prove attempt on the new model stopped after 1m35s at step 41/80, with no base-case counterexample and an arbitrary-state induction failure. It is inconclusive. Source, assumptions, versions and retained traces are documented in `formal/v1_0/diagnostics/README.md`; no mailbox/event/timeout proof was run. Need assess whether this clock model and its assumptions can be reused for those rows before extending it.
- Added repeatable pseudorandom payloads after four fixed boundary sentinels in the 16-byte UVM ordered loopback. First affected run failed the lint gate on implicit 32-to-8 truncation; explicit cast fixed it. Pinned `gmake UVM_HOME=/opt/eda/share/uvm-verilator uvm-apb` then PASS (exit 0): Verilator 5.050, uvm-2020-3.2, seed `0x51a72026`, clean 16-byte ordered drain, zero warnings/errors/fatals; same-seed `UVM_SCOREBOARD_PLANT` detected 16 intended RXDATA mismatches. Guest compiler process ran about 2m10s before link/simulation. Report `build/reports/uvm_apb.txt`, logs `build/uvm_apb/{build,clean,plant}.log`.
- Reused integrated requirement-linked covers 15/15 and primitive controls only at their previously recorded source/scope. Aggregate integrated coverage stays 36/45: the repeated child FIFO full/wrap point remains collapsed by Verilator; timeout full-plus-read remains out of the no-overflow scenario. No overflow case was inserted into that scenario. UVM randomizes payload values only; broader sequence/functional scenario qualification remains open.
- D-117 synthesis, pointer-only proof, docs and primitive controls were not rerun; their production elaboration or test sources remain unchanged apart from the formal-only macro branch in `uart_async_fifo.sv`. No route, JTAG check, programming, flash, full cut, hosted workflows, commit, push or publication. Gate 10 remains blocked by the saved -0.29 ns hold arc, xc7a50t timing data for xc7a35t, unreviewed physical CDC/reset/bundle constraints and no real board capture. Owner sign-off is not recorded. The source digest after this batch is recorded in the private session handoff.
