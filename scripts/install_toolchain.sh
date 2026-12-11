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
# D-113 (CI): INSTALL_PYENV=1 puts the Python tools and z3 in a venv inside the cache, $PREFIX/py, so one restored
# directory holds the whole toolchain; unset, they go to /usr/local as before (the developer's layout is unchanged).
#   --warm      verify a restored toolchain, read-only, and compare it with $PREFIX/MANIFEST.json (every file's size and
#               SHA-256 included): nothing is installed, updated or built, and a missing or wrong component fails by name.
#               Outside the cache stay the runner's /usr/bin/python3 (the venv links to it), its distro Python modules
#               (--system-site-packages) and its six apt packages (lcov, sigrok-cli, gawk, ccache, liblz4-dev, zlib1g-dev),
#               each verified by package identity and version policy here, never installed here
#   --runtime-apt  (root; the action runs it before --warm) install only those six packages and only the missing ones,
#               apt-get install -y --no-install-recommends; if that fails with a stale-index message, one apt-get update
#               and one retry; never an upgrade; then verify the six. A temporary exception of D-113 (Gate 9: image).
#   --manifest  after a successful verification, write $PREFIX/MANIFEST.json (the cold bootstrap, before the cache save)
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1   # a verification never writes a .pyc into the toolchain it reads

MODE=build
ONLY=''
FN=''
while [ $# -gt 0 ]; do
  case $1 in
    --verify) MODE=verify; shift ;;
    --warm) MODE=warm; shift ;;
    --runtime-apt) MODE=runtime_apt; shift ;;
    --manifest) MODE=manifest; shift ;;
    --only) [ $# -ge 2 ] || { echo "install_toolchain: --only needs a step name" >&2; exit 2; }
            MODE=only ONLY=$2; shift 2 ;;
    --fn)   [ $# -ge 2 ] || { echo "install_toolchain: --fn needs a function name" >&2; exit 2; }
            MODE=fn FN=$2; shift 2 ;;
    -*)     echo "install_toolchain: unknown option $1" >&2; exit 2 ;;
    *)      break ;;
  esac
done
PREFIX=$(realpath -m "${1:-/opt/eda}")   # normalised: the venv and the manifest compare exact paths
BUILD=${BUILD:-/var/tmp/eda-build}
JOBS=${JOBS:-$(nproc)}
SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")   # absolute: the children below re-run this file
ROOT=$(dirname "$(dirname "$SELF")")
TEST=0
if [ "${INSTALL_TOOLCHAIN_TEST:-0}" = 1 ]; then TEST=1; fi
REQ_FILE=$ROOT/requirements-tools.txt
if [ "$TEST" = 1 ] && [ -n "${TEST_REQUIREMENTS:-}" ]; then REQ_FILE=$TEST_REQUIREMENTS; fi
PYENV_ON=0
if [ "${INSTALL_PYENV:-0}" = 1 ]; then PYENV_ON=1; fi
PYENV=$PREFIX/py
BASE_PY=/usr/bin/python3     # the distro's interpreter, the one the cache key names (D-112)
if [ "$TEST" = 1 ] && [ -n "${PYENV_BASE_PYTHON:-}" ]; then BASE_PY=$PYENV_BASE_PYTHON; fi
if [ "$PYENV_ON" = 1 ]; then PYBIN=$PYENV/bin/python3 PIP=$PYENV/bin/pip; else PYBIN=python3 PIP=pip3; fi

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
# --runtime-apt runs as root before the restored cache is verified: nothing from the cache may shadow dpkg-query or apt-get
if [ "$MODE" = runtime_apt ]; then :
elif [ "$PYENV_ON" = 1 ]; then export PATH="$PYENV/bin:$PREFIX/bin:$PATH"; else export PATH="$PREFIX/bin:$PATH"; fi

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
  if [ "$PYENV_ON" = 1 ]; then
    # --ignore-installed: a z3-solver the system already has would satisfy pip and leave the venv, and so the cache, without z3
    "$PIP" install -q --break-system-packages --ignore-installed "z3-solver==$Z3_VERSION" || return 1
    # the wheel's binary is in the venv, which the cache holds; the link is relative, so it stays inside the cache
    [ -x "$PYENV/bin/z3" ] || { echo "install_z3: the wheel put no z3 in $PYENV/bin" >&2; return 1; }
    ln -sfn ../py/bin/z3 "$PREFIX/bin/z3"
  else
    pip3 install -q --break-system-packages "z3-solver==$Z3_VERSION"
    ln -sf "$(command -v z3)" "$PREFIX/bin/z3"
  fi
}

# D-113: the Python tools and z3 live in a venv inside the cache. --system-site-packages keeps the distro's Python
# modules importable (the project's scripts run on this interpreter) while every pinned package, and pip's
# reinstalled dependencies, are found first in the venv, so the distro's own files are never touched.
z3_ok() {
  if [ "$PYENV_ON" = 1 ]; then
    [ -x "$PYENV/bin/z3" ] && [ -L "$PREFIX/bin/z3" ] && has z3 --version "${Z3_VERSION%.0}"
  else
    has z3 --version "${Z3_VERSION%.0}"
  fi
}
pyenv_ok() { [ -x "$PYENV/bin/python3" ] && [ -x "$PYENV/bin/pip" ] && "$PYENV/bin/python3" -c 'import sys' ; }
install_pyenv() { "$BASE_PY" -m venv --system-site-packages "$PYENV"; }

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

# The six runtime apt packages of D-113 (the runner supplies them, the cache does not hold them) and the compatibility
# policy of each: a glob on the Debian version, epoch included, naming the major (lcov, gawk, ccache, zlib1g-dev) or
# the major.minor (sigrok-cli, liblz4-dev) of the series Ubuntu 24.04 ships. It is not an exact pin: any update inside
# that glob is accepted, a change outside it is refused. It does not pin Ubuntu's revision or patches (Gate 9: the container image).
RUNTIME_APT="lcov sigrok-cli gawk ccache liblz4-dev zlib1g-dev"
runtime_apt_policy() {
  case $1 in
    lcov) echo '2.*' ;;
    sigrok-cli) echo '0.7.*' ;;
    gawk) echo '1:5.*' ;;
    ccache) echo '4.*' ;;
    liblz4-dev) echo '1.9.*' ;;
    zlib1g-dev) echo '1:1.*' ;;
    *) return 1 ;;
  esac
}

# vapt <package>: package identity, not a command on PATH: dpkg's database says the package is "install ok installed"
# and its version matches the policy. The version is printed on every pass.
vapt() {
  local pkg=$1 pol info st ver
  pol=$(runtime_apt_policy "$pkg") || { echo "WRONG runtime-apt $pkg: no compatibility policy"; VBAD=1; return 0; }
  info=$(dpkg-query -W -f='${Status}|${Version}' "$pkg" 2>/dev/null) || info=''
  st=${info%%|*}; ver=''
  case $info in *'|'*) ver=${info#*|} ;; esac
  if [ "$st" != "install ok installed" ]; then
    echo "MISSING runtime-apt $pkg (dpkg status: '${st:-not known to dpkg}')"; VBAD=1; return 0
  fi
  if [ -z "$ver" ]; then echo "WRONG VERSION runtime-apt $pkg no version recorded by dpkg"; VBAD=1; return 0; fi
  # shellcheck disable=SC2254  # the policy is a glob pattern, unquoted on purpose
  case $ver in
    $pol) echo "VERIFIED runtime-apt $pkg $ver (policy $pol)" ;;
    *) echo "WRONG VERSION runtime-apt $pkg expected '$pol' actual '$ver'"; VBAD=1 ;;
  esac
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
  # the runner's own apt packages (outside the cache, D-113): the tests need them. Each is verified by package
  # identity and version policy (vapt); the executable checks above and below are additional, never a substitute.
  vpresent gawk gawk --version
  vpresent ccache ccache --version
  for p in $RUNTIME_APT; do vapt "$p"; done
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
  if [ "$PYENV_ON" = 1 ] && [ ! -x "$PYBIN" ]; then echo "MISSING python-env ($PYBIN)"; return 1; fi
  "$PYBIN" - "$REQ_FILE" "$TEST" "${TEST_HIDE_MODULE:-}" "$PYENV_ON" "$PYENV" <<'PY'
import importlib, importlib.metadata as md, os, re, shutil, sys
req, test, hide = sys.argv[1], sys.argv[2] == "1", sys.argv[3]
pyenv_on, pyenv = sys.argv[4] == "1", sys.argv[5]
# modules a pinned tool imports from its dependencies: in the CI layout they must come from the env, not from the
# distro's copy that pip could not remove (typing_extensions 4.10 against fusesoc's pydantic, D-112)
EXTRA_IMPORTS = {"fusesoc": ["typing_extensions", "pydantic"]}
if test and os.environ.get("TEST_EXTRA_IMPORT"):      # "pin:module", to plant a leak in the self-test only
    xp, xm = os.environ["TEST_EXTRA_IMPORT"].split(":")
    EXTRA_IMPORTS.setdefault(xp, []).append(xm)
def inside(path):
    r = os.path.realpath(path)
    return r.startswith(os.path.realpath(pyenv) + os.sep)
IMPORTS = {"pyslang": "pyslang", "systemrdl-compiler": "systemrdl", "charset-normalizer": "charset_normalizer"}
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
    if pyenv_on and not inside(str(d.locate_file(""))):
        why.append(f"installed in {d.locate_file('')}, outside {pyenv}")
    for xmod in EXTRA_IMPORTS.get(name.lower(), []):
        try:
            xm = importlib.import_module(xmod)
        except ImportError:
            why.append(f"module {xmod} not importable"); continue
        if pyenv_on and not inside(xm.__file__):
            why.append(f"module {xmod} imported from {xm.__file__}, outside {pyenv}")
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
        if pyenv_on and os.path.realpath(os.path.dirname(p)) != os.path.realpath(os.path.join(pyenv, "bin")):
            why.append(f"script {s} is {p}, not in {pyenv}/bin")
        if first.startswith(b"#!"):
            interp = first[2:].split()[0].decode()
            if pyenv_on:
                if interp != os.path.join(pyenv, "bin", "python3"):   # not env: that is whichever python3 is first on PATH
                    why.append(f"script {s} runs on {interp}, not {pyenv}/bin/python3")
            elif os.path.basename(interp) != "env" and os.path.realpath(interp) != os.path.realpath(sys.executable):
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

# verify_links (D-113): every symlink of the toolchain resolves; in the CI layout it resolves inside the prefix, except
# the venv's interpreter links, which must reach the system Python the venv was made from (a link out of the cache is a
# part the cache does not hold, as z3's was). Every executable and shared object of the prefix (openXC7 apart) has all its
# shared libraries (ldd): a package the runner lacks fails here, by name, and not in a later test.
verify_links() {
  local d l f t tp rp root n=0 e=0 out lines lbad=0 base
  root=$PREFIX
  base=$(realpath -m "$BASE_PY")
  for d in "$PREFIX/bin" "$PYENV/bin"; do
    [ -d "$d" ] || continue
    for l in "$d"/*; do
      [ -L "$l" ] || continue
      n=$((n + 1))
      if [ ! -e "$l" ]; then echo "BROKEN link ${l#"$PREFIX"/} -> $(readlink "$l")"; lbad=1; continue; fi
      [ "$PYENV_ON" = 1 ] || continue
      rp=$(realpath "$l")
      case $rp in "$root"/*) continue ;; esac
      case ${l##*/} in
        python|python3|python3.*)
          case $rp in /usr/bin/python3*|"$base") continue ;; esac ;;
      esac
      echo "OUTSIDE link ${l#"$PREFIX"/} -> $rp (not inside $root)"; lbad=1
    done
  done
  while IFS= read -r -d '' f; do
    e=$((e + 1))
    out=$(ldd "$f" 2>&1 || true)
    lines=$(grep 'not found' <<<"$out" || true)
    if [ -n "$lines" ]; then echo "MISSING-LIBRARY ${f#"$PREFIX"/}: ${lines//$'\n'/; }"; lbad=1; fi
  done < <(find "$PREFIX" \( -path "$PREFIX/openxc7" -o -name __pycache__ \) -prune -o -type f \( -perm -u+x -o -name '*.so*' \) -print0 2>/dev/null)
  if [ "$PYENV_ON" = 1 ]; then
    # in the CI layout every compiled tool and z3 is the cache's own, not one the runner happens to have
    for t in verilator iverilog yices yosys svlint z3; do
      tp=$(command -v "$t" 2>/dev/null || true)
      [ -n "$tp" ] || continue   # a missing tool is reported by verify_tools
      case $(realpath "$tp") in "$root"/*) ;; *) echo "OUTSIDE tool $t resolves to $tp (not inside $root)"; lbad=1 ;; esac
    done
  fi
  if [ "$lbad" -eq 0 ]; then echo "VERIFIED links ($n symlinks resolve, $e executables and shared objects have every shared library)"; else VBAD=1; fi
}

verify_all() {
  VBAD=0
  verify_tools
  verify_python || VBAD=1
  verify_links
  deb_guard
  [ "$VBAD" -eq 0 ]
}

# manifest gen|check <file> (D-113): the facts of the verified toolchain as deterministic JSON (no timestamps, no
# temporary paths). gen writes it; check recomputes every fact and names each one that differs, so a restored cache
# that is incomplete, from another installer or pin file, or from another runner image fails by name.
manifest() {
  local tools code
  tools=$(verify_tools) || true
  code=$(cat <<'PY'
import hashlib, importlib, importlib.metadata as md, json, os, platform, re, sys
mode, path, selfp, req, prefix, pyenv, pyenv_on, skip = sys.argv[1:9]
# the runner's apt tools and libraries are not in the cache: verified on every run, not recorded
APT = ("lcov", "sigrok-cli", "gawk", "ccache", "runtime-apt")
tools = [ln for ln in sys.stdin.read().splitlines()
         if ln.startswith(("VERIFIED", "SKIPPED")) and ln.split()[1] not in APT]
def sha(p):
    with open(p, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()
def rel(p):
    r = os.path.realpath(p)
    root = os.path.realpath(prefix) + os.sep
    return r[len(root):] if r.startswith(root) else r
def inventory():
    # every file and link of the cache (openXC7 apart, MANIFEST.json and bytecode excluded): type, executable bit, size,
    # SHA-256, or the link's target. A file the restore lost, truncated or changed shows here, whatever else checks it.
    inv = {}
    for dp, dn, fn in os.walk(prefix):
        dn[:] = sorted(d for d in dn if d != "__pycache__" and os.path.join(dp, d) != os.path.join(prefix, "openxc7"))
        for n in sorted(fn):
            f = os.path.join(dp, n)
            r = os.path.relpath(f, prefix)
            if r == "MANIFEST.json" or n.endswith(".pyc"):
                continue
            if os.path.islink(f):
                inv[r] = "l:" + os.readlink(f)
            else:
                h = hashlib.sha256()
                with open(f, "rb") as fh:
                    for blk in iter(lambda: fh.read(1 << 20), b""):
                        h.update(blk)
                inv[r] = "f:%s:%d:%s" % ("x" if os.stat(f).st_mode & 0o111 else "-", os.path.getsize(f), h.hexdigest())
        for d in dn:   # a link to a directory is listed by dirs, not files
            f = os.path.join(dp, d)
            if os.path.islink(f):
                inv[os.path.relpath(f, prefix)] = "l:" + os.readlink(f)
    return inv
def facts():
    pk, loc = {}, {}
    for ln in open(req, encoding="utf-8"):
        m = re.fullmatch(r"([A-Za-z0-9_.-]+)==(\S+)", ln.split("#", 1)[0].strip())
        if m:
            d = md.distribution(m.group(1))
            pk[m.group(1)], loc[m.group(1)] = d.version, rel(str(d.locate_file("")))
            if m.group(1).lower() == "fusesoc":
                for x in ("typing_extensions", "pydantic"):
                    loc[x] = rel(importlib.import_module(x).__file__)
    links = {}
    for d in (os.path.join(prefix, "bin"), os.path.join(pyenv, "bin")):
        if os.path.isdir(d):
            for n in sorted(os.listdir(d)):
                f = os.path.join(d, n)
                if os.path.islink(f):
                    links[os.path.relpath(f, prefix)] = os.readlink(f)
    return {"schema": 1, "installer_sha256": sha(selfp), "requirements_sha256": sha(req), "os": platform.system(),
            "arch": platform.machine(), "python": "%d.%d" % sys.version_info[:2], "pyenv": pyenv_on == "1",
            "skip_openxc7": skip == "1", "tools": tools, "packages": pk, "locations": loc, "symlinks": links,
            "inventory": inventory()}
now = facts()
if mode == "gen":
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(now, fh, indent=1, sort_keys=True); fh.write("\n")
    print(f"MANIFEST written {os.path.basename(path)}: {len(now['tools'])} tools, {len(now['packages'])} packages, {len(now['symlinks'])} symlinks, {len(now['inventory'])} files")
    sys.exit(0)
try:
    with open(path, encoding="utf-8") as fh:
        want = json.load(fh)
except (OSError, ValueError) as e:
    print(f"MANIFEST MISSING or unreadable {path}: {e}"); sys.exit(1)
if not isinstance(want, dict) or set(want) != set(now) or want.get("schema") != 1:
    print(f"MANIFEST INVALID: keys {sorted(want) if isinstance(want, dict) else type(want).__name__}, expected {sorted(now)}"); sys.exit(1)
bad = 0
for k in sorted(now):
    if want[k] == now[k]:
        continue
    bad = 1
    if k == "inventory":
        w, a = want[k], now[k]
        gone = sorted(set(w) - set(a)); extra = sorted(set(a) - set(w))
        diff = sorted(x for x in set(w) & set(a) if w[x] != a[x])
        print(f"MANIFEST MISMATCH inventory: {len(gone)} missing, {len(extra)} unexpected, {len(diff)} changed")
        for tag, lst in (("missing", gone), ("unexpected", extra), ("changed", diff)):
            for x in lst[:10]:
                print(f"  {tag}: {x}")
    else:
        a, b = json.dumps(want[k], sort_keys=True), json.dumps(now[k], sort_keys=True)
        print(f"MANIFEST MISMATCH {k}: manifest {a[:300]} actual {b[:300]}")
if not bad:
    print(f"VERIFIED manifest ({len(now['tools'])} tools, {len(now['packages'])} packages, {len(now['symlinks'])} symlinks, {len(now['inventory'])} files agree)")
sys.exit(bad)
PY
)
  "$PYBIN" -c "$code" "$1" "$2" "$SELF" "$REQ_FILE" "$PREFIX" "$PYENV" "$PYENV_ON" "${SKIP_OPENXC7:-0}" <<<"$tools"
}

# runtime_apt (--runtime-apt, D-113): the only place that installs on the warm path, and only the six packages above.
# Index failures are recognised by apt's own messages (narrow list below); any other failure is final. Limits: apt
# does not give a machine-readable reason, so an index failure phrased differently is reported as a plain failure,
# never retried.
runtime_apt() {
  local p st out rc=0 ti=0 tu=0 t0 missing=()
  export DEBIAN_FRONTEND=noninteractive LC_ALL=C   # apt's stale-index messages are matched in English
  for p in $RUNTIME_APT; do
    st=$(dpkg-query -W -f='${Status}' "$p" 2>/dev/null) || st=''
    [ "$st" = "install ok installed" ] || missing+=("$p")
  done
  if [ "${#missing[@]}" -eq 0 ]; then
    echo "runtime-apt: all six packages are installed; nothing to install"
  else
    echo "runtime-apt: installing only the missing: ${missing[*]}"
    t0=$SECONDS
    out=$(apt-get install -y --no-install-recommends "${missing[@]}" 2>&1) || rc=$?
    ti=$((SECONDS - t0))
    if [ "$rc" -ne 0 ]; then
      tail -n 12 <<<"$out"
      if grep -Eq 'Unable to locate package|has no installation candidate|404 +Not Found|maybe run apt-get update' <<<"$out"; then
        echo "runtime-apt: the failure names a stale or unavailable package index: one apt-get update, then one retry"
        t0=$SECONDS
        apt-get update -qq || { echo "runtime-apt: FAILED: apt-get update failed"; exit 1; }
        tu=$((SECONDS - t0)); rc=0; t0=$SECONDS
        out=$(apt-get install -y --no-install-recommends "${missing[@]}" 2>&1) || rc=$?
        ti=$((ti + SECONDS - t0))
        if [ "$rc" -ne 0 ]; then
          tail -n 12 <<<"$out"
          echo "runtime-apt: FAILED: installing ${missing[*]} failed again after the index update (install ${ti}s, update ${tu}s)"; exit 1
        fi
      else
        echo "runtime-apt: FAILED: installing ${missing[*]} failed for a reason that is not a stale index; no update, no retry"; exit 1
      fi
    fi
  fi
  VBAD=0
  for p in $RUNTIME_APT; do vapt "$p"; done
  echo "runtime-apt: install ${ti}s, index update ${tu}s"
  [ "$VBAD" -eq 0 ] || { echo "runtime-apt: FAILED: a package is missing or outside its version policy (lines above)"; exit 1; }
  echo "runtime-apt: the six packages verified"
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
  "$PIP" install -q --break-system-packages --ignore-installed \
    "$(grep -E '^setuptools==' "$REQ_FILE" | cut -d' ' -f1)" || return 1
  "$PIP" install -q --break-system-packages --ignore-installed -r "$REQ_FILE" || return 1
  verify_python || return 1
  VBAD=0
  deb_guard
  [ "$VBAD" -eq 0 ] || { echo "install_pytools: a Debian-owned Python file was damaged (BUG-008)" >&2; return 1; }
}

# Test-only steps (INSTALL_TOOLCHAIN_TEST=1, scripts/install_toolchain_selftest.sh): functions that fail in the two ways
# the old step() could not see, to show that step() reports them.
selftest_fail_cmd()  { false; echo "continued after a failing command"; }
selftest_fail_pipe() { false | cat; echo "continued after a failing pipeline"; }
selftest_exit7()     { exit 7; }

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
  local name=$1 fn=$2 rc=0 t0=$SECONDS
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
    echo "OK   $name ($((SECONDS - t0))s)" | tee -a "$STATUS"
  else
    echo "FAIL $name (exit $rc after $((SECONDS - t0))s, see $BUILD/$name.log)" | tee -a "$STATUS"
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
  runtime_apt) runtime_apt; exit 0 ;;
  warm)
    echo "install_toolchain --warm: a restored toolchain is verified read-only; nothing is installed, updated or built"
    rc=0
    verify_all || rc=1
    manifest check "$PREFIX/MANIFEST.json" || rc=1
    if [ "$rc" -eq 0 ]; then echo "install_toolchain --warm: every mandatory tool, link and the manifest verified"; exit 0; fi
    echo "install_toolchain --warm: FAILED (the cache is incomplete or does not match its manifest: run a cold bootstrap or change the cache key)"; exit 1 ;;
  manifest)
    verify_all || { echo "install_toolchain --manifest: refused, verification failed"; exit 1; }
    manifest gen "$PREFIX/MANIFEST.json" || exit 1
    exit 0 ;;
  verify)
    if verify_all; then echo "install_toolchain --verify: every mandatory tool verified"; exit 0; fi
    echo "install_toolchain --verify: FAILED (a mandatory tool is missing or at the wrong version)"; exit 1 ;;
esac

STATUS=$BUILD/status.txt
: >"$STATUS"
bad=0
if [ "$MODE" = build ]; then t0=$SECONDS; deps; echo "deps: $((SECONDS - t0))s"; fi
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
  if [ "$PYENV_ON" = 1 ]; then step pyenv install_pyenv pyenv_ok || bad=1; fi
  step z3        install_z3      z3_ok || bad=1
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
echo "install_toolchain: ${SECONDS}s in all"
if [ "$bad" -ne 0 ] || grep -q '^FAIL' "$STATUS"; then echo "install_toolchain: FAILED"; exit 1; fi
