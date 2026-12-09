#!/usr/bin/env bash
set -euo pipefail
cd /home/ubuntu/work/openmc/sweep
source "$HOME/spack/share/spack/setup-env.sh"
spack env activate m3dc1-deps
python3 - <<'PY'
import pathlib,sys,json,math,re,datetime
repo=pathlib.Path.cwd()
sys.path.insert(0,str(repo/'tools/tct_mechanism_explorer'))
import pulse_train_audit as p
job='20261208-165-native-persistent-precision-replay'
parent='20261208-164-native-retained-precision-audit'
out=repo/'validation_runs/m3dc1_tct_native_persistent_precision_165'
out.mkdir(parents=True,exist_ok=True)
r=dict(job_id=job,parent_result_job_id=parent,schema_version=1,fuel_track='fuel_agnostic_control',machine='normalized-native-M3D-C1',shot_ids=[],solver_runs=0,temporal_convergence_established=False,physical_current_calibrated=False,controller_in_loop_authority_established=False,pb11_fidelity_validated=False,ignition_or_net_power_validated=False,frozen_gates_preserved=dict(width_gain_pct_gt=.02,Jpk_change_pct_le=.1),timestamp_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),claim_boundary='Regenerated native HDF5 extraction precision only; not independent int2 parity or continuum convergence.')
cases=['baseline','same_mode_zero','neg_nominal','neg_double','pos_nominal','pos_double']
roots={ 'coarse':pathlib.Path('/mnt/compute-swarm-data/home-ubuntu/tct-native-165/coarse'),'fine':pathlib.Path('/mnt/compute-swarm-data/home-ubuntu/tct-native-165/fine')}
keys=('W_sheet','Jpk','Jint_high','Reconnected_Flux','magnetic_energy','center_abs_current','shoulder_abs_current')
original=p.H5.data
def precise(self,path,dataset):
    txt=self.text(['-m','%.17g','-y','-w','0','-d',dataset,str(path)])
    m=re.search(r'DATA \{(.*?)\}\s*\}\s*\}',txt,re.S)
    if not m: raise RuntimeError('HDF5_DATA_MISSING')
    return p.nums(m.group(1))
try:
    paths=[('coarse','validation_runs/m3dc1_tct_native_observables_157/fine_dt_native_observables_summary.json','130428a1245a2e87068456fef7df721b32ef4c7a8c20d41c9ac4712d1fc3b9e0'),('fine','validation_runs/m3dc1_tct_native_temporal_convergence_161/native_temporal_convergence_syntax_repair_summary.json','176b67027c251a64c5af3e235ac17889675ab622f4835ac82142f700b4affd40')]
    summaries={}
    for level,path,sha in paths:
        f=repo/path
        if p.sha256_file(f)!=sha: raise RuntimeError('PARENT_HASH_MISMATCH:'+level)
        summaries[level]=json.loads(f.read_text())
    import shutil
    import native_feedback_controller_audit as native
    persistent=pathlib.Path('/mnt/compute-swarm-data/home-ubuntu/tct-native-165')
    if not pathlib.Path('/mnt/compute-swarm-data').is_mount(): raise RuntimeError('PERSISTENT_VOLUME_NOT_MOUNTED')
    persistent.mkdir(parents=True,exist_ok=True)
    def disk_guard():
        free=shutil.disk_usage(persistent).free
        if free<15*1024**3: raise RuntimeError('PERSISTENT_DISK_SPACE_BELOW_15_GIB')
        return free
    r['initial_free_bytes']=disk_guard()
    for root in roots.values():
        if root.exists() and any(root.iterdir()): raise RuntimeError('EXISTING_CASES_REQUIRE_RECONCILIATION:'+str(root))
    p.install_operator()
    native.install_current_redistribution_operator()
    p.build()
    r['executable_sha256']=p.sha256_file(native.EXE)
    if r['executable_sha256']!='8282c940fe1692b3c40ed6d7ba4b56e96f7197ac0ea2b11cef109969dcb5f0ec': raise RuntimeError('NATIVE_EXECUTABLE_SHA_MISMATCH')
    r['regenerated_cases']=[]
    for level,root in roots.items():
        native.DT=.000625 if level=='coarse' else .0003125
        steps=48 if level=='coarse' else 96
        native.RUN_ROOT=root
        native.OUT=out
        root.mkdir(parents=True,exist_ok=True)
        for name,mode,amp in zip(cases,[0,4,4,4,4,4],[0.,0.,-.005,-.01,.005,.01]):
            disk_guard()
            if (root/name).exists(): raise RuntimeError('EXISTING_CASE_REQUIRES_RECONCILIATION')
            d=native.write_input(name,mode,amp,0,0.,.04,nmax_steps=steps)
            print(f'[165] {level}/{name}',flush=True)
            r['solver_runs']+=1
            native.execute(d)
            r['regenerated_cases'].append(dict(level=level,case=name,dt=native.DT,steps=steps,path=str(d),input_sha256=p.sha256_file(d/'C1input')))
            disk_guard()
    r['final_free_bytes']=disk_guard()
    r['native_outputs_persisted']=True
    missing=[]
    for level,root in roots.items():
        n=49 if level=='coarse' else 97
        for case in cases:
            for name in ['C1.h5','C1ke','C1input','run_status.txt']+[f'time_{i:03d}.h5' for i in range(n)]:
                if not (root/case/name).is_file(): missing.append(str(root/case/name))
    r['missing_count']=len(missing);r['missing_examples']=missing[:24]
    if missing:
        r['classification']='M3DC1_NATIVE_PERSISTENT_PRECISION_REPLAY_INPUTS_MISSING'
    else:
        effects={};zero={};provenance={}
        for level,root in roots.items():
            dt=.000625 if level=='coarse' else .0003125
            n=round(.03/dt)+1
            for case in cases:
                d=root/case
                if (d/'run_status.txt').read_text().strip()!='return_code=0': raise RuntimeError('BAD_RETAINED_STATUS')
                provenance[level+'/'+case]={f:p.sha256_file(d/f) for f in ['C1input','C1ke','C1.h5']+[f'time_{round(t/dt):03d}.h5' for t in [.01,.02,.03]]}
            for method in ['legacy','full_precision']:
                p.H5.data=original if method=='legacy' else precise
                rows={}
                for case in cases:
                    d=root/case
                    times=p.c1ke(d)
                    if len(times)!=n or any(abs(x['time']-i*dt)>2e-6 for i,x in enumerate(times)): raise RuntimeError('TIME_GRID_MISMATCH')
                    rows[case]={}
                    # All frames for zero equivalence; matched frames for active effects.
                    indices=range(n) if case in cases[:2] else [round(t/dt) for t in [.01,.02,.03]]
                    h=p.H5()
                    flux=h.data(d/'C1.h5','/scalars/Reconnected_Flux')
                    for i in indices:
                        x=p.profile_metrics(h,d,i)
                        k=times[i]
                        x.update(Reconnected_Flux=flux[i],magnetic_energy=k['emagp']+k['emagt']+k['emag3'])
                        if not all(math.isfinite(x[k]) for k in keys): raise RuntimeError('NONFINITE')
                        rows[case][i]=x
                tag=level+'/'+method
                zero[tag]=max(abs(rows['baseline'][i][k]-rows['same_mode_zero'][i][k]) for i in range(n) for k in keys)
                effects[tag]={}
                for t in [.01,.02,.03]:
                    i=round(t/dt);b=rows['same_mode_zero'][i]
                    for case in cases[2:]:
                        x=rows[case][i]
                        effects[tag][f'{t:.2f}/{case}']={name:100*(x[k]-b[k])/max(abs(b[k]),1e-300) for name,k in [('width_gain_pct','W_sheet'),('Jpk_change_pct','Jpk')]}
        r.update(effects=effects,zero_equivalence=zero,retained_hashes=provenance)
        expected={}
        for f in summaries['coarse']['matched_frames']:
            for c,v in f['cases'].items(): expected['coarse',f"{f['time']:.2f}/{c}"]={k:v[k] for k in ['width_gain_pct','Jpk_change_pct']}
        for v in summaries['fine']['comparisons']: expected['fine',f"{v['time']:.2f}/{v['case']}"]={k:x['fine'] for k,x in v['effect'].items()}
        r['legacy_max_abs_effect_replay_error']=max(abs(effects[l+'/legacy'][c][k]-v) for (l,c),e in expected.items() for k,v in e.items())
        if r['legacy_max_abs_effect_replay_error']>1e-10: raise RuntimeError('LEGACY_REPLAY_MISMATCH')
        r['extraction_effect_deltas']={l:{c:{k:effects[l+'/full_precision'][c][k]-v for k,v in e.items()} for c,e in effects[l+'/legacy'].items()} for l in roots}
        r['consistency_counts']={}
        for m in ['legacy','full_precision']:
            a=effects['coarse/'+m];b=effects['fine/'+m]
            r['consistency_counts'][m]={k:sum(max(abs(a[c][k]),abs(b[c][k]))>1e-12 and abs(a[c][k]-b[c][k])/max(abs(a[c][k]),abs(b[c][k]),1e-12)<=.25 for c in a) for k in ['width_gain_pct','Jpk_change_pct']}
        r['full_precision_gate_crossings']={l:sum(v['width_gain_pct']>.02 and v['Jpk_change_pct']<=.1 for v in effects[l+'/full_precision'].values()) for l in roots}
        r['classification']='M3DC1_NATIVE_PERSISTENT_PRECISION_REPLAY_COMPLETE' if max(zero.values())<=1e-12 else 'M3DC1_NATIVE_PERSISTENT_PRECISION_REPLAY_ZERO_EQUIVALENCE_FAILED'
except Exception as e:
    r['classification']='M3DC1_NATIVE_PERSISTENT_PRECISION_REPLAY_PIPELINE_BLOCKED'
    r['pipeline_error']=type(e).__name__+': '+str(e)
finally:
    p.H5.data=original
    target=out/'summary.json';tmp=out/'summary.tmp'
    tmp.write_text(json.dumps(r,indent=2,sort_keys=True,allow_nan=False)+'\n');tmp.replace(target)
    print(json.dumps(r,indent=2,sort_keys=True))
if 'pipeline_error' in r: sys.exit(1)
PY
