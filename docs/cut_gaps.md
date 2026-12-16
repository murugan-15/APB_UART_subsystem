<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Cut gaps

The requirement methods a release cut states as not yet evidenced, instead of claiming them (D-101). `scripts/cut_check.py`
refuses a cut whose rows of that cut have a required method with neither current evidence nor a row here, and a row
here whose gate is one the cut must close (v0.1: Gate 6, v0.5: Gate 8, v1.0: Gate 11). Generated from `docs/spec.md` by
`python3 scripts/cut_gaps.py --cut <cut>` (`make check-docs` refuses a stale file): one row per method of a row of the
cut that the cut does not define, its gate and reason fixed per method in the script; read by a second reader when the
cut is prepared, and listed in the cut's CHANGELOG limitations.

Cut: v0.5

| Row | Method | Gate | Owner | Reason |
|---|---|---|---|---|
| REQ-IF-001 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-IF-010 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-IF-012 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-FUNC-004 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-FUNC-007 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-FUNC-015 | board | 10 | owner | the cell's run on the Basys 3, the line captured and decoded by sigrok-cli (Tier 2, D-035) |
| REQ-FUNC-016 | board | 10 | owner | the cell's run on the Basys 3, the line captured and decoded by sigrok-cli (Tier 2, D-035) |
| REQ-ERR-007 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-TIM-003 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-TIM-004 | board | 10 | owner | the cell's run on the Basys 3, the line captured and decoded by sigrok-cli (Tier 2, D-035) |
| REQ-RST-001 | formal | limitation D-101 | owner | the cell's immediate asserts in a formal/ checker run by sby (D-034); proved only by a passing prove run (conventions rule 13) |
| REQ-PAR-001 | review | 11 | owner | the cell's written review by a second reader (D-015), in the readiness review (docs/design_review.md) |
| REQ-PAR-002 | review | 11 | owner | the cell's written review by a second reader (D-015), in the readiness review (docs/design_review.md) |
| REQ-NF-001 | review | 11 | owner | the cell's written review by a second reader (D-015), in the readiness review (docs/design_review.md) |

## Limitations

Each is met by the cell of its row and stated so that the cut claims no more than was run.

