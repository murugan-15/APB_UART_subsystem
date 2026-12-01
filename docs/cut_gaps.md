<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan -->
# Cut gaps

The requirement methods a release cut states as not yet evidenced, instead of claiming them (D-101). `scripts/cut_check.py`
refuses a cut whose rows of that cut have a required method with neither current evidence nor a row here, and a row
here whose gate is one the cut must close (v0.1: Gate 6, v0.5: Gate 8, v1.0: Gate 11). Each row is written when the
cut is prepared, read by a second reader, and listed in the cut's CHANGELOG limitations.

| Row | Method | Gate | Owner | Reason |
|---|---|---|---|---|
