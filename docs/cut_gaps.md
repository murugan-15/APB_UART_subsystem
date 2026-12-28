<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Cut gaps

The requirement methods a release cut states as not yet evidenced, instead of claiming them (D-101). `scripts/cut_check.py`
refuses a cut whose rows of that cut have a required method with neither current evidence nor a row here, and a row
here whose gate is one the cut must close (v0.1: Gate 6, v0.5: Gate 8, v1.0: Gate 11). Generated from `docs/spec.md` by
`python3 scripts/cut_gaps.py --cut <cut>` (`make check-docs` refuses a stale file): one row per method of a row of the
cut that the cut does not define, its gate and reason fixed per method in the script; read by a second reader when the
cut is prepared, and listed in the cut's CHANGELOG limitations.

Cut: v1.0

| Row | Method | Gate | Owner | Reason |
|---|---|---|---|---|
| REQ-FUNC-002 | sim | limitation D-114 | owner | REQ-FUNC-002: D-114 supersedes D-036 for v1.0 RX FIFO crossings. A same-physical-interval PCLK read and UART-domain push does not guarantee admission while the UART-local full flag remains set; this cut makes no v1.0 simulation or SVA claim for the older same-domain full-pop exception. Cross-domain FIFO order and full/drop behavior remain covered by the current REQ-IF-005 and REQ-NF-002 evidence. |
| REQ-FUNC-002 | assertion | limitation D-114 | owner | REQ-FUNC-002: D-114 supersedes D-036 for v1.0 RX FIFO crossings. A same-physical-interval PCLK read and UART-domain push does not guarantee admission while the UART-local full flag remains set; this cut makes no v1.0 simulation or SVA claim for the older same-domain full-pop exception. Cross-domain FIFO order and full/drop behavior remain covered by the current REQ-IF-005 and REQ-NF-002 evidence. |
| REQ-NF-003 | script | limitation D-035 | owner | REQ-NF-003: no target-valid XC7A35T place-and-route timing-closure claim is made. The owner accepted the documented Tier 1/2 release basis under D-035; resource synthesis and functional board capture do not prove 100 MHz timing closure. Vivado/Tier 3 evidence remains unavailable. |

## Limitations

Each is met by the cell of its row and stated so that the cut claims no more than was run.

- REQ-ERR-016 is explicitly a pre-v1.0 rule (D-057). Its rejection simulation and assertion apply only to v0.1/v0.5; v1.0 stores legal LOOPBACK writes under REQ-FUNC-014. No v1.0 rejection pass is claimed.
- REQ-NF-001 is limited by its text to v0.1 and v0.5. D-051 makes v1.0 dual-clock; the older single-clock script and review methods do not apply to v1.0, whose CDC structure and review are covered by REQ-NF-002.
- REQ-FUNC-002: D-114 supersedes D-036 for v1.0 RX FIFO crossings. A same-physical-interval PCLK read and UART-domain push does not guarantee admission while the UART-local full flag remains set; this cut makes no v1.0 simulation or SVA claim for the older same-domain full-pop exception. Cross-domain FIFO order and full/drop behavior remain covered by the current REQ-IF-005 and REQ-NF-002 evidence.
- REQ-NF-003: no target-valid XC7A35T place-and-route timing-closure claim is made. The owner accepted the documented Tier 1/2 release basis under D-035; resource synthesis and functional board capture do not prove 100 MHz timing closure. Vivado/Tier 3 evidence remains unavailable.
