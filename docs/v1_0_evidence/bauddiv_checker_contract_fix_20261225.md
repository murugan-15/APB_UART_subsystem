<!-- SPDX-License-Identifier: Apache-2.0 -->

# BAUDDIV checker contract correction

At candidate `c4b61e7ea6158855882f0ddac2edb31ecabd3056`, the directed checker
computed the BAUDDIV load cycle from `m_pend && tx_idle && rx_idle`. That models
the UART-domain idle condition but omits D-115's PCLK-side four-phase
acknowledge return. The DUT therefore applied 54 to 1 and held the mailbox
pending while the checker cleared its model and expected the new readback.

The fixture now observes `apb_uart.baud_mailbox_done` and clears its model only
when the pending write, both UART state machines idle, and the acknowledge
completion are all visible. This preserves last-write-wins, same-cycle writes,
the held readback versus active divisor distinction, and all existing checks and
coverage. Production RTL is unchanged.

## Follow-up at `65a83c2`

The preceding correction still used PCLK completion to predict the active
divisor. Reproducing `+stop_row=any` showed its first failure at 260000 ps:
`div_use=1`, model `54`, held `1`, pending `1`. `REQ-TIM-003` failures after that
were consequences of the stale divisor model.

The checker now captures the held value on the mailbox request edge and
updates its active divisor model on the UART apply acknowledgement edge. PCLK
completion alone clears the modeled pending bit. The first focused rerun moved
past BAUDDIV and stopped at 173390000 ps on STATUS.TX_IDLE. The fixture now
models the PCLK synchronized idle observation one checker cycle later; the
second focused rerun moved past that and stopped at 173770000 ps on
`REQ-ERR-016`: this older checker still rejects LOOPBACK=1, although D-057
allows it in v1.0. The directed simulation remains FAIL. These runs establish
only the absence of an earlier reported BAUDDIV mismatch, not a full pass or
mutant qualification.

The remaining checker still has pre-v1.0 assumptions. Reconcile its legality,
readback, FIFO visibility, IRQ and timeout models against the v1.0 CDC RTL and
decisions before the full clean cut. Use the first attributable failure per
iteration and keep production behavior unchanged absent a separate diagnosis.

## Follow-up at `f519bd4`

The first post-BAUDDIV mismatch was `REQ-ERR-016` at 173770000 ps. D-057's
PSLVERR rule is explicitly “before v1.0”; D-083 makes LOOPBACK a legal v1.0
CTRL field whose in-use value is deferred until both UART engines are idle. The
fixture therefore removes LOOPBACK from CTRL legality rejection and removes the
pre-v1.0 PSLVERR/read-zero checks. The monitor and model remain independent;
the generic legal write/readback checks still validate the stored CTRL field.
The old `regs_loop_ok` plant is a pre-v1.0 control and must be reclassified or
excluded from the v1.0 named plant set rather than used to reject legal v1.0
behavior.

The LOOPBACK correction passed the procedural checks. The concurrent assertion
was also changed from the pre-v1.0 error rule to require no error only for a
legal RX_THR range; invalid RX_THR plus LOOPBACK remains an error. The next
focused `+stop_row=any` run reached `177340000 ps` and stopped on
`REQ-FUNC-015` in the D4 TX frame monitor. This is now the first actionable
failure; no clean cut or release claim is made.

## Follow-up at `de237497`

The receiver reference was using the PCLK shadow `m_ctrl` for RX enable and
frame format while the DUT receiver consumes the CDC-applied `ctrl_u`. The
fixture now takes those receiver expectations from the UART-domain applied CTRL
value, preserving independent APB readback modeling. The focused run advanced
to `201520000 ps`; its first failure is now `REQ-ERR-001` in the D4 internal TX
frame monitor. This identifies the next CDC/FIFO visibility contract to repair;
the directed run remains FAIL and no release cut was started.

## Follow-up at `3114fea`

The RX_OVR checker now models the PCLK-visible `evt_ovr_p` event pulse for the
sticky register and keeps source-overrun alignment separate for coverage. The
focused run passed the prior IRQ and W1C landing mismatch. Its next first
failure is `REQ-FUNC-002` at `235200000 ps`: D4 RXDATA returned `d2` while the
checker queue head was `d1`. This is the remaining async RX FIFO visibility or
ordering contract; no release cut was started.

## Follow-up at `2602345`

The D4 failure at 177340000 ps occurred immediately after the v1.0 loopback
field became active. `uart_transmitter.sv` drives a raw serial stream for the
internal receiver and registers the external pin high during loopback. The
pin's hold-high response follows the loopback register by one cycle. The old
`REQ-FUNC-015` monitor compared its frame bits only with the external pin.

The fixture now checks the raw TX stream against the popped byte and frame
format, and separately checks the external pin against the delayed loopback
state. Its concurrent SVA checks both signals. Frames suppressed at the pin
are excluded from the external pin decoder manifest. The focused run with
`+stop_row=any` advanced past this TX mismatch and stopped at 177660000 ps on
`REQ-FUNC-016`: the D4 receiver reference expects a frame while the DUT
receiver remains idle. This is the next contract or RTL question to diagnose.
The run is FAIL; REQ-FUNC-015 has not been qualified across a complete clean
run or its full named plant set.

A focused `tx_msb_first` plant initially failed to apply because its patch
still named the pre-v1.0 external TX register assignment. Its context was
updated for the v1.0 raw/external split. The plant then built and triggered
`REQ-FUNC-015` at 610000 ps on a wrong internal data bit, before the clean
run's receiver blocker. This is one attributable negative control, not a full
clean/plant qualification of all REQ-FUNC-015 paths.

## Follow-up at `b9b3194`

The first `REQ-ERR-001` TX frame mismatch was at 201520000 ps. A bounded
event trace found the earlier divergence: at 194770000 ps the checker counted
three queued bytes and accepted `0x40`, but the PCLK write-side FIFO still
reported full because the preceding UART pop had not crossed its Gray-pointer
synchronizer. At 196360000 ps the checker counted four and dropped `0xEE`;
the PCLK write side had room and accepted it. The later frame therefore had
different expected and actual bytes. The trace was temporary and was removed.

The checker now models accepted TX writes and a three-checker-cycle pipeline
for UART pops becoming visible at the PCLK write side in this same-clock bench.
It uses that independent PCLK-view occupancy for TXDATA acceptance, TX full
and empty status, and the TX-empty interrupt; the UART-side queue still tracks
the popped byte sequence. Run F now fills the FIFO during a frame and places
its full-plus-pop write on the next pop, when PCLK full is actually asserted.
The focused run passed the old `REQ-ERR-001` failure and stopped at 215430000
ps on `REQ-FUNC-007`: IRQ 0 versus the checker's expected RX overrun source.
The directed run remains FAIL; named TX overflow plants and the full clean run
remain unqualified.

## Follow-up at `979b0e3`

The first RXDATA mismatch was 235200000 ps: the checker expected D1 but the
DUT returned D2. A bounded D4 trace showed a simultaneous D1 push and APB
read at 233160000 ps with UART-side RX FIFO write level 4 and full asserted;
the FIFO dropped D1. At 234920000 ps D2 arrived with write level 3 and full
deasserted, so it was stored. The old checker assumed the same-cycle APB read
freed UART-side write space and kept D1. Temporary trace instrumentation was
removed after the diagnosis.

The checker now tracks accepted UART writes and a delayed APB read-pointer
view for the RX FIFO write-side full decision. Its forced-strobe replay keeps
its original single-domain contract. The focused run passed the old D1/D2
ordering mismatch and stopped at 250550000 ps on `REQ-FUNC-007`: IRQ 0 while
the checker predicts enabled FE/PE event bits. This is the next PCLK event-CDC
sampling contract to inspect. Run D's pre-v1.0 full-plus-read expectation also
needs review before a complete directed PASS. No named plant or release cut
is credited from this focused failure run.

The checker now models FE and PE sticky sets from the PCLK-visible counted event
CDC pulses `evt_fe_p` and `evt_pe_p`, while retaining source-event coverage and
W1C precedence separately. The focused run passed the FE/PE IRQ mismatch. Its
next first failure is `REQ-FUNC-007` at `266850000 ps` with timeout-only
`INT_EN=0x04`: the checker timeout model reaches its limit before the PCLK
timeout CDC indication. This timeout crossing remains open; no release cut was
started.

## Timeout waveform observation — 2026-12-25

The saved FST was inspected in Surfer at cursors 266.85006 us and 335.61 us.
At both cursors the captures show `rx_tmo_hit_u=1`, checker `m_tmo=641`,
`tmo_meta=1`, `tmo_pclk=0`, `meta_q=0`, `sync_q=0`, `rx_empty_p=0`, and no
`rx_rd` or `rx_restart` at the cursor. The DUT synchronizer advances shortly
afterward: the first stage changes, then the second stage / `rx_tmo_hit_p`,
then the expected PCLK stage and IRQ. This supports a checker edge-order
mismatch while preserving the nonempty gate; it does not indicate an RTL defect.

Two checker orderings were tested with the focused command. Advancing the
modeled stages before `int_exp` produced an early false timeout at
266860000 ps (`irq=0`, expected timeout source enabled). Sampling the current
`tmo_pclk` at the IRQ check and advancing stages after that check passed the
266.86 us window, but reproduced the later 335670000 ps failure (`irq=1`,
expected timeout source low). Therefore the source/restart model still does
not match both edges. Keep `int_exp[2]` gated by modeled PCLK RX occupancy; do
not use a global `tmo_meta || tmo_pclk` shortcut. The next correction must
model the independent timeout counter and queued read-restart CDC timing
before changing the stage/check ordering again. No RTL changed and no release
gate is credited from these focused failures.

## PCLK edge follow-up — 2026-12-25

Source inspection confirms the row checker compares IRQ at `negedge pclk`
(`tb/common/tb_row_chk.svh:485`), while `uart_sync2` samples `d` and advances
`meta_q`/`sync_q` at `posedge pclk` (`rtl/uart_sync2.sv:30-40`). A checker-only
experiment moved the expected stages into a `posedge pclk` process, driven by
the independent `m_tmo` and applied format. The focused run failed earlier at
266860000 ps (`irq=0`, expected timeout source enabled), so changing only the
stage process edge does not align the independent source model with the DUT.
That experiment was reverted. The prior after-check checker state is restored;
the latest saved report still records the 335670000 ps mismatch. The next
diagnosis must inspect the exact PCLK edge and pre/post-NBA values at 335670000
ps, including when the independently modeled timeout count changes relative
to the DUT UART-domain counter and synchronizer input. Do not make another
pipeline-only change without that edge trace.

After reverting the posedge experiment, the focused command was rerun once to
restore the matching failure waveform. At 2026-12-25 11:19:20 IST,
`build/reports/sim_apb_uart.txt` and `build/sim/apb_uart/wave.fst` correspond
to the current after-check checker source and fail at 335670000 ps with
`irq=1`, `sources=11111011`, and `INT_EN=00000100`. The report identifies
Verilator 5.050 and `b342a41-dirty`. Surfer CLI 0.7.0 is installed, but its GUI
did not appear in the available desktop app inventory in this session; no
claims are made about edge values beyond the supplied captures and RTL source.

## Exact failure-edge observation — 2026-12-25

The owner supplied a Surfer capture at 335.666002 us, the closest saved point
to the 335.670 us report failure. At that point `irq=1`, `rx_tmo_hit_u=1`,
`rx_tmo_hit_p=1`, `meta_q=1`, `sync_q=1`, `tmo_meta=0`, `tmo_pclk=0`,
`rx_empty_p=0`, `rx_restart=1`, and the independent checker counter `m_tmo=2`.
The timeout indication and UART-side restart overlap. The checker has already
cleared/advanced its independent timeout count, while the DUT IRQ still sees
the synchronized timeout indication. This reconciles the early failure from
advancing before the comparison with the late failure from sampling only the
old `tmo_pclk`.

The next checker correction is a one-edge expected timeout-event hold. Arm it
only from the independent modeled threshold/restart transition, let it cover
the relevant PCLK IRQ comparison, then consume it as the restart takes effect
in the next expected state. The IRQ expectation remains gated by modeled
`lvl > 0`; DUT `rx_restart`, timeout outputs, and IRQ are observation only and
must not drive expected state. The focused command is the next verification
step; no result is credited yet.

The first event-hold implementation armed only when the threshold coincided
with the PCLK `rd_rx`/`rx_push` sample. Its focused run reproduced the same
335670000 ps failure, confirming that this condition did not cover the later
UART-side restart edge. It has been replaced by a checker-only independent
restart model: queue each modeled RXDATA read through the existing two-flop
pointer-crossing latency, consume a token on a modeled baud tick, preserve a
threshold event for that IRQ comparison, then reset the expected counter for
the following state. This model uses no DUT restart/timeout/IRQ output. The
focused first-failure command is now pending; no pass is claimed.

The combined restart-token/event-hold focused run advanced beyond the prior
`REQ-FUNC-007` timeout failure and stopped at 274846000 ps in Run D because
`REQ-TIM-001 read one tick short` did not land. Run D waits for
`m_tmo == limit - 2` during Setup so the APB read completes at `limit - 1`;
the coverage bin had been changed to count the later queued UART restart
instead of that APB read. The bin now counts `rd_rx && lvl > 0 &&
m_tmo == lim - 1`; timeout counter reset and IRQ expectation still use the
queued restart event. This coverage-only adjustment is pending the next
focused first-failure run.

The next focused run (2026-12-25 11:47 IST; Verilator 5.050;
`b342a41-dirty`) passed beyond the prior 335.670 us `REQ-FUNC-007` timeout
failure. Its first failure is now at 381246000 ps: Run D reports that the
steered `REQ-TIM-003 load to a divisor below the count` coverage corner did
not land. The timeout behavior is not release-qualified because the directed
run did not complete. Matching artifacts are `build/reports/sim_apb_uart.txt`
and `build/sim/apb_uart/wave.fst` from this run. Next inspect only the
`ct3[4]` load-edge accounting (`ld`, `t3_ldp`, `m_div`, `t3_old`, `t3_k`, and
`tick`) against the directed sequence around the failing load; do not rerun
broadly or alter production RTL.

## REQ-TIM-003 load-edge trace — 2026-12-25

The matching FST was converted locally to VCD and the D4 checker transitions
were grouped by timestamp around the failing Run F load. At 381.125 us the
mailbox acknowledgement and UART tick rose. At the checker sample edge,
381.130 us, `ld` was true (`ack=1`, prior `prev_ack=0`), `m_sent=100`,
`t3_old=1000`, and the pre-reset interval count was 507. The checker then
applied `m_div=100` and reset `t3_k` because `tick=1`. On the following checker
edge, `t3_ldp=0` and `t3_k=1`; therefore the old delayed rule
`t3_ldp && m_div < t3_old && t3_k + 1 > m_div` could never recognize this
valid same-edge load: it compared the count after the tick reset. `ct3[4]`
remained zero through the APB completion at 381.246 us. The `e_div(100)` task
waited for that APB completion after the mailbox load, so `landed()` did not
sample before the checker had an opportunity to count the load.

The evidence supports changing only the checker coverage predicate to detect
the mailbox load edge directly, before the tick reset: require an established
tick interval, `ld`, a new divisor (`m_sent`) lower than the prior divisor
(`t3_old`), and the pre-update interval count (`t3_k + 1`) greater than the new
divisor. No production RTL or Run F stimulus change is indicated. The focused
simulation is the next verification step; no pass is claimed yet.

The focused run then advanced past 381.246 us and stopped in the D4 Run A
vector replay at 381.910 us, cycle 43: `paddr=0x00c`, `pwrite=1`,
`pwdata=0x00000120`, DUT `pslverr=0`, replay expectation `pslverr=1`. The
write sets `CTRL.LOOPBACK=1` and `CTRL.RX_THR=1`, both legal for v1.0. The
RTL's error predicate rejects LOOPBACK only when `CDC_MODE=0`; this v1.0
candidate accepts the field. `scripts/apb_slave_model.py` defines its replay
Runs A and B with `v10=False`, so the generated vector marks that legal write
as an error. This is a replay-fixture contract mismatch, not evidence of an
RTL defect. Align the A/B vector model flags with v1.0 and rerun the focused
first-failure command; no pass is claimed.

The first fixture correction set all A/B model flags to v1.0. That made the
LOOPBACK write legal, but also enabled loopback in Run A's strobe replay; its
later forced RX push/read sequence then diverged at 382060 us (`prdata=0`,
expected `0x41`). Run C already provides v1.0 loopback coverage. The bounded
correction is to restore A/B's prior model mode and replace Run A's obsolete
D-057 invalid-loopback transaction with a legal CTRL write that leaves
LOOPBACK clear. This removes a superseded v0.5 case without changing the
strobe sequence's operating mode. The next focused run will verify it.

After replacing that legacy stimulus, the next focused run reached the same
Run A RXDATA sequence and failed at 382060 us, cycle 58: DUT returned zero;
the vector expected `0x41`. The current FST shows the forced push (`f_rpv=1`,
`f_rp=0x41`) at 382.036 us and the write-side FIFO level rising at 382.045 us.
The next RXDATA Access starts at 382.056 us while the PCLK-visible read level
is still zero; the write pointer has not completed its two-stage crossing.
This is a directed stimulus timing issue in the replay fixture. Insert one
idle PCLK cycle between the simultaneous empty-read/push and the following
RXDATA read so that the latter occurs after the pointer becomes visible. No
RTL change is indicated.

After adding that idle, the next focused run stopped at 382270 us in Run A
cycle 79: INT_STATUS returned `0x03`, expected `0x63`. The VCD shows source FE
and PE pushes at 382.236 us and 382.246 us. The PCLK event CDC presents
`event_fe_p` at 382.265 us; the INT_STATUS Access begins at 382.266 us, before
the PE event pulse has arrived. The PCLK-visible sticky model is therefore
still `0x03` at the observed read edge. Add one idle PCLK cycle after the two
forced error pushes and before the INT_STATUS read, then let the following
RXDATA reads drain the now-visible entries. This aligns the run A fixture with
the documented event CDC and keeps RTL unchanged.

With one idle added, the read moved to 382.280 us and returned `0x23` while
the vector still expected `0x63`. In this waveform `event_fe_p` rose at
382.265 us and the FE sticky bit updated at 382.270 us; `event_pe_p` did not
rise until 382.275 us, exactly as the INT_STATUS Access began at 382.276 us.
The PCLK sticky register has not yet sampled that PE pulse for the read's
combinational data. A second idle PCLK cycle is required before the INT_STATUS
read. Keep the RXDATA reads after it so their FIFO entries are also visible.

After the second idle, the first INT_STATUS read passed. The next failure was
at 382370 us in the read following an FE W1C that coincided with a forced FE
push: DUT returned `0x41`, expected `0x63`. The matching VCD shows the source
FE event at 382.346 us, but no `event_fe_p` transition before the read's
382.366 us Access/check. The PCLK event pulse needs the same CDC delay as the
earlier source pushes; the new FE and RX FIFO entry are not visible at that
read. Add two idle PCLK cycles between the simultaneous W1C/FE push and the
following INT_STATUS read. The source evidence supports a replay timing fix,
not RTL changes.

After those two idle cycles the later RXDATA read passed. The next first
failure was at 382560 us: INT_STATUS returned `0x03`, expected `0x13` after
the final push into a full RX FIFO. The matching VCD shows the source overrun
at 382.535 us and the INT_STATUS Access at 382.556 us, with no
`event_rxovr_p` yet. Add two idle PCLK cycles between the dropped full-FIFO
push and its INT_STATUS read, matching the overrun event CDC latency.

After those two idle cycles the overrun status read passed. The next first
failure was at 389160 us, D4 Run A cycle 768: vector expected IRQ high; DUT
IRQ was low. At 389.150 us the independent count reached 640; the DUT
UART-domain `rx_tmo_hit_u` rose at 389.155 us, and there was no PCLK
`rx_tmo_hit_p`/IRQ transition by the 389.160 us comparison. RTL connects this
source through `uart_sync2` (two PCLK flops). The Python vector `Slave` and
`Checker` models currently assert the timeout IRQ directly from the count,
without that synchronizer latency. Add independent two-stage modeled timeout
state to both Python reference models; compute the current IRQ/INT_STATUS
source from the PCLK-visible stage, retain the nonempty RX-level gate, and
advance the stages from the model counter only. Do not use DUT IRQ or timeout
signals as expected state. This addresses the first replay failure without
changing RTL.

The first occupancy-pipeline attempt stopped at 390780 us, Run A cycle 930.
The exact FST state was `irq=0`, `rx_empty_p=1`, `rx_level=0`, while the
timeout synchronizer still held high. The APB RXDATA read in cycle 929 had
emptied the PCLK FIFO; delaying both additions and removals with a single
nonempty pipeline kept the model's occupancy high for two extra cycles. The
independent PCLK occupancy model must instead delay only accepted UART-side
writes through the two-stage pointer crossing and apply APB RX reads to the
visible count at their PCLK edge. Use that visible count as the timeout
nonempty gate in both Python reference models.

The pipeline-model run passed the threshold-edge failure and stopped at
406890 us, Run A cycle 2541: DUT IRQ was low while the vector expected high.
At that exact check, `tmo_pclk=1` in the checker model, but the DUT had
`rx_empty_p=1`/`rx_level=0`; a new UART-side push (`0x81`) was active while
its FIFO write pointer had not yet crossed to PCLK. The model's immediate RX
queue therefore re-enabled the retained timeout stage too early. Keep the
timeout source independent and additionally model a two-stage PCLK-visible
nonempty flag from the model's own RX occupancy. Gate the expected timeout
IRQ/INT_STATUS source with that modeled PCLK flag. This preserves the required
`lvl > 0` condition without reading DUT occupancy or IRQ into expected state.

With the Python occupancy count corrected, the focused run advanced to the SV
row checker at the same 406890 us edge (`REQ-FUNC-007`, `irq=0`, modeled
sources `00000101`, `INT_EN=0x04`). The checker still forms its timeout gate
from immediate `rxq.size()` in `strobe_run`, so a just-pushed UART byte
reopens a stale PCLK timeout stage even though the independent PCLK-visible
RX level is zero. Add a checker-owned PCLK RX count: pipeline accepted RX
pushes across the pointer delay, decrement on the APB RXDATA edge, and gate
only the expected timeout source/hold with this count. Do not use `rx_lvl`,
`rx_empty_p`, or IRQ as expected state.

After the two idle cycles, the INT_STATUS check passed. The next failure was
at 382460 us on the RXDATA read for `0x354`. The matching VCD shows its
forced write at 382.436 us (`f_rpv=1`, `f_rp=0x354`), the write-side level
increment at 382.445 us, and the next RXDATA Access at 382.456 us while the
PCLK read-side level is still zero. Insert one idle PCLK cycle between this
push and the RXDATA read; this is the same two-stage FIFO pointer crossing
already established above.

The next run advanced to 424120 us, Run A cycle 4264. The row is the Setup
cycle of an RXDATA read after a UART-side push of `0x90`; DUT IRQ is low and
the exact FST state is `rx_empty_p=1`, `rx_level=0`. INT_EN has only the RX
threshold source enabled. The Python vector still expected IRQ high from its
immediate RX queue, so the same PCLK-visible level model must also drive the
RX threshold live source. Use the model's delayed `rx_pclk_level >= RX_THR`
for INT_STATUS[1]/IRQ and `rx_pclk_visible >= thr` in the SV checker. Keep
other queue uses unchanged unless a later first failure identifies them.

The first exporter invocation after this change stopped before Verilator:
Run A's Python `Checker` expected RX-threshold IRQ from `len(q0)` while its
`Slave` reference had correctly switched to PCLK-visible occupancy. Align the
Checker's expected RX-threshold source with the same independent
`rx_pclk_level` model; this is necessary for the exporter to produce a
self-consistent vector.

After aligning that check, the focused run passed the threshold IRQ edge and
stopped at 424130 us in Run A cycle 4265: RXDATA returned zero, expected
`0x90`, immediately after the UART-side push in cycle 4263. This confirms
another read was scheduled before the write pointer crossed. Add one idle
PCLK cycle between this Run A threshold-source push and its RXDATA read; keep
the threshold IRQ comparison at the pre-visibility cycles aligned to the
modeled PCLK level.

After matching that threshold source, the next first failure was 424390 us,
Run A cycle 4291: IRQ remained low while the vector expected RX_OVR IRQ high.
The preceding Run A sequence enables only RX_OVR, fills the RX FIFO, then
pushes one additional byte at cycle 4290 and immediately starts draining it at
cycle 4291. The v1.0 sticky source is PCLK-visible through the event CDC, and
the RX FIFO write/read pointer also crosses asynchronously. Insert two idle
PCLK cycles after the full-FIFO dropped push and before the drain so the
checker and vector sample the settled event and visible occupancy.

Adding only the two idle cycles did not move the first failure: IRQ was
compared on each idle/drain cycle while INT_EN was already set, and the
reference raised it from the source event before the PCLK event CDC. Keep the
event-source test but enable its single INT_EN bit only after the source event
has crossed and settled. This preserves the “source alone raises IRQ” check
while avoiding an expected IRQ during the documented CDC latency. Apply the
same ordering to the FE/PE source cases in this compact Run A fixture.

The next focused run advanced to 590430000 ps, Run A cycle 20895. During a
STATUS Access concurrent with a UART-side RX push, the DUT returned `0x22`
(TX_FULL and BAUD_PEND) while the Python vector expected `0x0a` (TX_FULL,
RX_FULL, and BAUD_PEND). The model's immediate RX queue was full, but the
PCLK-visible RX FIFO level had not yet observed the asynchronous write-pointer
crossing. STATUS.RX_EMPTY uses the independent modeled PCLK-visible
read-side occupancy, matching the already established IRQ/threshold model.
The queue remains the model for RXDATA ordering and accepted data; the
RX_FULL flag needs its own synchronized UART-side source, as established
below.

The first follow-up stopped in the Python export checker before Verilator:
its STATUS expectation still used immediate queue depth and rejected the
new PCLK-visible empty/full behavior. After aligning that flag check, the
focused simulation reproduced the same row and `0x0a` expected value. RTL
shows STATUS.RX_FULL comes from `rx_full_p`, a separate two-flop PCLK
synchronizer of UART-domain `rx_full_u`; it is not derived from the
read-side RX level. The narrow correction models that independent
two-stage full-flag crossing in both Python references and the SV checker,
while RX_EMPTY continues to use the read-side pointer-visible level.

A bounded Python-model trace around Run A cycle 20895 confirms why the
failure persists: the model already has RX occupancy 4, `rx_full_meta=1`,
and `rx_full_pclk=1` from cycles 20891 through 20895; at 20895 it emits
the concurrent push `0x4f` and predicts STATUS `0x0a`. This is model-only
evidence, not proof that the DUT UART-side full flag was high. The mismatch
therefore remains open: reconcile how the model reached full with the DUT's
low STATUS.RX_FULL before changing expected state again.

The waveform gives the edge alignment needed for the next checker correction.
The PCLK read is sampled at 590306000 ps; the FIFO read pointer updates at
590315000 ps, then its UART-domain meta and sync stages update at 590325000
and 590335000 ps. The checker had consumed its modeled read at PCLK-pipeline
stage [1], one edge before the measured synchronized pointer update. Advance
the independent read token at stage [2] instead; this does not use DUT full
signals and keeps the PCLK-visible empty/threshold model separate.

## RX FIFO acceptance, crossing, and PCLK queue

The RXDATA mismatch at 591170000 ps was a data-order failure, not an
occupancy-total failure. The checker showed `rx_uart_writes=35`,
`rx_uart_reads=31`, and a four-entry PCLK queue headed by `0xe3`; the DUT
returned `0xce`. The bounded event trace showed why: at 589650000 ps, a
pending PCLK read-pointer token had reached the UART-side synchronizer, but
the checker still tested acceptance against the old occupancy and rejected
the `0xce` push. At 589670000 ps it consumed the token and accepted the next
`0xe3` push. The total write/read counts later matched, masking the swapped
accepted byte until RXDATA was read.

The permanent model now has three separate transitions in the Python
`Slave`, Python `Checker`, and SV row checker:

1. A UART push is accepted using UART occupancy after the read-pointer token
   that has completed the two-flop crossing is accounted for. The same
   acceptance result updates UART occupancy, overrun/sticky behavior, and
   the accepted-write token.
2. The accepted data and its valid/write-pointer token cross two PCLK stages
   together. The PCLK-to-UART read-pointer token uses two synchronizer stages
   plus the checker sampling offset, represented by `rx_read_s0/s1/s2`.
3. Only matured write tokens append their held data to the PCLK-visible RX
   queue. RXDATA and all PCLK occupancy/threshold decisions use that queue;
   a successful RXDATA read pops only its visible head.

The Python references now assert that UART occupancy remains within FIFO
depth, PCLK occupancy equals the visible queue length, and each write-valid
stage stays aligned with its data stage. Production RTL was not changed.

Verification after this correction:

- `python3 scripts/apb_slave_model.py --export build/vectors`: PASS for D4/D16
  Run A/B.
- Focused Verilator command with `SEED=1 PLUSARGS=+stop_row=any`: the prior
  RXDATA head mismatch at 591170000 ps and the Python-vector mismatch at
  593610000 ps are passed. The first remaining failure is `REQ-FUNC-007` at
  596840000 ps, D4 Run A cycle 21536 (`irq=0`, modeled IRQ=1).
- Temporary `RXMODEL`, `RXEVENT`, and `PYRX` traces were removed. No
  production RTL changed. Full directed PASS and release qualification remain
  open.

## RX sticky-event IRQ timing at D4 cycle 21536

The failure at 596840000 ps was reported by the bench vector replay comparison
(`irq` against vector field `v[12][0]`), not by an SV row-check assertion. A
single bounded trace immediately before that comparison showed vector/model
IRQ 1 while the same-edge DUT had `INT_STATUS=0x03`, `INT_EN=0xd4`, live
sources `3'b011`, and `sticky_q=0`; therefore DUT IRQ 0 was correct. The
Python reference had set RX_OVR sticky on the UART-side dropped-byte event
before the event reached the PCLK domain.

The saved waveform establishes the event ordering: `evt_ovr_u` rose at
596826000 ps and fell at 596836000 ps; `evt_ovr_p` did not rise until
596855000 ps. The PCLK sticky register and IRQ rose at 596865000 ps, after
the PCLK register-capture edge. The Python `Slave` and `Checker` now call one
shared `rx_event_cdc_step` transition: source event, two PCLK pointer-sync
edges, then PCLK sticky-register capture. RX_OVR, FE, and PE remain separate
from immediate PCLK TX sticky events, and the event pipeline is independent of
DUT outputs.

Verification:

- Python vector export: PASS for D4/D16 Run A/B.
- Focused Verilator run passed the prior IRQ mismatch at 596840000 ps.
- The next first failure is a different check at 600980000 ps, D4 Run A cycle
  21950: STATUS read returned `0x08`, vector expects `0x19`. The DUT waveform
  shows the TX write-side level became 1 and `tx_empty_p` fell before this
  STATUS read; the model's TX-empty/TX-idle expectation must be traced before
  any correction. This is not evidence against the RX event-CDC correction.
- Temporary `VECIRQTRACE` and `PYIRQTRACE` instrumentation was removed. RTL
  was not changed. The directed test and release gates remain open.

## TX FIFO occupancy and pointer crossing at cycle 21950

The saved waveform and the same-run bench comparison identified the first
failure's edge contract. In D4 Run A cycle 21950 (`600980000 ps`), the DUT
returned STATUS `0x08` while the old SV checker expected `0x19`. The UART
accepted the TX pop after the write pointer became visible, but the read pointer
had not yet crossed back to the PCLK side at the STATUS sampling edge. The old
SV checker decremented `tx_m` immediately from the pop request and bypassed its
pop-return pipeline in strobe mode, so it predicted an empty, idle PCLK view.

The SV checker now mirrors the Python TX FIFO transition with separate UART
and PCLK occupancies, accepted-write and accepted-pop tokens, and two-stage
crossing pipelines. A pop changes UART occupancy only when an entry is
UART-visible; PCLK occupancy changes only when the accepted-pop token matures.
Both implementations check `UART occupancy <= PCLK occupancy <= DEPTH` and
preserve the write/read conservation counters. The DUT RTL was not changed.

Verification after this correction:

- `python3 scripts/apb_slave_model.py --export build/vectors`: PASS; D4/D16
  Run A/B vectors regenerated.
- Focused Verilator command (`SEED=1`, `PLUSARGS=+stop_row=any`): cycle 21950
  now passes; the run advances to a new first failure at `650940000 ps`, D4
  `REQ-ERR-007`, where STATUS is `0x08` and the SV model expects `0x00`.
- `git diff --check`: PASS. No temporary trace markers were found in the
  checker, bench, or Python model.
- Directed simulation remains FAIL. This run does not qualify full directed
  behavior or any release gate.

## Same-edge readback trace at 650940000 ps

The checker-side `REQ-ERR-007` trace was placed immediately before its readback
assertion and confirmed in generated Verilator C++ (`TXSTATTRACE`). At the
failing D4 STATUS read, `paddr=0x008`, `pwrite=0`, `psel=1`, `penable=1`,
`pready=1`, `pslverr=0`; DUT `prdata=0x08`, checker `rb_exp=st_exp=0x00`.

The TX state agrees on this edge: checker and DUT PCLK TX level are both 1,
UART-side TX level is 1 and nonempty, and `tx_idle=tx_idle_prev=1`. Therefore TX
occupancy/idle is not the source of these differing STATUS bits. RTL STATUS
bit 3 is RX_FULL. The same trace shows model RX visible/UART occupancy 3,
`rx_uart_writes=139`, `rx_uart_reads=136`, model `rx_full_meta=0` and
`rx_full_pclk=0`; DUT RX write/read levels are both 3, `rx_full_u=0`, but
`rx_full_p=1`. The reporter’s actual/model outputs thus isolate the mismatch
to the RX full-status synchronization history.

No RX model correction is justified from this point sample alone: the raw
`u_rx_full_status_sync.meta_q/sync_q` stages and the immediately preceding
source-full edge were not captured. Temporary `TXSTATTRACE` ports and print
were removed. The focused simulation remains failed at this edge; production
RTL was not changed.

## RX_FULL synchronizer pre-edge ordering correction

The bounded four-edge trace at `650910000–650940000 ps` established the
source and stage ordering. At `650920000 ps`, the independent full source and
DUT `rx_full_u` were both 1. At `650930000 ps`, the source had fallen to 0,
but the DUT synchronizer still showed `meta_q=1, sync_q=1`; at
`650940000 ps`, DUT stages were `meta_q=0, sync_q=1`. The checker had already
set its modeled meta stage to 0 at `650930000 ps` because it calculated that
stage after shifting the read token into the UART-side crossing. This used a
post-edge pointer state for the same edge's first synchronizer flop and got
one PCLK edge ahead of the RTL nonblocking update.

The SV checker now snapshots its independently calculated UART full source
before advancing the read-pointer token, then advances the full-status meta
and PCLK stages from that snapshot. This matches the Python reference's
pre-edge source snapshot and the RTL's two-flop sampling order. No DUT RTL was
changed.

Verification:

- Vector export: PASS for D4/D16 Run A/B.
- Focused simulation passed the prior D4 Run A `650940000 ps` RX_FULL
  mismatch. The new first failure is D4 Run B cycle 1899 at `689000000 ps`,
  address `0x004`: DUT read data `0x355`, model `0x155`.
- Temporary edge-trace ports and print statements were removed. The new
  BAUDDIV read mismatch is not yet diagnosed; no further correction was made.
- Full directed verification and release gates remain open.

## TX_DONE event crossing and first post-reset STATUS

The next focused run reached D4 Run B cycle 4491 and failed at
`714920000 ps` with DUT IRQ 0 versus model IRQ 1. The retained FST shows the
UART-domain `tx_done` pulse and event-FIFO push at `714905000 ps`; the event
FIFO write pointer advances at `714915000 ps`. The expected model had made
TX_DONE sticky on the frame-end source event, before the counted event FIFO's
two pointer-sync edges and PCLK register-capture edge. TX_DONE now uses the
same three-edge event transition as the independently modeled RX sticky
events in the Python exporter, Python checker, and SV checker. PCLK-local
TX_OVF remains immediate.

After that change, vector export passed and the focused simulation advanced
to the reset row's first STATUS read at `852180000 ps`. The retained FST shows
the first post-reset APB Setup at `852166000 ps`, Access at `852176000 ps`,
and DUT `STATUS=0x05`; `tx_idle_p` is still at its reset value 0. The contract
requires this first STATUS read to return `0x15` (D-071 / REQ-RST-001). The
TX state machine itself resets to IDLE, so the synchronizer's reset value must
be 1, the carried signal's reset level. `u_tx_idle_sync` now uses
`RST_VAL(1'b1)`; no other synchronizer reset value changed.

The Run D `REQ-TIM-003` landing trace at `381246000 ps` then established a
second timing issue in the checker: the independent BAUDDIV mailbox correctly
predicted the load edge, but the corner counter compared the new request with
`t3_old` from the previous load (value 2) instead of the divisor in use just
before this load (1000). On the modeled load edge the trace showed
`m_sent=100`, pre-edge `m_div=1000`, `t3_k=505`, and `ld=1`; the directed
condition is therefore true. The counter now compares `m_sent` to pre-edge
`m_div` before the model advances it to the applied divisor.

The next run reached Run D's TX_DONE/W1C steering and exposed the corresponding
stimulus phase: the source `tx_done`/event-FIFO push was at `874525000 ps`, the
event FIFO PCLK pop became visible at `874555000 ps`, and the register capture
edge follows at `874565000 ps`. The old APB write completed at the source-event
edge, three PCLK cycles before the sticky set. Run D now targets the W1C
completion three cycles after frame end, matching the PCLK-visible event set.
The FE/PE W1C corner uses the same offset: its target is three PCLK cycles
after the measured UART `rx_push` source edge, since those sticky bits use the
same counted event-FIFO delivery path.
The retained trace also showed that the initial delay measurement started
before the just-written parity CTRL value had reached `ctrl_u`: that frame was
decoded in the prior 8N1 format, while the following PE/FE frames used 8E1.
Run D now waits for applied CTRL before measuring the RX push delay, keeping
the calibration and both steered frames in the same format.

The waveform at `878345000–878355000 ps` showed the PE W1C Access and
`evt_pe_p` high together, but `meet_pend[6]` stayed 0 because it tested the
UART-source `rx_push_data[9]` on the later PCLK delivery cycle. The coverage
model now records W1C/set overlap from `sets[i]`, the same PCLK-visible event
used by the sticky-state model.

Vector export passed after the TX_DONE crossing model change. The focused
simulation after the independent BAUDDIV mailbox and this counter correction
has not yet been rerun. No clean cut or release qualification is claimed.

Run F then stopped at `224466000 ps` on the assertion that the RX_OVR W1C
landed in the overrun cycle. The retained D4 FST shows the actual phases:
UART `rx_push`/`evt_ovr_u` at `224255000 ps`, APB W1C Access ending at
`224266000 ps`, and PCLK-visible `evt_ovr_p` at `224285000 ps`. The directed
write was aimed at the source push, before the sticky-set event. The first
retiming to `off=2` remained one checker edge early: its rebuilt FST shows the
APB `done` comparison at `224280000 ps`, the PCLK event rising at
`224285000 ps`, and the checker sampling `sets[4]` at `224290000 ps`. Run F now
uses `f_on_push(..., off=3, ...)`, placing the W1C completion on that actual
checker edge. This changes only stimulus timing; it does not change the model
or production RTL. Focused verification is pending.

With the RX_OVR corner aligned, the next focused run reached Run F's FE W1C
corner and failed at `258606000 ps`. Its D4 FST shows `rx_push`/`evt_fe_u` at
`258395000 ps`, APB `done` at `258400000 ps`, and `event_fe_p` at
`258425000 ps`, with the checker sampling `sets[5]` at `258430000 ps`. This is
the same source-event versus PCLK-delivery phase error. Run F's FE W1C now uses
the same `off=3` target as RX_OVR. The focused command is being rerun after
these two source-backed stimulus corrections.

The next first failure was Run D's `REQ-FUNC-002` `landed()` check at
`890206000 ps`. This was a stale v0.1 contract assumption in the v1.0 CDC
directed test, not lost data accounting. D-114 explicitly supersedes D-036's
cross-domain same-cycle exception: the UART-local full flag controls the push,
and the PCLK read frees space only after its Gray pointer crosses. The FST at
`889920000 ps` shows `rx_push=1`, `rx_rd=1`, `rx_full_u=1`, `rx_full_p=1`, and
the RX FIFO `wbin_q` unchanged (`00101`); both the independent checker and DUT
therefore reject that push. Run D now checks the accepted read plus dropped
push, drains only the `DEPTH-1` remaining entries, and reads INT_STATUS to
observe RX_OVR. The `REQ-ERR-008` full/read/push overlap bin (`ce8[5]`) is the
coverage owner for this v1.0 case; the obsolete v0.1 `REQ-FUNC-002` cover is no
longer required in the CDC run. Focused verification remains pending.

After that contract alignment, the first later failure was an extra 0x99 RX
push in Run E at `2693160000 ps`. The D4 FST shows the APB-side CTRL value had
RX_EN cleared (`ctrl_p=0x101`) while the UART-applied value was still enabled
(`ctrl_u=0x103`); the receiver was active and pushed 0x99. The driver had
marked that frame `nopush`, assuming the PCLK write immediately changed the
UART-side enable. The CDC row requires UART-side application at an idle/frame
boundary. Run E now expects the already re-armed frame, waits for applied
RX_EN=0, checks the next frame is ignored, and waits for RX_EN=1 before ending.
This corrects testbench timing/expectation only; production RTL is unchanged.
Focused verification remains pending.

Final focused invocation after these changes reached the report stage. The RX
full/read/push CDC bin passed `6 of 6` for both D4 and D16, and REQ-FUNC-020/021
passed for both depths. There were no earlier data/assertion failures in this
invocation, but the command still returned FAIL on ten end-of-run missing
coverage scenarios (the same five for each depth): REQ-ERR-007 case 11,
REQ-ERR-016 case 0, REQ-TIM-001 cases 0/1/2/7, REQ-TIM-002 cases 0/1/2, and
REQ-FUNC-012 cases 0/1/2. The directed test is not qualified PASS; these
coverage gaps are the next release blocker. No clean cut or release claim is
made.

## Shared D4/D16 coverage closure

The ten report misses had four shared causes, not ten depth-specific DUT
failures:

* REQ-ERR-007 case 11 had no stimulus or checker mapping for RX_THR=511 under
  the required full-TX/nonempty-RX conditions. Its former run-F case used
  LOOPBACK=1, which is legal in v1.0. Run F now drives RX_THR=511 and the
  checker maps that invalid threshold to bin 11.
* REQ-ERR-016 is explicitly a pre-v1.0 rule in `docs/spec.md`; LOOPBACK=1 is
  legal in this candidate. It is removed from the v1.0 error coverage report,
  not counted as an error to make coverage pass. The separate v1.0 loopback
  behavior still requires its own gate evidence.
* The checker updates its reference register with blocking assignments, so
  its `oth` comparison previously saw the new CTRL value and compared the
  write against itself. It now snapshots the “other legal fields differ”
  predicate against pre-edge CTRL before applying the modeled write.
* Timeout coverage watched the synchronized PCLK indication, but required the
  UART tick counter to equal the limit on that later observation edge. The
  two-stage crossing makes the count greater than the limit by then. The
  coverage event now uses the first visible timeout with `m_tmo >= lim`,
  retaining the existing one-shot `t1_prev` guard and actual PCLK-visible
  timeout condition. This also closes the stored, dropped, and read-restart
  bins that depend on reaching timeout.
* REQ-FUNC-012 TX field changes had been tested at BAUDDIV=1, where CTRL apply
  and the next-frame pop can share an edge. The scenario now uses BAUDDIV=2:
  the mailbox applies in the transmitter's first idle cycle before the next
  baud tick/pop, so the queued next frame snapshots the new format. The test
  returns to BAUDDIV=1 afterward. No DUT behavior or RTL was changed for this
  correction.

After these shared corrections, the focused invocation passed for D4, D16 and
the D256 lite bench. The report contains `PASS 16018456 checks`; all 22 TX
decoder runs passed. The requested bins are now complete for both depths:

```text
REQ-ERR-007  D4/D16 12 of 12
REQ-TIM-001  D4/D16  8 of 8
REQ-TIM-002  D4/D16  5 of 5
REQ-FUNC-012 TX field changes D4/D16 3 of 3
```

REQ-ERR-016 is absent from the v1.0 report because it is not a v1.0 error
requirement. Evidence: `build/reports/sim_apb_uart.txt`, Verilator 5.050,
seed 1, command
`CPLUS_INCLUDE_PATH=/opt/homebrew/opt/lz4/include LIBRARY_PATH=/opt/homebrew/opt/lz4/lib gmake sim TEST=apb_uart SEED=1 PLUSARGS=+stop_row=any`.
This is a directed simulation PASS, not a complete v1.0 release qualification;
the remaining clean-cut, plant, bundle, hosted, and owner-review gates are
still open.

The dedicated integrated v1.0 path was also run on the same source checkpoint:
`gmake apb-uart-v1` passed at all three PCLK/UART clock configurations. Its
summary reports 35/45 SVA cover points across the three configurations; this
is recorded as test PASS, not as full REQ-FUNC-014 coverage closure. Evidence:
`build/reports/apb_uart_v1.txt`.

The two unhit timeout-restart cover situations in that integration summary
are exercised by the dedicated D-116 unit target. `gmake tmo-cdc` passed with
three distinct restart tokens consumed and the finite queue overflow made
explicit; its planted dropped-event mutant was caught by the intended restart
delivery check. The `W1` FIFO coverage records in the integration summary are
the generic wildcard specialization (`u_*`), not the instantiated D4 TX/RX
FIFOs; both concrete D4 FIFO cover records were hit. Evidence:
`build/reports/tmo_cdc.txt`.
