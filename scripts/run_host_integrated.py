#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""Run integrated simulation from a clean commit on host Verilator 5.050."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import uuid

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output', type=Path, required=True)
parser.add_argument('--timeout', type=int, default=300)
args = parser.parse_args()
if subprocess.check_output(['git','status','--porcelain','-uall'], cwd=root).strip():
    raise SystemExit('Commit source changes before running.')
sha = subprocess.check_output(['git','rev-parse','HEAD'], cwd=root, text=True).strip()
version = subprocess.check_output(['verilator','--version'], text=True).strip()
if not version.startswith('Verilator 5.050 '):
    raise SystemExit(f'Host Verilator version is not 5.050: {version}')
out = args.output.resolve() / sha / uuid.uuid4().hex[:12]
out.mkdir(parents=True, exist_ok=False)
work = Path(tempfile.mkdtemp(prefix='apb-uart-host-'))
archive = subprocess.check_output(['git','archive','--format=tar',sha], cwd=root)
subprocess.run(['tar','-xf','-','-C',str(work)], input=archive, check=True)
result = {'commit':sha, 'scope':'host integrated simulation', 'tool':version}
with (out/'run.log').open('w') as log:
    try:
        run = subprocess.run(['gmake','apb-uart-v1',f'COMMIT={sha}'], cwd=work,
                             stdout=log, stderr=subprocess.STDOUT, timeout=args.timeout)
        result['exit_code'] = run.returncode
    except subprocess.TimeoutExpired:
        result['exit_code'] = 'timeout'
for source in [work/'build/reports/apb_uart_v1.txt', *work.glob('build/apb_uart_v1/*/coverage.dat')]:
    if source.is_file():
        dest = out/source.relative_to(work)
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(source.read_bytes())
(out/'run.json').write_text(json.dumps(result, indent=2)+'\n')
files=sorted(p for p in out.rglob('*') if p.is_file() and p.name!='SHA256SUMS')
(out/'SHA256SUMS').write_text(''.join(f'{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.relative_to(out)}\n' for p in files))
print(out)
raise SystemExit(0 if result['exit_code']==0 else 1)
