#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
"${TCT_PYTHON:-python3}" - <<'PY'
import csv, itertools, json, math
from pathlib import Path
out=Path("validation_runs/tct_circulating_lithium_screen_001")
out.mkdir(parents=True,exist_ok=True)
rho,sigma,gamma,R,B=500.,3e6,0.4,3.,5.
mu0=4*math.pi*1e-7
rows=[]
for v,j,h,side in itertools.product((0.,5.,10.,20.,30.),(-1e5,0.,1e5),(.001,.003,.01),(-1,1)):
    # side=+1 outboard, -1 inboard. Positive j means outward J x B.
    a=side*(v*v/R+j*B/rho)
    # Positive a points into the wall. Inviscid deep-fluid local capillary/RT proxy.
    k=2*math.pi/.05
    omega2=a*k+gamma/rho*k**3
    rows.append(dict(v_m_s=v,j_cross_A_m2=j,film_m=h,side="outboard" if side==1 else "inboard",
      retention_accel_m_s2=a,normal_pressure_scale_Pa=rho*a*h,
      film_Rm=mu0*sigma*v*h,ohmic_W_m2=j*j/sigma*h,
      local_sheet_field_scale_T=mu0*abs(j)*h,
      omega2_proxy_s2=omega2,unstable_proxy=omega2<0))
assert len(rows)==90
assert all(x["retention_accel_m_s2"]==0 for x in rows if x["v_m_s"]==x["j_cross_A_m2"]==0)
assert all(x["film_Rm"]>=0 for x in rows)
assert abs(max(x["film_Rm"] for x in rows)-mu0*sigma*30*.01)<1e-12
for x,y in zip(rows[::2],rows[1::2]):
    assert abs(x["retention_accel_m_s2"]+y["retention_accel_m_s2"])<1e-12
with (out/"matrix.csv").open("w") as f:
    w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
summary=dict(classification="CIRCULATING_LITHIUM_LOCAL_SCALE_SCREEN_ONLY",cases=len(rows),
 assumptions=dict(rho_kg_m3=rho,conductivity_S_m=sigma,surface_tension_N_m=gamma,major_radius_m=R,toroidal_B_T=B,illustrative_wavelength_m=.05),
 controls="stationary, flow only, current only, combined; both radial wall signs",
 max_film_Rm=max(x["film_Rm"] for x in rows),max_local_sheet_field_T=max(x["local_sheet_field_scale_T"] for x in rows),
 unstable_proxy_cases=sum(x["unstable_proxy"] for x in rows),
 claim_boundary="Illustrative local planar inviscid deep-fluid dispersion and imposed-current scales, not finite-film MHD, no splash or plasma prediction. No current closure, wall wetting, shear, gravity, poloidal field or power balance. Next: finite film/free-surface MHD with realistic boundary conditions and disturbance controls.")
(out/"summary.json").write_text(json.dumps(summary,indent=2)+"\n")
print(json.dumps(summary,indent=2))
PY
