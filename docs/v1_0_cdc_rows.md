<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# v1.0 CDC requirement scope and evidence

This note records the digital CDC contract for REQ-NF-002 and the limits of the evidence. The
reports in `release/v1.0/` from the passing exact-source cut are authoritative. Earlier reports
are retained as history and do not qualify a later source SHA.

## Domain contracts

| Crossing | Contract | Evidence required in the exact-SHA cut |
|---|---|---|
| CTRL and BAUDDIV | Four-phase request/acknowledge mailboxes hold payload through apply acknowledgement. CTRL changes at the specified UART frame boundary. BAUD_PEND clears only after the PCLK-observed acknowledgement. Busy writes coalesce last-write-wins. | Integrated APB/UART simulation at three unrelated clock ratios/phases; mailbox assertions and named clean/must-fail controls; formal mailbox and baud-period proofs. |
| TX and RX FIFO | Gray pointers cross through two destination flops. Each domain uses its local full/empty state. A remote pop does not clear local full before pointer synchronization. RX data and error flags retain order. | FIFO and integrated simulations, independent queue comparisons, named boundary mutants, and the conditional FIFO formal proof. |
| RX timeout restart | Each completed RXDATA read is represented by a finite token FIFO and consumed on a UART tick. Overflow is explicit and asserted. No universal no-overflow guarantee is claimed for arbitrary clock ratios. | Integrated test measures APB-read-completion to UART-restart latency, checks every token, restart count, no overflow and the explicit tested limit; formal proves the finite FIFO properties under its declared clock-progress assumptions. |
| Event delivery | FE, PE, RX_OVR and TX_DONE use finite counted event FIFOs. One destination pop acknowledges one event. A full source queue raises explicit overflow. | Integrated sticky/W1C event checks and event FIFO proof/control; no arbitrary-rate no-loss claim. |
| Reset and RX pin | Reset asynchronously asserts and each clock domain releases after its own two rising edges. `uart_rx` is synchronized before receiver use. | Integrated reset-during-traffic simulation, structural CDC inventory, reset-release proof and RX-pin synchronizer checks. These do not establish analog MTBF or recovery/removal timing. |

## Measured timeout-restart latency

The exact-source candidate qualification packet for `5b1b2a4f8365b33332fdae4861afe548480ccfb1`
measured six accepted reads and six ordered restarts in each of three selected unrelated clock
configurations. The observed maximum per configuration was 361, 335 and 358 UART cycles; each
case checked a limit of 450 cycles, no timeout FIFO overflow and no unmatched restart. These are
observed bounds for that six-token case, not universal protocol bounds or a full phase sweep.
The final cut reruns the integrated test and archives the source-current report; that report is
the qualification record for its SHA.

## Formal scope

The nine requirement-level formal rows are carried by the exact-source v1.0 formal suite and
APB formal report: REQ-ERR-007, REQ-FUNC-004, REQ-FUNC-007, REQ-IF-001, REQ-IF-010,
REQ-IF-012, REQ-NF-002, REQ-RST-001 and REQ-TIM-003. The FIFO component proof assumes both
clocks advance within the harness bound, reset releases deterministically, and blocked local
operations are not requested. It proves digital safety properties within that harness; it is
not a physical metastability, MTBF, unrestricted-frequency or universal no-loss proof.

## Accepted implementation limits

D-114 supersedes the D-036 same-cycle full-RX push exception for the v1.0 asynchronous FIFO:
a PCLK read does not admit a UART-domain push while the UART-local full flag remains set. The
v1.0 claim covers local-domain full/drop and ordered-data behavior, not the older same-domain
exception. The explicitly documented REQ-FUNC-002 method lifecycle appears in `docs/cut_gaps.md`
and `CHANGELOG.md`.

D-035 permits a v1.0 release with Tier 1/2 timing stated as indicative when Tier 3 Vivado timing
evidence is unavailable. Functional Basys 3 captures establish operation at the captured baud
rates; they do not prove target-valid 100 MHz timing closure. The cut records this exclusion for
REQ-NF-003 and makes no target timing-closure claim.
