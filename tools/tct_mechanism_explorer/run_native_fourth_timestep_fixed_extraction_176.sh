#!/usr/bin/env bash
set -euo pipefail
cd /home/ubuntu/work/openmc/sweep
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
"${TCT_PYTHON:-$HOME/work/openmc/sweep/.venv-dudson/bin/python}" - <<'PY'
import ast, hashlib, json, math, pathlib, re, shutil, subprocess, sys
import numpy as np
import h5py

repo=pathlib.Path.cwd()
sys.path.insert(0,str(repo/'tools/tct_mechanism_explorer'))
import pulse_train_audit as p
import native_feedback_controller_audit as native
job='20261231-176-native-fourth-timestep-fixed-extraction-retry'
parent_job='20261221-174-native-fourth-timestep-fixed-extraction'
out=repo/'validation_runs/m3dc1_tct_native_fourth_timestep_176'
out.mkdir(parents=True,exist_ok=True)
root=pathlib.Path('/mnt/compute-swarm-data/home-ubuntu/tct-native-176/fourth')
dt,steps=.000078125,384
cases=[('baseline',0,0.),('same_mode_zero',4,0.),('neg_double',4,-.01)]
matched=(.01,.02,.03)
expected_exe='8282c940fe1692b3c40ed6d7ba4b56e96f7197ac0ea2b11cef109969dcb5f0ec'
r=dict(schema_version=1,job_id=job,parent_result_job_id=parent_job,
       fuel_track='fuel_agnostic_control',machine='normalized-native-M3D-C1',
       shot_ids=[],solver_runs=0,dt=dt,steps=steps,frames={},effects={},
       zero_equivalence={},retained_hashes={},native_cases=[],
       frozen_gates=dict(width_gain_pct_gt=.02,Jpk_change_pct_le=.1,
                         zero_equivalence_abs_le=1e-12,pairwise_relative_consistency_le=.25),
       temporal_convergence_established=False,peak_current_certified=False,
       controller_in_loop_authority_established=False,physical_current_calibrated=False,
       pb11_fidelity_validated=False,ignition_or_net_power_validated=False,
       width_gate_crossings_promoted=0,
       claim_boundary='Focused fourth timestep for strongest refined width case only. Same clipped 64/96/128 quadrature and approximate adaptive peak bounds; no continuum or full-case convergence, directed-rounding certificate, physical calibration, closed-loop authority, or gate promotion.')
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
def pin(rel,expected):
    path=repo/rel
    actual=subprocess.check_output(['git','hash-object',str(path)],text=True).strip()
    if actual!=expected: raise RuntimeError('PIN_MISMATCH:'+rel)
    return path
def defs(path,names,namespace):
    source=path.read_text()
    if path.suffix=='.sh': source=source.split("<<'PY'\n",1)[1].rsplit('\nPY',1)[0]
    tree=ast.parse(source)
    nodes=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in names]
    if {n.name for n in nodes}!=set(names): raise RuntimeError('EXTRACTOR_DEFINITION_MISSING')
    exec(compile(ast.Module(body=nodes,type_ignores=[]),str(path),'exec'),namespace)
def space():
    free=shutil.disk_usage(root.parent).free
    if free<15*1024**3: raise RuntimeError('PERSISTENT_DISK_SPACE_BELOW_15_GIB')
    return free
def normalized_input(path):
    # Require all input text except the two intended timestep settings to match.
    s=path.read_text()
    for key in ('dt','ntimemax'):
        s,n=re.subn(r'(?im)^(\s*'+key+r'\s*=)[^\r\n!]*',r'\1 <refinement>',s)
        if n!=1: raise RuntimeError('INPUT_KEY_COUNT:'+key)
    return s
def relative(a,b):
    return abs(a-b)/max(abs(a),abs(b),1e-12)
def disjoint(a,b):
    return a[1]<b[0] or b[1]<a[0]
try:
    prior=json.loads(pin('validation_runs/m3dc1_tct_native_residual_integration_173/summary.json','414f4112ba27424362b02a485544d40fb771bc5e').read_text())
    assert prior['job_id']=='20261220-173-native-residual-integration' and prior['classification']=='M3DC1_NATIVE_RESIDUAL_INTEGRATION_DIAGNOSTIC_COMPLETE'
    width=json.loads(pin('validation_runs/m3dc1_tct_native_quadrature_stability_170/summary.json','221d8ba7facb3ff1fd5b2f48c121a9c04a52a32a').read_text())
    peak=json.loads(pin('validation_runs/m3dc1_tct_native_adaptive_peak_bound_172b/summary.json','5bcf856aac932ba1fec706858a208030c6e8dbdb').read_text())
    oldroot=pathlib.Path('/mnt/compute-swarm-data/home-ubuntu/tct-native-166/refined')
    old=json.loads(pin('validation_runs/m3dc1_tct_native_third_timestep_166/summary.json','e51c70d2c625a78fecdec3d82d14241a8e969043').read_text())
    assert old['executable_sha256']==expected_exe and old['native_outputs_persisted']
    assert old['classification']=='M3DC1_NATIVE_THIRD_TIMESTEP_DIAGNOSTIC_COMPLETE'
    assert width['classification']=='M3DC1_NATIVE_QUADRATURE_STABILITY_DIAGNOSTIC_COMPLETE'
    assert peak['classification']=='M3DC1_NATIVE_ADAPTIVE_PEAK_BOUND_DIAGNOSTIC_COMPLETE'
    assert width['verified_frames']==peak['verified_frames']==54
    for key in ('width_gain_pct_gt','Jpk_change_pct_le','zero_equivalence_abs_le'):
        assert width['frozen_gates'][key]==r['frozen_gates'][key]==peak['frozen_gates'][key]
    src=pin('validation_runs/m3dc1_tct_native_quadrature_168/diagnostic_source.py','106b915b9754868b221f5bc0157193fde1476254')
    quad=pin('tools/tct_mechanism_explorer/run_native_quadrature_stability_170.sh','2b24cfc4e739aae1fcf345168ec8ca4fe3b2c6bb')
    bound=pin('tools/tct_mechanism_explorer/run_native_adaptive_peak_bound_172.sh','d636006cde74fd4ec09607c98e74cc21aba8ca51')
    ns={'np':np,'h5py':h5py,'math':math,'p':p,
        'MI':np.array([0,1,0,2,1,0,3,2,1,0,4,3,2,1,0,5,3,2,1,0]),
        'NI':np.array([0,0,1,0,1,2,0,1,2,3,0,1,2,3,4,0,2,3,4,5])}
    ns['ns']=ns
    defs(src,{'metrics','effect'},ns)
    defs(quad,{'clip','audit'},ns)
    # Separate namespaces so that the exact clipping implementation of each
    # historical extraction is retained instead of one replacing the other.
    bn=dict(ns)
    defs(bound,{'clip','children','mul','patch_bound','frame'},bn)
    r['extractor_sha256']={str(f.relative_to(repo)):sha(f) for f in (src,quad,bound)}
    if not pathlib.Path('/mnt/compute-swarm-data').is_mount():
        raise RuntimeError('PERSISTENT_VOLUME_NOT_MOUNTED')
    root.mkdir(parents=True,exist_ok=True)
    r['initial_free_bytes']=space()
    if any(root.iterdir()): raise RuntimeError('EXISTING_176_CASES_REQUIRE_RECONCILIATION')
    for case,_,_ in cases:
        for fn in ('C1input','time_064.h5','time_128.h5','time_192.h5'):
            if sha(oldroot/case/fn)!=old['retained_hashes'][case][fn]:
                raise RuntimeError('REFINED_RETAINED_HASH_MISMATCH:'+case+'/'+fn)
    p.install_operator()
    native.install_current_redistribution_operator()
    p.build()
    r['executable_sha256']=p.sha256_file(native.EXE)
    if r['executable_sha256']!=expected_exe: raise RuntimeError('NATIVE_EXECUTABLE_SHA_MISMATCH')
    native.DT=dt
    native.RUN_ROOT=root
    native.OUT=out
    times={}
    # Write and verify all inputs before starting any solver.
    for case,source,amp in cases:
        d=native.write_input(case,source,amp,0,0.,.04,nmax_steps=steps)
        if normalized_input(d/'C1input')!=normalized_input(oldroot/case/'C1input'):
            raise RuntimeError('UNEXPECTED_INPUT_CHANGE:'+case)
        launch=d/'launch_command.sh'
        original=launch.read_text()
        if original.count('timeout 1200s mpirun')!=1:
            raise RuntimeError('UNEXPECTED_LAUNCH_COMMAND')
        launch.write_text(original.replace('timeout 1200s mpirun','timeout 3600s mpirun'))
    for case,_,_ in cases:
        space()
        d=root/case
        print('[176] solve '+case,flush=True)
        r['solver_runs']+=1
        native.execute(d)
        assert (d/'run_status.txt').read_text().strip()=='return_code=0'
        row=p.c1ke(d)
        if len(row)!=steps+1 or any(abs(v['time']-i*dt)>2e-6 for i,v in enumerate(row)):
            raise RuntimeError('TIME_GRID_OR_FRAME_COUNT_MISMATCH:'+case)
        times[case]=row
        for i in range(steps+1):
            if not (d/f'time_{i:03d}.h5').is_file():
                raise RuntimeError('FRAME_MISSING:'+case+'/'+str(i))
        r['retained_hashes'][case]={fn:sha(d/fn) for fn in ['C1input','C1ke','C1.h5']+[f'time_{round(t/dt):03d}.h5' for t in matched]}
        r['native_cases'].append(dict(case=case,path=str(d),steps=steps,dt=dt))
    # Full-grid zero-drive equivalence of mesh and toroidal-current coefficient
    # arrays, plus available energy/flux scalars. Fixed extraction also checked below.
    zero=0.
    for i in range(steps+1):
        fn=f'time_{i:03d}.h5'
        with h5py.File(root/'baseline'/fn,'r') as a,h5py.File(root/'same_mode_zero'/fn,'r') as b:
            for name in ('mesh/elements','fields/jphi'):
                x=a[name][:].astype(float);y=b[name][:].astype(float)
                assert x.shape==y.shape and np.isfinite(x).all() and np.isfinite(y).all()
                zero=max(zero,float(np.max(abs(x-y))))
        for key in ('emagp','emagt','emag3'):
            x=times['baseline'][i][key];y=times['same_mode_zero'][i][key]
            assert math.isfinite(x) and math.isfinite(y)
            zero=max(zero,abs(x-y))
    with h5py.File(root/'baseline/C1.h5','r') as a,h5py.File(root/'same_mode_zero/C1.h5','r') as b:
        x=a['scalars/Reconnected_Flux'][:].astype(float);y=b['scalars/Reconnected_Flux'][:].astype(float)
        assert x.shape==y.shape and x.size>=steps+1 and np.isfinite(x).all() and np.isfinite(y).all()
        zero=max(zero,float(np.max(abs(x-y))))
    r['zero_equivalence_full_grid_max_abs']=zero
    if zero>1e-12: raise RuntimeError('FULL_GRID_ZERO_EQUIVALENCE_FAILED')
    for t in matched:
        key=f'{t:.2f}'; group='refined/'+key;fn=f'time_{round(t/dt):03d}.h5'
        q={};b={}
        for case,_,_ in cases:
            f=root/case/fn
            q[case]=ns['audit'](f)
            b[case]=bn['frame'](f,q[case]['128']['Jpk'],0)
            b[case]['target_met']=bool(b[case]['target_met'])
        zeromax=max(abs(q['baseline'][n][k]-q['same_mode_zero'][n][k])
                    for n in ('64','96','128') for k in ('W_sheet','Jpk','integrated_abs_current'))
        zeromax=max(zeromax,max(abs(b['baseline'][k]-b['same_mode_zero'][k])
                     for k in ('sampled_lower','bernstein_upper','coefficient_half_ulp_bound_max')))
        r['zero_equivalence'][key]=zeromax
        assert zeromax<=1e-12
        effects={n:ns['effect'](q['neg_double'][n],q['same_mode_zero'][n]) for n in ('64','96','128')}
        oldw=[width['effects'][group][n]['neg_double']['width_gain_pct'] for n in ('64','96','128')]
        neww=[effects[n]['width_gain_pct'] for n in ('64','96','128')]
        ow=[min(oldw),max(oldw)];nw=[min(neww),max(neww)]
        z=b['same_mode_zero'];f=b['neg_double']
        assert z['sampled_lower']>0
        pj=[100*(f['sampled_lower']/z['bernstein_upper']-1),
            100*(f['bernstein_upper']/z['sampled_lower']-1)]
        op=peak['peak_effect_interval_pct'][group]['neg_double']
        oj=[op['lower'],op['upper']]
        fine=width['effects']['fine/'+key]['128']['neg_double']['width_gain_pct']
        d1=oldw[-1]-fine;d2=neww[-1]-oldw[-1]
        r['frames'][key]={'quadrature':q,'approx_peak':b}
        r['effects'][key]=dict(order_effects=effects,refined_width_empirical_range_pct=ow,
           fourth_width_empirical_range_pct=nw,width_ranges_disjoint=disjoint(ow,nw),
           width_order128_relative_difference=relative(neww[-1],oldw[-1]),
           width_order128_pairwise_consistent=relative(neww[-1],oldw[-1])<=.25,
           fine_to_refined_width_difference_pct=d1,refined_to_fourth_width_difference_pct=d2,
           refinement_difference_decreased=abs(d2)<abs(d1),
           observed_order_if_valid=math.log2(abs(d1/d2)) if d1*d2>0 and abs(d1)>abs(d2)>1e-12 else None,
           refined_Jpk_approx_interval_pct=oj,fourth_Jpk_approx_interval_pct=pj,
           Jpk_approx_intervals_disjoint=disjoint(oj,pj),
           diagnostic_gate_crossing=min(neww)>.02 and pj[1]<=.1)
        print('[176] fixed extraction '+key+' PASS',flush=True)
    r['native_outputs_persisted']=True
    r['final_free_bytes']=space()
    r['classification']='M3DC1_NATIVE_FOURTH_TIMESTEP_FIXED_EXTRACTION_DIAGNOSTIC_COMPLETE'
except Exception as exc:
    r['classification']='M3DC1_NATIVE_FOURTH_TIMESTEP_FIXED_EXTRACTION_PIPELINE_BLOCKED'
    r['pipeline_error']=type(exc).__name__+': '+str(exc)
finally:
    tmp=out/'summary.tmp'
    tmp.write_text(json.dumps(r,indent=2,sort_keys=True,allow_nan=False)+'\n')
    tmp.replace(out/'summary.json')
if 'pipeline_error' in r: raise RuntimeError(r['pipeline_error'])
PY
