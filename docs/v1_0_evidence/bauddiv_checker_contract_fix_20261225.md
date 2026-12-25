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
