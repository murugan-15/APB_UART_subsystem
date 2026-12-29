#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 Ramasubbu Bala Murugan
"""cut_check.py: may this commit be cut as release CUT? (D-101; D-003: only the claims its evidence supports)

Rows: every row of docs/spec.md whose version is at or below CUT (v0.1 < v0.5 < v1.0); a version or a verify method
outside the known sets is refused. Every method a row's verify column names must have, at every cut that includes
the row, either
  evidence  sim: a test tb/tests/tb_<t>.sv with a tag line "// Rows: <ID>, ..." whose two reports
                 build/reports/sim_<t>.txt and sim_<t>_icarus.txt are current and pass;
            any method: a current, passing report in build/reports/ or a hash-checked retained v1.0 carrier with a
            line "# evidence: <method> <ID>, ...";
            a tag names a row only when the test, checker or job meets the row's whole verify cell for that method
            (partial work, such as a unit test of one block, carries no tag); a cell of two parts run by two carriers
            is listed in SPLIT, each carrier tags its own part ("REQ-PAR-002#elab"), and the row counts as met only
            when every part has current evidence (a tag without its part, an unknown part, and a part tag on a row
            that is not split are refused, I1-401);
  or a gap  a row of docs/cut_gaps.md: | ID | method | gate | owner | reason |, gate a number after the cut's gate
            (v0.1: 6, v0.5: 8, v1.0: 11), or "limitation D-NNN" naming a decision that accepts it (D-003).
  or a scoped method  an explicit version-limited requirement method whose stated version range excludes this cut;
            its lifecycle decision must exist and the cut's changelog must record the exclusion.
A cut's defining methods take evidence only, never a gap: v0.1 sim and script; v0.5 adds assertion; v1.0 adds formal,
board and review. A report is current when its "# commit:" line is HEAD without -dirty, and passes by its type:
lint.txt "LINT PASS", mutants.txt "MUTANTS PASS", synth.txt "RESULT PASS" with a line for each of DEPTH 16 and
DEPTH 256 and the approved-limits line (OI-14; a report without limits ends LIMITS_NOT_SET and fails), any other "verdict PASS". Also: a clean working tree, current
passing lint and mutants reports, every test of tb/tests/ current and passing on both simulators (each cut reruns
every earlier check), a "## <CUT>" section in CHANGELOG.md that names every gapped row of the cut, and the release the
block reports (the reset values of VERSION.MAJOR and VERSION.MINOR in rdl/uart_regs.rdl, D-104) equal to the cut's name.

Usage:  python3 scripts/cut_check.py --cut v0.1                 the check (exit 1 with every missing item listed)
        python3 scripts/cut_check.py --preflight --cut v1.0   external evidence only; run before an expensive cut
        python3 scripts/cut_check.py --cut v0.1 --archive DIR   the check; on a pass copy the current reports to DIR
        python3 scripts/cut_check.py --selftest                 planted errors on a fixture, each must give its own problem
"""
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from functools import lru_cache

CUTS = ['v0.1', 'v0.5', 'v1.0']
KNOWN = {'sim', 'assertion', 'formal', 'board', 'review', 'script'}
DEFINING = {'v0.1': {'sim', 'script'}, 'v0.5': {'sim', 'script', 'assertion'}, 'v1.0': set(KNOWN)}
CUT_GATE = {'v0.1': 6, 'v0.5': 8, 'v1.0': 11}       # PLANS.md section 4: the gate whose exit allows the cut
DURABLE_CARRIER_DIR = os.path.join('docs', 'v1_0_evidence', 'release_carriers_v1_0')
DURABLE_CARRIERS = ('v1_formal.txt', 'apb_formal.txt', 'board.txt',
                    'review_nf002.txt', 'review_par001.txt', 'review_par002.txt')
EXTERNAL_REQUIRED = {
    ('REQ-ERR-007', 'formal'), ('REQ-FUNC-004', 'formal'), ('REQ-FUNC-007', 'formal'),
    ('REQ-IF-001', 'formal'), ('REQ-IF-010', 'formal'), ('REQ-IF-012', 'formal'),
    ('REQ-NF-002', 'formal'), ('REQ-RST-001', 'formal'), ('REQ-TIM-003', 'formal'),
    ('REQ-NF-002', 'review'), ('REQ-PAR-001', 'review'), ('REQ-PAR-002', 'review'),
    ('REQ-FUNC-015', 'board'), ('REQ-FUNC-016', 'board'), ('REQ-TIM-004', 'board'),
}
# Explicit owner decisions that supersede an older requirement method at v1.0.
# No other defining method can be excused by a cut_gaps row.
APPROVED_METHOD_LIMITATIONS = {
    ('v1.0', 'REQ-FUNC-002', 'sim'): 'D-114',
    ('v1.0', 'REQ-FUNC-002', 'assertion'): 'D-114',
    ('v1.0', 'REQ-NF-003', 'script'): 'D-035',
}
# A method is not carried forward when the requirement text explicitly limits
# its version range. D-051 makes the v1.0 block dual-clock, so REQ-NF-001's
# v0.1/v0.5 single-clock script and review methods do not apply to v1.0.
OUT_OF_SCOPE_METHODS = {
    # D-057 is explicitly a pre-v1.0 rule; v1.0 accepts LOOPBACK under REQ-FUNC-014.
    ('v1.0', 'REQ-ERR-016', 'sim'): 'D-057',
    ('v1.0', 'REQ-ERR-016', 'assertion'): 'D-057',
    ('v1.0', 'REQ-NF-001', 'script'): 'D-051',
    ('v1.0', 'REQ-NF-001', 'review'): 'D-051',
}
SPLIT = {   # (row, method): the parts of its cell, each evidenced by its own carrier (I1-401)
    ('REQ-PAR-002', 'sim'): {'elab', 'offsets'},   # `make elab` (ADDR_W 5 to 32 elaborate, 0, 4, 33 stop); tb_apb_uart's
                                                   # unmapped-offset sweep at ADDR_W 5
    ('REQ-FUNC-016', 'sim'): {'tx', 'rx'},         # tb_apb_uart (format x byte class, back to back) and tb_apb_uart_rx
                                                   # (REQ-TIM-004's rate x format x limit matrix: the +-3 % item; I1-801)
}
TOKEN = r'REQ-[A-Z]+-\d{3}(?:#[a-z]+)?'
ROW = re.compile(r'^\| (REQ-[A-Z]+-\d{3}) \|')
LOOSE = re.compile(r'^\|\s*(REQ-[A-Z]+-\d{3})\s*\|')


def rd(path):
    return open(path).read() if os.path.exists(path) else ''


def report_inputs(path):
    """Tracked source inputs whose contents determine a report's method verdict."""
    base = os.path.basename(path)
    if base == 'mutants.txt':
        return ['rtl/', 'rdl/gen/', 'tb/common/', 'tb/mutants/', 'tb/tests/', 'scripts/mutant_row.sh',
                'scripts/inputs_hash.sh', 'Makefile']
    if base == 'assertions_sva.txt':
        return ['rtl/', 'rdl/gen/', 'assertions/', 'tb/common/', 'tb/mutants/', 'tb/tests/',
                'scripts/assertion_subset_report.py', 'scripts/mutant_row.sh', 'Makefile']
    if base == 'synth.txt':
        return ['rtl/', 'rdl/gen/', 'scripts/synth_check.py', 'scripts/synth_limits_v1.json', 'Makefile']
    if base == 'elab.txt':
        return ['rtl/', 'rdl/gen/', 'scripts/elab_check.py', 'tb/mutants/depth_any.patch',
                'tb/mutants/addrw_any.patch', 'Makefile']
    if base == 'apb_uart_v1.txt':
        return ['rtl/', 'rdl/gen/', 'tb/v1_0/tb_apb_uart_v1.sv', 'scripts/cdc_coverage_summary.py', 'Makefile']
    if base == 'v1_formal.txt':
        return ['rtl/', 'rdl/gen/', 'formal/', 'assertions/', 'scripts/run_guest_checks.py',
                'scripts/run_v1_formal.py', 'scripts/run_apb_formal.py', 'scripts/run_fifo_formal.py',
                'scripts/cdc_check.py', 'Makefile@formal']
    if base == 'apb_formal.txt':
        return ['rtl/', 'rdl/gen/', 'formal/v1_0/apb/', 'scripts/run_apb_formal.py', 'Makefile@formal']
    if base == 'fifo_formal.txt':
        return ['rtl/', 'formal/v1_0/fifo/', 'scripts/run_fifo_formal.py', 'Makefile']
    if base.startswith('sim_'):
        name = base[len('sim_'):].removesuffix('_icarus.txt').removesuffix('.txt')
        extra = ['scripts/apb_slave_model.py', 'scripts/baud_tolerance.py', 'scripts/tx_decode.py'] if name == 'apb_uart' else []
        return ['rtl/', 'rdl/gen/', 'tb/common/', f'tb/tests/tb_{name}.sv', 'Makefile', *extra]
    if base == 'lint.txt':
        return ['rtl/', 'rdl/gen/', 'tb/common/tb.vlt', 'tb/tests/',
                'tb/mutants/lint_twin.sv', 'tb/mutants/lint_latch.sv', 'tb/mutants/yosys_twin.sv',
                'tb/mutants/tx_comb.patch', 'scripts/slang_check.py', 'scripts/reg_out_check.py',
                '.svlint.toml', 'Makefile']
    if base == 'board.txt':
        return ['rtl/board/', 'rtl/', 'rdl/gen/', 'scripts/openxc7/run_v1_0.sh', 'scripts/basys3_capture.py']
    if base.startswith('review_'):
        return ['docs/spec.md', 'docs/decisions.md', 'rtl/', 'rdl/gen/']
    return None


def report_source_inputs(path, text):
    """Return source inputs that can affect this particular report's verdict.

    A full mutation campaign explicitly run with REUSE=0 does not depend on the
    reuse-hash helper: every mutant row is rebuilt and executed. Keep that
    helper in the fingerprint for reused campaigns.
    """
    inputs = report_inputs(path)
    if (inputs and os.path.basename(path) == 'mutants.txt' and
            re.search(r'^# command: .*\bREUSE=0(?:\s|$)', text, re.M)):
        inputs = [item for item in inputs if item != 'scripts/inputs_hash.sh']
    return inputs


def normalized_source(path, data):
    """Drop only proven behavior-neutral annotations from method fingerprints."""
    text = data.decode(errors='surrogateescape')
    if path == 'scripts/run_apb_formal.py':
        # sys was unused by this runner; removing its import cannot change the proof command.
        text = ''.join(line for line in text.splitlines(keepends=True) if line != 'import sys\n')
    if path.startswith('tb/tests/') and path.endswith('.sv'):
        text = ''.join(line for line in text.splitlines(keepends=True) if not re.match(r'^\s*//\s*Rows:', line))
    if path == 'Makefile':
        # The regression umbrella is a separate target and does not alter the
        # recipes used by earlier evidence carriers. Ignore only its explicit
        # marked block; malformed or partial markers remain fingerprinted.
        begin = '# BEGIN REGRESSION ORCHESTRATION\n'
        end = '# END REGRESSION ORCHESTRATION\n'
        if text.count(begin) == 1 and text.count(end) == 1:
            start, stop = text.index(begin), text.index(end) + len(end)
            if start < stop:
                if text[:start].endswith('\n\n'):
                    start -= 1
                text = text[:start] + text[stop:]
        # A distinct Verilator Mdir prevents generated makefiles from retaining
        # another installation's absolute include path. The directory identity
        # does not change sources, flags, or simulator behavior, so normalize
        # only that path selection while keeping all adjacent recipe text exact.
        cache_begin = '# BEGIN VERILATOR CACHE IDENTITY\n'
        cache_end = '# END VERILATOR CACHE IDENTITY\n'
        if text.count(cache_begin) == 1 and text.count(cache_end) == 1:
            start, stop = text.index(cache_begin), text.index(cache_end) + len(cache_end)
            if start < stop:
                if text[:start].endswith('\n\n'):
                    start -= 1
                text = text[:start] + text[stop:]
        text = text.replace('-Mdir $(VLT_MDIR)', '-Mdir $(SIM_DIR)')
        text = text.replace('$(VLT_MDIR)/Vtb_$(TEST)', '$(SIM_DIR)/Vtb_$(TEST)')
        text = text.replace('/verilator-$(VLT_TOOL_ID)', '')
        text = ''.join(line for line in text.splitlines(keepends=True)
                       if '# evidence: sim REQ-NF-002' not in line)
    return text.encode(errors='surrogateescape')


def formal_makefile_projection(data):
    """Fingerprint only the Makefile settings and recipes used to launch formal jobs.

    The broad Makefile remains part of simulation, mutation and other fingerprints. Formal evidence
    depends on the formal target recipes and the small set of global settings those recipes inherit;
    changing the simulator cache, regression umbrella or another unrelated recipe must not invalidate
    a proof whose harnesses, runner, and tools are unchanged.
    """
    lines = data.decode(errors='surrogateescape').splitlines(keepends=True)
    globals_ = [line for line in lines if re.match(r'^(?:EDA|BUILD_DIR|PATH|COMMIT)\s*(?:\?=|:=|\+=|=)', line)]
    blocks, i = [], 0
    target = re.compile(r'^(?:fifo-formal|apb-formal|v1-formal):')
    while i < len(lines):
        if not target.match(lines[i]):
            i += 1
            continue
        block = [lines[i]]
        i += 1
        while i < len(lines) and (lines[i].startswith('\t') or (block[-1].rstrip().endswith('\\') and lines[i].strip())):
            block.append(lines[i])
            i += 1
        blocks.append(''.join(block))
    return ('FORMAL-MAKEFILE-V1\n' + ''.join(globals_) + '\n' + ''.join(blocks)).encode(errors='surrogateescape')


@lru_cache(maxsize=512)
def _source_fingerprint_cached(root, revision, inputs):
    formal_make = 'Makefile@formal' in inputs
    pathspecs = [item.split('@', 1)[0] for item in inputs]
    cmd = ['git', '-C', root, 'ls-tree', '-r', '-z', '--name-only', revision, '--', *pathspecs]
    names = subprocess.run(cmd, capture_output=True, check=True).stdout.split(b'\0')
    h = hashlib.sha256()
    for raw in sorted(x for x in names if x):
        name = raw.decode()
        blob = subprocess.run(['git', '-C', root, 'show', f'{revision}:{name}'], capture_output=True, check=True).stdout
        if name == 'Makefile' and formal_make:
            h.update(b'Makefile@formal\0' + formal_makefile_projection(blob) + b'\0')
        else:
            h.update(name.encode() + b'\0' + normalized_source(name, blob) + b'\0')
    return h.hexdigest()


def source_fingerprint(root, revision, inputs):
    """Memoize repeated report checks for the same Git tree and method input set."""
    return _source_fingerprint_cached(os.path.abspath(root), revision, tuple(inputs))


def selected_source_trees_equal(root, left, right, inputs):
    """Return whether Git sees identical selected source trees at two commits.

    Git's tree comparison is the authoritative fast path for an unchanged source
    set. It avoids false fingerprint drift across hosted and local Git/Python
    environments while preserving normalized fingerprints for actual selected
    changes such as evidence-tag-only edits.
    """
    pathspecs = [item.split('@', 1)[0] for item in inputs]
    result = subprocess.run(
        ['git', '-C', root, 'diff', '--quiet', '--no-ext-diff', '--no-textconv',
         left, right, '--', *pathspecs],
        capture_output=True,
    )
    if result.returncode not in (0, 1):
        raise subprocess.CalledProcessError(result.returncode, result.args, result.stdout, result.stderr)
    return result.returncode == 0


def durable_report_paths(root):
    return [os.path.join(root, DURABLE_CARRIER_DIR, name) for name in DURABLE_CARRIERS]


def durable_report_integrity(path, root, head=None):
    """Validate a retained carrier against its tracked SHA-256 manifest."""
    if root is None:
        return None
    base_dir = os.path.abspath(os.path.join(root, DURABLE_CARRIER_DIR))
    absolute = os.path.abspath(path)
    if os.path.dirname(absolute) != base_dir:
        return None
    manifest_path = os.path.join(base_dir, 'manifest.json')
    try:
        manifest = json.load(open(manifest_path))
    except (OSError, ValueError) as exc:
        return f'{manifest_path}: missing or invalid durable evidence manifest ({exc})'
    checkpoint = manifest.get('source_checkpoint', '')
    if manifest.get('schema') != 1 or not re.fullmatch(r'[0-9a-f]{40}', checkpoint):
        return f'{manifest_path}: unsupported durable evidence manifest identity'
    record = next((r for r in manifest.get('reports', []) if r.get('file') == os.path.basename(path)), None)
    if not record:
        return f'{path}: not listed in the durable evidence manifest'
    try:
        digest = hashlib.sha256(open(path, 'rb').read()).hexdigest()
    except OSError:
        return f'{path}: missing durable evidence carrier'
    if digest != record.get('sha256'):
        return f'{path}: durable evidence SHA-256 differs from manifest'
    text = rd(path)
    stamp = re.search(r'^# commit: (\S+)', text, re.M)
    if not stamp or stamp.group(1) != record.get('report_commit'):
        return f'{path}: report commit stamp differs from durable evidence manifest'
    inputs = report_source_inputs(path, text)
    if inputs is None or inputs != record.get('input_selector'):
        return f'{path}: durable evidence input selector differs from checker mapping'
    try:
        checkpoint_fingerprint = source_fingerprint(root, checkpoint, inputs)
    except (subprocess.CalledProcessError, OSError):
        return f'{path}: durable evidence source checkpoint is unavailable'
    expected_fingerprint = record.get('source_fingerprint_at_checkpoint')
    if checkpoint_fingerprint != expected_fingerprint:
        return f'{path}: durable evidence checkpoint fingerprint differs from manifest'
    if not head:
        return None
    try:
        if selected_source_trees_equal(root, checkpoint, head, inputs):
            return None
        current_fingerprint = source_fingerprint(root, head, inputs)
    except (subprocess.CalledProcessError, OSError):
        return f'{path}: durable evidence current input tree is unavailable'
    if current_fingerprint != expected_fingerprint:
        return f'{path}: durable evidence method-specific source fingerprint differs from current HEAD'
    return None


def formal_toolchain_matches(text, root):
    """Check a formal report's declared toolchain against its source-bound emitter."""
    records = re.findall(r'^# toolchain: (.+)$', text, re.M)
    if len(records) != 1 or root is None:
        return False
    source = rd(os.path.join(root, 'scripts', 'run_apb_formal.py'))
    expected = re.findall(r'^\s*"# toolchain: (.+)",\s*$', source, re.M)
    if len(expected) != 1 or records[0] != expected[0]:
        return False
    commit = re.search(r'^# commit: (\S+)$', text, re.M)
    command = re.search(r'^# command: gmake apb-formal COMMIT=(\S+)$', text, re.M)
    return bool(commit and command and commit.group(1) == command.group(1))


def formal_suite_toolchain_matches(path, text, root):
    """The v1 suite inherits its tool record from the APB sub-run it executes."""
    if os.path.basename(path) == 'apb_formal.txt':
        return formal_toolchain_matches(text, root)
    if os.path.basename(path) != 'v1_formal.txt' or root is None:
        return False
    commit = re.search(r'^# commit: (\S+)$', text, re.M)
    scope = re.search(r'^# scope: exact-source formal suite;', text, re.M)
    apb_pass = re.search(r'^apb_core: PASS exit=0$', text, re.M)
    if not (commit and scope and apb_pass):
        return False
    companion_path = os.path.join(os.path.dirname(path), 'apb_formal.txt')
    companion = rd(companion_path)
    companion_commit = re.search(r'^# commit: (\S+)$', companion, re.M)
    runner = rd(os.path.join(root, 'scripts', 'run_v1_formal.py'))
    same_runner = ('run_script("apb_core", [sys.executable, "scripts/run_apb_formal.py"])' in runner and
                   'run_sby(' in runner)
    return bool(companion_commit and companion_commit.group(1) == commit.group(1) and same_runner and
                formal_toolchain_matches(companion, root))


def report_tool_inputs_match(text, root=None):
    lines = re.findall(r'^# tools?: (.+)$', text, re.M)
    toolchains = re.findall(r'^# toolchain: (.+)$', text, re.M)
    if toolchains and not formal_toolchain_matches(text, root):
        return False
    if not lines:
        return True
    checks = (
        (r'Verilator\s+([0-9.]+)', ['verilator', '--version']),
        (r'Icarus Verilog version\s+([0-9.]+)', ['iverilog', '-V']),
        (r'Yosys\s+([0-9.]+)', ['yosys', '-V']),
    )
    for line in lines:
        for pattern, command in checks:
            m = re.search(pattern, line)
            if m:
                current = subprocess.run(command, capture_output=True, text=True).stdout
                if not tool_line_compatible(line, current, pattern):
                    return False
    return True


def tool_line_compatible(recorded, current, pattern):
    m = re.search(pattern, recorded)
    return bool(m and m.group(1) in current)


def fingerprint_selftest():
    """Prove carrier reuse across metadata edits and rejection after relevant input changes."""
    def run(repo, *args):
        return subprocess.run(['git', '-C', repo, *args], capture_output=True, text=True, check=True).stdout.strip()
    with tempfile.TemporaryDirectory() as repo:
        run(repo, 'init', '-q')
        run(repo, 'config', 'user.name', 'cut-check selftest')
        run(repo, 'config', 'user.email', 'cut-check@example.invalid')
        files = {
            'rtl/dut.sv': 'module dut; endmodule\n',
            'tb/tests/tb_uart.sv': '// Rows: REQ-FUNC-014\nmodule tb; endmodule\n',
            'tb/mutants/fault.patch': 'patch-v1\n',
            'formal/uart.sv': 'module harness; endmodule\n',
            'scripts/inputs_hash.sh': '#!/bin/sh\n# hash-v1\n',
            'Makefile': 'sim: pass -Mdir $(SIM_DIR) $(SIM_DIR)/Vtb_$(TEST)\n'
                        'apb-uart-v1: ; obj=build/apb_uart_v1/run\n'
                        '# evidence: sim REQ-NF-002\n',
            'docs/readme.md': 'draft\n',
        }
        for name, content in files.items():
            os.makedirs(os.path.dirname(os.path.join(repo, name)), exist_ok=True)
            open(os.path.join(repo, name), 'w').write(content)
        run(repo, 'add', '.')
        run(repo, 'commit', '-qm', 'baseline')
        base = run(repo, 'rev-parse', 'HEAD')
        os.makedirs(os.path.join(repo, 'build', 'reports'), exist_ok=True)
        carrier = os.path.join(repo, 'build', 'reports', 'sim_uart.txt')
        with open(carrier, 'w') as f:
            f.write(f'# command: make sim TEST=uart SEED=1\n# commit: {base}\nverdict PASS\n')
        if report_ok(carrier, base, repo) is not None:
            return False
        sim = ['rtl/', 'tb/tests/tb_uart.sv', 'Makefile']
        mutant = ['rtl/', 'tb/tests/', 'tb/mutants/', 'Makefile']
        formal = ['rtl/', 'formal/', 'Makefile']
        before = source_fingerprint(repo, base, sim)
        with open(os.path.join(repo, 'tb/tests/tb_uart.sv'), 'w') as f:
            f.write('// Rows: REQ-FUNC-022\nmodule tb; endmodule\n')
        with open(os.path.join(repo, 'Makefile'), 'w') as f:
            f.write('sim: pass -Mdir $(SIM_DIR) $(SIM_DIR)/Vtb_$(TEST)\n'
                    'apb-uart-v1: ; obj=build/apb_uart_v1/run\n'
                    '# evidence: sim REQ-NF-002 (same tested recipe)\n')
        run(repo, 'add', 'tb/tests/tb_uart.sv', 'Makefile')
        run(repo, 'commit', '-qm', 'evidence annotations only')
        metadata_head = run(repo, 'rev-parse', 'HEAD')
        if before != source_fingerprint(repo, metadata_head, sim):
            return False
        with open(os.path.join(repo, 'docs/readme.md'), 'a') as f:
            f.write('docs-only change\n')
        run(repo, 'add', 'docs/readme.md')
        run(repo, 'commit', '-qm', 'docs only')
        docs_head = run(repo, 'rev-parse', 'HEAD')
        if before != source_fingerprint(repo, docs_head, sim):
            return False
        if report_ok(carrier, docs_head, repo) is not None:
            return False
        with open(os.path.join(repo, 'Makefile'), 'a') as f:
            f.write('\n# BEGIN REGRESSION ORCHESTRATION\nregression: ; @true\n# END REGRESSION ORCHESTRATION\n')
        run(repo, 'add', 'Makefile')
        run(repo, 'commit', '-qm', 'add separate regression umbrella')
        orchestration_head = run(repo, 'rev-parse', 'HEAD')
        if report_ok(carrier, orchestration_head, repo) is not None:
            return False
        makefile_path = os.path.join(repo, 'Makefile')
        text = open(makefile_path).read()
        text = text.replace('-Mdir $(SIM_DIR)', '-Mdir $(VLT_MDIR)')
        text = text.replace('$(SIM_DIR)/Vtb_$(TEST)', '$(VLT_MDIR)/Vtb_$(TEST)')
        text = text.replace('obj=build/apb_uart_v1/run',
                            'obj=build/apb_uart_v1/run/verilator-$(VLT_TOOL_ID)')
        with open(makefile_path, 'w') as f:
            f.write(text.replace('sim: pass',
                '# BEGIN VERILATOR CACHE IDENTITY\nVLT_MDIR = tool-specific-cache\n'
                '# END VERILATOR CACHE IDENTITY\nsim: pass'))
        run(repo, 'add', 'Makefile')
        run(repo, 'commit', '-qm', 'change generated build cache directory only')
        cache_head = run(repo, 'rev-parse', 'HEAD')
        if report_ok(carrier, cache_head, repo) is not None:
            return False
        with open(os.path.join(repo, 'Makefile'), 'a') as f:
            f.write('\nsim: changed behavioral recipe\n')
        run(repo, 'add', 'Makefile')
        run(repo, 'commit', '-qm', 'change simulation recipe')
        recipe_head = run(repo, 'rev-parse', 'HEAD')
        if 'method-specific source fingerprint differs' not in (report_ok(carrier, recipe_head, repo) or ''):
            return False
        with open(os.path.join(repo, 'rtl/dut.sv'), 'a') as f:
            f.write('// changed RTL input\n')
        run(repo, 'add', 'rtl/dut.sv')
        run(repo, 'commit', '-qm', 'rtl changed')
        rtl_head = run(repo, 'rev-parse', 'HEAD')
        if source_fingerprint(repo, recipe_head, sim) == source_fingerprint(repo, rtl_head, sim):
            return False
        if 'method-specific source fingerprint differs' not in (report_ok(carrier, rtl_head, repo) or ''):
            return False
        with open(os.path.join(repo, 'tb/tests/tb_uart.sv'), 'a') as f:
            f.write('initial $display("changed test");\n')
        run(repo, 'add', 'tb/tests/tb_uart.sv')
        run(repo, 'commit', '-qm', 'test changed')
        test_head = run(repo, 'rev-parse', 'HEAD')
        if source_fingerprint(repo, rtl_head, sim) == source_fingerprint(repo, test_head, sim):
            return False
        if 'method-specific source fingerprint differs' not in (report_ok(carrier, test_head, repo) or ''):
            return False
        with open(os.path.join(repo, 'tb/mutants/fault.patch'), 'a') as f:
            f.write('changed patch\n')
        run(repo, 'add', 'tb/mutants/fault.patch')
        run(repo, 'commit', '-qm', 'patch changed')
        patch_head = run(repo, 'rev-parse', 'HEAD')
        if source_fingerprint(repo, test_head, mutant) == source_fingerprint(repo, patch_head, mutant):
            return False
        mutant_path = os.path.join(repo, 'build', 'reports', 'mutants.txt')
        if 'scripts/inputs_hash.sh' not in report_source_inputs(mutant_path, '# command: make mutants REUSE=1\n'):
            return False
        if 'scripts/inputs_hash.sh' in report_source_inputs(mutant_path, '# command: make mutants REUSE=0\n'):
            return False
        reuse_inputs = report_source_inputs(mutant_path, '# command: make mutants REUSE=1\n')
        reuse_before = source_fingerprint(repo, patch_head, reuse_inputs)
        with open(os.path.join(repo, 'scripts/inputs_hash.sh'), 'a') as f:
            f.write('# changed reuse policy\n')
        run(repo, 'add', 'scripts/inputs_hash.sh')
        run(repo, 'commit', '-qm', 'reuse hash helper changed')
        hash_head = run(repo, 'rev-parse', 'HEAD')
        if reuse_before == source_fingerprint(repo, hash_head, reuse_inputs):
            return False
        with open(os.path.join(repo, 'formal/uart.sv'), 'a') as f:
            f.write('// changed harness input\n')
        run(repo, 'add', 'formal/uart.sv')
        run(repo, 'commit', '-qm', 'harness changed')
        harness_head = run(repo, 'rev-parse', 'HEAD')
        if source_fingerprint(repo, hash_head, formal) == source_fingerprint(repo, harness_head, formal):
            return False
    return not tool_line_compatible('Verilator 5.050', 'Verilator 5.060', r'Verilator\s+([0-9.]+)')


def provenance_contract_selftest():
    """Keep report-to-input mappings and pinned formal tool records explicit."""
    global source_fingerprint
    def run(repo, *args):
        return subprocess.run(['git', '-C', repo, *args], capture_output=True, text=True, check=True).stdout.strip()
    expected = {
        'elab.txt': {'scripts/elab_check.py', 'tb/mutants/depth_any.patch', 'tb/mutants/addrw_any.patch'},
        'apb_uart_v1.txt': {'tb/v1_0/tb_apb_uart_v1.sv', 'scripts/cdc_coverage_summary.py'},
        'v1_formal.txt': {'scripts/run_v1_formal.py', 'scripts/run_apb_formal.py', 'scripts/run_fifo_formal.py'},
        'apb_formal.txt': {'formal/v1_0/apb/', 'scripts/run_apb_formal.py'},
    }
    if any(not want.issubset(set(report_inputs(name))) for name, want in expected.items()):
        return False
    if 'Makefile@formal' not in report_inputs('v1_formal.txt') or \
            'Makefile@formal' not in report_inputs('apb_formal.txt'):
        return False
    formal_make_before = (b'EDA ?= /opt/eda\nBUILD_DIR ?= build\nPATH := $(EDA)/bin:$(PATH)\n'
                          b'sim:\n\t@verilator --binary\n\napb-formal:\n\t@python3 scripts/run_apb_formal.py\n'
                          b'v1-formal:\n\t@python3 scripts/run_v1_formal.py\n')
    formal_make_unrelated = formal_make_before.replace(b'@verilator --binary', b'@verilator --coverage --binary') + \
                            b'\nregression:\n\t@python3 scripts/regression.py\n'
    formal_make_changed = formal_make_before.replace(b'@python3 scripts/run_apb_formal.py',
                                                      b'@python3 scripts/run_apb_formal.py --different')
    if formal_makefile_projection(formal_make_before) != formal_makefile_projection(formal_make_unrelated):
        return False
    if formal_makefile_projection(formal_make_before) == formal_makefile_projection(formal_make_changed):
        return False
    with tempfile.TemporaryDirectory() as root:
        os.makedirs(os.path.join(root, 'scripts'))
        os.makedirs(os.path.join(root, 'build', 'reports'))
        before = b'import os\nimport sys\ncommand = ["sby"]\n'
        after = b'import os\ncommand = ["sby"]\n'
        changed = b'import os\nimport sys\ncommand = ["different"]\n'
        if normalized_source('scripts/run_apb_formal.py', before) != normalized_source(
                'scripts/run_apb_formal.py', after):
            return False
        if normalized_source('scripts/run_apb_formal.py', before) == normalized_source(
                'scripts/run_apb_formal.py', changed):
            return False
        record = 'pinned OrbStack guest; Yosys 0.69 with read_slang; SBY 0.70'
        with open(os.path.join(root, 'scripts', 'run_apb_formal.py'), 'w') as f:
            f.write(f'    "# toolchain: {record}",\n')
        with open(os.path.join(root, 'scripts', 'run_v1_formal.py'), 'w') as f:
            f.write('run_script("apb_core", [sys.executable, "scripts/run_apb_formal.py"])\nrun_sby("cfg_mailbox")\n')
        good = f'# commit: abc123\n# command: gmake apb-formal COMMIT=abc123\n# toolchain: {record}\n'
        bad = good.replace('SBY 0.70', 'SBY 0.71')
        if not report_tool_inputs_match(good, root) or report_tool_inputs_match(bad, root):
            return False
        if formal_toolchain_matches('# commit: abc123\n', root):
            return False
        apb_path = os.path.join(root, 'build', 'reports', 'apb_formal.txt')
        v1_path = os.path.join(root, 'build', 'reports', 'v1_formal.txt')
        with open(apb_path, 'w') as f:
            f.write(good)
        v1 = '# commit: abc123\n# scope: exact-source formal suite; assumptions listed\napb_core: PASS exit=0\nverdict PASS\n'
        if not formal_suite_toolchain_matches(v1_path, v1, root):
            return False
        with open(apb_path, 'w') as f:
            f.write(good.replace('abc123', 'other'))
        if formal_suite_toolchain_matches(v1_path, v1, root):
            return False
        carrier_dir = os.path.join(root, DURABLE_CARRIER_DIR)
        os.makedirs(carrier_dir, exist_ok=True)
        for name, content in {'docs/spec.md': 'spec\n', 'docs/decisions.md': 'decisions\n',
                              'rtl/dut.sv': 'module dut; endmodule\n',
                              'rdl/gen/pkg.sv': 'package pkg; endpackage\n'}.items():
            full = os.path.join(root, name)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, 'w') as f:
                f.write(content)
        run(root, 'init', '-q')
        run(root, 'config', 'user.name', 'cut-check selftest')
        run(root, 'config', 'user.email', 'cut-check@example.invalid')
        run(root, 'add', 'docs/spec.md', 'docs/decisions.md', 'rtl/dut.sv', 'rdl/gen/pkg.sv')
        run(root, 'commit', '-qm', 'carrier source baseline')
        checkpoint = run(root, 'rev-parse', 'HEAD')
        retained_path = os.path.join(carrier_dir, 'review_nf002.txt')
        retained = f'# commit: {checkpoint}\n# evidence: review REQ-NF-002\nverdict PASS\n'
        with open(retained_path, 'w') as f:
            f.write(retained)
        retained_inputs = report_source_inputs(retained_path, retained)
        manifest = {'schema': 1, 'source_checkpoint': '86f0c7e78ed8c033c482235dff14f024bcbe5c28',
                    'reports': [{'file': 'review_nf002.txt', 'report_commit': checkpoint,
                                 'sha256': hashlib.sha256(retained.encode()).hexdigest(),
                                 'source_fingerprint_at_checkpoint': source_fingerprint(root, checkpoint, retained_inputs),
                                 'input_selector': retained_inputs}]}
        manifest['source_checkpoint'] = checkpoint
        with open(os.path.join(carrier_dir, 'manifest.json'), 'w') as f:
            json.dump(manifest, f)
        run(root, 'add', DURABLE_CARRIER_DIR)
        run(root, 'commit', '-qm', 'retain reviewed carrier')
        carrier_head = run(root, 'rev-parse', 'HEAD')
        if report_ok(retained_path, carrier_head, root) is not None:
            return False
        if not selected_source_trees_equal(root, checkpoint, carrier_head, retained_inputs):
            return False
        # Same selected Git trees must remain valid even if a hosted/local
        # fingerprint calculation disagrees across environments.
        original_source_fingerprint = source_fingerprint
        def disagree_on_head(fingerprint_root, revision, inputs):
            if revision == carrier_head:
                return 'injected environment-specific fingerprint disagreement'
            return original_source_fingerprint(fingerprint_root, revision, inputs)
        source_fingerprint = disagree_on_head
        try:
            if report_ok(retained_path, carrier_head, root) is not None:
                return False
        finally:
            source_fingerprint = original_source_fingerprint
        with open(os.path.join(root, 'docs', 'spec.md'), 'a') as f:
            f.write('behavioral contract changed\n')
        run(root, 'add', 'docs/spec.md')
        run(root, 'commit', '-qm', 'change selected review input')
        changed_head = run(root, 'rev-parse', 'HEAD')
        if selected_source_trees_equal(root, checkpoint, changed_head, retained_inputs):
            return False
        if report_ok(retained_path, changed_head, root) is None:
            return False
        with open(retained_path, 'a') as f:
            f.write('changed after manifest\n')
        if 'SHA-256 differs from manifest' not in (report_ok(retained_path, changed_head, root) or ''):
            return False
    return True


def report_ok(path, head, root=None):
    """None if the report is current and passes by its type, else the problem."""
    integrity = durable_report_integrity(path, root, head)
    if integrity:
        return integrity
    is_durable = (root is not None and
                  os.path.dirname(os.path.abspath(path)) ==
                  os.path.abspath(os.path.join(root, DURABLE_CARRIER_DIR)))
    t = rd(path)
    if not t:
        return f'{path}: missing'
    m = re.search(r'^# commit: (\S+)', t, re.M)
    if not m:
        return f'{path}: stamped nothing, not {head}'
    if m.group(1) != head and not is_durable:
        inputs = report_source_inputs(path, t)
        old = m.group(1)
        if root is None or inputs is None:
            return f'{path}: stamped {old}, not {head}'
        try:
            same_inputs = source_fingerprint(root, old, inputs) == source_fingerprint(root, head, inputs)
        except (subprocess.CalledProcessError, OSError):
            same_inputs = False
        if not same_inputs:
            return f'{path}: stamped {old}; method-specific source fingerprint differs from {head}'
        base = os.path.basename(path)
        if base in ('v1_formal.txt', 'apb_formal.txt') and not formal_suite_toolchain_matches(path, t, root):
            return f'{path}: stamped {old}; no matching same-commit formal-suite toolchain record'
        if not report_tool_inputs_match(t, root):
            return f'{path}: stamped {old}; recorded tool version differs from current tool input'
    elif is_durable:
        base = os.path.basename(path)
        if base in ('v1_formal.txt', 'apb_formal.txt') and not formal_suite_toolchain_matches(path, t, root):
            return f'{path}: no matching same-commit formal-suite toolchain record'
        if not report_tool_inputs_match(t, root):
            return f'{path}: recorded tool version differs from current tool input'
    base = os.path.basename(path)
    want = {'lint.txt': r'^LINT PASS\b', 'mutants.txt': r'^MUTANTS PASS\b', 'synth.txt': r'^RESULT PASS$'}.get(base, r'verdict PASS$')
    if not re.search(want, t, re.M):
        return f'{path}: no passing verdict'
    if base == 'synth.txt':   # a pass is complete only with both configurations, the approved limits and the final verdict
        for need, what in ((r'^DEPTH 16: LUT ', 'a DEPTH 16 line'), (r'^DEPTH 256: LUT ', 'a DEPTH 256 line'),
                           (r'^limits: .*approved by the owner', 'the approved-limits line'), (r'verdict PASS$', 'the make verdict PASS')):
            if not re.search(need, t, re.M):
                return f'{path}: incomplete: no {what}'
    if base == 'mutants.txt' and re.search(r' reused$', t, re.M):
        return f'{path}: rows reused, not rerun (a cut reruns every row, D-101)'
    return None


def rdl_release(text):
    """(MAJOR, MINOR) from the VERSION register's reset values (D-104), or the problem as a string.

    Comments and strings are removed first, and only the body of the `reg { ... } VERSION @` block is searched, at the
    fixed bit ranges, so a comment or a desc that names the fields cannot stand in for them (second read V-01)."""
    code = re.sub(r'//[^\n]*|/\*.*?\*/|"(?:[^"\\]|\\.)*"', ' ', text, flags=re.S)
    end = re.search(r'\}\s*VERSION\s*@', code)
    start = code.rfind('reg', 0, end.start()) if end else -1
    if start < 0:
        return 'no VERSION register'
    body, got = code[start:end.start()], []
    for name, rng in (('MAJOR', '15:8'), ('MINOR', '7:0')):
        m = re.search(rf'\b{name}\s*\[\s*{rng}\s*\]\s*=\s*([^;\s]+)\s*;', body)
        if not m:
            return f'no reset value for VERSION.{name}[{rng}]'
        v = re.fullmatch(r"(\d+)|0[xX]([0-9a-fA-F]+)|\d*'(?:(h)([0-9a-fA-F_]+)|(d)([0-9_]+)|(b)([01_]+))", m.group(1))
        if not v:
            return f'unreadable reset value "{m.group(1)}" of VERSION.{name}'
        base, digits = next(((v[i], v[i + 1]) for i in (3, 5, 7) if v[i]), (None, None))
        got.append(int(v[1], 10) if v[1] else int(v[2], 16) if v[2] else
                   int(digits.replace('_', ''), {'h': 16, 'd': 10, 'b': 2}[base]))
    return tuple(got)


def spec_rows(text):
    """({ID: (version, set of known methods)}, problems) from the rows of docs/spec.md, in file order."""
    probs, rows = [], {}
    for line in text.splitlines():
        m = ROW.match(line)
        if not m:
            if LOOSE.match(line):
                probs.append(f'docs/spec.md: malformed row "{line[:40]}"')
            continue
        c = [x.strip() for x in line.replace('\\|', '/').strip().strip('|').split('|')]
        if len(c) < 5:
            probs.append(f'{m.group(1)}: malformed row ({len(c)} cells)')
            continue
        stage, meths = c[3], {x.strip() for x in c[4].split(',')}
        if stage not in CUTS:
            probs.append(f'{m.group(1)}: unknown version "{stage}"')
            continue
        for x in sorted(meths - KNOWN):
            probs.append(f'{m.group(1)}: unknown method "{x}"')
        rows[m.group(1)] = (stage, meths & KNOWN)
    return rows, probs


def check(cut, root, head, clean):
    probs = []
    p = (lambda *a: os.path.join(root, *a))
    if not clean:
        probs.append('working tree not clean: a cut is made from a commit')
    rows, sprobs = spec_rows(rd(p('docs', 'spec.md')))
    probs += sprobs
    in_cut = {k: v for k, v in rows.items() if CUTS.index(v[0]) <= CUTS.index(cut)}
    if not in_cut:
        probs.append('no rows found in docs/spec.md for this cut')
    for name in ('lint.txt', 'mutants.txt', 'synth.txt'):
        e = report_ok(p('build', 'reports', name), head, root)
        if e:
            probs.append(e)
    evidence, tagged = set(), []
    for t in sorted(glob.glob(p('tb', 'tests', 'tb_*.sv'))):
        name = os.path.basename(t)[3:-3]
        es = [report_ok(p('build', 'reports', f'sim_{name}{s}.txt'), head, root) for s in ('', '_icarus')]
        es = [e for e in es if e]
        probs += es
        if not es:
            for line in open(t):
                m = re.match(r'^\s*//\s*Rows:\s*(.*)$', line)
                if m:
                    tagged += [(tok, 'sim', f'tb_{name}.sv') for tok in re.findall(TOKEN, m.group(1))]
    retained = durable_report_paths(root) if cut == 'v1.0' else []
    for r in sorted(set(glob.glob(p('build', 'reports', '*.txt')) + retained)):
        text = rd(r)
        if not re.search(r'^# evidence: ', text, re.M):
            continue
        is_retained = os.path.dirname(os.path.abspath(r)) == os.path.abspath(p(DURABLE_CARRIER_DIR))
        if is_retained:
            e = report_ok(r, head, root)
            if e:
                probs.append(e)
                continue
        if report_ok(r, head, root):
            continue
        for m in re.finditer(r'^# evidence: (\w+) (.*)$', text, re.M):
            tagged += [(tok, m.group(1), os.path.basename(r)) for tok in re.findall(TOKEN, m.group(2))]
    parts = {}
    for tok, meth, src in tagged:
        rid, _, part = tok.partition('#')
        need = SPLIT.get((rid, meth))
        if need is None and part:
            probs.append(f'{src}: {tok} names a part, but the {meth} cell of {rid} is not split (SPLIT)')
        elif need is not None and not part:
            probs.append(f'{src}: {rid} {meth} is a split cell: tag its part ({", ".join(sorted(need))}), not the row')
        elif need is not None and part not in need:
            probs.append(f'{src}: {tok}: unknown part of the {meth} cell of {rid} ({", ".join(sorted(need))})')
        elif need is not None:
            parts.setdefault((rid, meth), set()).add(part)
        else:
            evidence.add((rid, meth))
    for key, need in sorted(SPLIT.items()):
        if key in parts and parts[key] == need:
            evidence.add(key)
        elif key in parts:
            probs.append(f'{key[0]} {key[1]}: part {", ".join(sorted(need - parts[key]))} has no current evidence '
                         f'(the cell is met only by all of {", ".join(sorted(need))})')
    decisions = set(re.findall(r'^### (D-\d{3}) ', rd(p('docs', 'decisions.md')), re.M))
    gap = {}
    for line in rd(p('docs', 'cut_gaps.md')).splitlines():
        m = ROW.match(line)
        if not m:
            continue
        c = [x.strip() for x in line.strip().strip('|').split('|')]
        rid = m.group(1)
        if len(c) != 5 or not c[3] or not c[4]:
            probs.append(f'cut_gaps.md: {rid} must give method, gate, owner and reason')
        elif rid not in rows:
            probs.append(f'cut_gaps.md: {rid} is not a row of docs/spec.md')
        elif c[1] not in rows[rid][1]:
            probs.append(f'cut_gaps.md: {rid} names method "{c[1]}", which its row does not')
        elif not (c[2].isdigit() or re.fullmatch(r'limitation (D-\d{3})', c[2])):
            probs.append(f'cut_gaps.md: {rid} {c[1]}: gate must be a number or "limitation D-NNN"')
        else:
            gap[(rid, c[1])] = c[2]
    ver = rdl_release(rd(p('rdl', 'uart_regs.rdl')))
    if isinstance(ver, str):
        probs.append(f'rdl/uart_regs.rdl: {ver} (D-104)')
    elif f'v{ver[0]}.{ver[1]}' != cut:
        probs.append(f'rdl/uart_regs.rdl: VERSION reads {ver[0]}.{ver[1]}, not the cut {cut} (D-104)')
    sec = re.search(rf'^## {re.escape(cut)}\b(.*?)(?=^## |\Z)', rd(p('CHANGELOG.md')), re.M | re.S)
    if not sec:
        probs.append(f'CHANGELOG.md: no "## {cut}" section')
    lim = re.search(r'^## Limitations\n(.*)\Z', rd(p('docs', 'cut_gaps.md')), re.M | re.S)
    for x in re.findall(r'^- (.+)$', lim.group(1) if lim else '', re.M):   # each limitation reaches the CHANGELOG (I1-412)
        if sec and ' '.join(x.split()) not in ' '.join(sec.group(1).split()):
            probs.append(f'CHANGELOG.md: the {cut} section does not state the limitation "{x[:60]}..." of docs/cut_gaps.md')
    total = met = 0
    for rid, (_, meths) in sorted(in_cut.items()):
        for meth in sorted(meths):
            lifecycle = OUT_OF_SCOPE_METHODS.get((cut, rid, meth))
            if lifecycle:
                if lifecycle not in decisions:
                    probs.append(f'{rid} {meth}: version scope names missing decision {lifecycle}')
                continue
            total += 1
            g = gap.get((rid, meth))
            if (rid, meth) in evidence:
                met += 1
            elif meth in DEFINING[cut]:
                decision = APPROVED_METHOD_LIMITATIONS.get((cut, rid, meth))
                if g != (f'limitation {decision}' if decision else None) or decision not in decisions:
                    probs.append(f'{rid} {meth}: no current evidence, and {cut} requires {meth} '
                                 '(only an explicit owner-approved method lifecycle exception may stand)')
            elif g is None:
                probs.append(f'{rid} {meth}: no evidence and no gap in docs/cut_gaps.md')
            elif g.startswith('limitation'):
                if g.split()[1] not in decisions:
                    probs.append(f'{rid} {meth}: "{g}" names no decision of docs/decisions.md')
            elif int(g) <= CUT_GATE[cut]:
                probs.append(f'{rid} {meth}: gap names gate {g}, which this cut ({cut}, gate {CUT_GATE[cut]}) must close')
            if g is not None and (rid, meth) not in evidence and sec and rid not in sec.group(1):
                probs.append(f'CHANGELOG.md: the {cut} section does not list the gap {rid} {meth}')
    return probs, len(in_cut), total, met


def archive(root, head, dest):
    os.makedirs(dest, exist_ok=True)
    records = []
    candidates = sorted(glob.glob(os.path.join(root, 'build', 'reports', '*.txt'))) + durable_report_paths(root)
    archived = set()
    for r in candidates:
        name = os.path.basename(r)
        if name in archived:
            continue
        if report_ok(r, head, root) is None:
            shutil.copy(r, os.path.join(dest, name))
            archived.add(name)
            report = rd(r)
            m = re.search(r'^# commit: (\S+)', report, re.M)
            inputs = report_source_inputs(r, report)
            records.append({'report': name, 'report_commit': m.group(1) if m else None,
                            'source_fingerprint': source_fingerprint(root, head, inputs) if inputs else None,
                            'tool_lines_sha256': hashlib.sha256('\n'.join(re.findall(r'^# tools?: .+$', report, re.M)).encode()).hexdigest(),
                            'report_sha256': hashlib.sha256(open(r, 'rb').read()).hexdigest()})
    with open(os.path.join(dest, 'manifest.json'), 'w') as f:
        json.dump({'final_source_sha': head, 'reports': records}, f, indent=2, sort_keys=True)
        f.write('\n')
    return len(records)


def external_evidence_preflight(root, head, cut):
    """Fail before an expensive cut if retained external evidence is absent or stale."""
    required = EXTERNAL_REQUIRED if cut == 'v1.0' else set()
    tagged = set()
    problems = []
    for path in durable_report_paths(root) if required else []:
        error = report_ok(path, head, root)
        if error:
            problems.append(error)
            continue
        text = rd(path)
        for method, rows in re.findall(r'^# evidence: (\w+) (.*)$', text, re.M):
            tagged.update((token.partition('#')[0], method) for token in re.findall(TOKEN, rows))
    missing = sorted(required - tagged)
    problems.extend(f'{row} {method}: no valid durable external evidence' for row, method in missing)
    for problem in problems:
        print('  ' + problem)
    print(f'external evidence preflight: {"PASS" if not problems else "FAIL"} '
          f'({len(required) - len(missing)} of {len(required)} required method cells; '
          f'{len(problems)} problems)')
    return not problems


FIXTURE = {
    'docs/spec.md': '| REQ-A-001 | x | b | v0.1 | sim, assertion | c |\n| REQ-A-002 | x | b | v0.1 | script | c |\n'
                    '| REQ-A-003 | x | b | v1.0 | sim, formal | c |\n| REQ-PAR-002 | x | b | v0.1 | sim | c |\n'
                    '| REQ-FUNC-016 | x | b | v0.1 | sim | c |\n',
    'docs/decisions.md': '### D-003 — release cuts\n',
    'rdl/uart_regs.rdl': ('// release fields below\nreg { field {} X[7:0] = 3; } OTHER @ 0x18;\n'
                          'reg { field { desc = "the minor number"; } MINOR[7:0] = 1; field {} MAJOR[15:8] = 0; } '
                          'VERSION @ 0x1C;\n'),
    'docs/cut_gaps.md': '| REQ-A-001 | assertion | 8 | owner | checkers at Gate 5, cut at v0.5 |\n\n## Limitations\n\n'
                        '- REQ-X-001: the only limitation of the fixture.\n',
    'CHANGELOG.md': '## v0.1\n- limitation: REQ-A-001 assertion (Gate 8)\n- REQ-X-001: the only limitation of the\n'
                    '  fixture.\n',
    'tb/tests/tb_t.sv': '// Rows: REQ-A-001, REQ-PAR-002#offsets, REQ-FUNC-016#tx, REQ-FUNC-016#rx\nmodule tb_t; endmodule\n',
    'build/reports/sim_t.txt': '# commit: abc\nPASS 3 checks\n# exit code 0; verdict PASS\n',
    'build/reports/sim_t_icarus.txt': '# commit: abc\nPASS 3 checks\n# exit code 0; verdict PASS\n',
    'build/reports/lint.txt': '# commit: abc\nLINT PASS\n',
    'build/reports/mutants.txt': '# commit: abc\nMUTANTS PASS (every outcome as expected)\n',
    'build/reports/synth.txt': ('# commit: abc\nlimits: scripts/synth_limits.json (OI-14, approved by the owner): x\n'
                                'DEPTH 16: LUT 1\nDEPTH 256: LUT 2\nRESULT PASS\n# exit code 0; verdict PASS\n'),
    'build/reports/docs.txt': '# commit: abc\n# evidence: script REQ-A-002\n# evidence: sim REQ-PAR-002#elab\n'
                              '# exit code 0; verdict PASS\n',
}
PLANTS = [  # name, file, old, new, the problem it must give
    ('a row method with no evidence and no gap', 'docs/cut_gaps.md', '| REQ-A-001 | assertion | 8 |', '| x |',
     'REQ-A-001 assertion: no evidence and no gap'),
    ('a gap naming a gate the cut must close', 'docs/cut_gaps.md', '| 8 |', '| 5 |', 'which this cut (v0.1, gate 6) must close'),
    ('a split cell with one part missing', 'build/reports/docs.txt', '# evidence: sim REQ-PAR-002#elab\n', '',
     'REQ-PAR-002 sim: part elab has no current evidence'),
    ('a split cell with the receive part missing', 'tb/tests/tb_t.sv', ', REQ-FUNC-016#rx', '',
     'REQ-FUNC-016 sim: part rx has no current evidence'),
    ('a split cell tagged as the whole row', 'tb/tests/tb_t.sv', 'REQ-PAR-002#offsets', 'REQ-PAR-002',
     'REQ-PAR-002 sim is a split cell: tag its part (elab, offsets)'),
    ('a split cell with an unknown part', 'tb/tests/tb_t.sv', '#offsets', '#offset', 'unknown part of the sim cell'),
    ('a part tag on a row that is not split', 'tb/tests/tb_t.sv', 'REQ-A-001,', 'REQ-A-001#x,',
     'REQ-A-001#x names a part, but the sim cell of REQ-A-001 is not split'),
    ('a gap with no owner', 'docs/cut_gaps.md', '| owner |', '|  |', 'must give method, gate, owner and reason'),
    ('a gap for a row that does not exist', 'docs/cut_gaps.md', 'REQ-A-001', 'REQ-A-009', 'REQ-A-009 is not a row'),
    ('a gap for a method the row does not name', 'docs/cut_gaps.md', '| assertion |', '| board |', 'names method "board"'),
    ('a limitation naming no decision', 'docs/cut_gaps.md', '| 8 |', '| limitation D-777 |', 'names no decision'),
    ('a defining method excused by a gap', [('build/reports/docs.txt', '# evidence: script REQ-A-002\n', ''),
                                            ('docs/cut_gaps.md', '| REQ-A-001 |',
                                             '| REQ-A-002 | script | 8 | owner | later |\n| REQ-A-001 |')],
     None, None, 'REQ-A-002 script: no current evidence, and v0.1 requires script'),
    ('a malformed requirement row', 'docs/spec.md', '| REQ-A-002 | x | b | v0.1 | script | c |', '| REQ-A-002 | x |',
     'REQ-A-002: malformed row'),
    ('a verdict that only starts with PASS', 'build/reports/sim_t.txt', 'verdict PASS', 'verdict PASSED',
     'sim_t.txt: no passing verdict'),
    ('a sim report of another commit', 'build/reports/sim_t.txt', 'commit: abc', 'commit: xyz',
     'method-specific source fingerprint differs from abc'),
    ('a sim report from a dirty tree', 'build/reports/sim_t.txt', 'commit: abc', 'commit: abc-dirty', 'stamped abc-dirty'),
    ('a sim report with no stamp', 'build/reports/sim_t.txt', '# commit: abc\n', '', 'stamped nothing'),
    ('a failing sim report', 'build/reports/sim_t_icarus.txt', 'verdict PASS', 'verdict FAIL', 'sim_t_icarus.txt: no passing'),
    ('evidence claimed by a failing test', 'build/reports/sim_t_icarus.txt', 'verdict PASS', 'verdict FAIL',
     'REQ-A-001 sim: no current evidence'),
    ('a lint report that fails', 'build/reports/lint.txt', 'LINT PASS', 'LINT FAIL', 'lint.txt: no passing verdict'),
    ('a mutants report with only a verdict word elsewhere', 'build/reports/mutants.txt', 'MUTANTS PASS', 'verdict PASS',
     'mutants.txt: no passing verdict'),
    ('a synth report with limits not set', 'build/reports/synth.txt', 'RESULT PASS', 'RESULT LIMITS_NOT_SET',
     'synth.txt: no passing verdict'),
    ('a synth report without the DEPTH 256 line', 'build/reports/synth.txt', 'DEPTH 256: LUT 2\n', '',
     'synth.txt: incomplete: no a DEPTH 256 line'),
    ('a synth report without the approved limits', 'build/reports/synth.txt', 'approved by the owner', 'proposed',
     'synth.txt: incomplete: no the approved-limits line'),
    ('a mutants report with a reused row', 'build/reports/mutants.txt', 'MUTANTS PASS',
     'm  patch  t  rule-18  caught  caught reused\nMUTANTS PASS', 'mutants.txt: rows reused, not rerun'),
    ('evidence in a stale report', 'build/reports/docs.txt', 'commit: abc', 'commit: old', 'REQ-A-002 script: no current'),
    ('an unknown verify method', 'docs/spec.md', 'v0.1 | script |', 'v0.1 | scrpt |', 'unknown method "scrpt"'),
    ('an unknown version', 'docs/spec.md', 'v1.0 | sim, formal', 'v0.3 | sim, formal', 'unknown version "v0.3"'),
    ('a VERSION that names another release', 'rdl/uart_regs.rdl', 'MINOR[7:0] = 1', 'MINOR[7:0] = 5',
     'VERSION reads 0.5, not the cut v0.1'),
    ('a VERSION with no release fields', 'rdl/uart_regs.rdl', 'MAJOR[15:8] = 0;', '',
     'no reset value for VERSION.MAJOR'),
    ('a comment naming the fields ahead of a stale release',
     [('rdl/uart_regs.rdl', 'MINOR[7:0] = 1', 'MINOR[7:0] = 2'),
      ('rdl/uart_regs.rdl', '// release fields below', '// MAJOR[15:8] = 0; MINOR[7:0] = 1;')],
     None, None, 'VERSION reads 0.2, not the cut v0.1'),
    ('a desc naming the fields ahead of a stale release',
     [('rdl/uart_regs.rdl', 'MINOR[7:0] = 1', 'MINOR[7:0] = 2'),
      ('rdl/uart_regs.rdl', 'the minor number', 'MAJOR[15:8] = 0; MINOR[7:0] = 1;')],
     None, None, 'VERSION reads 0.2, not the cut v0.1'),
    ('the fields in another register ahead of a stale release',
     [('rdl/uart_regs.rdl', 'MINOR[7:0] = 1', 'MINOR[7:0] = 2'),
      ('rdl/uart_regs.rdl', 'X[7:0] = 3;', 'MAJOR[15:8] = 0; field {} MINOR[7:0] = 1;')],
     None, None, 'VERSION reads 0.2, not the cut v0.1'),
    ('a decimal reset value with a hex digit', 'rdl/uart_regs.rdl', 'MINOR[7:0] = 1', "MINOR[7:0] = 8'd1F",
     'unreadable reset value "8\'d1F" of VERSION.MINOR'),
    ('legal literal forms that must still parse (a stale release in each)', 'rdl/uart_regs.rdl',
     'MINOR[7:0] = 1; field {} MAJOR[15:8] = 0;', "MINOR [ 7:0 ] = 8'h0_2 ; field {} MAJOR[15:8] = 00;",
     'VERSION reads 0.2, not the cut v0.1'),
    ('a reset value the check cannot read', 'rdl/uart_regs.rdl', 'MINOR[7:0] = 1', 'MINOR[7:0] = 1e0',
     'unreadable reset value "1e0" of VERSION.MINOR'),
    ('no CHANGELOG section for the cut', 'CHANGELOG.md', '## v0.1', '## v0.5', 'no "## v0.1" section'),
    ('a CHANGELOG section that omits a limitation', 'CHANGELOG.md', 'only limitation of the\n  fixture', 'one limitation',
     'does not state the limitation "REQ-X-001'),
    ('a CHANGELOG section that omits a gap', 'CHANGELOG.md', 'REQ-A-001', 'the checkers', 'does not list the gap REQ-A-001'),
]


def selftest():
    def build(tmp, plant=None):
        edits = [] if not plant else plant[1] if isinstance(plant[1], list) else [plant[1:4]]
        for f, t in FIXTURE.items():
            for ef, old, new in edits:
                if ef == f:
                    assert old in t, plant[0]
                    t = t.replace(old, new)
            os.makedirs(os.path.dirname(os.path.join(tmp, f)), exist_ok=True)
            open(os.path.join(tmp, f), 'w').write(t)
    ok = True
    with tempfile.TemporaryDirectory() as tmp:
        build(tmp)
        probs, *_ = check('v0.1', tmp, 'abc', True)
        if probs:
            print('cut_check self-test: the correct fixture fails:', probs)
            ok = False
        probs, *_ = check('v0.1', tmp, 'abc', False)
        dirty = any('not clean' in x for x in probs)
    n = int(dirty)
    if not dirty:
        print('cut_check self-test: not refused: a dirty working tree')
    for plant in PLANTS:
        with tempfile.TemporaryDirectory() as tmp:
            build(tmp, plant)
            probs, *_ = check('v0.1', tmp, 'abc', True)
        if any(plant[4] in x for x in probs):
            n += 1
        else:
            print(f'cut_check self-test: "{plant[0]}" not refused for its own reason; got {probs}')
    fingerprints_ok = fingerprint_selftest()
    provenance_ok = provenance_contract_selftest()
    print('cut_check provenance self-test: ' + ('PASS' if fingerprints_ok else 'FAIL') +
          ' (metadata accepted; RTL, test, patch, harness and tool changes invalidate evidence)')
    print('cut_check report-mapping/toolchain self-test: ' + ('PASS' if provenance_ok else 'FAIL'))
    print(f'cut_check self-test: {n} of {len(PLANTS) + 1} planted errors refused, each for its own reason; '
          f'the correct fixture {"passes" if ok else "FAILS"}')
    return ok and n == len(PLANTS) + 1 and fingerprints_ok and provenance_ok


def main(argv):
    if argv == ['--selftest']:
        return 0 if selftest() else 1
    if len(argv) == 3 and argv[0] == '--preflight' and argv[1] == '--cut' and argv[2] in CUTS:
        if not selftest():
            return 1
        head = subprocess.run(['git', 'rev-parse', 'HEAD'], capture_output=True, text=True).stdout.strip()
        if not head:
            print('external evidence preflight: cannot resolve HEAD')
            return 1
        return 0 if external_evidence_preflight('.', head, argv[2]) else 1
    if len(argv) not in (2, 4) or argv[0] != '--cut' or argv[1] not in CUTS or (len(argv) == 4 and argv[2] != '--archive'):
        print(__doc__)
        return 2
    if not selftest():
        return 1
    head = subprocess.run(['git', 'rev-parse', 'HEAD'], capture_output=True, text=True).stdout.strip()
    clean = subprocess.run(['git', 'status', '--porcelain'], capture_output=True, text=True).stdout.strip() == ''
    probs, nrows, total, met = check(argv[1], '.', head, clean)
    for x in probs:
        print('  ' + x)
    print(f'cut_check {argv[1]}: {"pass" if not probs else "FAIL"} ({nrows} rows; {met} of {total} row methods with '
          f'current evidence; {len(probs)} problems)')
    if not probs and len(argv) == 4:
        print(f'archived {archive(".", head, argv[3])} current reports to {argv[3]}')
    return 0 if not probs else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
