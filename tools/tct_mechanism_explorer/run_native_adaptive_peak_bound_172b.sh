#!/usr/bin/env bash
set -euo pipefail
cd /home/ubuntu/work/openmc/sweep
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
"$HOME/work/openmc/sweep/.venv-dudson/bin/python" - <<'PY'
import ast,hashlib,json,math,pathlib
import numpy as np
import h5py

root=pathlib.Path.cwd()
out=root/'validation_runs/m3dc1_tct_native_adaptive_peak_bound_172b'
out.mkdir(parents=True,exist_ok=True)
source=root/'validation_runs/m3dc1_tct_native_quadrature_168/diagnostic_source.py'
tree=ast.parse(source.read_text())
nodes=[]
for n in tree.body:
    if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='result' for t in n.targets):
        break
    nodes.append(n)
ns={}
exec(compile(ast.Module(body=nodes,type_ignores=[]),str(source),'exec'),ns)
p=ns['p'];MI=ns['MI'];NI=ns['NI']
parent=json.loads((root/'validation_runs/m3dc1_tct_native_quadrature_stability_170/summary.json').read_text())
assert parent['classification']=='M3DC1_NATIVE_QUADRATURE_STABILITY_DIAGNOSTIC_COMPLETE'
assert parent['verified_frames']==54 and parent['solver_runs']==0
assert parent['frozen_gates']['width_gain_pct_gt']==.02
assert parent['frozen_gates']['Jpk_change_pct_le']==.1
assert parent['frozen_gates']['zero_equivalence_abs_le']==1e-12

def clip(poly,limit,sign):
    dest=[]
    for x,y in zip(poly,np.roll(poly,-1,axis=0)):
        dx=sign*(x[0]-limit);dy=sign*(y[0]-limit)
        if dx>=0:dest.append(x)
        if (dx>=0)!=(dy>=0):dest.append(x+(y-x)*dx/(dx-dy))
    return np.asarray(dest)

def children(v):
    A,B,C=v;AB=(A+B)/2;BC=(B+C)/2;CA=(C+A)/2
    return ((A,AB,CA),(AB,B,BC),(CA,BC,C),(AB,BC,CA))

def mul(P,Q):
    R={}
    for (i,j),x in P.items():
        for (k,l),y in Q.items():
            key=(i+k,j+l)
            R[key]=R.get(key,0.)+x*y
    return R

# For each degree-5 triangular Bernstein coefficient indexed (k,l),
# convert the field's local x^mi y^ni power basis after affine mapping
# onto barycentric u,v coordinates.
def patch_bound(v,elm,coef,half_ulp):
    a,b,c,t,x0,z0=elm[:6]
    co=math.cos(t);si=math.sin(t)
    V=np.asarray(v)
    R,Z=V[:,0],V[:,1]
    xi=(R-x0)*co+(Z-z0)*si-b
    eta=-(R-x0)*si+(Z-z0)*co
    X={(0,0):xi[0],(1,0):xi[1]-xi[0],(0,1):xi[2]-xi[0]}
    Y={(0,0):eta[0],(1,0):eta[1]-eta[0],(0,1):eta[2]-eta[0]}
    XP=[{(0,0):1.}];YP=[{(0,0):1.}]
    for j in range(5):
        XP.append(mul(XP[-1],X))
        YP.append(mul(YP[-1],Y))
    P={}
    for j in range(20):
        for key,x in mul(XP[int(MI[j])],YP[int(NI[j])]).items():
            P[key]=P.get(key,0.)+float(coef[j])*x
    n=5
    bs=[]
    for k in range(6):
        for l in range(6-k):
            val=0.
            for (i,j),x in P.items():
                if i<=k and j<=l:
                    val+=x*math.comb(k,i)*math.comb(l,j)/(math.comb(n,i)*math.comb(n-i,j))
            bs.append(val)
    maxxi=max(map(abs,xi));maxeta=max(map(abs,eta))
    # This bounds perturbation of the stored coefficients under
    # the half-ULP model; not a bound on mesh coordinates or solver error.
    coeff_err=sum(float(half_ulp[j])*maxxi**int(MI[j])*maxeta**int(NI[j])
                  for j in range(20))
    # Explicit numerical guard; not a formally directed-rounded bound.
    arithmetic_guard=1e-11*max(1.,sum(abs(x) for x in bs))
    upper=max(map(abs,bs))+coeff_err+arithmetic_guard
    # A feasible lower bound from evaluating the three vertices.
    sampled=max(abs(sum(float(coef[j])*xi[m]**int(MI[j])*eta[m]**int(NI[j])
                        for j in range(20))) for m in range(3))
    return sampled,upper,coeff_err,arithmetic_guard

def frame(path,reference_peak,depth):
    import heapq,itertools
    with h5py.File(path,'r') as h:
        e=h['mesh/elements'][:].astype(float)
        raw=h['fields/jphi'][:]
    f=raw.astype(float)
    assert e.shape==(len(f),8) and f.shape==(len(e),20)
    assert np.isfinite(e).all() and np.isfinite(f).all()
    half=np.maximum(np.abs(np.nextafter(raw,np.full_like(raw,np.inf)).astype(float)-f),
                    np.abs(f-np.nextafter(raw,np.full_like(raw,-np.inf)).astype(float)))/2
    lo=p.R_CENTER-p.R_BAND;hi=p.R_CENTER+p.R_BAND
    heap=[];serial=itertools.count();lower=0.;count=0;err=guard=0.
    def add(i,v,d):
        nonlocal lower,count,err,guard
        l,u,h,g=patch_bound(v,e[i],f[i],half[i])
        lower=max(lower,max(0.,l-h-g))
        err=max(err,h);guard=max(guard,g);count+=1
        heapq.heappush(heap,(-u,next(serial),i,v,d))
    for i,elm in enumerate(e):
        a,b,c,t,x,z=elm[:6]
        assert (a+b)*c>0 and c>0
        co=math.cos(t);si=math.sin(t)
        poly=np.asarray([[x,z],[x+(a+b)*co,z+(a+b)*si],
                         [x+b*co-c*si,z+b*si+c*co]])
        poly=clip(poly,lo,1)
        if len(poly)<3:continue
        poly=clip(poly,hi,-1)
        for j in range(1,len(poly)-1):add(i,(poly[0],poly[j],poly[j+1]),0)
    assert heap
    initial=-heap[0][0];splits=0;maxdepth=0
    # Keep every live patch, including unsplit patches at budget exhaustion.
    while heap and -heap[0][0]-lower>max(1e-12,lower*0.0001) and splits<12000:
        neg,seq,i,v,d=heapq.heappop(heap)
        if d>=18:
            heapq.heappush(heap,(neg,seq,i,v,d));break
        for child in children(v):add(i,child,d+1)
        splits+=1;maxdepth=max(maxdepth,d+1)
    upper=-heap[0][0]
    assert 0<lower<=upper+1e-10
    assert reference_peak<=upper+max(1e-7,upper*1e-8)
    return dict(sampled_lower=lower,bernstein_upper=upper,width=upper-lower,
                coefficient_half_ulp_bound_max=err,arithmetic_guard_max=guard,
                patch_count=count,subdivision_depth=maxdepth,splits=splits,
                initial_upper=initial,target_met=bool(upper-lower<=lower*0.0001))

r=dict(schema_version=1,job_id='20261215-172b-native-adaptive-peak-bound',
       parent_result_job_id='20261214-171-native-polynomial-peak-bound',
       fuel_track='fuel_agnostic_control',machine='normalized-native-M3D-C1',
       shot_ids=[],solver_runs=0,verified_frames=0,
       source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
       frozen_gates=parent['frozen_gates'],frames={},zero_equivalence={},
       temporal_convergence_established=False,physical_current_calibrated=False,
       controller_in_loop_authority_established=False,
       pb11_fidelity_validated=False,ignition_or_net_power_validated=False,
       peak_current_certified=False,
       claim_boundary='Degree-5 Bernstein polynomial peak enclosures on clipped stored geometry. Approximate floating-point bounds with explicit guard and half-ULP coefficient sensitivity; no directed-rounding certificate, mesh-coordinate uncertainty, physical calibration, temporal/mesh convergence or gate promotion.')
try:
    previous=json.loads((root/'validation_runs/m3dc1_tct_native_polynomial_peak_bound_171/summary.json').read_text())
    assert previous['classification']=='M3DC1_NATIVE_POLYNOMIAL_PEAK_BOUND_DIAGNOSTIC_COMPLETE'
    assert previous['verified_frames']==54
    for level,dt in [('coarse',.000625),('fine',.0003125),('refined',.00015625)]:
        base=ns['DATA']/('tct-native-166' if level=='refined' else 'tct-native-165')/level
        for time in (.01,.02,.03):
            group=f'{level}/{time:.2f}';fn=f'time_{round(time/dt):03d}.h5'
            # Refine the strongest known response at refined/0.01 only.
            depth=2 if group=='refined/0.01' else 0
            frames={}
            for case in ns['CASES']:
                hashes=ns['B']['retained_hashes'][case] if level=='refined' else ns['A']['retained_hashes'][level+'/'+case]
                path=base/case/fn
                assert ns['sha'](path)==hashes[fn]
                peak=parent['frames'][group][case]['128']['Jpk']
                frames[case]=frame(path,peak,depth)
                r['verified_frames']+=1
            r['frames'][group]=frames
            r['zero_equivalence'][group]=max(abs(frames['baseline'][k]-frames['same_mode_zero'][k])
                 for k in ('sampled_lower','bernstein_upper','coefficient_half_ulp_bound_max'))
            assert r['zero_equivalence'][group]<=1e-12
            print(group,'PASS',flush=True)
    r['max_zero_equivalence']=max(r['zero_equivalence'].values())
    r['peak_effect_interval_pct']={}
    for group,frames in r['frames'].items():
        z=frames['same_mode_zero']
        assert z['sampled_lower']>0
        r['peak_effect_interval_pct'][group]={}
        for case in ns['CASES'][2:]:
            f=frames[case]
            r['peak_effect_interval_pct'][group][case]=dict(
                lower=100*(f['sampled_lower']/z['bernstein_upper']-1),
                upper=100*(f['bernstein_upper']/z['sampled_lower']-1),
                sampled_parent=parent['effects'][group]['128'][case]['Jpk_change_pct'])
    r['width_gate_crossings_promoted']=0
    r['classification']='M3DC1_NATIVE_ADAPTIVE_PEAK_BOUND_DIAGNOSTIC_COMPLETE'
except Exception as exc:
    r['classification']='M3DC1_NATIVE_ADAPTIVE_PEAK_BOUND_PIPELINE_BLOCKED'
    r['pipeline_error']=repr(exc)
finally:
    tmp=out/'summary.tmp'
    tmp.write_text(json.dumps(r,indent=2,sort_keys=True,allow_nan=False)+'\n')
    tmp.replace(out/'summary.json')
if 'pipeline_error' in r:raise RuntimeError(r['pipeline_error'])
PY
