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
Regression:      `make mutants`: after the guard, 4 of 5 NOT-RUN (sync_1flop and rst_1flop: UNUSEDSIGNAL on the
                 bypassed flop; tick_off and load_restart: tb_uart_baud not yet written), rst_sync_assert caught;
                 after tb_uart_baud and the lint fix, 5 of 5 caught, each report with its FAIL lines (e.g. tick_off:
                 "FAIL 560000 tick 0 with k 54, div 54").
Prevention:      the not-run outcome is part of the target, and a planted row proves it: tb_build_twin
                 (TB_BUILD_TWIN, an undeclared name in tb_check.svh) must come out not-run. After the second read
                 (M11-16, M11-17) a mutant counts as caught only on a behaviour FAIL line, not a missed cover, and
                 the bypassed flops are read by a `mut_unused` signal, so mutant builds need no waiver.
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
Prevention:      asynchronous stimulus goes through tb_async (tb_check.svh), which fails any change that lands on a
                 clock edge; the planted row tb_race_twin (TB_RACE_TWIN: the old 5 ns delay) must be caught, and is
                 (`make mutants`). `make sim SIM=both` runs a test on both simulators (second read M11-22).
Lesson:          A random delay range must exclude the checking edge, not only the driving edge.

### BUG-005 — A testbench check that could not fail: the baud counter's asynchronous reset
Date:            2026-12-01
Found by:        second read of M1.1 (private m1_1_read.md, M11-10, ERROR)
Reproduce:       tb_uart_baud at 0681396 with uart_baud's counter flop changed to `always_ff @(posedge clk)`
                 (synchronous reset): seeds 1, 2, 3 all PASS.
Symptom:         the test passed with the asynchronous reset removed, which D-001 and D-093 require.
Evidence:        the reset was asserted at k = 21 with div 54, where tick is 0 before and after the reset, so
                 "tick low 0.1 ns after rst_n fell" held either way.
Hypothesis:      a check is only as strong as the state it is applied in; here the state made it vacuous.
Root cause:      testbench: the check's precondition (tick high before the reset) was never established.
Classification:  testbench
Fix:             the reset is asserted 7 ns into a tick cycle (k == div == 54), the test first checks tick is high,
                 then low 0.1 ns after rst_n falls; a cover counts the drop. Named mutant baud_sync_rst added.
Regression:      `make mutants`: baud_sync_rst caught ("FAIL ... tick still high 0.1 ns after rst_n fell in a
                 tick cycle"); the clean test passes on both simulators, Verilator seeds 1 to 50.
Prevention:      the mutant stays in tb/mutants/mutants.txt; every reset check states the value it expects to
                 change and checks it before the reset.
Lesson:          Check a reset where it changes something, and prove it with a mutant that keeps the old value.

### BUG-006 — `pipefail` turned a grep match into a failure
Date:            2026-12-01
Found by:        `make lint` and `make mutants` after the second-read fixes, before commit
Reproduce:       a recipe under `set -o pipefail` with `cmd | grep -q PATTERN` where cmd exits nonzero or
                 writes after grep has exited
Symptom:         the lint self-test reported "0 of 3 readers reject the planted file" and three mutants with real
                 FAIL lines reported "cover-only".
Evidence:        each reader's output did hold its code (WIDTHTRUNC, mixed-var-assigns,
                 blocking_assignment_in_always_ff); the mutants' reports held lines such as "FAIL 560000 tick 0".
Hypothesis:      pipefail takes the pipeline's status from any failing stage: the linter's own nonzero exit, or
                 the SIGPIPE the producer gets when `grep -q` stops reading at its first match.
Root cause:      script: a pipeline's exit status used as a match test under pipefail.
Classification:  harness
Fix:             the output is captured first and searched with a here-string (lint), or counted with `grep -c`,
                 which reads all its input (mutants).
Regression:      `make lint`: 3 of 3 for the planted codes, and the same greps on rtl/uart_baud.sv give 0 of 3;
                 `make mutants`: 9 of 9 as expected.
Prevention:      both targets' must-fail rows: a broken match shows as a twin not rejected or a mutant not caught.
Lesson:          Under pipefail, never take `producer | grep -q` as the match result.

### BUG-007 — A directed test could hang instead of failing
Date:            2026-12-01
Found by:        `make mutants` after D-100 (the tick_off patch rewritten as cnt_q + 1 > div)
Reproduce:       `make sim TEST=uart_baud MUT=tick_off` before the watchdog
Symptom:         `make mutants` did not finish in 600 s.
Evidence:        the report held the first FAIL lines ("FAIL 560000 tick 0 with k 54, div 54") and then nothing: with
                 div 65535 the mutant compares a 16-bit cnt_q + 1 > 65535, which is never true, so wait_ticks waited
                 for a tick that never comes.
Hypothesis:      a test that waits on a DUT event has no bound when the DUT never gives the event.
Root cause:      testbench: no time limit on a run.
Classification:  testbench
Fix:             a watchdog in tb_check.svh: a run not finished after +timeout_ns (default 20 ms simulated) prints
                 "FAIL ... watchdog" and exits nonzero.
Regression:      tick_off now fails at once and ends on the watchdog ("FAIL 20000000000 watchdog ..."); `make mutants`
                 10 of 10 as expected in about 15 s; the clean tests pass on both simulators.
Prevention:      the watchdog is in the shared include, so every test has it; tick_off at div 65535 is its standing
                 planted case.
Lesson:          A test must end on its own: bound every wait, and bound the run.

### BUG-008 — The toolchain installer broke the sigrok line monitor (p20)
Date:            2026-12-02
Found by:        `make probe` after adding p28 (p20_line_monitor sigrok went from PASS to FAIL)
Reproduce:       a fresh container: `scripts/install_toolchain.sh /opt/eda`, then `make probe`
Symptom:         p20 FAIL: the decoded bytes were not found in sigrok-cli's output.
Evidence:        sigrok-cli printed "Error processing line 1 of /usr/lib/python3/dist-packages/distutils-precedence.pth
                 ... ModuleNotFoundError: No module named '_distutils_hack'" before "uart-1: 41 / 55 / A5", so the
                 probe's parse failed; `dpkg --verify python3-setuptools` listed _distutils_hack and setuptools missing.
Hypothesis:      the installer's `pip3 install setuptools==75.8.0` (b91516c, for wavedrom) replaced the distro's
                 python3-setuptools in /usr/lib/python3/dist-packages, removing its modules but not its .pth file, and the
                 system Python that sigrok-cli embeds runs that .pth at every start.
Root cause:      script: a pip upgrade over a distro-owned package; p20 was not rerun after the installer change.
Classification:  harness
Fix:             install_pytools installs the pin with --ignore-installed (the distro copy stays) and fails when
                 `dpkg --verify python3-setuptools` reports a missing file under /usr/lib/python3/; this container was
                 repaired with `apt-get install --reinstall python3-setuptools`.
Regression:      from a state with only the distro's setuptools 68, the installer exits 0, python3 sees 75.8.0, dpkg
                 --verify reports nothing under /usr/lib/python3/, wavedrom 2.0.3.post3 installs; `make probe` 52 / 20 / 0
                 matches the baseline (p20 PASS). The guard was seen failing with _distutils_hack moved away.
Prevention:      the installer's guard; `make probe` after any installer change (repack the cache only when a pin changes).
Lesson:          Never let pip replace a distro package; and rerun the probes after changing the toolchain script.

### BUG-009 — uart_regs imported its package, which Yosys cannot read; make lint did not see it
Date:            2026-12-07
Found by:        the Tier 1 resource run for m1_5_explained.md (Yosys 0.69 `read_verilog -sv`), before any commit
Reproduce:       `yosys -p "read_verilog -sv rdl/gen/uart_regs_pkg.sv rtl/uart_regs.sv"` on the first M1.5 RTL
Symptom:         `rtl/uart_regs.sv:25: ERROR: syntax error, unexpected TOK_IMPORT`.
Evidence:        `make lint` had passed (Verilator, slang, svlint accept a header import); p03 already records
                 Yosys's refusal (yosys-header-import FAIL) and conventions rule 1 forbids `import` in RTL.
Hypothesis:      the RTL broke rule 1, and no step of `make lint` checks rule 1: the three readers of rule 16 all
                 accept the construct, so only a Yosys read would refuse it.
Root cause:      coding (rule 1 broken) plus a gap in the checks (rule 1 had no script).
Classification:  RTL style, check gap
Fix:             uart_regs.sv names every constant as uart_regs_pkg::NAME; `make lint` now reads every rtl/ file and the
                 package with Yosys and fails on an error, and its self-test must see Yosys refuse the planted file
                 tb/mutants/yosys_twin.sv (a header import).
Regression:      `make lint` PASS with "yosys read (rule 1): every rtl/ file parses" and the twin refused; every directed
                 test and `make mutants` rerun after the change.
Prevention:      the Yosys step in `make lint`.
Lesson:          A rule that the lint readers accept is only a rule once a script that refuses it runs with them.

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
