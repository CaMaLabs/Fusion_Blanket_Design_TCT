"""Audit native coil/wall support and run a bounded native induction control."""

import argparse
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory

import pulse_train_audit as native


JOB = "20261207-163-native-coil-wall-replay"
ARCHIVE = Path("validation_runs/m3dc1_tct_magnetic_pulse_train/baseline_C1input")
MESH = Path("validation_runs/m3dc1_tct_native_magnetic_probe_selected_timeseries/run")
OUTPUT = Path("validation_runs/m3dc1_tct_native_coil_wall_163")
DT = .005
NSTEPS = 14
WALL_RESISTIVITIES = (1., .1)
METRICS = ("W_sheet", "Jpk", "Jint_high", "Reconnected_Flux", "magnetic_energy")
MATCHED_TIMES = (.02, .03, .04, .05, .06, .07)


def source_inventory(source):
    unstructured = source / "unstructured"
    pattern = re.compile(
        r"rmp_current|rmp_coil|\birmp\b|eta_wall|dcoil|\bcoil.*(?:ramp|time)|"
        r"resistive_wall|qperp|wall_heat|target_heat", re.I,
    )
    evidence = {}
    for name in ("input.f90", "rmp.f90", "resistive_wall.f90", "electric_field.f90", "region.f90"):
        path = unstructured / name
        if path.is_file():
            evidence[name] = [
                {"line": n, "text": line.strip()[:200]}
                for n, line in enumerate(path.read_text(errors="replace").splitlines(), 1)
                if pattern.search(line)
            ][:35]
    known = ("RMP", "RMP_nonlin")
    coil_examples = [
        str(path.relative_to(source))
        for path in sorted(source.rglob("rmp_current.dat"))
        if any(part in known for part in path.parts)
        and path.with_name("rmp_coil.dat").is_file()
    ] if source.is_dir() else []
    return {"source_matches": evidence, "installed_example_current_files": coil_examples}


def make_input(template, resistivity, amplitude, mode):
    parameters = {
        "dt": str(DT), "ntimemax": str(NSTEPS), "ntimepr": "1",
        "eta_wall": str(resistivity), "imag_control": str(mode),
        "mag_ctrl_amp": str(amplitude), "mag_ctrl_r0": "10.0", "mag_ctrl_z0": "1.0",
        "mag_ctrl_wr": "0.5", "mag_ctrl_wz": "0.5", "mag_ctrl_t_on": "0.0",
        "mag_ctrl_t_ramp": "0.01", "mag_ctrl_t_off": "0.05", "mag_ctrl_period": "0.0",
        "mag_ctrl_pulse_width": "0.0",
    }
    for key, value in parameters.items():
        template = native.replace_or_add(template, key, value)
    return template


def run(case, working, out, repo, exe, launcher, resistivity, amplitude, mode):
    work = working / case
    work.mkdir()
    for asset in native.COPY_NAMES:
        shutil.copyfile(repo / MESH / asset, work / asset)
    template = (repo / ARCHIVE).read_text()
    deck = make_input(template, resistivity, amplitude, mode)
    (work / "C1input").write_text(deck)
    (out / f"{case}_C1input").write_text(deck)
    print(f"Running {case}", flush=True)
    with (out / f"{case}.log").open("w") as log:
        subprocess.run([launcher, "-n", "1", str(exe),
                        "-pc_factor_mat_solver_type", "mumps"], cwd=work,
                       stdout=log, stderr=subprocess.STDOUT, timeout=300, check=True)
    rows = native.extract(work)
    if len(rows) != NSTEPS + 1:
        raise RuntimeError(f"{case}: expected {NSTEPS+1} native frames, received {len(rows)}")
    for i, row in enumerate(rows):
        if not math.isclose(row["time"], i*DT, abs_tol=2e-6):
            raise RuntimeError(f"{case}: unmatched time at frame {i}")
        if not all(math.isfinite(row[k]) for k in METRICS):
            raise RuntimeError(f"{case}: nonfinite native diagnostic at frame {i}")
    return rows


def compare(control, pulse):
    samples = []
    for t in MATCHED_TIMES:
        i = round(t/DT)
        a, b = control[i], pulse[i]
        width = native.pct(b["W_sheet"], a["W_sheet"])
        peak = native.pct(b["Jpk"], a["Jpk"])
        samples.append(dict(
            time=t, width_change_pct=width, peak_current_change_pct=peak,
            qualifies=width > .02 and peak <= .10, active=0. <= t < .05,
        ))
    return samples


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=Path.home()/"M3DC1-official")
    parser.add_argument("--exe", type=Path)
    parser.add_argument("--preflight-only", action="store_true")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[2]
    output = args.output or (repo / OUTPUT)
    output.mkdir(parents=True, exist_ok=True)
    exe = (args.exe or args.source/"build-ubuntu-2d/unstructured/m3dc1_2d").resolve()
    exe_3d = args.source/"build-ubuntu-3d/unstructured/m3dc1_3d"
    launcher = shutil.which("mpirun")
    report = dict(
        job_id=JOB,
        classification="M3DC1_COIL_WALL_PREFLIGHT_ONLY",
        runtime=dict(executable_present=os.access(exe, os.X_OK),
                     executable_3d_present=os.access(exe_3d, os.X_OK),
                     mpirun_found=bool(launcher), h5dump_found=bool(shutil.which("h5dump"))),
        requested_replay=dict(
            slab_reference_commit="c9ceaa5d76e4b4d6125e7b9a32e8c323eaf7c508",
            slab_midplane_normal_field_normalized=.06, slab_sample_ms=2.04,
            slab_pulse_off_ms=7.34, native_coil_boundary_drive_executed=False,
            matched_coil_pulse_and_wall_deck_available=False,
            calibrated_target_power_available=False, calibrated_target_energy_available=False,
        ),
        native_induction_analog=dict(
            dt=DT, steps=NSTEPS, times_are_normalized=True, pulse_off=.05,
            amplitude=-.01, wall_resistivity_inputs=WALL_RESISTIVITIES,
            source="Archived GEM localized flux-equation source, native irmp=0",
            interpretation="Sensitivity to the wall-region resistivity input in the GEM mesh.",
        ),
        inventory=source_inventory(args.source),
    )
    rc = 0
    try:
        if args.preflight_only:
            pass
        elif not all(report["runtime"][k] for k in ("executable_present", "mpirun_found", "h5dump_found")):
            raise RuntimeError("Native executable, MPI launcher or h5dump is missing")
        else:
            report["runtime"]["executable_sha256"] = native.sha256_file(exe)
            if b"mag_ctrl_amp" not in exe.read_bytes():
                raise RuntimeError("Installed executable does not contain the archived magnetic source input")
            report["provenance"] = {
                str(path): native.sha256_file(repo/path)
                for path in (ARCHIVE, *(MESH/name for name in native.COPY_NAMES))
            }
            analog = report["native_induction_analog"]
            with TemporaryDirectory(prefix="m3dc1-coil-wall-163-") as folder:
                work = Path(folder)
                plain = run("source_disabled", work, output, repo, exe, launcher, 1., 0., 0)
                zero = run("wall_1_zero", work, output, repo, exe, launcher, 1., 0., 1)
                error = max(abs(a[k]-b[k]) for a, b in zip(plain, zero, strict=True) for k in METRICS)
                analog["zero_equivalence"] = {"max_abs_error": error, "pass": error <= 1e-12}
                if not analog["zero_equivalence"]["pass"]:
                    raise RuntimeError("Zero-amplitude case disagrees with the source-disabled run")
                analog["cases"] = {}
                for eta, label in ((1., "wall_1"), (.1, "wall_0p1")):
                    baseline = zero if eta == 1. else run(f"{label}_zero", work, output, repo, exe, launcher, eta, 0., 1)
                    pulse = run(f"{label}_pulse", work, output, repo, exe, launcher, eta, -.01, 1)
                    analog["cases"][label] = {"control": baseline, "pulse": pulse,
                                              "comparison": compare(baseline, pulse)}
            report["classification"] = "M3DC1_NATIVE_INDUCTION_ANALOG_COMPLETE"
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        report["classification"] = "M3DC1_NATIVE_RUNTIME_OR_ANALOG_BLOCKED"
        report["error"] = str(exc)
        rc = 1
    (output/"summary.json").write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    print(report["classification"], report.get("error", ""), flush=True)
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
