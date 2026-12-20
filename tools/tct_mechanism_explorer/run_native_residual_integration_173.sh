#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
"${TCT_PYTHON:-python3}" - <<'PY'
import hashlib, json, math, pathlib
root=pathlib.Path.cwd()
out=root/'validation_runs/m3dc1_tct_native_residual_integration_173'
out.mkdir(parents=True,exist_ok=True)
job='20261220-173-native-residual-integration'
parent='20261215-172-native-adaptive-peak-bound'
gates=dict(width_gain_pct_gt=.02,Jpk_change_pct_le=.1,zero_equivalence_abs_le=1e-12,relative_consistency_le=.25)
def require(cond,msg):
    if not cond: raise ValueError(msg)
def read(name,expected):
    p=root/'validation_runs'/name/'summary.json'
    data=p.read_bytes()
    require(hashlib.sha256(data).hexdigest()==expected,'INPUT_HASH_MISMATCH:'+name)
    return json.loads(data)
def iv(values):
    require(all(math.isfinite(x) for x in values),'NONFINITE')
    return [min(values),max(values)]
def absmin(a):
    return 0. if a[0]<=0<=a[1] else min(map(abs,a))
def compare(a,b):
    delta=[b[0]-a[1],b[1]-a[0]]
    dlo=absmin(delta); dhi=max(map(abs,delta))
    den_hi=max(*map(abs,a),*map(abs,b),1e-12)
    den_lo=max(absmin(a),absmin(b),1e-12)
    rlo=dlo/den_hi; rhi=dhi/den_lo
    if den_hi<=1e-12: status='not_meaningful'
    elif rlo>.25: status='inconsistent_over_envelope'
    elif rhi<=.25: status='consistent_over_envelope'
    else: status='unresolved'
    return dict(delta_pct_points=delta,relative_change_lower=rlo,relative_change_upper=rhi,
                status=status,disjoint=bool(dlo>0))
r=dict(schema_version=1,job_id=job,parent_result_job_id=parent,fuel_track='fuel_agnostic_control',
       machine='normalized-native-M3D-C1',shot_ids=[],solver_runs=0,
       frozen_gates=gates,temporal_convergence_established=False,physical_current_calibrated=False,
       controller_in_loop_authority_established=False,pb11_fidelity_validated=False,
       ignition_or_net_power_validated=False,peak_current_certified=False,
       width_gate_crossings_promoted=0,claim_boundary='Stored diagnostic summaries only. Width envelope is an empirical quadrature spread, not a certified integration-error bound. Peak interval is approximate on stored geometry, without directed rounding or mesh uncertainty. Disjoint intervals indicate residual differences conditional on these extraction envelopes; no proof of solver-error isolation, continuum convergence, physical calibration, or authority.')
try:
    a=read('m3dc1_tct_native_adaptive_peak_bound_172b','60126207220c1485e7ee1d60424c361ad9503807f34b7a513230ea1ca28791f5')
    b=read('m3dc1_tct_native_quadrature_stability_170','f95b57438ea366d31ad0836507b5743a102525785e26dad2ac54359957a00bff')
    require(a['classification']=='M3DC1_NATIVE_ADAPTIVE_PEAK_BOUND_DIAGNOSTIC_COMPLETE' and b['classification']=='M3DC1_NATIVE_QUADRATURE_STABILITY_DIAGNOSTIC_COMPLETE','PREREQUISITE_CLASSIFICATION')
    require(a['verified_frames']==b['verified_frames']==54 and a['solver_runs']==b['solver_runs']==0,'FRAME_COUNT')
    require(all(x['frozen_gates']==gates for x in (a,b)),'GATE_MISMATCH')
    require(a['max_zero_equivalence']<=1e-12 and max(v for d in b['zero_equivalence'].values() for v in d.values())<=1e-12,'ZERO_EQUIVALENCE')
    levels=('coarse','fine','refined'); times=('0.01','0.02','0.03')
    cases=('neg_nominal','neg_double','pos_nominal','pos_double')
    groups={f'{l}/{t}' for l in levels for t in times}
    require(set(a['frames'])==set(a['peak_effect_interval_pct'])==set(b['effects'])==groups,'GROUP_COVERAGE')
    vals={}
    for group in sorted(groups):
        frames=a['frames'][group]
        require(set(frames)==set(cases)|{'baseline','same_mode_zero'},'CASE_COVERAGE')
        z=frames['same_mode_zero']
        require(all(f['target_met'] and 0<f['sampled_lower']<=f['bernstein_upper'] for f in frames.values()),'PEAK_TARGET_OR_INTERVAL')
        require(all(abs(frames['baseline'][k]-z[k])<=1e-12 for k in ('sampled_lower','bernstein_upper','coefficient_half_ulp_bound_max')),'REPLAY_ZERO_EQUIVALENCE')
        vals[group]={}
        for case in cases:
            f=frames[case]; stored=a['peak_effect_interval_pct'][group][case]
            peak=[100*(f['sampled_lower']/z['bernstein_upper']-1),100*(f['bernstein_upper']/z['sampled_lower']-1)]
            require(max(abs(peak[0]-stored['lower']),abs(peak[1]-stored['upper']))<=1e-12,'PEAK_EFFECT_REPLAY_MISMATCH')
            width=iv([b['effects'][group][n][case]['width_gain_pct'] for n in ('64','96','128')])
            vals[group][case]=dict(width_empirical=width,Jpk_approx=peak,
                width_128=b['effects'][group]['128'][case]['width_gain_pct'],
                Jpk_sampled_128=stored['sampled_parent'])
    r['effects']=vals
    r['comparisons']={}
    for first,second in (('coarse','fine'),('fine','refined'),('coarse','refined')):
        rows={}
        for t in times:
            for case in cases:
                x,y=vals[f'{first}/{t}'][case],vals[f'{second}/{t}'][case]
                rows[f'{t}/{case}']={k:compare(x[k],y[k]) for k in ('width_empirical','Jpk_approx')}
        totals={}
        for k in ('width_empirical','Jpk_approx'):
            ds=[v[k] for v in rows.values()]
            totals[k]={s:sum(d['status']==s for d in ds) for s in ('consistent_over_envelope','inconsistent_over_envelope','unresolved','not_meaningful')}
            totals[k]['disjoint']=sum(d['disjoint'] for d in ds)
        r['comparisons'][first+'_to_'+second]=dict(rows=rows,totals=totals)
    allvals=[v for d in vals.values() for v in d.values()]
    r['max_width_empirical_upper_pct']=max(v['width_empirical'][1] for v in allvals)
    r['max_Jpk_approx_upper_pct']=max(v['Jpk_approx'][1] for v in allvals)
    r['candidate_gate_crossings_diagnostic_only']=sum(v['width_empirical'][0]>.02 and v['Jpk_approx'][1]<=.1 for v in allvals)
    r['classification']='M3DC1_NATIVE_RESIDUAL_INTEGRATION_DIAGNOSTIC_COMPLETE'
except Exception as exc:
    r['classification']='M3DC1_NATIVE_RESIDUAL_INTEGRATION_PIPELINE_BLOCKED'
    r['pipeline_error']=repr(exc)
tmp=out/'summary.tmp'
tmp.write_text(json.dumps(r,indent=2,sort_keys=True,allow_nan=False)+'\n')
tmp.replace(out/'summary.json')
if 'pipeline_error' in r: raise RuntimeError(r['pipeline_error'])
print(json.dumps({k:v['totals'] for k,v in r['comparisons'].items()},sort_keys=True))
PY
