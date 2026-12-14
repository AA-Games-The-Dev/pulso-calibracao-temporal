"""Ensaio de sensibilidade dos estimadores fixos de compensacao temporal."""

import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import platform
import random
import statistics
import sys


ROOT = Path(__file__).resolve().parent


def scenarios(plan):
    bias = plan["base_bias_ms"]
    offset = plan["contamination_magnitude_ms"]
    shift = plan["future_shift_ms"]
    for clean_bias in plan["additional_clean_biases_ms"]:
        yield {"id": f"clean_{clean_bias}", "bias_ms": clean_bias, "outliers_ms": [], "shift": "none"}
    for count in plan["one_sided_contaminated_counts"]:
        yield {"id": f"one_sided_{count}", "bias_ms": bias, "outliers_ms": [offset] * count, "shift": "none"}
    count = plan["balanced_contaminated_count"] // 2
    yield {"id": "balanced", "bias_ms": bias, "outliers_ms": [offset] * count + [-offset] * count, "shift": "none"}
    for kind in ("linear", "step"):
        yield {"id": f"{kind}_shift", "bias_ms": bias, "outliers_ms": [], "shift": kind, "future_shift_ms": shift}


def observations(case, acquisition_noise, holdout_noise, outlier_order):
    bias = case["bias_ms"]
    shift = case.get("future_shift_ms", 0)
    start = [bias + noise for noise in acquisition_noise]
    if case["shift"] == "linear":
        start = [value + shift * i / (len(start) - 1) for i, value in enumerate(start)]
    for index, outlier in zip(outlier_order, case["outliers_ms"]):
        start[index] += outlier
    truth = bias + shift
    return start, [truth + noise for noise in holdout_noise], truth


def trial_metrics(candidate, holdout, truth):
    residual = [candidate - tap_bias for tap_bias in holdout]
    return {"candidate_ms": candidate, "abs_error_to_programmed_bias_ms": abs(candidate - truth),
            "holdout_B_ms": abs(statistics.median(residual)),
            "holdout_median_absolute_error_ms": statistics.median(map(abs, residual))}


def summarize(trials, tolerance_ms):
    values = [trial["abs_error_to_programmed_bias_ms"] for trial in trials]
    return {
        "candidate_median_ms": statistics.median(row["candidate_ms"] for row in trials),
        "oracle_abs_error_median_ms": statistics.median(values),
        "oracle_abs_error_p95_ms": statistics.quantiles(values, n=100, method="inclusive")[94],
        "at_or_below_tolerance_n": sum(value <= tolerance_ms for value in values),
        "holdout_B_median_ms": statistics.median(row["holdout_B_ms"] for row in trials),
        "holdout_median_absolute_error_median_ms": statistics.median(
            row["holdout_median_absolute_error_ms"] for row in trials),
    }


def run(plan):
    all_cases = list(scenarios(plan))
    rng = random.Random(plan["seed"])
    observations_by_case = defaultdict(list)
    jitter = plan["uniform_jitter_half_width_ms"]
    for _ in range(plan["replicates_per_scenario"]):
        acquisition = [rng.uniform(-jitter, jitter) for _ in range(plan["acquisition_inputs"])]
        holdout = [rng.uniform(-jitter, jitter) for _ in range(plan["holdout_inputs"])]
        order = list(range(len(acquisition)))
        rng.shuffle(order)
        for case in all_cases:
            start, later, truth = observations(case, acquisition, holdout, order)
            mean = trial_metrics(statistics.fmean(start), later, truth)
            median = trial_metrics(statistics.median(start), later, truth)
            observations_by_case[case["id"]].append((mean, median))

    result = []
    for case in all_cases:
        pairs = observations_by_case[case["id"]]
        mean, median = zip(*pairs)
        tolerance = plan["diagnostic_tolerance_ms"]
        result.append({
            **case,
            "mean": summarize(mean, tolerance),
            "median": summarize(median, tolerance),
            "median_better_n": sum(
                b["abs_error_to_programmed_bias_ms"] < a["abs_error_to_programmed_bias_ms"] for a, b in pairs),
        })
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        specification = (ROOT.parent / "dados/sensibilidade/plano.json").read_bytes()
        plan = json.loads(specification)
        result = {"plan": plan, "plan_sha256": hashlib.sha256(specification).hexdigest(),
                  "python_version": platform.python_version(), "cases": run(plan)}
        with args.output.open("x", encoding="utf-8") as stream:
            json.dump(result, stream, ensure_ascii=False, allow_nan=False, indent=2)
            stream.write("\n")
        print(f"{len(result['cases'])} cenarios conferidos.")
        return 0
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
