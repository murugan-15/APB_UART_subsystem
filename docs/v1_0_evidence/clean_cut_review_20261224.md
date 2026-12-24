# Frozen clean-cut and hosted-workflow review — 24 Dec 2026

## Frozen input

- Source SHA: `003e9cdbd97e3826a15c57a3903a108d6a485f83`.
- Clean writable detached checkout was created from that SHA and then removed after the run; the candidate worktree remains clean.
- First attempt stopped before DUT checks because the selected Python 3.14 environment lacked `systemrdl`.
- One focused environment correction reused the recorded pinned `.apb-docs-env` containing SystemRDL; the rerun passed documentation, RDL generation/check, baud/reset model, cut self-tests, and related pre-license checks.

## First attributable failure

The rerun stopped at `make license` / `reuse lint`. The pinned `reuse` 6.3.0 executable ran and reported missing SPDX metadata in tracked v1.0 files including formal harnesses, the Basys 3 XDC, openXC7/Vivado scripts, synthesis limits, and mutation patches. It also listed generated cut logs in the writable checkout. No source correction was made: adding broad cosmetic headers would alter the frozen source and requires a focused owner-reviewed correction. This is a release-gate failure, not a DUT failure.

## Hosted workflow disposition

The candidate’s configured `origin` is a local path, not an authorized GitHub remote. `gh` is unavailable in this runtime, so no hosted workflow was dispatched and no hosted result is claimed. The repository’s `.github/workflows/full.yml` requires a push/tag or `workflow_dispatch`; an exact-SHA hosted run cannot be honestly reported from this environment.

## Release consequence

The frozen clean cut and hosted workflow gates are OPEN. Existing source-matched UVM, board, integrated, formal, CDC, resource, and indicative openXC7 evidence remain valid at their recorded scopes. Hardware capture is also OPEN pending artifact-specific volatile-SRAM approval. The approved Tier 1/2 timing limitation remains explicit and does not waive these gates.
