#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
set -euo pipefail
# Use an explicit environment, then a project-local or ancestor environment.
# This also works when a clean execution checkout is nested under outputs/.
if [[ -z "${APB_PYTHON_ENV:-}" ]]; then
  candidate_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  for _ in 1 2 3 4; do
    if [[ -x "$candidate_dir/.apb-docs-env/bin/python3" ]]; then
      APB_PYTHON_ENV="$candidate_dir/.apb-docs-env"
      break
    fi
    if [[ -x "$candidate_dir/.venv/bin/python3" ]]; then
      APB_PYTHON_ENV="$candidate_dir/.venv"
      break
    fi
    candidate_dir="$(dirname "$candidate_dir")"
  done
fi
if [[ -n "${APB_PYTHON_ENV:-}" ]]; then
  export PATH="$APB_PYTHON_ENV/bin:$PATH"
fi
python3 - <<'PY' || { echo 'Install requirements-tools.txt in the selected environment.' >&2; exit 2; }
import importlib.metadata as metadata
import sys
try:
    import systemrdl
    version = metadata.version("systemrdl-compiler")
except (ImportError, metadata.PackageNotFoundError) as exc:
    raise SystemExit(f"systemrdl preflight failed under {sys.executable}: {exc}")
if version != "1.33.0":
    raise SystemExit(f"systemrdl-compiler {version} found under {sys.executable}; expected 1.33.0 from requirements-tools.txt")
print(f"project Python: {sys.executable}")
print(f"systemrdl-compiler: {version}")
PY
command -v peakrdl >/dev/null || { echo "peakrdl is missing from the selected environment ($(command -v python3)). Install requirements-tools.txt there." >&2; exit 2; }
if [[ "${1:-}" == "--docs-check" ]]; then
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
  exit 0
fi
exec "${MAKE_COMMAND:-gmake}" "$@"
