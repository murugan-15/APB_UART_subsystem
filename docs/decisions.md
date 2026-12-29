# Decision Log

One entry per architectural or convention decision. Newest at the bottom. Never edit a past
entry; supersede it with a new one. A wrong cross-reference, a stale count or status inside an entry, or a later
confirmation of who decided, none of which changes a decision, is recorded in the Errata table at the end of this file, never in the entry.

```text
### D-001 — <title>
Date:          YYYY-MM-DD
Phase:         <gate>
Decision:      <what was chosen>
Alternatives:  <what else was considered>
Reason:        <why, with tradeoffs: area / timing / latency / verification / reuse>
Impact:        <files, requirements, tests affected>
Decided by:    <me>
Supersedes:    <D-xxx or none>
```

### D-001 — Reset convention
Date:          2026-10-10
Phase:         Project-wide convention (applies before Phase 0 of every project)
Decision:      Single active-low `rst_n`; asynchronous assertion, synchronous deassertion via a
               2-flop reset synchronizer per clock domain; reset control state only (FSM state,
               valid flags, pointers, counters); datapath registers written-before-read may be
               unreset if documented; outputs protocol-legal (idle) during reset and on the
               first cycle after release.
Alternatives:  Fully synchronous reset; active-high reset; resetting every flop.
Reason:        Async assertion works without a running clock; synchronized deassertion avoids
               recovery/removal violations and flops leaving reset on different cycles; leaving
               written-before-read datapath unreset saves reset routing and area.
Impact:        conventions.md §4; every RTL module; reset tests in every verification plan.
Decided by:    me
Supersedes:    none

### D-002 — FPGA flow
Date:          2026-10-10
Phase:         Project-wide convention
Decision:      Tiered flow. Tier 1: Yosys synth_xilinx resource reports on every commit (Mac +
               CI). Tier 2: openXC7 + openFPGALoader for Basys 3 bitstream and bring-up on the
               Mac, with sigrok-cli capture as evidence. Tier 3: Vivado on an x86 machine once
               per release for utilization and timing reports. RTL stays vendor-neutral; one
               XDC in constraints/.
Alternatives:  Yosys-only (no hardware, no timing); open flow only (no industry-standard
               timing reports); Vivado only (not runnable on this Mac, slows iteration).
Reason:        Fast local feedback on every change, real hardware demo without leaving the Mac,
               and quotable Vivado results, at the cost of occasional access to
               an x86 machine.
Impact:        conventions.md §6–7; Makefile targets synth/fpga/prog/bringup/vivado;
               rtl/board/ separation; the README must name the tier for every reported
               number.
Decided by:    me
Supersedes:    none

### D-003 — Target release cut for the APB UART
Date:          2026-10-10
Phase:         0 — Inspect, preserve, bound (closing)
Decision:      Target v1.0, reached in stages v0.1 → v0.5 → v1.0; each stage is a tagged,
               presentable state with only the claims its evidence supports.
Alternatives:  Stop at v0.1 (directed verification only); stop at v0.5 (constrained-random,
               SVA, coverage, CI — no formal results, FPGA evidence, CDC, or design review).
Reason:        "Production-level IP" requires the v1.0 evidence (formal, FPGA bring-up, design
               review); staging keeps an honest fallback if time runs out. M0 showed the local
               toolchain supports the v1.0 formal and coverage work.
Impact:        All gates in scope through Phase 12. External dependencies: Vivado on x86 for
               Tier 3 reports (D-002), EDA Playground for the UVM port, Basys 3 + sigrok capture
               for bring-up. If one is unavailable, v1.0 ships with that limitation stated.
               CDC content depends on the Phase 3 async-FIFO decision.
Decided by:    me
Supersedes:    none


### D-004 — Toolchain built from source on the cloud host
Date:          2026-10-10
Phase:         0 — Inspect, preserve, bound (Gate 0 rebuild)
Decision:      On the cloud host the toolchain is built from source at the pinned tags of
               conventions.md §1 by `scripts/install_toolchain.sh` (`make toolchain`) into /opt/eda.
Alternatives:  Ubuntu apt packages; prebuilt OSS CAD Suite tarballs.
Reason:        apt versions are too old (Verilator 5.020, Yosys 0.33); release tarballs are
               blocked by the cloud network proxy. Building from source keeps the same versions
               as the Mac host.
Impact:        scripts/install_toolchain.sh, Makefile `toolchain`; ~40–60 min per fresh container.
Decided by:    me
Supersedes:    none

### D-005 — Repository and project line
Date:          2026-10-10 (line chosen 2026-10-13)
Phase:         0 / 1
Decision:      The project lives in `murugan-15/APB_UART_subsystem`, default branch `main`.
               `main` (the rebuilt Gate 0 line) is the project line; useful content from the
               original line (the original-line branch) is merged into it.
Alternatives:  Keep the original line as the base and port the rebuild onto it; merge both histories.
Reason:        Not stated when decided. (Summary of the tradeoff, written afterwards for review: `main`
               carries the verified cloud toolchain and probe baseline the remaining phases run on.)
Impact:        project_status.md "Gate 0 history"; conventions.md §1–§2; bug_log.md.
Decided by:    me
Supersedes:    none

### D-006 — Tools and structure check at every gate
Date:          2026-10-23
Phase:         1 (applies to every later gate)
Decision:      Each gate exit includes a tools-and-structure check (project_status.md): the tools
               and repository structure that gate needs are in place, are the right choice, and
               pass a probe before anything relies on them. Results use pass / fail / not run /
               not applicable with evidence.
Alternatives:  Decide tools ad hoc when a phase starts; review once at the readiness gate.
Reason:        Production IP needs more than RTL (register description, lint, regression, CI,
               packaging, docs). Checking per gate adds each piece when it is first needed and
               keeps the public repository reproducible by anyone, including through CI.
Impact:        project_status.md "Tools and structure check"; new directories are created only
               when their gate needs them.
Decided by:    me
Supersedes:    none

### D-007 — Register description in SystemRDL; register RTL written by hand
Date:          2026-10-23
Phase:         1 (implemented at Gate 3)
Decision:      The register map is described once in SystemRDL (`rdl/`). PeakRDL generates the
               C header and the register documentation from it. The APB register block RTL is
               written by hand. At v0.5, PeakRDL's generated register block is compared with the
               hand-written one in simulation.
Alternatives:  Hand-written docs and header (they drift from the RTL); generate the RTL too
               (skips the decode / read-mux / W1C logic this project exists to practise, and the
               generated SystemVerilog is rejected by Yosys 0.69 and Icarus, probe p21).
Reason:        One source of truth for software-visible facts, an industry-standard format,
               installable with pip in the cloud host and in CI.
Impact:        `rdl/`, Makefile target for generation, CI check that generated files are current.
Decided by:    me
Supersedes:    none

### D-008 — FPGA demo drives APB with an on-board test sequencer
Date:          2026-10-23
Phase:         1 (implemented at Gate 10; designed at Gate 3)
Decision:      `rtl/board/` contains a small sequencer FSM that acts as the APB master on the
               Basys 3: configure the UART, send a fixed message, then echo received bytes
               (RXDATA -> TXDATA). The same board top runs as a simulation integration test in CI.
               A UART-to-APB debug bridge is rejected (the board's only USB-UART is used by the
               DUT). A soft CPU (e.g. PicoRV32) running the C driver is not decided; revisit after
               v1.0.
Alternatives:  UART-to-APB bridge; soft CPU with firmware.
Reason:        Lowest effort that exercises the full APB -> UART -> pin path on hardware, is
               deterministic, and is testable in CI without a board.
Impact:        `rtl/board/`, an integration test, bring-up evidence in `build/reports/bringup/`.
Decided by:    me
Supersedes:    none

### D-009 — License: Apache-2.0
Date:          2026-10-23
Phase:         1
Decision:      The repository is licensed under Apache-2.0 (`LICENSE`); new source files carry an
               `SPDX-License-Identifier: Apache-2.0` line.
Alternatives:  Solderpad Hardware License 2.1; CERN-OHL-S/W; no license.
Reason:        Widely recognised, permissive, includes a patent grant, used by large open
               hardware projects; no license would mean all rights reserved.
Impact:        `LICENSE`; SPDX headers from the first RTL file on.
Decided by:    me
Supersedes:    none

### D-010 — CI anyone can run, on a pinned toolchain image
Date:          2026-10-23
Phase:         1 (implemented at Gate 9)
Decision:      A workflow builds a container image from `scripts/install_toolchain.sh` (the same
               pinned versions as conventions §1) and publishes it to GitHub Container Registry.
               CI runs lint, probes, regression and formal on every push using that image, with a
               status badge in the README. A devcontainer lets anyone open the repository in
               GitHub Codespaces and run `make ci`. Forks run the same workflows without secrets.
Alternatives:  Build tools from source in every CI run (40-60 min); a prebuilt third-party
               bundle (versions differ from the pinned ones).
Reason:        Reviewers can see, rerun (in a fork or Codespace) and reproduce every check with
               identical tool versions.
Impact:        `.github/workflows/`, `.devcontainer/`, container image name in conventions §8.
Decided by:    me
Supersedes:    none

### D-011 — No SystemVerilog interfaces in synthesizable RTL
Date:          2026-11-15
Phase:         1 (applies from the first RTL file, Gate 5)
Decision:      Conventions rule 2 is rewritten. Every port in `rtl/` is a plain signal or a
               packed struct typedef'd in the package; struct members are assigned one by one.
               Interfaces and virtual interfaces are used only in `tb/`.
Alternatives:  Keep the old rule (interfaces allowed inside the hierarchy, plain ports at the
               top); allow interfaces and drop Icarus as the second simulator.
Reason:        The old rule contradicted its own probe: p02 uses an interface only inside the
               hierarchy, and Icarus 13.0 still rejects it at the submodule ports, so any
               internal interface breaks "RTL must pass all three tools". Plain ports are also
               what an integrator, a synthesis flow, an FPGA top and PeakRDL's flat APB option
               connect to. Probe p16 shows the replacement works on all three tools: a packed
               struct on a port passes Verilator, Icarus and Yosys; a named assignment pattern
               does not pass Icarus or Yosys.
Impact:        `docs/conventions.md` §2.1 and rule 2; probe p16; `.svlint.toml` forbids
               interfaces, modports and interface ports in RTL.
Decided by:    me
Supersedes:    none (corrects conventions rule 2; no earlier decision record)

### D-012 — UVM runs on Verilator, from this repository
Date:          2026-11-15
Phase:         1 (used at Gate 7 and for the v1.0 cut)
Decision:      The UVM testbench of the v1.0 cut is built and run with the pinned Verilator and
               the CHIPS Alliance `uvm-verilator` kit (tag `uvm-2020-3.2`, Apache-2.0), installed
               by `scripts/install_toolchain.sh`. A UVM run's verdict includes the report
               counts (`UVM_ERROR : 0`, `UVM_FATAL : 0`). EDA Playground becomes optional.
Alternatives:  Keep UVM on EDA Playground only (D-003's impact line); drop UVM.
Reason:        A result on EDA Playground cannot be rerun from this repository or by CI, so it
               could not meet the evidence rule. Probe p15 shows UVM 2020 with its DPI layer
               compiles and runs on Verilator 5.050 with 0 warnings and 0 errors. The library
               build takes over a minute, so the three p15 checks share one build. The same probe pins one trap: a `uvm_error` leaves the
               exit code at 0.
Impact:        `scripts/install_toolchain.sh`; probe p15 (three checks); conventions rules 8 and
               14; the "EDA Playground for the UVM port" dependency in D-003 no longer blocks
               v1.0. Accellera's own `uvm-core` is not used: its DPI layer has backends for
               VCS, Questa and Xcelium only (`src/dpi/uvm_hdl.c` line 33 of
               github.com/accellera-official/uvm-core at commit 78c0654, read 2026-11-15).
Decided by:    me
Supersedes:    D-003, only its dependency on EDA Playground for the UVM port

### D-013 — Pinned toolchain extended for the production-level checks
Date:          2026-11-15
Phase:         1 (each tool is first used at the gate named below)
Decision:      The pinned toolchain of D-004 gains: mcy and eqy 0.69 (mutation coverage and
               equivalence, Gates 7 and 8), svlint 0.9.5 with `.svlint.toml` and slang through
               pyslang 12.1.0 (lint, Gate 5), PeakRDL 1.5.0 (register documentation and C
               header, Gate 3), lcov 2.0 (coverage report, Gate 7), sigrok-cli 0.7.2 as an
               independent UART line monitor (Gates 7 and 10), reuse 6.3.0 (license headers),
               FuseSoC 2.4.7 (packaging, Gate 11) and WaveDrom 2.0.3 (diagrams). Python tools
               are pinned in `requirements-tools.txt`; the install script skips what is already
               at its pinned version and exits nonzero if a step fails.
Alternatives:  Add each tool when its gate starts (D-006's default); use a prebuilt bundle
               (versions differ from the pinned ones, and release downloads are blocked on the
               cloud host).
Reason:        The standard needs checks the six original tools cannot make: a second opinion on
               the SystemVerilog, style rules, a readable coverage report, proof that the tests
               find planted bugs, equivalence of two versions of a block, generated register
               documents, and a line monitor that shares nothing with the RTL. All are free,
               run on the cloud host and in a CI image. mcy, eqy, slang, svlint, PeakRDL and
               sigrok-cli each have a probe with a run that must fail (p18 to p23); lcov has p17,
               whose evidence is a branch that must show count 0. reuse is checked by
               `make license`. FuseSoC and WaveDrom are installed but have no probe yet: each
               gets one before its first use (conventions §1.1).
Impact:        `scripts/install_toolchain.sh`, `requirements-tools.txt`, `.svlint.toml`,
               `scripts/slang_check.py`, `scripts/vcd_pin.py`, probes p17 to p23, conventions
               §1.1, §2.1 and rules 14 to 18. Probe baseline re-accepted: 40 PASS / 17 FAIL /
               0 UNAVAIL over 57 checks. Not covered by any free tool, and stated as limits:
               CDC sign-off (a written review plus a structural script) and Vivado timing
               (Tier 3 of D-002, reports committed).
Decided by:    me
Supersedes:    none (extends D-004)

### D-014 — License and copyright information on every file
Date:          2026-11-15
Phase:         1
Decision:      Every file carries SPDX license and copyright information: a header in each code
               file, and a `REUSE.toml` entry for documents, probe baselines, placeholder files
               and the original Mac probe suite. `make license` runs `reuse lint`; the light CI workflow
               runs it on every push (D-015).
Alternatives:  Headers from the first RTL file on only (D-009's impact line).
Reason:        No tracked file carried an SPDX header: at commit 5892751 `reuse lint` reported
               license information on 0 of the 59 files it examines (67 were tracked; only
               `LICENSE` held the license text). A reviewer or a tool
               reading one file cannot see the repository's `LICENSE`. The REUSE check makes the
               rule mechanical.
Impact:        `REUSE.toml`, `LICENSES/Apache-2.0.txt`, headers in 56 code files, Makefile target,
               conventions §3 and §7.
Decided by:    me
Supersedes:    D-009, only its "from the first RTL file on" scope

### D-015 — Quality rules for every artifact; light CI now
Date:          2026-11-15
Phase:         1 (applies to every later gate)
Decision:      Eight rules hold for every artifact from now on: every number is computed by a
               script and names its basis; a check counts only after it has been seen to fail on
               a planted error; every new or changed artifact is read by a second, independent
               reviewer before approval; every bug leaves a check and a planted error that proves
               the check; a decision triggers a sweep of everything that assumed otherwise;
               nothing a check depends on lives outside the repository; a result is evidence only
               on the pinned tool versions; evidence is produced first, then the numbers by script,
               then the text. Each gate exit also needs an acceptance sample of
               its documents read by the second reader with no error found (150 items; 300 for
               release documents; an item is one checkable statement, such as a requirement, a
               table row, a numbered rule or a paragraph, and a set with fewer items is read in
               full). A light CI workflow runs the document, license and script
               checks on every push now, ahead of the Gate 9 image.
Alternatives:  Keep adding one check per error after it is found; rely on the author rereading;
               wait for Gate 9 before anything runs automatically; a sample of 60 items.
Reason:        Checks written after each error catch that error again, not the next one of its
               kind, and several author-only reviews each found new errors. Until something runs
               on every push, a check protects the project only when someone remembers to run
               it. With no error found, a sample of 150 bounds the remaining error rate below
               2.0 % and one of 300 below 1.0 %, at 95 % confidence; 60 would bound it only
               below 4.9 %.
Impact:        `docs/conventions.md` rules 20 to 23 and §8 (rule 18, from D-013, already states
               the seen-to-fail rule for probes); `.github/workflows/checks.yml`;
               `scripts/check_docs.py`; ruff and shellcheck in the light CI. The controls for later gates (requirement checks,
               generated traceability, named mutants, report stamps, the claims check) are built
               at their gates.
Decided by:    me
Supersedes:    none (D-010 still decides the Gate 9 image)

### D-016 — PROCASSINIT on for RTL, waived for testbenches
Date:          2026-11-15
Phase:         1 (applies from Gate 5)
Decision:      Conventions rule 19 is adopted: Verilator's PROCASSINIT warning stays on for
               `rtl/`; testbench files waive it, and so does the `f_past_valid` declaration.
Alternatives:  Waive it everywhere; fix every testbench declaration instead of waiving.
Reason:        In RTL a declaration initializer hides state that reset should set (D-001). In a
               testbench, and for `f_past_valid` in formal, the initializer is the normal idiom
               and simulates correctly. Probe p24 shows the warning exists only under `-Wall`.
Impact:        `docs/conventions.md` rule 19; `make lint` (Gate 5).
Decided by:    me
Supersedes:    none

### D-017 — Receiver start edge: previous sample updated on ticks only
Date:          2026-11-17
Phase:         1 (applies from Gate 3)
Decision:      The receiver's start-bit edge detector compares the synchronized line sampled at
               this 16× tick with the sample taken at the previous tick; the previous-sample flop
               is updated only on ticks.
Alternatives:  A previous-sample flop updated every clock plus an edge flag held until the next
               tick and cleared by it.
Reason:        Both find the edge within one tick (1/16 bit). Updating on ticks needs one flop and
               no flag, and a glitch that comes and goes between two ticks is never seen, so it
               cannot start a false frame check.
Impact:        Guide Set L5 (the open choice becomes this decision), cards 3 and 36, MCQ L5-06.
Decided by:    me
Supersedes:    none

### D-018 — Verification register model from the SystemRDL source (in principle)
Date:          2026-11-17
Phase:         1 (confirmed at Gate 4)
Decision:      The verification register model is generated from the same SystemRDL source as the
               header and docs (D-007), once a generator is chosen and passes a probe with a planted
               failure (conventions rule 18). Gate 4 confirms it or records why not.
Alternatives:  A hand-written register model; no register model (directed register tests only).
Reason:        One source for every software-visible fact is the point of D-007; a hand-written
               model is the one copy that could drift from the RTL unnoticed. No generator for it
               is in the pinned toolchain today, so the choice waits for a probe.
Impact:        Guide Set L7 (PROPOSED becomes this decision); Gate 4 verification plan; a new probe.
Decided by:    me
Supersedes:    none

### D-019 — TX_OVF is a W1C event bit in INT_STATUS with its own enable
Date:          2026-11-17
Phase:         1 (applies from Gate 2; depends on seed open decision 3)
Decision:      If a write to a full TX FIFO is dropped with a flag (seed open decision 3, still
               open), the flag TX_OVF is a write-1-to-clear bit in INT_STATUS with its own INT_EN
               bit, so it can raise irq like the receive error events.
Alternatives:  The same bit with no enable (software polls it); a bit in STATUS, which would stop
               STATUS being read-only.
Reason:        A dropped byte is otherwise invisible to software; STATUS keeps live levels only and
               INT_STATUS keeps latched events, one rule for every bit.
Impact:        Guide 8.1 register map, the Doubts entry on a burst into a full TX FIFO, MCQ D9-03.
Decided by:    me
Supersedes:    none

### D-020 — tx_done means the transmitter is idle
Date:          2026-11-17
Phase:         1 (applies from Gate 2)
Decision:      tx_done is set when the last stop bit has left the shift register and the TX FIFO
               is empty.
Alternatives:  Set when the last byte leaves the FIFO; two separate bits for the two moments.
Reason:        That is the moment software needs: to release an RS-485 driver (E-058), change the
               baud rate or power down. FIFO empty is already covered by the TX level interrupt.
Impact:        The Doubts entry on what tx_done means, and its follow-up; exhibit D27 (it set the bit on the last FIFO
               pop until it was brought to this rule the same day); MCQ items on tx_done.
Decided by:    me
Supersedes:    none

### D-021 — Basis of every requirement, and evidence of every behaviour
Date:          2026-11-25
Phase:         1 (applies from Gate 2)
Decision:      Study material (the revision guide, cards and Doubts notes) gives the overview of the
               blocks and methods and is never the basis of a requirement or a design choice. Every
               REQ-* in docs/spec.md names its basis: a primary reference [Rn §x], an item of the seed
               spec, or an owner decision D-NNN; a design choice proposed in the study material enters
               the spec only through an owner decision. Behaviour is established by evidence on the
               pinned tools (simulation, formal, the board), found by trial and error and recorded with
               its command and result. Each part is enforced at its gate: Gate 2 entry, a check_docs
               rule that refuses a requirement without a basis, shown failing on a planted fixture;
               Gate 2 exit, that rule passing on docs/spec.md, which carries a basis column; Gates 2-3,
               every behaviour claim the spec or the architecture takes is modelled twice, by the
               author and by a second agent that has not seen the author's answer, and is accepted
               only when the two agree; such a claim is still not evidence (the models are not pinned
               tools, D-015) until Gate 5 on, when it becomes a directed test against the RTL; Gate 4,
               the verification plan names those tests and the independent oracle; Gate 7, a
               third-party line decoder (sigrok, probe p20) runs as that oracle.
Alternatives:  Treat the study material as the reference design (its errors would flow into RTL and
               tests, and the same author's text, model and answer key share one understanding);
               adopt every check at once now (holds the project at Gate 1 for checks that only matter
               from Gate 2).
Reason:        Errata E-101 to E-107 were found after the 0-error acceptance sample of 2026-11-16,
               some in material written after it; most are design-level (a wrong condition, a
               receiver limit, an unqualified RAM read mode), the kind RTL, assertions and formal
               would inherit, and one (E-106) is a citation scope error. A requirement that names a
               primary basis and a behaviour shown on a tool cannot inherit them. Phasing the checks by gate keeps the standard without stalling the project.
Impact:        PLANS.md (private) phase criteria; docs/spec.md format at Gate 2; scripts/check_docs.py
               gains a rule at Gate 2; verification plan (Gate 4) lists the independent oracle.
Decided by:    me
Supersedes:    none

### D-022 — Gate 1 closed on measured error rates; the study guide frozen and backed by evidence
Date:          2026-11-27
Phase:         1 (Gate 1 exit; applies from Gate 2)
Decision:      Gate 1 closes with the study guide, cards and Doubts notes frozen at the state of the
               third weighted acceptance sample and its fixes, instead of the 0-error sample of D-015.
               That sample (seed 907428, 150 of the 943 items changed since the 2026-11-16 sample,
               items the sampler marks as hardware-behaviour claims, a keyword match in
               scripts/acceptance_sample.py, weighted 3 to 1) found 1 content error, fixed (E-126).
               Since the sample is weighted, each group is bounded on its own (one-sided 95 %, scripts/
               gate1_bound.py in the private repository, which reads the counts from the sample files):
               hardware-behaviour items 1 of 132 drawn, bound 3.5 % (as sampled, about 5 of 696
               expected wrong, at most 25; after the fix, about 4 of the 564 unread, at most 20);
               other items 0 of 18 drawn, bound 15.3 % (at most 38 of 247). Frozen means no new teaching text: from Gate 2 a
               change to the guide is either an erratum fix (AGENTS.md §5 procedure: erratum row,
               rule, rebuild) or a claim upgraded with evidence, a reference to the test, assertion,
               formal job or board report on the pinned tools that shows it, added when that evidence
               exists. Errors found later are fixed as errata when found. Exception (owner,
               2026-11-27): a new doubt may still get a new Doubts entry, written and read under the
               rules of AGENTS.md §5; a doubt that overlaps a frozen entry gets its own short entry
               that answers only what is new and points to the frozen one (no clubbing into a frozen
               entry, so nothing is explained twice and the frozen text stays as it is).
Alternatives:  Draw further samples until one reads 0 content errors (costly, and partly luck: at the
               measured hardware rate about 37 % of draws of this shape find no error among their 132
               hardware items); a full line-by-line read of
               the guide (the cost of a release, not of a gate); full sampling of hardware claims only,
               each checked against a model before writing.
Reason:        Three weighted samples (1, 3 and 1 content errors) and the reads of each fix show that
               prose about hardware behaviour carries condition and scope errors that no script can
               run; arithmetic is already script-checked. D-021 makes the guide an overview, never the
               basis of a requirement; executable evidence from Gate 5 on is the oracle that prose
               lacks, so the guide converges by being linked to it rather than by more reading. This is
               a relaxation for the Gate 1 study material, the owner's choice: a 0-error draw of this
               weighted shape would have bounded hardware-behaviour items at 2.2 % (D-015's 2.0 % is the
               figure of a uniform sample of 150); the relaxation widens that bound to 3.5 %. The 15.3 %
               for other items is set by the weighting (18 drawn), error or not.
Impact:        PLANS.md (private) Gate 1 exit row and the general exit list; QC-02 (private quality plan);
               the guide's cover states the freeze and its Errata appendix the measured rates; at Gate 2
               entry the private scripts/guide_check.py gains a rule that a guide line changed after
               the freeze is an erratum row or cites evidence, and lets a new Doubts entry pass (the
               owner's exception) (the project repository's check_docs.py cannot read the private
               guide).
Decided by:    me
Supersedes:    D-015 in part: its 0-error acceptance sample, for the Gate 1 study material only. The
               rule stands for every later gate and every other document (spec, plans, reports).

### D-023 — Layout of the requirements specification (docs/spec.md)
Date:          2026-11-27
Phase:         2 (Gate 2 entry)
Decision:      docs/spec.md lists every requirement as a table row with the columns ID
               (REQ-<AREA>-NNN, unique, AREA one of FUNC, IF, TIM, RST, ERR, PAR, NF as PLANS.md
               Phase 2 names them), Requirement (one testable statement with exactly one "shall" and
               no vague word: should, may, TBD, TBC, etc., and/or, as appropriate), Basis (parts
               separated by ";", each exactly one [Rn §x], one D-NNN or one "seed: <item>", never
               the study material, D-021), Stage (v0.1, v0.5 or v1.0, D-003), Verify method (sim,
               assertion, formal, board or review, with at least one of the first four: review never
               stands alone, since every requirement traces to a test, an assertion or a formal
               property) and "How would you verify it?" (the owner's verification intent, never a
               placeholder). It also has the sections Assumptions (A-NN, each with its impact if
               wrong), Non-goals (NG-NN, each with its basis), Unsupported behaviour (UB-NN, each
               with what happens) and Open items (OI-NN: the item, what it affects, who decides and
               by which gate, 2 to 12), the lists PLANS.md Phase 2 asks for; an empty one says
               "None.". `make check-docs` check 8 enforces all of it. The owner adopted this layout
               on 2026-11-27 ("Adopt both", answering the proposal of an ID, Requirement, Basis,
               Stage, Verify method and "How would you verify it?" table with assumption and
               open-item sections); the area list, the non-goal and unsupported-behaviour sections
               and "review never alone" align it with PLANS.md Phase 2 and AGENTS.md §12 (read of
               the step-0 fixes, fixes6b findings 3 to 5).
Alternatives:  ID, Requirement, Basis and Verify only (the first form of check 8: no release
               stage and no method, so the Gate 4 traceability matrix would have to add both); a
               machine-readable source (YAML or a SystemRDL-like file) that generates spec.md, as
               D-007 does for registers (one source for the spec and the Gate 4 matrix, but a second
               format and a generator to maintain before any requirement exists; reconsidered at
               Gate 4 if the matrix cannot be checked against the Markdown table); a free-text
               specification with inline IDs (no column a script can check).
Reason:        The production-level bar (every requirement has an ID, a basis and a trace to a test,
               an assertion or a formal property; open questions name who decides and by which gate)
               is met only when each of those is a column a script can check. The stage ties every
               requirement to the staged release of D-003; the method seeds the Gate 4 plan.
Impact:        scripts/check_docs.py check 8 (self-test 43 of 43); conventions section 7 (make
               check-docs); PLANS.md (private) Gate 2 exit row; project_status.md Next step; the
               private session_state.md handoff; the Gate 2 deliverable.
Decided by:    me
Supersedes:    none

### D-024 — One executable model and a second reader for behaviour claims at Gates 2-3; the 15-day plan
Date:          2026-11-27
Phase:         2 (Gate 2 entry; applies to Gates 2-3)
Decision:      Every behaviour claim the spec or the architecture takes is backed by one executable
               model in scripts/ (a cycle model whose assertions state the claim and which is shown
               failing on a planted bug), read by a second reader with no authoring context; it is
               accepted when the reader finds no ERROR. It stays a claim, not evidence, until its
               Gate 5 directed test passes against the RTL (D-021 unchanged on that point). The owner
               also set the project's plan: all three releases (D-003) complete within 15 days, by
               2026-12-12, with every task that does not serve the standard cut.
Alternatives:  Two independent models per claim, the second written without the first author's
               answer (D-021 as written: two models' work for each claim, and both remain claims until
               Gate 5); no model before the RTL (claims reach the RTL unchecked).
Reason:        The Gate 5 directed test against the RTL is the oracle; a second model before it adds
               less than its cost under a 15-day plan, while one executable model read by a second
               reader still catches the errors a model catches (E-104, E-134 were found this way).
Impact:        PLANS.md (private) row "2-3"; the Gate 3 receiver model; the private session state.
Decided by:    me
Supersedes:    D-021 in part: its double modelling at Gates 2-3 only; every other part of D-021 stands.

### D-025 — A write to TXDATA when the TX FIFO is full is dropped and flagged (seed decision 3)
Date:          2026-11-27
Phase:         2
Decision:      A TXDATA write that finds the TX FIFO full completes with no wait state and no
               PSLVERR, does not change the FIFO, and sets TX_OVF (D-019).
Alternatives:  Stall with PREADY low until a slot frees (holds the APB for up to one character,
               about 87 us at 115200 8N1 and 1.26 ms at 9600 8E2 at PCLK 50 MHz by
               scripts/apb_stall_numbers.py, and
               deadlocks with TX disabled); PSLVERR with the byte dropped (flow control becomes bus
               faults, R4 §3.4.3); drop silently with no record, as R21 §18.4 does.
Reason:        One defined outcome per case, checkable by a test and an assertion; the system bus is
               never held by the line rate; the loss is visible to software through TX_OVF.
Impact:        D-019 now applies unconditionally; docs/spec.md REQ-IF and REQ-ERR rows; datasheet
               driver contract (check the TX-full status bit before writing).
Decided by:    me
Supersedes:    none

### D-026 — A read of RXDATA when the RX FIFO is empty returns 0 and does not pop (seed decision 4)
Date:          2026-11-27
Phase:         2
Decision:      A RXDATA read that finds the RX FIFO empty completes with no wait state and no
               PSLVERR, returns 0 on PRDATA, and does not move the read pointer (pop is the RXDATA
               read gated by not empty).
Alternatives:  Return the last value (leaks the storage read mode); PSLVERR (R4 §3.4: the
               requester may still use PRDATA, and a normal poll race becomes a bus fault); a valid
               flag in the RXDATA word, as R21 §18.5 does (self-describing read, one more bit and a
               change to the seed map).
Reason:        Defined value and no state change, both testable; the driver contract (read the RX
               empty status bit or use the RX interrupt before RXDATA) is stated in the datasheet,
               since a returned 0 alone does not say whether a byte was received.
Impact:        docs/spec.md REQ-IF and REQ-ERR rows; datasheet driver contract; Gate 3 read path.
Decided by:    me
Supersedes:    none

### D-027 — An unmapped access, or a write to a read-only register, gets PSLVERR with no side effect (seed decision 7)
Date:          2026-11-27
Phase:         2
Decision:      The whole address window of the block is fully decoded. A read or write of an offset
               with no register, and a write to a read-only register, completes with PSLVERR, PRDATA
               0 on a read, and changes no register, FIFO or flag. The window width is a parameter
               fixed at Gate 3.
Alternatives:  Read as zero and write ignored with no error (aliasing and driver bugs stay hidden);
               leave such accesses unpredictable, as R3 §3.1 does (no test can check it); error only
               within the decoded address bits and alias beyond them, as R22 describes (a stray
               access beyond the bits can pop RXDATA).
Reason:        Every offset in the window has one defined, testable response; PSLVERR support is
               the completer's choice (R4 §3.4), and since R4 §3.4 lets an errored transfer have
               changed state, our rule that nothing changes is stated and asserted.
Impact:        docs/spec.md REQ-IF and REQ-ERR rows; address decode at Gate 3; a window-sweep test.
Decided by:    me
Supersedes:    none

### D-028 — The APB slave never inserts wait states (seed decision 9)
Date:          2026-11-27
Phase:         2
Decision:      PREADY is high in every Access cycle: every transfer completes in two cycles.
Alternatives:  Wait states for a bounded internal reason such as a synchronous-RAM read (frees the
               storage choice, one cycle more per such read); wait states for line-bound reasons
               (the stall rejected in D-025).
Reason:        R4 §3.1.2 allows a fixed two-cycle completer to tie PREADY high; with D-025 and
               D-026 no transfer needs time; one fixed timing rule is simple to test and assert and
               cannot hang the bus.
Impact:        The RX FIFO head must be valid in the Access cycle: Gate 3 shows this with its cycle
               model (D-024) before seed decision 2 (storage) is taken; docs/spec.md REQ-IF rows.
Decided by:    me
Supersedes:    none

### D-029 — A TXDATA write in the cycle of a shifter pop from a full TX FIFO is dropped (spec open item OI-01)
Date:          2026-11-28
Phase:         2
Decision:      The TX FIFO full flag in the Access cycle of a TXDATA write decides alone: when it is
               set, the write is dropped and TX_OVF is set (D-025) even if the shifter pops in that
               cycle.
Alternatives:  Accept the write when the same cycle frees a slot (no byte lost in that race; the
               shifter's pop then feeds the push and TX_OVF logic combinationally, and D-025's
               "finds the TX FIFO full" needs a new meaning).
Reason:        D-025 as worded; the full flag is a registered level, so the accept path has no
               combinational input from the transmitter; the race is avoided by the driver contract
               of D-025 (read the TX-full status bit before writing). The two variants are told apart
               by scripts/apb_slave_model.py (variants block and accept).
Impact:        docs/spec.md REQ-ERR-001, REQ-ERR-002, REQ-IF-006; Gate 3 TX FIFO push logic.
Decided by:    me (no preference given 2026-11-28; the recommendation taken under the standing
               acceptance of proposals of 2026-11-27)
Supersedes:    none

### D-030 — A read of the write-only TXDATA gets PSLVERR with PRDATA 0 and no side effect (spec open item OI-02)
Date:          2026-11-28
Phase:         2
Decision:      A read of a write-only register (TXDATA) is treated as D-027 treats a write to a
               read-only register: it completes with PSLVERR, PRDATA 0, and changes nothing.
Alternatives:  PRDATA 0 with no error (harmless read; read-only and write-only registers would then
               follow different rules).
Reason:        One rule for every offset and access type: an access a register does not support is an
               error with no side effect, checkable by the same window-sweep test and assertion.
Impact:        docs/spec.md REQ-ERR rows and REQ-IF-008; Gate 3 decode.
Decided by:    me (no preference given 2026-11-28; the recommendation taken under the standing
               acceptance of proposals of 2026-11-27)
Supersedes:    none

### D-031 — PSLVERR is low in every cycle that is not the last cycle of a transfer
Date:          2026-11-28
Phase:         2
Decision:      The slave drives PSLVERR low whenever PSEL, PENABLE or PREADY is low.
Alternatives:  PSLVERR defined in the last cycle only, any value elsewhere (R4 §3.4 allows it).
Reason:        R4 §3.4 recommends it; it costs one AND term (PSLVERR = access and error) and is
               checked by one assertion and one formal property; a requester that samples PSLVERR
               early never sees a false error.
Impact:        docs/spec.md REQ-IF-009.
Decided by:    me (2026-11-28)
Supersedes:    none

### D-032 — APB side effects happen only in the cycle that completes the transfer
Date:          2026-11-28
Phase:         2
Decision:      A cycle that completes no transfer (idle, Setup, or an Access cycle with PREADY low)
               changes no register, FIFO entry or flag through the APB; every effect of a transfer
               takes place once, in the cycle with PSEL, PENABLE and PREADY high.
Alternatives:  No rule beyond "exactly one entry per transfer" (a Setup-cycle store or an idle-cycle
               flag set would pass unchecked).
Reason:        One timing rule for every side effect, checked by one assertion and one formal property;
               it excludes double pops and Setup-cycle pushes; it costs nothing, since the decode is
               qualified by PSEL and PENABLE either way.
Impact:        docs/spec.md REQ-IF-012; scripts/apb_slave_model.py plants double_pop, setup_push,
               setup_ctrl, idle_ovf.
Decided by:    me (2026-11-28)
Supersedes:    none


### D-033 — STATUS is read-only; error events live in INT_STATUS (spec open item OI-05)
Date:          2026-11-30
Phase:         2
Decision:      STATUS holds live levels only and is read-only: a write to it gets PSLVERR with no side
               effect (D-027). Every latched event, the receive errors included, is a bit of INT_STATUS,
               so seed decision 6 (clear semantics) concerns INT_STATUS only.
Alternatives:  Error bits in STATUS, cleared by writing 1 (the seed's "R (+W1C on error bits?)"): two
               registers with clear rules, and REQ-ERR-005 would cover RXDATA only.
Reason:        One rule per register: STATUS shows levels, INT_STATUS latches events (the model D-019
               already uses for TX_OVF); a write to STATUS is then always a driver error, which the bus
               reports.
Impact:        docs/spec.md REQ-ERR-005, REQ-IF-009, REQ-IF-011; the registers batch (seed decision 6);
               scripts/apb_slave_model.py (plant ro_write).
Decided by:    me (2026-11-30)
Supersedes:    none

### D-034 — Formal properties live only in checker modules under formal/
Date:          2026-11-30
Phase:         2 (applies from Gate 5)
Decision:      Formal properties are written only in checker modules under formal/, instantiated under
               `ifdef FORMAL (conventions rule 10); no file in rtl/ holds a formal property. svlint reads
               rtl/ only.
Alternatives:  Properties inside RTL files under `ifdef FORMAL (conventions section 5 as first written),
               which needs a probe of how svlint treats ifdef blocks, since its rule file forbids plain
               `always` and formal properties use clocked `always` blocks (rule 9, p11, p13).
Reason:        The conflict between the style lint and the formal idiom disappears without a tool run;
               RTL files stay free of verification code, so the three readers of make lint see only RTL.
Impact:        conventions sections 2.2 (rule 10) and 5; formal/ layout at Gate 8; make lint scope.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-035 — Where each FPGA tier runs (supersedes D-002 in part)
Date:          2026-11-30
Phase:         2 (applies at Gates 5 and 10)
Decision:      Tier 1 (Yosys resources) runs on the cloud host and in CI. Tier 2: the openXC7 bitstream
               is built on the cloud host (x86_64 Linux); the owner programs the Basys 3 from the Mac
               with openFPGALoader and captures the line with sigrok-cli. Tier 3 (Vivado reports) is
               first tried on the cloud host at Gate 10 entry, with the installer run by the owner; if
               that fails, a short-lived rented x86 Linux VM; with neither, v1.0 ships with its timing
               stated as Tier 1/2 (indicative), as D-003 allows.
Alternatives:  D-002 with conventions section 6 as first written (Tier 2 bring-up on the Mac, a Linux
               container as fallback): the owner has no x86 machine, and the open flow's macOS support
               is community-maintained, while the cloud host is x86_64 Linux.
Reason:        The cloud host already runs the pinned toolchain; only programming and capture need the
               board, which is at the Mac.
Impact:        conventions section 6; Gate 10 plan; README limits.
Decided by:    me (2026-11-30)
Supersedes:    D-002 in part: where each tier runs. Its tiers and their evidence rules stand.


### D-036 — A receiver push in the cycle a read pops a full RX FIFO is kept (spec open item OI-04)
Date:          2026-11-30
Phase:         2
Decision:      When a RXDATA read completes (D-032) while the RX FIFO full flag is set and the receiver
               pushes a byte in the same cycle, the read pops the oldest entry and returns it, and the
               pushed byte is stored as the newest entry: the level stays at the depth, FIFO order is
               kept, and no overrun occurs in that cycle. With the FIFO full the read and the write
               address the same storage slot in that cycle, so the read returns the old entry (read
               before write); the Gate 3 storage choice (seed decision 2) shows that it does.
Alternatives:  Drop the pushed byte, the full flag of the cycle deciding alone as D-029 does on the TX
               side (no term from the APB read in the receiver's push logic, but a byte is lost in a
               race the software cannot avoid by checking a flag first).
Reason:        A dropped TX write can be retried by software after reading the TX-full status; a lost
               RX byte cannot, since the far end does not resend it. The cost is one term from the
               completing RXDATA read into the receiver's push and overrun logic, inside the block.
Impact:        docs/spec.md REQ-FUNC-002 and REQ-IF-005; the RX overrun rows (seed decision 5);
               scripts/apb_slave_model.py (plants full_pop_drop, write_first); Gate 3 storage choice.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-037 — The RX checks observe the receiver's push at the receiver-to-FIFO boundary (second read of the verify record, finding 9)
Date:          2026-11-30
Phase:         2
Decision:      The checkers of the RX rows (REQ-IF-003 to REQ-IF-005, REQ-FUNC-002) take each receiver push,
               its cycle and its byte, from the receiver's push strobe and byte at the receiver-to-FIFO
               boundary, and each pop from a completing RXDATA read at the pins; the model RX level and the
               expected queue are built from those two alone, never from the RX FIFO's state or flags. The
               line monitor on uart_rx gives the byte each frame carries, and the scoreboard compares it with
               the byte at the push strobe.
Alternatives:  Derive the push from the uart_rx pin with a push latency fixed at Gate 3 (black-box, but the
               RX rows could not be closed before that timing choice, and a latency off by one cycle fails a
               correct design or silences the check at the empty-read-with-push corner).
Reason:        The pin shows a frame, not the cycle in which its byte enters the FIFO; the same-cycle corners
               of D-026 and D-036 need that cycle exactly. The push strobe is the receiver's output, not FIFO
               state, so a FIFO or flag bug still cannot hide in the checker.
Impact:        verify record cells of REQ-IF-003 to REQ-IF-005 (private notes); scripts/apb_slave_model.py
               (the checker's own RX queue, plant rx_store_corrupt); the receiver's interface at Gate 3; how the
               testbench reaches an internal signal pair (the probe of the open item on D-034 below).
Decided by:    me (2026-11-30)
Supersedes:    none

### D-038 — The TX checks observe the shifter's pop at the FIFO-to-shifter boundary (verify record, REQ-IF-007)
Date:          2026-11-30
Phase:         2
Decision:      The checkers of the TX rows take each shifter pop, and its cycle, from the shifter's pop
               strobe at the FIFO-to-shifter boundary, and each push from a completing TXDATA write at the
               pins; the model TX level and the expected queue are built from those two alone, never from
               the TX FIFO's state or flags. The byte each frame carries is taken from a line monitor on
               uart_tx and compared with the front of the expected queue.
Alternatives:  Derive the pop from the uart_tx pin with a latency from pop to start bit fixed at Gate 3
               (black-box, but the TX rows could not be closed before that timing choice, and a latency
               off by one cycle gets the corner of D-029 wrong).
Reason:        The pin shows a frame some cycles after its byte leaves the FIFO; D-029 decides a write in
               the cycle of a pop from a full TX FIFO, which needs that cycle exactly. The pop strobe is the
               shifter's input, not FIFO state, so a FIFO or flag bug still cannot hide in the checker. The
               TX counterpart of D-037.
Impact:        verify record cells of the TX rows (private notes; first REQ-IF-007); scripts/apb_slave_model.py
               (the checker's own TX queue); the shifter's interface at Gate 3; the open item on reading an
               internal signal pair on Verilator, which now covers this strobe too.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-039 — An RX overrun drops the new byte and sets RX_OVR (seed decision 5)
Date:          2026-11-30
Phase:         2
Decision:      When the receiver completes a byte while the RX FIFO full flag is set and no RXDATA read
               completes in that cycle, the byte is dropped, the RX FIFO is unchanged, and RX_OVR is set,
               a write-1-to-clear bit in INT_STATUS with its own INT_EN bit (the pattern of D-019). The
               cycle of a completing read is D-036's: no overrun occurs in it.
Alternatives:  Overwrite the oldest entry and store the new byte (software keeps the newest data, but the bytes
               it reads are no longer contiguous, and the FIFO write side needs a pop on overrun).
Reason:        The FIFO keeps contiguous data, as the 16550 [R2 §8.4] and the PL011 [R3 §2.4.3] do: both
               overwrite the new character in the shift register and do not transfer it to the FIFO. The
               flag follows the TX side (D-019, D-025), so software handles both directions alike.
Impact:        docs/spec.md RX overrun rows; scripts/apb_slave_model.py (the drop it already models, plus RX_OVR); the
               register map at Gate 3 (RX_OVR's bit).
Decided by:    me (2026-11-30)
Supersedes:    none

### D-040 — FIFO depth: a power of two from 4 to 256, default 16 (seed decision 1)
Date:          2026-11-30
Phase:         2
Decision:      One parameter DEPTH sets both FIFOs. It is a power of two from 4 to 256, default 16,
               and an illegal value stops elaboration with a parameter check (conventions §2.2 rule 3).
Alternatives:  Any integer from 2 to 256 (the pointers need a wrap compare instead of a free-running lap
               bit, and a depth of 2 or 3 makes coverage bins coincide); a fixed depth of 16 (no reuse).
Reason:        A power of two keeps each pointer a plain counter with a lap bit, as the model already does;
               a minimum of 4 keeps the coverage bins 0, 1 to DEPTH-2, DEPTH-1 and DEPTH distinct; 256 bounds
               the level fields to 9 bits. The default matches the 16-byte FIFOs of the 16550 [R2, General
               Description].
Impact:        RTL parameter and its check; level field widths at Gate 3; scripts/apb_slave_model.py DEPTH; coverage bins of
               REQ-IF-002 and REQ-IF-004.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-041 — A received byte with a framing or parity error is pushed with its error bits
Date:          2026-11-30
Phase:         2
Decision:      A byte received with a framing or parity error is pushed into the RX FIFO with its framing
               and parity error bits stored beside it, and a RXDATA read returns them above PRDATA[7:0] (bit
               positions at Gate 3, OI-06); the matching INT_STATUS bits are set as well (D-033).
Alternatives:  Push the byte and set only the INT_STATUS bits (software cannot tell which byte was bad); drop
               the byte (software never sees bad data but loses it, and the byte count no longer matches).
Reason:        Software can tell which byte was bad and still receives every byte; the PL011 stores three
               error bits with each character in its receive FIFO [R3 §2.4.3]. Cost: two bits per RX FIFO
               entry.
Impact:        docs/spec.md receive error rows; RX FIFO width; OI-06 (RXDATA upper bits); scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-042 — An INT_STATUS bit set by the receiver in the cycle of a W1C write that clears it stays set
Date:          2026-11-30
Phase:         2
Decision:      When the receiver sets an INT_STATUS bit (RX_OVR, framing error, parity error) in the cycle in
               which a completing INT_STATUS write clears that bit, the bit stays set.
Alternatives:  The clear wins (the new event is lost and can go unseen).
Reason:        An event that has just happened again must not be hidden by the clear of the earlier one;
               software sees it at its next read. TX_OVF cannot meet a clear in one cycle (both need a
               completed APB write; spec Conditions), so the rule concerns the receiver's bits.
Impact:        docs/spec.md REQ-FUNC-001 and the receive error rows; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-043 — INT_STATUS bits clear only by a write of 1; reads have no side effect (seed decision 6)
Date:          2026-11-30
Phase:         2
Decision:      Every INT_STATUS bit clears only when a completing INT_STATUS write has a 1 in its position
               (write-1-to-clear); a read of INT_STATUS, like every read but a RXDATA read, has no side effect.
Alternatives:  Clear on read (any read, a debugger's or a second driver's, loses events, and a read gets a side
               effect); both W1C and clear on read (the side-effect drawbacks of clear on read, and harder to
               verify).
Reason:        One rule for the whole register, matching D-019; a status poll or a debugger can read INT_STATUS
               without destroying an event.
Impact:        docs/spec.md REQ-FUNC-001; the verify cells that read INT_STATUS; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-044 — A write of 0 to BAUDDIV gets PSLVERR and is not stored (seed decision 8, O-08)
Date:          2026-11-30
Phase:         2
Decision:      A BAUDDIV write of 0 completes with PSLVERR and leaves BAUDDIV unchanged, as D-027 treats
               an errored write; every value from 1 up is stored. If the Gate 3 receiver model shows a higher
               minimum, every value below it is treated the same way. The reset value is nonzero, set at Gate 3.
Alternatives:  Divide by the value + 1, so every value is legal (as the SiFive UART does, R21 §18.9; BAUDDIV
               would no longer equal D); clamp 0 to 1 (silent, a driver bug goes unseen).
Reason:        A divisor of 0 cannot run the baud generator; the PL011 calls an integer divisor of 0 invalid
               [R3 §3.3.6], and here software is told at once.
Impact:        docs/spec.md BAUDDIV rows; scripts/apb_slave_model.py; the baud generator guard.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-045 — A new BAUDDIV value applies when the transmitter and the receiver are both idle; STATUS.BAUD_PEND shows it pending (O-14)
Date:          2026-11-30
Phase:         2
Decision:      A written BAUDDIV value is held and takes effect at the first cycle in which no frame is in
               flight in either direction (the transmitter and the receiver both idle). A BAUDDIV read returns
               the last value written. A live STATUS bit BAUD_PEND is high from the write until the value is in
               use.
Alternatives:  Load at once, as the 16550 does [R2 §8.3] (a frame in flight is corrupted; software must wait for
               idle); a divisor per direction, each switching at its own frame end (two shadow registers, two
               pending bits).
Reason:        A divisor change never corrupts a frame in flight, as the PL011 waits for the current character
               [R3 §3.3.6]; one divisor serves both directions, so both must be idle.
Impact:        docs/spec.md BAUDDIV and STATUS rows; the baud generator; the Phase 3 item on BAUDDIV loads against RX
               start detection, now designed around this rule.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-046 — One irq from live data conditions and sticky events, each with an INT_EN bit (O-13, O-18)
Date:          2026-11-30
Phase:         2
Decision:      irq is the OR of: three live conditions, TX FIFO empty, RX level at or above RX_THR (D-048) and
               the RX timeout (D-047), each cleared by filling or draining the FIFO; and the sticky W1C events of
               INT_STATUS, TX_OVF, RX_OVR, framing error, parity error and TX_DONE (D-020), each set by its
               event. Every source has its own INT_EN bit.
Alternatives:  Every source a sticky event, TX_EMPTY and RX_AVAIL set on the transition (one mechanism, but a
               driver that clears RX_AVAIL while bytes remain gets no new interrupt until the next byte).
Reason:        Data interrupts that follow the FIFO level cannot be lost by a clear; D-020's reason assumes a TX
               level interrupt, and D-033 keeps only latched events in INT_STATUS.
Impact:        docs/spec.md interrupt rows; INT_EN and INT_STATUS maps at Gate 3; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-047 — The RX timeout: 4 character times with data waiting and no new character or RXDATA read
Date:          2026-11-30
Phase:         2
Decision:      The RX timeout condition is high while the RX FIFO is not empty and neither a received
               character nor a completed RXDATA read has occurred for 4 character times, counted in baud ticks; a
               character or a RXDATA read restarts the count.
Alternatives:  A sticky event after 32 bit periods, cleared by a W1C write or by draining the FIFO, as the PL011
               does [R3 §2.8.4] (two clear paths).
Reason:        Bytes below the threshold are never stranded; 4 character times is the 16550's rule [R2 §8.11],
               and counting in ticks scales it with the rate.
Impact:        docs/spec.md RX timeout row; the receiver's timer; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-048 — RX_THR in CTRL holds 1 to DEPTH; an illegal value gets PSLVERR and nothing is stored
Date:          2026-11-30
Phase:         2
Decision:      CTRL.RX_THR holds a level from 1 to DEPTH (its width follows D-040), reset 1. A CTRL write
               whose RX_THR is 0 or above DEPTH completes with PSLVERR and stores no field of CTRL.
Alternatives:  Four fixed levels in a 2-bit code, as the 16550's FCR6-7 select [R2 §8.5] (no illegal value,
               less choice).
Reason:        Any level suits any DEPTH; an illegal value is refused like a BAUDDIV of 0 (D-044), and reset 1
               behaves as RX not empty.
Impact:        docs/spec.md CTRL rows; CTRL width at Gate 3; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-049 — A set by any source other than the APB beats a W1C clear of the same bit (extends D-042)
Date:          2026-11-30
Phase:         2
Decision:      Every INT_STATUS bit set by a source other than the APB (the receiver's bits, TX_DONE, and any
               later event) stays set when a completing INT_STATUS write clears it in the same cycle.
Alternatives:  Keep D-042 for the receiver's bits only (TX_DONE's clear would win, and a finished transmission
               could go unseen).
Reason:        One rule for the register; no event is ever lost to a clear of an earlier one.
Impact:        docs/spec.md REQ-FUNC-001; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-050 — CTRL fields, reset values and the disabled behaviour
Date:          2026-11-30
Phase:         2
Decision:      CTRL holds TX_EN, RX_EN, PARITY_EN, PARITY_ODD, STOP2, RX_THR (D-048) and LOOPBACK (D-052),
               positions at Gate 3. Reset: both directions disabled, no parity, one stop bit, RX_THR 1, LOOPBACK 0.
               With TX_EN 0, TXDATA writes still fill the TX FIFO, no new frame starts (a frame in flight
               finishes) and uart_tx stays idle high; with RX_EN 0, no new frame is received and RXDATA reads
               still drain the RX FIFO.
Alternatives:  Enabled at reset with 8N1 (the block talks out of reset, but the receiver may capture line noise
               first); PSLVERR on a TXDATA write while TX_EN is 0 (no preload).
Reason:        Software configures, then enables, so nothing runs on the line with a half-written setup, and it
               can preload the TX FIFO.
Impact:        docs/spec.md CTRL rows; the SystemRDL map at Gate 3; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-051 — One clock in v0.1 and v0.5; a separate UART clock with asynchronous FIFOs at v1.0 (seed decision 10, O-10)
Date:          2026-11-30
Phase:         2
Decision:      v0.1 and v0.5 run on PCLK alone. v1.0 adds a UART clock input: the transmitter, the receiver
               and the baud generator run on it, and the TX and RX FIFOs become asynchronous FIFOs between PCLK
               and the UART clock; each clock domain has its own reset synchronizer (D-001). The CDC design is
               Gate 3's.
Alternatives:  One clock in every version, the async FIFO a non-goal (the only crossing the uart_rx
               synchronizer).
Reason:        The CDC talking point the seed names; the Gray-pointer FIFO designs of R18 and R20 are in the
               references.
Impact:        the port list at v1.0; Gate 3 CDC design (O-12); formal and CDC review at Gates 8 and 10; the sprint plan.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-052 — Internal loopback at v1.0
Date:          2026-11-30
Phase:         2
Decision:      At v1.0, CTRL.LOOPBACK set routes the transmitter's serial output to the receiver inside the
               block, ignores uart_rx and holds uart_tx at idle high.
Alternatives:  No loopback (the board test then needs an external loop on the pins).
Reason:        One mux, and a self-test for the board test sequencer (D-008) with no wiring; the 16550 sets its
               serial output to the marking state and loops the transmitter into the receiver [R2 §8.8].
Impact:        docs/spec.md loopback row; the board test (D-008); scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-053 — The simulation testbench instantiates the formal/ checkers, so every ASSUME also runs as an assert in simulation (amends D-034's instantiation)
Date:          2026-11-30
Phase:         2
Decision:      Each checker module under formal/ (D-034) is instantiated by the formal wrapper under FORMAL
               and also by the simulation testbench top under a simulation define; there its ASSUMEs expand to
               asserts (conventions rule 11). A probe at Gate 5 entry shows the instance compiling on Verilator
               and an ASSUME firing on illegal stimulus before anything relies on it.
Alternatives:  A hand-written simulation assertion in assertions/ for each ASSUME (no probe, but two copies of
               every environment constraint that can drift apart).
Reason:        One source for each property; a constraint that formal assumes is checked on the testbench that
               drives the same inputs, so the two flows cannot contradict each other (rule 11's purpose).
Impact:        conventions rules 10 and 11 and section 5; the open item on where the formal checker is instantiated; a
               probe before Gate 5.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-054 — The v1.0 structure is designed at Gate 3 and built in a second pass through Phases 5 to 8 after v0.5
Date:          2026-11-30
Phase:         2
Decision:      Gate 3 designs the single-clock structure and the v1.0 structure together (D-051, D-052), with
               one FIFO interface and synchronous and asynchronous variants. Phases 5 to 8 build and verify the
               single-clock design for v0.1 and v0.5. The v1.0 blocks (the asynchronous FIFOs, the per-domain
               reset synchronizers, the register crossings and the loopback mux) then pass through Phases 5 to
               8 a second time, with formal and the CDC review, before Phase 10.
Alternatives:  Build the two-clock design from the start behind a parameter, v0.1 and v0.5 set to one clock
               (one pass, but the first RTL carries the CDC complexity before anything is verified).
Reason:        v0.1 and v0.5 are verified on the simpler design first; the v1.0 changes are confined to blocks
               behind one interface, so the second pass re-verifies only what changed.
Impact:        PLANS.md section 3 and the phase list; the sprint plan; Gate 3's architecture deliverable.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-055 — Before the v0.5 cut, CI on every push runs lint, the regression and the formal jobs
Date:          2026-11-30
Phase:         2
Decision:      Before v0.5 is cut, a CI workflow runs on every push the three lint readers (conventions rule
               16), the regression and the formal jobs on the pinned toolchain; the GHCR image, Codespaces and the
               rest of D-010 stay at Gate 9.
Alternatives:  v0.5 with the light CI of D-015 only and its RTL results from local runs with stamped reports.
Reason:        v0.5 is the first release whose RTL claims rest on CI; pulling these jobs forward makes them
               evidence anyone can rerun (D-010's aim) without waiting for the image.
Impact:        PLANS.md section 3 and the Phase 8 exit; conventions section 8; Gate 9 scope.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-056 — D-037's method also covers REQ-IF-006 and REQ-ERR-003
Date:          2026-11-30
Phase:         2
Decision:      The checkers of REQ-IF-006 (one pop per read) and REQ-ERR-003 (an empty read leaves the RX
               FIFO) also take each receiver push from the push strobe and each pop from a completing RXDATA
               read at the pins, never from the RX FIFO's state or flags, as D-037 decides for its rows.
Alternatives:  Leave those two rows to checks on the FIFO's own state (a FIFO or flag bug could then hide in
               the checker, the failure D-037 exists to prevent).
Reason:        The empty-read-with-push corner of REQ-ERR-003 and the pop count of REQ-IF-006 need the push
               cycle exactly, as D-037's rows do.
Impact:        verify record cells of REQ-IF-006 and REQ-ERR-003 (private notes).
Decided by:    me (2026-11-30), by agreeing the cell of REQ-IF-006 and approving the cell of REQ-ERR-003
Supersedes:    D-037 in part (its list of rows)

### D-057 — CTRL.LOOPBACK before v1.0: reads 0, a write of 1 gets PSLVERR and stores no field (decision set C-1)
Date:          2026-11-30
Phase:         2
Decision:      In v0.1 and v0.5, which have no loopback mux (D-052, D-054), CTRL.LOOPBACK reads 0, and a CTRL
               write with LOOPBACK 1 completes with PSLVERR and stores no field of CTRL, as D-048 treats an
               illegal RX_THR. From v1.0 the bit is stored and acts as D-052 states.
Alternatives:  The bit reads 0 and a 1 is ignored while the other fields are stored (a driver that relies on
               loopback gets no sign that it is absent); build the loopback mux already in v0.1 (changes D-052 and
               D-054, which make it a second-pass block).
Reason:        Software is told at once that the feature is absent, with the one refusal rule CTRL already has
               (D-048).
Impact:        docs/spec.md CTRL rows; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-058 — INT_EN resets to 0 (decision set C-2)
Date:          2026-11-30
Phase:         2
Decision:      Every INT_EN bit resets to 0, so irq is low out of reset.
Alternatives:  The sticky error events enabled at reset (irq could rise before software has configured the block).
Reason:        The live TX-empty condition (D-046) is true out of reset, so any enabled source would raise irq at
               once; the 16550 resets its Interrupt Enable Register to all zeros [R2 Table I].
Impact:        docs/spec.md interrupt rows; the register map at Gate 3; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-059 — A break on uart_rx is unsupported behaviour, stated with its outcome (decision set C-3)
Date:          2026-11-30
Phase:         2
Decision:      Break detection stays a non-goal (seed: non-goals). The spec states, as unsupported behaviour, that
               a break (uart_rx low for longer than a frame) is received as a byte 0x00 with its framing error bit
               (D-041) and sets the INT_STATUS framing error bit, with no break indication; how many such bytes
               one break gives is fixed by the Gate 3 receiver.
Alternatives:  Leave the outcome unstated (an input the block can see would have no stated result).
Reason:        Every input gets a defined or stated outcome; the count depends on how the receiver re-arms (D-017
               and the Gate 3 receiver), so it is named for Gate 3. The 16550 loads one zero character per break
               [R2 §8.4].
Impact:        docs/spec.md Unsupported behaviour; the Gate 3 receiver; a directed test at Gate 5.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-060 — The idle D-045 reads is each state machine's IDLE state (decision set C-4)
Date:          2026-11-30
Phase:         2
Decision:      A held BAUDDIV value applies in the first cycle in which the transmitter's state machine is in its
               IDLE state (no frame in flight; the TX FIFO may hold bytes) and the receiver's state machine is in
               its IDLE state (no start edge being checked and no frame being received). A frame that starts in
               that cycle runs at the new divisor.
Alternatives:  Also wait for the TX FIFO empty (STATUS.tx_idle): a TX FIFO that software keeps fed never lets the
               value apply.
Reason:        D-045 asks for no frame in flight, which the state machines show; BAUD_PEND tells software when the
               value applies.
Impact:        docs/spec.md BAUDDIV rows; the baud generator; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-061 — The RX timeout counts the character time of the frame format in CTRL (decision set C-5)
Date:          2026-11-30
Phase:         2
Decision:      The 4 character times of D-047 are counted in 16x ticks for the frame format CTRL selects: 640
               ticks at 8N1, 704 at 8N2 or with parity and 1 stop bit, 768 with parity and 2 stop bits
               (scripts/rx_timeout_ticks.py).
Alternatives:  One compare value of 768 ticks for every format (20.0 % longer than needed at 8N1, by the same
               script).
Reason:        The 16550 counts the programmed frame, the second stop bit included [R2 §8.11]; the compare is a mux
               of three constants on a 10-bit counter.
Impact:        docs/spec.md RX timeout row; the receiver's timer; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-062 — The framing error checks the first stop bit only (decision set C-6)
Date:          2026-11-30
Phase:         2
Decision:      A received byte has a framing error when the stop bit after its last data or parity bit is sampled
               0. With CTRL.STOP2 set, the second stop bit is not checked.
Alternatives:  Check both stop bits (stricter; the receiver stays busy through the second stop bit).
Reason:        The 16550 sets its framing error when the stop bit following the last data bit or parity bit is
               detected as a logic 0 [R2 §8.4]; the transmitter still sends two stop bits, which is what the far
               end needs.
Impact:        docs/spec.md receive error rows; the Gate 3 receiver; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-063 — A byte dropped by an RX overrun sets only RX_OVR, and restarts the RX timeout (decision set C-7)
Date:          2026-11-30
Phase:         2
Decision:      When an RX overrun drops a byte (D-039), only RX_OVR is set: the byte's framing and parity errors
               set no INT_STATUS bit. Every character the receiver completes, pushed or dropped, restarts the RX
               timeout count (D-047).
Alternatives:  Set the framing and parity bits for the dropped byte too (INT_STATUS would report an error in a
               byte software never sees); restart the timeout only on a pushed byte.
Reason:        The framing and parity bits stay tied to bytes software can read (D-041); the 16550's timeout
               counts every received character [R2 §8.11].
Impact:        docs/spec.md receive error and RX timeout rows; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-064 — A frame being received when RX_EN is cleared finishes and is pushed (decision set C-9)
Date:          2026-11-30
Phase:         2
Decision:      Clearing CTRL.RX_EN stops new frames from starting; a frame whose start edge the receiver has
               already detected finishes and is pushed (or dropped by an overrun) as usual.
Alternatives:  Abort the frame and return the receiver to IDLE at once (a partial byte is lost without a sign).
Reason:        The same rule as the transmitter (D-050): a frame in flight is never cut.
Impact:        docs/spec.md CTRL rows; the Gate 3 receiver; scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-065 — A frame-format change applies from the next frame in each direction (decision set C-10)
Date:          2026-11-30
Phase:         2
Decision:      The transmitter and the receiver each take PARITY_EN, PARITY_ODD and STOP2 at the start of a frame
               and keep them to its end; a CTRL write during a frame applies from the next frame in that direction.
Alternatives:  No capture: a change during a frame is unsupported behaviour and can corrupt that frame (software
               waits for idle).
Reason:        A frame in flight is never corrupted, as D-045 decides for the divisor; the cost is about three
               flops per direction.
Impact:        docs/spec.md CTRL rows; the Gate 3 transmitter and receiver; the RX timeout compare (D-061 reads the
               format in CTRL); scripts/apb_slave_model.py.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-066 — The line rows' checkers read named internal signals, never a FIFO's state (decision set C-11)
Date:          2026-11-30
Phase:         2
Decision:      The checkers of the rows for D-039 to D-065 read these DUT-internal signals at their boundaries and
               nothing else inside the DUT: the receiver's push strobe and byte and the shifter's pop strobe (as
               D-037 and D-038 decide for their rows), the baud tick, the IDLE state of the transmitter's and of the
               receiver's state machine, the receiver's detecting tick, the synchronized uart_rx and its previous
               sample, and the divisor in use; never a FIFO's state or flags. How the testbench reads them is the
               open item on how the testbench reads the push and pop strobes (Gate 5).
Alternatives:  Pins only (the line rows' timing rules, the divisor load and the start-edge rule cannot then be
               checked at the cycle the rows state); every internal signal the checker finds useful (the checker
               could then share the DUT's bugs, as a FIFO-flag-based level would).
Reason:        The rows state behaviour at internal boundaries (a load in an IDLE cycle, a frame start at the
               detecting tick); reading a named, small set keeps the expected values independent of the DUT's
               storage, as D-037 does for the RX rows.
Impact:        the verify cells of the rows for D-039 to D-065 (private verify record); the Gate 5 probe of the open
               item on the strobes, now covering these signals; the Gate 3 design names each signal.
Decided by:    me (2026-11-30, accepting the proposal with the verify drafts)
Supersedes:    none; extends D-037, D-038 and D-056 to these rows and signals

### D-067 — "script" joins the Verify methods of docs/spec.md (decision set C-11)
Date:          2026-11-30
Phase:         2
Decision:      The Verify method of a requirement may also name script: a structural check run on the design by a
               script (for example the clock of every flop), which counts with sim, assertion, formal and board as
               a check that runs, so review still never stands alone. check_docs check 8 accepts it.
Alternatives:  Keep the five methods and waive check 8 for a structural row such as REQ-NF-001 (a waiver for a row
               whose check does run); write such a row as sim (wrong: nothing is simulated).
Reason:        A structural requirement is checked by a script on the netlist, with its own planted failure; naming
               that method keeps the column true and check 8 unwaived.
Impact:        scripts/check_docs.py check 8 (methods and self-test); REQ-NF-001 (script, review); D-023's list of
               methods.
Decided by:    me (2026-11-30)
Supersedes:    D-023 in part (the list of Verify methods)

### D-068 — The far end may be ±3 % off the nominal rate; the rates promised at PCLK 100 MHz are 9600 to 230400 (O-11 at Gate 2)
Date:          2026-11-30
Phase:         2
Decision:      The receiver takes every frame, back-to-back bursts included, in every frame format, from a far end
               whose bit rate is within ±3 % of the nominal rate. At PCLK 100 MHz the nominal rates promised are
               9600, 19200, 38400, 57600, 115200 and 230400 baud, each with BAUDDIV = round(PCLK / (16 × rate));
               460800 and 921600 are not promised at 100 MHz.
Alternatives:  ±2 % (no source in the references); the board's far end only (the FT2232H's own error, which
               promises nothing for any other far end); rates up to 115200 only.
Reason:        FTDI states that a link should work without errors when the actual rate is within ±3 % of the
               required one [R15 p. 4] (F-16, stated for its older devices). The block's own error at the promised
               rates is at most 0.469 %, and -3.119 % at 460800 and 921600 (D = 14 and 7), by
               scripts/baud_tolerance.py, so the receiver must absorb a mismatch of up to 3.47 % at 57600 (the same
               script). The Gate 2 model receiver passes ±3 % at every promised rate and format
               (scripts/apb_slave_model.py, 108 back-to-back bursts, a phase sweep at 230400 among them), a claim until the Gate 5 tests pass (D-024).
Impact:        docs/spec.md REQ-TIM-004 and the coverage of REQ-FUNC-016; open item OI-13 closed; the Gate 3
               receiver must keep this tolerance (O-11: its re-arm and sample point are chosen against it).
Decided by:    me (2026-11-30)
Supersedes:    none

### D-069 — The block meets timing at PCLK 100 MHz on the Basys 3's XC7A35T (Gate 2 clock target)
Date:          2026-11-30
Phase:         2
Decision:      The clock target of the block is PCLK 100 MHz, met on the Basys 3's XC7A35T from v0.5: shown by
               the Tier 2 open-flow timing report at Gate 10, and by the Tier 3 Vivado report at v1.0 where a host
               for it exists (D-035). Area, FPGA resources and power have no target at Gate 2: the resource
               budget is set at Gate 3 once the FIFO storage is chosen, and power is measured and stated at v1.0.
Alternatives:  No clock target, Fmax measured and stated at Gate 10 (REQ-TIM-004's promised rates rest on PCLK
               100 MHz, so nothing would require the clock they assume); a resource budget now (no basis before
               the architecture).
Reason:        The board's only oscillator is 100 MHz (F-13) and D-068 promises its rates at that PCLK; a budget
               set before the FIFO storage is chosen would be invented.
Impact:        docs/spec.md REQ-NF-003 and open items OI-14 (resource budget) and OI-15 (power); Gate 10
               timing evidence.
Decided by:    me (2026-11-30)
Supersedes:    none

### D-070 — The clock target of D-069 holds from v1.0, not v0.5
Date:          2026-11-30
Phase:         2
Decision:      REQ-NF-003 (PCLK 100 MHz met on the XC7A35T) is a v1.0 requirement: its evidence is the Gate 10
               timing report (Tier 2, then Tier 3 where a host exists, D-035); v0.5 states no timing.
Alternatives:  Keep v0.5 and run the Tier 2 timing script before the v0.5 cut at the Phase 8 exit (pulls Gate 10
               work into the sprint).
Reason:        v0.5 is cut at the Phase 8 exit (D-003), before any timing report exists, and no timing is claimed
               without the tool report (AGENTS.md §11); found by the second read of docs/spec.md (S-01).
Impact:        docs/spec.md REQ-NF-003 (Stage, Basis, cell).
Decided by:    me (2026-11-30)
Supersedes:    D-069 in part (from v0.5)

### D-071 — Register map: bit layout and reset values (decision set M-1; closes OI-06 and OI-08)
Date:          2026-11-30
Phase:         3
Decision:      The map in rdl/uart_regs.rdl, offsets as the seed map. RXDATA: [7:0] the byte, [8] its framing error,
               [9] its parity error. STATUS: [0] TX FIFO empty flag, [1] TX FIFO full flag, [2] RX FIFO empty flag,
               [3] RX FIFO full flag, [4] TX_IDLE (the TX FIFO empty flag and the transmitter state machine in its
               IDLE state, both), [5] BAUD_PEND. CTRL: [0] TX_EN, [1] RX_EN, [2] PARITY_EN, [3] PARITY_ODD, [4] STOP2,
               [5] LOOPBACK, [16:8] RX_THR (9 bits at every DEPTH). BAUDDIV: [15:0] the divisor, reset 54. INT_EN and
               INT_STATUS share positions: [0] TX FIFO empty, [1] RX level at or above RX_THR, [2] RX timeout (live,
               read-only in INT_STATUS, a write of 1 to them does nothing), [3] TX_OVF, [4] RX_OVR, [5] framing error,
               [6] parity error, [7] TX_DONE (sticky, W1C). Bits no field names read 0 and ignore writes (no PSLVERR).
               Reset: PARITY_ODD 0, INT_STATUS sticky bits 0, the FIFOs empty, so STATUS reads TX empty, RX empty
               and TX_IDLE 1 and the other bits 0.
Alternatives:  RXDATA error bits at [31:30]; RX_THR as wide as DEPTH needs (5 bits at DEPTH 16); BAUDDIV of 10
               bits (slowest rate 6110 at 100 MHz) or 12 bits; INT_STATUS holding only the five sticky bits, the live
               conditions read from STATUS; FIFO levels in STATUS; PSLVERR on a write of 1 to an unnamed bit.
Reason:        FE and PE at [8] and [9] follow the PL011 data register [R3 §3.3.1, Table 3-2]. A fixed RX_THR field
               keeps one layout for software at any DEPTH, and values above DEPTH already get PSLVERR (D-048). 16
               divisor bits reach 95 baud at 100 MHz and leave room for the v1.0 UART clock (OI-16); 54 gives 115200
               at 100 MHz (scripts/baud_tolerance.py). Shared INT_EN and INT_STATUS positions let software find the
               cause of irq in one read. No requirement asks for FIFO levels. PSLVERR stays limited to the rules
               decided (D-027, D-044, D-048, D-057).
Impact:        rdl/uart_regs.rdl, rdl/gen/uart_regs.h, docs/register_map.md (make rdl, scripts/rdl_gen.py);
               scripts/apb_slave_model.py constants (checked against the map by rdl_gen.py R2); docs/spec.md OI-06
               and OI-08 closed, every "OI-06"/"OI-08" reference swept; new rows needed for the STATUS read value
               (TX_IDLE and the FIFO flags) and the INT_STATUS live bits (owner, verify batch).
Decided by:    me (2026-11-30, "I accept M-1")
Supersedes:    none

### D-072 — FIFO storage: an inferred array with synchronous write and asynchronous read (decision set 2, S2-1)
Date:          2026-12-01
Phase:         3
Decision:      Each FIFO's storage is an inferred array, written on the clock edge and read combinationally (the memory
               form of R20 §6.2, Example 3), so that 7 series synthesis maps it to LUT RAM; no block RAM. The array has
               no reset (written before read, D-001); the pointers and flags reset, and a read of the empty RX FIFO
               returns 0 through the read path (D-026). OI-14's form: no block RAM, FIFO storage in LUT RAM, and the LUT
               and flip-flop ceilings are set at Gate 5 from the first Tier 1 synthesis of the v0.1 RTL with a stated
               margin (OI-14 moves to Gate 5).
Alternatives:  The array in flip-flops; a registered read.
Reason:        scripts/fifo_budget.py (Yosys 0.69, synth_xilinx -family xc7, Tier 1): DEPTH 16 x 10 bits maps to 2
               RAM32M, against 85 LUT and 160 FF in flip-flops; DEPTH 256 x 10 bits to 16 RAM64M and 16 LUT, against
               1714 LUT and 2560 FF. Each RAM32M and RAM64M maps to four SliceM LUT6s [R13]; the XC7A35T has 5,200
               slices and 400 Kb of distributed RAM [R10 Table 4]. The asynchronous read keeps RXDATA's read in the cycle
               of the transfer (no wait states, D-028) without a prefetch register, which a registered read would need.
               At v1.0 the same array is the dual-clock FIFO memory, written in one domain and read in the other
               (D-051).
Impact:        docs/spec.md OI-14 (gate 5); the Gate 5 RTL of both FIFOs; scripts/fifo_budget.py.
Decided by:    me (2026-12-01, "I accept all", decision set 2)
Supersedes:    none

### D-073 — Receiver: one sample at tick 8 on the shared tick, re-armed at the first stop bit's sample, with false-start rejection (decision set 2, S2-2)
Date:          2026-12-01
Phase:         3
Decision:      The receiver detects the start edge on a baud tick against the previous sample (D-017), samples each bit
               once at tick 8 after the detecting tick, decides the first stop bit at its sample and pushes there
               (D-062), and returns to IDLE in that cycle, so the next start edge can be seen from the next tick. A
               start bit whose tick-8 sample is 1 is a false start: the receiver returns to IDLE with no push. The
               minimum legal BAUDDIV stays 1 (OI-09 closed, D-044 stands). Change BAUDDIV only while uart_rx is idle:
               a load of another value while a start bit is on the line delays that frame's detection by up to one tick
               of the old divisor (stated as unsupported behaviour).
Alternatives:  Majority of ticks 7, 8, 9 with IDLE after the decision (the Gate 1 study's proposal); majority with
               re-arm in STOP; a receiver counter restarted at the edge, with one sample or a majority; no false-start
               rejection.
Reason:        scripts/rx_model.py against REQ-TIM-004 (D-068): worst margin +0.675 points fast and +1.312 slow (8E1),
               +1.108 fast at 8N1, at every promised rate. The study's majority receiver leaves +0.062 and fails (-0.539
               at 8E1) under a load that restarts the counter; a restarted receiver counter doubles the fast margin but
               needs a second divisor counter, supersedes D-017 for the receiver and rewords REQ-FUNC-016. Without
               false-start rejection a 1-cycle low glitch on an idle line seen on a tick pushes 0xFF with no error bit
               (model part 3); with it no glitch up to 431 cycles at D = 54 pushes anything. The model gives the same
               limits at D = 1 to 4 as at large D.
Impact:        docs/spec.md: REQ-FUNC-016 (sample point fixed), a new row for false-start rejection, Unsupported
               behaviour (BAUDDIV change with a start bit on the line), OI-09 closed; scripts/apb_slave_model.py
               (false-start rejection and its planted bug); the project's RX re-arm open item closed.
Decided by:    me (2026-12-01, "I accept all", decision set 2)
Supersedes:    none

### D-074 — A BAUDDIV load keeps the baud tick counter running (decision set 2, S2-2; part of OI-12)
Date:          2026-12-01
Phase:         3
Decision:      In the load cycle (D-045) the baud generator's counter is not restarted: it keeps counting and gives the
               next tick in the first cycle in which it has reached the new divisor minus 1 (at once if it is already
               there), then one tick every N cycles (REQ-TIM-003).
Alternatives:  Restart the counter at 0 on a load (the Gate 2 model's convention).
Reason:        scripts/rx_model.py part 2: with the counter kept, a load that rewrites the divisor in use leaves every
               receiver limit unchanged; a restart delays a start edge's detection by up to D - 1 more cycles (2D - 2 in
               all, the open item of 2026-11-27), cutting D-073's fast margin to +0.067 points.
Impact:        docs/spec.md OI-12 (the tick interval across a load: settled; the load and BAUD_PEND cycles stay open);
               scripts/apb_slave_model.py (load convention); the BAUDDIV-load open item closed.
Decided by:    me (2026-12-01, "I accept all", decision set 2)
Supersedes:    none

### D-075 — The v1.0 UART clock (decision set 2, S2-3; OI-16)
Date:          2026-12-01
Phase:         3
Decision:      From v1.0 the block takes the UART clock as a port of any frequency. REQ-TIM-004's promise is stated at a
               UART clock of 100 MHz, so D-068's rates and BAUDDIV's reset value 54 (D-071) stand; the datasheet gives
               BAUDDIV = round(f_uart / (16 x rate)) for other clocks. REQ-NF-003's 100 MHz target applies to both
               clocks. On the Basys 3 both clocks come from the board's 100 MHz oscillator, so the board does not
               exercise unrelated phases: the crossing's evidence comes from simulation with unrelated clock periods,
               formal on the FIFO pointers, the structural script and the written review (D-077), and the datasheet
               states the limitation.
Alternatives:  The UART clock from an MMCM at another frequency (R23, added 2026-12-01 for it): exercises the crossing
               on the board, but needs a new rate table and tolerance run.
Reason:        Keeps every number already checked by script (baud_tolerance.py, rx_model.py) and the register map; no
               clocking primitive is needed in the board top before Gate 10.
Impact:        docs/spec.md OI-16 closed, REQ-TIM-004 and REQ-NF-003 wording; the v1.0 port list; the datasheet.
Decided by:    me (2026-12-01, "I accept all", decision set 2)
Supersedes:    none

### D-076 — Same-cycle rules at v1.0: each holds in the domain that owns the state (decision set 2, S2-3; OI-11)
Date:          2026-12-01
Phase:         3
Decision:      At v1.0 every rule that compares a PCLK event with a transmitter or receiver event in one cycle holds in
               the clock domain that owns the state. FIFO rules (D-029, D-036, D-039) are decided on each side's own
               pointers, full and empty as that side sees them (asserted on time, removed late [R20 §5.4]). Events from
               the UART domain to INT_STATUS (framing and parity error, RX_OVR, TX_DONE) cross by a toggle synchronizer
               and set their bit in the PCLK cycle they arrive, where D-042 holds. CTRL and BAUDDIV cross by a request
               and acknowledge handshake that holds the value until acknowledged; the load cycle (D-045) is decided in
               the UART domain and BAUD_PEND falls when the acknowledge reaches PCLK. The RX timeout counts in the UART
               domain; its restart by an RXDATA read crosses with the read pointer and the live condition crosses back.
               Each crossing's latency bound, in cycles of each clock, is stated in its row; the v1.0 row texts are one
               verify batch at Gate 3 exit (OI-11 stays open until then).
Alternatives:  One clock at v1.0 as well (against D-051); rules restated row by row with no common principle.
Reason:        One principle for every row keeps the v1.0 rows consistent and checkable by the same checker method;
               R20's FIFO gives the flag behaviour the FIFO rules must name.
Impact:        docs/spec.md OI-11 and the rows it names; the v1.0 RTL and checkers.
Decided by:    me (2026-12-01, "I accept all", decision set 2)
Supersedes:    none

### D-077 — CDC sign-off scope (decision set 2, S2-3)
Date:          2026-12-01
Phase:         3
Decision:      CDC sign-off is a written review plus a structural script on the Yosys netlist that lists every flip-flop
               whose input comes from the other clock domain and refuses one that does not go through a listed
               synchronizer (2-flop synchronizer, Gray pointer synchronizer, handshake). The script is shown failing on
               a planted unsynchronized path before it is relied on.
Alternatives:  The written review alone.
Reason:        No free CDC tool is in the toolchain (D-013); a script makes the structural part repeatable and testable
               (conventions rule 18).
Impact:        A Gate 8 or Gate 10 script and its must-fail fixture; the v1.0 pass (D-054).
Decided by:    me (2026-12-01, "I accept all", decision set 2)
Supersedes:    none

### D-078 — Receiver sample point: majority of ticks 7, 8 and 9, with re-arm in STOP (supersedes D-073 in part)
Date:          2026-12-01
Phase:         3
Decision:      Each bit the receiver takes (start, data, parity, stop) is the majority of the synchronized samples at ticks
               7, 8 and 9 of that bit after the detecting tick, decided at tick 9. A start bit whose majority is 1 is a
               false start: the receiver returns to IDLE with no push. The first stop bit is decided and the byte pushed at
               its tick 9 (D-062). Re-arm in STOP: when the first stop bit's majority is 1 and its tick-9 sample is 0, the
               receiver starts the next frame at that tick, as if a start edge had been detected there (RX_EN 1, the
               format taken then, D-065); otherwise it returns to IDLE and waits for a falling edge (D-017). D-073's
               shared tick, IDLE return, false-start rejection, minimum BAUDDIV and usage rule stand.
Alternatives:  One sample at tick 8 (D-073); the majority with IDLE after the tick-9 decision and no re-arm.
Reason:        A one-tick spike on a sample flips a bit with no error bit when there is no parity; the vote outvotes it
               (scripts/rx_model.py part 3: 0x00 with a spike at tick 8 of a data bit received as 0x00, as 0x04 with
               one sample), as PL011 and the FE310 UART do [R3 §2.4.3; R21 §18.9]. Deciding at tick 9 costs a tick before
               the next start edge can be seen: without the re-arm the fast margin at 8E1 falls to +0.062 points; with it
               the margins equal D-073's, +0.675 fast and +1.310 slow (rx_model.py part 1).
Impact:        docs/spec.md REQ-FUNC-016, REQ-FUNC-020, a new row for the re-arm, REQ-TIM-004's twin; scripts/rx_model.py
               (the decided receiver); scripts/apb_slave_model.py (the vote, the re-arm, the plants no_vote and no_rearm,
               a mid-bit spike and a far end between the two limits).
Decided by:    me (2026-12-01, "Majority with re-arm in STOP", after "Sample point is voting majority of ticks 7,8 and 9")
Supersedes:    D-073 in part (the sample point and the stop decision tick)

### D-079 — The decoded address window: parameter ADDR_W, default 12 (decision set 3, S3-1; closes OI-03)
Date:          2026-12-01
Phase:         3
Decision:      PADDR is ADDR_W bits wide and every bit is decoded (D-027). ADDR_W is a parameter, legal 5 to 32,
               default 12 (a 4 KB window); an elaboration check refuses a value outside that range.
Alternatives:  A fixed 32-byte window (5 bits); a parameter with default 5.
Reason:        With the whole PADDR decoded, no access in the slot aliases a register (D-027's reason). 4 KB is the
               footprint PL011 states for its map [R3 §3.3.15]; PADDR can be up to 32 bits wide [R4 §2.1]; 5 bits is
               the smallest width that holds the map (0x00 to 0x18, D-071). Cost: a 12-bit compare instead of 5.
Impact:        docs/spec.md OI-03 closed, REQ-ERR-004 (window width); the window sweep (4096 offsets at the default;
               scripts/apb_slave_model.py WINDOW already 0x1000); the port list (D-085).
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none

### D-080 — Clock and reset ports: pclk, presetn, and clk_uart at v1.0 (decision set 3, S3-2; closes OI-07)
Date:          2026-12-01
Phase:         3
Decision:      The APB clock and reset ports keep R4's names in lower case: `pclk` and `presetn`. The v1.0 UART clock is
               `clk_uart`. `presetn` is the block's only reset pin: asynchronous assertion, deassertion synchronized by
               a 2-flop reset synchronizer per clock domain inside the block (at v1.0 one into pclk and one into
               clk_uart).
Alternatives:  `clk` and `rst_n` as conventions §3 and D-001 name them; a separate UART reset pin at v1.0.
Reason:        R4 names the clock PCLK and the reset PRESETn, active low, normally connected to the system bus reset
               [R4 §2.1], so an integrator wires by those names, and the other APB ports already use R4's names
               (conventions §3). One reset pin needs no reset-ordering rule between domains.
Impact:        conventions §3 and §4 (presetn is D-001's rst_n, the one active-low name without `_n`); docs/spec.md
               OI-07 closed, the rows that name the rst_n pin; the port list (D-085).
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none (amends the naming of D-001, not its rule)

### D-081 — The BAUDDIV load cycle and BAUD_PEND's fall (decision set 3, S3-3 a and b; part of OI-12)
Date:          2026-12-01
Phase:         3
Decision:      A legal BAUDDIV write sets a pending register at the end of the cycle in which it completes. The load cycle
               is the first later cycle in which the pending register is 1 and both state machines are in IDLE as the
               cycle starts (D-060); at its end the divisor in use takes the held value and the pending register
               clears. A write that completes in a load cycle is held for the next load (the last write wins).
               STATUS.BAUD_PEND is the pending register: a STATUS read that completes in the load cycle reads 1, and
               reads from the next cycle read 0.
Alternatives:  Load in the write's own completing cycle when both are idle; BAUD_PEND as pending and not load (reads 0
               in the load cycle), a path from both state machines into PRDATA.
Reason:        Every term is a register as the cycle starts, so no path runs from the APB decode or the state machines
               into the divisor or PRDATA; it is the Gate 2 model's convention (scripts/apb_slave_model.py), so no model
               change.
Impact:        docs/spec.md OI-12 (the load and BAUD_PEND cycles settled), REQ-FUNC-004, REQ-FUNC-006.
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none

### D-082 — The transmitter starts a frame only in a tick cycle (decision set 3, S3-3 c; closes OI-12)
Date:          2026-12-01
Phase:         3
Decision:      The transmitter pops the TX FIFO only in a cycle in which the baud generator ticks, so the start bit, like
               every later bit, lasts 16 ticks, 16N cycles.
Alternatives:  Pop in any cycle (the Gate 2 model): the start bit lasts 15N + 1 to 16N cycles.
Reason:        scripts/tx_start_align.py: popping in any cycle makes the start bit up to 0.0624 bit short at the
               promised rates and moves every later edge early by that much, costing an ideal far end 0.597 points
               (8N1) or 0.545 points (8E1) of its slow-side margin. Aligning costs one AND term on the pop and a wait
               of at most N - 1 cycles before a frame starts.
Impact:        docs/spec.md OI-12 closed, REQ-FUNC-015 (the start bit 16 ticks from a tick-cycle pop); the frame
               trackers of REQ-FUNC-008, 009, 012, 013; scripts/apb_slave_model.py (the pop waits for a tick; plant
               pop_any_phase).
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none

### D-083 — A LOOPBACK change applies with both state machines in IDLE; the loopback mux follows the synchronizer (decision set 3, S3-4; closes OI-10)
Date:          2026-12-01
Phase:         3
Decision:      At v1.0 a CTRL write that changes LOOPBACK is held; the loopback in use takes the written value in the
               first later cycle in which both state machines are in IDLE as the cycle starts (D-060's condition, as a
               BAUDDIV load, D-081). A CTRL read returns the written value. No STATUS bit is added. The loopback mux
               selects between the transmitter's serial output and the output of the uart_rx 2-flop synchronizer, so the
               synchronizer's input is a pin-to-flop path. Leaving loopback while the far end is in a frame is a
               receiver enabled during a far-end frame (REQ-FUNC-010's case).
Alternatives:  The change applies at once, a change in flight stated as unsupported (a frame on uart_tx is cut: the far
               end can take a wrong byte with no error bit); a per-direction switch at frame boundaries (the receiver
               can see a TX frame from its middle).
Reason:        No frame is ever cut on either path, with one flop and D-060's term that the BAUDDIV load already builds;
               the mux after the synchronizer keeps the structural CDC script of D-077 free of a combinational exception.
Impact:        docs/spec.md OI-10 closed, REQ-FUNC-014; scripts/apb_slave_model.py (the held loopback and the mux after
               the synchronizer; plants loop_now and loop_pre_sync); the board sequencer (D-086).
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none

### D-084 — The v1.0 crossing structures (decision set 3, S3-5; part of OI-11)
Date:          2026-12-01
Phase:         3
Decision:      Every synchronizer is 2 flops. CTRL and BAUDDIV each cross from pclk to clk_uart by their own 4-phase
               request and acknowledge handshake that holds the value until acknowledged; a write while one is in
               flight is held and sent next (the last wins). The framing and parity errors, RX_OVR and TX_DONE each cross
               to pclk by a toggle synchronizer. The TX and RX FIFOs are the Gray-pointer asynchronous FIFO of R20.
Alternatives:  3-flop synchronizers; one handshake carrying CTRL and BAUDDIV together; pulse synchronizers with a
               minimum spacing rule.
Reason:        The structures D-076 named, made concrete so each crossing's latency bound can be measured; 2 flops as
               D-001's reset synchronizer; one handshake per register keeps a CTRL write from waiting on a BAUDDIV load.
Impact:        the v1.0 RTL and the CDC script (D-077); the v1.0 rows (D-087).
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none

### D-085 — Port list, parameters and modules (decision set 3, S3-6)
Date:          2026-12-01
Phase:         3
Decision:      Ports: pclk, presetn, psel, penable, pwrite, paddr[ADDR_W-1:0], pwdata[31:0] in; prdata[31:0], pready,
               pslverr out; uart_rx in (asynchronous, 2-flop synchronizer); uart_tx out (registered); irq out; at v1.0
               clk_uart in. Parameters: DEPTH (D-040), ADDR_W (D-079). Modules, one per file: apb_uart (top), uart_regs,
               uart_fifo (v1.0 adds uart_async_fifo), uart_baud, uart_transmitter, uart_receiver, uart_sync2,
               uart_rst_sync. The block diagram is the one in the decision set (private set3_proposal.md), to be drawn
               in docs/architecture.md.
Alternatives:  Engines named uart_tx and uart_rx (the same names as two ports).
Reason:        The APB3 signal set of A-01 with the names of D-080; no module shares a port's name.
Impact:        docs/architecture.md (new); the RTL file list at Gate 5.
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none

### D-086 — The board test sequencer (decision set 3, S3-7; designs D-008)
Date:          2026-12-01
Phase:         3
Decision:      An FSM in rtl/board/ is the APB requester on the Basys 3: after reset it writes BAUDDIV 54 and CTRL with
               TX_EN and RX_EN; at v1.0 it runs a loopback self-test (LOOPBACK set, one byte sent, STATUS polled until
               the RX FIFO is not empty, RXDATA compared; LD0 on pass, LD1 on fail; LOOPBACK cleared); it sends a fixed
               ASCII message from a ROM in rtl/board/, polling STATUS so a TXDATA write never finds the TX FIFO full;
               then it echoes RXDATA to TXDATA forever, polling STATUS. The centre button is the reset (presetn its
               inverse). The same top runs as the simulation integration test.
Alternatives:  Interrupt-driven (needs irq logic in the sequencer); no self-test.
Reason:        Polling needs no interrupt logic (irq is checked in simulation, REQ-FUNC-007); writing BAUDDIV exercises
               its path and BAUD_PEND on the board; the loopback self-test needs no wiring (D-052).
Impact:        rtl/board/ at Gate 10; the integration test; the LED pins to confirm before Gate 10.
Decided by:    me (2026-12-01, "I accept all", decision set 3)
Supersedes:    none

### D-087 — The v1.0 row texts are written at the start of the v1.0 pass (amends D-076's timing; OI-11)
Date:          2026-12-01
Phase:         3
Decision:      The v1.0 rule of each row OI-11 names is written, as verify batches, at the start of the v1.0 pass (D-054),
               with each crossing's latency bound measured on the v1.0 RTL in simulation at unrelated clock periods, not
               at Gate 3 exit. Gate 3 fixes the principle (D-076) and the structures (D-084). OI-11 moves to that pass.
Alternatives:  The row texts at Gate 3 exit (D-076), with the bounds from a separate CDC cycle model.
Reason:        The sprint and the usage budget: a separate model of the crossings would be built only to be replaced by
               the RTL measurement; v0.1 RTL starts sooner.
Impact:        docs/spec.md OI-11 (gate: the v1.0 pass); the sprint plan.
Decided by:    me (2026-12-01, "I accept all", proposal 1 of the usage review)
Supersedes:    D-076 in part (when the row texts are written)

### D-088 — Transmitter state machine: IDLE, START, DATA, PARITY, STOP (decision set 4, S4-1)
Date:          2026-12-01
Phase:         3
Decision:      The transmitter has five states. IDLE: no frame in flight, uart_tx high. START, DATA, PARITY, STOP: that
               bit on uart_tx. The pop happens in IDLE in a tick cycle with TX_EN 1 and the TX FIFO not empty (D-050,
               D-082); the format is taken at the pop (D-065); PARITY is skipped when PARITY_EN is 0; STOP sends one stop
               bit, or two when STOP2 is 1, then returns to IDLE. Datapath: a 4-bit tick counter, a 3-bit data index, a
               1-bit stop index, an 8-bit shift register.
Alternatives:  IDLE and BUSY with one 11-bit frame shift register and a 4-bit bit counter.
Reason:        Each state is a bit kind the rows name, so REQ-FUNC-015's checker and a waveform map one to one; IDLE is
               the state REQ-FUNC-018 and D-060 read.
Impact:        docs/architecture.md; rtl uart_transmitter at Gate 5.
Decided by:    me (2026-12-01, "I accept all except S4-2 ... S4-3", then "I agree with all of them")
Supersedes:    none

### D-089 — Receiver state machine: IDLE, START, DATA, PARITY, STOP, no WAIT_HI state (decision set 4, S4-2)
Date:          2026-12-01
Phase:         3
Decision:      The receiver has five states. IDLE: waiting for a falling edge on ticks (D-017). START: the start bit,
               a majority of 1 returns to IDLE (D-073, D-078). DATA, PARITY, STOP: receiving that bit. The push happens at
               the first stop bit's tick 9 (D-078); STOP then returns to IDLE or re-arms into START (D-078). Datapath: a
               4-bit tick counter from the detecting tick, a 3-bit data index, a 3-sample vote register, an 8-bit shift
               register and the two error bits. After a break the receiver is in IDLE with the previous sample 0, so no
               frame starts until the line has gone high (one byte per break, UB-02). A directed Gate 5 test sends a
               break and checks one byte, and a BAUDDIV write during the break loads once the break frame is pushed.
Alternatives:  A sixth state WAIT_HI after a framing error, left only when uart_rx is high; one state for all bits.
Reason:        The previous-sample register already waits for the line high (scripts/rx_model.py part 3: a break pushes
               one byte); WAIT_HI would be a second mechanism for that rule, and a receiver in WAIT_HI is not in IDLE, so
               under D-060 and D-083 a line held low (a cable off, a far end powered down) would block every BAUDDIV
               load and LOOPBACK change. With five states the load completes during a break (scripts/apb_slave_model.py
               run B, cover "BAUDDIV load during a break").
Impact:        docs/architecture.md; rtl uart_receiver at Gate 5; the Gate 5 break test (UB-02, D-059).
Decided by:    me (2026-12-01, "I agree with all of them", after asking 5 or 6 states)
Supersedes:    none

### D-090 — State encoding: binary enum, unused codes to IDLE, legal states proved (decision set 4, S4-3)
Date:          2026-12-01
Phase:         3
Decision:      Each state machine is a binary `enum logic [2:0]`; the three unused codes go to IDLE through the case's
               `default` (conventions §3). A formal property per state machine asserts that the state is always one of
               the five codes, proved with sby in prove mode; its must-fail twin forces an unused code and must fail.
Alternatives:  One-hot (5 flops, 27 illegal patterns, detection of an illegal pattern to IDLE).
Reason:        No requirement asks for one-hot's speed (a 5-state machine at 100 MHz) or for upset detection (no safety
               target); the RTL stays vendor-neutral with no encoding attribute (conventions §6), so the netlist encoding
               is synthesis's choice either way; a binary enum makes the legal-state proof one property, which is the
               evidence the default branch alone cannot give.
Impact:        rtl uart_transmitter and uart_receiver; formal/ checkers at Gate 8; a Gate 5 probe of what Yosys does
               with the encoding.
Decided by:    me (2026-12-01, "I agree with all of them", after asking binary or one-hot)
Supersedes:    none

### D-091 — Counter widths (decision set 4, S4-4)
Date:          2026-12-01
Phase:         3
Decision:      Baud counter 16 bits (BAUDDIV up to 65535, D-071); RX timeout count 10 bits, saturating at its top (up
               to 768 ticks, D-061); tick in a bit 4 bits; data index 3 bits; FIFO pointer and level log2(DEPTH) + 1 bits
               (3 at DEPTH 4, 5 at 16, 9 at 256). Widths are `$clog2` expressions in the RTL.
Alternatives:  A wrapping RX timeout count.
Reason:        Computed as ceil(log2(max + 1)) (2026-12-01); a 10-bit count that wrapped would read 0 after 1024 ticks
               and drop a timeout still due; the model saturates (scripts/apb_slave_model.py).
Impact:        the RTL at Gate 5.
Decided by:    me (2026-12-01, "I accept all except S4-2 ... S4-3")
Supersedes:    none

### D-092 — One FIFO interface for the synchronous and the asynchronous FIFO (decision set 4, S4-5)
Date:          2026-12-01
Phase:         3
Decision:      Write side `push`, `wdata`, `full`, `wlevel`; read side `pop`, `rdata` (combinational, D-072), `empty`,
               `rlevel`; each level in its own side's clock (at v1.0 from that side's synchronized Gray pointer). The RX
               FIFO's `rlevel` feeds RX_THR and the timeout condition in pclk.
Alternatives:  Flags only, with a level computed outside the FIFO.
Reason:        D-054 asks for one interface with synchronous and asynchronous variants; one place holds the pointer
               arithmetic.
Impact:        rtl uart_fifo and uart_async_fifo.
Decided by:    me (2026-12-01, "I accept all except S4-2 ... S4-3")
Supersedes:    none

### D-093 — What resets (decision set 4, S4-6; applies D-001)
Date:          2026-12-01
Phase:         3
Decision:      Reset: both state machines (IDLE), the tick, data and stop indices, the baud counter, the RX timeout count,
               the FIFO pointers, CTRL, BAUDDIV, its pending register and the divisor in use, INT_EN, INT_STATUS, the held
               LOOPBACK, the synchronizers' flops and the receiver's previous-sample register (to 1, the idle line), and
               uart_tx's register (to 1). Not reset, written before read: the FIFO storage arrays (D-072), the TX and RX
               shift registers and the vote samples.
Alternatives:  Reset every flop.
Reason:        D-001 resets control state only; a synchronizer or previous sample at 1 cannot show a false start at
               release; each unreset register is loaded before it is read in a frame.
Impact:        the RTL at Gate 5; REQ-RST-001's checks.
Decided by:    me (2026-12-01, "I accept all except S4-2 ... S4-3")
Supersedes:    none

### D-094 — Directed tests replay the cycle model's stimulus next to independent checkers (Gates 5 and 6)
Date:          2026-12-01
Phase:         4
Decision:      The directed tests of Gates 5 and 6 drive the block with the stimulus of the cycle model's runs
               (`scripts/apb_slave_model.py`), exported as vector files that hold, per cycle, the inputs and the pins
               the model expects, and compare the DUT's pins with them. Next to that compare, checker modules written
               from the rows of `docs/spec.md`, not from the model, check each row's rule on every cycle.
Alternatives:  A trace compare with the model alone; the row checkers alone; directed tests written by hand.
Reason:        The model's runs already reach every coverage key the verify record names and catch every planted bug
               (88 of 88), so replaying them gives the first RTL that reach at once; a trace compare alone would pass
               a misreading of a row that the model shares, which the independent checkers catch; checkers alone give
               no cycle-exact reference for every pin; hand-written tests cost days of the sprint and reach less.
Impact:        a vector export in the cycle model (no change to its behaviour), the replay bench in `tb/`, milestone
               M1; `docs/verification_plan.md` section 6.
Decided by:    me (2026-11-30, pace recovery proposals, all accepted; recorded 2026-12-01 after the second read of the
               verification plan, finding P-19)
Supersedes:    none

### D-095 — A named mutant must fail the check its row names (wording of conventions rule 21)
Date:          2026-12-01
Phase:         4
Decision:      Each named mutant in `tb/mutants/` must fail the check its requirement row names in the verify record:
               the regression, a formal job or an elaboration sweep. Conventions rule 21 says so.
Alternatives:  Keep "the regression must fail on each" and move REQ-IF-012's and REQ-PAR-001's twins into the
               regression.
Reason:        REQ-IF-012's twin setup_ctrl is caught only by formal and REQ-PAR-001's RTL twin (the check built with
               the upper bound 512) by the elaboration script (their agreed cells); a rule that names only the regression disagrees with them (second read of
               the verification plan, P-14).
Impact:        conventions rule 21; `docs/verification_plan.md` section 5.
Decided by:    me (2026-12-01, VP-05, "I accept all")
Supersedes:    none

### D-096 — Code-coverage target: 100 % line and branch on rtl/
Date:          2026-12-01
Phase:         4
Decision:      The lcov report of the regression must show 100 % line and 100 % branch coverage on `rtl/`; toggle
               coverage is reported, not gated. A line or branch that no test reaches is closed by a test, or by an
               exclusion with a written reason in `docs/verification_plan.md` section 4, read by a second reader.
Alternatives:  A lower target (for example 95 %); toggle coverage gated as well; no code-coverage target.
Reason:        The block is small and fully decoded, so every line and branch is reachable or has a reason it is not;
               a target below 100 % lets an unreached corner pass without a written reason. Toggle coverage depends
               on data values the tests choose and adds no gate that the functional bins do not already give.
Impact:        the regression report at Gate 7; `docs/verification_plan.md` sections 4 and 5.
Decided by:    me (2026-12-01, VP-06, "I accept all")
Supersedes:    none

### D-097 — Every mutation that survives mcy is explained or killed
Date:          2026-12-01
Phase:         4
Decision:      mcy runs with a fixed seed, logged in its report (probe p19). Every random mutation it reports as not
               detected is either shown equivalent (no input sequence can tell it from the design: by an eqy or formal
               equivalence job where one runs, else by a written reason read by a second reader) or killed by a new
               check before the release that reports the score.
Alternatives:  Report the two scores of conventions rule 21 only; a minimum score without explanations.
Reason:        A survivor is either a missing check or an equivalent mutant; only an explanation tells the two apart,
               and a score alone hides which.
Impact:        the mutation report at Gate 7; `docs/verification_plan.md` section 5.
Decided by:    me (2026-12-01, VP-07, "I accept all")
Supersedes:    none

### D-098 — No APB transfer starts before the second pclk edge with presetn sampled high (VP-01)
Date:          2026-12-01
Phase:         4
Decision:      An APB transfer whose Setup cycle begins before the second rising pclk edge at which presetn is
               sampled high is unsupported behaviour (UB-09): its completion and its effect are not defined. The
               simulation and formal checkers hold the requester to it with an `ASSUME` (conventions rule 11).
Alternatives:  Hold PREADY low while the internal reset is asserted, so such a transfer waits; no reset synchronizer
               for the APB clock domain (presetn assumed synchronous to pclk).
Reason:        With the 2-flop reset synchronizer of D-080, a transfer whose Setup is in the first cycle with presetn
               high completes while the block is still in internal reset when presetn rises at a pclk edge, and one in
               the first two cycles when it rises between edges and the first flop resolves late
               (`scripts/reset_release.py`, in `make check-docs` with a planted 1-flop synchronizer refused). R4 defines
               PRESETn as the active-LOW reset, normally connected to the system bus reset [R4 §2.1]; it states no rule
               for transfers right after release. Holding PREADY low would change REQ-IF-001 and D-028; dropping
               the synchronizer would reverse part of D-080 and D-001.
Impact:        `docs/spec.md` UB-09; REQ-RST-001's coverage; the checkers' `ASSUME` at Gates 5 and 8; the board test
               sequencer of D-086 (an APB requester reset by a button, so an asynchronous release: its first transfer
               follows UB-09, Gate 10); the integration notes of the datasheet (Gate 11).
Decided by:    me (2026-12-01, VP-01 option A, "I accept all (VP-01a's A option)")
Supersedes:    none

### D-099 — Named mutants live as patch files in tb/mutants/, never in rtl/ (amends conventions rule 21)
Date:          2026-12-01
Phase:         5
Decision:      Each named mutant of an RTL file is a unified diff `tb/mutants/<name>.patch`. `make sim MUT=<name>` copies
               rtl/ to build/mut/<name>/, applies the patch there and builds the test from that copy; rtl/ holds no
               mutant code. A patch that no longer applies makes its row not-run, which fails `make mutants` (planted
               row stale_patch). Testbench twins (a planted race, a planted build failure) stay as testbench defines.
Alternatives:  Mutants planted in rtl/ under `ifdef MUT_*` (rule 21's wording until now, used in M1.1's first commits).
Reason:        The shipped RTL carries no dead test code for an integrator to read, lint or synthesize past; a patch
               whose context drifts from the RTL is refused instead of silently mutating nothing.
Impact:        conventions rule 21 and section 7; tb/mutants/mutants.txt (plant column); the Makefile sim and mutants
               targets; M1.1's six RTL mutants converted.
Decided by:    me (2026-12-01, "move them")
Supersedes:    none (amends the wording of conventions rule 21, D-095 stands)

### D-100 — uart_baud compares the incremented count with the divisor (one incrementer, no decrementer)
Date:          2026-12-01
Phase:         5
Decision:      tick = (cnt_q + 1 >= div), with cnt_q + 1 also the next count when there is no tick; the decrementer
               div - 1 of the first M1.1 commit is removed.
Alternatives:  tick = (cnt_q >= div - 1) (the first M1.1 RTL: same behaviour for every legal div, one more 16-bit
               arithmetic block).
Reason:        One adder serves both the next count and the compare, so the decrementer goes; every legal div (1 to
               65535) gives the same ticks, shown by the unchanged directed test and its mutants; div = 0 (never in
               use, REQ-ERR-014) would tick every cycle instead of every 65536 cycles.
Impact:        rtl/uart_baud.sv; the tick_off patch (cnt_q + 1 > div); the M1.1 explanation (private); the resource
               effect is measured by the Gate 6 Tier 1 report, not claimed here.
Decided by:    me (2026-12-01, item 3 of the M1.1 questions, "yes")
Supersedes:    none

### D-101 — A release cut is decided by a script over the rows of that cut, and reruns every earlier check
Date:          2026-12-01
Phase:         5
Decision:      `make cut CUT=<vX.Y>` reruns at the commit to be tagged lint, every directed test on both simulators and
               every named mutant, then `scripts/cut_check.py --cut <vX.Y>` passes only if: the tree is clean; every
               report is stamped with that commit and passes; each row of docs/spec.md at or below the cut has, for each
               method the cut requires (v0.1 sim; v0.5 adds assertion; v1.0 adds formal, board and review) and the row
               names, either current evidence (a tagged test or checker with a passing report) or a row of
               docs/cut_gaps.md naming a later gate and its owner; CHANGELOG.md has the cut's section. The passing
               reports are copied to release/<vX.Y>/ and committed after the tag, so the evidence a claim cites is
               readable in the repository, not only in the untracked build/.
Alternatives:  The cut decided at the gate exit by reading (D-003 and PLANS.md section 3 as they stood); evidence left
               in build/ only.
Reason:        D-003 asks that each cut make only the claims its evidence supports, and nothing checked it: the plan's
               status column reads "not run" for every row, build/ is not in the repository, and D-054's second pass
               "re-verifies only what changed" while a v1.0 change to the registers can break a v0.1 row. A script
               over the same sources keeps the claims, the evidence and the limitations in step at every cut.
Impact:        scripts/cut_check.py (self-test of 8 planted errors, run by make check-docs), the Makefile cut target,
               docs/cut_gaps.md, CHANGELOG.md, release/; conventions section 7; PLANS.md section 3 (private);
               D-054 (every cut reruns every earlier check).
Decided by:    me (2026-12-01, "If those are not meeting the standard then make it happen")
Supersedes:    D-054 in part (what the second pass re-verifies)

### D-102 — uart_fifo qualifies its own push and pop (M1.2)
Date:          2026-12-02
Phase:         5
Decision:      uart_fifo stores a push when it is not full or when a pop acts in the same cycle (read before write), and
               a pop acts only when it is not empty; both flags are the levels at the start of the cycle. uart_regs
               still blocks a TXDATA write on the TX FIFO full flag, so that write is dropped even in the cycle of a
               shifter pop (D-029).
Alternatives:  The callers (uart_regs, the receiver) qualify push and pop with the flags, and the FIFO trusts them.
Reason:        No caller can move a pointer past the other or change the level outside 0 to DEPTH, and the rule of
               D-036 (a receiver push kept when a read pops a full RX FIFO) and of D-039 (dropped otherwise) sits in
               one place; the cost is two gates on the pointer enables.
Impact:        rtl/uart_fifo.sv; tb/tests/tb_uart_fifo.sv; uart_regs at M1.5 (the TXDATA push gated on full).
Decided by:    me (2026-12-02, "FIFO guards (Recommended)")
Supersedes:    none

### D-103 — uart_fifo returns 0 on rdata while it is empty (M1.2)
Date:          2026-12-02
Phase:         5
Decision:      rdata is the head entry when the FIFO is not empty and 0 when it is empty; this is the read path of
               D-072 that gives the 0 of an empty RXDATA read (D-026).
Alternatives:  The raw head on rdata, with uart_regs' RXDATA read mux forcing 0 when the FIFO is empty.
Reason:        The storage array is not reset (D-093), so unwritten or stale content never leaves the FIFO (no X at
               the port on Icarus); one AND gate per bit; the transmitter reads rdata only when the TX FIFO is not
               empty, so it loses nothing.
Impact:        rtl/uart_fifo.sv; tb/tests/tb_uart_fifo.sv; uart_regs at M1.5 (RXDATA reads rdata unmasked).
Decided by:    me (2026-12-02, "In uart_fifo (Recommended)")
Supersedes:    none

### D-104 — A read-only VERSION register at 0x1C: ID, DEPTH_LOG2, MAJOR, MINOR (decision set V1-V4; adds to D-071)
Date:          2026-12-02
Phase:         5
Decision:      VERSION at offset 0x1C, the next free word (V1): ID[31:24] = 0x55, DEPTH_LOG2[19:16] = log2 of the DEPTH
               parameter of the build (2 to 8), MAJOR[15:8] and MINOR[7:0] the release, bits [23:20] unnamed (they
               read 0, D-071) (V2). The values live in rdl/uart_regs.rdl as field reset values (DEPTH_LOG2's for the
               default DEPTH 16), and a release cut is refused when MAJOR.MINOR differs from the cut's name (V3). The
               register is read-only: a write gets PSLVERR and changes nothing, a read has no side effect (V4, as D-030
               and D-033 decide for the other read-only registers).
Alternatives:  V1: the top of the window. V2: MAJOR and MINOR only; separate ID and VERSION registers. V3: a top-level
               parameter for the version.
Reason:        The map stays one dense run 0x00 to 0x1C inside the smallest window ADDR_W 5 allows (D-079). Software
               must know DEPTH to program a legal RX_THR (D-048), and DEPTH is a parameter (D-040), so a driver for any
               build reads it here; the PL011 also identifies itself and a build option through read-only registers
               [R3 §3.3.15]. One source for the header, the docs and the RTL (D-007), and a stale version fails the cut
               by script, not by review (D-101).
Impact:        rdl/uart_regs.rdl and its generated files (`make rdl`); docs/spec.md: REQ-FUNC-023 (the VERSION read)
               added, REQ-ERR-005 (VERSION is read-only), REQ-IF-009 (12 legal offset and direction pairs, was 11),
               REQ-IF-013 (VERSION[23:20] unnamed) and REQ-ERR-007 (a write to VERSION among the error kinds) widened;
               scripts/apb_slave_model.py (offset, read value per DEPTH, read-only, plant version_depth);
               scripts/rdl_gen.py (VERSION in R2); scripts/cut_check.py (the version check, six plants); uart_regs at
               M1.5 (DEPTH_LOG2 from the parameter); docs/architecture.md (uart_regs row); the private verify record
               and plan (the cells, plants version_depth and version_write).
Decided by:    me (2026-12-02, "I accept all those decisions (V1-4)", decision set V1-V4)
Supersedes:    D-071 in part (the map gains VERSION); adds to D-101 (a cut also checks the release fields)

### D-105 — The simulation testbench reads internal strobes by hierarchical reference into the checker's ports
Date:          2026-12-02
Phase:         5
Decision:      The simulation testbench top reads the internal signals the cells name (the receiver's push strobe and
               byte, D-037; the shifter's pop strobe, D-038; the others of D-066) by hierarchical references to the
               DUT's instances and connects them to ports of the checker module; the checker reads only its ports and
               never names a DUT path. No bind. A probe in tb/probes/ shows the references on Verilator and Icarus,
               with a must-fail twin: a reference to a path that does not exist stops elaboration.
Alternatives:  A bind of a checker module into the DUT's instances.
Reason:        bind is rejected by Icarus and silently dropped by Yosys (p12), and rule 10 never instantiates a checker
               through it; a hierarchical reference into a sub-instance's internal signal elaborates and runs on
               Verilator and Icarus, and a wrong path stops elaboration on both (p28; Icarus matters for the plain
               directed tests only, rules 6 and 9); a checker that sees only ports is the same module the formal
               wrapper of D-053 instantiates, so only the wiring differs. Recommended in chat 2026-12-02 (the batch
               question with the D-104 cells).
Impact:        probe p28 (baseline 52 / 20 / 0 over 72 checks); conventions section 2 (rule 10) and section 5 (no
               bind for assertions/); every checker instance of D-053 in the simulation testbench top; the cells of
               REQ-FUNC-018, REQ-TIM-001 and REQ-RST-001 (they named the open item; now D-105); docs/project_status.md:
               the open item closed and the formal-checker item narrowed to formal.
Decided by:    me (2026-12-02, "I accept all proposals for 5 cells, strobe access and usage waste")
Supersedes:    none

### D-106 — The re-arm extends to START: a false start whose tick-9 sample is 0 starts the next frame (M134-03; supersedes D-078 and D-073 in part)
Date:          2026-12-07
Phase:         5
Decision:      When the start bit's majority is 1 (a false start, D-073) and its tick-9 sample is 0, with RX_EN 1, the
               receiver starts the next frame at that tick, as if a start edge had been detected there (the format
               taken then, D-065), exactly as the re-arm in STOP of D-078 does; otherwise a false start returns to IDLE
               as D-073 decides. In both cases ticks 7 and 8 sampled 1 and tick 9 samples 0, so the re-arm takes the
               falling edge that IDLE, entered one tick later with the previous sample 0, would miss.
Alternatives:  Keep D-078 as it stands and state the case as a limitation (a UB row: a start edge that falls between
               a false start's tick-8 and tick-9 samples is not seen, and the frame is taken from a later 1-to-0
               transition or lost).
Reason:        scripts/rx_model.py part 6 (a low pulse of 1 to 7 ticks, then a burst 0x55, 0xA3 whose start edge falls
               at every cycle from tick 6 to tick 10 after the pulse's detecting tick): without the START re-arm 378 of
               1463 positions at D = 54 (21 of 86 at D = 3) receive the burst wrongly, all with the edge in ticks 8 to 9;
               with it 0 of 1463 (0 of 86), and the far-end limits of part 1 at D = 54 do not move (8N1 and 8E1, fast
               and slow). Cost: one more state compared in the re-arm term (START or STOP), no new flop.
Impact:        rtl/uart_receiver.sv (the re-arm term); tb/tests/tb_uart_receiver.sv (reference, the part-6 positions
               as directed cases, its refusal with RX_EN 0, two covers); tb/mutants/rx_no_rearm_start.patch, and
               rx_no_rearm narrowed to STOP; scripts/apb_slave_model.py (the re-arm, plant no_rearm_start, a pulse
               whose next start edge falls at its tick 9); scripts/rx_model.py part 6 (labels); docs/spec.md
               REQ-FUNC-020 and REQ-FUNC-021 and their cells (the owner agrees the cells); docs/architecture.md
               (receiver rows).
Decided by:    me (2026-12-07, M134-03, the START re-arm, accepted at the end of session 6 after rx_model.py part 6 on
               both options; no verbatim words recorded; the cells agreed 2026-12-07, "Agree both")
Supersedes:    D-078 in part (its re-arm covered STOP only); D-073 in part (a false start's return to IDLE)

### D-107 — The RX timeout count lives in uart_receiver (M1.5)
Date:          2026-12-07
Phase:         5
Decision:      The RX timeout count of D-047, D-061, D-063 and D-091 is a register of uart_receiver: 10 bits, cleared by
               the receiver's push (every completed character, kept or dropped) and by rx_read (a completed RXDATA read,
               the RX FIFO's pop strobe), else one more on each tick up to 1023; the receiver outputs tmo_hit, the count at
               or above 640, 704 or 768 ticks for the format CTRL selects now (its new input stop2 and parity_en).
               uart_regs ANDs tmo_hit with the RX FIFO not empty for INT_STATUS[2] (D-047).
Alternatives:  The count in uart_regs (PCLK domain: it would move at v1.0, where D-076 counts it in the UART domain); a
               module of its own (changes D-085's module list).
Reason:        D-047 and D-061 name the receiver's timer and D-076 puts the count in the UART domain at v1.0, so placing
               it in the receiver now needs no move later; the receiver already holds the tick and the push.
Impact:        rtl/uart_receiver.sv (stop2, rx_read in; tmo_hit out; the count), tb/tests/tb_uart_receiver.sv (the
               count's reference, three limits, a read and a push restart, saturation), mutants rx_tmo_wrap, rx_tmo_768,
               rx_tmo_no_read; docs/architecture.md (receiver row).
Decided by:    me (2026-12-07, "In uart_receiver (Recommended)")
Supersedes:    none

### D-108 — The register constants reach the RTL as a SystemVerilog package generated from the RDL (M1.5)
Date:          2026-12-07
Phase:         5
Decision:      scripts/rdl_gen.py also writes rdl/gen/uart_regs_pkg.sv from the compiled map: per register its offset,
               mask and reset value, per field its mask, position, width and reset value. `make rdl` writes it,
               `rdl_gen.py --check` (in `make check-docs`) refuses a stale or hand-edited copy (R1) or one that prints an
               absolute path (R3). uart_regs.sv and the testbenches import it; the register logic stays hand-written
               (D-007). The package carries the one Verilator waiver outside rtl/ (UNUSEDPARAM: each user takes a few
               constants) and `default_nettype none.
Alternatives:  Constants typed into uart_regs.sv as localparams, compared with the map by a script (two copies).
Reason:        One source: the RTL cannot drift from the map, and the REQ-IF-013 checker's masks come from the register
               description in a form the SystemVerilog preprocessor reads (docs/verification_plan.md section 6, Gate 5).
Impact:        scripts/rdl_gen.py, rdl/gen/uart_regs_pkg.sv, Makefile (PKG_SRCS compiled first by lint and simulation;
               Verilator --timescale for the testbench builds, since the package has none), rtl/uart_regs.sv.
Decided by:    me (2026-12-07, "Generated SV package (Recommended)")
Supersedes:    none

### D-109 — Run A of the cycle model replays on apb_uart with its strobes forced (M1.6)
Date:          2026-12-07
Phase:         5
Decision:      tb_apb_uart replays the model's run A (strobe mode) on the whole block by forcing, from the bench's
               initial block, the transmitter's pop, the receiver's push and entry, both state machines' idle and TX_DONE
               onto the top's nets and the engines' own port nets (hierarchical references, D-105), and compares
               pready, pslverr, prdata and irq every cycle (uart_tx only in run B, line mode, where nothing is forced).
               Probe p30 shows force on such a net on Verilator and Icarus with a must-fail twin, and that Icarus 13.0
               rejects force inside a task.
Alternatives:  Replay run B only and leave run A's register and FIFO corners to the block tests (amends the M1 card and
               D-094's claim that the replay reaches every coverage key).
Reason:        Keeps the approved M1 card: run A's stimulus reaches the FIFO and register corners (a full TX FIFO beside a
               pop, an overrun, a W1C against a set) that line mode reaches rarely.
Impact:        tb/tests/tb_apb_uart.sv, tb/common/tb_apb_uart_bench.svh, tb/probes/p30_force_net, scripts/probe.sh,
               tb/probes/expected.txt, docs/conventions.md (probe baseline, capability row).
Decided by:    me (2026-12-07, "Force strobes + probe (Recommended)")
Supersedes:    none

### D-110 — Mutant schemata: one build per test with a run-time mutant select (PROPOSED; amends D-099 if chosen)
Date:          2026-12-08
Phase:         5
Decision:      PROPOSED, not yet chosen. `make mutants` builds a test once for every patch mutant and selects the mutant at run
               time (plusarg `+mut=<id>`), instead of one build per row. A generator, `scripts/mut_union.py`, reads the
               `tb/mutants/<name>.patch` files and writes `build/mut/union/rtl/`, a copy of rtl/ in which each hunk's
               changed statement sits in an `if (mut_pkg::sel == ID) ... else ...` beside the original; `rtl/` itself stays
               free of mutant code (D-099's reason stands), and the patch files stay the single source of each mutant. The
               generator accepts the hunk shapes it can mux exactly (a changed statement, a changed right-hand side, a
               changed reset value); a patch it cannot express stays a per-row build (D-099 unchanged for it). Three
               checks come with it, each shown failing on a planted error first: (1) the union at select 0 is equivalent to
               rtl/ (eqy, or a generator self-test that strips every select and diffs against rtl/); (2) each migrated row
               gives the same outcome as its per-row build did (the whole of tb/mutants/mutants.txt, once, at migration);
               (3) a patch whose context drifts still makes its row not-run (stale_patch, stale_context).
Alternatives:  (a) Keep one build per row (D-099 as is); the build is the cost: the rst_ctrl patch row of 2026-12-08 took 19.2 s
               from the patched copy to its report, 0.1 s of it the run after the build (it stops at its first failure, cut
               b of 2026-12-08), and a chain's mutants take 19.7 min beside the sweep (2026-12-08, 200 rows, 4 cores). These timings were read by hand from the chain's terminal output of 2026-12-08 and no report or log keeps them.
               (b) More cores or a larger ccache: reduces the wait, not the growth with the row count (44 rows were added
               in that one batch). (c) Mutant code under `ifdef` in rtl/ (rule 21's wording before D-099): reverses D-099,
               which the owner decided on 2026-12-01.
Reason:        The build cost grows with the number of rows, and the remaining row groups and the v0.5 and v1.0 passes add
               more; a union build costs one build per test and one run per row. The saving is not measured: it is
               stated by the migration run (check 2), which prints the build and run time of both forms; it is not claimed
               before then.
Impact:        scripts/mut_union.py (new), scripts/mutant_row.sh, the Makefile's sim and mutants targets, tb/mutants/mutants.txt
               (a column or marker for the patch rows that stay per-row), docs/conventions.md rule 21 and section 7, the
               inputs hash of scripts/inputs_hash.sh (a row's inputs become its patch plus the union), `make cut` (D-101: every
               row reruns). Not before the v0.1 cut: it changes how the cut's own evidence is produced.
Decided by:    OPEN: the owner chooses between (a) and the proposal, by the v0.5 cut (Gate 8 entry). The owner asked on
               2026-12-08 for this record ("Yes, start the D-099 decision record") after accepting, for after v0.1, the
               direction in the session handoff ("mutant schemata"); the generator's design above is the assistant's proposal.
Supersedes:    none (amends D-099 only if chosen)

### D-111 — Push CI for the RTL brought forward from D-010 (GitHub-hosted runners, cached toolchain without openXC7)
Date:          2026-12-08
Phase:         5
Decision:      Three workflows. (A) `.github/workflows/checks.yml` (D-015) stays as it is. (B) `.github/workflows/rtl.yml`
               runs on every push and pull request that touches rtl/, tb/, assertions/, formal/, rdl/, scripts/, the
               Makefile, `.svlint.toml` or the CI files: `make lint`, `make elab`, `make clk-check`, `make sim-sweep` (every
               test on Verilator and Icarus, apb_uart_rx in its 4 shards merged by `scripts/shard_merge.py`) and the mutant
               rows `scripts/ci_mutant_rows.py` selects from the changed files; the selector prints ALL whenever a changed
               file has no known mapping, the base commit is unknown or a file cannot be read, so it never under-selects
               (its self-test shows each case). A newer push to the same branch cancels the older run. (C)
               `.github/workflows/full.yml` runs by hand, weekly and on a `v*` tag: `make probe`, the lint, elab and clock
               checks, the sweep and every row of `tb/mutants/mutants.txt` (no count is written in the workflow); given a
               cut name or a tag it runs `make cut CUT=<name>` (D-101) instead. Both B and C restore `/opt/eda` from the
               GitHub Actions cache through `.github/actions/eda-toolchain/action.yml`; the cache key names the runner OS
               and architecture, the installer's SHA-256 and the configuration `noxc7`. On a miss, one job (its
               concurrency group never cancels) runs `SKIP_OPENXC7=1 scripts/install_toolchain.sh` and saves the cache; every
               job then reruns the installer, which must report every compiled tool as SKIP (at its pin), so a restored
               tool at another version fails the job. `SKIP_OPENXC7=1` skips only openXC7 (needed from Gate 10, D-035); the
               installer's default is unchanged. Every run uploads build/reports and its logs as an artifact.
Alternatives:  (a) Wait for Gate 9 (D-010): every lint, sweep and mutant run stays inside an assistant session, which
               costs the weekly usage limit the sprint needs. (b) Build the GHCR image now (D-010's form): the image, its
               registry and its version check are Gate 9 work and would take sprint days from v0.1. (c) A self-hosted
               runner: not approved by the owner. (d) Every mutant row on every push: about 20 min per push with nothing
               gained when the changed files map to a few rows; the full set runs weekly, by hand and at a tag.
Reason:        The deterministic checks (lint, elaboration, the sweep, the mutant rows) need no judgment and run the same
               on a hosted runner; moving them off the session saves usage, and a red run is seen on every push. It also
               meets D-055's lint and regression on every push ahead of the v0.5 cut; D-055's formal jobs are added when
               `formal/` has jobs (Gate 8). CI's own verdict is not evidence for a cut row: `make cut` (D-101) still reruns
               every check at the commit, and a green run is never cited for a requirement.
Impact:        scripts/install_toolchain.sh (SKIP_OPENXC7), the Makefile (`make mutants M=` takes a comma list),
               scripts/ci_mutant_rows.py (new), `.github/actions/eda-toolchain/action.yml`, `.github/workflows/rtl.yml` and
               `full.yml` (new), docs/conventions.md section 8, project_status.md (Gate 9 tools row). Stays at Gate 9 (D-010):
               the GHCR image, `.devcontainer/` (Codespaces), `make ci`, `make probe` on every push, and the planted failing
               test that turns the full workflow red before it is trusted (shown for B and C before they are relied on: a
               planted failure on a temporary branch, at bootstrap).
Decided by:    the owner, 2026-12-08 ("I approve the proposed GitHub Actions architecture, D-111 decision record,
               SKIP_OPENXC7 installer switch and session_state.md changes"), with the refinements recorded above; the
               workflow design is the assistant's proposal.
Supersedes:    D-010 in part (the push workflow for lint, simulation and mutants comes before Gate 9; the rest of D-010 stands)

### D-112 — CI toolchain: verify every mandatory tool, no swallowed install failure, cache keyed on its Python inputs
Date:          2026-12-08
Phase:         5
Decision:      (1) The cause of the failed bootstrap runs: fusesoc 2.4.7 needs pydantic, which needs typing-extensions
               4.16 or later, while the runner's Ubuntu 24.04 ships a Debian-owned typing_extensions 4.10.0 without a
               RECORD file, which pip cannot uninstall; the pip install of `requirements-tools.txt` failed, and the
               installer's `step()` (a function called in an `elif`, where `set -e` is off) reported `OK pytools` all the
               same. (2) Option B, an implementation choice for v0.1: `scripts/install_toolchain.sh` installs the pip tools
               with `--ignore-installed`, so pip installs its own copy into /usr/local beside the Debian one and does not
               try to remove it. A virtual environment (Option A) would isolate better but changes the interpreter that the
               Makefile and every script use; it is a separate future decision, not taken here. (3) Every `step()` runs its
               function in a child process (`install_toolchain.sh --fn <name>`), where `set -e` is on whatever context
               `step()` is called from; after a success its skip-test must hold, so OK means verified at the pin. (4)
               `install_toolchain.sh --verify` is strictly read-only: it checks every mandatory tool by its own command or
               version file, every pip pin by `importlib.metadata` (exact version, import for pyslang and systemrdl, each
               console script on PATH with a shebang on the running interpreter), and prints VERIFIED, SKIPPED (openXC7
               with SKIP_OPENXC7=1) or MISSING / WRONG VERSION; any other line makes the exit nonzero. `--only <step>` runs
               one step; a positional PREFIX still works, so the setup script of the `apb_uart` environment is unchanged.
               (5) A Debian-file guard (python3-setuptools, -typing-extensions, -click, -yaml; SKIPPED when a package is not
               installed) reads `dpkg --verify` whatever its exit status. It proves only that the files Debian owns under
               /usr/lib/python3/ are unmodified: not the copies in /usr/local, not which copy is imported, not extension
               compatibility. (6) The cache key adds the SHA-256 of `requirements-tools.txt` and the system Python
               major.minor to the existing dimensions (runner OS, architecture, `noxc7`, the installer's hash); the runner
               image version is not in the key (a reasoned choice, not shown by `ldd`). The bootstrap runs `--verify` before
               it saves the cache, and every job runs it after a restore: a cache hit alone is never proof. Compiled tools
               (in /opt/eda, cached) and the Python tools (in /usr/local, reinstalled each job) are separate components.
               (7) `scripts/install_toolchain_selftest.sh` runs the real installer on ten planted cases (a missing
               executable, a missing module, a wrong version, a failed pip, a failing command, a failure through a
               conditional, a failing pipeline, SKIP_OPENXC7, a damaged Debian file); its test hooks work only under
               INSTALL_TOOLCHAIN_TEST=1.
Alternatives:  (a) A venv for the Python tools: isolates them, but the Makefile and the scripts call the system python3.
               (b) Pin typing-extensions alone: fixes this one conflict, not the class (any Debian-owned module).
               (c) Keep the pytools exemption in the restore check: a failed pip stays reported as OK.
Reason:        A green step must mean the tool is present at its pin; before this a failed install printed OK and the job
               failed later with a missing tool. Nothing here is proven on a runner yet: the cold bootstrap, an independent
               restore, the RTL checks and the planted-failure run are all NOT RUN.
Impact:        scripts/install_toolchain.sh, `.github/actions/eda-toolchain/action.yml`,
               scripts/install_toolchain_selftest.sh (new), docs/conventions.md section 8. No RTL, testbench or pin changes.
Decided by:    the owner, 2026-12-08 ("Approved: A, B, C1, C2 and D. Implement only. No commit or push."); the design is the
               assistant's proposal.
Supersedes:    D-111 in part (the installer's step handling and the cache key; D-111's three workflows stand)

### D-113 — CI toolchain: one complete cache, a warm job that only verifies, a manifest of the verified facts
Date:          2026-12-08
Phase:         5
Decision:      (1) Cause of the 22-minute warm setup of run 48100850530: the warm `check` job ran the installer in full
               build mode, so it ran `apt-get update` and install of about 60 packages, then reinstalled z3 and every
               pinned Python tool into /usr/local, outside the cache. The cache itself was healthy (hit, 163 MB, 2 s). The
               cached `/opt/eda/bin/z3` was a link to `/usr/local/bin/z3`, outside the cache, so the cache was not complete
               and would have dangled without the reinstall; exempting z3 from the rebuild check (the first idea) would have
               hidden that, and is not done. (2) In the CI layout (`INSTALL_PYENV=1`) the Python tools and z3 are installed
               into a venv inside the cache, `/opt/eda/py` (made with `--system-site-packages`, every pin installed with
               `--ignore-installed`), so the pinned packages and pip's dependencies, typing_extensions and pydantic among
               them, are found first in the venv and the distro's files are not touched. z3's binary is then a real file in
               the venv and `/opt/eda/bin/z3` a relative link into it. The developer's layout (`INSTALL_PYENV` unset,
               /usr/local) is unchanged. (3) Modes of `scripts/install_toolchain.sh`: the cold path (default mode), then
               `--verify` (read-only), `--manifest` (writes `MANIFEST.json` only after a successful verification) and
               `--warm` (verify, then compare with the manifest; installs, updates and builds nothing, and exits nonzero by
               name on any gap). `--verify` also checks that every symlink of bin/ and py/bin/ resolves and, in the CI layout, stays inside the
               prefix (the inventory records every link's target) (the venv's interpreter links may reach a system Python), that every executable and shared object of the cache has all its shared
               libraries (ldd), that every compiled tool and z3 is the cache's own, that every pinned package and the
               modules typing_extensions and pydantic are imported from the venv, and that each console script starts with
               the venv's own interpreter. (4) The manifest records the installer's and the pin file's SHA-256, the system
               and architecture, the Python major.minor, the verified tool lines, the pinned package versions and their
               locations, every symlink with its target, and an inventory of every file of the cache (openXC7 apart):
               executable bit, size and SHA-256 (the second read found that without it a restore missing sby, vvp or the
               uvm sources passed); it holds no time or temporary path. A manifest that is
               missing, malformed or different from the actual facts fails the warm job. The runner's apt packages (lcov,
               sigrok-cli, gawk, ccache, liblz4-dev, zlib1g-dev) are verified by package identity and version policy on
               every run (see (6)) and not recorded. (5) The action saves the cache only after
               the build, `--verify`, `--manifest` and a `--warm` of the built toolchain have all passed (a failing step
               stops the job before the save); a warm job restores, runs the six-package step of (6), then `--warm`, and nothing else; the failure
               diagnostics read named files with time limits and search nothing. Step timings are printed. (6) Runtime apt
               exception, temporary, approved by the owner 2026-12-08 for these six packages only: lcov, sigrok-cli, gawk,
               ccache, liblz4-dev, zlib1g-dev. A warm job runs one step before `--warm`, `sudo
               scripts/install_toolchain.sh --runtime-apt`: it asks dpkg for each package (status `install ok installed`),
               installs only the missing ones with `apt-get install -y --no-install-recommends`, and only if that fails
               with one of apt's stale-index messages (unable to locate package, no installation candidate, 404 Not
               Found, "maybe run apt-get update") runs one `apt-get update` and retries once; any other failure is final,
               and there is no unconditional update, no upgrade and no further retry. apt gives no machine-readable
               reason, so an index failure worded otherwise is reported as a plain failure and never retried. Then each
               package is verified by identity (dpkg database, not a command on PATH; the executables are checked as
               well, never instead) and its installed version is printed and must match the compatibility policy, a
               glob on the Debian version naming the major (lcov, gawk, ccache, zlib1g-dev) or major.minor (sigrok-cli, liblz4-dev)
               version Ubuntu 24.04 ships: lcov `2.*`, sigrok-cli `0.7.*`,
               gawk `1:5.*`, ccache `4.*`, liblz4-dev `1.9.*`, zlib1g-dev `1:1.*`. This is not an exact pin: it accepts any update inside the glob
               and refuses a change outside it, and it does not pin Ubuntu's revision
               or patches, so those packages are not reproducible to the byte. `--warm` itself stays install-free
               (it verifies the six by the same policy). The seconds of the install and of the update are printed apart.
               Gate 9 evaluates the GHCR image, which would end this exception.
Alternatives:  (a) `pip install --target /opt/eda/py` with PYTHONPATH: its console scripts name the interpreter by its own
               path and need PYTHONPATH set in every shell (not tested here); the venv carries its own interpreter path and
               needs only PATH. (b) Keep the layout and exempt z3 and pytools from the rebuild check: the warm job keeps
               installing, and an incomplete cache goes unnoticed. (c) A versioned GHCR image holding the compiled tools,
               the Python tools and the apt packages: the complete answer, including lcov, sigrok-cli and the shared
               libraries of the compiled tools, at the cost of building and publishing an image; it is Gate 9's work
               (D-010) and is left there, to be decided with its schedule cost, not before v0.1.
Reason:        The warm job should spend its time on RTL, and an incomplete or altered cache must fail by name, not be
               repaired by an install that hides it. Measured locally, with the real pins installed into a scratch venv: the
               venv, z3 and all thirteen Python pins take 12 s in all (2 s, 3 s, 7 s), the pins verify at their exact
               versions, typing_extensions 4.16.0 and pydantic 2.14.4 are imported from the venv, z3 is a 25 MB file in the
               venv, and the distro's setuptools, click and yaml files are unchanged (`dpkg --verify`); so the time of the
               warm setup is probably apt's, which was not measured on the runner (the timings now printed will show it).
               Not yet shown on a GitHub runner: the cold bootstrap and the independent warm restore of this layout.
Impact:        scripts/install_toolchain.sh, scripts/install_toolchain_selftest.sh (offline fixture of the CI layout: a
               round trip of the cold path, then 18 planted faults each refused by `--warm` (a missing or changed file included), a check that warm installs
               and builds nothing and changes no file, and the action's order of steps), `.github/actions/eda-toolchain/action.yml`,
               docs/conventions.md section 8. The six apt packages are outside the cache (see (6)). Measured locally with the
               fake runner of the self-test: the install, update, retry and refusal paths (tests 31 to 37) and, with all six
               present, the real step (no apt call, 0 s); the install and update seconds on a runner are not yet measured.
Decided by:    the owner, 2026-12-08 (the D-113 task: implement and validate locally; the six-package apt exception, the
               conditional update and the version policy as a compatibility policy, later the same day); the design is the
               assistant's proposal.
Supersedes:    D-112 in part (the warm job's rebuild check and the Python layout of the CI; its failure-propagation and
               verification rules stand)

### D-114 — v1.0 CDC event delivery and cross-domain FIFO boundary rules
Date:          2026-12-17
Phase:         v1.0 pass (owner direction at entry)
Decision:      The v1.0 asynchronous FIFOs use the full and empty state visible in each local clock domain, derived
               from the synchronized remote Gray pointer. A remote pop in the same physical interval does not clear
               local full early. D-036's same-cycle full-RX push exception applies only when the push and read are
               visible in the FIFO's owning domain; the v1.0 RX full/drop result follows the UART-domain full flag.
               The TX write/full behavior remains D-029: a PCLK write that sees full is dropped and sets TX_OVF.
               An APB RXDATA read restarts the UART-domain timeout through a sticky request/acknowledge crossing;
               reads coalesce only while pending before a UART tick, because they reset the same timeout counter to
               zero. Framing error, parity error, RX_OVR and TX_DONE use finite counted asynchronous event FIFOs
               instead of D-084's event toggles; a PCLK pop acknowledges exactly one queued event. A write attempted
               while a source-side event FIFO is full sets an explicit overflow flag and fires the simulation/formal
               assertion. D-075's any-frequency clock port remains in force; the no-loss claim applies only while the
               event FIFOs do not overflow, and finite storage is not claimed to absorb an unbounded source/sink ratio.
Alternatives:  Use a remote pop before its pointer synchronizes; retain D-036 across unrelated domains with an
               additional cross-domain admission protocol; transport RX reads as independent events; retain event
               toggles and assume source-event spacing; change D-075 to a bounded frequency ratio.
Reason:        Local flags preserve the Gray-pointer FIFO safety contract; the timeout restart is idempotent before
               the next tick; counted/acknowledged delivery avoids toggle aliasing when same-class events occur before
               PCLK observes the prior event, while overflow indication makes the finite-capacity limit explicit.
Impact:        D-076 and D-084 crossing descriptions; docs/spec.md OI-11 and REQ-NF-002; docs/architecture.md;
               docs/v1_0_cdc_rows.md; asynchronous FIFO and event crossing RTL, formal assumptions and controls.
Decided by:    the owner (2026-12-17, direct instruction: local-domain full semantics, sticky request/acknowledge
               with coalescing before the next UART tick, counted/acknowledged event FIFOs with explicit overflow
               assertion/status, and no-loss claims limited to verified no-overflow operation; D-075 stays unchanged).
Supersedes:    D-076 and D-084 in part (event toggles and cross-domain full-boundary interpretation); D-036 in part
               (the v1.0 cross-domain same-cycle exception)

### D-115 — v1.0 BAUD_PEND acknowledgement and queued timeout restart
Date:          2026-12-17
Phase:         v1.0 pass (owner direction during integration)
Decision:      BAUD_PEND remains set until the UART domain applies the acknowledged divisor and the four-phase
               acknowledgement returns to PCLK. RXDATA reads use a sticky request/acknowledge crossing. While one
               restart request is outstanding, further reads coalesce into one queued follow-up request, which is
               issued after the current acknowledgement returns. Because PCLK cannot classify a read against the
               UART consuming edge before that acknowledgement crosses, this may cause one extra timeout reset for
               a read that physically preceded the consuming edge; it prevents losing a read after that edge.
Alternatives:  Clear BAUD_PEND at the UART apply edge; discard reads during an outstanding restart; treat the
               synchronized UART-observed edge as the coalescing boundary.
Reason:        BAUD_PEND truthfully covers the entire request through PCLK-visible completion. A queued follow-up
               preserves post-tick reads despite round-trip CDC latency; conservative extra restart only delays the
               next timeout and avoids an early timeout.
Impact:        D-076 and D-084 in part; `docs/v1_0_cdc_rows.md`; register and timeout crossing RTL, scoreboards and
               formal properties.
Decided by:    the owner (2026-12-17, direct instruction: hold pending through PCLK-observed apply acknowledgement;
               queue every RX read while a restart is outstanding, allowing a conservative extra reset).
Supersedes:    D-114 in part (timeout-read coalescing boundary); clarifies D-076 for BAUD_PEND at v1.0

### D-116 — Preserve every RXDATA timeout restart event
Date:          2026-12-17
Phase:         v1.0 pass (owner clarification during integration)
Decision:      Every completed RXDATA read is retained as an individual token in a finite asynchronous FIFO from
               `pclk` to `clk_uart` and consumed on a UART tick. The bridge reports sticky internal overflow and
               asserts on overflow; no software-visible status port is added. Every-read delivery is guaranteed only
               while the queue does not overflow. This replaces D-115's one-follow-up-bit implementation detail;
               the conservative extra restart for a read near the consuming edge remains allowed.
Alternatives:  Coalesce reads into one follow-up bit; drop reads while a restart is outstanding.
Reason:        A one-bit follow-up can collapse reads that span multiple UART ticks while the acknowledgement returns.
               A token per read preserves each request and makes any finite-capacity loss explicit.
Impact:        `rtl/uart_tmo_restart_cdc.sv`, D-087 CDC-TMO-READ, its integrated/primitive checks and formal claims.
Decided by:    the owner (2026-12-17, direct instruction: "Queue every outstanding read conservatively").
Supersedes:    D-115 in part (timeout read coalescing implementation only); D-114 remains the timeout-crossing rationale.

### D-117 — Set a measured v1.0 mapped resource budget while preserving v0.1 limits
Date:          2026-12-17
Phase:         v1.0 pass, Gate 10
Decision:      Owner approved revising OI-14 for v1.0 with mapped-core ceilings: at DEPTH 16, total LUT <= 600 and FF <= 570; at DEPTH 256, total LUT <= 800 and FF <= 650. These ceilings use measured v1.0 mappings of 492/470 and 658/534, rounded to give at least 20% headroom per resource. Keep the original v0.1 limits in `scripts/synth_limits.json` unchanged; v1.0 uses `scripts/synth_limits_v1.json`. Both depths still require no block RAM, FIFO storage in distributed RAM, no latches and no unmapped cells.
Alternatives:  Keep v0.1 ceilings (300/190 at DEPTH 16 and 450/210 at DEPTH 256), which current v1.0 mapping exceeds; change FIFO architecture, depth or buffering, which risks D-114/D-116 semantics and needs separate approval.
Reason:        Current source-bound Yosys 0.72+2 `synth_xilinx` mapping exceeds historical limits. An isolated Gray-only pointer trial reduced DEPTH 16 FF to 414 but increased LUT cost and remained above the old FF ceiling. The revised ceilings retain at least 20% margin over current mapping and use 2.37%/3.16% of XC7A35T LUT capacity and 1.13%/1.28% of FF capacity before board-wrapper overhead (AMD UG474 Table 1). This is a mapped budget, not placed utilization or timing closure.
Impact:        OI-14 is resolved for the v1.0 mapped core. Historical v0.1 limits and evidence remain reproducible through `scripts/synth_limits.json`; the v1.0 gate uses `scripts/synth_limits_v1.json`. Gate 10 timing, physical CDC constraints and board capture remain independent requirements.
Decided by:    Owner authorized the measured-budget revision (2026-12-17); ceiling values and margins are calculated from the cited synthesis evidence.
Supersedes:    D-069 in part (v1.0 resource-ceiling basis only; v0.1 limits/evidence remain historical)

### D-118 — Select all six REQ-TIM-004 rates on the Basys 3
Date:          2026-12-27
Phase:         v1.0 pass, Gate 10
Decision:      The Basys 3 sequencer samples SW[2:0] through two synchronizer stages after center-button reset, then
               writes the selected BAUDDIV before enabling the UART. Codes 000, 001, 010, 011, 100 and 101 select
               9600, 19200, 38400, 57600, 115200 and 230400 baud using round(100 MHz / (16 x rate)), respectively:
               651, 326, 163, 109, 54 and 27. Codes 110 and 111 select 115200 baud. Changing the switches requires
               another center-button reset. The block's register and serial protocol behavior are unchanged.
Alternatives:  Keep the board top fixed at BAUDDIV 54; add a software control path to the board sequencer.
Reason:        REQ-TIM-004 requires physical board captures at each of its six nominal rates, and the board has no
               other host-side APB control path.
Impact:        rtl/board/basys3_uart.sv, rtl/board/basys3_uart.xdc, tb/board/tb_basys3_uart.sv,
               scripts/basys3_capture.py and docs/v1_0_evidence/hardware_capture_procedure_20261224.md.
Decided by:    Owner, 2026-12-27 (requested multi-rate board support for v1.0)
Supersedes:    D-086 in part (fixed BAUDDIV 54 at startup only)

## Errata

Corrections to cross-references, counts and stale status inside entries, and confirmations of who decided; no decision
changes (see the note at the top).

| Entry | Field | Was | Now | Found |
|---|---|---|---|---|
| D-023 | Impact | check 8 (self-test 43 of 43) | the count at adoption; 46 of 46 since 99a437d (project_status.md, Check results) | 2026-11-28 audit, D-3 |
| D-029 | Impact | REQ-ERR-001, REQ-ERR-002, REQ-IF-006 | REQ-ERR-001, REQ-ERR-002, REQ-IF-007 (the rows were renumbered after the second read; REQ-IF-006 is the RXDATA pop) | 2026-11-28 audit, D-1 |
| D-019 | Decision | (seed open decision 3, still open) | decided since by D-025 (drop and flag), so D-019 applies unconditionally | 2026-11-28 audit, private P-63 |
| D-029, D-030 | Decided by | me (no preference given 2026-11-28; ...) | confirmed explicitly by the owner on 2026-11-30 (AGENTS.md §1: protocol and error behaviour are the owner's call) | 2026-11-28 audit, D-4 |
| D-031 | Impact | REQ-IF-009 | REQ-IF-010 (REQ-IF-009 is the row on PSLVERR low for a legal transfer) | 2026-11-28 audit, D-2 |
| D-037 | Impact | the probe of the open item on D-034 below | the probe of the open item in project_status.md (how the testbench reads the receiver's push strobe and byte on Verilator), a separate item from the formal checker of D-034 | 2026-11-30 re-read of the verify rows 1-5 fix, finding 4 |
| D-040 | Alternatives | a depth of 2 or 3 makes coverage bins coincide | a depth of 2 makes the bin 1 to DEPTH-2 empty (with 3 the four bins stay distinct) | 2026-11-30 Gate 2 exit check, records R-01 |
| D-051 | Impact | the port list at v1.0; Gate 3 CDC design (O-12); ... | adds: every rule written for one clock that compares a PCLK event with a transmitter or receiver event in the same cycle (D-029, D-036, D-039, D-042, D-045, D-047, D-049; BAUD_PEND, CTRL and the INT_STATUS sets) gets its v1.0 rule from the open item on clock-domain crossings (owner, Gate 3) | 2026-11-30 Gate 2 exit check, records R-02 |
| D-042 | Supersedes | none | none; its scope is extended to every non-APB set by D-049 | 2026-11-30 Gate 2 exit check, records R-09 |
| D-035 | Alternatives | and the open flow's macOS support is community-maintained, | to be read without that clause: a fact about a real tool that cites no reference (AGENTS.md section 11); the owner's lack of an x86 machine is the reason | 2026-11-30 Gate 2 exit check, records R-10 |
| D-053 | Supersedes | none | D-034 in part (where the checkers are instantiated: also by the simulation testbench top) | 2026-11-30 Gate 2 exit fix read, F-01 |
| D-059 | Decision | is received as a byte 0x00 with its framing error bit (D-041) and sets the INT_STATUS framing error bit | to be read with the rules already decided: under odd parity the byte also carries a parity error bit (and sets that INT_STATUS bit), and with the RX FIFO full flag set and no RXDATA read completing in that cycle (D-036) it is dropped and only RX_OVR is set (D-039, D-063); no decision changes | 2026-11-30 second read of the rows for D-039 to D-065, F-01 |
| D-071 | Alternatives | BAUDDIV of 10 bits (slowest rate 6110 at 100 MHz) | BAUDDIV of 10 bits (slowest rate 6109 at 100 MHz): 100 MHz / (16 × 1023) = 6109.48 baud, checked by `scripts/baud_tolerance.py --docs` | 2026-12-01 second read of D-071, F-07 |
| D-073 | Decision | a load of another value while a start bit is on the line delays that frame's detection by up to one tick of the old divisor | the edge is seen at the first tick after both the edge and the load, up to the longer of one old tick and one new tick after it (the count is kept, D-074); the frame is taken with wrong bits once that passes half a bit of the new rate (`scripts/rx_model.py` part 2b) | 2026-12-01 second read of decision set 2, S-01 |
| D-073 | Reason | +0.675 points fast and +1.312 slow (8E1) | +0.675 points fast (8E1) and +1.310 slow (8E2; 8E1 +1.312) | 2026-12-01 second read of decision set 2, S-03 |
| D-073 | Reason | The model gives the same limits at D = 1 to 4 as at large D. | At D = 1 to 4 the model gives fast 4.142 % and slow 4.766 % to 4.770 % at 8E1, within 0.01 points of the limits at the promised divisors (`scripts/rx_model.py` part 4) | 2026-12-01 second read of decision set 2, S-02 |
| D-078 | Reason | with it the margins equal D-073's, +0.675 fast and +1.310 slow (rx_model.py part 1) | with it the margins equal D-073's as corrected, the worst over the formats: +0.675 fast (8E1) and +1.310 slow (8E2) (rx_model.py part 1) | 2026-12-01 second read of D-078, G-02 |
| D-078 | Reason | the vote outvotes it (scripts/rx_model.py part 3: ...), as PL011 and the FE310 UART do [R3 §2.4.3; R21 §18.9] | PL011 and the FE310 UART take the majority of three samples [R3 §2.4.3; R21 §18.9]; our reason: the vote outvotes a one-tick spike (scripts/rx_model.py part 3: 0x00 with a spike at tick 8 of a data bit received as 0x00, as 0x04 with one sample) | 2026-12-01 second read of D-078, G-03 |
| D-078 | Decision | The first stop bit is decided and the byte pushed at its tick 9 (D-062). ... D-073's shared tick, IDLE return, ... stand. | The first stop bit (the only one checked, D-062) is decided and the byte pushed at its tick 9. ... D-073's shared tick, IDLE return (where there is no re-arm in STOP), ... stand. | 2026-12-01 second read of D-078, G-12 |
| D-079 | Reason | 4 KB is the footprint PL011 states for its map [R3 §3.3.15] | PL011 states a 4KB memory footprint for its registers in a system memory map [R3 §3.3.15] | 2026-12-01 second read of set 3, H-02 |
| D-083 | Decision | the loopback in use takes the written value in the first later cycle in which both state machines are in IDLE as the cycle starts | the loopback in use takes the written value at the end of the first later cycle in which both state machines are in IDLE as the cycle starts (in use from the next cycle, as D-081's load) | 2026-12-01 second read of set 3, H-05 |
| D-083 | Impact | plants loop_now and loop_pre_sync | plant loop_now; the mux position is a structure, checked by the netlist script of D-077, not by the model | 2026-12-01 second read of set 3, H-04 (ERROR) |
| D-087 | Decided by | proposal 1 of the usage review | the owner's answer to the usage review in chat ("Are we effectively using the usage limit ...", reply: proposal 1, the v1.0 rows at the start of the v1.0 pass), accepted with "I accept all" (2026-12-01; recorded in the private session_state.md, usage proposals accepted) | 2026-12-01 second read of set 3, H-03 |
| D-093 | Decision | the synchronizers' flops and the receiver's previous-sample register (to 1, the idle line) | the uart_rx synchronizer's flops and the receiver's previous-sample register (to 1, the idle line); every other synchronizer (the v1.0 Gray-pointer, toggle and handshake synchronizers) to 0, the reset value of the signal it carries, so a FIFO reads empty and no event or request is seen at release; the reset synchronizers to the asserted state | 2026-12-01 second read of set 4, K-01 (ERROR) |
| D-093 | Decision | Not reset, written before read: the FIFO storage arrays (D-072), the TX and RX shift registers and the vote samples | Not reset, written before read: the FIFO storage arrays (D-072), the TX and RX shift registers, the vote samples, the frame format each state machine takes at its frame start (D-065) and the receiver's per-frame error bits (each loaded at the frame start or the bit's decision before it is read) | 2026-12-01 second read of set 4, K-07 |
| D-090 | Decision | the three unused codes go to IDLE through the case's `default` | the three unused codes go to IDLE through the case's `default` in the RTL; synthesis may re-encode the machine, so recovery from an upset in the netlist is not claimed (no safety target; UB-08; a Gate 5 probe shows what Yosys does) | 2026-12-01 second read of set 4, K-05 |
| D-089 | Decision | (one byte per break, UB-02) | (one byte per break, UB-02, unless a LOOPBACK change out of loopback applies during the break at v1.0: the previous sample is then 1 and a second frame can start, D-083's residual) | 2026-12-01 second read of set 4, K-04 |
| D-089 | Reason | cover "BAUDDIV load during a break" | cover "BAUDDIV load during a break" (counted only in a break, after the second read K-02), with plants break_two and wait_hi | 2026-12-01 second read of set 4, K-02, K-03 |
| D-088 | Decision | then returns to IDLE | then returns to IDLE at the stop bit's 16th tick; the next pop needs a later tick (D-082), so back-to-back frames are one tick apart (the last stop bit 17 ticks on the line). That IDLE tick is where a BAUDDIV load or a LOOPBACK change applies while software keeps the TX FIFO fed (D-060); a STOP-to-START path would close it. IDLE and the bit states name the transmitter's serial output, which is uart_tx except in loopback (D-052) | 2026-12-01 second read of set 4, K-09 |
| D-093 | Reason | a synchronizer or previous sample at 1 cannot show a false start at release | the uart_rx synchronizer and the previous sample at 1 cannot show a false start at release, and every other synchronizer at its signal's reset value shows no event, request or non-empty FIFO | 2026-12-01 re-read of the set 4 fix, L-02 |
| D-077 | Impact | A Gate 8 or Gate 10 script and its must-fail fixture | the script and its must-fail fixture are built and shown failing in the v1.0 pass of Gate 5 (D-054, the REQ-NF-002 cell) and relied on from then to Gate 10 | 2026-12-01 second read of the verification plan, P-21 (VP-02) |
| D-098 | Decision | ... with an `ASSUME` (conventions rule 11). A frame whose start bit begins while the internal reset is asserted may be lost or received with a framing error (UB-10). | ... with an `ASSUME` (conventions rule 11). (UB-10 removed: out of reset RX_EN is 0, REQ-RST-001, and the receiver starts a frame only while RX_EN is 1, REQ-FUNC-010, so no frame is taken across the reset; setting RX_EN during a frame is UB-04.) The forbidden Setup cycles are counted from the edges at which presetn is sampled high, so a clocked check can count them. | 2026-12-01 second read of the Gate 4 batch, B4-03 (ERROR), B4-04 |
| D-098 | Reason, Impact | (`scripts/reset_release.py`, with a planted 1-flop synchronizer refused). R4 says nothing about transfers right after release [R4 §2.1].; Impact: `docs/spec.md` UB-09 and UB-10; ... | (`scripts/reset_release.py`, in `make check-docs` with a planted 1-flop synchronizer refused). R4 defines PRESETn as the active-LOW reset, normally connected to the system bus reset [R4 §2.1]; it states no rule for transfers right after release.; Impact: `docs/spec.md` UB-09; ... adds the board test sequencer of D-086 (an asynchronous button release, Gate 10) | 2026-12-01 second read of the Gate 4 batch, B4-02, B4-07, B4-08 |
| D-098 | Title, Decision (first sentence) | No APB transfer in the first two cycles after presetn rises; An APB transfer whose Setup cycle is one of the first two pclk cycles with presetn high is unsupported behaviour (UB-09) | No APB transfer starts before the second pclk edge with presetn sampled high; An APB transfer whose Setup cycle begins before the second rising pclk edge at which presetn is sampled high is unsupported behaviour (UB-09) | 2026-12-01 second read of the Gate 4 batch, B4-04; re-read BF-01 |
| D-095 | Reason | REQ-PAR-001's twin depth_any by an elaboration sweep | REQ-PAR-001's RTL twin (upper bound 512) by the elaboration script; depth_any is the model's twin | 2026-12-01 second read of the Gate 4 batch, B4-01 |
| D-097 | Decision | (no seed; equivalence by a written reason) | mcy runs with a fixed, logged seed (p19); equivalence by eqy or a formal equivalence job where one runs, else a written reason | 2026-12-01 second read of the Gate 4 batch, B4-11 |
| D-100 | Reason | every legal div (1 to 65535) gives the same ticks, shown by the unchanged directed test and its mutants | cnt_q + 1 >= div is the same comparison as cnt_q >= div - 1 for every div from 1 to 65535 (no wrap: cnt_q + 1 is at most 65535), so the ticks are the same by that argument; the unchanged directed test and its mutants agree with it on the divisors they run | 2026-12-01 second read of the cuts batch, C-02 |
| D-101 | Title, Decision | reruns every earlier check; ... each row ... has, for each method the cut requires ... and the row names, either current evidence ... or a row of docs/cut_gaps.md naming a later gate | reruns every check that exists at the commit (check-docs, license, lint, every directed test on both simulators, every named mutant; the regression and the formal jobs join when they exist); every method a row of the cut names needs current evidence or a row of docs/cut_gaps.md, a gap naming a later gate or "limitation D-NNN" (a decision that accepts it, D-003); the cut's defining methods (v0.1 sim and script; v0.5 adds assertion; v1.0 every method) take evidence only, never a gap; the CHANGELOG section names every gapped row; only reports stamped with the commit are archived. Evidence is read from tagged tests (sim) and from "# evidence:" lines of current passing reports (any method) | 2026-12-01 second read of the cuts batch, C-01, C-07 (ERROR), C-10, C-11, C-12, C-13 |
| D-101 | Impact | scripts/cut_check.py (self-test of 8 planted errors, run by make check-docs) | scripts/cut_check.py (self-test of 22 planted errors on a fixture tree, each refused for its own reason, run by make check-docs) | 2026-12-01 re-read of the cuts batch fixes, CF-01 to CF-03 |
| D-102 | Reason | the rule of D-036 (a receiver push kept when a read pops a full RX FIFO) and of D-039 (dropped otherwise) sits in one place | the storage rule of D-036 and D-039 sits in the FIFO; the FIFO has no drop output (D-092), so the RX_OVR set of D-039 repeats the full-and-no-read term in uart_regs at M1.5 | 2026-12-02 M1.2 second read, M12-01 |
| D-079 | Reason | the smallest width that holds the map (0x00 to 0x18, D-071) | the smallest width that holds the map (0x00 to 0x1C since D-104 added VERSION; 0x00 to 0x18 when decided) | 2026-12-02 decision sweep of D-104 |
| D-101 | Impact | scripts/cut_check.py (self-test of 22 planted errors on a fixture tree, ...) | 28 planted errors since D-104 added the release check (six plants: a stale release, no release fields, a comment, a desc or another register naming the fields ahead of a stale release, an unreadable reset value) | 2026-12-02 second read of D-104, V-07 |
| D-089 | Decision | a 3-sample vote register, an 8-bit shift register and the two error bits | a 2-sample vote register (ticks 7 and 8; the tick-9 sample is the synchronized line itself, read in the deciding cycle), an 8-bit shift register and the parity-error bit; the framing error has no flop: it is the first stop bit's majority, taken in the push cycle. Same behaviour: D-078 decides at tick 9, so a stored tick-9 sample could only be read a cycle after the decision | 2026-12-07 second read of M1.3 and M1.4, M134-02 (accepted by the owner 2026-12-02, "I accept all proposals") |
| D-093 | Decision (the K-07 erratum's Now) | the receiver's per-frame error bits | the receiver's parity-error bit (the framing error has no flop: the D-089 erratum of M134-02) | 2026-12-07 second read of M1.3 and M1.4, M134-02 |
| D-108 | Decision | uart_regs.sv and the testbenches import it; ... The package carries the one Verilator waiver outside rtl/ | uart_regs.sv names each constant package-qualified, uart_regs_pkg::NAME (conventions rule 1: Yosys reads no import, BUG-009); the testbenches import the package; the package carries the one Verilator waiver in a file the RTL builds read outside rtl/ (tb/common/tb.vlt holds the testbench waivers) | 2026-12-07 second read of M1.5 and M1.6, M156-12, M156-13 |
| D-108 | Reason | One source: the RTL cannot drift from the map | One source for what the package feeds: the offsets, the reset values, CTRL's field positions and RX_THR's width cannot drift from the map; the STATUS and INT_STATUS bit positions are written by hand in uart_regs.sv, and tb_uart_regs' reference takes them from the package, so a moved bit fails the test | 2026-12-07 second read of M1.5 and M1.6, M156-01 |
| D-101 | Decision | each method the cut requires (v0.1 sim; v0.5 adds assertion; v1.0 adds formal, board and review) | each method the cut requires, and the cut's defining methods take evidence only: v0.1 sim and script; v0.5 adds assertion; v1.0 every method (`scripts/cut_check.py` DEFINING, which the earlier row above already states and PLANS.md section 3 says); the decision's own "v0.1 sim" omitted script, which has defined the cut since C-11 | 2026-12-08 second read of item 1, I1-418; owner's call 2026-12-08 |
