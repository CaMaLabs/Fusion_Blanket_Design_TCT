#!/usr/bin/env python3
"""Expanded control regime: dimensionless hypothesis screen, not a tokamak simulation."""
import argparse
import hashlib
import itertools
import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "validation_runs/tct_expanded_shear_regime_175"
JOB = "20261228-175-expanded-shear-assisted-control"
PRIOR = "20261221-174-native-fourth-timestep-fixed-extraction"
# A deliberately uncalibrated model; paper supplies only the qualitative
# feedback and resistive-branch temperature/density scaling.
MODES = {
    "baseline": (0., 0., 0.),
    "zero_command": (0., 0., 0.),
    "heat_only": (.20, 0., 0.),
    "shear_positive": (0., .20, 0.),
    "shear_negative": (0., -.20, 0.),
    "current_positive": (0., 0., .20),
    "current_negative": (0., 0., -.20),
    "combined_heat_shear_current": (.20/np.sqrt(3), .20/np.sqrt(3), .20/np.sqrt(3)),
}
# The sum-of-squares command norm matches all nonzero arms, NOT physical joules.
# Heat, electric-field and current inputs have different physical units.
PULSE_START, PULSE_END, END = 20., 24., 80.
LOSS_FLOOR = .25
GRID = list(itertools.product((.8, .95, 1.05, 1.2), (.8, 1., 1.2),
                             (1., 2.), (-.5, 0., .5), (False, True), MODES))

def simulate(dt):
    power, density, field_ratio, coupling, feedback = (
        np.array([float(g[i]) for g in GRID]) for i in range(5))
    commands = np.array([MODES[g[5]] for g in GRID]).T
    # T (temperature proxy), I (turbulence intensity), S (signed shear),
    # C (signed current-drive response proxy). All dimensionless.
    T0 = power
    y = np.array([T0, np.ones_like(power), np.full_like(power, .005), np.zeros_like(power)])
    beta0 = T0**2.5 / np.sqrt(density) / field_ratio
    def rhs(y, u):
        T, I, S, C = y
        beta_ratio = np.maximum(T, 0.)**2.5 / np.sqrt(density) / field_ratio
        # Ablation freezes only the temperature-dependent shear feedback;
        # it retains direct drive and identical initial shear growth rate.
        effective = np.where(feedback, beta_ratio, beta0)
        thermal = (1+LOSS_FLOOR)*power + u[0] - (LOSS_FLOOR+I)*T
        turbulence = (1/(1+S*S)-I)/2.
        shear = .8*(effective-1.)*I*S - .35*S**3 + u[1] + coupling*C
        current = (u[2]-C)/1.5
        return np.array([thermal, turbulence, shear, current])
    steps = round(END/dt)
    start, stop = round(PULSE_START/dt), round(PULSE_END/dt)
    assert abs(start*dt-PULSE_START)<1e-10 and abs(stop*dt-PULSE_END)<1e-10
    tail_sum = np.zeros_like(y)
    tail_n = 0
    pre = None
    for i in range(steps):
        # Split precisely at pulse boundaries; all RK4 stages within an
        # interval use that interval's constant forcing.
        if i == start:
            pre = y.copy()
        u = commands if start <= i < stop else np.zeros_like(commands)
        a = rhs(y,u); b = rhs(y+.5*dt*a,u)
        c = rhs(y+.5*dt*b,u); d = rhs(y+dt*c,u)
        y += dt*(a+2*b+2*c+d)/6
        if not np.isfinite(y).all() or (y[:2]<0).any():
            raise RuntimeError("NONFINITE_OR_NEGATIVE_STATE")
        if (i+1)*dt > END-10:
            tail_sum += y
            tail_n += 1
    assert pre is not None and tail_n > 0
    return pre, y, tail_sum/tail_n

def digest(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024), b""):
            h.update(chunk)
    return h.hexdigest()

def inventory():
    """Read only previously attested matched frames; no solver launch."""
    result={"status":"NOT_INSPECTED","frames":[],"missing":[],"hash_mismatch":[],
            "required_observables":["physical radial electrostatic potential or E_r",
             "velocity shear","density","electron and ion temperature",
             "parallel current","magnetic perturbation","Reynolds and Maxwell stress",
             "radial turbulent heat/particle flux","heating power crossing separatrix"],
            "semantic_validation":False,"physical_shear_established":False}
    try:
        import h5py
        parent=ROOT/"validation_runs/m3dc1_tct_native_third_timestep_166/summary.json"
        raw=parent.read_bytes()
        git_blob=hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest()
        if git_blob!="e51c70d2c625a78fecdec3d82d14241a8e969043":
            raise RuntimeError("166_SUMMARY_PIN_MISMATCH")
        meta=json.loads(raw)
        directory=Path("/mnt/compute-swarm-data/home-ubuntu/tct-native-166/refined")
        for case in ("baseline","same_mode_zero","neg_double"):
            for fn in ("time_064.h5","time_128.h5","time_192.h5"):
                p=directory/case/fn
                label=case+"/"+fn
                if not p.is_file():
                    result["missing"].append(label); continue
                if digest(p)!=meta["retained_hashes"][case][fn]:
                    result["hash_mismatch"].append(label); continue
                with h5py.File(p,"r") as h:
                    datasets={}
                    def visit(name,obj):
                        if isinstance(obj,h5py.Dataset):
                            datasets[name]={"shape":list(obj.shape),"dtype":str(obj.dtype)}
                    h.visititems(visit)
                result["frames"].append({"frame":label,"datasets":datasets})
        result["status"]="VERIFIED_SCHEMA_INVENTORY" if len(result["frames"])==9 else "PARTIAL_OR_MISSING_RETAINED_FRAMES"
    except Exception as exc:
        result["status"]="INVENTORY_UNAVAILABLE"
        result["error"]=type(exc).__name__+": "+str(exc)
    return result

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--skip-native-inventory",action="store_true")
    parser.add_argument("--output",type=Path,default=OUT/"summary.json")
    args=parser.parse_args()
    pre1,end1,tail1=simulate(.025)
    pre2,end2,tail2=simulate(.0125)
    error=float(max(np.max(np.abs(end1-end2)),np.max(np.abs(tail1-tail2))))
    index={g:i for i,g in enumerate(GRID)}
    zero_max=0.
    rows=[]
    for i,g in enumerate(GRID):
        mode=g[5]
        base=index[g[:5]+("baseline",)]
        if mode=="zero_command":
            zero_max=max(zero_max,float(np.max(abs(end2[:,i]-end2[:,base]))),
                         float(np.max(abs(tail2[:,i]-tail2[:,base]))))
        if mode in ("baseline","zero_command"):
            continue
        # Test sustained relative to matched same-power baseline long AFTER
        # removal of the command. Do not call a naturally transitioning case
        # an intervention-induced transition.
        T,I,S,C=tail2[:,i]
        Tb,Ib,Sb,Cb=tail2[:,base]
        delta=float(I-Ib)
        # Explicit arbitrary screen criteria, not native TCT gates.
        sustained=bool(I<=.8*Ib and T>=1.1*Tb and abs(C)<1e-6)
        # Repeat decision at coarse dt to catch threshold instability.
        Tc,Ic,Sc,Cc=tail1[:,i]; Tbc,Ibc,Sbc,Cbc=tail1[:,base]
        same_decision=bool(sustained==bool(Ic<=.8*Ibc and Tc>=1.1*Tbc and abs(Cc)<1e-6))
        rows.append(dict(power=g[0],density=g[1],field_threshold_ratio=g[2],
                         assumed_current_to_shear_coupling=g[3],feedback=g[4],mode=mode,
                         tail_temperature=float(T),tail_turbulence=float(I),tail_shear=float(S),
                         matched_baseline_temperature=float(Tb),matched_baseline_turbulence=float(Ib),
                         matched_baseline_shear=float(Sb),delta_turbulence=delta,
                         residual_current_proxy=float(C),sustained_screen=sustained,
                         timestep_decision_agrees=same_decision))
    # Compare paired ablation at identical parameter/command values.
    keys=lambda r:(r["power"],r["density"],r["field_threshold_ratio"],
                   r["assumed_current_to_shear_coupling"],r["mode"],r["feedback"])
    lookup={keys(r):r for r in rows}
    feedback_specific=[r for r in rows if r["feedback"] and r["sustained_screen"]
                       and r["timestep_decision_agrees"]
                       and not lookup[keys(r)[:-1]+(False,)]["sustained_screen"]
                       and lookup[keys(r)[:-1]+(False,)]["timestep_decision_agrees"]]
    null_coupling_error=max(abs(r["delta_turbulence"]) for r in rows
                           if r["assumed_current_to_shear_coupling"]==0
                           and r["mode"].startswith("current_"))
    counts={m:{"tested":sum(r["mode"]==m for r in rows),
               "sustained":sum(r["mode"]==m and r["sustained_screen"] for r in rows),
               "feedback_specific":sum(r["mode"]==m for r in feedback_specific)}
            for m in MODES if m not in ("baseline","zero_command")}
    passed=zero_max<=1e-12 and null_coupling_error<=1e-12 and error<=.01
    result=dict(schema_version=1,job_id=JOB,related_blocked_job=PRIOR,
                classification="TCT_EXPANDED_SHEAR_REDUCED_HYPOTHESIS_SCREEN_COMPLETE" if passed else "TCT_EXPANDED_SHEAR_REDUCED_NUMERICAL_CHECK_FAILED",
                fuel_track="fuel_agnostic_control",solver_runs=0,
                reduced_integrations=len(GRID)*2,parameter_cases=len(GRID),
                source_reference="De Lucca et al., PRL 137 205101 (2026), DOI:10.1103/rw25-wy15",
                model_assumptions="Uncalibrated dimensionless normal-form ODE, no spatial or electromagnetic closure. Resistive drift-wave beta proxy T^2.5/sqrt(n), favorable/unfavorable threshold ratio 1/2; remaining coefficients assumed. No measured current-to-shear transfer function.",
                normalized_command_square_integral=4*.20**2,
                command_effort_is_physical_energy=False,
                pulse_interval=[PULSE_START,PULSE_END],post_pulse_tail=[END-10,END],
                zero_equivalence_max_abs=zero_max,null_coupling_turbulence_error=null_coupling_error,
                timestep_max_abs_error=error,timestep_screen_decision_disagreements=sum(not r["timestep_decision_agrees"] for r in rows),
                screen_counts=counts,rows=rows,
                native_inventory={"status":"SKIPPED_LOCAL_TEST"} if args.skip_native_inventory else inventory(),
                frozen_gates={"width_gain_pct_gt":.02,"Jpk_change_pct_le":.1,"zero_equivalence_abs_le":1e-12},
                physical_threshold_validated=False,controller_in_loop_authority_established=False,
                temporal_convergence_established=False,pb11_fidelity_validated=False,
                ignition_or_net_power_validated=False,gate_promotion=False,
                claim_boundary="Synthetic sensitivity and post-pulse persistence only; cannot establish H-mode, ELM suppression, native actuator efficacy, absolute heating threshold, or physical calibration. Native inventory is schema only; no inferred field semantics.")
    args.output.parent.mkdir(parents=True,exist_ok=True)
    tmp=args.output.with_suffix(".tmp")
    tmp.write_text(json.dumps(result,indent=2,allow_nan=False)+"\n")
    tmp.replace(args.output)
    print(json.dumps({k:result[k] for k in ("classification","parameter_cases","reduced_integrations","zero_equivalence_max_abs","null_coupling_turbulence_error","timestep_max_abs_error","timestep_screen_decision_disagreements","screen_counts")},indent=2))
    return 0 if passed else 1

if __name__=="__main__":
    raise SystemExit(main())
