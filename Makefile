# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
SHELL := /bin/bash
EDA   ?= /opt/eda
export PATH := $(EDA)/bin:$(PATH)
# No bytecode cache: an edit and its undo within one second can leave a stale .pyc that a check then runs (2026-12-02)
export PYTHONDONTWRITEBYTECODE := 1

.PHONY: help toolchain probe probe-accept probe-mac license check-docs rdl lint sim mutants cut clean

help:
	@echo "make toolchain     build pinned EDA tools into $(EDA) (sudo, est. 40-60 min)"
	@echo "make probe         run the capability probes, diff against baseline"
	@echo "make probe-accept  overwrite the baseline with the latest results"
	@echo "make probe-mac     run the original Mac M0 suite (tb/probes/mac_suite)"
	@echo "make license       check SPDX license headers on every file (reuse lint)"
	@echo "make check-docs    the project documents agree with each other and with the repository"
	@echo "make rdl           generate the C header and register docs from rdl/uart_regs.rdl"
	@echo "make lint          the three RTL readers (verilator -Wall, slang, svlint): build/reports/lint.txt"
	@echo "make sim TEST=<t> SEED=<n> [SIM=icarus|both] [DEFS=<define>] [MUT=<name>]  one directed test"
	@echo "make sim-sweep    every test on both simulators, a passing report reused when its inputs are unchanged"
	@echo "make mutants [M=<name>[,<name>...]]  each row of tb/mutants/mutants.txt (or the named ones) must give its expected outcome"
	@echo "make cut CUT=v0.1  rerun every check, then scripts/cut_check.py; on a pass copy the reports to release/"
	@echo "make clean         remove build/"

toolchain:
	scripts/install_toolchain.sh $(EDA)

probe:
	scripts/probe.sh

# Deliberate step: review build/probe/diff.txt first, and record why the
# baseline moved in docs/bug_log.md or conventions.md.
probe-accept:
	cp build/probe/results.txt tb/probes/expected.txt

# Original Mac M0 suite, kept as a separate suite; M0b ported its four extra constructs (tb/probes/mac_suite/README.md).
probe-mac:
	bash tb/probes/mac_suite/probe.sh

# Every tracked file must carry SPDX license and copyright information (D-009, D-014).
license:
	reuse lint

# Decisions, conventions, status, probes and Makefile must agree (scripts/check_docs.py).
check-docs:
	python3 scripts/check_docs.py --selftest
	python3 scripts/check_docs.py
	python3 scripts/baud_tolerance.py --docs
	python3 scripts/rx_model.py
	! python3 scripts/rx_model.py --plant > /dev/null
	python3 scripts/reset_release.py
	! python3 scripts/reset_release.py --plant > /dev/null
	python3 scripts/rdl_gen.py --check
	python3 scripts/cut_check.py --selftest
	python3 scripts/cut_gaps.py --check

# Generated files from the register map (D-007, D-071); check-docs refuses a stale one.
rdl:
	python3 scripts/rdl_gen.py

# ---- RTL lint, directed simulation, named mutants (Gate 5, milestone M1) ----------------------------------------
RTL_SRCS := $(sort $(wildcard rtl/*.sv))
# The register constants (D-108): generated from the RDL, compiled before rtl/ by every reader and simulator.
PKG_SRCS := rdl/gen/uart_regs_pkg.sv
TEST     ?=
SEED     ?= 1
JOBS     ?= $(shell nproc)
SIM      ?= verilator
DEFS     ?=
MUT      ?=
M        ?=
# SHARD=k/n: shard k of n of apb_uart_rx's run E (+shard=k/n; make sim-sweep runs 4 in parallel and merges them).
SHARD    ?=
SHARD_ARG = $(if $(SHARD),+shard=$(SHARD))
# PLUSARGS: more run-time arguments (make mutants passes +stop_row=<row>[,<via>] or +stop_row=any: tb_row_chk, tb_check.svh).
PLUSARGS ?=
# Rule 22's stamp: -dirty when a tracked file differs from HEAD or an untracked file exists under these paths.
COMMIT    = $$(git rev-parse --short HEAD)$$(test -z "$$(git status --porcelain -- rtl tb assertions scripts Makefile .svlint.toml 2>/dev/null)" || echo -dirty)
# Rule 20: the number of lint waivers in rtl/ may only go down; raising this needs an approved, recorded reason.
# 1: apb_uart.sv, the FIFO levels left unconnected (PINCONNECTEMPTY), planned by D-092 (architecture.md, FIFO interface);
#    approved by the owner 2026-12-07.
LINT_WAIVERS_MAX := 1
SIM_TAG   = $(TEST)$(if $(SHARD),_s$(firstword $(subst /, ,$(SHARD))))$(if $(MUT),_$(MUT))$(if $(DEFS),_$(DEFS))$(if $(filter icarus,$(SIM)),_icarus)
# MUT=<name>: a copy of rtl/ in build/mut/<tag>/ (one per build, so two rows of one mutant run in parallel) with tb/mutants/<name>.patch applied (D-099); rtl/ itself carries no mutant.
SIM_SRCS  = $(if $(MUT),$(patsubst rtl/%,build/mut/$(SIM_TAG)/rtl/%,$(RTL_SRCS)),$(RTL_SRCS))
SIM_DIR   = build/sim/$(SIM_TAG)
SIM_RPT   = build/reports/sim_$(SIM_TAG).txt
# VL_OPT (cut 3 of 2026-12-08, measured on a cold apb_uart build: 67 s serial at Verilator's default -Os, 9.4 s with
# 4 build jobs at -O0; the run 8 s to 25 s): the testbench C++ is compiled in parallel and unoptimised, since nearly every
# build is cold and most runs are short or stop early. Results do not depend on it.
VL_OPT   ?= --build-jobs 4 -MAKEFLAGS OPT_FAST=-O0 -MAKEFLAGS OPT_SLOW=-O0 -MAKEFLAGS OPT_GLOBAL=-O0
# Testbench builds: -Wall with the testbench-only waivers of tb/common/tb.vlt (conventions rules 7 and 19).
VL_TB     = $(VL_OPT) --binary --timing --timescale 1ns/1ps --no-sched-zero-delay --assert $(if $(filter 1,$(WAVE)),--trace-fst) -Wall -Itb/common -Iassertions tb/common/tb.vlt
# Rule 8: exit code 0 AND a PASS line AND no FAIL line (on Icarus also no ERROR, whose assertions exit 0).
VERDICT   = if [ $$rc -eq 0 ] && grep -q '^PASS' $(SIM_RPT) && ! grep -q -E '$(if $(filter icarus,$(SIM)),^FAIL|ERROR,^FAIL)' $(SIM_RPT); \
	    then v=PASS; else v=FAIL; fi; echo "\# exit code $$rc; verdict $$v" >> $(SIM_RPT); \
	    grep -E '^(SEED|COVER|DECODE|NOTJUDGED|PASS|FAIL)' $(SIM_RPT) | head -60; echo "$(SIM_TAG): $$v, $(SIM_RPT)"; [ $$v = PASS ]

# Rule 16: three readers on every rtl/ file; rule 1: Yosys parses every rtl/ file (BUG-009); rule 20: the waiver count is printed; rule 22: the report is stamped.
lint:
	@mkdir -p build/reports
	@set -o pipefail; { rc=0; \
	  echo "# command: make lint"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; \
	  echo "# tools: $$(verilator --version); slang (pyslang) $$(python3 -c 'import pyslang; print(pyslang.__version__)'); $$(svlint --version); $$(yosys -V)"; \
	  for f in $(RTL_SRCS); do m=$$(basename $$f .sv); \
	    out=$$(verilator --lint-only -Wall -y rtl --top-module $$m $(PKG_SRCS) $$f 2>&1); s=$$?; echo "$$out" | grep -E '%(Error|Warning)'; \
	    if [ $$s -eq 0 ] && ! echo "$$out" | grep -q '%Warning'; then echo "verilator -Wall $$m: 0 warnings"; \
	    else echo "verilator -Wall $$m: FAIL"; rc=1; fi; \
	  done; \
	  out=$$(python3 scripts/slang_check.py $(PKG_SRCS) $(RTL_SRCS) 2>&1); s=$$?; echo "$$out" | grep -E 'error|warning'; \
	  if [ $$s -eq 0 ] && ! echo "$$out" | grep -q 'warning:'; then echo "slang: 0 errors, 0 warnings"; else echo "slang: FAIL"; rc=1; fi; \
	  if svlint -c .svlint.toml $(PKG_SRCS) $(RTL_SRCS); then echo "svlint (.svlint.toml): 0 failures"; else echo "svlint: FAIL"; rc=1; fi; \
	  w=$$(cat $(RTL_SRCS) | grep -c -E 'lint_off|pragma diagnostic|svlint off' || true); \
	  echo "waivers in rtl/: $$w (at most $(LINT_WAIVERS_MAX))"; [ $$w -le $(LINT_WAIVERS_MAX) ] || rc=1; \
	  echo "waivers in tb/ (testbench only, each with its reason): $$(cat tb/common/tb.vlt tb/tests/*.sv | grep -c 'lint_off' || true)"; \
	  t=tb/mutants/lint_twin.sv; n=0; \
	  o=$$(verilator --lint-only -Wall $$t 2>&1); grep -q 'Warning-WIDTHTRUNC' <<< "$$o" && n=$$((n+1)); \
	  o=$$(python3 scripts/slang_check.py $$t 2>&1); grep -q 'mixed-var-assigns' <<< "$$o" && n=$$((n+1)); \
	  o=$$(svlint -c .svlint.toml $$t 2>&1); grep -q 'blocking_assignment_in_always_ff' <<< "$$o" && n=$$((n+1)); \
	  echo "self-test: $$n of 3 readers reject the planted file $$t for its planted fault"; [ $$n -eq 3 ] || rc=1; \
	  o=$$(verilator --lint-only -Wall tb/mutants/lint_latch.sv 2>&1); \
	  if grep -q 'Warning-LATCH' <<< "$$o"; then echo "self-test: verilator -Wall rejects tb/mutants/lint_latch.sv for its inferred latch (REQ-NF-004)"; \
	  else echo "self-test: verilator -Wall accepts tb/mutants/lint_latch.sv: FAIL (REQ-NF-004)"; rc=1; fi; \
	  if yosys -q -p "read_verilog -sv $(PKG_SRCS) $(RTL_SRCS)" > /dev/null 2>&1; then echo "yosys read (rule 1): every rtl/ file parses"; \
	  else echo "yosys read (rule 1): FAIL"; yosys -q -p "read_verilog -sv $(PKG_SRCS) $(RTL_SRCS)" 2>&1 | grep -m3 ERROR; rc=1; fi; \
	  o=$$(yosys -q -p "read_verilog -sv tb/mutants/yosys_twin.sv" 2>&1); \
	  if grep -q 'yosys_twin.sv:10: ERROR: syntax error, unexpected TOK_IMPORT' <<< "$$o"; \
	  then echo "self-test: yosys refuses tb/mutants/yosys_twin.sv for its planted header import (rule 1)"; \
	  else echo "self-test: yosys does not refuse tb/mutants/yosys_twin.sv for its header import: FAIL (M156-07)"; rc=1; fi; \
	  python3 scripts/reg_out_check.py || rc=1; \
	  mkdir -p build/mut/tx_comb && cp -r rtl build/mut/tx_comb/ && \
	    patch -s -p1 --fuzz=0 -d build/mut/tx_comb < tb/mutants/tx_comb.patch; \
	  o=$$(python3 scripts/reg_out_check.py --rtl build/mut/tx_comb/rtl 2>&1); \
	  if grep -q '^FAIL: uart_transmitter.tx' <<< "$$o"; then echo "self-test: reg_out_check rejects tb/mutants/tx_comb.patch"; \
	  else echo "self-test: reg_out_check accepts tb/mutants/tx_comb.patch: FAIL"; rc=1; fi; \
	  if [ $$rc -eq 0 ]; then echo "LINT PASS"; else echo "LINT FAIL"; fi; exit $$rc; \
	} 2>&1 | tee build/reports/lint.txt

# REQ-PAR-001, REQ-PAR-002, REQ-NF-004 (elaboration half), Gate 6 item 3: every legal DEPTH and ADDR_W elaborates and
# every illegal one stops, on Verilator, Icarus and Yosys (scripts/elab_check.py); then each must-fail twin (the check
# built with its upper bound off by one, tb/mutants/depth_any.patch, addrw_any.patch) must make the script fail on the
# value its bound lets through. The report carries the evidence lines scripts/cut_check.py reads.
elab:
	@mkdir -p build/reports build/mut
	@set -o pipefail; { rc=0; \
	  echo "# command: make elab"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; \
	  echo "# tools: $$(verilator --version); $$(iverilog -V 2>&1 | head -1); $$(yosys -V)"; \
	  python3 scripts/elab_check.py || rc=1; \
	  for tw in depth_any:DEPTH:512 addrw_any:ADDR_W:33; do t=$${tw%%:*}; n=$${tw#*:}; v=$${n#*:}; n=$${n%%:*}; \
	    mkdir -p build/mut/$$t && cp -r rtl build/mut/$$t/ && patch -s -p1 --fuzz=0 -d build/mut/$$t < tb/mutants/$$t.patch; \
	    o=$$(python3 scripts/elab_check.py --rtl build/mut/$$t/rtl --work build/elab_$$t 2>&1); \
	    if [ "$$(grep -cE "^FAIL: (verilator|icarus|yosys) $$n $$v: must stop" <<< "$$o")" -eq 3 ] && [ "$$(grep -c '^FAIL:' <<< "$$o")" -eq 3 ]; \
	    then echo "self-test: elab_check refuses tb/mutants/$$t.patch on $$n $$v (3 tools, no other failure)"; \
	    else echo "self-test: elab_check accepts tb/mutants/$$t.patch: FAIL"; rc=1; fi; \
	  done; \
	  if [ $$rc -eq 0 ]; then echo "# evidence: sim REQ-PAR-001, REQ-PAR-002#elab"; echo "# evidence: script REQ-NF-004"; fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/elab.txt

# REQ-NF-001: every flop and memory port of the v0.1 block is clocked by pclk alone (scripts/clk_check.py, Yosys); its
# must-fail twins tb/mutants/clk_two.sv (a flop on a second clock) clk_latch.sv (a latch) and clk_comb_latch.sv (a latch from always_comb, which stops Yosys) must each be refused.
clk-check:
	@mkdir -p build/reports
	@set -o pipefail; { rc=0; \
	  echo "# command: make clk-check"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(yosys -V)"; \
	  python3 scripts/clk_check.py || rc=1; \
	  o=$$(python3 scripts/clk_check.py --top clk_two --clock clk_a tb/mutants/clk_two.sv 2>&1); \
	  if grep -q '^FAIL: .* clocked by clk_b, not clk_a' <<< "$$o"; \
	  then echo "self-test: clk_check refuses tb/mutants/clk_two.sv (a flop on a second clock)"; \
	  else echo "self-test: clk_check does not refuse tb/mutants/clk_two.sv for its planted cause: FAIL"; rc=1; fi; \
	  o=$$(python3 scripts/clk_check.py --top clk_latch --clock clk_a tb/mutants/clk_latch.sv 2>&1); \
	  if grep -q '^FAIL: .* is a latch' <<< "$$o"; \
	  then echo "self-test: clk_check refuses tb/mutants/clk_latch.sv (a latch)"; \
	  else echo "self-test: clk_check does not refuse tb/mutants/clk_latch.sv for its planted cause: FAIL"; rc=1; fi; \
	  o=$$(python3 scripts/clk_check.py --top clk_comb_latch --clock clk_a tb/mutants/clk_comb_latch.sv 2>&1); \
	  if grep -q '^FAIL: yosys stopped on clk_comb_latch: .*Latch inferred' <<< "$$o"; \
	  then echo "self-test: clk_check refuses tb/mutants/clk_comb_latch.sv (a latch from always_comb)"; \
	  else echo "self-test: clk_check does not refuse tb/mutants/clk_comb_latch.sv for its planted cause: FAIL"; rc=1; fi; \
	  if [ $$rc -eq 0 ]; then echo "# evidence: script REQ-NF-001"; fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/clk.txt

# Tier 1 resources (v0.1 contents, D-072, OI-14): scripts/synth_check.py runs Yosys synth_xilinx (xc7) on apb_uart at DEPTH 16
# and 256, checks no block RAM / FIFO storage in distributed RAM / no latch / only the allowed warnings / the OI-14 limits
# (scripts/synth_limits.json, the owner's); its twin tb/mutants/fifo_flops.patch (FIFO storage in flops) must be refused.
# The verdict is PASS only with the limits file; without it the report ends LIMITS_NOT_SET (exit 1).
synth:
	@mkdir -p build/reports build/mut
	@set -o pipefail; { rc=0; \
	  echo "# command: make synth"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(yosys -V)"; \
	  echo "# inputs: $$(cat rdl/gen/uart_regs_pkg.sv rtl/*.sv scripts/synth_check.py scripts/synth_limits.json 2>/dev/null | sha256sum | cut -c1-16) (sha256 of the package, rtl/*.sv, synth_check.py, synth_limits.json)"; \
	  echo "# flow: read_verilog -sv; chparam -set DEPTH <d> apb_uart; synth_xilinx -top apb_uart -family xc7 -flatten; netlists and statistics in build/synth/"; \
	  python3 scripts/synth_check.py > build/synth.out 2>&1; r=$$?; cat build/synth.out; [ $$r -eq 0 ] || rc=1; \
	  mkdir -p build/mut/fifo_flops && cp -r rtl build/mut/fifo_flops/ && patch -s -p1 --fuzz=0 -d build/mut/fifo_flops < tb/mutants/fifo_flops.patch; \
	  o=$$(python3 scripts/synth_check.py --rtl build/mut/fifo_flops/rtl --out build/synth_fifo_flops 2>&1); \
	  if grep -q '^FAIL: DEPTH 16: no distributed RAM' <<< "$$o"; \
	  then echo "self-test: synth_check refuses tb/mutants/fifo_flops.patch (FIFO storage in flip-flops)"; \
	  else echo "self-test: synth_check does not refuse tb/mutants/fifo_flops.patch for its planted cause: FAIL"; rc=1; fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/synth.txt

# WAVE=0: no waveform and no trace code in the Verilator build; the default for apb_uart_rx (12 M cycles, owner
# 2026-12-07) and what make sim-sweep and make mutants pass (owner, 2026-12-07); WAVE=1 to debug a failure.
WAVE     ?= $(if $(filter apb_uart_rx,$(TEST)),0,1)
WAVE_ARG  = $(if $(filter 1,$(WAVE)),+wave=$(SIM_DIR)/wave.fst)
# REQ-FUNC-015's independent decoder (test apb_uart): tb_row_chk writes uart_tx and the frames to $(SIM_DIR) (+txdec),
# then scripts/tx_decode.py runs sigrok-cli's UART decoder on them and appends its lines to the report (verdict
# included).
DEC_ARG   = $(if $(filter apb_uart,$(TEST)),+txdec=$(SIM_DIR))
# TX_DEPTHS: the DEPTHs of tb_apb_uart's full benches (u_b4, u_b16; the lite bench u_b256 writes no frame file); the decoder
# fails on a missing or an unexpected one (I1-1008). rc is the simulator's exit code, kept in the report: a decoder failure
# sets it to 1 only when the simulator's own status was 0. A run without its END marker is NOT JUDGED (I1-1001).
TX_DEPTHS = 4 16
DEC_TOOL  = $(if $(filter apb_uart,$(TEST)),echo "# decoder: $$(sigrok-cli --version | head -1); $$(sigrok-cli --version | grep -m1 libsigrokdecode)";)
DECODE    = $(if $(filter apb_uart,$(TEST)),python3 scripts/tx_decode.py $(SIM_DIR) $(TX_DEPTHS) >> $(SIM_RPT) 2>&1 || { [ $$rc -ne 0 ] || rc=1; };)
# One directed test, one seed, an FST waveform in build/sim/<tag>/wave.fst (WAVE=1); report build/reports/sim_<tag>.txt,
# <tag> = <test>[_<MUT>][_<DEFS>][_icarus]. SIM=both runs Verilator, then Icarus (BUG-004: a race one hides, the other shows).
ifeq ($(SIM),both)
sim:
	@$(MAKE) --no-print-directory sim TEST=$(TEST) SEED=$(SEED) DEFS=$(DEFS) MUT=$(MUT) SIM=verilator && \
	 $(MAKE) --no-print-directory sim TEST=$(TEST) SEED=$(SEED) DEFS=$(DEFS) MUT=$(MUT) SIM=icarus
else
sim:
	@test -n "$(TEST)" || { echo "usage: make sim TEST=<name> SEED=<n> [SIM=icarus|both] [DEFS=<define>] [MUT=<name>]"; exit 2; }
	@test -f tb/tests/tb_$(TEST).sv || { echo "no test tb/tests/tb_$(TEST).sv"; exit 2; }
	@mkdir -p $(SIM_DIR) build/reports
	$(if $(filter apb_uart,$(TEST)),@python3 scripts/apb_slave_model.py --export build/vectors > /dev/null)
	$(if $(MUT),@rm -rf build/mut/$(SIM_TAG) && mkdir -p build/mut/$(SIM_TAG) && cp -r rtl build/mut/$(SIM_TAG)/ && \
	  patch -s -p1 --fuzz=0 --no-backup-if-mismatch -d build/mut/$(SIM_TAG) < tb/mutants/$(MUT).patch)
ifeq ($(SIM),icarus)
	@iverilog -g2012 -Itb/common $(if $(DEFS),-D$(DEFS)) -s tb_$(TEST) -o $(SIM_DIR)/sim.vvp $(PKG_SRCS) tb/tests/tb_$(TEST).sv \
	  $(SIM_SRCS) > $(SIM_DIR)/build.log 2>&1 || { cat $(SIM_DIR)/build.log; exit 1; }
	@rm -f $(SIM_RPT).inputs; { echo "# command: make sim TEST=$(TEST) SEED=$(SEED) SIM=icarus DEFS=$(DEFS) MUT=$(MUT)$(if $(SHARD), SHARD=$(SHARD))$(if $(PLUSARGS), PLUSARGS=$(PLUSARGS))"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(iverilog -V 2>&1 | head -1)"; $(DEC_TOOL) } >$(SIM_RPT); \
	  rm -f $(SIM_DIR)/tx_D*; vvp -n $(SIM_DIR)/sim.vvp +seed=$(SEED) $(WAVE_ARG) $(DEC_ARG) $(SHARD_ARG) $(PLUSARGS) -fst >> $(SIM_RPT) 2>&1; rc=$$?; \
	  $(DECODE) $(VERDICT)
else
	@verilator $(VL_TB) $(if $(DEFS),-D$(DEFS)) --top-module tb_$(TEST) -Mdir $(SIM_DIR) $(PKG_SRCS) tb/tests/tb_$(TEST).sv \
	  $(SIM_SRCS) > $(SIM_DIR)/build.log 2>&1 || { grep -E -A4 '%(Error|Warning)' $(SIM_DIR)/build.log; exit 1; }
	@rm -f $(SIM_RPT).inputs; { echo "# command: make sim TEST=$(TEST) SEED=$(SEED) DEFS=$(DEFS) MUT=$(MUT)$(if $(SHARD), SHARD=$(SHARD))$(if $(PLUSARGS), PLUSARGS=$(PLUSARGS))"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(verilator --version)"; $(DEC_TOOL) } >$(SIM_RPT); \
	  rm -f $(SIM_DIR)/tx_D*; $(SIM_DIR)/Vtb_$(TEST) +seed=$(SEED) $(WAVE_ARG) $(DEC_ARG) $(SHARD_ARG) $(PLUSARGS) >> $(SIM_RPT) 2>&1; rc=$$?; \
	  $(DECODE) $(VERDICT)
endif
endif

sim-sweep:
	@bash scripts/sim_sweep.sh

# Rule 21 and D-095: each row of tb/mutants/mutants.txt (name, plant, test, row, expect) must give its
# expected outcome: "caught" = it built, ran, and a behaviour check failed (a FAIL line other than "scenario not
# reached"); "not-run" = its build must fail (the target's own twin, BUG-003). Plant "patch" applies
# tb/mutants/<name>.patch to a copy of rtl/ (D-099); plant "sva" applies it too and defines SVA_ONLY, so the row's
# concurrent SVA (assertions/) must fire with the procedural checks silenced; plant "sigrok" applies it and defines
# SIGROK_ONLY, so REQ-FUNC-015's decoder (scripts/tx_decode.py) must fail with the checks and the SVA silenced; any
# other plant is a testbench define. REUSE=1 (the commit chain): a row whose inputs are unchanged since it last gave
# its expected outcome is not rerun (scripts/mutant_row.sh); make cut runs every row (REUSE=0, D-101).
REUSE ?= 0
MUTANTS_REPORT ?= build/reports/mutants.txt
mutants:
	@mkdir -p build/reports build/mutrows && rm -f build/mutrows/*.txt
	@set -o pipefail; { rc=0; echo "# command: make mutants M=$(M) SEED=$(SEED) JOBS=$(JOBS) REUSE=$(REUSE)"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(verilator --version)"; \
	  printf '%-19s %-14s %-14s %-12s %-12s %s\n' mutant plant test row expect result; \
	  grep -v -E '^[[:space:]]*(#|$$)' tb/mutants/mutants.txt | awk -v m='$(M)' 'm == "" || index("," m ",", "," $$1 ",") { print NR, $$0 }' | \
	    SEED=$(SEED) REUSE=$(REUSE) xargs -P $(JOBS) -L 1 sh -c 'n=$$0; scripts/mutant_row.sh "$$@" > build/mutrows/$$(printf %05d $$n).txt' \
	    || rc=1; \
	  cat build/mutrows/*.txt; \
	  if [ $$rc -eq 0 ]; then echo "MUTANTS PASS (every outcome as expected)"; else echo "MUTANTS FAIL"; fi; exit $$rc; \
	} 2>&1 | tee $(MUTANTS_REPORT)

# D-101: a release cut reruns every check that exists at the commit (check-docs, license, lint, every directed test on
# both simulators, every named mutant; the regression and the formal jobs join when they exist), then cut_check.py
# decides; on a pass it copies the reports stamped with this commit to release/<CUT>/ for the evidence commit.
CUT ?=
cut:
	@test -n "$(CUT)" || { echo "usage: make cut CUT=v0.1|v0.5|v1.0"; exit 2; }
	$(MAKE) --no-print-directory check-docs
	$(MAKE) --no-print-directory license
	$(MAKE) --no-print-directory lint
	$(MAKE) --no-print-directory elab
	$(MAKE) --no-print-directory clk-check
	$(MAKE) --no-print-directory synth
	for t in $(patsubst tb/tests/tb_%.sv,%,$(wildcard tb/tests/tb_*.sv)); do \
	  $(MAKE) --no-print-directory sim TEST=$$t SEED=$(SEED) SIM=both || exit 1; done
	$(MAKE) --no-print-directory mutants
	$(MAKE) --no-print-directory formal
	python3 scripts/assertion_cut/run_assertion_cut.py --root . --report build/reports/assertion.txt
	python3 scripts/assertion_cut/run_if_assertions.py --root . --report build/reports/assertion_if.txt
	python3 scripts/cut_check.py --cut $(CUT) --archive release/$(CUT)

clean:
	rm -rf build


# Local and CI formal checks. Negative controls must reach their named assertion.
.PHONY: formal-tim003
formal-tim003:
	mkdir -p build/formal
	sby -f -d build/formal/tim003_prove formal/tim003_tick_period.sby prove
	sby -f -d build/formal/tim003_cover formal/tim003_tick_period.sby cover
	@if sby -f -d build/formal/tim003_tick_off formal/tim003_tick_off.sby prove; then echo "UNEXPECTED TIM-003 tick_off PASS"; exit 1; fi
	@grep -Eq "Assert failed in tim003_tick_period_top: tim003_tick_period_top.sv:23[.]" build/formal/tim003_tick_off/logfile.txt || { echo "TIM-003 tick_off missed tick assertion"; exit 1; }
	@if sby -f -d build/formal/tim003_load_restart formal/tim003_load_restart.sby prove; then echo "UNEXPECTED TIM-003 load_restart PASS"; exit 1; fi
	@grep -Eq "Assert failed in tim003_tick_period_top: tim003_tick_period_top.sv:22[.]" build/formal/tim003_load_restart/logfile.txt || { echo "TIM-003 load_restart missed count-preservation assertion"; exit 1; }

.PHONY: formal-func007
formal-func007:
	mkdir -p build/formal
	sby -f -d build/formal/func007_prove formal/func007_irq_mask.sby prove
	sby -f -d build/formal/func007_cover formal/func007_irq_mask.sby cover
	@if sby -f -d build/formal/func007_irq_mask formal/func007_irq_mask_plant.sby prove; then echo "UNEXPECTED FUNC-007 irq_mask PASS"; exit 1; fi
	@grep -Eq "Assert failed in func007_irq_mask_top: func007_irq_mask_top.sv:50[.]" build/formal/func007_irq_mask/logfile.txt || { echo "FUNC-007 irq_mask missed IRQ relation assertion"; exit 1; }
	@if sby -f -d build/formal/func007_thr_gt formal/func007_thr_gt_plant.sby prove; then echo "UNEXPECTED FUNC-007 thr_gt PASS"; exit 1; fi
	@grep -Eq "Assert failed in func007_irq_mask_top: func007_irq_mask_top.sv:50[.]" build/formal/func007_thr_gt/logfile.txt || { echo "FUNC-007 thr_gt missed IRQ relation assertion"; exit 1; }

.PHONY: formal-if001 formal-if012 formal-err007 formal-func004 formal-rst001 formal
formal-if001:
	mkdir -p build/formal
	sby -f -d build/formal/if001_ready formal/if001_ready.sby prove
	sby -f -d build/formal/if001_ready_cover formal/if001_ready.sby cover
	bash formal/expect_failure.sh build/formal/if001_ready_plant formal/if001_ready_plant.sby if001_ready_top if001_ready_top.sv 44

formal-if012:
	mkdir -p build/formal
	sby -f -d build/formal/if012_no_side_effect formal/if012_no_side_effect.sby prove
	sby -f -d build/formal/if012_no_side_effect_cover formal/if012_no_side_effect.sby cover
	bash formal/expect_failure.sh build/formal/if012_double_pop formal/if012_no_side_effect_regs_double_pop.sby if012_no_side_effect_top if012_no_side_effect_top.sv 71
	bash formal/expect_failure.sh build/formal/if012_setup_push formal/if012_no_side_effect_regs_setup_push.sby if012_no_side_effect_top if012_no_side_effect_top.sv 69
	bash formal/expect_failure.sh build/formal/if012_idle_ovf formal/if012_no_side_effect_regs_idle_ovf.sby if012_no_side_effect_top if012_no_side_effect_top.sv 72
	bash formal/expect_failure.sh build/formal/if012_setup_ctrl formal/if012_no_side_effect_setup_ctrl.sby if012_no_side_effect_top if012_no_side_effect_top.sv 66

formal-err007:
	mkdir -p build/formal
	sby -f -d build/formal/err007_no_err_side_effect formal/err007_no_err_side_effect.sby prove
	sby -f -d build/formal/err007_no_err_side_effect_cover formal/err007_no_err_side_effect.sby cover
	bash formal/expect_failure.sh build/formal/err007_err_side formal/err007_no_err_side_effect_regs_err_side.sby err007_no_err_side_effect_top err007_no_err_side_effect_top.sv 93
	bash formal/expect_failure.sh build/formal/err007_ovf_nodecode formal/err007_no_err_side_effect_regs_ovf_nodecode.sby err007_no_err_side_effect_top err007_no_err_side_effect_top.sv 93
	bash formal/expect_failure.sh build/formal/err007_thr0 formal/err007_no_err_side_effect_regs_thr0_store.sby err007_no_err_side_effect_top err007_no_err_side_effect_top.sv 87

formal-func004:
	mkdir -p build/formal
	sby -f -d build/formal/func004_baud_load formal/func004_baud_load.sby prove
	sby -f -d build/formal/func004_baud_load_cover formal/func004_baud_load.sby cover
	bash formal/expect_failure.sh build/formal/func004_baud_load_plant formal/func004_baud_load_plant.sby func004_baud_load_top func004_baud_load_top.sv 57
	sby -f -d build/formal/func004_integrated formal/func004_integrated.sby cover

formal-rst001:
	mkdir -p build/formal
	sby -f -d build/formal/rst001_full formal/rst001_full.sby prove
	bash formal/expect_failure.sh build/formal/rst001_ctrl formal/rst001_full_rst_ctrl.sby rst001_full_top rst001_full_top.sv 53
	bash formal/expect_failure.sh build/formal/rst001_inten formal/rst001_full_rst_inten.sby rst001_full_top rst001_full_top.sv 50
	bash formal/expect_failure.sh build/formal/rst001_baud formal/rst001_full_rst_baud.sby rst001_full_top rst001_full_top.sv 54
	bash formal/expect_failure.sh build/formal/rst001_txdone formal/rst001_full_rst_txdone.sby rst001_full_top rst001_full_top.sv 56
	bash formal/expect_failure.sh build/formal/rst001_rxptr formal/rst001_full_rst_rxptr.sby rst001_full_top rst001_full_top.sv 57
	sby -f -d build/formal/rst001_shallow_cover formal/rst001_shallow.sby cover
	sby -f -d build/formal/rst001_traffic_tx formal/rst001_traffic.sby tx
	sby -f -d build/formal/rst001_traffic_rx formal/rst001_traffic.sby rx
	sby -f -d build/formal/rst001_traffic_idle formal/rst001_traffic.sby idle
	sby -f -d build/formal/rst001_boundary_read formal/rst001_boundary.sby read
	sby -f -d build/formal/rst001_boundary_write formal/rst001_boundary.sby write

.PHONY: formal
formal: formal-tim003 formal-func007 formal-if001 formal-if012 formal-err007 formal-func004 formal-rst001
	mkdir -p build/formal
	sby -f -d build/formal/if010_err_idle formal/if010_err_idle.sby prove
	sby -f -d build/formal/if010_err_idle_cover formal/if010_err_idle.sby cover
	@if sby -f -d build/formal/if010_err_idle_plant formal/if010_err_idle_plant.sby prove; then echo "UNEXPECTED IF-010 plant PASS"; exit 1; fi
	@grep -Eq "Assert failed in if010_err_idle_top: if010_err_idle_top.sv:20[.]" build/formal/if010_err_idle_plant/logfile.txt || { echo "IF-010 plant missed its named assertion"; exit 1; }
	sby -f -d build/formal/reset_public_bmc formal/reset_public.sby bmc
	sby -f -d build/formal/reset_public_cover formal/reset_public.sby cover
	sby -f -d build/formal/d090_state formal/d090_state.sby prove
	@for side in tx rx; do \
	  dir=build/formal/d090_force_$$side; \
	  if sby -f -d $$dir formal/d090_force_$$side.sby prove; then exit 1; fi; \
	  grep -q '^FAIL' $$dir/status || exit 1; \
	  case $$side in tx) line=30;; rx) line=31;; esac; \
	  grep -Eq "Assert failed in d090_state_top: d090_state_top.sv:$$line[.]" $$dir/logfile.txt || exit 1; \
	done
