# Conventions — APB UART

Every rule of §2.2 is backed by a probe in `tb/probes/` or a bug-log entry (`make check-docs` checks
the citation); `make probe` re-checks the probes against `tb/probes/expected.txt`. The coding
conventions of §3 are enforced by svlint where `.svlint.toml` names a rule for them (its comments give
the section); the others are checked by review until a check is added. If the baseline moves, a rule here
may no longer hold. Re-read the affected section before running `make probe-accept`.

Decided once, reused across projects. A project may override an item only by recording the
reason in `docs/decisions.md`.

## 1. Toolchain

### 1.1 Cloud host (verified 2026-10-10; extended 2026-11-15, D-013)

Built from source at pinned tags by `scripts/install_toolchain.sh` (`make toolchain`, D-004)
into `/opt/eda` (the Makefile puts `/opt/eda/bin` on `PATH`).

| Tool | Version | Role |
|---|---|---|
| Python (docs/check environment) | 3.12 | Supported interpreter for `systemrdl-compiler` 1.33.0 and PeakRDL 1.5.0; selected by `make docs-env` |
| Verilator | 5.050 | Primary simulator (`--binary --timing --assert`), lint |
| Icarus Verilog | 13.0 | Second simulator, for plain-RTL directed tests only (see gaps) |
| Yosys | 0.69 | Synthesis check, formal front end |
| SymbiYosys (sby) | 0.69 | Formal driver (BMC, prove) |
| Yices | 2.7.0 | SMT solver for sby `smtbmc` (BMC, k-induction, traces) |
| Z3 | 5.1.0 | SMT solver Verilator needs at runtime for `randomize()` |
| uvm-verilator | uvm-2020-3.2 | UVM 2020 library with a Verilator DPI backend, source only (D-012) |
| mcy | 0.69 | Mutation coverage: does the testbench catch planted bugs? (command-line tool only) |
| eqy | 0.69 | Equivalence checking of two versions of a block |
| svlint | 0.9.5 | Rule-based style lint with the project rule file `.svlint.toml` |
| slang (pyslang) | 12.1.0 | Second SystemVerilog front end, through `scripts/slang_check.py` |
| PeakRDL | 1.5.0 (regblock 1.3.1, cheader 1.1.0, html 2.12.2, markdown 1.0.3; systemrdl-compiler 1.33.0) | Register docs, C header and a reference register block from SystemRDL (D-007) |
| lcov | 2.0 (Ubuntu 24.04 package) | HTML coverage report from Verilator's coverage data |
| sigrok-cli | 0.7.2 (Ubuntu 24.04 package) | UART decoder used as an independent line monitor, in simulation and at bring-up |
| reuse | 6.3.0 | SPDX / license header check (`make license`) |
| ruff | 0.17.5 | Python lint for `scripts/` (light CI, D-015) |
| shellcheck | 0.9.0 (Ubuntu 24.04 package) | Shell lint for `scripts/` (light CI, D-015) |
| FuseSoC, Edalize | 2.4.7, 0.6.8 | IP packaging (Gate 11). Installed; add a probe before the first `.core` file |
| WaveDrom | 2.0.3.post3 | Timing diagrams from text. Installed; add a probe before the first diagram |
| openXC7 (nextpnr-xilinx, prjxray) | nextpnr-xilinx bc9b234, prjxray c9f02d8 | Tier 2 place and route and bitstream (D-035) |

The Python tools are pinned in `requirements-tools.txt`; lcov, sigrok-cli, shellcheck and gawk come from apt.
`scripts/install_toolchain.sh` skips a tool that is already at its pinned version (each compiled tool
is checked by its version output or a VERSION file the script writes; the Python tools are reinstalled
from `requirements-tools.txt`, which pip skips when the pins match) and exits nonzero if any step fails.

Probe baseline: **59 PASS / 22 FAIL / 0 UNAVAIL** (81 checks, 30 probes, after p30 added force on a sub-instance's
output net for the M1.6 run A replay, with Icarus's refusal of force in a task, on 2026-12-07; 54 / 21 / 0 over 75 checks and 29 probes after p29 added the Icarus
queue limit found at M1.4 on 2026-12-07; 52 / 20 / 0 over 72 checks and 28 probes after p28 added the strobe-access
probe of D-105 on 2026-12-02; 48 / 20 / 0 over 68 checks and 27 probes after the second reader's
review of 2026-11-15 added a Verilator check to p22 and made p15, p19, p21, p22, p23 and p26 assert
what this file quotes; 47 / 20 / 0 over 67 checks after milestone M0b added p25 to p27 the same
day; before M0b 43 / 17 / 0 over 60 checks; re-accepted 2026-11-15
when D-011 to D-013 added p16 to p23 and turned p15 from UNAVAIL into three checks, 40 / 17 / 0
over 57 checks, and again the same day when p24 gave rules 7 and 19 a probe. Until then:
26 / 13 / 1 over 40 checks). Every FAIL below is a confirmed tool limitation (log read, cause
known), not a probe bug.

---

Mac host table (§1.2), the original-line findings (§2.3) and its gotchas (§2.4): `docs/project_history.md`
(moved 2026-12-01; historical, not rules).

---

## 2. Capability probes and the rules that follow

### 2.1 Support matrix (cloud host, `tb/probes/` on this branch)

| Feature | Verilator | Icarus | Yosys / sby | Probe |
|---|---|---|---|---|
| enum / packed struct / always_ff / always_comb / unique case | ✅ | ✅ | ✅ synth | p01 |
| Interface + modports (internal to the RTL) | ✅ | ❌ syntax error on interface ports | ✅ synth | p02 |
| Package parameters / typedef / function, `$clog2`, packed 2-D ports, generate-for | ✅ | ✅ | ✅ only in the portable form (below) | p03 |
| `return` in a function | ✅ | ✅ | ❌ syntax error | p03 |
| `import pkg::*` (header, body or file scope) | ✅ | ✅ | ❌ syntax error | p03 |
| Race-free NBA drive / opposite-edge check | ✅ | ✅ | — | p04 |
| Classes (virtual / pure virtual / inheritance / queues) | ✅ | ❌ `pure virtual` rejected | — | p05 |
| Constrained random (`rand`, constraints, `inside`, `randomize() with`) | ✅ (needs z3) | ❌ unsupported | — | p06 |
| Immediate assert action blocks | ✅ | ✅ | — | p07 |
| Failing assertion → nonzero exit | ✅ | ❌ prints ERROR, exits 0 | — | p07 |
| Elaboration `$error` in generate (single string) | ✅ (fatal by default) | ✅ | ✅ | p08 |
| Elaboration `$error` with format args | ✅ | ❌ "single string argument" | — | p08 |
| `$error` under `-Wno-fatal` | ❌ becomes a warning (BUG-002) | — | — | p08 |
| Concurrent SVA in sim (`\|-> ##N`) | ✅ correct counts | ❌ syntax error | — | p09 |
| Concurrent SVA in formal | — | — | ❌ syntax error (no Verific) | p10 |
| Immediate asserts + `$past` + `f_past_valid` in formal | — | — | ✅ incl. VCD trace | p11 |
| `bind` | ✅ | ❌ syntax error | ❌ **silently dropped** | p12 |
| `ASSUME` macro (assume in formal / assert in sim) | ✅ fires on illegal stimulus | — | ✅ load-bearing | p13 |
| BMC depth vs unbounded (abc pdr) | — | — | ✅ behaves as theory says | p14 |
| UVM 2020 test with the DPI layer (uvm-verilator) | ✅ 0 warnings, 0 errors | — | — | p15 |
| A `uvm_error` → nonzero exit | ❌ exits 0; the report counts show it | — | — | p15 |
| Packed struct (package typedef) on a module port | ✅ | ✅ | ✅ synth | p16 |
| Named assignment pattern `'{member: value}` | ✅ | ❌ syntax error | ❌ syntax error | p16 |
| A variable written by `always_comb` and by a second process (illegal: IEEE 1800-2023 §9.2.2.2 says a variable assigned in `always_comb` shall not be assigned by any other process, except independent elements whose longest static prefixes do not overlap; read 2026-11-26, R19 in `docs/context_note.md`) | ✅ rejected, MULTIDRIVEN | ❌ accepted silently | — | p22 (slang rejects it, but only with its analysis pass) |
| Initializer on a variable declared in a procedural block (static: set once) | ✅ rejected, IMPLICITSTATIC | — | — | p24 |
| Implicit width extension | ✅ rejected, WIDTHEXPAND | — | — | p24 |
| Declaration initializer on a variable a process also assigns | accepted by default; rejected under `-Wall` (PROCASSINIT) | — | — | p24 |
| Classes with a `mailbox` between two processes | ✅ | ❌ syntax error | — | p25 |
| `covergroup` / `coverpoint` / `cross`, queried with `get_inst_coverage()` | ✅ counts bins, then 100 after every bin is hit; but the number departs from the standard: after one sample it returns 37.5 (3 of the 8 bins), while IEEE 1800-2023 §19.11 defines a covergroup's coverage as the weighted average over its coverpoints and crosses, default weight 1 (§19.7), which gives 41.67 (50, 50 and 25 over the three items; computed 2026-11-26). A coverage target is therefore stated on numbers computed to the standard, not on this value (Gate 4) | ❌ syntax error | — | p26 |
| Type-level `get_coverage()` | ❌ returns 0 with every bin hit | — | — | p26 |
| FST waveform dump | ✅ `--trace-fst` (needs `liblz4-dev`) | ✅ `vvp -fst` | — | p27 |
| Hierarchical reference from the testbench top into a sub-instance's internal signal, wired to a checker's ports; a wrong path stops elaboration | ✅ | ✅ | — | p28 |
| `size()` of a queue declared in an automatic task (testbench working storage) | ✅ | ❌ vvp aborts at time 0 (assertion in `vthread_get_rd_context_item`); ✅ with the queue at module level | — | p29 |
| `force` / `release` of a net driven by a sub-instance's output port, from an initial block of the module that holds the instance: the forced value reaches a sibling reader and the driver's own logic; without the force the counts differ (twin) | ✅ | ✅ from an initial block; ❌ from a task ("Variable ... cannot be driven by a continuous assignment") | — | p30 |

Other tools (D-013):

| Capability | Tool | Result | Probe |
|---|---|---|---|
| Coverage data → lcov → HTML; a never-taken branch shows count 0 | Verilator `--coverage`, `verilator_coverage --write-info`, `genhtml` | ✅ | p17 |
| Equivalent refactor proved; a dropped input bit reported | eqy (sby, Yices) | ✅ | p18 |
| Mutation coverage: a checking testbench covers 38 of 40 mutations, a blind one 0 of 40 (seed fixed in the probe; mcy otherwise seeds from the clock) | mcy (Yosys `mutate`, Icarus) | ✅ | p19 |
| Bytes on a simulated `tx` pin decoded by third-party code; a wrong baud rate does not decode | sigrok-cli UART decoder on a VCD through `scripts/vcd_pin.py` | ✅ | p20 |
| C header, Markdown and a reference register block from SystemRDL; overlapping offsets rejected | PeakRDL | ✅ (the generated block needs `-Wno-MULTIDRIVEN` under Verilator; Icarus and Yosys reject it) | p21 |
| Legal file compiles; a double-driven variable is an error with the analysis pass and goes unreported with elaboration alone | slang | ✅ | p22 |
| Project rule file passes a conforming file and reports a planted violation of each of its 14 rules; with an empty rule file the same violations pass | svlint | ✅ | p23 |

### 2.2 Rules

**RTL (must pass all three tools):**

1. **No `import`, no `return`.** Use package-qualified names
   (`uart_pkg::baud_t`, `uart_pkg::parity(d)`) and Verilog-2001 function-name
   assignment (`parity = ^d;`). (p03)
2. **No SystemVerilog interfaces in synthesizable RTL** (D-011). Every port in
   `rtl/` is a plain signal or a packed struct from the package, written with
   a package-qualified name (rule 1). Assign struct members one by one, never
   with a named assignment pattern. Interfaces and virtual interfaces belong
   in `tb/`, where class-based benches are Verilator-only (rule 6). Icarus
   rejects an interface port anywhere in the hierarchy, not only at the top.
   (p02, p16; `.svlint.toml` enforces it, p23)
3. **Parameter checks:** `if (bad) begin : g_chk $error("single literal"); end`.
   No format arguments. (p08)
4. **No blanket `-Wno-fatal`.** Silence specific lint codes locally. If a flow
   must make warnings non-fatal, add `-Werror-USERERROR` so elaboration
   `$error` stays fatal. (BUG-002)

**Testbenches:**

5. **Drive with NBA at the active edge (or blocking at the opposite edge);
   check at the opposite edge.** (p04, BUG-001)
6. **Verilator is the primary simulator.** Class-based, constrained-random
   and concurrent-SVA testbenches are Verilator-only. Icarus runs only plain
   directed tests as a second opinion. A queue that an automatic task uses
   is declared at module level: Icarus 13.0 aborts on `size()` of a queue
   declared in the task. A string-keyed associative array does not elaborate on Icarus 13.0 (seen in tb_row_chk,
   2026-12-07, project 299d104; seen again by hand on 2026-12-08, `int unsigned n[string];` gives "Type names are
   not valid expressions here", and not pinned by a probe): use module-level queues and a search. (p05, p06, p09, p29)
7. **TBs must be Verilator lint-clean:** explicit width casts, and no
   initializers on variables declared in procedural blocks (`IMPLICITSTATIC`):
   such a variable is static, so its initializer runs once, not on every
   pass of a loop. (p24)
8. **Self-checking verdict = exit code AND `PASS` marker AND no `FAIL`
   marker.** For Icarus, also grep the log for `ERROR`, because a failing
   assertion does not change its exit code. (p07) For UVM, also require
   `UVM_ERROR : 0` and `UVM_FATAL : 0` in the report, because a `uvm_error`
   does not change the exit code either. (p15)

**Assertions / formal:**

9. **Concurrent SVA is sim-only (Verilator).** Formal properties are
   immediate assertions in clocked `always` blocks, using `$past` and an
   `f_past_valid` guard on every check that reads history or state that
   isn't reset yet. (p10, p11, p13)
10. **Formal checkers are instantiated explicitly under `` `ifdef FORMAL``
    (and, for simulation, under a simulation define, D-053), never via `bind`.** Yosys drops `bind` without a warning. Their
    properties live only in `formal/`, never in an `rtl/` file (D-034); the
    simulation testbench top instantiates the same checkers under a
    simulation define (D-053). Whether an instance may sit in an `rtl/` file
    is the open item on where the formal checker is instantiated. The simulation testbench top reaches
    internal signals by hierarchical references into the checker's ports; the checker never names a DUT
    path (D-105). (p12, p28)
11. **Input requirements use `` `ASSUME``**: assume in formal, assert in sim.
    The simulation half runs because the testbench instantiates the checker
    (rule 10, D-053; shown by a probe before Gate 5). Every assumption must be
    matched by an assertion where the input is driven. (p13)
12. **Every property set has a must-fail twin** (or a cover) proving it is
    not vacuous. (p07, p09, p10, p12)
13. **Report BMC results as "no failure up to depth N".** Only a passing
    `mode prove` counts as "proved". (p14)

**Tools added by D-012 and D-013 (rule 19: D-016):**

14. **UVM runs on Verilator** with the uvm-verilator kit and its DPI file
    (`--vpi`, `$UVM_HOME/src/dpi/uvm_dpi.cc`). Lint is switched off for the
    library path only, through a `.vlt` configuration file; never with a
    blanket `-Wno-lint` or `-Wno-fatal`. (p15)
15. **Coverage is published as an lcov HTML report** built from Verilator's
    `coverage.dat`. (p17)
16. **A second front end and a style linter read the RTL:** slang through
    `scripts/slang_check.py` (it must run slang's analysis pass, or a
    double-driven variable goes unreported) and svlint with `.svlint.toml`
    (svlint checks only the rules its rule file lists: with an empty rule
    file it reports nothing, so the project file is always passed with
    `-c`. When svlint finds no rule file at all, version 0.9.5 switches
    every rule on; that was seen by hand on 2026-11-15 and is not pinned
    by a probe). (p22, p23)
17. **The PeakRDL reference register block** is generated with
    `--cpuif apb3-flat --default-reset arst_n --err-if-bad-addr` and is
    simulation-only, on Verilator: Icarus and Yosys both reject it, and
    under Verilator it needs `-Wno-MULTIDRIVEN` for that block alone. So it
    cannot be compared with the hand-written block by eqy; the comparison
    is made in simulation. (p21, D-007)
18. **Every new check is shown failing once** before it is relied on: each
    probe from p15 to p24 keeps a file or a run that must fail, except
    p17 (its evidence is a branch that must show count 0). p25 to p27 are
    ports of the original suite and keep no planted failure: a feature
    works or does not. A tool that reports nothing may simply not be
    looking. p28 keeps a wrong-path twin that must stop elaboration. (p15 to p24, p28)
19. **PROCASSINIT stays on for `rtl/`** (D-016). `-Wall` on Verilator 5.050
    enables it (a declaration initializer on a variable that a process also
    assigns); in RTL, reset sets state, not an initializer (D-001). It is
    waived for testbench files, and locally for the `f_past_valid`
    declaration of rule 9, where the initializer is the idiom. (p24)

**Quality rules (D-015):**

20. **A lint waiver sits next to the line it covers, with its reason.** No
    file-wide or command-line waiver for RTL. The number of waivers is
    printed in the lint report and may only go down, unless an increase is
    approved and recorded. (BUG-002: a blanket waiver hid a real error)
21. **The regression reports two mutation scores:** the named mutants in
    `tb/mutants/` (known RTL bugs, each a patch applied to a copy of `rtl/`,
    so the shipped RTL carries none, D-099; testbench twins are testbench
    defines; each must fail the check its
    requirement row names: the regression, a formal job or an elaboration
    sweep, D-095) and mcy's random mutations. (p19)
22. **Every report is stamped** with the command, the tool versions and the
    commit, and counts as evidence only on the pinned versions of §1.1.
    (p24: PROCASSINIT is reported only under `-Wall`. Ubuntu 24.04's
    Verilator 5.020 does not report it at all; that was seen by hand on
    2026-11-15 and is not pinned by a probe, since one version is installed)
23. **Nothing is claimed without a report:** a sentence in the README, the
    datasheet or the changelog that holds a number or says verified, proved,
    covered, passes or meets timing links to a file in `build/reports/` or
    to a row of the traceability matrix. `make check-docs` already checks the
    README's probe numbers. (p08, BUG-002: a check can pass for the wrong reason)

---

## 3. RTL coding conventions

**Files**
- One module per file; file name = module name; `.sv` extension.
- `` `default_nettype none `` at the top of every RTL file, `` `default_nettype wire `` at the end.
- Short header comment: purpose, clock/reset domain, key parameters.
- Every file starts with `SPDX-License-Identifier: Apache-2.0` and an `SPDX-FileCopyrightText`
  line (D-009, extended to every file on 2026-11-15). A file that cannot carry a comment is
  listed in `REUSE.toml`. `make license` runs `reuse lint`.
- Synthesizable RTL lives only in `rtl/`. No `#` delays, no `initial` blocks (exception:
  FPGA memory initialization, documented), no `$display` in synthesizable paths.

**Naming**
- `clk` / `clk_<domain>`; active-low signals end in `_n` (`rst_n`). Exception (D-080): the APB pins keep R4's names in
  lower case, so the block's clock and reset are `pclk` and `presetn` (the one active-low name without `_n`); the v1.0
  UART clock is `clk_uart`.
- Registers: `<name>_q`; next-state combinational value: `<name>_d`.
- Parameters `UPPER_CASE`; derived constants as `localparam`.
- Port direction is visible from the port list (ANSI style); no `i_`/`o_` prefixes required.
- Bus signals use a consistent protocol prefix (`psel`, `penable`, … for APB).

**Logic**
- `always_ff` for sequential logic with nonblocking assignments only.
- `always_comb` for combinational logic with blocking assignments; assign defaults at the top
  of every `always_comb` to prevent latches.
- Explicit widths on all literals where width matters; no implicit truncation/extension.
- Derived widths via `$clog2`, guarded for edge cases (a width of 1, a value at the end of a legal range).

**FSMs**
- `typedef enum logic [N-1:0] { ... } state_t;` with explicit encoding where it matters.
- Separate state register (`always_ff`) and next-state/output logic (`always_comb`).
- Every `case` has a `default` that returns to a safe state; document the illegal-state policy.
- Use `unique case` only when mutual exclusivity is guaranteed and understood.

**Parameters**
- Validate legal parameter ranges at elaboration time (generate-block `$error` or equivalent
  confirmed by probe). Parameterize only what is genuinely reusable.

---

## 4. Reset convention — APPROVED (D-001, 2026-10-10)

- Single active-low reset input `rst_n` (in this block `presetn`, D-080).
- Asynchronous assertion, synchronous deassertion via a 2-flop reset synchronizer per clock domain.
- Reset only control state (FSM state, valid flags, pointers, counters); datapath registers
  that are always written before being read may be left unreset — document each such choice.
- Outputs are protocol-legal (idle) while in reset and on the first cycle after release.

This applies to every project unless overridden by a later entry in `docs/decisions.md`.

---

## 5. Assertions and formal style

Goal: a small set of high-quality properties that never clash between simulation and formal.

- **Formal properties** live only in checker modules under `formal/` (D-034), instantiated under `` `ifdef FORMAL ``
  by the formal wrapper and under a simulation define by the simulation testbench top (D-053),
  written in the subset that open-source Yosys accepts: immediate `assert`/`assume`/`cover`
  inside clocked `always` blocks, using `$past` with an `f_past_valid` guard. Treat
  concurrent SVA as unsupported in formal unless a probe proves otherwise.
- **Environment constraints** use an `ASSUME` macro that expands to `assume` under `FORMAL`
  and to `assert` in simulation. Because the testbench instantiates the same checker (D-053), the same
  property is a constraint when proving the DUT and a check on the testbench when simulating, so the two
  flows cannot contradict each other.
- **Lint of the checkers:** Verilator `--lint-only -Wall` and slang also read the `formal/` checker modules;
  svlint's rule file is for `rtl/` (rule 16).
- **Simulation-only temporal checks** (richer SVA) live in `assertions/`, in a checker instance at the testbench top
  whose internal inputs come by hierarchical reference into its ports (D-105, p28); never via `bind`.
- Each property has an ID tying it to a requirement (`// REQ-IF-001`; the ID form is D-023's).
- Every formal run records: depth, mode (`bmc` / `prove`), engine, solver, result, and the
  counterexample trace path if it fails.

---

## 6. FPGA flow (Basys 3 / Artix-7) — APPROVED (D-002, 2026-10-10; hosts D-035, 2026-11-30)

Vivado does not run natively on macOS, so the flow is tiered:

| Tier | Flow | Runs on | When | Evidence produced | Status of numbers |
|---|---|---|---|---|---|
| 1. Resources | Yosys `synth_xilinx` | cloud host + CI (D-035) | Every commit, from v0.1 | `build/reports/synth.txt` (LUT/FF/BRAM/LUTRAM/DSP, inferred-memory check) | Pre-P&R estimate |
| 2. Bring-up | openXC7 (Yosys → nextpnr-xilinx → Project X-Ray) + openFPGALoader (`-b basys3`) | bitstream on the cloud host; the Mac programs the board and captures (D-035) | v1.0 bring-up, optionally earlier | Bitstream, programmed board, `sigrok-cli` UART decode in `build/reports/bringup/` | Timing indicative only |
| 3. Sign-off reports | Vivado (free edition, XC7A35T) | first the cloud host at Gate 10 entry, else a rented x86 Linux VM (D-035) | Once per release, at v1.0 | `report_utilization`, `report_timing_summary` against the XDC clock constraint, saved to `build/reports/vivado/` | Quotable implementation results |

Rules:
- RTL in `rtl/` is vendor-neutral: no Xilinx primitives or vendor attributes. Board-specific
  logic lives in `rtl/board/` (board top, clock/reset input buffering, LED/switch glue).
- One constraint file, `constraints/basys3.xdc`, holds pin LOC/IOSTANDARD and the 100 MHz
  `create_clock`. The v1.0 UART clock (D-051) needs a source (a clocking primitive in `rtl/board/` or a pin)
  and its asynchronous-clock and Gray-pointer path constraints; both are designed at Gate 3 and added here
  before Gate 10. Vivado uses all of it; the open flow uses the pin constraints. If a flow
  needs a different format, generate it from the XDC with a script rather than maintaining
  two files.
- Every reported timing or resource number names the tier and tool version it came from.
  Tier 1 and Tier 2 numbers are never presented as Vivado results.
- Tier 2 runs on the cloud host (D-035); if the open flow fails there, record the limitation in
  `project_status.md`. With no Tier 3 host, v1.0 states its timing as Tier 1/2 (D-003, D-035).
- Vivado runs are scripted in Tcl (`scripts/vivado_build.tcl`, non-project mode) so they
  are reproducible on any x86 machine.

**Bring-up evidence:** capture the UART TX pin with `sigrok-cli` and its UART decoder, and
save the decoded log under `build/reports/bringup/`. That is hard evidence for the README.

---

## 7. Make targets

| Target | Does | Status reporting | Implemented |
|---|---|---|---|
| `make toolchain` | Builds the pinned tools into `/opt/eda` (cloud host, D-004) | exits nonzero on build failure | yes |
| `make probe` | Runs all capability probes | pass/fail per probe | yes |
| `make probe-mac` | Runs the original Mac M0 suite in `tb/probes/mac_suite/` | pass/fail per probe vs its own baseline | yes |
| `make probe-accept` | Copies the latest probe results over `tb/probes/expected.txt` (after review) | — | yes |
| `make docs-env` | Creates `.apb-docs-env` with Python 3.12 and the exact pinned docs/check packages in `requirements-docs.txt`; verifies that those pins match `requirements-tools.txt`. A valid existing environment is checked and reused without reinstalling. | Prints the selected Python and tool versions; exits nonzero if Python or a package pin is wrong | yes |
| `make check-docs` | Depends on `make docs-env`, then checks document/repository consistency, generated RDL, model scripts, cut-check self-test and cut-gap mapping using only `.apb-docs-env` | Exits nonzero on any disagreement or environment mismatch; parent `.venv` and ambient Python are not selected | yes |
| `make sim TEST=<name> SEED=<n>` | One test, one seed, FST waveform in `build/sim/<tag>/`, `<tag>` = `<test>[_<mutant>][_<define>][_icarus]`; `SIM=icarus` runs the plain directed tests on Icarus (rule 6), `SIM=both` on Verilator then Icarus; `DEFS=<define>` builds a testbench twin; `MUT=<name>` builds against `rtl/` with `tb/mutants/<name>.patch` applied (D-099); `SHARD=k/n` runs shard k of n of `apb_uart_rx`'s run E (tag `_s<k>`): its cover bins are printed raw (`COVERBIN`) and judged only by `scripts/shard_merge.py` on the union of the shards; `PLUSARGS` adds run-time arguments; `TEST=apb_uart` then runs `scripts/tx_decode.py` on the frame files the bench wrote (`+txdec`) for the DEPTHs `TX_DEPTHS` (4 and 16), appends its DECODE, NOTJUDGED and FAIL lines to the report and fails the verdict on a decode failure (REQ-FUNC-015); a run that stopped before `report()` has no END marker in its frames file and is NOT JUDGED (a NOTJUDGED line, never a FAIL line, so no mutant row counts it as a catch; the simulator's own exit code stays in the report); `VL_OPT` (default 4 build jobs, C++ at -O0: a cold `apb_uart` build 67 s to 9.4 s, owner 2026-12-08) | `build/reports/sim_<tag>.txt`, stamped (rule 22, `-dirty` also for untracked files); verdict of rule 8; exits nonzero on failure | yes |
| `make async-fifo` | Focused v1.0 `uart_async_fifo` directed test with `FORMAL` SVA assertions and `--coverage`: DEPTH 4 / WIDTH 8 with write-fast clocks, DEPTH 16 / WIDTH 8 with write-slow clocks, and DEPTH 4 / WIDTH 10 near-equal clocks; checks full blocking, order, wrap, reset with live data and a planted `async_fifo_corrupt.patch` must-fail control | `build/reports/async_fifo.txt`, per-case `coverage.dat` and `async_fifo_must_fail.log`; exits nonzero unless all clean cases pass, cover points are reported and the named mutation is caught; SVA is simulation-checked, not a formal proof | yes |
| `make event-cdc` | Counted event FIFO delivery with `FORMAL` SVA assertions and `--coverage`, a slow destination, exact token count and a fifth event while a depth-4 queue is full; a planted `event_cdc_overflow.patch` must be caught by the explicit sticky overflow check | `build/reports/event_cdc.txt`, `coverage.dat` and `event_cdc_must_fail.log`; exits nonzero unless the queued events arrive once, cover points are reported and the overflow control is caught; SVA is simulation-checked, not a formal proof | yes |
| `make cfg-cdc` | D-084 four-phase bundled-data crossing with `FORMAL` SVA assertions and `--coverage`: destination receives an initial update and the latest source value after multiple changes while acknowledgement is in flight; a payload-corruption plant must fail the destination-value check | `build/reports/cfg_cdc.txt`, `coverage.dat` and `cfg_cdc_must_fail.log`; exits nonzero unless the clean transfer passes, cover points are reported and the named control is caught; SVA is simulation-checked, not a formal proof | yes |
| `make tmo-cdc` | D-116 counted RXDATA-read restart with `FORMAL` SVA assertions and `--coverage`: each read is retained until a UART tick; `tmo_cdc_drop_event.patch` is the named must-fail control | `build/reports/tmo_cdc.txt`, `coverage.dat` and `tmo_cdc_must_fail.log`; exits nonzero unless every queued restart is observed, overflow is explicit, cover points are reported and the event-drop control is caught; SVA is simulation-checked, not a formal proof | yes |
| `make apb-uart-v1` | Integrated v1.0 APB/UART test with `FORMAL` SVA assertions and `--coverage` at UART-slower, UART-faster and near-equal unrelated clocks/phases; checks BAUD_PEND acknowledgement, CTRL/loopback, TX full/drop, RX order/full/drop, event sticky bits and reset during traffic | `build/reports/apb_uart_v1.txt` and per-case `coverage.dat`; exits nonzero unless every clock configuration passes and cover points are reported; SVA is simulation-checked, not a formal proof | yes |
| `make uvm-apb` | D-012 UVM 2020 integrated loopback: driver, APB monitor, ordered RX scoreboard, 16-byte RX FIFO fill/drain with four fixed sentinels and 12 repeatable pseudorandom payloads, and a plant that corrupts observed RXDATA. The clean run must have zero warnings/errors/fatals and the named plant must raise `UVM_ERROR`; randomized payloads do not close broader randomized scenario/coverage qualification | `build/reports/uvm_apb.txt`, `build/uvm_apb/{clean,plant}.log`; exits nonzero unless the clean test and plant meet their stated checks | yes |
| `make board-sim` | Focused Basys 3 wrapper simulation: explicit APB Setup/Access sequencing, external `0xA6` UART injection, startup `0x55` and echoed `0xA6` frame decode, no duplicate transfer checks | `build/board/{build,run}.log`; exits nonzero on protocol or frame mismatch | yes |
| `make board-sim-plant` | Replays the board simulation with `+BOARD_ECHO_PLANT`, which flips the decoded echo byte; the named control must fail the byte comparison | `build/board/plant.log`; exits zero only when the plant is caught | yes |
| `make cdc-check` | `scripts/cdc_check.py` (Yosys): requires every sequential cell on `pclk` or `clk_uart`, checks the two reset synchronizers, active level/pin synchronizers, CTRL/BAUDDIV request/ack stages and all seven async FIFO Gray-pointer stages; `tb/mutants/cdc_raw.patch` bypasses the RX pin synchronizer and must be rejected | `build/reports/cdc_check.txt`; exits nonzero on any missing stage, extra clock or accepted raw-crossing twin | yes |
| `make fifo-formal` | `scripts/run_fifo_formal.py` runs the digital FIFO order proof, reachable covers and named data corruption control under the harness clock-progress/reset assumptions | `build/reports/fifo_formal.txt` and per-task SBY artifacts | yes |
| `make apb-formal` | `scripts/run_apb_formal.py` runs the APB transfer/side-effect proofs and named controls under their stated reset and protocol assumptions | `build/reports/apb_formal.txt` and per-task SBY artifacts | yes |
| `make v1-formal` | Runs the exact-source v1.0 requirement suite: APB/FIFO components, APB side effects, config/event CDC, timeout restart/overflow, baud period, reset release and structural CDC checks | `build/reports/v1_formal.txt` plus per-task SBY artifacts; exits nonzero unless each expected proof, cover and planted failure has its expected status | yes |
| `make regression` | Reuses/runs the directed test sweep on Verilator and Icarus, runs seeds 1/2/3 on the four explicitly seed-driven benches, collects Verilator line coverage on supported unit benches, and runs the integrated APB/UART covergroup bench at its three clock configurations. APB unit benches stay in the assertion-enabled directed sweep; Verilator 5.050 has an internal error when their SVA is combined with coverage instrumentation. The transmitter-only `COVERIGN` waiver ignores Verilator's unsupported queue-method coverage warning. The driver fingerprints cached seed/coverage outputs and refuses reuse after an input, tool, command or output digest changes. Formal, mutation and UVM targets remain separate. Run in the pinned EDA guest when the host lacks lcov/genhtml. Use `REGRESSION_ARGS="--plan"` or `REGRESSION_ARGS="--selftest"` for non-running checks; use `--stage` and `--coverage-tests` for scoped work. | `build/reports/regression.txt`, `build/reports/regression/coverage_summary.txt`, `functional_coverage.txt`, `rtl.info`, and `rtl_html/index.html` | yes |
| `make regression-coverage-sim` | Internal helper called by `scripts/regression.py`; runs one named test with Verilator coverage enabled and caller-supplied isolated build, report and `coverage.dat` paths. It does not run a matrix by itself. | The supplied `SIM_RPT` and `COVERAGE_FILE`; exits on the simulation verdict | yes |
| `make lint` | The three readers of rule 16 on all RTL: `verilator --lint-only -Wall`, slang (`scripts/slang_check.py`) and svlint with `.svlint.toml`; then its must-fail twin `tb/mutants/lint_twin.sv`, which each reader must reject with its own planted code (rule 18); then `scripts/reg_out_check.py` (Yosys): each output a decision makes registered (uart_tx, D-085) is driven by a flop's Q with no logic between, and its twin `tb/mutants/tx_comb.patch` (tx decoded from the state) must be rejected (M134-04); then `tb/mutants/lint_latch.sv` (an inferred latch), which Verilator `-Wall` must reject with LATCH (REQ-NF-004; slang and svlint do not report a latch) | `build/reports/lint.txt`, stamped, warnings listed, waiver counts for rtl/ (against the Makefile's maximum, rule 20) and tb/; exits nonzero on any warning, a waiver above the maximum or an accepted twin | yes |
| `make elab` | `scripts/elab_check.py`: every legal DEPTH (4, 8, 16, 32, 64, 128, 256) and ADDR_W (5 to 32) elaborates on Verilator, Icarus and Yosys, and every illegal one (DEPTH 0, 2, 3, 12, 512; ADDR_W 0, 4, 33) stops with the parameter check's message (REQ-PAR-001, REQ-PAR-002); then its twins `tb/mutants/depth_any.patch` and `addrw_any.patch` (the checks with the upper bound 512 and 33) must each make it fail | `build/reports/elab.txt`, stamped, with the `# evidence:` lines of `scripts/cut_check.py`; exits nonzero on any run not as expected or an accepted twin | yes |
| `make clk-check` | `scripts/clk_check.py` (Yosys): every flop and memory port of apb_uart is clocked by `pclk` alone, and no latch exists (REQ-NF-001); its twins `tb/mutants/clk_two.sv` (a flop on a second clock) `tb/mutants/clk_latch.sv` (an `always_latch`) and `tb/mutants/clk_comb_latch.sv` (a latch from `always_comb`, which stops Yosys's `proc`; the script reports a `yosys stopped` FAIL line) must each be refused with their own FAIL line | `build/reports/clk.txt`, stamped, with its evidence line; exits nonzero on a violation or an accepted twin | yes |
| `make sim-sweep` | The commit sweep's simulations: every test of `tb/tests/` on Verilator and Icarus; a passing report is reused while the SHA-256 of its inputs (every file the test compiles, `tb/common/tb.vlt`, the Makefile, the simulator version; for `apb_uart` also the vector model and its import `baud_tolerance.py`, the TX decoder, and sigrok-cli's version with its libsigrokdecode line; for `apb_uart_rx` also the shard merge, as `scripts/inputs_hash.sh` lists them) is unchanged, kept beside it as `<report>.inputs`; the hash takes only the files each test includes (an edit to the bench does not rerun the block tests) and every test is reused alike (owner, 2026-12-08); the sweep runs every test with `WAVE=0` (no FST; owner, 2026-12-07 for `apb_uart_rx`, every test since); the runs go to a pool of `JOBS` (4) processes, longest first, and `apb_uart_rx` runs as 4 shards per simulator, merged by `scripts/shard_merge.py`, which refuses a missing or failing shard and fails on any cover bin no shard reached (its self-test, run first, sees each refused; owner, 2026-12-08); `make cut` never reuses and runs `apb_uart_rx` whole (D-101) | the reports of `make sim`, the merged `sim_apb_uart_rx[_icarus].txt`; one line per run, PASS, REUSED or FAIL; exits nonzero when any run fails | yes |
| `make mutants [M=<name>[,<name>...]]` | Each row of `tb/mutants/mutants.txt` (a patch applied to a copy of `rtl/`, D-099, or a testbench define) must give its expected outcome: caught (a behaviour check fails, not only a cover) or not-run (a planted build failure); a failed build never counts as caught (rule 21, D-095, BUG-003); a row naming a spec row runs with `+stop_row=<row>[,<via>]` and stops at that row's first failure, any other row with `+stop_row=any` at its first counted failure of any check (`TB_CHECK`, tb_row_chk, the bench's replay compare; a cover never stops a run), so each outcome is the one the whole run gives (not for plant `sigrok`, whose decoder runs after the simulation; owner, 2026-12-08); a check prints at most its first 30 FAIL lines and counts every failure; `REUSE=1` reuses a row whose inputs are unchanged | `build/reports/mutants.txt`; exits nonzero on any other outcome | yes |
| `make rdl` | Generates `rdl/gen/uart_regs.h` and `docs/register_map.md` from `rdl/uart_regs.rdl` (D-007, D-071); `make check-docs` (and so CI) runs `scripts/rdl_gen.py --check`, which refuses a stale generated file or a cycle-model constant that differs from the map | exits nonzero on a stale file or a drifted constant | yes |
| `make cut CUT=<vX.Y>` | Release cut (D-101): reruns check-docs, license, lint, elab, clk-check, every directed test on both simulators and every named mutant at the commit, then `scripts/cut_check.py`: every method each row of the cut names has current evidence or a row of `docs/cut_gaps.md` (never for the cut's defining methods), every report is current, the tree is clean, `CHANGELOG.md` has the section naming every gap; on a pass copies the reports stamped with the commit to `release/<vX.Y>/` | `scripts/cut_check.py` lists every missing item; exits nonzero on any | yes |
| `make ci` | Runs every check CI runs, locally or in a Codespace (D-010) | exits nonzero on any failure | planned |
| `make formal` | All `.sby` jobs | per-job pass/fail + depth | planned |
| `make synth` | Tier 1 (§6): `scripts/synth_check.py` runs Yosys `synth_xilinx -family xc7 -flatten` on `apb_uart` at DEPTH 16 and 256 and reports logic LUT, total LUT (logic + INV + four LUT6 per RAM32M or RAM64M, UG953 [R13]), flip-flop, distributed-RAM and block-RAM counts (Yosys estimates, not Vivado results); fails on any block RAM, FIFO storage not in distributed RAM (D-072), latch, unlisted warning, or a count above the v1.0 OI-14 limits in `scripts/synth_limits_v1.json` (D-117; override `SYNTH_LIMITS=scripts/synth_limits.json` to reproduce v0.1 limits); its self-test runs first and `tb/mutants/fifo_flops.patch` must be refused for missing distributed RAM | `build/reports/synth.txt`, netlists and statistics in `build/synth/`; exits nonzero on any failure | yes |
| `make fpga` | Tier 2: openXC7 place-and-route + bitstream | `build/fpga/*.bit`, nextpnr log | planned |
| `make prog` | Tier 2: program Basys 3 via openFPGALoader | exits nonzero if the board is not found | planned |
| `make bringup` | Capture + decode UART with `sigrok-cli` | `build/reports/bringup/` | planned |
| `make vivado` | Tier 3: `vivado -mode batch -source scripts/vivado_build.tcl` (x86 machine only) | `build/reports/vivado/` | planned |
| `make license` | `reuse lint`: every file has SPDX license and copyright information | exits nonzero on a missing header | yes |
| `make check-docs` | `scripts/check_docs.py`: decision records complete; every cited decision, bug and probe exists; every rule cites a probe or a bug-log entry; this table matches the Makefile; the quoted baseline matches `expected.txt`; every requirement in `docs/spec.md` has the layout of D-023 and names a basis (D-021). Runs its self-test first | exits nonzero on any disagreement | yes |
| `make clean` | Removes `build/` only | — | yes |

Every random seed used is printed and logged; `make sim TEST=x SEED=n` must reproduce a
failure exactly.

---

## 8. CI

Three workflows (D-015, D-111; D-010 sets the rest at Gate 9):

| Workflow | Runs on | Runs | Toolchain |
|---|---|---|---|
| A `checks.yml` (D-015, since 2026-11-15) | every push and pull request | `make check-docs`, `make license`, shellcheck 0.9.0 and ruff on the scripts | none (no EDA tool) |
| B `rtl.yml` (D-111) | a push or pull request touching rtl/, tb/, assertions/, formal/, rdl/, scripts/, the Makefile, `.svlint.toml` or the CI files; a newer push to the branch cancels the older run | `make lint`, `make elab`, `make cdc-check`, the five focused v1.0 CDC targets, `make sim-sweep` (both simulators, apb_uart_rx in 4 shards merged by `scripts/shard_merge.py`) and `make mutants M=<rows>` with the rows `scripts/ci_mutant_rows.py` selects (ALL when a changed file has no known mapping, the base is unknown or a file cannot be read; NONE only when every changed file is listed as having no effect on a mutant row) | cached `/opt/eda` |
| C `full.yml` (D-111) | by hand, weekly (Monday 03:17 UTC) and on a `v*` tag | `make probe`, lint, elab, cdc-check, the five focused v1.0 CDC targets, the sweep and every row of `tb/mutants/mutants.txt`; with a cut name or a tag, `make cut CUT=<name>` (D-101) instead | cached `/opt/eda` |

The toolchain cache (`.github/actions/eda-toolchain/action.yml`, D-113): `/opt/eda` holds the whole toolchain: the compiled
tools built by `SKIP_OPENXC7=1 scripts/install_toolchain.sh` (openXC7 is needed from Gate 10 only), and, with
`INSTALL_PYENV=1`, a venv `/opt/eda/py` with every pinned Python tool and z3, and `MANIFEST.json`. The key is the runner OS,
the architecture, the system Python major.minor, the SHA-256 of the installer and of `requirements-tools.txt`, and the
configuration `noxc7`. One bootstrap job builds on a miss (its concurrency group never cancels) and saves the cache only
after `--verify`, `--manifest` and `--warm` of the built tree have passed. Every other job restores the cache and runs
`scripts/install_toolchain.sh --warm`: read-only, nothing is installed, updated or built, and a missing or wrong tool,
package, link, shared library or manifest entry (every file's size and SHA-256 included) fails by name; the way out is a cold bootstrap (a changed pin or installer
makes a new key). The apt packages lcov, sigrok-cli, gawk, ccache, liblz4-dev and zlib1g-dev come from the runner, not the
cache: a temporary exception of D-113 installs only the missing ones of exactly these six in a step before `--warm`
(`install_toolchain.sh --runtime-apt`: `apt-get install -y --no-install-recommends`; one `apt-get update` and one retry
only after a stale-index failure; never an upgrade), and `--warm` verifies each by package identity and a version policy
(an upstream series, not an exact pin) and installs nothing; Gate 9 reviews the container image, which would end the
exception. Every run uploads `build/reports` and its logs as an artifact. A green CI run is not evidence for a
requirement row: `make cut` reruns every check at the commit (D-101).

Pinned tools are verified, not assumed (D-112, D-113): `--verify` and `--warm` are read-only and exit nonzero on a missing
tool or a wrong version; a cache hit alone is never proof, and a symlink out of the cache, a missing shared library or a
package imported from outside the venv is a failure. A failed install step is never reported as OK.
`scripts/install_toolchain_selftest.sh` runs the installer on offline fixtures and shows each failure path failing.

Still to come: before the v0.5 cut (D-055) the formal jobs join workflow B once `formal/` has jobs. From Gate 9 (D-010)
the workflows run on the pinned GHCR image, also run `make probe` on every push, a tool version that differs from §1.1
fails the job, and a Codespace (`.devcontainer/`) runs `make ci`.

The recovered checkout now contains the D-086 board wrapper, XDC and focused `board-sim` targets. Board simulation is source-level evidence only; routing and physical Gate 10 timing remain open.

The docs and repository-check tools use Python 3.12. The exact SystemRDL and PeakRDL pins are in `requirements-docs.txt` and must match `requirements-tools.txt`. Run `make docs-env` once to create `.apb-docs-env`; it verifies an existing environment without reinstalling its packages. `make check-docs` always runs through that project-local environment and never discovers a parent `.venv` or uses the ambient `python3`. CI runs the same `make docs-env` target on Ubuntu 24.04. If pins change, remove `.apb-docs-env` deliberately and bootstrap it again. EDA executables remain separate toolchain prerequisites.

For read-only source worktrees, `make uvm-apb BUILD_DIR=/absolute/writable/path` and `make fifo-formal BUILD_DIR=/absolute/writable/path` place their outputs in the selected directory. Other targets and release cuts still use the standard `build/` layout.
