#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# Self-test of scripts/install_toolchain.sh (D-112, D-113): each check below runs the real installer (--verify or --only) and
# must see it fail, or pass, as stated. Every fixture lives in one temporary directory, removed on exit or interrupt;
# nothing outside it is written, and no package is installed (the pip test uses an unreachable index).
# Usage: scripts/install_toolchain_selftest.sh        (exit 0: every test as expected; KEEP_TMP=1 keeps the fixtures)
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
INST=$HERE/install_toolchain.sh
T=$(mktemp -d)
trap '[ "${KEEP_TMP:-0}" = 1 ] || rm -rf "$T"' EXIT INT TERM
export INSTALL_TOOLCHAIN_TEST=1 SKIP_OPENXC7=1 BUILD="$T/build"
mkdir -p "$BUILD"
PREFIX=${PREFIX:-/opt/eda}
fails=0

# check <n> <name> <expected exit: 0 | nz> <pattern that must appear> <pattern that must not appear or ""> -- <command...>
check() {
  local n=$1 name=$2 want=$3 must=$4 mustnot=$5 out rc=0
  shift 6
  out=$("$@" 2>&1) || rc=$?
  local ok=1
  if [ "$want" = 0 ] && [ "$rc" -ne 0 ]; then ok=0; fi
  if [ "$want" = nz ] && [ "$rc" -eq 0 ]; then ok=0; fi
  if [ -n "$must" ] && ! grep -Eq -- "$must" <<<"$out"; then ok=0; fi
  if [ -n "$mustnot" ] && grep -Eq -- "$mustnot" <<<"$out"; then ok=0; fi
  if [ "$ok" = 1 ]; then echo "PASS test $n: $name (exit $rc)"
  else echo "FAIL test $n: $name (exit $rc, wanted $want; must match '$must', must not match '$mustnot')"; echo "$out" | tail -n 12; fails=$((fails + 1)); fi
}

# a PATH without the directory holding $1, for a tool that must look missing
path_without() { local d p="" IFS=:; for d in $PATH; do [ -x "$d/$1" ] || p="$p${p:+:}$d"; done; echo "$p"; }

# pins: the real file, and a copy changed in one place
REAL=$HERE/../requirements-tools.txt
sed 's/^pyslang==.*/pyslang==0.0.1/' "$REAL" >"$T/wrong_pin.txt"

# 1 normal verification: every tool VERIFIED, openxc7 SKIPPED, exit 0, nothing written to the prefix
check 1 "normal --verify" 0 'every mandatory tool verified' '^(MISSING|WRONG|DAMAGED)' -- bash "$INST" --verify "$PREFIX"

# 2 the mandatory planted failure: an executable missing from PATH is reported MISSING and the exit is nonzero
P2=$(path_without peakrdl)
if [ "$P2" = "$PATH" ]; then
  # peakrdl is in no PATH directory of its own (a venv or the test PATH): hide it with an empty shim directory
  echo "FAIL test 2: peakrdl is not on PATH, so the planted failure cannot be built"; fails=$((fails + 1))
else
  check 2 "missing executable (peakrdl off PATH)" nz 'MISSING peakrdl' 'every mandatory tool verified' -- env PATH="$P2" bash "$INST" --verify "$PREFIX"
fi

# 3 a module that cannot be imported
check 3 "missing module (pyslang hidden)" nz 'MISSING pyslang' 'every mandatory tool verified' -- env TEST_HIDE_MODULE=pyslang bash "$INST" --verify "$PREFIX"

# 4 a wrong version: the temporary pin file says pyslang 0.0.1
check 4 "wrong version (temporary pin)" nz 'WRONG VERSION pyslang' 'every mandatory tool verified' -- env TEST_REQUIREMENTS="$T/wrong_pin.txt" bash "$INST" --verify "$PREFIX"

# 5 a failed pip: the pin does not hold, the index is unreachable, so the install must fail with no OK line
check 5 "failed pip (unreachable index)" nz '^FAIL pytools' '^OK +pytools' -- \
  env TEST_REQUIREMENTS="$T/wrong_pin.txt" PIP_INDEX_URL=http://127.0.0.1:9/simple PIP_EXTRA_INDEX_URL=http://127.0.0.1:9/simple PIP_RETRIES=0 PIP_DEFAULT_TIMEOUT=2 \
  bash "$INST" --only pytools "$T/prefix"

# 6 a failing command inside an install function ends that function; the step reports FAIL
check 6 "failing command inside a function" nz '^FAIL selftest_fail_cmd' 'continued after a failing command|^OK ' -- bash "$INST" --only selftest_fail_cmd "$T/prefix"

# 7 the same step reached through an `if` still reports FAIL (errexit is off there in the parent shell)
check 7 "step called through a conditional" nz '^FAIL selftest_cond' '^OK |reported success|continued after' -- bash "$INST" --only selftest_cond "$T/prefix"

# 8 a failing pipeline: an install function whose pipeline fails (pipefail off in the old script) is not masked; and a
#   summary command that fails (a fake lcov exiting 1) fails the verification
check 8a "pipeline failure inside a function" nz '^FAIL selftest_fail_pipe' 'continued after a failing pipeline|^OK ' -- bash "$INST" --only selftest_fail_pipe "$T/prefix"
mkdir -p "$T/fakebin"
printf '#!/bin/sh\nexit 1\n' >"$T/fakebin/lcov"; chmod +x "$T/fakebin/lcov"
check 8b "summary command failing (fake lcov)" nz 'MISSING lcov|WRONG VERSION lcov' 'every mandatory tool verified' -- env PATH="$T/fakebin:$PATH" bash "$INST" --verify "$PREFIX"

# 9 SKIP_OPENXC7=1: SKIPPED, neither VERIFIED nor FAIL, and the run passes
check 9 "SKIP_OPENXC7=1 is SKIPPED" 0 '^SKIPPED openxc7' '(VERIFIED|MISSING|WRONG|FAIL) openxc7' -- bash "$INST" --verify "$PREFIX"

# 10 the dpkg guard: a fake dpkg reports a damaged Debian file; --verify must say DAMAGED and exit nonzero
cat >"$T/fakebin/dpkg" <<'EOF'
#!/bin/sh
case $1 in
  -s) printf 'Package: %s\nStatus: install ok installed\n' "$2"; exit 0 ;;
  --verify) echo '??5?????? c /usr/lib/python3/dist-packages/typing_extensions.py'; exit 1 ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$T/fakebin/dpkg"
rm -f "$T/fakebin/lcov"
check 10 "dpkg guard failure (fake dpkg)" nz 'DAMAGED debian-files' 'every mandatory tool verified' -- env PATH="$T/fakebin:$PATH" bash "$INST" --verify "$PREFIX"

# ---- D-113: the CI layout (a venv inside the cache), built and attacked offline -------------------------------------
# Wheels written here stand in for PyPI (PIP_NO_INDEX; the z3 wheel's z3 is a console script, the real one an ELF file);
# stub scripts stand in for the compiled tools, so what is tested
# is the installer's own cold path (pyenv, z3, pytools, manifest) and every refusal of --warm, not the tools' builds.
eval "$(grep -E '^(VERILATOR_TAG|IVERILOG_TAG|YICES_TAG|YOSYS_TAG|SBY_TAG|MCY_TAG|EQY_TAG|UVM_TAG|SVLINT_VERSION|Z3_VERSION)=' "$INST" | sed 's/ *#.*//')"
W=$T/wheels; mkdir -p "$W"
python3 - "$W" "$Z3_VERSION" <<'PY'
import base64, hashlib, os, sys, zipfile
out, z3v = sys.argv[1], sys.argv[2]
def wheel(name, ver, files, scripts=None, entry=None):
    dist = f"{name.replace('-', '_')}-{ver}"; di = f"{dist}.dist-info"
    f = {k: v.encode() for k, v in files.items()}
    f[f"{di}/METADATA"] = f"Metadata-Version: 2.1\nName: {name}\nVersion: {ver}\n".encode()
    f[f"{di}/WHEEL"] = b"Wheel-Version: 1.0\nGenerator: selftest\nRoot-Is-Purelib: true\nTag: py3-none-any\n"
    if entry:
        f[f"{di}/entry_points.txt"] = entry.encode()
    for n, d in (scripts or {}).items():
        f[f"{dist}.data/scripts/{n}"] = d.encode()
    recs = [f"{n},sha256={base64.urlsafe_b64encode(hashlib.sha256(d).digest()).rstrip(b'=').decode()},{len(d)}"
            for n, d in f.items()] + [f"{di}/RECORD,,"]
    f[f"{di}/RECORD"] = ("\n".join(recs) + "\n").encode()
    with zipfile.ZipFile(os.path.join(out, f"{dist}-py3-none-any.whl"), "w") as z:
        for n, d in f.items():
            zi = zipfile.ZipInfo(n); zi.external_attr = (0o755 if ".data/scripts/" in n else 0o644) << 16
            z.writestr(zi, d)
wheel("setuptools", "75.8.0", {"setuptools/__init__.py": ""})
wheel("fixdep", "2.0", {"fixdep/__init__.py": ""})
wheel("fixpkg", "1.0", {"fixpkg/__init__.py": "def main():\n    print('fixpkg 1.0')\n"}, entry="[console_scripts]\nfixcmd = fixpkg:main\n")
wheel("fixoutside", "1.0", {"fixoutside/__init__.py": ""})
wheel("z3-solver", z3v, {"z3_solver_marker/__init__.py": f"def main():\n    print('Z3 version {z3v} - 64 bit')\n"},
      entry="[console_scripts]\nz3 = z3_solver_marker:main\n")
PY
printf 'setuptools==75.8.0\nfixdep==2.0\nfixpkg==1.0\n' >"$T/fx_req.txt"
{ cat "$T/fx_req.txt"; echo 'nosuchpkg==1.0'; } >"$T/fx_req_missing.txt"
sed 's/^fixpkg==.*/fixpkg==1.1/' "$T/fx_req.txt" >"$T/fx_req_version.txt"
{ cat "$T/fx_req.txt"; echo 'fixoutside==1.0'; } >"$T/fx_req_outside.txt"

P=$T/fx/prefix; mkdir -p "$P/bin" "$T/emptyprefix"
stub() { printf '#!/bin/sh\necho "%s"\n' "$2" >"$P/bin/$1"; chmod +x "$P/bin/$1"; }
IV=${IVERILOG_TAG#v}; IV=${IV//_/.}
stub verilator "Verilator ${VERILATOR_TAG#v} 2026-01-01 rev ${VERILATOR_TAG}"
stub iverilog "Icarus Verilog version $IV (stable)"
stub yices "Yices ${YICES_TAG#yices-}"
stub yosys "Yosys ${YOSYS_TAG#v} (git sha1 stub)"
stub svlint "svlint $SVLINT_VERSION"
mkdir -p "$P/libexec" "$P/share/data"; printf '#!/bin/sh\nexit 0\n' >"$P/libexec/vvp"; chmod +x "$P/libexec/vvp"
printf 'pinned data file\n' >"$P/share/data/table.txt"
for t in sby:"$SBY_TAG" mcy:"$MCY_TAG" eqy:"$EQY_TAG" uvm-verilator:"$UVM_TAG"; do
  mkdir -p "$P/share/${t%%:*}"; printf '%s\n' "${t#*:}" >"$P/share/${t%%:*}/VERSION"
done
FXENV=(env INSTALL_PYENV=1 PYENV_BASE_PYTHON="$(command -v python3)" TEST_REQUIREMENTS="$T/fx_req.txt"
       PIP_NO_INDEX=1 PIP_FIND_LINKS="$W" PIP_DISABLE_PIP_VERSION_CHECK=1)
fx()  { "${FXENV[@]}" bash "$INST" "$@" "$P"; }
fxw() { "${FXENV[@]}" "$@" bash "$INST" --warm "$P"; }

# 11 the cold path of the CI layout: venv, z3 from its wheel, every pin, the manifest, and the toolchain as a warm job sees it
check 11a "cold: pyenv step" 0 '^OK   pyenv' '^FAIL' -- fx --only pyenv
check 11b "cold: z3 from its wheel, linked inside the prefix" 0 '^OK   z3' '^FAIL' -- fx --only z3
if [ "$(readlink "$P/bin/z3" 2>/dev/null)" = "../py/bin/z3" ]; then echo "PASS test 11c: z3 link is relative and inside the prefix"
else echo "FAIL test 11c: z3 link is '$(readlink "$P/bin/z3" 2>/dev/null)'"; fails=$((fails + 1)); fi
check 11d "cold: every pin installed offline" 0 '^OK   pytools' '^FAIL' -- fx --only pytools
check 11e "cold: manifest written after verification" 0 'MANIFEST written' 'refused' -- fx --manifest
check 11f "warm: the toolchain just built verifies" 0 'every mandatory tool, link and the manifest verified' 'MISMATCH|MISSING|WRONG|OUTSIDE|BROKEN' -- fxw
cp "$P/MANIFEST.json" "$T/manifest.good"

# 12 warm mode installs nothing and builds nothing: every installer a script could call records itself and fails, and the
#    whole tree (paths, sizes, times, link targets) is the same afterwards
mkdir -p "$T/shim"; : >"$T/shim.calls"
for t in apt-get apt pip pip3 cargo make cmake git curl wget; do
  printf '#!/bin/sh\necho "%s $*" >>"%s"\nexit 1\n' "$t" "$T/shim.calls" >"$T/shim/$t"; chmod +x "$T/shim/$t"
done
snap() { find "$P" -printf '%p %y %s %T@ %l\n' | sort | sha256sum; }
before=$(snap)
check 12a "warm with every installer faked to fail" 0 'every mandatory tool, link and the manifest verified' '' -- fxw PATH="$T/shim:$PATH"
if [ ! -s "$T/shim.calls" ] && [ "$before" = "$(snap)" ] && cmp -s "$P/MANIFEST.json" "$T/manifest.good"; then echo "PASS test 12b: warm called no installer and changed no file or the manifest"
else echo "FAIL test 12b: warm called: $(tr '\n' ';' <"$T/shim.calls") tree changed: $([ "$before" = "$(snap)" ] && echo no || echo yes)"; fails=$((fails + 1)); fi

# 13 to 23: each refusal of --warm, one planted fault at a time, undone afterwards
mv "$P/py/bin/fixcmd" "$T/fixcmd.bak"
check 13 "warm: missing Python executable" nz 'MISSING fixpkg \(script fixcmd not on PATH\)' 'every mandatory tool, link' -- fxw
mv "$T/fixcmd.bak" "$P/py/bin/fixcmd"
cp "$P/bin/verilator" "$T/verilator.bak"; stub verilator "Verilator 9.9 stub"
check 14 "warm: wrong compiled-tool version" nz 'WRONG VERSION verilator' 'every mandatory tool, link' -- fxw
cp "$T/verilator.bak" "$P/bin/verilator"
check 15 "warm: missing Python package" nz 'MISSING nosuchpkg' 'every mandatory tool, link' -- fxw TEST_REQUIREMENTS="$T/fx_req_missing.txt"
check 16 "warm: wrong Python package version" nz 'WRONG VERSION fixpkg expected 1.1 actual 1.0' 'every mandatory tool, link' -- fxw TEST_REQUIREMENTS="$T/fx_req_version.txt"
ln -s nowhere "$P/bin/dangling"
check 17 "warm: broken symlink" nz 'BROKEN link bin/dangling' 'every mandatory tool, link' -- fxw
rm "$P/bin/dangling"
ln -s /bin/ls "$P/bin/outside"
check 18 "warm: symlink pointing outside the cache" nz 'OUTSIDE link bin/outside' 'every mandatory tool, link' -- fxw
rm "$P/bin/outside"
mkdir -p "$T/fakeldd"; printf '#!/bin/sh\necho "\tlibfixlib.so.9 => not found"\n' >"$T/fakeldd/ldd"; chmod +x "$T/fakeldd/ldd"
check 19 "warm: missing shared library" nz 'MISSING-LIBRARY' 'every mandatory tool, link' -- fxw PATH="$T/fakeldd:$PATH"
python3 - "$P/MANIFEST.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1])); del m["tools"]; json.dump(m, open(sys.argv[1], "w"))
PY
check 20a "warm: manifest with a missing section" nz 'MANIFEST INVALID' 'every mandatory tool, link' -- fxw
rm "$P/MANIFEST.json"
check 20b "warm: manifest absent" nz 'MANIFEST MISSING' 'every mandatory tool, link' -- fxw
cp "$T/manifest.good" "$P/MANIFEST.json"
sed -i 's/"python": "[0-9.]*"/"python": "2.7"/' "$P/MANIFEST.json"
check 21 "warm: manifest and environment disagree" nz 'MANIFEST MISMATCH python' 'every mandatory tool, link' -- fxw
cp "$T/manifest.good" "$P/MANIFEST.json"
mkdir -p "$T/outside"
"$P/py/bin/pip" install -q --no-index --find-links "$W" --target "$T/outside" fixoutside
check 22 "warm: package imported from outside the env" nz 'fixoutside.*outside' 'every mandatory tool, link' -- fxw TEST_REQUIREMENTS="$T/fx_req_outside.txt" PYTHONPATH="$T/outside"
cp "$P/py/bin/fixcmd" "$T/fixcmd.bak"; sed -i '1s|.*|#!/usr/bin/python3|' "$P/py/bin/fixcmd"
check 23 "warm: wrong shebang" nz 'script fixcmd runs on /usr/bin/python3' 'every mandatory tool, link' -- fxw
cp "$T/fixcmd.bak" "$P/py/bin/fixcmd"
check 24 "warm: an incomplete cache (no Python env)" nz 'MISSING python-env' 'every mandatory tool, link' -- env INSTALL_PYENV=1 TEST_REQUIREMENTS="$T/fx_req.txt" bash "$INST" --warm "$T/emptyprefix"
check 25 "after the planted faults the fixture warm-verifies again" 0 'every mandatory tool, link and the manifest verified' '' -- fxw

# 28 the inventory: a file the restore lost or changed is named, though no other check looks at it
mv "$P/libexec/vvp" "$T/vvp.bak"
check 28a "warm: a file missing from the restored cache" nz 'MANIFEST MISMATCH inventory: 1 missing' 'every mandatory tool, link' -- fxw
mv "$T/vvp.bak" "$P/libexec/vvp"
printf 'altered\n' >>"$P/share/data/table.txt"
check 28b "warm: a file changed since the manifest" nz '  changed: share/data/table.txt' 'every mandatory tool, link' -- fxw
printf 'pinned data file\n' >"$P/share/data/table.txt"
touch "$P/share/data/unlisted.txt"
check 28c "warm: a file the manifest does not list" nz '  unexpected: share/data/unlisted.txt' 'every mandatory tool, link' -- fxw
rm "$P/share/data/unlisted.txt"
# 29 the extra imports (typing_extensions and pydantic for fusesoc in production): a module imported from outside the env
check 29 "warm: a dependency module imported from outside the env" nz 'module fixoutside imported from .*outside' 'every mandatory tool, link' -- \
  fxw TEST_EXTRA_IMPORT=fixpkg:fixoutside PYTHONPATH="$T/outside"
# ---- D-113: the six runtime apt packages (identity, version policy, the missing-only install, the index fallback) -------
# A fake runner: dpkg-query reads a state file ("<package> <version> [status with _ for spaces]"), apt-get logs every call
# and, in mode ok, adds each requested package at its available version; stubs stand in for the four commands.
FK=$T/fk; mkdir -p "$FK/bin"
cat >"$FK/avail" <<'EOF'
lcov 2.0-4ubuntu2
sigrok-cli 0.7.2-1build2
gawk 1:5.2.1-2ubuntu0.1
ccache 4.9.1-1
liblz4-dev 1.9.4-1build1.1
zlib1g-dev 1:1.3.dfsg-3.1ubuntu2.3
EOF
cat >"$FK/bin/dpkg-query" <<'EOF'
#!/bin/bash
pkg=${*: -1}
line=$(grep -m1 "^$pkg " "$FK/state") || exit 1
read -r _ ver st <<<"$line"
st=${st:-install_ok_installed}; st=${st//_/ }
[ "$ver" = "-" ] && ver=""
case "$*" in *Version*) printf '%s|%s' "$st" "$ver" ;; *) printf '%s' "$st" ;; esac
EOF
cat >"$FK/bin/apt-get" <<'EOF'
#!/bin/bash
echo "$*" >>"$FK/apt.log"
mode=$(cat "$FK/mode")
case $1 in
  update) touch "$FK/updated"; exit 0 ;;
  install)
    case $mode in
      other) echo "E: Sub-process /usr/bin/dpkg returned an error code (1)" >&2; exit 100 ;;
      index_always) echo "E: Unable to locate package lcov" >&2; exit 100 ;;
      index_once) if [ ! -e "$FK/updated" ]; then echo "E: Unable to locate package lcov" >&2; exit 100; fi ;;
      noop) exit 0 ;;
    esac
    for a in "$@"; do
      case $a in -*|install) ;; *)
        grep -v "^$a " "$FK/state" >"$FK/state.n" || true; mv "$FK/state.n" "$FK/state"
        grep "^$a " "$FK/avail" >>"$FK/state" ;;
      esac
    done ;;
esac
EOF
for c in lcov sigrok-cli gawk ccache; do printf '#!/bin/sh\necho "%s stub 1"\n' "$c" >"$FK/bin/$c"; done
chmod +x "$FK/bin/"*
fkset() { printf '%s\n' "$1" >"$FK/mode"; cat >"$FK/state"; : >"$FK/apt.log"; rm -f "$FK/updated"; }
fkrun() { env PATH="$FK/bin:$PATH" FK="$FK" bash "$INST" --runtime-apt "$T/emptyprefix"; }
fkwarm() { fxw PATH="$FK/bin:$PATH" FK="$FK"; }
logis() {   # logis <n> <name> <expected apt calls, ';'-joined>
  local got; got=$(paste -sd';' "$FK/apt.log")
  if [ "$got" = "$3" ]; then echo "PASS test $1: $2"; else echo "FAIL test $1: $2 (apt calls: '$got', wanted '$3')"; fails=$((fails + 1)); fi
}
INSTALL6='install -y --no-install-recommends lcov sigrok-cli gawk ccache liblz4-dev zlib1g-dev'

# 31 the allowlist, read from the installer's source: exactly six names, no upgrade, one conditional update, two installs
cat >"$T/apt_static.py" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
want = {"lcov", "sigrok-cli", "gawk", "ccache", "liblz4-dev", "zlib1g-dev"}
errs = []
m = re.search(r'(?m)^RUNTIME_APT="([^"]*)"', src)
got = m.group(1).split() if m else []
if len(got) != 6 or set(got) != want:
    errs.append(f"the allowlist is {got}")
b = re.search(r'(?ms)^runtime_apt\(\) \{\n(.*?)^\}\n', src)
body = b.group(1) if b else ""
if not body:
    errs.append("no runtime_apt function")
if re.search(r'\bapt(-get)? +(-\S+ +)*(upgrade|dist-upgrade|full-upgrade)', body):
    errs.append("an upgrade command")
ups = [x.start() for x in re.finditer(r'(?m)^\s*apt-get update', body)]
g = body.find("grep -Eq")
if len(ups) != 1 or g < 0 or ups[0] < g:
    errs.append(f"apt-get update is not exactly one command after the index test ({len(ups)} found)")
ins = re.findall(r'apt-get install[^\n]*', body)
if len(ins) != 2 or any('-y --no-install-recommends "${missing[@]}"' not in i for i in ins):
    errs.append(f"installs are not two calls of missing packages only: {ins}")
print("; ".join(errs) if errs else "apt allowlist ok")
sys.exit(1 if errs else 0)
PY
python3 - "$INST" "$T" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read(); t = sys.argv[2]
def w(n, s): open(f"{t}/{n}", "w", encoding="utf-8").write(s)
w("inst_extra.sh", re.sub(r'(?m)^RUNTIME_APT="([^"]*)"', r'RUNTIME_APT="\1 vim"', src))
def plant(a, b):   # a planted copy must differ from the source, or the test would pass for nothing
    assert a in src, a
    return src.replace(a, b, 1)
w("inst_update.sh", plant("  for p in $RUNTIME_APT; do\n    st=", "  apt-get update -qq\n  for p in $RUNTIME_APT; do\n    st="))
w("inst_upgrade.sh", plant('    ti=$((SECONDS - t0))\n', '    ti=$((SECONDS - t0))\n    apt-get dist-upgrade -y\n'))
PY
check 31a "apt step source: six names, no upgrade, one conditional update" 0 'apt allowlist ok' '' -- python3 "$T/apt_static.py" "$INST"
check 31b "apt step source: a seventh package is refused" nz 'the allowlist is' '' -- python3 "$T/apt_static.py" "$T/inst_extra.sh"
check 31c "apt step source: an unconditional update is refused" nz 'apt-get update is not exactly one' '' -- python3 "$T/apt_static.py" "$T/inst_update.sh"
check 31d "apt step source: a dist-upgrade is refused" nz 'an upgrade command' '' -- python3 "$T/apt_static.py" "$T/inst_upgrade.sh"

# 32 what the step does: all six missing -> one install of exactly the six; all present -> no apt call at all
fkset ok </dev/null
check 32a "runtime apt: all missing, installed by one call" 0 'the six packages verified' 'FAILED' -- fkrun
logis 32b "runtime apt: exactly one install call with the six names and nothing else" "$INSTALL6"
: >"$FK/apt.log"
check 32c "runtime apt: all present, nothing to install" 0 'nothing to install' 'FAILED' -- fkrun
logis 32d "runtime apt: no apt call when all six are present" ""

# 33 only the missing packages are installed; present valid ones are not reinstalled
fkset ok <<'EOF'
lcov 2.0-4ubuntu2
gawk 1:5.2.1-2ubuntu0.1
zlib1g-dev 1:1.3.dfsg-3.1ubuntu2.3
EOF
check 33a "runtime apt: some present, some missing" 0 'installing only the missing: sigrok-cli ccache liblz4-dev' 'FAILED' -- fkrun
logis 33b "runtime apt: only the missing three were requested" 'install -y --no-install-recommends sigrok-cli ccache liblz4-dev'

# 34 package identity: a command on PATH is not the package. apt-get reports success but dpkg does not know lcov
fkset noop <<'EOF'
sigrok-cli 0.7.2-1build2
gawk 1:5.2.1-2ubuntu0.1
ccache 4.9.1-1
liblz4-dev 1.9.4-1build1.1
zlib1g-dev 1:1.3.dfsg-3.1ubuntu2.3
EOF
check 34a "runtime apt: lcov on PATH, not installed as a package: refused by name" nz 'MISSING runtime-apt lcov' 'the six packages verified' -- fkrun
fkset ok <"$FK/avail"
check 34b "warm: all six packages named and verified by identity" 0 'every mandatory tool, link and the manifest verified' 'MISSING|WRONG' -- fkwarm
n=$(fkwarm 2>&1 | grep -c '^VERIFIED runtime-apt ')
if [ "$n" = 6 ]; then echo "PASS test 34c: warm checked six package identities"; else echo "FAIL test 34c: warm checked $n package identities"; fails=$((fails + 1)); fi
fkset ok <<'EOF'
sigrok-cli 0.7.2-1build2
gawk 1:5.2.1-2ubuntu0.1
ccache 4.9.1-1
liblz4-dev 1.9.4-1build1.1
zlib1g-dev 1:1.3.dfsg-3.1ubuntu2.3
EOF
check 34d "warm: the lcov command exists, the package does not: refused by name" nz 'MISSING runtime-apt lcov' 'every mandatory tool, link' -- fkwarm
logis 34e "warm: no apt call, even with a package missing" ""

# 35 an incorrect entry: wrong package names and a half-removed ccache are not the approved packages
fkset ok <<'EOF'
lcov2 2.0-4ubuntu2
sigrok 0.7.2
gawk-doc 5.2
ccache 4.9.1-1 deinstall_ok_config-files
EOF
check 35a "runtime apt: wrong names and a removed package are not accepted" 0 'the six packages verified' 'FAILED' -- fkrun
logis 35b "runtime apt: the six approved names were installed, no other" "$INSTALL6"

# 36 the version policy: inside it passes, no version and a version outside the series fail by package name
check 36a "version policy: approved versions pass" 0 'policy 4\.\*' 'WRONG' -- fkrun
fkset ok <<'EOF'
lcov 2.0-4ubuntu2
sigrok-cli 0.7.2-1build2
gawk 1:5.2.1-2ubuntu0.1
ccache 3.7.7-1
liblz4-dev 1.9.4-1build1.1
zlib1g-dev 1:1.3.dfsg-3.1ubuntu2.3
EOF
check 36b "version policy: ccache 3.7.7 is outside 4.*" nz "WRONG VERSION runtime-apt ccache expected '4.\*' actual '3.7.7-1'" 'the six packages verified' -- fkrun
logis 36c "version policy: a present package is never reinstalled to change its version" ""
fkset ok <<'EOF'
lcov 2.0-4ubuntu2
sigrok-cli 0.7.2-1build2
gawk 1:5.2.1-2ubuntu0.1
ccache -
liblz4-dev 1.9.4-1build1.1
zlib1g-dev 1:1.3.dfsg-3.1ubuntu2.3
EOF
check 36d "version policy: no version recorded fails" nz 'WRONG VERSION runtime-apt ccache no version recorded' 'the six packages verified' -- fkrun

# 38 --runtime-apt runs as root before the cache is verified: a dpkg-query inside the restored prefix must not be used
mkdir -p "$T/evilprefix/bin"; printf '#!/bin/sh\necho "install ok installed|9.9"\n' >"$T/evilprefix/bin/dpkg-query"; chmod +x "$T/evilprefix/bin/dpkg-query"
fkset ok </dev/null
check 38 "runtime apt: a dpkg-query in the cache prefix is not run" 0 'the six packages verified' '9\.9' -- \
  env PATH="$FK/bin:$PATH" FK="$FK" bash "$INST" --runtime-apt "$T/evilprefix"

# 37 the index fallback: bounded, and only for an index failure
fkset index_once </dev/null
check 37a "fallback: a stale index gets one update and one retry, then passes" 0 'one apt-get update, then one retry' 'FAILED' -- fkrun
logis 37b "fallback: install, update, install, nothing more" "$INSTALL6;update -qq;$INSTALL6"
fkset index_always </dev/null
check 37c "fallback: an index that stays bad stops after one retry" nz 'failed again after the index update' 'the six packages verified' -- fkrun
logis 37d "fallback: still bounded at install, update, install" "$INSTALL6;update -qq;$INSTALL6"
fkset other </dev/null
check 37e "fallback: an unrelated failure is final, with no update" nz 'not a stale index; no update, no retry' 'one apt-get update' -- fkrun
logis 37f "fallback: one install call and no update" "$INSTALL6"
# shellcheck disable=SC2016  # the inner shell's own $1..$3 stay unexpanded
check 37g "fallback: the timings of install and update are printed apart" 0 'install [0-9]+s, index update [0-9]+s' '' -- \
  bash -c 'printf "%s\n" index_once >"$1/mode"; : >"$1/state"; : >"$1/apt.log"; rm -f "$1/updated"; env PATH="$1/bin:$PATH" FK="$1" bash "$2" --runtime-apt "$3"' _ "$FK" "$INST" "$T/emptyprefix"

# 26 a failing step's own exit status is the one reported
check 26 "failure propagation keeps the step's exit status" nz '^FAIL selftest_exit7 \(exit 7 ' '^OK ' -- bash "$INST" --only selftest_exit7 "$T/prefix"

# 27 a failed cold bootstrap cannot save a cache: in the action, the save step follows the build, verify, manifest and warm
#    checks, runs on plain success, and no step continues past an error; the planted copy (save on always()) is refused
cat >"$T/action_check.py" <<'PY'
import re, sys, yaml
steps = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))["runs"]["steps"]
names = [s.get("name", "") for s in steps]
def idx(sub):
    return next(i for i, n in enumerate(names) if sub in n)
save = idx("Save the cache")
errs = []
for need in ("Environment of the root", "Build the toolchain", "Verify the built", "Write the manifest", "Check the built"):
    if idx(need) > save:
        errs.append(f"{need} comes after the save")
    if str(steps[idx(need)].get("if", "")) != str(steps[save].get("if", "")):
        errs.append(f"{need} has another condition than the save")
cond = str(steps[save].get("if", ""))
if re.search(r"always\(\)|failure\(\)|cancelled\(\)", cond):
    errs.append(f"the save step runs on {cond}")
if any("continue-on-error" in s for s in steps):
    errs.append("a step continues on error")
for s in steps:
    if "bootstrap != 'true'" in str(s.get("if", "")):
        run = s.get("run", "")
        if re.search(r"apt-get|pip3? install|pip install|install_toolchain\.sh (?!--)", run):
            errs.append(f"a warm step installs: {s.get('name')}")
if not any("--warm" in s.get("run", "") for s in steps if "bootstrap != 'true'" in str(s.get("if", ""))):
    errs.append("the warm path never runs --warm")
ra = [i for i, s in enumerate(steps) if "--runtime-apt" in s.get("run", "")]
wi = [i for i, s in enumerate(steps) if "install_toolchain.sh --warm" in s.get("run", "") and "bootstrap != 'true'" in str(s.get("if", ""))]
if len(ra) != 1 or not wi or ra[0] > wi[0]:
    errs.append("the runtime apt step is not exactly one step before --warm")
elif steps[ra[0]].get("run", "").strip() != "sudo scripts/install_toolchain.sh --runtime-apt":
    errs.append("the runtime apt step runs something else")
if any("apt-get" in s.get("run", "") for s in steps):
    errs.append("the action calls apt-get itself")
print("; ".join(errs) if errs else "action ok")
sys.exit(1 if errs else 0)
PY
ACT=$HERE/../.github/actions/eda-toolchain/action.yml
check 27a "action: save only after build, verify, manifest, warm check" 0 'action ok' '' -- python3 "$T/action_check.py" "$ACT"
sed "/Save the cache (bootstrap/,/path:/ s/if: inputs.bootstrap == 'true'/if: always() \&\& inputs.bootstrap == 'true'/" "$ACT" >"$T/action_planted.yml"
sed "s|sudo scripts/install_toolchain.sh --runtime-apt|sudo apt-get install -y vim|" "$ACT" >"$T/action_apt.yml"
check 27c "action: an apt step that is not --runtime-apt is refused" nz 'runtime apt step' '' -- python3 "$T/action_check.py" "$T/action_apt.yml"
check 27b "action: a save on always() is refused" nz 'the save step runs on' '' -- python3 "$T/action_check.py" "$T/action_planted.yml"

# read-only proof: --verify created nothing under the build directory or a new prefix
RO="$T/ro"; mkdir "$RO"
env BUILD="$RO/build" bash "$INST" --verify "$RO/prefix" >/dev/null 2>&1
if [ -e "$RO/build" ] || [ -e "$RO/prefix" ]; then echo "FAIL read-only: --verify created a directory"; fails=$((fails + 1)); else echo "PASS read-only: --verify created nothing"; fi

if [ "$fails" -ne 0 ]; then echo "install_toolchain_selftest: $fails FAILED"; exit 1; fi
echo "install_toolchain_selftest: all tests as expected"
