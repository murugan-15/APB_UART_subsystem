# v1.0 evidence reconciliation

Checkpoint: 2026-12-24 18:12:49 IST. Fixed deadline: 2026-12-26 18:11:32 IST. Measured remaining margin: 172722.692 seconds (1 day, 23:58:42.692). Current source: `41c61cfcf1065f3e22550ec53fc1ea63ce3bd42c`, clean before this note.

## Reconciled and reusable

- Focused Basys 3 simulation inputs are unchanged from `ed0ecf5` (`git diff --name-status ed0ecf5..HEAD -- rtl/board tb/board rdl/gen rtl` is empty). The retained result is therefore source-compatible: startup `55`, external-RX echo `a6`, 12 Setup and 12 Access completions, and named echo plant detection. A corroborating focused rerun also passed with `BOARD_PASS setup=12 access=12 captured=55/a6`; the plant produced the expected `BOARD_FAIL ... setup=12 access=12 errors=1 frame0=55 frame1=a7`.
- Corroborating report hashes: `build/reports/board_sim_gate10_recheck.txt` `1311a04023e405a10c982866564878ac4bc69fb9770f5429b41ab8f806c23529`; plant report `72213dc69e2f6b1a6809ac3e89fc8cec8a1ccfb1cc2f86a7dc7dfc3feebc72a3`; run log `0036a42639e8910bb907845de6b068cfccc72c3c4a56a0fd4eaf8ac108947212`; plant log `1c6eab658605cb1caf80ff77454dc39e79df76a241cfb05f1f04cfbe1f0b2161`.
- Existing source-bound integrated 35/45 generic covers, focused timeout/overflow, CDC, formal, and resource evidence remain historical evidence with the source and scope limits documented in `docs/v1_0_closure_ledger.md` and `docs/v1_0_blocker_review.md`. No unchanged broad UVM smoke, coverage, formal, or resource job was rerun.

## Not reconciled as current-source evidence

- The requested guest UVM directory `outputs/v10_guest_evidence/12abe9bb03071eb401a7271ec83fab0bf436e777/4b6eb4d4a062` is not present in this worktree. Its supplied identifier is recorded as an external reference only; no current-source hash or scenario-scope claim is made from it.
- No physical UART capture was performed. Owner JTAG detection remains detection-only; programming requires explicit owner approval and volatile SRAM-only operation.

## Gate 10 disposition

The native route is bound to the exact part and reviewed XDC and produced setup `112.25 MHz` at 100 MHz, no hold violations to fix, and a bitstream. However, its log says the clock-tree and BRAM timing data use the `xc7a50t` delay model. openXC7 also did not produce a target-valid unconstrained-path count or Vivado-equivalent DRC. This is diagnostic Tier 2 evidence, not REQ-NF-003 closure. No exception or UART semantic change was made.

Verified: source identity, native implementation artifacts, focused board behavior, named plant, and archive/hash checks.

Open: target-valid delay model, physical hold/unconstrained/DRC closure, physical CDC/reset/bundled-data obligations, guest UVM hash reconciliation, owner design/evidence review, publication authorization, final clean cut and hosted workflows.

Next: owner decision on the explicitly labeled Tier 1/2 limitation or provision of target-valid implementation evidence. Do not claim v1.0 release completion while Gate 10 remains open.
