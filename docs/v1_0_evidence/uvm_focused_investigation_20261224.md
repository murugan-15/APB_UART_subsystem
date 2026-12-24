# Focused UVM failure investigation — 24 Dec 2026

## Result

The original native failure was attributable to the UVM DPI kit including Linux-only `malloc.h`. The repository already contains the smallest repair in commit `25167ac6151ae5a44a6c826058a3efc323cccdd5`: Makefile target `uvm-apb` passes `-CFLAGS -DUVM_NO_MALLOC`, selecting the kit's portable allocation path. No UART RTL or scenario behavior was changed by that repair.

The one focused validation at current source `b4faa0ef5b88bfecd80724a2f23d51a6b637566c` used:

`UVM_HOME=/Users/ramasubbubalamurugan/OrbStack/apb-uart-v01/opt/eda/share/uvm-verilator make uvm-apb`

It stopped before compilation because the pinned kit path no longer exists or lacks `src/uvm_pkg.sv` and `src/dpi/uvm_dpi.cc`. The generated report records `UVM=missing` and the explicit kit-presence failure. This is an environment failure, not a DUT verdict. No second native build, host search, or source workaround was attempted.

## Retained guest evidence reconciliation

The prior guest evidence is credited only where its saved report and manifest bind the input. The retained record in `docs/v1_0_blocker_review.md` reports a pinned guest `gmake UVM_HOME=/opt/eda/share/uvm-verilator uvm-apb` PASS with Verilator 5.050 and UVM 2020-3.2, a 16-byte ordered clean drain, zero clean warnings/errors/fatals, and a same-input scoreboard plant with 16 intended RXDATA mismatches. Earlier ledger prose called this a three-byte smoke because it described the older pre-expansion test; the later 16-byte record is the more specific executed observation. Neither record establishes randomized scenario coverage, full requirement coverage, or exact-final-SHA execution.

The current worktree does not contain the guest `run.json`, returned build archive, or a current guest manifest at the referenced output path. Therefore the guest PASS is retained as historical source/config-scoped evidence from the ledger, not independently revalidated here. Missing requirements remain broader ordered traffic, FIFO/error/config/reset/IRQ scenario qualification, and exact-final-SHA execution if the release gate requires it.

## Disposition

Preserve both logs: the original compile failure in `build/uvm_apb/build.log` and the focused missing-kit report in `build/reports/uvm_apb.txt`. The next valid UVM action requires the owner’s already-working guest wrapper or restoration of the pinned kit; that is an external environment decision, not permission to modify UART behavior.
