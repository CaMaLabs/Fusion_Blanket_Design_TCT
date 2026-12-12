#!/usr/bin/env bash
set -euo pipefail
cd /home/ubuntu/work/openmc/sweep
test -s /tmp/tct168.py || { echo 'LOCAL_168_SCRIPT_MISSING'; exit 1; }
mkdir -p validation_runs/m3dc1_tct_native_quadrature_168
cp /tmp/tct168.py validation_runs/m3dc1_tct_native_quadrature_168/diagnostic_source.py
sha256sum validation_runs/m3dc1_tct_native_quadrature_168/diagnostic_source.py > validation_runs/m3dc1_tct_native_quadrature_168/diagnostic_source.sha256
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 "$HOME/work/openmc/sweep/.venv-dudson/bin/python" validation_runs/m3dc1_tct_native_quadrature_168/diagnostic_source.py
"$HOME/work/openmc/sweep/.venv-dudson/bin/python" - <<'PY'
import json
from pathlib import Path
p=Path('validation_runs/m3dc1_tct_native_quadrature_168/summary.json')
r=json.loads(p.read_text())
assert r['job_id']=='20261212-168-native-polynomial-quadrature'
assert r['classification']=='M3DC1_NATIVE_POLYNOMIAL_QUADRATURE_DIAGNOSTIC_COMPLETE'
assert r['verified_frames']==54 and r['solver_runs']==0
assert max(v for g in r['zero_equivalence'].values() for v in g.values())<=1e-12
r['frozen_gates']['relative_consistency_le']=0.25
r['pb11_fidelity_validated']=False
r['ignition_or_net_power_validated']=False
p.write_text(json.dumps(r,indent=2,allow_nan=False)+'\n')
PY
