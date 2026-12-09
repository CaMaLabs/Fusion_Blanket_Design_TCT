#!/usr/bin/env bash
set -euo pipefail
cd /home/ubuntu/work/openmc/sweep
source "$HOME/spack/share/spack/setup-env.sh"
spack env activate m3dc1-deps
python3 - <<'PY'
import datetime, json, math, pathlib, re, shutil, subprocess, sys

repo = pathlib.Path.cwd()
sys.path.insert(0, str(repo / "tools/tct_mechanism_explorer"))
import pulse_train_audit as p
import native_feedback_controller_audit as native

job = "20261209-166-native-third-timestep-convergence"
parent_job = "20261208-165-native-persistent-precision-replay"
out = repo / "validation_runs/m3dc1_tct_native_third_timestep_166"
out.mkdir(parents=True, exist_ok=True)
root = pathlib.Path("/mnt/compute-swarm-data/home-ubuntu/tct-native-166/refined")
parent_file = repo / "validation_runs/m3dc1_tct_native_persistent_precision_165/summary.json"
parent_git_blob_sha = "14fa5db89ce0ec20fb021d894eb52754424763d5"
expected_exe_sha256 = "8282c940fe1692b3c40ed6d7ba4b56e96f7197ac0ea2b11cef109969dcb5f0ec"
dt, steps, nframes = 0.00015625, 192, 193
cases = [
    ("baseline", 0, 0.0),
    ("same_mode_zero", 4, 0.0),
    ("neg_nominal", 4, -0.005),
    ("neg_double", 4, -0.01),
    ("pos_nominal", 4, 0.005),
    ("pos_double", 4, 0.01),
]
metrics = ("W_sheet", "Jpk", "Jint_high", "Reconnected_Flux",
           "magnetic_energy", "center_abs_current", "shoulder_abs_current")
original_data = p.H5.data
result = dict(
    schema_version=1, job_id=job, parent_result_job_id=parent_job,
    fuel_track="fuel_agnostic_control", machine="normalized-native-M3D-C1",
    shot_ids=[], solver_runs=0, planned_native_frames=6 * nframes,
    temporal_convergence_established=False, physical_current_calibrated=False,
    controller_in_loop_authority_established=False, pb11_fidelity_validated=False,
    ignition_or_net_power_validated=False,
    frozen_gates_preserved={"width_gain_pct_gt": 0.02, "Jpk_change_pct_le": 0.10,
                            "zero_equivalence_abs_le": 1e-12,
                            "pairwise_relative_consistency_le": 0.25},
    claim_boundary="Three-level normalized-native-M3D-C1 diagnostic only; no continuum proof, independent int2 parity, physical current calibration, causal closed-loop authority, or p-B11 validation.",
    timestamp_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
)

def precise(self, path, dataset):
    txt = self.text(["-m", "%.17g", "-y", "-w", "0", "-d", dataset, str(path)])
    m = re.search(r"DATA \{(.*?)\}\s*\}\s*\}", txt, re.S)
    if m is None:
        raise RuntimeError("HDF5_DATA_MISSING")
    return p.nums(m.group(1))

def space_guard():
    free = shutil.disk_usage(root.parent).free
    if free < 15 * 1024**3:
        raise RuntimeError("PERSISTENT_DISK_SPACE_BELOW_15_GIB")
    return free

def effect_pair(a, b, metric):
    return 100.0 * (a[metric] - b[metric]) / max(abs(b[metric]), 1e-300)

def pairwise(a, b, key):
    valid = [c for c in a if max(abs(a[c][key]), abs(b[c][key])) > 1e-12]
    passed = [c for c in valid
              if abs(a[c][key] - b[c][key]) /
                 max(abs(a[c][key]), abs(b[c][key]), 1e-12) <= 0.25]
    return {"consistent": len(passed), "meaningful": len(valid),
            "total": len(a), "threshold": 0.25}

try:
    if not pathlib.Path("/mnt/compute-swarm-data").is_mount():
        raise RuntimeError("PERSISTENT_VOLUME_NOT_MOUNTED")
    blob = subprocess.run(["git", "hash-object", str(parent_file)],
                          check=True, capture_output=True, text=True).stdout.strip()
    if blob != parent_git_blob_sha:
        raise RuntimeError("PARENT_SUMMARY_GIT_BLOB_MISMATCH")
    parent = json.loads(parent_file.read_text())
    if parent.get("job_id") != parent_job or parent.get("classification") != "M3DC1_NATIVE_PERSISTENT_PRECISION_REPLAY_COMPLETE":
        raise RuntimeError("PARENT_RESULT_NOT_COMPLETE")
    if parent.get("executable_sha256") != expected_exe_sha256:
        raise RuntimeError("PARENT_EXECUTABLE_HASH_MISMATCH")
    if not parent.get("native_outputs_persisted") or parent.get("solver_runs") != 12:
        raise RuntimeError("PARENT_SOLVER_EVIDENCE_INCOMPLETE")
    if max(parent["zero_equivalence"].values()) > 1e-12:
        raise RuntimeError("PARENT_ZERO_EQUIVALENCE_FAILED")
    if parent.get("legacy_max_abs_effect_replay_error", float("inf")) > 1e-10:
        raise RuntimeError("PARENT_LEGACY_REPLAY_MISMATCH")
    baseline_effects = parent["effects"]
    for level in ("coarse", "fine"):
        if len(baseline_effects[level + "/full_precision"]) != 12:
            raise RuntimeError("PARENT_EFFECT_CASES_INCOMPLETE:" + level)
    if root.exists() and any(root.iterdir()):
        raise RuntimeError("EXISTING_166_NATIVE_CASES_REQUIRE_RECONCILIATION")
    root.mkdir(parents=True, exist_ok=True)
    result["parent_summary_git_blob_sha"] = blob
    result["initial_free_bytes"] = space_guard()
    p.install_operator()
    native.install_current_redistribution_operator()
    p.build()
    result["executable_sha256"] = p.sha256_file(native.EXE)
    if result["executable_sha256"] != expected_exe_sha256:
        raise RuntimeError("NATIVE_EXECUTABLE_SHA_MISMATCH")
    native.DT = dt
    native.RUN_ROOT = root
    native.OUT = out
    result["native_cases"] = []
    for name, source, amp in cases:
        space_guard()
        if (root / name).exists():
            raise RuntimeError("EXISTING_CASE_REQUIRES_RECONCILIATION:" + name)
        d = native.write_input(name, source, amp, 0, 0.0, 0.04,
                               nmax_steps=steps)
        print("[166] " + name + " dt=" + str(dt), flush=True)
        result["solver_runs"] += 1
        native.execute(d)
        status = (d / "run_status.txt").read_text().strip()
        if status != "return_code=0":
            raise RuntimeError("NATIVE_SOLVER_STATUS_FAILED:" + name)
        result["native_cases"].append({
            "case": name, "dt": dt, "steps": steps,
            "input_sha256": p.sha256_file(d / "C1input"),
            "path": str(d)})
        space_guard()
    result["final_free_bytes"] = space_guard()
    result["native_outputs_persisted"] = True
    missing = []
    for name, _, _ in cases:
        d = root / name
        for fn in ["C1.h5", "C1ke", "C1input", "run_status.txt"] + [
                "time_%03d.h5" % i for i in range(nframes)]:
            if not (d / fn).is_file():
                missing.append(str(d / fn))
    result["missing_count"] = len(missing)
    result["missing_examples"] = missing[:24]
    if missing:
        result["classification"] = "M3DC1_NATIVE_THIRD_TIMESTEP_INPUTS_MISSING"
    else:
        result["retained_hashes"] = {}
        rows = {}
        p.H5.data = precise
        comparison_indices = [round(t / dt) for t in (0.01, 0.02, 0.03)]
        for name, _, _ in cases:
            d = root / name
            result["retained_hashes"][name] = {
                f: p.sha256_file(d / f)
                for f in ["C1input", "C1ke", "C1.h5"] + [
                    "time_%03d.h5" % i for i in comparison_indices]
            }
            times = p.c1ke(d)
            if len(times) != nframes or any(
                abs(v["time"] - i * dt) > 2e-6
                for i, v in enumerate(times)):
                raise RuntimeError("TIME_GRID_OR_FRAME_COUNT_MISMATCH:" + name)
            flux = p.H5().data(d / "C1.h5", "/scalars/Reconnected_Flux")
            if len(flux) < nframes:
                raise RuntimeError("FLUX_FRAME_COUNT_MISMATCH:" + name)
            rows[name] = {}
            indices = range(nframes) if name in ("baseline", "same_mode_zero") else comparison_indices
            h = p.H5()
            for i in indices:
                m = p.profile_metrics(h, d, i)
                v = times[i]
                m.update(Reconnected_Flux=flux[i],
                         magnetic_energy=v["emagp"] + v["emagt"] + v["emag3"])
                if not all(math.isfinite(m[k]) for k in metrics):
                    raise RuntimeError("NONFINITE_METRIC:" + name)
                rows[name][i] = m
        zero_error = max(abs(rows["baseline"][i][k] -
                             rows["same_mode_zero"][i][k])
                         for i in range(nframes) for k in metrics)
        result["zero_equivalence_max_abs"] = zero_error
        refined = {}
        for t, i in zip((0.01, 0.02, 0.03), comparison_indices):
            b = rows["same_mode_zero"][i]
            for name, _, _ in cases[2:]:
                m = rows[name][i]
                refined["%.2f/%s" % (t, name)] = {
                    "width_gain_pct": effect_pair(m, b, "W_sheet"),
                    "Jpk_change_pct": effect_pair(m, b, "Jpk")}
        coarse = baseline_effects["coarse/full_precision"]
        fine = baseline_effects["fine/full_precision"]
        if set(coarse) != set(fine) or set(fine) != set(refined):
            raise RuntimeError("THREE_LEVEL_EFFECT_KEYS_MISMATCH")
        result["effects_refined_full_precision"] = refined
        result["three_level_effects"] = {
            c: {"coarse": coarse[c], "fine": fine[c], "refined": refined[c]}
            for c in sorted(refined)}
        result["pairwise_consistency"] = {
            k: {
                "coarse_to_fine": pairwise(coarse, fine, k),
                "fine_to_refined": pairwise(fine, refined, k),
                "coarse_to_refined": pairwise(coarse, refined, k),
            } for k in ("width_gain_pct", "Jpk_change_pct")
        }
        result["three_level_trend"] = {}
        for k in ("width_gain_pct", "Jpk_change_pct"):
            trend = {}
            for c in sorted(refined):
                coarse_fine = coarse[c][k] - fine[c][k]
                fine_refined = fine[c][k] - refined[c][k]
                trend[c] = {
                    "coarse_minus_fine": coarse_fine,
                    "fine_minus_refined": fine_refined,
                    "refinement_difference_decreased": abs(fine_refined) < abs(coarse_fine),
                    "same_sign_refinement_differences": coarse_fine * fine_refined > 0,
                    "observed_order_if_valid": (
                        math.log2(abs(coarse_fine / fine_refined))
                        if coarse_fine * fine_refined > 0 and
                           abs(fine_refined) > 1e-12 and
                           abs(coarse_fine) > abs(fine_refined)
                        else None)
                }
            result["three_level_trend"][k] = trend
        result["max_refined_width_gain_pct"] = max(
            x["width_gain_pct"] for x in refined.values())
        result["frozen_gate_crossings_refined"] = sum(
            x["width_gain_pct"] > 0.02 and
            x["Jpk_change_pct"] <= 0.10
            for x in refined.values())
        result["classification"] = (
            "M3DC1_NATIVE_THIRD_TIMESTEP_DIAGNOSTIC_COMPLETE"
            if zero_error <= 1e-12 else
            "M3DC1_NATIVE_THIRD_TIMESTEP_ZERO_EQUIVALENCE_FAILED")
except Exception as e:
    result["classification"] = "M3DC1_NATIVE_THIRD_TIMESTEP_PIPELINE_BLOCKED"
    result["pipeline_error"] = type(e).__name__ + ": " + str(e)
finally:
    p.H5.data = original_data
    target = out / "summary.json"
    tmp = out / "summary.tmp"
    tmp.write_text(json.dumps(result, indent=2, sort_keys=True,
                              allow_nan=False) + "\n")
    tmp.replace(target)
    print(json.dumps(result, indent=2, sort_keys=True), flush=True)
if "pipeline_error" in result:
    sys.exit(1)
PY
