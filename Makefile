# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
SHELL := /bin/bash
EDA   ?= /opt/eda
export PATH := $(EDA)/bin:$(PATH)

.PHONY: help toolchain probe probe-accept probe-mac license check-docs rdl lint sim mutants clean

help:
	@echo "make toolchain     build pinned EDA tools into $(EDA) (sudo, est. 40-60 min)"
	@echo "make probe         run the capability probes, diff against baseline"
	@echo "make probe-accept  overwrite the baseline with the latest results"
	@echo "make probe-mac     run the original Mac M0 suite (tb/probes/mac_suite)"
	@echo "make license       check SPDX license headers on every file (reuse lint)"
	@echo "make check-docs    the project documents agree with each other and with the repository"
	@echo "make rdl           generate the C header and register docs from rdl/uart_regs.rdl"
	@echo "make lint          the three RTL readers (verilator -Wall, slang, svlint): build/reports/lint.txt"
	@echo "make sim TEST=<t> SEED=<n> [SIM=icarus] [DEFS=<define>]  one directed test, waveform in build/sim/"
	@echo "make mutants [M=<name>]  each named mutant of tb/mutants/mutants.txt must fail its test"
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

# Generated files from the register map (D-007, D-071); check-docs refuses a stale one.
rdl:
	python3 scripts/rdl_gen.py

# ---- RTL lint, directed simulation, named mutants (Gate 5, milestone M1) ----------------------------------------
RTL_SRCS := $(sort $(wildcard rtl/*.sv))
TEST     ?=
SEED     ?= 1
SIM      ?= verilator
DEFS     ?=
M        ?=
COMMIT    = $$(git rev-parse --short HEAD)$$(git diff --quiet HEAD -- rtl tb Makefile .svlint.toml 2>/dev/null || echo -dirty)
SIM_TAG   = $(TEST)$(if $(DEFS),_$(DEFS))$(if $(filter icarus,$(SIM)),_icarus)
SIM_DIR   = build/sim/$(SIM_TAG)
SIM_RPT   = build/reports/sim_$(SIM_TAG).txt
# Testbench builds: -Wall with the testbench-only waivers of tb/common/tb.vlt (conventions rules 7 and 19).
VL_TB     = --binary --timing --no-sched-zero-delay --assert --trace-fst -Wall -Itb/common tb/common/tb.vlt
# A mutant build (DEFS=MUT_*) bypasses a flop, which is then unread: that one warning is waived for mutant builds only.
VL_MUT    = $(if $(filter MUT_%,$(DEFS)),-Wno-UNUSEDSIGNAL)
# Rule 8: exit code 0 AND a PASS line AND no FAIL line (on Icarus also no ERROR, whose assertions exit 0).
VERDICT   = if [ $$rc -eq 0 ] && grep -q '^PASS' $(SIM_RPT) && ! grep -q -E '$(if $(filter icarus,$(SIM)),^FAIL|ERROR,^FAIL)' $(SIM_RPT); \
	    then v=PASS; else v=FAIL; fi; echo "\# exit code $$rc; verdict $$v" >> $(SIM_RPT); \
	    grep -E '^(SEED|COVER|PASS|FAIL)' $(SIM_RPT) | head -40; echo "$(SIM_TAG): $$v, $(SIM_RPT)"; [ $$v = PASS ]

# Rule 16: three readers on every rtl/ file; rule 20: the waiver count is printed; rule 22: the report is stamped.
lint:
	@mkdir -p build/reports
	@set -o pipefail; { rc=0; \
	  echo "# command: make lint"; echo "# commit: $(COMMIT)"; echo "# date: $$(date -u +%FT%TZ)"; \
	  echo "# tools: $$(verilator --version); slang (pyslang) $$(python3 -c 'import pyslang; print(pyslang.__version__)'); $$(svlint --version)"; \
	  for f in $(RTL_SRCS); do m=$$(basename $$f .sv); \
	    out=$$(verilator --lint-only -Wall -y rtl --top-module $$m $$f 2>&1); s=$$?; echo "$$out" | grep -E '%(Error|Warning)'; \
	    if [ $$s -eq 0 ] && ! echo "$$out" | grep -q '%Warning'; then echo "verilator -Wall $$m: 0 warnings"; \
	    else echo "verilator -Wall $$m: FAIL"; rc=1; fi; \
	  done; \
	  out=$$(python3 scripts/slang_check.py $(RTL_SRCS) 2>&1); s=$$?; echo "$$out" | grep -E 'error|warning'; \
	  if [ $$s -eq 0 ] && ! echo "$$out" | grep -q 'warning:'; then echo "slang: 0 errors, 0 warnings"; else echo "slang: FAIL"; rc=1; fi; \
	  if svlint -c .svlint.toml $(RTL_SRCS); then echo "svlint (.svlint.toml): 0 failures"; else echo "svlint: FAIL"; rc=1; fi; \
	  echo "waivers in rtl/: $$(cat $(RTL_SRCS) | grep -c -E 'lint_off|slang |svlint off' || true)"; \
	  t=tb/mutants/lint_twin.sv; n=0; \
	  verilator --lint-only -Wall $$t > /dev/null 2>&1 || n=$$((n+1)); \
	  python3 scripts/slang_check.py $$t > /dev/null 2>&1 || n=$$((n+1)); \
	  svlint -c .svlint.toml $$t > /dev/null 2>&1 || n=$$((n+1)); \
	  echo "self-test: $$n of 3 readers reject the planted file $$t"; [ $$n -eq 3 ] || rc=1; \
	  if [ $$rc -eq 0 ]; then echo "LINT PASS"; else echo "LINT FAIL"; fi; exit $$rc; \
	} 2>&1 | tee build/reports/lint.txt

# One directed test, one seed, an FST waveform in build/sim/<test>/wave.fst; report build/reports/sim_<test>.txt.
sim:
	@test -n "$(TEST)" || { echo "usage: make sim TEST=<name> SEED=<n> [SIM=icarus] [DEFS=<define>]"; exit 2; }
	@test -f tb/tests/tb_$(TEST).sv || { echo "no test tb/tests/tb_$(TEST).sv"; exit 2; }
	@mkdir -p $(SIM_DIR) build/reports
ifeq ($(SIM),icarus)
	@iverilog -g2012 -Itb/common $(if $(DEFS),-D$(DEFS)) -s tb_$(TEST) -o $(SIM_DIR)/sim.vvp tb/tests/tb_$(TEST).sv \
	  $(RTL_SRCS) > $(SIM_DIR)/build.log 2>&1 || { cat $(SIM_DIR)/build.log; exit 1; }
	@{ echo "# command: make sim TEST=$(TEST) SEED=$(SEED) SIM=icarus DEFS=$(DEFS)"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(iverilog -V 2>&1 | head -1)"; } > $(SIM_RPT); \
	  vvp -n $(SIM_DIR)/sim.vvp +seed=$(SEED) +wave=$(SIM_DIR)/wave.fst -fst >> $(SIM_RPT) 2>&1; rc=$$?; $(VERDICT)
else
	@verilator $(VL_TB) $(VL_MUT) $(if $(DEFS),-D$(DEFS)) --top-module tb_$(TEST) -Mdir $(SIM_DIR) tb/tests/tb_$(TEST).sv \
	  $(RTL_SRCS) > $(SIM_DIR)/build.log 2>&1 || { grep -E -A4 '%(Error|Warning)' $(SIM_DIR)/build.log; exit 1; }
	@{ echo "# command: make sim TEST=$(TEST) SEED=$(SEED) DEFS=$(DEFS)"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(verilator --version)"; } > $(SIM_RPT); \
	  $(SIM_DIR)/Vtb_$(TEST) +seed=$(SEED) +wave=$(SIM_DIR)/wave.fst >> $(SIM_RPT) 2>&1; rc=$$?; $(VERDICT)
endif

# Rule 21 and D-095: each named mutant of tb/mutants/mutants.txt (name, define, test, row) must fail its test.
mutants:
	@mkdir -p build/reports
	@set -o pipefail; { rc=0; echo "# command: make mutants M=$(M) SEED=$(SEED)"; echo "# commit: $(COMMIT)"; \
	  echo "# date: $$(date -u +%FT%TZ)"; echo "# tools: $$(verilator --version)"; \
	  printf '%-16s %-20s %-14s %-12s %s\n' mutant define test row result; \
	  while read -r name def test row; do \
	    case "$$name" in ''|'#'*) continue;; esac; \
	    if [ -n "$(M)" ] && [ "$$name" != "$(M)" ]; then continue; fi; \
	    rpt=build/reports/sim_$${test}_$$def.txt; rm -f $$rpt; \
	    if $(MAKE) --no-print-directory sim TEST=$$test SEED=$(SEED) DEFS=$$def > /dev/null 2>&1; then r=MISSED; rc=1; \
	    elif grep -q 'verdict FAIL' $$rpt 2>/dev/null && grep -q '^FAIL' $$rpt; then r=caught; \
	    else r="NOT-RUN(build)"; rc=1; fi; \
	    printf '%-16s %-20s %-14s %-12s %s\n' $$name $$def $$test $$row $$r; \
	  done < tb/mutants/mutants.txt; \
	  if [ $$rc -eq 0 ]; then echo "MUTANTS PASS (every mutant caught)"; else echo "MUTANTS FAIL"; fi; exit $$rc; \
	} 2>&1 | tee build/reports/mutants.txt

clean:
	rm -rf build
