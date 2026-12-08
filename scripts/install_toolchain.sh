#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# Rebuild the pinned open-source EDA toolchain from source (D-004, D-013).
#
# Why from source: release tarballs (OSS CAD Suite) are GitHub release assets,
# which the cloud session proxy blocks; anonymous `git clone` of public repos
# works. Ubuntu 24.04 apt versions are too old (Verilator 5.020, Yosys 0.33).
#
# Usage: sudo [SKIP_OPENXC7=1] scripts/install_toolchain.sh [PREFIX]   (default /opt/eda)
# SKIP_OPENXC7=1 (CI, D-111): openXC7 (Tier 2, D-035; needed from Gate 10) is not built or checked; every other
# step is unchanged. Without it (the default) the installer builds everything, as before.
# Then:  export PATH=/opt/eda/bin:$PATH
# Takes an estimated 40-60 min on 4 cores the first time (not timed end to end). Logs land in $BUILD/<tool>.log.
# A tool already installed at its pinned version is skipped (the Python tools are always
# reinstalled from requirements-tools.txt, which pip skips when the pins match), so the script can
# be re-run after a version bump or to add the tools of D-013.
set -euo pipefail

PREFIX=${1:-/opt/eda}
BUILD=${BUILD:-/var/tmp/eda-build}
JOBS=${JOBS:-$(nproc)}

# Pinned versions -- keep in sync with conventions.md section 1.
VERILATOR_TAG=v5.050
IVERILOG_TAG=v13_0
YOSYS_TAG=v0.69
SBY_TAG=v0.69
YICES_TAG=yices-2.7.0
Z3_VERSION=5.1.0.0
# D-013: mutation cover, equivalence, UVM library, style lint. Python tools are
# pinned in requirements-tools.txt; lcov, sigrok-cli and gawk come from apt.
MCY_TAG=v0.69
EQY_TAG=v0.69
UVM_TAG=uvm-2020-3.2
SVLINT_VERSION=0.9.5
# D-035, Tier 2 open flow: openXC7 (nextpnr-xilinx, Project X-Ray). nextpnr-xilinx's submodules pin
# prjxray-db a90f27c1caefee5276f47440f4c730b50519a86f and nextpnr-xilinx-meta a4af910cac907f2cbd3a545f26f8e26573e860de.
NEXTPNR_XILINX_SHA=bc9b234634cf80756b04ad4ea5f8e7a83293c425   # openXC7/nextpnr-xilinx
PRJXRAY_SHA=c9f02d8576042325425824647ab5555b1bc77833          # f4pga/prjxray (cloned --recursive)
OPENXC7_PART=xc7a35tcpg236-1

mkdir -p "$BUILD" "$PREFIX"
export PATH="$PREFIX/bin:$PATH"

deps() {
  # Fresh containers ship with empty package lists.
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    build-essential autoconf automake flex bison help2man perl python3 \
    python3-pip python3-click cmake libfl-dev zlib1g-dev ccache gperf libgmp-dev \
    libreadline-dev tcl-dev libffi-dev pkg-config graphviz clang lld git \
    gawk lcov sigrok-cli shellcheck liblz4-dev xxd \
    libboost-dev libboost-filesystem-dev libboost-program-options-dev libboost-iostreams-dev \
    libboost-thread-dev libboost-system-dev libboost-python-dev libeigen3-dev python3-venv
  command -v cargo >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq cargo
}

# has <command> <version-flag> <text>: true when the installed tool reports <text>.
# The output is captured first: `cmd | grep -q` would SIGPIPE under pipefail.
has() {
  local out
  command -v "$1" >/dev/null 2>&1 || return 1
  out=$("$1" "$2" 2>&1) || true
  case $out in *"$3"*) return 0 ;; *) return 1 ;; esac
}

fetch() {  # fetch <url> <tag> <dir>
  rm -rf "${BUILD:?}/${3:?}"
  git clone -q --depth 1 --branch "$2" "$1" "$BUILD/$3"
}

fetch_sha() {  # fetch_sha <url> <sha> <dir>
  rm -rf "${BUILD:?}/${3:?}"
  git clone -q --recursive "$1" "$BUILD/$3" && git -C "$BUILD/$3" checkout -q "$2" \
    && git -C "$BUILD/$3" submodule update --init --recursive -q
}

build_verilator() {
  fetch https://github.com/verilator/verilator "$VERILATOR_TAG" verilator
  cd "$BUILD/verilator" && autoconf && ./configure --prefix="$PREFIX" \
    && make -j"$JOBS" && make install
}

build_iverilog() {
  fetch https://github.com/steveicarus/iverilog "$IVERILOG_TAG" iverilog
  cd "$BUILD/iverilog" && sh autoconf.sh && ./configure --prefix="$PREFIX" \
    && make -j"$JOBS" && make install
}

build_yosys() {
  fetch https://github.com/YosysHQ/yosys "$YOSYS_TAG" yosys
  # Yosys moved to CMake (>= 3.28; Ubuntu 24.04 ships 3.28).
  cd "$BUILD/yosys" && git submodule update --init --depth 1 \
    && cmake -B build . -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    && cmake --build build -j"$JOBS" && cmake --install build
}

build_sby() {
  fetch https://github.com/YosysHQ/sby "$SBY_TAG" sby
  cd "$BUILD/sby" && make install PREFIX="$PREFIX" \
    && mkdir -p "$PREFIX/share/sby" && echo "$SBY_TAG" >"$PREFIX/share/sby/VERSION"
}

build_yices() {
  fetch https://github.com/SRI-CSL/yices2 "$YICES_TAG" yices2
  cd "$BUILD/yices2" && autoconf && ./configure --prefix="$PREFIX" \
    && make -j"$JOBS" && make install
}

install_z3() {
  # The PyPI wheel ships the z3 CLI binary; no 20-minute source build needed.
  pip3 install -q --break-system-packages "z3-solver==$Z3_VERSION"
  ln -sf "$(command -v z3)" "$PREFIX/bin/z3"
}

build_mcy() {
  # Command-line tool only: `make install` would also build the Qt dashboard.
  fetch https://github.com/YosysHQ/mcy "$MCY_TAG" mcy
  cd "$BUILD/mcy" && install mcy.py "$PREFIX/bin/mcy" \
    && mkdir -p "$PREFIX/share/mcy/scripts" && cp -r scripts/. "$PREFIX/share/mcy/scripts/." \
    && echo "$MCY_TAG" >"$PREFIX/share/mcy/VERSION"
}

build_eqy() {
  fetch https://github.com/YosysHQ/eqy "$EQY_TAG" eqy
  cd "$BUILD/eqy" && make -j"$JOBS" PREFIX="$PREFIX" install \
    && mkdir -p "$PREFIX/share/eqy" && echo "$EQY_TAG" >"$PREFIX/share/eqy/VERSION"
}

install_uvm() {
  # CHIPS Alliance's UVM 2020 kit with a Verilator DPI backend (source only).
  rm -rf "$PREFIX/share/uvm-verilator"
  git clone -q --depth 1 --branch "$UVM_TAG" https://github.com/chipsalliance/uvm-verilator \
    "$PREFIX/share/uvm-verilator" && echo "$UVM_TAG" >"$PREFIX/share/uvm-verilator/VERSION"
}

install_svlint() {
  cargo install -q --locked --root "$PREFIX" svlint --version "$SVLINT_VERSION"
}

install_pytools() {
  # setuptools first: wavedrom's sdist does not build with the setuptools 68 of Ubuntu 24.04 (install_layout
  # error, seen 2026-11-30), and pip's build reads the installed setuptools in this container.
  # --ignore-installed: never uninstall the distro's python3-setuptools. pip removed its files and left its .pth,
  # and the system Python that sigrok-cli embeds then printed an error into every decode (p20 FAIL, BUG-008).
  pip3 install -q --break-system-packages --ignore-installed \
    "$(grep -E '^setuptools==' "$ROOT/requirements-tools.txt" | cut -d' ' -f1)"
  pip3 install -q --break-system-packages -r "$ROOT/requirements-tools.txt"
  if dpkg -s python3-setuptools >/dev/null 2>&1 && dpkg --verify python3-setuptools | grep -q ' /usr/lib/python3/'; then
    echo "install_pytools: the distro's python3-setuptools lost files (BUG-008); reinstall it" >&2
    return 1
  fi
}

build_openxc7() {
  local X=$PREFIX/openxc7
  fetch_sha https://github.com/openXC7/nextpnr-xilinx "$NEXTPNR_XILINX_SHA" nextpnr-xilinx
  fetch_sha https://github.com/f4pga/prjxray "$PRJXRAY_SHA" prjxray
  ( cd "$BUILD/nextpnr-xilinx" && cmake -B build . -DARCH=xilinx -DBUILD_GUI=OFF -DBUILD_TESTS=OFF \
      -DCMAKE_INSTALL_PREFIX="$X" && cmake --build build -j"$JOBS" && cmake --install build \
      && cp build/bbasm "$X/bin/" ) || return 1
  ( cd "$BUILD/prjxray" && cmake -B build . -DCMAKE_INSTALL_PREFIX="$X" && cmake --build build -j"$JOBS" \
      && cmake --install build ) || return 1
  # Nothing installed under $X may point into $BUILD: the Python packages are installed non-editable, and the
  # prjxray utils/ and the nextpnr-xilinx Python dir are copied under $X/share.
  python3 -m venv "$X/venv" && "$X/venv/bin/pip" install -q intervaltree==3.2.1 PyYAML==6.0.4 numpy==2.5.5 \
    simplejson==4.3.0 textX==4.4.0 pyjson5==2.0.1 ordered-set==4.1.0 parse==1.22.4 sympy==1.14.0 scipy==1.18.1 \
    "$BUILD/prjxray/third_party/fasm" "$BUILD/prjxray/third_party/python-sdf-timing" "$BUILD/prjxray" || return 1
  # bbaexport.py reads ../constids.inc and external/{prjxray-db,nextpnr-xilinx-meta} relative to itself, so the
  # nextpnr-xilinx xilinx/ layout is kept under $X/share/nextpnr-xilinx.
  mkdir -p "$X/share/chipdb" "$X/share/openxc7" "$X/share/nextpnr-xilinx/external" \
    && mkdir -p "$X/share/prjxray" && cp -r "$BUILD/prjxray/utils" "$X/share/prjxray/" \
    && cp -r "$BUILD/nextpnr-xilinx/xilinx/python" "$BUILD/nextpnr-xilinx/xilinx/constids.inc" "$X/share/nextpnr-xilinx/" \
    && cp -r "$BUILD/nextpnr-xilinx/xilinx/external/prjxray-db" "$BUILD/nextpnr-xilinx/xilinx/external/nextpnr-xilinx-meta" \
         "$X/share/nextpnr-xilinx/external/" \
    && PYTHONPATH="$X/share/nextpnr-xilinx/python" \
       "$X/venv/bin/python" "$X/share/nextpnr-xilinx/python/bbaexport.py" --device "$OPENXC7_PART" \
         --bba "$BUILD/xc7a35t.bba" \
    && "$X/bin/bbasm" -l "$BUILD/xc7a35t.bba" "$X/share/chipdb/xc7a35t.bin" \
    && printf '%s\n%s\n' "$NEXTPNR_XILINX_SHA" "$PRJXRAY_SHA" >"$X/share/openxc7/VERSION"
}

openxc7_current() {  # both SHAs must match the VERSION file
  [ "$(cat "$PREFIX/openxc7/share/openxc7/VERSION" 2>/dev/null)" = "$(printf '%s\n%s' "$NEXTPNR_XILINX_SHA" "$PRJXRAY_SHA")" ]
}

# step <name> <function> <skip-test...>: run <function> unless <skip-test> succeeds.
# Runs in a subshell (the build functions cd); the verdict also goes to $STATUS.
step() (
  name=$1 fn=$2
  shift 2
  if "$@" >/dev/null 2>&1; then
    echo "SKIP $name (already at the pinned version)" | tee -a "$STATUS"
  elif "$fn" >"$BUILD/$name.log" 2>&1; then
    echo "OK   $name" | tee -a "$STATUS"
  else
    echo "FAIL $name (see $BUILD/$name.log)" | tee -a "$STATUS"
  fi
)

ROOT=$(cd "$(dirname "$0")/.." && pwd)
STATUS=$BUILD/status.txt
: >"$STATUS"
IVERILOG_VER=${IVERILOG_TAG#v}
deps
# The three independent source builds run in parallel.
step verilator build_verilator has verilator --version "${VERILATOR_TAG#v}" &
step iverilog  build_iverilog  has iverilog -V "version ${IVERILOG_VER//_/.}" &
step yices     build_yices     has yices --version "${YICES_TAG#yices-}" &
wait
# sby, mcy and eqy install into the yosys prefix, so yosys first.
step yosys     build_yosys     has yosys -V "Yosys ${YOSYS_TAG#v} "
step sby       build_sby       grep -qxF "$SBY_TAG" "$PREFIX/share/sby/VERSION"
step z3        install_z3      has z3 --version "${Z3_VERSION%.0}"
step mcy       build_mcy       grep -qxF "$MCY_TAG" "$PREFIX/share/mcy/VERSION"
step eqy       build_eqy       grep -qxF "$EQY_TAG" "$PREFIX/share/eqy/VERSION"
step uvm       install_uvm     grep -qxF "$UVM_TAG" "$PREFIX/share/uvm-verilator/VERSION"
step svlint    install_svlint  has svlint --version "$SVLINT_VERSION"
if [ "${SKIP_OPENXC7:-0}" = 1 ]; then
  echo "SKIP openxc7 (SKIP_OPENXC7=1: deferred to Gate 10, D-111)" | tee -a "$STATUS"
else
  step openxc7   build_openxc7   openxc7_current
fi
step pytools   install_pytools false

echo "--- installed versions ---"
# `cmd | head -1` would SIGPIPE under pipefail (exit 141), so use sed -n 1p.
set +o pipefail
verilator --version; iverilog -V 2>&1 | sed -n 1p; yosys -V
sby --help >/dev/null && echo "sby OK"; yices --version | sed -n 1p; z3 --version
echo "mcy $(cat "$PREFIX/share/mcy/VERSION" 2>/dev/null || echo missing)"
echo "eqy $(cat "$PREFIX/share/eqy/VERSION" 2>/dev/null || echo missing)"
echo "uvm-verilator $(cat "$PREFIX/share/uvm-verilator/VERSION" 2>/dev/null || echo missing)"
svlint --version; lcov --version | sed -n 1p; sigrok-cli --version | sed -n 1p; shellcheck --version | sed -n 2p
echo "sby $(cat "$PREFIX/share/sby/VERSION" 2>/dev/null || echo missing)"
echo "openxc7 $(tr '\n' ' ' <"$PREFIX/openxc7/share/openxc7/VERSION" 2>/dev/null || echo missing)"
echo "peakrdl $(peakrdl --version 2>&1 | sed -n 1p)"; reuse --version | sed -n 1p
echo "fusesoc $(fusesoc --version 2>&1 | sed -n 1p)"
python3 -m pip show ruff edalize wavedrom 2>/dev/null | grep -E '^(Name|Version):' | paste - -
python3 -c "import pyslang; print('pyslang', pyslang.__version__)"
# Nonzero exit if any step failed, so a CI image build cannot succeed with a tool missing.
! grep -q '^FAIL' "$STATUS"
