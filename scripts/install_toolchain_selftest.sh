#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
#
# Self-test of scripts/install_toolchain.sh (D-112): each check below runs the real installer (--verify or --only) and
# must see it fail, or pass, as stated. Every fixture lives in one temporary directory, removed on exit or interrupt;
# nothing outside it is written, and no package is installed (the pip test uses an unreachable index).
# Usage: scripts/install_toolchain_selftest.sh        (exit 0: all ten tests as expected)
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
INST=$HERE/install_toolchain.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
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
  env TEST_REQUIREMENTS="$T/wrong_pin.txt" PIP_INDEX_URL=http://127.0.0.1:9/simple PIP_RETRIES=0 PIP_DEFAULT_TIMEOUT=2 \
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

# read-only proof: --verify created nothing under the build directory or a new prefix
RO="$T/ro"; mkdir "$RO"
env BUILD="$RO/build" bash "$INST" --verify "$RO/prefix" >/dev/null 2>&1
if [ -e "$RO/build" ] || [ -e "$RO/prefix" ]; then echo "FAIL read-only: --verify created a directory"; fails=$((fails + 1)); else echo "PASS read-only: --verify created nothing"; fi

if [ "$fails" -ne 0 ]; then echo "install_toolchain_selftest: $fails FAILED"; exit 1; fi
echo "install_toolchain_selftest: all tests as expected"
