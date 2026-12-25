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
