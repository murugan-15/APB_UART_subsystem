# v1.0 software evidence reconciliation — 24 Dec 2026

## Checkpoint

- Checked at 2026-12-24 18:21:38 IST; deadline margin was approximately 47 h 49 m 54 s.
- Candidate source at review: `bbf7a27d583e898a69df72af52315670773a9e2c`; worktree was clean.
- This document is documentation-only. It does not promote historical evidence to the current source and does not rerun unchanged smoke, formal, CDC, resource, or route jobs.

## Input and scope audit

| Evidence | Input identity / scope | Disposition |
|---|---|---|
| Board simulation | Source-compatible with `ed0ecf5`; reports already hash-bound in `reconciliation_41c61cfc.md`; startup `55`, external echo `a6`, 12 Setup and 12 Access completions, named echo plant | Reuse. No changed RTL/XDC/test input; no duplicate run. Functional evidence only. |
| Guest UVM | Retained guest evidence path `outputs/v10_guest_evidence/12abe9bb03071eb401a7271ec83fab0bf436e777/4b6eb4d4a062`; ledger binds it to commit `12abe9b`, Verilator 5.050, UVM 2020-3.2, three-byte ordered loopback and its plant | Reuse only at that historical source/config scope. It is not full v1.0 UVM closure. |
| Current host UVM attempt | Original log failed on absent `malloc.h`; focused current-source retry used the repaired `-DUVM_NO_MALLOC` target but stopped because the pinned UVM kit path was missing (`UVM=missing`) | Environment failure, not a DUT verdict. Details in `uvm_focused_investigation_20261224.md`; owner guest wrapper or kit restoration is required. |
| Integrated coverage | Historical source-bound aggregate: requirement-linked 5/5 per case (15/15); generic 12/15 per case (36/45) | Reuse with limits below; no broad rerun. |
| Formal / CDC | Historical module-level proofs and controls are retained by the ledger with per-file hashes; they do not prove top-level APB integration, physical CDC, metastability, or arbitrary-time reset behavior | Reuse only at named module/assumption scope. Top-level obligations remain open. |
| Resource | D-117 source-bound mapped synthesis: D16 492 LUT/470 FF, D256 658 LUT/534 FF, under revised v1.0 limits; old v0.1 OI-14 limits remain historical and unchanged | Reuse at D-117 scope; no new synthesis. |

## Integrated coverage disposition

The 36/45 generic aggregate is not a blanket functional failure. Its nine misses are repeated lower-level instance predicates collapsed by the checker as `u_*`, plus timeout full-plus-read in the ordinary no-overflow integrated traffic. The top-level requirement-linked predicates are 15/15. The no-overflow integrated scenario must remain separate from intentional-overflow evidence: no overflow attempt was inserted into the integrated traffic. Source-matched timeout/FIFO primitive evidence reaches the relevant full/wrap or full-plus-read states at primitive scope, but cannot be relabeled as integrated coverage.

The generated `u_*` misses are therefore an elaboration/reporting and scope limitation where the repeated child instance predicates are not individually credited, not evidence that every child FIFO state is covered. The current evidence does not prove per-instance integrated closure. The missing source-affected check is this reconciliation and explicit scope binding; no RTL behavior change is justified by these misses.

## Remaining software obligations

- Broader randomized and requirement-driven UVM scenarios remain open; the exact-tag restoration failed on DNS/network infrastructure. The owner guest handoff is recorded in `uvm_restore_20261224.md`.
- FIFO data-order formal and top-level mailbox/event/timeout integration obligations remain open at the scopes recorded in the ledger.
- The repaired Vivado Tcl script has static/documentation validation only. It has not been executed by Vivado 2025.2; no Vivado report or DRC credit is claimed.
- A final clean cut and hosted workflows must wait for source freeze and the release-scope decision. This checkpoint is not a final release result.

## First actionable blocker

The first release blocker remains owner approval of the exact Tier 1/2 limitation in `gate10_model_qualification_20261224.md`. Independently, the current host UVM environment is unavailable (`malloc.h`), and unrestricted v1.0 software closure is not established.
