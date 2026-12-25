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
