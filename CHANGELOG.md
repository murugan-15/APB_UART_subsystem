<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Changelog

Each release cut (D-003) has a section "## vX.Y" written when it is cut: what it claims, each claim with its evidence
(a file in `release/vX.Y/` or a row of `docs/verification_plan.md`), and its limitations (the rows of
`docs/cut_gaps.md` for that cut). `scripts/cut_check.py --cut vX.Y` refuses a cut without its section (D-101).

## Unreleased

- Gate 5, M1.1: uart_sync2, uart_rst_sync, uart_baud with directed unit tests (no requirement row is claimed yet).
