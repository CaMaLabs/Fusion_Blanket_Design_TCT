import ast
import json
import hashlib
import pathlib
import numpy as np
import h5py
import sys
from numpy.polynomial.legendre import leggauss

ROOT = pathlib.Path.home() / "work/openmc/sweep"
DATA = pathlib.Path("/mnt/compute-swarm-data/home-ubuntu")
SOURCE = pathlib.Path.home() / (
    "M3DC1-official/unstructured/idl/python/m3dc1/eval_field.py"
)

OUT = ROOT / "validation_runs/m3dc1_tct_native_quadrature_168"
OUT.mkdir(parents=True, exist_ok=True)

sys.path.insert(0, str(ROOT / "tools/tct_mechanism_explorer"))
import pulse_train_audit as p

MI = np.array([0,1,0,2,1,0,3,2,1,0,4,3,2,1,0,5,3,2,1,0])
NI = np.array([0,0,1,0,1,2,0,1,2,3,0,1,2,3,4,0,2,3,4,5])

# Extract the actual native reference evaluator without
# importing its unrelated package dependencies.
tree = ast.parse(SOURCE.read_text())
node = next(n for n in tree.body
            if isinstance(n, ast.FunctionDef)
            and n.name == "_eval_poly_numba")
node.decorator_list = []
ns = {"np": np, "_MI": MI, "_NI": NI}
exec(compile(ast.Module(body=[node], type_ignores=[]),
             str(SOURCE), "exec"), ns)
reference = ns["_eval_poly_numba"]

A = json.loads((ROOT /
    "validation_runs/m3dc1_tct_native_persistent_precision_165/summary.json"
).read_text())

B = json.loads((ROOT /
    "validation_runs/m3dc1_tct_native_third_timestep_166/summary.json"
).read_text())

ORDERS = [4, 8, 16, 32, 64]
CASES = ["baseline", "same_mode_zero", "neg_nominal",
         "neg_double", "pos_nominal", "pos_double"]

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def metrics(z, w, j):
    mass = np.sum(w*j)
    if mass <= 0:
        raise RuntimeError("EMPTY_ROI")
    center = np.sum(w*j*z)/mass
    width = 2.354820045*np.sqrt(
        np.sum(w*j*(z-center)**2)/mass
    )
    return {
        "W_sheet": float(width),
        "Jpk": float(np.max(j)),
        "integrated_abs_current": float(mass)
    }

def reconstruct(e, f, order):
    a,b,c,t,r0,z0 = e[:,:6].T

    q,w = leggauss(order)
    q = (q+1)/2
    w = w/2

    u,v = np.meshgrid(q,q,indexing="ij")
    weights = np.outer(w,w)*(1-u)
    u,v,weights = u.ravel(),v.ravel(),weights.ravel()

    # Triangle vertices in local coordinates:
    # (-b,0), (a,0), (0,c)
    xi = -b[:,None]*(1-u)*(1-v) + a[:,None]*u
    eta = c[:,None]*(1-u)*v

    co,sn = np.cos(t[:,None]),np.sin(t[:,None])
    R = r0[:,None] + (xi+b[:,None])*co - eta*sn
    Z = z0[:,None] + (xi+b[:,None])*sn + eta*co

    jac = ((a+b)*c)[:,None]
    W = jac*weights[None,:]

    J = np.zeros_like(xi)
    uncertainty = np.zeros_like(xi)

    # Half-ULP bound for stored float32 coefficients.
    spacing = np.abs(np.spacing(f.astype(np.float32)))
    for k in range(20):
        term = xi**MI[k]*eta**NI[k]
        J += f[:,k,None]*term
        uncertainty += 0.5*spacing[:,k,None]*np.abs(term)

    mask = np.abs(R-p.R_CENTER) <= p.R_BAND
    result = metrics(Z[mask],W[mask],np.abs(J[mask]))

    result["max_coefficient_rounding_bound"] = float(
        np.max(uncertainty[mask])
    )
    result["roi_area"] = float(np.sum(W[mask]))

    # Verify quadrature integrates constant functions
    # over every triangle correctly.
    area_error = np.max(np.abs(
        W.sum(axis=1) - (a+b)*c/2
    ))
    result["area_error"] = float(area_error)
    if area_error > 1e-12:
        raise RuntimeError("AREA_PARITY_FAILED")

    return result

def audit(path):
    with h5py.File(path,"r") as h:
        e = h["mesh/elements"][:].astype(np.float64)
        f = h["fields/jphi"][:].astype(np.float64)

    if e.shape[1] != 8 or f.shape != (len(e),20):
        raise RuntimeError("UNEXPECTED_DATA_LAYOUT")

    if not np.isfinite(e).all() or not np.isfinite(f).all():
        raise RuntimeError("NONFINITE_DATA")

    a,b,c,t,r,z = e[:,:6].T
    if np.any((a+b)*c <= 0) or np.any(c <= 0):
        raise RuntimeError("INVALID_TRIANGLE")

    # Compare independent polynomial evaluation with
    # the existing native reference at interior points.
    rng = np.random.default_rng(168)
    parity = 0.0
    for i in rng.choice(len(e),min(32,len(e)),replace=False):
        for _ in range(4):
            l = rng.dirichlet([1,1,1])
            x = -b[i]*l[0]+a[i]*l[1]
            y = c[i]*l[2]
            ours = np.sum(f[i]*x**MI*y**NI)
            native = reference(f.T,x,y,0.,t[i],i,1)
            parity = max(parity,
                abs(ours-native)/max(1.,abs(native)))

    if parity > 1e-10:
        raise RuntimeError("POLYNOMIAL_PARITY_FAILED")

    sel = np.abs(r-p.R_CENTER) <= p.R_BAND
    legacy = metrics(z[sel],c[sel],np.abs(f[sel,0]))

    return {
        "legacy": legacy,
        "reference_parity": parity,
        "quadrature": {
            str(n): reconstruct(e,f,n) for n in ORDERS
        }
    }

def effect(x,y):
    return {
        "width_gain_pct":
            100*(x["W_sheet"]/y["W_sheet"]-1),
        "Jpk_change_pct":
            100*(x["Jpk"]/y["Jpk"]-1)
    }

result = {
    "job_id": "20261212-168-native-polynomial-quadrature",
    "parent_result_job_id":
        "20261209-167-native-retained-spatial-sampling",
    "fuel_track": "fuel_agnostic_control",
    "solver_runs": 0,
    "verified_frames": 0,
    "reference_source_sha256": sha(SOURCE),
    "frozen_gates": {
        "width_gain_pct_gt": .02,
        "Jpk_change_pct_le": .1,
        "zero_equivalence_abs_le": 1e-12
    },
    "frames": {},
    "effects": {},
    "zero_equivalence": {},
    "temporal_convergence_established": False,
    "controller_in_loop_authority_established": False,
    "physical_current_calibrated": False,
    "claim_boundary":
        "Normalized retained polynomial reconstruction diagnostic; "
        "not mesh convergence, physical calibration or gate promotion."
}

try:
    for level,dt in [
        ("coarse",.000625),
        ("fine",.0003125),
        ("refined",.00015625)
    ]:
        root = DATA / (
            "tct-native-166" if level=="refined"
            else "tct-native-165"
        ) / level

        for time in [.01,.02,.03]:
            fn = f"time_{round(time/dt):03d}.h5"
            group = f"{level}/{time:.2f}"
            frames = {}

            for case in CASES:
                hashes = (
                    B["retained_hashes"][case]
                    if level=="refined"
                    else A["retained_hashes"][level+"/"+case]
                )
                path = root/case/fn
                if sha(path) != hashes[fn]:
                    raise RuntimeError("HASH_MISMATCH:"+str(path))

                frames[case] = audit(path)
                result["verified_frames"] += 1
                print(group,case,"PASS",flush=True)

            result["frames"][group] = frames
            result["effects"][group] = {}
            result["zero_equivalence"][group] = {}

            for n in ORDERS:
                k = str(n)
                base = frames["baseline"]["quadrature"][k]
                zero = frames["same_mode_zero"]["quadrature"][k]

                err = max(abs(base[m]-zero[m])
                          for m in ["W_sheet","Jpk"])

                result["zero_equivalence"][group][k] = err

                if err > 1e-12:
                    raise RuntimeError("ZERO_EQUIVALENCE_FAILED")

                result["effects"][group][k] = {
                    case: effect(frames[case]["quadrature"][k],zero)
                    for case in CASES[2:]
                }

    result["classification"] = (
        "M3DC1_NATIVE_POLYNOMIAL_QUADRATURE_DIAGNOSTIC_COMPLETE"
    )

except Exception as exc:
    result["classification"] = (
        "M3DC1_NATIVE_POLYNOMIAL_QUADRATURE_PIPELINE_BLOCKED"
    )
    result["pipeline_error"] = repr(exc)

finally:
    tmp = OUT/"summary.tmp"
    tmp.write_text(json.dumps(result,indent=2,allow_nan=False))
    tmp.replace(OUT/"summary.json")

print("\nCLASSIFICATION:",result["classification"])
print("VERIFIED FRAMES:",result["verified_frames"])

if "pipeline_error" in result:
    print(result["pipeline_error"])
    sys.exit(1)

for group,orders in result["effects"].items():
    print("\n",group)
    for case,v in orders["64"].items():
        prev = orders["32"][case]
        print(case,
              "width=%+.8f%%"%v["width_gain_pct"],
              "Jpk=%+.8f%%"%v["Jpk_change_pct"],
              "width_quad_delta=%.8g"%abs(
                  v["width_gain_pct"]-prev["width_gain_pct"]
              ),
              "Jpk_quad_delta=%.8g"%abs(
                  v["Jpk_change_pct"]-prev["Jpk_change_pct"]
              ))

print("\nSaved:",OUT/"summary.json")
