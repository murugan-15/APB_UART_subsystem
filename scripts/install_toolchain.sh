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
# Usage: sudo [SKIP_OPENXC7=1] scripts/install_toolchain.sh [PREFIX]            (default /opt/eda)
#        scripts/install_toolchain.sh --verify [PREFIX]    read-only: check every mandatory tool at its pin (D-112)
#        sudo scripts/install_toolchain.sh --only <step> [PREFIX]   run one step (verilator ... svlint, pytools)
#        --fn <function> is internal: step() runs each install function in its own bash process (D-112).
# SKIP_OPENXC7=1 (CI, D-111): openXC7 (Tier 2, D-035; needed from Gate 10) is not built or checked; every other
# step is unchanged. Without it (the default) the installer builds everything, as before.
# Then:  export PATH=/opt/eda/bin:$PATH
# Takes an estimated 40-60 min on 4 cores the first time (not timed end to end). Logs land in $BUILD/<tool>.log.
# A tool already installed at its pinned version is skipped (the Python tools too: pytools is skipped when
# every pin of requirements-tools.txt is installed at its exact version, D-112), so the script can be re-run
# after a version bump or to add the tools of D-013. Every step is verified after it runs, and the exit status is
# nonzero if any step failed or any mandatory tool does not verify.
# INSTALL_TOOLCHAIN_TEST=1 (scripts/install_toolchain_selftest.sh only) honours TEST_REQUIREMENTS (another pin
# file) and TEST_HIDE_MODULE (a module the verification must treat as not importable) and offers the selftest_*
# steps; without it these are ignored, so ordinary runs cannot be affected.
set -euo pipefail

MODE=build
ONLY=''
FN=''
while [ $# -gt 0 ]; do
  case $1 in
    --verify) MODE=verify; shift ;;
    --only) [ $# -ge 2 ] || { echo "install_toolchain: --only needs a step name" >&2; exit 2; }
            MODE=only ONLY=$2; shift 2 ;;
    --fn)   [ $# -ge 2 ] || { echo "install_toolchain: --fn needs a function name" >&2; exit 2; }
            MODE=fn FN=$2; shift 2 ;;
    -*)     echo "install_toolchain: unknown option $1" >&2; exit 2 ;;
    *)      break ;;
  esac
done
PREFIX=${1:-/opt/eda}
BUILD=${BUILD:-/var/tmp/eda-build}
JOBS=${JOBS:-$(nproc)}
SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")   # absolute: the children below re-run this file
ROOT=$(dirname "$(dirname "$SELF")")
TEST=0
if [ "${INSTALL_TOOLCHAIN_TEST:-0}" = 1 ]; then TEST=1; fi
REQ_FILE=$ROOT/requirements-tools.txt
if [ "$TEST" = 1 ] && [ -n "${TEST_REQUIREMENTS:-}" ]; then REQ_FILE=$TEST_REQUIREMENTS; fi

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
IVERILOG_VER=${IVERILOG_TAG#v}

# The directories are made by the process that runs the steps; a child (--fn) finds them made and --verify
# changes nothing.
case $MODE in build|only) mkdir -p "$BUILD" "$PREFIX" ;; esac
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

# ---- verification (read-only: no mkdir, no apt, no pip; --verify runs only this) -------------------------------------
# Each line is one of VERIFIED, SKIPPED, MISSING, WRONG VERSION or DAMAGED (INFO lines name the interpreter and pip);
# the functions set VBAD=1 on any line that is not VERIFIED or SKIPPED. A line is printed only after its check ran.
VBAD=0

# vtool <name> <command> <version-flag> <text>: the command exists and its output holds <text>. The output is
# captured, never piped, so a failing command cannot be masked by a later `sed` or `grep`.
vtool() {
  local out
  command -v "$2" >/dev/null 2>&1 || { echo "MISSING $1"; VBAD=1; return 0; }
  out=$("$2" "$3" 2>&1) || true
  case $out in
    *"$4"*) echo "VERIFIED $1 $4" ;;
    *) echo "WRONG VERSION $1 expected '$4' actual '${out%%$'\n'*}'"; VBAD=1 ;;
  esac
}

# vfile <name> <file> <text>: the file holds the pinned tag (sby, mcy, eqy and uvm record theirs in a VERSION file).
vfile() {
  local got
  [ -f "$2" ] || { echo "MISSING $1"; VBAD=1; return 0; }
  got=$(cat "$2")
  if [ "$got" = "$3" ]; then echo "VERIFIED $1 $3"; else echo "WRONG VERSION $1 expected '$3' actual '$got'"; VBAD=1; fi
}

# vpresent <name> <command> <version-flag>: an apt tool the project does not pin (lcov, sigrok-cli): it must run.
vpresent() {
  local out
  command -v "$2" >/dev/null 2>&1 || { echo "MISSING $1"; VBAD=1; return 0; }
  out=$("$2" "$3" 2>&1) || { echo "MISSING $1 (\`$2 $3\` failed)"; VBAD=1; return 0; }
  echo "VERIFIED $1 ${out%%$'\n'*}"
}

verify_tools() {
  vtool verilator verilator --version "${VERILATOR_TAG#v}"
  vtool iverilog iverilog -V "version ${IVERILOG_VER//_/.}"
  vtool yices yices --version "${YICES_TAG#yices-}"
  vtool yosys yosys -V "Yosys ${YOSYS_TAG#v} "
  vfile sby "$PREFIX/share/sby/VERSION" "$SBY_TAG"
  vtool z3 z3 --version "${Z3_VERSION%.0}"
  vfile mcy "$PREFIX/share/mcy/VERSION" "$MCY_TAG"
  vfile eqy "$PREFIX/share/eqy/VERSION" "$EQY_TAG"
  vfile uvm-verilator "$PREFIX/share/uvm-verilator/VERSION" "$UVM_TAG"
  vtool svlint svlint --version "$SVLINT_VERSION"
  vpresent lcov lcov --version
  vpresent sigrok-cli sigrok-cli --version
  if [ "${SKIP_OPENXC7:-0}" = 1 ]; then
    echo "SKIPPED openxc7 (SKIP_OPENXC7=1: deferred to Gate 10, D-111)"
  elif openxc7_current; then
    echo "VERIFIED openxc7 $NEXTPNR_XILINX_SHA $PRJXRAY_SHA"
  else
    echo "MISSING openxc7"; VBAD=1
  fi
}

# verify_python: every pin of $REQ_FILE is installed at exactly that version (importlib.metadata, not tool output),
# each console script of its distribution is on PATH and runs on the interpreter that checks it, and the modules the
# project's scripts import (pyslang, systemrdl) import. The names of a distribution, its scripts and its module differ
# (systemrdl-compiler / systemrdl, ruff's binary has no entry point), so scripts come from the metadata.
verify_python() {
  python3 - "$REQ_FILE" "$TEST" "${TEST_HIDE_MODULE:-}" <<'PY'
import importlib, importlib.metadata as md, os, re, shutil, sys
req, test, hide = sys.argv[1], sys.argv[2] == "1", sys.argv[3]
IMPORTS = {"pyslang": "pyslang", "systemrdl-compiler": "systemrdl"}
EXTRA_SCRIPTS = {"peakrdl": ["peakrdl"]}    # the `peakrdl` command comes from the dependency peakrdl-cli, not from the pinned meta package
if test and hide:
    sys.modules[hide] = None            # the import below then fails, as for a module that is not installed
bad = 0
print(f"INFO python {sys.executable} {sys.version.split()[0]}")
print(f"INFO pip3 {shutil.which('pip3')}")
for ln in open(req, encoding="utf-8"):
    ln = ln.split("#", 1)[0].strip()
    if not ln:
        continue
    m = re.fullmatch(r"([A-Za-z0-9_.-]+)==(\S+)", ln)
    if not m:
        print(f"MISSING {ln} (not an exact pin)"); bad = 1; continue
    name, want = m.groups()
    try:
        d = md.distribution(name)
    except md.PackageNotFoundError:
        print(f"MISSING {name}"); bad = 1; continue
    if d.version != want:
        print(f"WRONG VERSION {name} expected {want} actual {d.version}"); bad = 1; continue
    why = []
    mod = IMPORTS.get(name.lower())
    if mod:
        try:
            importlib.import_module(mod)
        except ImportError:
            why.append(f"module {mod} not importable")
    scripts = {e.name for e in d.entry_points if e.group == "console_scripts"}
    scripts |= {f.name for f in (d.files or []) if f.parent.name == "bin"}
    scripts |= set(EXTRA_SCRIPTS.get(name.lower(), []))
    for s in sorted(scripts):
        p = shutil.which(s)
        if not p:
            why.append(f"script {s} not on PATH"); continue
        with open(p, "rb") as fh:
            first = fh.readline(256)
        if first.startswith(b"#!"):
            interp = first[2:].split()[0].decode()
            if os.path.basename(interp) != "env" and os.path.realpath(interp) != os.path.realpath(sys.executable):
                why.append(f"script {s} runs on {interp}, not {sys.executable}")
    if why:
        print(f"MISSING {name} ({'; '.join(why)})"); bad = 1
    else:
        print(f"VERIFIED {name} {d.version}" + (f" (scripts: {', '.join(sorted(scripts))})" if scripts else ""))
sys.exit(bad)
PY
}

# deb_guard: for each Debian package pip's --ignore-installed could shadow, the files it ships under /usr/lib/python3/
# are still there and unmodified (dpkg --verify). It proves nothing about the copies pip puts in /usr/local, about which
# copy a program imports, or about binary extensions. The output is read whatever dpkg's exit status is (a dpkg that
# exits 1 on a discrepancy would hide it under pipefail), and lines outside /usr/lib/python3/ (missing docs) are ignored.
DEB_PKGS="python3-setuptools python3-typing-extensions python3-click python3-yaml"
deb_guard() {
  local pkg st out l line
  for pkg in $DEB_PKGS; do
    st=$(dpkg -s "$pkg" 2>/dev/null || true)
    case $st in *"Status: install ok installed"*) ;; *) echo "SKIPPED debian-files $pkg (package not installed)"; continue ;; esac
    out=$(dpkg --verify "$pkg" 2>&1 || true)
    line=
    while IFS= read -r l; do
      case $l in *" /usr/lib/python3/"*) line=$l; break ;; esac
    done <<<"$out"
    if [ -n "$line" ]; then
      echo "DAMAGED debian-files $pkg: $line"; VBAD=1
    else
      echo "VERIFIED debian-files $pkg (files under /usr/lib/python3/ unchanged; /usr/local copies not checked)"
    fi
  done
}

verify_all() {
  VBAD=0
  verify_tools
  verify_python || VBAD=1
  deb_guard
  [ "$VBAD" -eq 0 ]
}

# The skip-test of the pytools step: true only when every pin verifies (a failed check is never a skip).
pytools_ok() { verify_python >/dev/null 2>&1; }

install_pytools() {
  # setuptools first: wavedrom's sdist does not build with the setuptools 68 of Ubuntu 24.04 (install_layout
  # error, seen 2026-11-30), and pip's build reads the installed setuptools in this container.
  # --ignore-installed on both installs: never uninstall a distro package. pip removed python3-setuptools' files and
  # left its .pth, and the system Python that sigrok-cli embeds then printed an error into every decode (p20 FAIL,
  # BUG-008); fusesoc needs pydantic, which needs typing-extensions 4.16, and pip could not uninstall the distro's
  # 4.10.0 (no RECORD file; CI run 48083728797, D-112). The newer copies go to /usr/local and shadow the distro's.
  pip3 install -q --break-system-packages --ignore-installed \
    "$(grep -E '^setuptools==' "$REQ_FILE" | cut -d' ' -f1)" || return 1
  pip3 install -q --break-system-packages --ignore-installed -r "$REQ_FILE" || return 1
  verify_python || return 1
  VBAD=0
  deb_guard
  [ "$VBAD" -eq 0 ] || { echo "install_pytools: a Debian-owned Python file was damaged (BUG-008)" >&2; return 1; }
}

# Test-only steps (INSTALL_TOOLCHAIN_TEST=1, scripts/install_toolchain_selftest.sh): functions that fail in the two ways
# the old step() could not see, to show that step() reports them.
selftest_fail_cmd()  { false; echo "continued after a failing command"; }
selftest_fail_pipe() { false | cat; echo "continued after a failing pipeline"; }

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

# step <name> <function> <skip-test...>: run <function> unless <skip-test> succeeds; the verdict also goes to $STATUS.
# The function runs in its own bash process (--fn): there `set -e` is really on, whatever context step() was called in
# (a function called from `if` or `||` runs with errexit off, which let a failed pip be reported as OK, D-112). The child's
# exit status is kept, and after a successful run the skip-test must hold, so OK means the tool verified at its pin.
step() {
  local name=$1 fn=$2 rc=0
  shift 2
  if [ -n "$ONLY" ] && [ "$ONLY" != "$name" ]; then return 0; fi
  if "$@" >/dev/null 2>&1; then
    echo "SKIP $name (already at the pinned version)" | tee -a "$STATUS"
    return 0
  fi
  "$BASH" "$SELF" --fn "$fn" "$PREFIX" >"$BUILD/$name.log" 2>&1 || rc=$?
  if [ "$rc" -eq 0 ] && ! "$@" >/dev/null 2>&1; then
    echo "$name: the step ran but its check does not hold (see $BUILD/$name.log)" >>"$BUILD/$name.log"
    rc=1
  fi
  if [ "$rc" -eq 0 ]; then
    echo "OK   $name" | tee -a "$STATUS"
  else
    echo "FAIL $name (exit $rc, see $BUILD/$name.log)" | tee -a "$STATUS"
  fi
  return "$rc"
}

case $MODE in
  fn)
    case $FN in
      build_*|install_*) ;;
      selftest_*) [ "$TEST" = 1 ] || { echo "install_toolchain: $FN needs INSTALL_TOOLCHAIN_TEST=1" >&2; exit 2; } ;;
      *) echo "install_toolchain: $FN is not an install function" >&2; exit 2 ;;
    esac
    declare -F "$FN" >/dev/null || { echo "install_toolchain: no function $FN" >&2; exit 2; }
    "$FN"            # errexit is on here: a failing command ends this process with its status
    exit 0 ;;
  verify)
    if verify_all; then echo "install_toolchain --verify: every mandatory tool verified"; exit 0; fi
    echo "install_toolchain --verify: FAILED (a mandatory tool is missing or at the wrong version)"; exit 1 ;;
esac

STATUS=$BUILD/status.txt
: >"$STATUS"
bad=0
if [ "$MODE" = build ]; then deps; fi
if [ "$TEST" = 1 ] && [ "${ONLY#selftest_}" != "$ONLY" ]; then
  # test-only: the same step() reached through `if`, `||` and a failing function, as a caller could
  case $ONLY in
    selftest_cond) if step selftest_cond selftest_fail_cmd false; then echo "selftest: the conditional step reported success"; fi ;;
    *) step "$ONLY" "$ONLY" false || bad=1 ;;
  esac
else
  # The three independent source builds run in parallel (their verdicts are in $STATUS).
  step verilator build_verilator has verilator --version "${VERILATOR_TAG#v}" &
  step iverilog  build_iverilog  has iverilog -V "version ${IVERILOG_VER//_/.}" &
  step yices     build_yices     has yices --version "${YICES_TAG#yices-}" &
  wait
  # sby, mcy and eqy install into the yosys prefix, so yosys first.
  step yosys     build_yosys     has yosys -V "Yosys ${YOSYS_TAG#v} " || bad=1
  step sby       build_sby       grep -qxF "$SBY_TAG" "$PREFIX/share/sby/VERSION" || bad=1
  step z3        install_z3      has z3 --version "${Z3_VERSION%.0}" || bad=1
  step mcy       build_mcy       grep -qxF "$MCY_TAG" "$PREFIX/share/mcy/VERSION" || bad=1
  step eqy       build_eqy       grep -qxF "$EQY_TAG" "$PREFIX/share/eqy/VERSION" || bad=1
  step uvm       install_uvm     grep -qxF "$UVM_TAG" "$PREFIX/share/uvm-verilator/VERSION" || bad=1
  step svlint    install_svlint  has svlint --version "$SVLINT_VERSION" || bad=1
  if [ "${SKIP_OPENXC7:-0}" = 1 ]; then
    echo "SKIP openxc7 (SKIP_OPENXC7=1: deferred to Gate 10, D-111)" | tee -a "$STATUS"
  else
    step openxc7   build_openxc7   openxc7_current || bad=1
  fi
  step pytools   install_pytools pytools_ok || bad=1
fi

if [ "$MODE" = build ]; then
  echo "--- installed versions ---"
  verify_all || bad=1
fi
# Nonzero exit if any step failed (also one that ran in the background) or any mandatory tool does not verify, so a CI
# image build cannot succeed with a tool missing.
if [ "$bad" -ne 0 ] || grep -q '^FAIL' "$STATUS"; then echo "install_toolchain: FAILED"; exit 1; fi
