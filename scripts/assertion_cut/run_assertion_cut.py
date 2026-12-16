#!/usr/bin/env python3
"""Draft source-bound assertion cut gate. Pilot with --case; full run requires clean Git HEAD."""
import argparse, hashlib, json, re, shutil, subprocess, tempfile
from pathlib import Path

ASSETS = Path(__file__).resolve().parent
RTL = ['apb_uart','uart_baud','uart_fifo','uart_receiver','uart_regs','uart_rst_sync','uart_sync2','uart_transmitter']
def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def run(cmd, cwd, log):
    with log.open('w') as f:
        return subprocess.run(cmd, cwd=cwd, stdout=f, stderr=subprocess.STDOUT).returncode
def norm(s): return re.sub(r'^FAIL \d+ ', 'FAIL ', s.strip())
def main():
    ap=argparse.ArgumentParser(); ap.add_argument('--root',type=Path,required=True); ap.add_argument('--case',action='append'); ap.add_argument('--report',type=Path); a=ap.parse_args(); root=a.root.resolve()
    cases=json.loads((ASSETS/'cases.json').read_text()); assert len(cases)==len({c['property'] for c in cases})==62
    declarations={}
    for p in (root/'assertions').glob('row_sva_*.svh'):
        for name in re.findall(r'\b(a_\w+)\s*:\s*assert\s+property',p.read_text()):
            if name in declarations: raise SystemExit('duplicate property '+name)
            declarations[name]=p.name
    case_properties={c['property'] for c in cases}
    recovered={name for name,source in declarations.items() if source!='row_sva_if.svh'}
    if recovered!=case_properties: raise SystemExit('62-property inventory mismatch')
    if {name for name,source in declarations.items() if source=='row_sva_if.svh'}!={f'a_if{i:03d}' for i in range(1,14)}:
        raise SystemExit('IF assertion inventory mismatch')
    for c in cases:
        if digest(ASSETS/c['patch'])!=c['sha256']: raise SystemExit('patch hash mismatch '+c['property'])
    selected=[c for c in cases if not a.case or c['property'] in a.case]
    if a.case and len(selected)!=len(set(a.case)): raise SystemExit('unknown case')
    if a.report and a.case: raise SystemExit('pilot cannot emit a release report')
    commit=None
    if a.report:
        commit=subprocess.check_output(['git','rev-parse','--short','HEAD'],cwd=root,text=True).strip()
        dirty=subprocess.check_output(['git','status','--porcelain'],cwd=root,text=True)
        if dirty: raise SystemExit('release report requires clean source')
        try: rel=ASSETS.relative_to(root)
        except ValueError: raise SystemExit('release assets must be inside the source tree') from None
        subprocess.run(['git','ls-files','--error-unmatch',str(rel)],cwd=root,stdout=subprocess.DEVNULL,check=True)
    work=Path(tempfile.mkdtemp(prefix='uart_assert_cut_')); print('logs',work,flush=True)
    # All commands use isolated copies for DUT plants and vector output.
    for name in ['tb','assertions','rdl','scripts']:(work/name).symlink_to(root/name,target_is_directory=True)
    rc=run(['python3','scripts/apb_slave_model.py','--export','build/vectors'],work,work/'vectors.log')
    if rc: raise SystemExit('vector export failed')
    def build(scope, case):
        d=work/case;d.mkdir();shutil.copytree(root/'rtl',d/'rtl');
        if case not in ('clean_D16','clean_D256'):
            c=next(x for x in selected if x['property']==case)
            if run(['patch','--batch','--forward','--fuzz=0','-p1','-i',str(ASSETS/c['patch'])],d,d/'patch.log'): raise SystemExit('patch failed '+case)
        wrapper=d/'tb_apb_uart.sv'; shutil.copyfile(ASSETS/('d256_wrapper.sv' if scope=='D256' else 'd16_wrapper.sv'),wrapper); obj=d/'obj'
        cmd=['verilator','--binary','--timing','--timescale','1ns/1ps','--no-sched-zero-delay','--assert','--build-jobs','2','-MAKEFLAGS','OPT_FAST=-O0','-MAKEFLAGS','OPT_SLOW=-O0','-MAKEFLAGS','OPT_GLOBAL=-O0','-Wall','-Itb/common','-Iassertions','tb/common/tb.vlt','-DSVA_ONLY','--top-module','tb_apb_uart','-Mdir',str(obj),'rdl/gen/uart_regs_pkg.sv',str(wrapper)]+[str(d/'rtl'/(x+'.sv')) for x in RTL]
        if run(cmd,work,d/'build.log'): raise SystemExit('build failed '+case)
        return d,obj
    for scope in sorted({c['scope'] for c in selected}):
        d,obj=build(scope,'clean_'+scope)
        if run([str(obj/'Vtb_apb_uart'),'+seed=1'],work,d/'sim.log'): raise SystemExit('clean failed '+scope)
        if not re.search(r'^PASS\b',(d/'sim.log').read_text(),re.M): raise SystemExit('clean PASS absent '+scope)
        shutil.rmtree(obj)
    results=[]
    for c in selected:
        prop=c['property'];d,obj=build(c['scope'],prop)
        if c['format']:
            # Preserve the exact generated comparison; add a marker inside its failure branch.
            needle=',"'+c['format']+'"'; matches=[p for p in obj.glob('*.cpp') if needle in p.read_text()]
            if len(matches)!=1: raise SystemExit('ambiguous generated branch '+prop)
            p=matches[0];s=p.read_text();idx=s.index(needle);start=s.rfind('VL_SFORMAT_NX(',0,idx)
            if start<0 or idx-start>=180: raise SystemExit('unexpected generated branch '+prop)
            p.write_text('#include <cstdio>\n'+s[:start]+'{ static bool reported=false; if (!reported) { std::fputs("ATTRIBUTED_SVA_FAILURE '+prop+'\\n", stdout); reported=true; } }\n'+s[start:])
            if run(['make','-f','Vtb_apb_uart.mk','-j2','OPT_FAST=-O0','OPT_SLOW=-O0','OPT_GLOBAL=-O0'],obj,d/'instrument_build.log'): raise SystemExit('instrument build failed '+prop)
            args=['+seed=1']
        else: args=['+seed=1','+stop_row='+c['requirement']]
        rc=run([str(obj/'Vtb_apb_uart'),*args],work,d/'sim.log');log=(d/'sim.log').read_text(); lines=[norm(x) for x in log.splitlines() if x.startswith('FAIL ')]
        if c['format']: ok=('ATTRIBUTED_SVA_FAILURE '+prop) in log and rc!=0
        elif prop=='a_f023': ok=rc!=0 and c['diagnostic'] in lines
        else: ok=rc!=0 and c['diagnostic'] in lines
        if not ok: raise SystemExit('intended diagnostic absent '+prop)
        results.append({'property':prop,'requirement':c['requirement'],'scope':c['scope'],'patch_sha256':c['sha256'],'sim_exit':rc,'instrumented':bool(c['format'])});print(prop,'PASS',flush=True)
        shutil.rmtree(obj)
    (work/'results.json').write_text(json.dumps(results,indent=2)+'\n')
    if a.report:
        evidence=a.report.parent/'assertion_cut_details'
        if evidence.exists(): shutil.rmtree(evidence)
        evidence.mkdir(parents=True)
        for log in work.rglob('*.log'):
            dest=evidence/log.relative_to(work)
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(log,dest)
        shutil.copyfile(work/'results.json',evidence/'results.json')
        (evidence/'source.json').write_text(json.dumps({'commit':commit,'assets_sha256':{p.name:digest(p) for p in sorted(ASSETS.iterdir()) if p.is_file()}},indent=2)+'\n')
    if a.report:
        # All declared properties passed on the current source. Tags are emitted only here.
        rows=sorted({c['requirement'] for c in selected});a.report.parent.mkdir(parents=True,exist_ok=True)
        a.report.write_text('# commit: '+commit+'\n# evidence: assertion '+', '.join(rows)+'\nverdict PASS\n')
    print('PASS',len(results),'properties',flush=True)
if __name__=='__main__': main()
