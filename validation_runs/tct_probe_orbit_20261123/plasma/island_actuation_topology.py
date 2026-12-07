"""Check for distinct magnetic axes following the strongest early field passes."""

import argparse
from concurrent.futures import ProcessPoolExecutor
from itertools import product
import json
from pathlib import Path

import numpy as np

from island_crossing import fixed_points, initial_target, slice_points
from island_target_snapshots import snapshot_path
from settled_pass import SECONDS_PER_UNIT
from source import sweep_mhd as mhd


CASES = ("unforced", "early_field_8x", "early_field_reversed_8x")
OBSERVATION_TIMES = (.5, 1.1, 2.1)


def inspect(cache, case, level):
    with np.load(snapshot_path(cache, case, level)) as data:
        times = data["snapshot_time"]
        indices = [int(np.flatnonzero(np.isclose(times, t))[0]) for t in OBSERVATION_TIMES]
        fields = data["magnetic"][indices]
    grid = mhd.Grid(fields.shape[2:], "island", "sphere")
    axis, saddle, _ = initial_target(grid, mhd.initial_state(grid)[1])
    samples = []
    for time, field in zip(times[indices], fields, strict=True):
        projected = slice_points(grid, grid.transform(field), axis, saddle)
        seeds = [point["xy"] for point in projected["points"]]
        trace = fixed_points(grid, field, axis, 64 if level == 0 else 128, seeds)
        samples.append(dict(
            time_ms=float(time*SECONDS_PER_UNIT*1000),
            smallest_axial_field=float(field[2].min()),
            projected_centers=sum(point["kind"] == "O" for point in projected["points"]),
            topology=trace,
        ))
    return dict(case=case, level=level, snapshots=samples)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--levels", type=int, nargs="+", choices=(0, 1), default=[0, 1])
    args = parser.parse_args()
    with ProcessPoolExecutor(max_workers=4) as pool:
        tasks = [pool.submit(inspect, args.cache, case, level)
                 for level, case in product(args.levels, CASES)]
        runs = [task.result() for task in tasks]
    receipt = dict(scope="Local one-turn field-line search, with projected in-plane critical points as extra seeds",
                   results=runs)
    args.output.write_text(json.dumps(receipt, indent=2, allow_nan=False) + "\n")


if __name__ == "__main__":
    main()
