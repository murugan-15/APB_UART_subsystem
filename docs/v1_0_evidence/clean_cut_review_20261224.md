# Frozen clean-cut and hosted-workflow review — 24 Dec 2026

## Frozen input

- Source SHA: `003e9cdbd97e3826a15c57a3903a108d6a485f83`.
- Clean writable detached checkout was created from that SHA and then removed after the run; the candidate worktree remains clean.
- First attempt stopped before DUT checks because the selected Python 3.14 environment lacked `systemrdl`.
- One focused environment correction reused the recorded pinned `.apb-docs-env` containing SystemRDL; the rerun passed documentation, RDL generation/check, baud/reset model, cut self-tests, and related pre-license checks.

## First attributable failure

The first rerun stopped at `make license` / `reuse lint`; that was repaired narrowly by exact-path REUSE annotations in `REUSE.toml`. The corrected rerun now passes REUSE for all 652 files. It also passes documentation, RDL, baud/reset model, and cut self-tests.

The next rerun stops at `make lint` because pinned `svlint 0.9.5` is unavailable (`/bin/bash: svlint: command not found`). Verilator, slang, Yosys structural checks, waiver checks, and lint self-tests pass before that missing tool. The recorded bootstrap requires Cargo/network installation; no substitute tool or host search was used. This is an infrastructure/tooling failure, not a DUT failure.

After native `svlint 0.9.5` was restored, the full cut from `ffa2f6b` passed REUSE, lint (including 3/3 planted reader detections), and the legal/illegal elaboration matrix (102/102 legal, 24/24 illegal). It then stopped at the `depth_any` elaboration plant: the plant patches only `uart_fifo.sv` and `uart_regs.sv`, while `scripts/elab_check.py` judges the top `apb_uart` return/status and does not bind the patched child limit to a failing top-level condition. The self-test therefore reports `elab_check accepts tb/mutants/depth_any.patch`. This is a verification-harness binding failure, not a DUT failure; no plant or source behavior was changed.

## Hosted workflow disposition

The candidate’s configured `origin` is a local path, not an authorized GitHub remote. `gh` is unavailable in this runtime, so no hosted workflow was dispatched and no hosted result is claimed. The repository’s `.github/workflows/full.yml` requires a push/tag or `workflow_dispatch`; an exact-SHA hosted run cannot be honestly reported from this environment.

## Release consequence

The frozen clean cut and hosted workflow gates are OPEN. Existing source-matched UVM, board, integrated, formal, CDC, resource, and indicative openXC7 evidence remain valid at their recorded scopes. Hardware capture is also OPEN pending artifact-specific volatile-SRAM approval. The approved Tier 1/2 timing limitation remains explicit and does not waive these gates.
