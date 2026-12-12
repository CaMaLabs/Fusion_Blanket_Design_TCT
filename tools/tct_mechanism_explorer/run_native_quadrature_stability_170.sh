#!/usr/bin/env bash
set -euo pipefail
cd /home/ubuntu/work/openmc/sweep
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
"$HOME/work/openmc/sweep/.venv-dudson/bin/python" - <<'PY'
import ast,json,pathlib,hashlib
import numpy as np
root=pathlib.Path.cwd()
src=root/'validation_runs/m3dc1_tct_native_quadrature_168/diagnostic_source.py'
tree=ast.parse(src.read_text())
# Reuse attested definitions only, not the execution loop.
nodes=[]
for n in tree.body:
    if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='result' for t in n.targets): break
    nodes.append(n)
ns={}
exec(compile(ast.Module(body=nodes,type_ignores=[]),str(src),'exec'),ns)
p=ns['p']; MI=ns['MI']; NI=ns['NI']; h5py=ns['h5py']
out=root/'validation_runs/m3dc1_tct_native_quadrature_stability_170';out.mkdir(parents=True,exist_ok=True)
parent=json.loads((root/'validation_runs/m3dc1_tct_native_quadrature_168/summary.json').read_text())
r=dict(job_id='20261212-170-native-quadrature-stability',parent_result_job_id='20261212-169-native-clipped-roi',fuel_track='fuel_agnostic_control',solver_runs=0,verified_frames=0,frozen_gates=parent['frozen_gates'],frames={},effects={},zero_equivalence={},temporal_convergence_established=False,controller_in_loop_authority_established=False,physical_current_calibrated=False,pb11_fidelity_validated=False,ignition_or_net_power_validated=False,claim_boundary='Higher-order clipped stored-geometry quadrature; sampled peaks and coefficient sensitivity only; no certified bounds, mesh convergence or gate promotion.')
def clip(poly,limit,sign):
    dest=[]
    for x,y in zip(poly,np.roll(poly,-1,axis=0)):
        dx=sign*(x[0]-limit);dy=sign*(y[0]-limit)
        if dx>=0: dest.append(x)
        if (dx>=0)!=(dy>=0): dest.append(x+(y-x)*(dx/(dx-dy)))
    return np.array(dest)
def audit(path):
    with h5py.File(path,'r') as h:
        e=h['mesh/elements'][:].astype(float);raw=h['fields/jphi'][:];f=raw.astype(float)
    assert e.shape==(len(f),8) and f.shape[1]==20 and np.isfinite(e).all() and np.isfinite(f).all()
    a,b,c,t,x,z=e[:,:6].T
    assert np.all((a+b)*c>0) and np.all(c>0)
    co=np.cos(t);sn=np.sin(t)
    lo=p.R_CENTER-p.R_BAND;hi=p.R_CENTER+p.R_BAND
    triangles=[];idx=[]
    for i in range(len(e)):
        poly=np.array([[x[i],z[i]],[x[i]+(a[i]+b[i])*co[i],z[i]+(a[i]+b[i])*sn[i]],[x[i]+b[i]*co[i]-c[i]*sn[i],z[i]+b[i]*sn[i]+c[i]*co[i]]])
        poly=clip(poly,lo,1)
        if len(poly)<3: continue
        poly=clip(poly,hi,-1)
        for k in range(1,len(poly)-1):
            triangles.append([poly[0],poly[k],poly[k+1]]);idx.append(i)
    T=np.array(triangles);i=np.array(idx);assert len(i)>0
    d=T[:,1]-T[:,0];g=T[:,2]-T[:,0];jac=np.abs(d[:,0]*g[:,1]-d[:,1]*g[:,0])
    ans={}
    for n in (64,96,128):
        q,w=np.polynomial.legendre.leggauss(n);q=(q+1)/2;w=w/2
        u,v=np.meshgrid(q,q,indexing='ij');u=u.ravel();v=v.ravel()
        W=jac[:,None]*(np.outer(w,w).ravel()*(1-u))
        X=T[:,0,None,:]+d[:,None,:]*u[None,:,None]+g[:,None,:]*((1-u)*v)[None,:,None]
        R=X[:,:,0];Z=X[:,:,1]
        xi=(R-x[i,None])*co[i,None]+(Z-z[i,None])*sn[i,None]-b[i,None]
        eta=-(R-x[i,None])*sn[i,None]+(Z-z[i,None])*co[i,None]
        J=np.zeros_like(xi);E=np.zeros_like(xi)
        spacing=np.abs(np.spacing(raw)).astype(float)
        for k in range(20):
            term=xi**MI[k]*eta**NI[k];J+=f[i,k,None]*term;E+=spacing[i,k,None]*abs(term)/2
        m=ns['metrics'](Z,W,abs(J));m['roi_area']=float(W.sum())
        m['sampled_peak_rounding_bound']=float(E.max())
        m['integrated_rounding_bound']=float(np.sum(W*E))
        assert abs(W.sum()-jac.sum()/2)<1e-10
        ans[str(n)]=m
    return ans
try:
    assert parent['classification']=='M3DC1_NATIVE_POLYNOMIAL_QUADRATURE_DIAGNOSTIC_COMPLETE'
    for level,dt in [('coarse',.000625),('fine',.0003125),('refined',.00015625)]:
        base=ns['DATA']/('tct-native-166' if level=='refined' else 'tct-native-165')/level
        for time in (.01,.02,.03):
            group=f'{level}/{time:.2f}';fn=f'time_{round(time/dt):03d}.h5';frames={}
            for case in ns['CASES']:
                hashes=ns['B']['retained_hashes'][case] if level=='refined' else ns['A']['retained_hashes'][level+'/'+case]
                path=base/case/fn
                assert ns['sha'](path)==hashes[fn]
                frames[case]=audit(path);r['verified_frames']+=1
            r['frames'][group]=frames;r['effects'][group]={};r['zero_equivalence'][group]={}
            for n in ('64','96','128'):
                zero=frames['same_mode_zero'][n];baseline=frames['baseline'][n]
                err=max(abs(zero[k]-baseline[k]) for k in ('W_sheet','Jpk'))
                assert err<=1e-12
                r['zero_equivalence'][group][n]=err
                r['effects'][group][n]={case:ns['effect'](frames[case][n],zero) for case in ns['CASES'][2:]}
            print(group,'PASS',flush=True)
    prior=json.loads((root/'validation_runs/m3dc1_tct_native_clipped_roi_169/summary.json').read_text())
    assert prior['classification']=='M3DC1_NATIVE_CLIPPED_ROI_DIAGNOSTIC_COMPLETE'
    r['replay_max_abs_error']=max(abs(v[k]-prior['effects'][g]['64'][c][k]) for g,o in r['effects'].items() for c,v in o['64'].items() for k in v)
    assert r['replay_max_abs_error']<=1e-10
    r['classification']='M3DC1_NATIVE_QUADRATURE_STABILITY_DIAGNOSTIC_COMPLETE'
except Exception as e:
    r['classification']='M3DC1_NATIVE_QUADRATURE_STABILITY_PIPELINE_BLOCKED';r['pipeline_error']=repr(e)
finally:
    tmp=out/'summary.tmp';tmp.write_text(json.dumps(r,indent=2,allow_nan=False));tmp.replace(out/'summary.json')
if 'pipeline_error' in r: raise RuntimeError(r['pipeline_error'])
PY
