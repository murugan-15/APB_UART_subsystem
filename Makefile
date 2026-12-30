# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
SHELL := /bin/bash
EDA   ?= /opt/eda
# Override for read-only source worktrees. Release cut uses the default build/ layout.
BUILD_DIR ?= build
export BUILD_DIR
export PATH := $(EDA)/bin:$(PATH)
# No bytecode cache: an edit and its undo within one second can leave a stale .pyc that a check then runs (2026-12-02)
export PYTHONDONTWRITEBYTECODE := 1

.PHONY: help toolchain probe probe-accept probe-mac license docs-env check-docs rdl lint sim async-fifo event-cdc cfg-cdc tmo-cdc apb-uart-v1 uvm-apb board-sim board-sim-plant cdc-check mutants cut clean

DOCS_ENV ?= $(CURDIR)/.apb-docs-env
DOCS_PYTHON ?= python3.12

help:
	@echo "make toolchain     build pinned EDA tools into $(EDA) (sudo, est. 40-60 min)"
	@echo "make probe         run the capability probes, diff against baseline"
	@echo "make probe-accept  overwrite the baseline with the latest results"
	@echo "make probe-mac     run the original Mac M0 suite (tb/probes/mac_suite)"
	@echo "make license       check SPDX license headers on every file (reuse lint)"
	@echo "make docs-env      create or verify the pinned Python 3.12 docs-check environment"
	@echo "make check-docs    the project documents agree with each other and with the repository"
	@echo "make rdl           generate the C header and register docs from rdl/uart_regs.rdl"
	@echo "make lint          the three RTL readers (verilator -Wall, slang, svlint): build/reports/lint.txt"
	@echo "make sim TEST=<t> SEED=<n> [SIM=icarus|both] [DEFS=<define>] [MUT=<name>]  one directed test"
	@echo "make async-fifo    focused dual-clock uart_async_fifo test at three clock ratios"
	@echo "make event-cdc     counted event FIFO delivery and explicit-overflow control"
	@echo "make cfg-cdc       four-phase register crossing and last-write-wins check"
	@echo "make tmo-cdc       sticky RX-read timeout restart and queued follow-up check"
	@echo "make apb-uart-v1   integrated APB/UART crossing checks at three unrelated clock ratios/phases"
	@echo "make uvm-apb       UVM APB loopback, error and reset scenarios with named fault controls"
	@echo "make board-sim     focused Basys 3 APB setup/access and loopback self-check"
	@echo "make cdc-check     two-clock netlist domains, required synchronizer stages and raw-crossing must-fail control"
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

# Bootstrap once; later invocations verify the existing environment without reinstalling.
docs-env:
	@APB_DOCS_PYTHON="$(DOCS_PYTHON)" scripts/docs_env.sh "$(abspath $(DOCS_ENV))"

# Decisions, conventions, status, probes and Makefile must agree (scripts/check_docs.py).
check-docs: docs-env
	@APB_PYTHON_ENV="$(abspath $(DOCS_ENV))" scripts/project_make.sh --docs-check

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
COMMIT    = $$(git rev-parse HEAD)$$(test -z "$$(git status --porcelain -- rtl tb assertions scripts Makefile .svlint.toml 2>/dev/null)" || echo -dirty)
# Rule 20: the number of lint waivers in rtl/ may only go down; raising this needs an approved, recorded reason.
# 1: apb_uart.sv, the FIFO levels left unconnected (PINCONNECTEMPTY), planned by D-092 (architecture.md, FIFO interface);
#    approved by the owner 2026-12-07.
LINT_WAIVERS_MAX := 1
SIM_TAG   = $(TEST)$(if $(SHARD),_s$(firstword $(subst /, ,$(SHARD))))$(if $(MUT),_$(MUT))$(if $(DEFS),_$(DEFS))$(if $(filter icarus,$(SIM)),_icarus)
# MUT=<name>: a copy of rtl/ in build/mut/<tag>/ (one per build, so two rows of one mutant run in parallel) with tb/mutants/<name>.patch applied (D-099); rtl/ itself carries no mutant.
SIM_SRCS  = $(if $(MUT),$(patsubst rtl/%,build/mut/$(SIM_TAG)/rtl/%,$(RTL_SRCS)),$(RTL_SRCS))
SIM_DIR   = build/sim/$(SIM_TAG)
# BEGIN VERILATOR CACHE IDENTITY
# Verilator-generated makefiles embed the installation path. Isolate generated C++ caches when the
# executable, version, or VERILATOR_ROOT changes, while preserving the per-test waveform directory.
VLT_TOOL_ID = $(shell { command -v verilator; verilator --version; verilator --getenv VERILATOR_ROOT; } | shasum -a 256 | cut -c1-12)
VLT_MDIR  = $(SIM_DIR)/verilator-$(VLT_TOOL_ID)
# END VERILATOR CACHE IDENTITY
SIM_RPT   = build/reports/sim_$(SIM_TAG).txt
# VL_OPT (cut 3 of 2026-12-08, measured on a cold apb_uart build: 67 s serial at Verilator's default -Os, 9.4 s with
# 4 build jobs at -O0; the run 8 s to 25 s): the testbench C++ is compiled in parallel and unoptimised, since nearly every
# build is cold and most runs are short or stop early. Results do not depend on it.
VL_OPT   ?= --build-jobs 4 -MAKEFLAGS OPT_FAST=-O0 -MAKEFLAGS OPT_SLOW=-O0 -MAKEFLAGS OPT_GLOBAL=-O0
# Testbench builds: -Wall with the testbench-only waivers of tb/common/tb.vlt (conventions rules 7 and 19).
# The three APB top benches instantiate reset-qualified simulation assertions;
# lint separately audits the two known synchronizer diagnostics before this waiver.
VL_TB     = $(VL_OPT) --binary --timing --timescale 1ns/1ps --no-sched-zero-delay --assert $(if $(filter 1,$(WAVE)),--trace-fst) -Wall $(if $(filter apb_uart apb_uart_rx apb_uart_legal,$(TEST)),-Wno-SYNCASYNCNET) $(if $(filter uart_transmitter,$(TEST)),-Wno-UNUSEDSIGNAL) -Itb/common -Iassertions tb/common/tb.vlt
# These named patches retain valid one-line hunks after comment-only source movement; the D-099 stale-context row
# remains strict. Keep the default strict so unrelated patch drift still fails closed.
MUT_PATCH_FUZZ = $(if $(filter regs_clear_wins regs_err_full regs_err_store regs_irq_mask regs_ro_write regs_tmo_empty regs_version_write regs_w1c_dead regs_w1c_zero tx_no_gap tx_pop_any_phase tx_txen_ignored,$(MUT)),--fuzz=1,--fuzz=0)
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
	  for f in $(RTL_SRCS); do m=$$(basename $$f .sv); extra=; \
	    if [ "$$m" = apb_uart ]; then \
	      raw=$$(verilator --lint-only -Wall -Wno-fatal -y rtl --top-module $$m $(PKG_SRCS) $$f 2>&1); \
	      known=$$(printf '%s\n' "$$raw" | grep -c '^%Warning-SYNCASYNCNET: rtl/uart_rst_sync.sv:19:9:' || true); \
	      other=$$(printf '%s\n' "$$raw" | grep '^%Warning-' | grep -v '^%Warning-SYNCASYNCNET: rtl/uart_rst_sync.sv:19:9:' || true); \
	      if [ "$$known" -ne 2 ] || [ -n "$$other" ]; then echo "unexpected apb_uart lint warning: $$other"; rc=1; \
	      else echo "apb_uart: exactly two known reset-synchronizer SYNCASYNCNET diagnostics"; fi; \
	      extra=-Wno-SYNCASYNCNET; \
	    fi; \
	    out=$$(verilator --lint-only -Wall $$extra -y rtl --top-module $$m $(PKG_SRCS) $$f 2>&1); s=$$?; echo "$$out" | grep -E '%(Error|Warning)'; \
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
	  if [ $$rc -eq 0 ]; then echo "# evidence: script REQ-NF-004"; echo "LINT PASS"; else echo "LINT FAIL"; fi; exit $$rc; \
	} 2>&1 | tee build/reports/lint.txt

# Focused primitive check for the v1.0 Gray-pointer FIFO. The same directed
# sequence runs at two depths, two data widths, and write-faster, write-slower,
# and near-equal clocks so wrap and pointer synchronization see different cases.
async-fifo:
	@mkdir -p build/reports build/async_fifo
	@set -o pipefail; { rc=0; \
	  echo "# command: make async-fifo"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; \
	  echo "# tool: $$(verilator --version)"; \
	  for config in 4:8:5:7 16:8:7:5 4:10:5:5; do d=$${config%%:*}; tail=$${config#*:}; bits=$${tail%%:*}; tail=$${tail#*:}; wh=$${tail%%:*}; rh=$${tail##*:}; \
	    obj=build/async_fifo/d$${d}_b$${bits}_w$${wh}_r$${rh}; \
	    echo "# config: DEPTH=$$d WIDTH=$$bits W_HALF=$$wh R_HALF=$$rh"; \
    verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_async_fifo \
	      --Mdir $$obj -GDEPTH=$$d -GWIDTH=$$bits -GW_HALF=$$wh -GR_HALF=$$rh \
	      tb/v1_0/tb_uart_async_fifo.sv rtl/uart_async_fifo.sv || { rc=1; break; }; \
	    $$obj/Vtb_uart_async_fifo || { rc=1; break; }; \
	  done; \
	  if [ $$rc -eq 0 ]; then \
	    mkdir -p build/async_fifo/mutant_src/rtl; cp rtl/uart_async_fifo.sv build/async_fifo/mutant_src/rtl/uart_async_fifo.sv; \
	    patch -s -p1 --fuzz=0 -d build/async_fifo/mutant_src < tb/mutants/async_fifo_corrupt.patch || rc=1; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    obj=build/async_fifo/mutant; \
    verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_async_fifo \
	      --Mdir $$obj -GDEPTH=4 -GWIDTH=8 -GW_HALF=5 -GR_HALF=7 \
	      tb/v1_0/tb_uart_async_fifo.sv build/async_fifo/mutant_src/rtl/uart_async_fifo.sv || rc=1; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    if $$obj/Vtb_uart_async_fifo > build/reports/async_fifo_must_fail.log 2>&1; then \
	      echo "self-test: async_fifo_corrupt.patch passed unexpectedly: FAIL"; rc=1; \
	    elif grep -q "read .* expected" build/reports/async_fifo_must_fail.log; then \
	      echo "self-test: async_fifo_corrupt.patch is caught by the ordered-data check"; \
	    else echo "self-test: async_fifo_corrupt.patch failed for an unrelated reason: FAIL"; rc=1; fi; \
	  fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/async_fifo.txt

# Counted event delivery uses uart_async_fifo plus a source-side sticky overflow
# flag. The plant changes only that flag; the directed test must reject the loss.
event-cdc:
	@mkdir -p build/reports build/event_cdc/mutant_src/rtl
	@set -o pipefail; { rc=0; \
	  echo "# command: make event-cdc"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; \
	  echo "# tool: $$(verilator --version)"; \
	  obj=build/event_cdc/clean; \
  verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_event_cdc \
	    --Mdir $$obj tb/v1_0/tb_uart_event_cdc.sv rtl/uart_event_cdc.sv rtl/uart_async_fifo.sv || rc=1; \
	  if [ $$rc -eq 0 ]; then $$obj/Vtb_uart_event_cdc || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then \
	    cp rtl/uart_event_cdc.sv build/event_cdc/mutant_src/rtl/uart_event_cdc.sv; \
	    patch -s -p1 --fuzz=0 -d build/event_cdc/mutant_src < tb/mutants/event_cdc_overflow.patch || rc=1; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    obj=build/event_cdc/mutant; \
    verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_event_cdc \
	      --Mdir $$obj tb/v1_0/tb_uart_event_cdc.sv \
	      build/event_cdc/mutant_src/rtl/uart_event_cdc.sv rtl/uart_async_fifo.sv || rc=1; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    if $$obj/Vtb_uart_event_cdc > build/reports/event_cdc_must_fail.log 2>&1; then \
	      echo "self-test: event_cdc_overflow.patch passed unexpectedly: FAIL"; rc=1; \
	    elif grep -q "did not flag overflow" build/reports/event_cdc_must_fail.log; then \
	      echo "self-test: event_cdc_overflow.patch is caught by the overflow check"; \
	    else echo "self-test: event_cdc_overflow.patch failed for an unrelated reason: FAIL"; rc=1; fi; \
	  fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/event_cdc.txt

# CTRL/BAUDDIV register mailbox primitive: stable bundled data, four-phase
# request/acknowledge, and latest-value delivery after updates while busy.
cfg-cdc:
	@mkdir -p build/reports build/cfg_cdc/mutant_src/rtl
	@set -o pipefail; { rc=0; echo "# command: make cfg-cdc"; echo "# commit: $(COMMIT)"; \
	  echo "# tool: $$(verilator --version)"; \
  verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_cfg_cdc \
	    --Mdir build/cfg_cdc/clean tb/v1_0/tb_uart_cfg_cdc.sv rtl/uart_cfg_cdc.sv || rc=1; \
	  if [ $$rc -eq 0 ]; then build/cfg_cdc/clean/Vtb_uart_cfg_cdc || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then cp rtl/uart_cfg_cdc.sv build/cfg_cdc/mutant_src/rtl/uart_cfg_cdc.sv; \
	    patch -s -p1 --fuzz=0 -d build/cfg_cdc/mutant_src < tb/mutants/cfg_cdc_corrupt.patch || rc=1; fi; \
  if [ $$rc -eq 0 ]; then verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_cfg_cdc \
	    --Mdir build/cfg_cdc/mutant tb/v1_0/tb_uart_cfg_cdc.sv build/cfg_cdc/mutant_src/rtl/uart_cfg_cdc.sv || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then if build/cfg_cdc/mutant/Vtb_uart_cfg_cdc > build/reports/cfg_cdc_must_fail.log 2>&1; then \
	    echo "self-test: cfg_cdc_corrupt.patch passed unexpectedly: FAIL"; rc=1; \
	    elif grep -q "configuration handshake timed out" build/reports/cfg_cdc_must_fail.log; then \
	    echo "self-test: cfg_cdc_corrupt.patch is caught by the destination-value check"; \
	    else echo "self-test: cfg_cdc_corrupt.patch failed for an unrelated reason: FAIL"; rc=1; fi; fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/cfg_cdc.txt

# Every APB RXDATA read is a distinct async-FIFO token; each UART tick consumes
# at most one token, and a finite-queue overflow is sticky and asserted.
tmo-cdc:
	@mkdir -p build/reports build/tmo_cdc build/tmo_cdc/mutant_src/rtl
	@set -o pipefail; { rc=0; echo "# command: make tmo-cdc"; echo "# commit: $(COMMIT)"; \
	  echo "# tool: $$(verilator --version)"; \
  verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_tmo_restart_cdc \
	    --Mdir build/tmo_cdc/clean tb/v1_0/tb_uart_tmo_restart_cdc.sv rtl/uart_tmo_restart_cdc.sv rtl/uart_async_fifo.sv || rc=1; \
	  if [ $$rc -eq 0 ]; then build/tmo_cdc/clean/Vtb_uart_tmo_restart_cdc || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then cp rtl/uart_tmo_restart_cdc.sv build/tmo_cdc/mutant_src/rtl/uart_tmo_restart_cdc.sv; \
	    patch -s -p1 --fuzz=0 -d build/tmo_cdc/mutant_src < tb/mutants/tmo_cdc_drop_event.patch || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then verilator --binary --timing --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET --top-module tb_uart_tmo_restart_cdc \
	    --Mdir build/tmo_cdc/mutant tb/v1_0/tb_uart_tmo_restart_cdc.sv build/tmo_cdc/mutant_src/rtl/uart_tmo_restart_cdc.sv rtl/uart_async_fifo.sv || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then if build/tmo_cdc/mutant/Vtb_uart_tmo_restart_cdc > build/reports/tmo_cdc_must_fail.log 2>&1; then \
	    echo "self-test: tmo_cdc_drop_event.patch passed unexpectedly: FAIL"; rc=1; \
	    elif grep -q "timeout restart crossing timed out" build/reports/tmo_cdc_must_fail.log; then \
	    echo "self-test: tmo_cdc_drop_event.patch is caught by the restart delivery check"; \
	    else echo "self-test: tmo_cdc_drop_event.patch failed for an unrelated reason: FAIL"; rc=1; fi; fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/tmo_cdc.txt

# Integrated v1.0 path: APB writes, async FIFOs, event delivery, loopback,
# overflow semantics, BAUDDIV apply acknowledgement and reset during traffic.
apb-uart-v1:
	@mkdir -p build/reports build/apb_uart_v1
	@set -o pipefail; { rc=0; echo "# command: make apb-uart-v1"; echo "# commit: $(COMMIT)"; \
	  echo "# tool: $$(verilator --version)"; \
	  for config in 5:7:2 5:3:1 7:8:3; do tail=$${config#*:}; ph=$${config%%:*}; uh=$${tail%%:*}; phase=$${tail##*:}; \
	    obj=build/apb_uart_v1/p$${ph}_u$${uh}_x$${phase}/verilator-$(VLT_TOOL_ID); cov=build/apb_uart_v1/p$${ph}_u$${uh}_x$${phase}/coverage.dat; echo "# config: P_HALF=$$ph U_HALF=$$uh U_PHASE=$$phase"; \
	    mkdir -p $$obj || { rc=1; break; }; \
    verilator --binary --timing --coverage --timescale 1ns/1ps --assert -DFORMAL -Wall -Wno-SYNCASYNCNET -Wno-BLKSEQ -Wno-PROCASSINIT --top-module tb_apb_uart_v1 \
	      --Mdir $$obj -GP_HALF=$$ph -GU_HALF=$$uh -GU_PHASE=$$phase \
	      tb/v1_0/tb_apb_uart_v1.sv $(PKG_SRCS) $(RTL_SRCS) || { rc=1; break; }; \
	    $$obj/Vtb_apb_uart_v1 +verilator+coverage+file+$$cov || { rc=1; break; }; \
	  done; \
	  if [ $$rc -eq 0 ]; then python3 scripts/cdc_coverage_summary.py build/apb_uart_v1/p*_u*_x*/coverage.dat || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then echo "# evidence: sim REQ-NF-002"; fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/apb_uart_v1.txt

# Gate 5/10 source-bound structural CDC review. Every sequential cell must use
# pclk or clk_uart, all approved two-stage chains must survive Yosys, and a raw
# uart_rx bypass must be refused by the same checker.
cdc-check:
	@mkdir -p build/reports build/cdc_check/mutant
	@set -o pipefail; { rc=0; echo "# command: make cdc-check"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tool: $$(yosys -V)"; \
	  python3 scripts/cdc_check.py || rc=1; \
	  if [ $$rc -eq 0 ]; then cp -r rtl build/cdc_check/mutant/; \
	    patch -s -p1 --fuzz=0 -d build/cdc_check/mutant < tb/mutants/cdc_raw.patch || rc=1; fi; \
	  if [ $$rc -eq 0 ]; then o=$$(python3 scripts/cdc_check.py --rtl build/cdc_check/mutant/rtl 2>&1); \
	    if grep -q "u_rx_pin_sync must retain two uart_sync2.sv flops" <<< "$$o"; then \
	      echo "self-test: cdc_raw.patch is caught by the missing synchronizer-stage check"; \
	    else echo "self-test: cdc_raw.patch was not caught for its own cause: FAIL"; echo "$$o"; rc=1; fi; fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee build/reports/cdc_check.txt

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

# Tier 1 resources (D-072, OI-14, D-117): Yosys synth_xilinx (xc7) on apb_uart at DEPTH 16 and 256. The current
# v1.0 budget is in scripts/synth_limits_v1.json. Set SYNTH_LIMITS=scripts/synth_limits.json to reproduce the
# historical v0.1 limits; the source-bound FIFO-in-flops plant must be refused in either run.
# The verdict is PASS only with the limits file; without it the report ends LIMITS_NOT_SET (exit 1).
SYNTH_LIMITS ?= scripts/synth_limits_v1.json
synth:
	@mkdir -p build/reports build/mut
	@set -o pipefail; { rc=0; \
	  echo "# command: make synth SYNTH_LIMITS=$(SYNTH_LIMITS)"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(yosys -V)"; \
	  echo "# inputs: $$(cat rdl/gen/uart_regs_pkg.sv rtl/*.sv scripts/synth_check.py $(SYNTH_LIMITS) 2>/dev/null | sha256sum | cut -c1-16) (sha256 of the package, rtl/*.sv, synth_check.py, selected limits)"; \
	  echo "# flow: read_verilog -sv; chparam -set DEPTH <d> apb_uart; synth_xilinx -top apb_uart -family xc7 -flatten; netlists and statistics in build/synth/"; \
	  python3 scripts/synth_check.py --limits $(SYNTH_LIMITS) > build/synth.out 2>&1; r=$$?; cat build/synth.out; [ $$r -eq 0 ] || rc=1; \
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
	  patch -s -p1 $(MUT_PATCH_FUZZ) --no-backup-if-mismatch -d build/mut/$(SIM_TAG) < tb/mutants/$(MUT).patch)
ifeq ($(SIM),icarus)
	@iverilog -g2012 -Itb/common $(if $(DEFS),-D$(DEFS)) -s tb_$(TEST) -o $(SIM_DIR)/sim.vvp $(PKG_SRCS) tb/tests/tb_$(TEST).sv \
	  $(SIM_SRCS) > $(SIM_DIR)/build.log 2>&1 || { cat $(SIM_DIR)/build.log; exit 1; }
	@rm -f $(SIM_RPT).inputs; { echo "# command: make sim TEST=$(TEST) SEED=$(SEED) SIM=icarus DEFS=$(DEFS) MUT=$(MUT)$(if $(SHARD), SHARD=$(SHARD))$(if $(PLUSARGS), PLUSARGS=$(PLUSARGS))"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(iverilog -V 2>&1 | head -1)"; \
	  if [ "$(TEST)" = apb_uart ]; then echo "# decoder: $$(sigrok-cli --version | head -1); $$(sigrok-cli --version | grep -m1 libsigrokdecode)"; fi; } >$(SIM_RPT); \
	  rm -f $(SIM_DIR)/tx_D*; vvp -n $(SIM_DIR)/sim.vvp +seed=$(SEED) $(WAVE_ARG) $(DEC_ARG) $(SHARD_ARG) $(PLUSARGS) -fst >> $(SIM_RPT) 2>&1; rc=$$?; \
	  if [ "$(TEST)" = apb_uart ]; then python3 scripts/tx_decode.py $(SIM_DIR) $(TX_DEPTHS) >> $(SIM_RPT) 2>&1 || { [ $$rc -ne 0 ] || rc=1; }; fi; $(VERDICT)
else
	@verilator $(VL_TB) $(if $(DEFS),-D$(DEFS)) --top-module tb_$(TEST) -Mdir $(VLT_MDIR) $(PKG_SRCS) tb/tests/tb_$(TEST).sv \
	  $(SIM_SRCS) > $(SIM_DIR)/build.log 2>&1 || { grep -E -A4 '%(Error|Warning)' $(SIM_DIR)/build.log; exit 1; }
	@rm -f $(SIM_RPT).inputs; { echo "# command: make sim TEST=$(TEST) SEED=$(SEED) DEFS=$(DEFS) MUT=$(MUT)$(if $(SHARD), SHARD=$(SHARD))$(if $(PLUSARGS), PLUSARGS=$(PLUSARGS))"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(verilator --version)"; \
	  if [ "$(TEST)" = apb_uart ]; then echo "# decoder: $$(sigrok-cli --version | head -1); $$(sigrok-cli --version | grep -m1 libsigrokdecode)"; fi; } >$(SIM_RPT); \
	  rm -f $(SIM_DIR)/tx_D*; $(VLT_MDIR)/Vtb_$(TEST) +seed=$(SEED) $(WAVE_ARG) $(DEC_ARG) $(SHARD_ARG) $(PLUSARGS) >> $(SIM_RPT) 2>&1; rc=$$?; \
	  if [ "$(TEST)" = apb_uart ]; then python3 scripts/tx_decode.py $(SIM_DIR) $(TX_DEPTHS) >> $(SIM_RPT) 2>&1 || { [ $$rc -ne 0 ] || rc=1; }; fi; $(VERDICT)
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
mutants:
	@mkdir -p build/reports build/mutrows && rm -f build/mutrows/*.txt
	@set -o pipefail; { rc=0; echo "# command: make mutants M=$(M) SEED=$(SEED) JOBS=$(JOBS) REUSE=$(REUSE)"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(verilator --version)"; \
	  printf '%-19s %-14s %-14s %-12s %-12s %s\n' mutant plant test row expect result; \
	  grep -v -E '^[[:space:]]*(#|$$)' tb/mutants/mutants.txt | awk -v m='$(M)' 'm == "" || index("," m ",", "," $$1 ",") { print NR, $$0 }' | \
	    SEED=$(SEED) REUSE=$(REUSE) MAKE=$(MAKE) xargs -P $(JOBS) -L 1 sh -c 'n=$$0; scripts/mutant_row.sh "$$@" > build/mutrows/$$(printf %05d $$n).txt' \
	    || rc=1; \
	  cat build/mutrows/*.txt; \
	  if [ $$rc -eq 0 ]; then echo "MUTANTS PASS (every outcome as expected)"; else echo "MUTANTS FAIL"; fi; exit $$rc; \
	} 2>&1 | tee build/reports/mutants.txt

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
	$(MAKE) --no-print-directory cdc-check
	$(MAKE) --no-print-directory synth
	$(MAKE) --no-print-directory async-fifo
	$(MAKE) --no-print-directory event-cdc
	$(MAKE) --no-print-directory cfg-cdc
	$(MAKE) --no-print-directory tmo-cdc
	$(MAKE) --no-print-directory apb-uart-v1
	$(MAKE) --no-print-directory uvm-apb
	for t in $(patsubst tb/tests/tb_%.sv,%,$(wildcard tb/tests/tb_*.sv)); do \
	  $(MAKE) --no-print-directory sim TEST=$$t SEED=$(SEED) SIM=both || exit 1; done
	$(MAKE) --no-print-directory mutants
	python3 scripts/assertion_subset_report.py
	python3 scripts/cut_check.py --cut $(CUT) --archive release/$(CUT)

# D-012 UVM 2020 integration smoke. UVM_NO_MALLOC uses the kit's stdlib.h path
# instead of its Linux-only malloc.h, so the same DPI source builds on macOS.
# The clean run checks an ordered three-byte
# loopback via a passive APB monitor and scoreboard; the planted corruption must be reported.
UVM_HOME ?= $(EDA)/share/uvm-verilator

# BEGIN REGRESSION ORCHESTRATION
REGRESSION_ARGS ?=
.PHONY: regression regression-coverage-sim
regression:
	@python3 scripts/regression.py $(REGRESSION_ARGS)

# Private helper used by scripts/regression.py. Keep it separate from the
# canonical sim recipe; coverage runs have isolated build/report paths.
regression-coverage-sim:
	@test -n "$(COVERAGE_FILE)" || { echo "COVERAGE_FILE is required"; exit 2; }
	@mkdir -p $(dir $(COVERAGE_FILE))
	@$(MAKE) --no-print-directory sim TEST="$(TEST)" SIM=verilator SEED="$(SEED)" WAVE=0 \
	  VL_TB="$(VL_TB) --coverage" \
	  PLUSARGS="+verilator+coverage+file+$(COVERAGE_FILE)" \
	  SIM_DIR="$(SIM_DIR)" SIM_RPT="$(SIM_RPT)"
# END REGRESSION ORCHESTRATION
.PHONY: uvm-apb fifo-formal
uvm-apb:
	@mkdir -p $(BUILD_DIR)/uvm_apb $(BUILD_DIR)/reports
	@set -o pipefail; { rc=0; \
	  echo "# command: make uvm-apb"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; \
	  echo "# tools: $$(verilator --version 2>&1 | head -1); UVM=$$(cat $(UVM_HOME)/VERSION 2>/dev/null || echo missing)"; \
	  if [ ! -f "$(UVM_HOME)/src/uvm_pkg.sv" ] || [ ! -f "$(UVM_HOME)/src/dpi/uvm_dpi.cc" ]; then \
	    echo "FAIL: UVM_HOME $(UVM_HOME) lacks uvm-verilator sources"; rc=1; \
	  else \
	    verilator --binary --timing --vpi --assert -Wall -Wno-SYNCASYNCNET --timescale 1ns/1ps -j 2 \
	      -CFLAGS -DUVM_NO_MALLOC \
	      --Mdir $(BUILD_DIR)/uvm_apb/obj --top-module tb_apb_uart_uvm tb/v1_0/uvm.vlt \
	      +incdir+$(UVM_HOME)/src rdl/gen/uart_regs_pkg.sv $(UVM_HOME)/src/uvm_pkg.sv \
	      $(UVM_HOME)/src/dpi/uvm_dpi.cc rtl/*.sv tb/v1_0/apb_uart_uvm_if.sv tb/v1_0/tb_apb_uart_uvm.sv \
	      > $(BUILD_DIR)/uvm_apb/build.log 2>&1 || { cat $(BUILD_DIR)/uvm_apb/build.log; rc=1; }; \
	  fi; \
	  if [ $$rc -eq 0 ]; then $(BUILD_DIR)/uvm_apb/obj/Vtb_apb_uart_uvm > $(BUILD_DIR)/uvm_apb/clean.log 2>&1 || rc=1; fi; \
	  if [ $$rc -eq 0 ] && grep -q 'LOOPBACK_SEQUENCE_COMPLETE' $(BUILD_DIR)/uvm_apb/clean.log && \
	      grep -Eq '^UVM_WARNING : +0$$' $(BUILD_DIR)/uvm_apb/clean.log && \
	      grep -Eq '^UVM_ERROR : +0$$' $(BUILD_DIR)/uvm_apb/clean.log && \
	      grep -Eq '^UVM_FATAL : +0$$' $(BUILD_DIR)/uvm_apb/clean.log; then \
	    echo "UVM clean run: PASS (ordered loopback, zero UVM warnings/errors/fatals)"; \
	  else echo "FAIL: clean UVM report or functional completion missing"; [ -f $(BUILD_DIR)/uvm_apb/clean.log ] && cat $(BUILD_DIR)/uvm_apb/clean.log; rc=1; fi; \
	  if [ $$rc -eq 0 ]; then \
	    if $(BUILD_DIR)/uvm_apb/obj/Vtb_apb_uart_uvm +UVM_SCOREBOARD_PLANT > $(BUILD_DIR)/uvm_apb/plant.log 2>&1 && \
	       grep -q 'SCOREBOARD.*RXDATA expected' $(BUILD_DIR)/uvm_apb/plant.log && \
	       grep -Eq '^UVM_ERROR : +[1-9][0-9]*$$' $(BUILD_DIR)/uvm_apb/plant.log; then \
	      echo "self-test: UVM_SCOREBOARD_PLANT is detected by the ordered RX scoreboard"; \
	    else echo "FAIL: UVM scoreboard plant was not caught for its intended cause"; cat $(BUILD_DIR)/uvm_apb/plant.log; rc=1; fi; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    $(BUILD_DIR)/uvm_apb/obj/Vtb_apb_uart_uvm +UVM_ERROR_SCENARIO > $(BUILD_DIR)/uvm_apb/error.log 2>&1 || rc=1; \
	    if [ $$rc -eq 0 ] && grep -q 'ERROR_SEQUENCE_COMPLETE' $(BUILD_DIR)/uvm_apb/error.log && \
	       grep -Eq '^UVM_WARNING : +0$$' $(BUILD_DIR)/uvm_apb/error.log && \
	       grep -Eq '^UVM_ERROR : +0$$' $(BUILD_DIR)/uvm_apb/error.log && \
	       grep -Eq '^UVM_FATAL : +0$$' $(BUILD_DIR)/uvm_apb/error.log; then \
	      echo "UVM error scenario: PASS (invalid transfers, zero data, no store)"; \
	    else echo "FAIL: UVM error scenario"; cat $(BUILD_DIR)/uvm_apb/error.log; rc=1; fi; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    if $(BUILD_DIR)/uvm_apb/obj/Vtb_apb_uart_uvm +UVM_ERROR_SCENARIO +UVM_ERROR_RESPONSE_PLANT > $(BUILD_DIR)/uvm_apb/error_plant.log 2>&1 && \
	       grep -q 'APB_ERROR.*011 expected PSLVERR=1 got 0' $(BUILD_DIR)/uvm_apb/error_plant.log && \
	       grep -Eq '^UVM_ERROR : +[1-9][0-9]*$$' $(BUILD_DIR)/uvm_apb/error_plant.log; then \
	      echo "self-test: UVM_ERROR_RESPONSE_PLANT detected at misaligned read"; \
	    else echo "FAIL: UVM error response plant"; cat $(BUILD_DIR)/uvm_apb/error_plant.log; rc=1; fi; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    $(BUILD_DIR)/uvm_apb/obj/Vtb_apb_uart_uvm +UVM_RESET_SCENARIO > $(BUILD_DIR)/uvm_apb/reset.log 2>&1 || rc=1; \
	    if [ $$rc -eq 0 ] && grep -q 'RESET_SEQUENCE_COMPLETE' $(BUILD_DIR)/uvm_apb/reset.log && \
	       grep -Eq '^UVM_WARNING : +0$$' $(BUILD_DIR)/uvm_apb/reset.log && \
	       grep -Eq '^UVM_ERROR : +0$$' $(BUILD_DIR)/uvm_apb/reset.log && \
	       grep -Eq '^UVM_FATAL : +0$$' $(BUILD_DIR)/uvm_apb/reset.log; then \
	      echo "UVM reset scenario: PASS (active reset, pins, registers and FIFO)"; \
	    else echo "FAIL: UVM reset scenario"; cat $(BUILD_DIR)/uvm_apb/reset.log; rc=1; fi; \
	  fi; \
	  if [ $$rc -eq 0 ]; then \
	    if $(BUILD_DIR)/uvm_apb/obj/Vtb_apb_uart_uvm +UVM_RESET_SCENARIO +UVM_RESET_READ_PLANT > $(BUILD_DIR)/uvm_apb/reset_plant.log 2>&1 && \
	       grep -q 'RESET_SCENARIO.*00c reset value' $(BUILD_DIR)/uvm_apb/reset_plant.log && \
	       grep -Eq '^UVM_ERROR : +[1-9][0-9]*$$' $(BUILD_DIR)/uvm_apb/reset_plant.log; then \
	      echo "self-test: UVM_RESET_READ_PLANT detected at CTRL reset read"; \
	    else echo "FAIL: UVM reset read plant"; cat $(BUILD_DIR)/uvm_apb/reset_plant.log; rc=1; fi; \
	  fi; \
	  echo "# exit code $$rc; verdict $$([ $$rc -eq 0 ] && echo PASS || echo FAIL)"; exit $$rc; \
	} 2>&1 | tee $(BUILD_DIR)/reports/uvm_apb.txt

board-sim:
	@mkdir -p $(BUILD_DIR)/board
	@verilator --binary --timing --assert -Wall -Wno-fatal --top-module tb_basys3_uart \
	  --Mdir $(BUILD_DIR)/board/obj rdl/gen/uart_regs_pkg.sv rtl/*.sv rtl/board/basys3_uart.sv tb/board/tb_basys3_uart.sv \
	  > $(BUILD_DIR)/board/build.log 2>&1
	@$(BUILD_DIR)/board/obj/Vtb_basys3_uart > $(BUILD_DIR)/board/run.log 2>&1
	@grep -q BOARD_PASS $(BUILD_DIR)/board/run.log
	@cat $(BUILD_DIR)/board/run.log

board-sim-plant: board-sim
	@! $(BUILD_DIR)/board/obj/Vtb_basys3_uart +BOARD_ECHO_PLANT > $(BUILD_DIR)/board/plant.log 2>&1
	@grep -q BOARD_FAIL $(BUILD_DIR)/board/plant.log
	@cat $(BUILD_DIR)/board/plant.log


# Digital FIFO ordering proof with explicit global-step clock assumptions.
.PHONY: fifo-formal apb-formal v1-formal
fifo-formal:
	@python3 scripts/run_fifo_formal.py

# Requirement-level APB register checks on the pinned guest toolchain.
apb-formal:
	@COMMIT='$(COMMIT)' python3 scripts/run_apb_formal.py

# Exact-source component suite mapped to the remaining v1.0 formal rows.
v1-formal:
	@COMMIT='$(COMMIT)' python3 scripts/run_v1_formal.py

clean:
	rm -rf build
