"""Screen fixed external current patterns for sheet broadening and target loading."""

import argparse
from concurrent.futures import ProcessPoolExecutor
from dataclasses import asdict, dataclass
import json
from pathlib import Path

import numpy as np

from analyze import PEAK, WIDTH, paired_width
from island_crossing import AXIAL_CUT, CROSSING, coupling
from island_target import analyze as analyze_target, match_controls, sanity_check
from island_target_snapshots import record, snapshot_path
from measure import STATIONS, read_sheet, sampler, verify
from settled_pass import METERS_PER_UNIT, SECONDS_PER_UNIT
from source import sweep_mhd as mhd


LAYER_CENTER = .85
LAYER_SIGMA = .075
PLASMA_DIAGNOSTIC_TIMES = (.5, .9, 1.3, 1.7, 1.9, 2.3)


@dataclass(frozen=True)
class Drive:
    midplane_normal_field: float
    axial_mode: int = 0
    phase_rad: float = 0.
    duration: float = CROSSING

    def envelope(self, time):
        return coupling(time*(CROSSING/self.duration))

    def source(self, grid):
        weights = sum(np.exp(-.5*(mhd.wrapped(grid.y - side*LAYER_CENTER, mhd.LENGTH[1])/LAYER_SIGMA)**2)
                      for side in (-1, 1))
        stream = weights * np.cos(grid.x + self.axial_mode*2*np.pi*(grid.z-AXIAL_CUT)/mhd.LENGTH[2]
                                  + self.phase_rad)
        potential = np.zeros((3, *grid.shape))
        potential[1] = stream
        external_current = grid.curl(grid.transform(potential))
        unit_field = grid.curl(external_current*grid.i_k2)
        normal_peak = np.max(np.abs(grid.physical(unit_field[1])[:, grid.iy, :]))
        return unit_field*(self.midplane_normal_field/normal_peak)

    def apply(self, _original):
        spatial_field = None

        def model(grid, time, _solid, _field):
            nonlocal spatial_field
            factor = self.envelope(time)
            if self.midplane_normal_field == 0. or factor == 0.:
                return None, None, None, None
            if spatial_field is None:
                spatial_field = self.source(grid)
            return factor*spatial_field, None, None, None

        return model


DRIVES = {
    "unforced": Drive(0.),
    "fixed_positive": Drive(.06),
    "fixed_reversed": Drive(-.06),
    "fixed_quadrature": Drive(.06, phase_rad=np.pi/2),
    "helical_positive": Drive(.06, axial_mode=1),
    "helical_reversed": Drive(-.06, axial_mode=1),
    "fixed_intermediate": Drive(.06, phase_rad=np.pi/4),
    "fixed_early_shutoff": Drive(.06, duration=1.4),
}


def sheet_profiles(magnetic, grid, field):
    # Remove the prescribed coil field before calculating plasma current.
    plasma = grid.transform(magnetic) - field
    sample = sampler(-grid.physical(grid.curl(plasma)[2]))
    offset = np.array([np.pi, 0., 0.])

    def island_sample(points):
        return sample(points + offset)

    return read_sheet(None, np.zeros(3), sample=island_sample, guard_radius=0.)


def run_case(cache, name, level):
    drive = DRIVES[name]
    record(cache, name, level, base_case="unforced", modify_model=drive.apply)
    run = analyze_target(cache, name, level)
    with np.load(snapshot_path(cache, name, level)) as data:
        times = data["snapshot_time"]
        checks = [int(np.flatnonzero(np.isclose(times, t))[0]) for t in PLASMA_DIAGNOSTIC_TIMES]
        magnetic = data["magnetic"][checks]
        run["pressure_budget_error_fraction"] = float(data["budget_residual"])
    grid = mhd.Grid(run["mesh"], "island", "sphere")
    drive_field = drive.source(grid) if drive.midplane_normal_field else 0.
    run["drive"] = asdict(drive)
    run["sheet"] = [
        dict(time_ms=float(1000*t*SECONDS_PER_UNIT),
             drive_active=bool(drive.midplane_normal_field and drive.envelope(t) > 0.),
             profiles=sheet_profiles(magnetic[i], grid, drive.envelope(t)*drive_field))
        for i, t in enumerate(PLASMA_DIAGNOSTIC_TIMES)
    ]
    return run


def compare(runs, width_noise):
    match_controls(runs)
    control = runs[0]
    assert control["case"] == "unforced"
    for run in runs:
        for row, reference in zip(run["sheet"], control["sheet"], strict=True):
            widths, count = paired_width([(row, reference)], "width")
            paired_peaks = [(a["peak_current"], b["peak_current"])
                            for a, b in zip(row["profiles"], reference["profiles"], strict=True)
                            if a["width"] is not None and b["width"] is not None]
            peak = None
            if count:
                a, b = zip(*paired_peaks, strict=True)
                peak = 100.*(max(a)/max(b) - 1.)
            row.update(width_change_pct=widths[0]["mean"], peak_current_change_pct=peak,
                       paired_stations=count,
                       width_and_current_gate=count == len(STATIONS)
                       and widths[0]["mean"] - width_noise > WIDTH and peak <= PEAK)

        targets = [r for values in run["targets"].values() for r in values]
        controls = [r for values in control["targets"].values() for r in values]
        run["summary"] = dict(
            peak_target_power_change_pct_range=[min(r["peak_target_power_change_pct"] for r in targets),
                                                max(r["peak_target_power_change_pct"] for r in targets)],
            eventual_target_energy_change_pct_upper=max(100.*(r["eventual_arrived_energy_upper"]
                                                              /b["eventual_arrived_energy_lower"]-1.)
                                                         for r, b in zip(targets, controls, strict=True)),
            qualifying_driven_samples=sum(r["drive_active"] and r["width_and_current_gate"] for r in run["sheet"]),
        )
        good = [r["drive_active"] and r["width_and_current_gate"] for r in run["sheet"]]
        run["summary"]["passes_screen"] = (
            any(a and b and c for a, b, c in zip(good, good[1:], good[2:]))
            and run["summary"]["peak_target_power_change_pct_range"][1] <= 0.
            and run["summary"]["eventual_target_energy_change_pct_upper"] <= 0.
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--level", type=int, choices=(0, 1), default=0)
    parser.add_argument("--cases", nargs="+", choices=DRIVES, default=list(DRIVES))
    parser.add_argument("--jobs", type=int, default=6)
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    sanity_check()
    cases = tuple(dict.fromkeys(("unforced", *args.cases)))
    with ProcessPoolExecutor(max_workers=args.jobs) as pool:
        jobs = [pool.submit(run_case, args.cache, case, args.level) for case in cases]
        runs = [job.result() for job in jobs]
    diagnostic = verify(tuple(runs[0]["mesh"]))
    compare(runs, diagnostic["max_false_width_gain_pct"])
    receipt = dict(
        scope="Periodic external current layers and matched, normalized plasma and target calculations",
        layer_centers_m=[-LAYER_CENTER*METERS_PER_UNIT, LAYER_CENTER*METERS_PER_UNIT],
        layer_sigma_m=LAYER_SIGMA*METERS_PER_UNIT,
        nominal_drive_end_ms=CROSSING*SECONDS_PER_UNIT*1000.,
        width_gate_pct=WIDTH, peak_current_gate_pct=PEAK, width_diagnostic=diagnostic, results=runs,
    )
    args.output.write_text(json.dumps(receipt, indent=2, allow_nan=False) + "\n")


if __name__ == "__main__":
    main()
