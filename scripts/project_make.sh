#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
set -euo pipefail
# Use the project toolchain or an explicitly supplied Python environment.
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
exec "${MAKE_COMMAND:-gmake}" "$@"
