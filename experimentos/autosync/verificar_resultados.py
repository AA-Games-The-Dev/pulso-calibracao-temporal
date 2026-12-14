"""Audit the frozen scoring protocol directly from exported CSVs.

This checker imports neither the experiment runner nor a calibration algorithm.
It rebuilds every subsequent segment from its seed and four terminal (or return)
lane biases, then verifies both methods, their differences and the aggregate.
"""

import argparse
import csv
import gzip
import hashlib
import json
import math
import random
from collections import defaultdict
from pathlib import Path

MEASURES = ("med_abs", "B", "pg_pct", "miss_pct")
EXPECTED_SEEDS = set(range(20261204, 20261236))
ID_FIELDS = ("cohort", "run", "case", "continuation")
OUT_FILES = ("inventario.csv", "pares.csv", "sementes.csv.gz")


def require(condition, problem):
    if not condition:
        raise ValueError(problem)


def identity(row):
    return tuple(row[field] for field in ID_FIELDS)


def equal_exported(actual, expected, field):
    require(math.isclose(float(actual), expected, abs_tol=1e-8, rel_tol=1e-11),
            f"{field}: found {actual}, expected {expected}")


def independent_scores(bias_by_lane, seed, adjustment):
    rng = random.Random(seed)
    taps = [target + rng.uniform(-12.0, 12.0) for target in bias_by_lane * 8]
    signed = sorted(adjustment - tap for tap in taps)
    absolute = sorted(abs(error) for error in signed)
    # The evaluation always has 32 numeric timestamps, including software Misses.
    return {
        "med_abs": (absolute[15] + absolute[16]) / 2,
        "B": abs((signed[15] + signed[16]) / 2),
        "pg_pct": 100 * sum(error <= 80 for error in absolute) / 32,
        "miss_pct": 100 * sum(error > 200 for error in absolute) / 32,
    }


def lane_targets(schedule, final):
    result = []
    def lane_value(values, i):
        return values[i] if i < len(values) else 0
    for lane in range(4):
        bias = schedule["known_bias_ms"] + lane_value(schedule["lane_bias_ms"], lane)
        if final:
            bias += schedule["drift_end_ms"] + schedule["holdout_shift_ms"]
            bias += lane_value(schedule["holdout_lane_bias_ms"], lane)
        else:
            bias += schedule["drift_start_ms"]
        result.append(bias)
    return result


def check_native_sources(inventory, pairs, archives):
    native = {}
    for cohort, archive in archives.items():
        with gzip.open(archive, "rt", encoding="utf8") as file:
            for line in file:
                row = json.loads(line)
                key = (cohort, row["run"], row["case"])
                require(key not in native, f"{key}: duplicate native record")
                native[key] = row
    inventory_keys = {tuple(row[field] for field in ID_FIELDS[:-1]) for row in inventory}
    require(set(native) == inventory_keys, "Inventory coverage differs from the native archives")
    for row in inventory:
        key = tuple(row[field] for field in ID_FIELDS[:-1])
        record = native[key]
        for source, csv_field in (("valid", "temporal"), ("integral", "contract"),
                                  ("applicability", "status")):
            require(str(record[source]) == row[csv_field], f"{key}: inventory {csv_field}")
        if not (record["valid"] and record["applicability"] == "gameplay"):
            continue
        initial = lane_targets(record["schedule"], final=False)
        terminal = lane_targets(record["schedule"], final=True)
        scenarios = {"terminal": terminal}
        if terminal != initial:
            scenarios["retorno"] = initial
        require({item[-1] for item in pairs if item[:-1] == key} == set(scenarios),
                f"{key}: external continuation coverage differs from the schedule")
        for continuation, expected in scenarios.items():
            pair = pairs[(*key, continuation)]
            require(list(map(float, pair["truth"].split("/"))) == expected,
                    f"{key}: external continuation differs from native scenario")
            equal_exported(pair["pulso_offset"], record["effective"], (key, "reused PULSO offset"))
            equal_exported(pair["initial"], record["initial"], (key, "initial"))
            trace = json.dumps(record["events"], sort_keys=True).encode()
            require(hashlib.sha256(trace).hexdigest() == pair["trace"], f"{key}: raw input identity")


def audit(data, archives=None):
    with (data / "pares.csv").open(encoding="utf8", newline="") as file:
        pairs = list(csv.DictReader(file))
    with (data / "inventario.csv").open(encoding="utf8", newline="") as file:
        inventory = list(csv.DictReader(file))
    grouped = defaultdict(list)
    with gzip.open(data / "sementes.csv.gz", "rt", encoding="utf8", newline="") as file:
        for row in csv.DictReader(file):
            grouped[identity(row)].append(row)

    keyed = {identity(row): row for row in pairs}
    require(len(keyed) == len(pairs) > 0, "Missing pairs or duplicate run/case/continuation")
    inventory_keys = [tuple(row[field] for field in ID_FIELDS[:-1]) for row in inventory]
    require(len(inventory_keys) == len(set(inventory_keys)), "Duplicate case in inventory")
    eligible = {item for item, row in zip(inventory_keys, inventory)
                if row["temporal"] == "True" and row["status"] == "gameplay"}
    require({key[:-1] for key in keyed} == eligible, "Pair eligibility differs from inventory")
    require(set(grouped) == set(keyed), "A paired group has missing or extra seed sets")
    if archives:
        check_native_sources(inventory, keyed, archives)

    # Group membership is validated before evaluating the reported numeric fields.
    for key, group in grouped.items():
        pair = keyed[key]
        require(len(group) == 32 and {int(row["seed"]) for row in group} == EXPECTED_SEEDS,
                f"{key}: expected the 32 distinct protocol seeds")
        biases = list(map(float, pair["truth"].split("/")))
        require(len(biases) == 4 and all(map(math.isfinite, biases)), f"{key}: bad lane targets")
        for row in group:
            for method in ("pulso", "sm"):
                values = independent_scores(biases, int(row["seed"]), float(pair[method + "_offset"]))
                for field, value in values.items():
                    name = f"{method}_{field}"
                    equal_exported(row[name], value, (key, row["seed"], name))
            for field in MEASURES:
                delta = float(row["pulso_" + field]) - float(row["sm_" + field])
                equal_exported(row["delta_" + field], delta, (key, field))
        for field in MEASURES:
            for method in ("pulso", "sm", "delta"):
                name = f"{method}_{field}"
                mean = sum(float(row[name]) for row in group) / len(group)
                equal_exported(pair[name], mean, (key, name))

    return {
        "verified": True,
        "inventory_rows": len(inventory),
        "eligible_run_cases": len(eligible),
        "paired_continuations": len(pairs),
        "paired_seed_rows": sum(map(len, grouped.values())),
        "numeric_checks_per_seed": 12,
        "native_archives": {name: hashlib.sha256(path.read_bytes()).hexdigest()
                            for name, path in (archives or {}).items()},
        "sha256": {name: hashlib.sha256((data / name).read_bytes()).hexdigest() for name in OUT_FILES},
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path, nargs="?", default=Path(__file__).resolve().parents[2] / "dados/autosync/resultados")
    parser.add_argument("--json", type=Path, help="Also write the validation receipt to this file")
    parser.add_argument("--historico", type=Path, help="Cross-check the historical portable input archive")
    parser.add_argument("--novos", type=Path, help="Cross-check the prospective portable input archive")
    args = parser.parse_args()
    archives = {name: path for name, path in (("historico", args.historico), ("novo", args.novos)) if path}
    report = json.dumps(audit(args.results, archives), indent=2, ensure_ascii=False) + "\n"
    if args.json is not None:
        args.json.write_text(report, encoding="utf8")
    print(report, end="")
