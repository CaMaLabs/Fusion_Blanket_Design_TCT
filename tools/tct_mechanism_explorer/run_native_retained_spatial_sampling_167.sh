#!/usr/bin/env bash
set -euo pipefail
cd /home/ubuntu/work/openmc/sweep
source "$HOME/spack/share/spack/setup-env.sh"
spack env activate m3dc1-deps
python3 - <<'PY'
import pathlib,sys,json,math,re,datetime,subprocess
repo=pathlib.Path.cwd()
sys.path.insert(0,str(repo/'tools/tct_mechanism_explorer'))
import pulse_train_audit as p
out=repo/'validation_runs/m3dc1_tct_native_retained_spatial_sampling_167'
out.mkdir(parents=True,exist_ok=True)
r=dict(schema_version=1,job_id='20261209-167-native-retained-spatial-sampling',parent_result_job_id='20261209-166-native-third-timestep-convergence',fuel_track='fuel_agnostic_control',machine='normalized-native-M3D-C1',shot_ids=[],solver_runs=0,temporal_convergence_established=False,physical_current_calibrated=False,controller_in_loop_authority_established=False,pb11_fidelity_validated=False,ignition_or_net_power_validated=False,frozen_gates_preserved=dict(width_gain_pct_gt=.02,Jpk_change_pct_le=.1,zero_equivalence_abs_le=1e-12,relative_consistency_le=.25),claim_boundary='Retained element-centroid sampling sensitivity only; not mesh convergence or independent quadrature. Alternative estimators cannot establish frozen gate passes.',timestamp_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
def load(path,sha):
    f=repo/path
    if subprocess.check_output(['git','hash-object',str(f)],text=True).strip()!=sha: raise RuntimeError('SUMMARY_HASH_MISMATCH:'+path)
    return json.loads(f.read_text())
def precise(self,path,dataset):
    txt=self.text(['-m','%.17g','-y','-w','0','-d',dataset,str(path)])
    m=re.search(r'DATA \{(.*?)\}\s*\}\s*\}',txt,re.S)
    if not m: raise RuntimeError('HDF5_DATA_MISSING')
    return p.nums(m.group(1))
def metrics(rows):
    mass=math.fsum(w*a for z,w,a in rows)
    if mass<=0: raise RuntimeError('EMPTY_WEIGHTED_ROI')
    c=math.fsum(z*w*a for z,w,a in rows)/mass
    return dict(W_sheet=2.354820045*math.sqrt(math.fsum((z-c)**2*w*a for z,w,a in rows)/mass),Jpk=max(a for z,w,a in rows))
def sample(path):
    h=p.H5()
    e=h.matrix(path,'/mesh/elements')
    j=h.matrix(path,'/fields/jphi')
    if len(e)!=len(j): raise RuntimeError('ELEMENT_FIELD_LENGTH_MISMATCH')
    if not all(math.isfinite(v) for a,b in zip(e,j) for v in (a[2],a[4],a[5],b[0])): raise RuntimeError('NONFINITE_FIELD')
    rows=[(a[4],a[5],max(a[2],0.),abs(b[0])) for a,b in zip(e,j)]
    result={}
    for scale in (.9,1.,1.1):
        sel=[(z,w,a) for x,z,w,a in rows if abs(x-p.R_CENTER)<=p.R_BAND*scale]
        result['roi_'+str(scale)]=metrics(sel)
    # Deterministic leave-one-spatial-stratum-out sensitivity, not a new gate.
    sel=sorted([(z,w,a) for x,z,w,a in rows if abs(x-p.R_CENTER)<=p.R_BAND])
    for k in range(4):
        result['omit_'+str(k)]=metrics([v for i,v in enumerate(sel) if i%4!=k])
    return result
original=p.H5.data
try:
    a=load('validation_runs/m3dc1_tct_native_persistent_precision_165/summary.json','14fa5db89ce0ec20fb021d894eb52754424763d5')
    b=load('validation_runs/m3dc1_tct_native_third_timestep_166/summary.json','e51c70d2c625a78fecdec3d82d14241a8e969043')
    if a['classification']!='M3DC1_NATIVE_PERSISTENT_PRECISION_REPLAY_COMPLETE' or b['classification']!='M3DC1_NATIVE_THIRD_TIMESTEP_DIAGNOSTIC_COMPLETE': raise RuntimeError('PARENT_CLASSIFICATION_MISMATCH')
    if max(a['zero_equivalence'].values())>1e-12 or b['zero_equivalence_max_abs']>1e-12: raise RuntimeError('PARENT_ZERO_FAILED')
    if not pathlib.Path('/mnt/compute-swarm-data').is_mount(): raise RuntimeError('PERSISTENT_VOLUME_NOT_MOUNTED')
    p.H5.data=precise
    effects={};zero={};replay=[];checked=0
    cases=['baseline','same_mode_zero','neg_nominal','neg_double','pos_nominal','pos_double']
    for level,dt in [('coarse',.000625),('fine',.0003125),('refined',.00015625)]:
        root=pathlib.Path('/mnt/compute-swarm-data/home-ubuntu')/('tct-native-166' if level=='refined' else 'tct-native-165')/level
        expected=b['effects_refined_full_precision'] if level=='refined' else a['effects'][level+'/full_precision']
        effects[level]={};zero[level]={}
        for t in (.01,.02,.03):
            i=round(t/dt);fn=f'time_{i:03d}.h5';rows={}
            for c in cases:
                hashes=b['retained_hashes'][c] if level=='refined' else a['retained_hashes'][level+'/'+c]
                path=root/c/fn
                if p.sha256_file(path)!=hashes[fn]: raise RuntimeError('RETAINED_HASH_MISMATCH:'+str(path))
                checked+=1
                rows[c]=sample(path)
            for method in rows['baseline']:
                zero[level][f'{t:.2f}/{method}']=max(abs(rows['baseline'][method][k]-rows['same_mode_zero'][method][k]) for k in ('W_sheet','Jpk'))
                dest=effects[level].setdefault(method,{})
                for c in cases[2:]:
                    v={name:100*(rows[c][method][k]-rows['same_mode_zero'][method][k])/max(abs(rows['same_mode_zero'][method][k]),1e-300) for name,k in [('width_gain_pct','W_sheet'),('Jpk_change_pct','Jpk')]}
                    key=f'{t:.2f}/{c}';dest[key]=v
                    if method=='roi_1.0': replay.extend(abs(v[k]-expected[key][k]) for k in v)
    r.update(effects=effects,zero_equivalence=zero,verified_frames=checked,canonical_replay_max_abs_error=max(replay))
    if max(replay)>1e-10: raise RuntimeError('CANONICAL_REPLAY_MISMATCH')
    if max(v for z in zero.values() for v in z.values())>1e-12: raise RuntimeError('ZERO_EQUIVALENCE_FAILED')
    r['consistency']={}
    for method in effects['coarse']:
        r['consistency'][method]={}
        for l,m in [('coarse','fine'),('fine','refined')]:
            x,y=effects[l][method],effects[m][method]
            r['consistency'][method][l+'_'+m]={k:sum(max(abs(x[c][k]),abs(y[c][k]))>1e-12 and abs(x[c][k]-y[c][k])/max(abs(x[c][k]),abs(y[c][k]),1e-12)<=.25 for c in x) for k in ('width_gain_pct','Jpk_change_pct')}
    r['canonical_gate_crossings']={l:sum(v['width_gain_pct']>.02 and v['Jpk_change_pct']<=.1 for v in e['roi_1.0'].values()) for l,e in effects.items()}
    r['classification']='M3DC1_NATIVE_RETAINED_SPATIAL_SAMPLING_DIAGNOSTIC_COMPLETE'
except Exception as e:
    r['classification']='M3DC1_NATIVE_RETAINED_SPATIAL_SAMPLING_PIPELINE_BLOCKED'
    r['pipeline_error']=type(e).__name__+': '+str(e)
finally:
    p.H5.data=original
    tmp=out/'summary.tmp';tmp.write_text(json.dumps(r,indent=2,sort_keys=True,allow_nan=False)+'\n');tmp.replace(out/'summary.json')
    print(json.dumps(r,indent=2,sort_keys=True))
if 'pipeline_error' in r: sys.exit(1)
PY
