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
