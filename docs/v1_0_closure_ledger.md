# APB UART v1.0 closure ledger

Window start: 2026-12-23 18:11:32 IST / 12:41:32 UTC
Deadline: 2026-12-26 18:11:32 IST / 12:41:32 UTC
Baseline: `codex/v10-recovery-20261218` at `2b970b2646ee3a57a3278ae266faab4fcffe9cc2`.
The historical 600-path identity is unresolved; this committed reconstruction is the qualification baseline.

| Requirement / gate | Existing evidence and source binding | Next action | Acceptance criterion |
|---|---|---|---|
| Source identity and durable manifest | Clean baseline; historical 600-path digest not reproduced; handoff and archive retained outside this tree | Create candidate manifest and backup after approved changes | Candidate SHA, inventory, byte digests and manifest verify from documented root |
| Integrated simulation / coverage | Host Verilator 5.050 bundle at `b824669...`, 32/45, source-matched only to that commit; current baseline differs | Reconcile all 45 predicates and run only affected current-source cases | PASS reports, checker comparisons, and explicit primitive/integrated dispositions |
| UVM scenarios | Historical pinned guest smoke/plant is source/config scoped; current guest transport unavailable | Run missing requirement-driven scenarios in pinned guest when transport returns | Independent scoreboard PASS and attributable planted failures for ordered traffic, FIFO, errors, config, reset, IRQ |
| CDC and formal | Module-level proofs/controls are historical leads; top-level obligations remain open | Inventory crossings and run source-compatible checks; inspect counterexamples | Named controls PASS, assumptions recorded, top-level obligations scoped; no physical claims from digital proofs |
| Resource budget | D-117 grouped mapped check is historical; old OI-14 limits remain unresolved | Verify candidate synthesis or obtain owner decision | Target/resource result is source-bound and accepted, with no silent budget change |
| Gate 10 timing and constraints | Open-flow xc7a35t route reported 14 hold/min-time errors; prior -0.29 ns and xc7a50t model are not closure | Obtain supported target timing path and review constraints before route | Valid xc7a35t setup/hold/unconstrained/CDC reports and justified exceptions |
| Basys 3 capture | Owner-supplied ordinary Mac Terminal detection succeeded: `idcode 0x362d093`, Xilinx Artix A7 35T, model `xc7a35`; no programming or capture yet | Obtain valid timing/bitstream, then use the owner terminal for authorized SRAM-only programming and capture | Capture binds board, source SHA, bitstream hash, constraints, tools, procedure and UART output |
| Clean cut and hosted workflows | Not run for this baseline | Freeze candidate, run clean writable checkout and required hosted jobs | All required jobs pass against identical final SHA; artifacts hashed and manifested |
| Sign-off and publication | No current owner sign-off or publication authorization recorded | Request only missing decision/access in one bundled question | Recorded owner sign-off; tag, source, reports and release assets identify one SHA |

## Tool-path checkpoint

- Host: macOS ARM64; Verilator 5.050 and Yosys 0.69 available; `nextpnr-xilinx` absent.
- Owner ordinary-terminal JTAG evidence (23 Dec 2026): `openFPGALoader -b basys3 --detect` succeeded at 6.00 MHz; index 0, IDCODE `0x362d093`, manufacturer Xilinx, family Artix A7 35T, model `xc7a35`, IR length 6. This is detection only; no programming or UART capture occurred. The agent-runtime FTDI failure is an environment limitation and is not retried while this path remains available.
- Guest probe: `orbctl list` failed in agent runtime while starting OrbStack due to daemon log rename permission/transport failure. This is not a verification verdict. The pinned guest path remains `/opt/eda/bin` with UVM under `/opt/eda/share/uvm-verilator`, pending one evidence-based retry.

## Completed batch — dependency and host documentation execution

- `requirements-tools.txt` already declares `systemrdl-compiler==1.33.0`.
- `scripts/project_make.sh` now prints the selected interpreter and rejects a missing or wrong SystemRDL compiler version before invoking Make.
- Existing pinned environment: `/Users/ramasubbubalamurugan/Documents/Codex/2026-12-16/apb-uart-v0-5-cloud-to/.apb-docs-env`.
- `APB_PYTHON_ENV=<above> scripts/project_make.sh check-docs`: PASS; self-test 50/50, docs 117 decisions/30 probes/23 rules, RDL 8 registers/38 fields/54 constants, cut-check 40/40, cut-gaps 6/6. Commit `80ba0d75f5e03534427fdd62e2f765704f200c3b`; runtime was under one minute.

## First release blocker

Gate 10 has owner-confirmed board connectivity but no credible target-valid timing/bitstream path yet. Software verification continues independently; no route or flash operation is authorized by this ledger.
