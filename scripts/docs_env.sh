#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_DIR="${1:-$ROOT/.apb-docs-env}"
REQ_FILE="$ROOT/requirements-docs.txt"
PYTHON_BIN="${APB_DOCS_PYTHON:-python3.12}"

verify_env() {
  local env_python="$1"
  "$env_python" - "$REQ_FILE" <<'PY'
from importlib import metadata
from pathlib import Path
import sys

if sys.version_info[:2] != (3, 12):
    raise SystemExit(f"docs environment uses Python {sys.version.split()[0]}; expected Python 3.12")
requirements = Path(sys.argv[1])
tool_requirements = requirements.with_name("requirements-tools.txt")

def pins(path):
    result = {}
    for raw in path.read_text().splitlines():
        line = raw.partition("#")[0].strip()
        if not line:
            continue
        name, separator, version = line.partition("==")
        if not separator or not name or not version:
            continue
        result[name.lower()] = version
    return result

project_pins = pins(tool_requirements)
for raw in requirements.read_text().splitlines():
    line = raw.partition("#")[0].strip()
    if not line:
        continue
    name, separator, expected = line.partition("==")
    if not separator or not name or not expected:
        raise SystemExit(f"invalid exact pin in {requirements}: {raw}")
    if project_pins.get(name.lower()) != expected:
        raise SystemExit(f"{name}=={expected} in {requirements} does not match requirements-tools.txt")
    try:
        actual = metadata.version(name)
    except metadata.PackageNotFoundError:
        raise SystemExit(f"docs environment is missing {name}=={expected}")
    if actual != expected:
        raise SystemExit(f"docs environment has {name}=={actual}; expected {name}=={expected}")
print(f"Python: {sys.version.split()[0]}")
for raw in requirements.read_text().splitlines():
    line = raw.partition("#")[0].strip()
    if line:
        print(line)
PY
  [[ -x "$(dirname "$env_python")/peakrdl" ]] || {
    echo "docs environment is missing its peakrdl command" >&2
    return 2
  }
  "$(dirname "$env_python")/peakrdl" --help >/dev/null || {
    echo "docs environment peakrdl command cannot start" >&2
    return 2
  }
}

if [[ -e "$ENV_DIR" ]]; then
  if [[ ! -x "$ENV_DIR/bin/python3" ]]; then
    echo "Existing docs environment is incomplete: $ENV_DIR; remove it explicitly before rebuilding" >&2
    exit 2
  fi
  verify_env "$ENV_DIR/bin/python3"
  echo "docs environment reused: $ENV_DIR (no reinstall)"
  exit 0
fi

if ! command -v "$PYTHON_BIN" >/dev/null 2>&1; then
  if [[ "$PYTHON_BIN" == python3.12 && -x /opt/homebrew/opt/python@3.12/bin/python3.12 ]]; then
    PYTHON_BIN=/opt/homebrew/opt/python@3.12/bin/python3.12
  else
    echo "MISSING Python 3.12: install Python 3.12 and rerun make docs-env (selected: $PYTHON_BIN)" >&2
    exit 2
  fi
fi

"$PYTHON_BIN" -c 'import sys; assert sys.version_info[:2] == (3, 12), f"expected Python 3.12, got {sys.version.split()[0]}"' || {
  echo "The docs environment requires Python 3.12; selected interpreter: $PYTHON_BIN" >&2
  exit 2
}

mkdir -p "$(dirname "$ENV_DIR")"
CREATED_ENV=1
cleanup() { [[ "${CREATED_ENV:-0}" != 1 ]] || rm -rf "$ENV_DIR"; }
trap cleanup EXIT

"$PYTHON_BIN" -m venv "$ENV_DIR"
PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1 \
  "$ENV_DIR/bin/python3" -m pip install --requirement "$REQ_FILE"
verify_env "$ENV_DIR/bin/python3"
CREATED_ENV=0
echo "docs environment created: $ENV_DIR"
