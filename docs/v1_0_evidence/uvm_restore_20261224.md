# UVM dependency restoration and guest handoff — 24 Dec 2026

## Pin and repair

- Required dependency: CHIPS Alliance `uvm-verilator`, exact tag `uvm-2020-3.2` from `scripts/install_toolchain.sh:84,206-210` and D-012.
- Required compiler repair: Makefile target `uvm-apb` passes `-CFLAGS -DUVM_NO_MALLOC` (commit `25167ac`); this is the smallest macOS portability fix and does not alter UART RTL or scenarios.
- No alternate UVM version was selected.

## Restoration attempt

The exact bootstrap operation was attempted once:

`git clone --depth 1 --branch uvm-2020-3.2 https://github.com/chipsalliance/uvm-verilator /private/tmp/apb-uart-uvm-2020-3.2`

It failed before checkout with `Could not resolve host: github.com`. This is an infrastructure/network failure, not a dependency identity mismatch and not a DUT verdict. The previously referenced OrbStack kit is also absent, so no native compile was started.

## Owner Terminal guest command

On the already-working owner guest wrapper, with the pinned `/opt/eda` installation present, run from this candidate checkout:

`gmake UVM_HOME=/opt/eda/share/uvm-verilator COMMIT=$(git rev-parse HEAD) uvm-apb`

Before execution, record:

`git rev-parse HEAD; git status --short; git -C /opt/eda/share/uvm-verilator rev-parse HEAD; cat /opt/eda/share/uvm-verilator/VERSION; verilator --version`

The Makefile itself records the actual Verilator command and `-CFLAGS -DUVM_NO_MALLOC`. Preserve `build/reports/uvm_apb.txt` and `build/uvm_apb/{build,clean,plant,error,error_plant,reset,reset_plant}.log`. Each clean scenario and plant has an independent expected outcome; a guest transport failure must be reported separately from any DUT failure.
