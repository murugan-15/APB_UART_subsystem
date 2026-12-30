#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
set -euo pipefail
# Other project_make calls are make wrappers; check-docs supplies its own environment.
if [[ "${1:-}" != "--docs-check" ]]; then
  exec "${MAKE_COMMAND:-gmake}" "$@"
fi
if [[ -z "${APB_PYTHON_ENV:-}" || ! -x "${APB_PYTHON_ENV:-}/bin/python3" ]]; then
  echo 'check-docs requires APB_PYTHON_ENV; use make check-docs so make selects the pinned environment.' >&2
  exit 2
fi
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
export PATH="$APB_PYTHON_ENV/bin:$PATH"
python3 - <<'PY' || { echo 'Pinned docs environment preflight failed; run make docs-env.' >&2; exit 2; }
import importlib.metadata as metadata
import sys
from pathlib import Path

if sys.version_info[:2] != (3, 12):
    raise SystemExit(f"docs checks require Python 3.12; selected {sys.version.split()[0]} at {sys.executable}")

requirements = Path.cwd() / "requirements-docs.txt"
for raw in requirements.read_text().splitlines():
    line = raw.partition("#")[0].strip()
    if not line:
        continue
    name, separator, expected = line.partition("==")
    if not separator:
        raise SystemExit(f"invalid exact docs pin: {raw}")
    try:
        actual = metadata.version(name)
    except metadata.PackageNotFoundError as exc:
        raise SystemExit(f"{name} missing from {sys.executable}") from exc
    if actual != expected:
        raise SystemExit(f"{name} {actual} found; expected {expected}")
try:
    import systemrdl
    version = metadata.version("systemrdl-compiler")
except (ImportError, metadata.PackageNotFoundError) as exc:
    raise SystemExit(f"systemrdl preflight failed under {sys.executable}: {exc}")
print(f"project Python: {sys.executable} (systemrdl-compiler {version}; PeakRDL {metadata.version('peakrdl')})")
PY
command -v peakrdl >/dev/null || { echo "peakrdl is missing from the pinned docs environment ($APB_PYTHON_ENV)." >&2; exit 2; }
python3 scripts/check_docs.py --selftest
python3 scripts/check_docs.py
python3 scripts/baud_tolerance.py --docs
python3 scripts/rx_model.py
! python3 scripts/rx_model.py --plant > /dev/null
python3 scripts/reset_release.py
! python3 scripts/reset_release.py --plant > /dev/null
python3 scripts/rdl_gen.py --check
python3 scripts/cut_check.py --selftest
python3 scripts/cut_gaps.py --check
