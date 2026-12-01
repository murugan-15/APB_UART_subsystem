# Bug Log

Real bugs only, appended when a debug is resolved. Never invent or
embellish an entry.

```text
### BUG-001 — <short title>
Date:            YYYY-MM-DD
Found by:        <directed test / random seed N / assertion ID / formal CEX / lint / review>
Reproduce:       <exact command, seed, config>
Symptom:         <what was observed>
Evidence:        <waveform signals + cycle/time, log lines>
Hypothesis:      <initial theory and why it fit>
Root cause:      <actual cause>
Classification:  <DUT / testbench / assertion / harness / script / tool>
Fix:             <what changed, commit hash>
Regression:      <what was re-run, result>
Prevention:      <assertion / test / coverage point added so it can't recur silently>
Lesson:          <one line>
```

### BUG-001 — Concurrent-SVA probe: stimulus race made a true property fire
Date:            2026-10-10
Found by:        Self-check in probe p04 (good property expected silent; Mac suite numbering, main suite p09)
Reproduce:       `make probe` at the pre-fix revision of tb/probes/p04_sva_concurrent.sv (Verilator 5.050)
Symptom:         `INFO: good_fails=3 bad_fails=3` — the property that holds by construction
                 (`$rose(req) |-> ##1 ack`) fired once per req pulse.
Evidence:        Log build/probes/verilator/p04_sva_concurrent/log.txt. Good and bad properties
                 fired the same number of times (3 = number of req pulses), which fits "ack
                 never rises". No waveform was dumped, so this evidence is indirect.
Hypothesis:      `ack <= req` was in `always @(negedge clk)` while the stimulus also changed
                 `req` right after `@(negedge clk)`. Both processes wake on the same negedge;
                 if the stimulus clears req first, ack samples 0 and never rises.
Root cause:      Race between two processes triggered by the same event (testbench bug).
Classification:  testbench
Fix:             `ack` became a posedge flop (`always @(posedge clk) ack <= req;`), which is the
                 realistic DUT shape: stimulus changes on negedge, design samples on posedge.
                 Uncommitted at time of writing (M0 commit); commit not recorded (original line, its
                 branch deleted 2026-10-14).
Regression:      `make probe`: p04 verilator `good_fails=0 bad_fails=3` → PASS.
Prevention:      Probe keeps a deliberately false property alongside the true one, so both
                 "never fires" and "always fires" are caught.
Lesson:          Drive stimulus and sample DUT on opposite edges, or use NBAs from a clocking
                 block; never let two processes race on the same edge.

### BUG-002 — Probe script masked an elaboration $error (`-Wno-fatal`)
Date:            2026-10-10
Found by:        Negative probe p06_param_bad (illegal DEPTH must fail elaboration; Mac suite numbering, main
                 suite p08)
Reproduce:       `verilator --binary -Wall -Wno-fatal ... -DP06_DEPTH=3 p06_param_stub.sv p06_param_check.sv`
Symptom:         Illegal DEPTH=3 built and ran; probe reported "$error ignored".
Evidence:        Log line `%Warning-USERERROR: p06_param_stub.sv:15:5: ... DEPTH must be a power of two`
                 followed by a successful C++ build.
Hypothesis:      Verilator reports elaboration `$error` as the USERERROR *warning*; `-Wno-fatal`
                 makes all warnings non-fatal.
Root cause:      Script flag choice (`-Wall -Wno-fatal` to keep TB lint noise non-fatal).
Classification:  script
Fix:             Added `-Werror-USERERROR` to the Verilator build line in scripts/probe.sh (commit not
                 recorded: original line, its branch deleted 2026-10-14).
Regression:      `make probe`: p06_param_bad verilator → PASS (rejected with the intended message);
                 p06_param_ok still PASS.
Prevention:      p06_param_bad stays in `make probe`; the same flag must go into `make sim`/`make lint`.
Lesson:          A blanket "warnings non-fatal" flag can turn a design-intent error into a
                 warning. Make specific codes fatal again.

### BUG-003 — `make mutants` counted a mutant whose build failed as caught
Date:            2026-12-01
Found by:        review of the first `make mutants` run (M1.1)
Reproduce:       the first version of the target: `make mutants M=sync_1flop` with the mutant build failing on
                 `%Warning-UNUSEDSIGNAL: rtl/uart_sync2.sv: Signal is not used: 'sync_q'` under -Wall
Symptom:         every mutant reported "caught", including tick_off and load_restart, whose test
                 (tb_uart_baud) did not exist yet.
Evidence:        build/sim/uart_sync2_MUT_SYNC_1FLOP/build.log held only the lint warning and "Exiting due to
                 1 warning(s)"; no run log, no FAIL line.
Hypothesis:      the target took any nonzero exit of `make sim` as a catch; a build failure exits nonzero too.
Root cause:      harness: "the test failed" and "the test never ran" were one outcome.
Classification:  harness
Fix:             a mutant counts as caught only if its report holds "verdict FAIL" and a FAIL line from the run;
                 a failed build reports NOT-RUN(build) and fails the target; mutant builds waive only
                 UNUSEDSIGNAL (the bypassed flop), the clean build keeps -Wall (Makefile, M1.1 commit).
Regression:      `make mutants`: before the waiver 3 of 5 NOT-RUN, 0 MISSED; after it and tb_uart_baud, 5 of 5
                 caught, each report with its FAIL lines (e.g. tick_off: "FAIL 560000 tick 0 with k 54, div 54").
Prevention:      the NOT-RUN outcome is part of the target; tb_uart_baud did not exist when the bug showed, so the
                 two baud mutants were the natural planted case.
Lesson:          A must-fail check must tell "failed for the planted reason" from "did not run" (BUG-002's
                 lesson again: a check can pass for the wrong reason).

### BUG-004 — Testbench race: an asynchronous change at the checking edge
Date:            2026-12-01
Found by:        Icarus second-opinion run (conventions rule 6), `make sim TEST=uart_rst_sync SEED=5 SIM=icarus`
Reproduce:       the first tb_uart_rst_sync, seed 5, on Icarus 13.0
Symptom:         "FAIL 49510000 edge 4945: rst_n 1, expected 0 (arst_n 0, 15 high edges)"; the Verilator build of
                 the same test did not run at that point (it stopped on SYNCASYNCNET from an `always @(rst_n)` watcher).
Evidence:        the random loop asserted arst_n `#(1 + r[7:5])` ns after a rising edge: 1 to 8 ns, so 5 ns lands
                 on the falling edge where the reference check samples; Icarus ran the check before the DUT's update.
Hypothesis:      two processes in one time step (the stimulus and the falling-edge check), order not defined.
Root cause:      testbench: stimulus allowed on the checking edge (rule 5 says drive at one edge, check at the other).
Classification:  testbench
Fix:             asynchronous changes fall 1 to 4 ns after a rising edge in tb_uart_rst_sync and tb_uart_sync2 (the
                 latter had the same pattern); the watcher split into `@(posedge rst_n)` and `@(negedge rst_n)`.
Regression:      both tests pass on Verilator and Icarus (seeds 3, 5); the three synchronizer mutants still caught.
Prevention:      every directed test runs on both simulators before it is relied on; a race that one simulator's
                 ordering hides shows on the other.
Lesson:          A random delay range must exclude the checking edge, not only the driving edge.

## Notes on the rebuilt line (2026-10-13)

BUG-001 and BUG-002 above are the original entries, with their evidence, from the original
line's probe suite. While the original was believed lost, the rebuilt line carried
reconstructed summaries of the same two bugs; those summaries were replaced by the originals
on 2026-10-13. In this repo's probe suite the same lessons are pinned by:

- BUG-001 (race between processes on one edge): p04 checks the race-free drive/sample
  convention in both simulators; `conventions.md` §2.2 rule 5.
- BUG-002 (`-Wno-fatal` hides elaboration `$error`): p08 keeps `verilator` PASS and
  `verilator-wnofatal` FAIL in `expected.txt`, so a change in Verilator's behaviour shows up
  as a baseline diff; `conventions.md` §2.2 rule 4.

## Rebuild findings (2026-10-10, not RTL bugs)

These came up while rebuilding Gate 0. They're probe or flow mistakes, not
tool gaps. Recorded so the lesson is kept.

- **Probe TBs must be Verilator lint-clean.** p01/p05/p06 first failed under
  Verilator because of `WIDTHEXPAND` (2/9-bit signal into a 32-bit task
  argument) and `IMPLICITSTATIC` (initializers on variables declared in an
  `initial` block). Verilator makes lint warnings fatal by default, so a FAIL
  can be a TB problem and not a tool gap. Fix: explicit casts, and no
  initializers on procedural-block variables. Rule: read the log before
  recording any FAIL as a tool limitation.
- **Icarus elaboration `$error` takes a single string only.** The first p08
  version used a format argument (`%0d`) and Icarus rejected it with
  "sorry: ... single string argument", for a different reason than intended.
  The probe now uses a single string and pins the format-args gap as its own
  check (`iverilog-fmtargs`).
- **A formal assertion fails at step 0 without a guard.** p13's assertion first
  failed under sby at step 0: before reset has taken effect the state is
  unconstrained (`assume(rst)` constrains only the next state). Fix: guard it
  with `f_past_valid` (commit 2d11285, its message records the finding; p11
  pins the same effect as its `noguard` case). Rule 9: every check that reads
  history or state not yet reset carries the guard.
