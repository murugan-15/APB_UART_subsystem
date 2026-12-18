#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
set -euo pipefail
# Use the project toolchain or an explicitly supplied Python environment.
if [[ -n "${APB_PYTHON_ENV:-}" ]]; then
  export PATH="$APB_PYTHON_ENV/bin:$PATH"
fi
python3 -c 'import systemrdl' || { echo 'Install requirements-tools.txt in the selected environment.' >&2; exit 2; }
command -v peakrdl >/dev/null || { echo 'peakrdl is missing from the selected environment.' >&2; exit 2; }
exec "${MAKE_COMMAND:-gmake}" "$@"
