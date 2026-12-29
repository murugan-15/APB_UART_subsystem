#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# Self-test of scripts/inputs_hash.sh, run first by make sim-sweep (rule 18: a reuse decision is trusted only after it is
# seen refusing a reuse on a planted change). In a temporary tree it requires the hash to change when a file the test
# includes (directly or through another include), the test, the Makefile, an rtl file, the seed or the plusargs changes;
# to stay the same for an unrelated tb/common file; and the script to fail loudly on an `include its pattern does not
# match and on an include it cannot find.
# shellcheck disable=SC2016  # the fixture files hold literal backtick include lines: no expansion is wanted
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 1
mkdir -p rtl rdl/gen tb/common tb/tests assertions scripts bin
printf '#!/bin/sh\necho "sigrok-cli 0.7.2"\necho "- libsigrokdecode ${FAKE_LSD:-0.5.3}"\n' > bin/sigrok-cli   # a fake: its decoder library version is set by FAKE_LSD
chmod +x bin/sigrok-cli
export PATH="$tmp/bin:$PATH"
for f in apb_slave_model baud_tolerance tx_decode; do echo "# $f" > "scripts/$f.py"; done
echo "// apb_uart" > tb/tests/tb_apb_uart.sv
echo "module a; endmodule" > rtl/a.sv
echo "package g; endpackage" > rdl/gen/g.sv
echo "// vlt" > tb/common/tb.vlt
printf '%s\n' 'all:' 'sim: ; verilator -Mdir $(SIM_DIR) $(SIM_DIR)/Vtb_$(TEST)' \
  'apb-uart-v1: ; obj=build/apb_uart_v1/run' > Makefile
cat >> Makefile <<'EOF'
# BEGIN REGRESSION ORCHESTRATION
regression:
	@python3 scripts/regression.py
# END REGRESSION ORCHESTRATION
EOF
echo '`include "inc.svh"' > tb/tests/tb_x.sv
echo '`include "inc2.svh"' > tb/common/inc.svh
echo "// inc2" > assertions/inc2.svh
echo "// other" > tb/common/other.svh
echo '`ifdef X `include "inc.svh" `endif' > tb/tests/tb_y.sv
echo '`include "missing.svh"' > tb/tests/tb_z.sv
h() { "$here/inputs_hash.sh" "${1:-x}" verilator 2>/dev/null; }
restore_makefile_fixture() {
  cat > Makefile <<'EOF'
all:
sim: ; verilator -Mdir $(SIM_DIR) $(SIM_DIR)/Vtb_$(TEST)
apb-uart-v1: ; obj=build/apb_uart_v1/run
# BEGIN REGRESSION ORCHESTRATION
regression:
	@python3 scripts/regression.py
# END REGRESSION ORCHESTRATION
EOF
}
n=0; bad=0
check() {   # name, expectation (same|differs), hash taken after the change
  n=$((n + 1))
  local ok=
  if [ "$2" = same ]; then [ "$3" = "$base" ] && ok=1; else [ -n "$3" ] && [ "$3" != "$base" ] && ok=1; fi
  [ -n "$ok" ] || { echo "inputs_hash self-test: $1: expected the hash to be $2: FAIL"; bad=$((bad + 1)); }
}
base=$(h); [ -n "$base" ] || { echo "inputs_hash self-test: the base tree gives no hash: FAIL"; exit 1; }
check "the same tree again" same "$(h)"
sed '/^# END REGRESSION ORCHESTRATION$/d' Makefile > Makefile.new
mv Makefile.new Makefile
n=$((n + 1)); if [ -n "$(h)" ]; then
  echo "inputs_hash self-test: missing regression marker was accepted: FAIL"; bad=$((bad + 1)); fi
restore_makefile_fixture
awk '/^# END REGRESSION ORCHESTRATION$/ { print "# changed orchestration only" } { print }' Makefile > Makefile.new
mv Makefile.new Makefile
check "the regression orchestration block" same "$(h)"
sed -e 's/-Mdir $(SIM_DIR)/-Mdir $(VLT_MDIR)/' \
    -e 's|$(SIM_DIR)/Vtb_$(TEST)|$(VLT_MDIR)/Vtb_$(TEST)|' \
    -e 's|obj=build/apb_uart_v1/run|obj=build/apb_uart_v1/run/verilator-$(VLT_TOOL_ID)|' Makefile > Makefile.new
awk 'NR == 2 { print "# BEGIN VERILATOR CACHE IDENTITY"; print "VLT_MDIR = tool-specific-cache"; print "# END VERILATOR CACHE IDENTITY" } { print }' Makefile.new > Makefile
check "the tool-specific Verilator cache path" same "$(h)"
sed 's/verilator -Mdir/verilator --assert -Mdir/' Makefile > Makefile.new
mv Makefile.new Makefile
check "a Verilator simulation flag change" differs "$(h)"
restore_makefile_fixture
echo "// x" >> tb/common/other.svh;  check "an unrelated tb/common file" same "$(h)"
echo "// x" >> tb/common/inc.svh;    check "a file the test includes" differs "$(h)"; echo '`include "inc2.svh"' > tb/common/inc.svh
echo "// x" >> assertions/inc2.svh;  check "a file included through another include" differs "$(h)"; echo "// inc2" > assertions/inc2.svh
echo "// x" >> tb/tests/tb_x.sv;     check "the test itself" differs "$(h)"; echo '`include "inc.svh"' > tb/tests/tb_x.sv
echo "# x" >> Makefile;              check "the Makefile" differs "$(h)"; restore_makefile_fixture
echo "// x" >> rtl/a.sv;             check "an rtl file" differs "$(h)"; echo "module a; endmodule" > rtl/a.sv
check "the seed" differs "$(SEED=5 h)"
check "the plusargs" differs "$(PLUSARGS=+t h)"
check "the restored tree" same "$(h)"
# apb_uart only (I1-1006): the model's import and the decoder library; another test's hash does not move
base_a=$(h apb_uart); [ -n "$base_a" ] || { echo "inputs_hash self-test: apb_uart gives no hash: FAIL"; exit 1; }
n=$((n + 1)); echo "# x" >> scripts/baud_tolerance.py
[ "$(h apb_uart)" != "$base_a" ] || { echo "inputs_hash self-test: baud_tolerance.py (apb_uart): expected the hash to differ: FAIL"; bad=$((bad + 1)); }
check "baud_tolerance.py for another test" same "$(h)"; echo "# baud_tolerance" > scripts/baud_tolerance.py
n=$((n + 1)); [ "$(FAKE_LSD=0.5.4 h apb_uart)" != "$base_a" ] || { echo "inputs_hash self-test: the libsigrokdecode version (apb_uart): expected the hash to differ: FAIL"; bad=$((bad + 1)); }
check "the libsigrokdecode version for another test" same "$(FAKE_LSD=0.5.4 h)"
n=$((n + 1)); [ "$(h apb_uart)" = "$base_a" ] || { echo "inputs_hash self-test: the restored apb_uart tree: expected the same hash: FAIL"; bad=$((bad + 1)); }
n=$((n + 1)); if "$here/inputs_hash.sh" y verilator > /dev/null 2>&1; then
  echo "inputs_hash self-test: an include its pattern does not match was accepted: FAIL"; bad=$((bad + 1)); fi
n=$((n + 1)); if "$here/inputs_hash.sh" z verilator > /dev/null 2>&1; then
  echo "inputs_hash self-test: an include of a missing file was accepted: FAIL"; bad=$((bad + 1)); fi
echo "inputs_hash self-test: $((n - bad)) of $n planted changes handled as expected"
[ "$bad" -eq 0 ]
