"""Compare weaker momentum coupling and earlier localized magnetic forcing."""

import argparse
from concurrent.futures import ProcessPoolExecutor, as_completed
from dataclasses import asdict, dataclass
from functools import partial
import json
from pathlib import Path

import numpy as np

import island_target as target
from island_crossing import CROSSING
from island_target_snapshots import record, snapshot_path
from settled_pass import SECONDS_PER_UNIT


@dataclass(frozen=True)
class Forcing:
    base_case: str
    duration: float = CROSSING
    field_scale: float = 1.
    mask_scale: float = 1.

    def apply(self, original):
        def model(grid, time, solid, field):
            source, mask, center, velocity = original(grid, time*CROSSING/self.duration, solid, field)
            if source is not None:
                source *= self.field_scale
            if mask is not None:
                mask *= self.mask_scale
            return source, mask, center, velocity

        return model


CASES = {
    "unforced": Forcing("unforced"),
    "centered_field": Forcing("centered_field"),
    "momentum_05": Forcing("centered_solid", mask_scale=.05),
    "momentum_20": Forcing("centered_solid", mask_scale=.20),
    "field_4x": Forcing("centered_field", field_scale=4.),
    "early_field_4x": Forcing("centered_field", duration=1., field_scale=4.),
    "early_field_reversed_4x": Forcing("centered_field", duration=1., field_scale=-4.),
    "early_field_8x": Forcing("centered_field", duration=1., field_scale=8.),
    "early_field_reversed_8x": Forcing("centered_field", duration=1., field_scale=-8.),
}
MIN_REDUCTION_PCT = 1.


def run_case(cache, case, level):
    forcing = CASES[case]
    record(cache, case, level, base_case=forcing.base_case, modify_model=forcing.apply)
    result = target.analyze(cache, case, level)
    with np.load(snapshot_path(cache, case, level)) as data:
        result.update(
            forcing=asdict(forcing), crossing_midpoint_ms=500.*forcing.duration*SECONDS_PER_UNIT,
            exhaust_peak=float(data["exhaust_power"].max()),
            net_probe_work=float(data["net_probe_work"]),
            energy_budget_residual=float(data["budget_residual"]), minimum_heat=float(data["minimum_heat"]),
        )
    return result


def assess(runs):
    target.match_controls(runs)
    control = next(run for run in runs if run["case"] == "unforced")
    for run in runs:
        rows = [row for series in run["targets"].values() for row in series]
        change = 100.*(run["escaped_energy"]/control["escaped_energy"]-1.)
        peak_range = [min(row["peak_target_power_change_pct"] for row in rows),
                      max(row["peak_target_power_change_pct"] for row in rows)]
        matched_bounds = [(row["eventual_arrived_energy_lower"], row["eventual_arrived_energy_upper"],
                           baseline["eventual_arrived_energy_lower"])
                          for placement, series in run["targets"].items()
                          for row, baseline in zip(series, control["targets"][placement], strict=True)]
        worst_energy_change = max(100.*(upper/reference-1.) for _, upper, reference in matched_bounds)
        run["comparison"] = dict(
            escaped_energy_change_pct=change,
            exhaust_peak_change_pct=100.*(run["exhaust_peak"]/control["exhaust_peak"]-1.),
            target_peak_power_change_range_pct=peak_range,
            worst_case_eventual_energy_change_pct=worst_energy_change,
            largest_unresolved_energy_fraction=max(0., max(1.-lower/upper for lower, upper, _ in matched_bounds)),
            passes_screen=(peak_range[1] <= -MIN_REDUCTION_PCT and worst_energy_change <= -MIN_REDUCTION_PCT),
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--level", type=int, choices=(0, 1), required=True)
    parser.add_argument("--cases", nargs="+", choices=CASES, default=list(CASES))
    parser.add_argument("--jobs", type=int, default=8)
    args = parser.parse_args()
    target.sanity_check()
    args.cache.mkdir(parents=True, exist_ok=True)
    cases = tuple(dict.fromkeys(("unforced", *args.cases)))
    with ProcessPoolExecutor(max_workers=args.jobs) as pool:
        task = partial(run_case, args.cache, level=args.level)
        tasks = [pool.submit(task, case) for case in cases]
        runs = [entry.result() for entry in as_completed(tasks)]
    runs.sort(key=lambda run: cases.index(run["case"]))
    assess(runs)
    receipt = dict(
        scope="Normalized slab scan with exhaust mapped to two ideal absorbing plates",
        assumed_half_gap_diffusion_time_ms=target.DIFFUSION_SCALE_MS,
        minimum_reduction_pct=MIN_REDUCTION_PCT, results=runs,
    )
    args.output.write_text(json.dumps(receipt, indent=2, allow_nan=False) + "\n")


if __name__ == "__main__":
    main()
