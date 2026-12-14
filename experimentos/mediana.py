"""Compara estimadores na matriz nativa por replay dos tempos registrados."""

import argparse
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path
import statistics
import sys
import zipfile


ROOT = Path(__file__).resolve().parents[1] / "dados/mediana"
BUDGET = 32
CORRECTION_RANGE_MS = 300
MIN_HOLDOUT_INPUTS = 8
TOLERANCE_MS = 0.001
MATCH_REPORT = "transition_probe_result.json"
EXPERIMENT_LOG = "experiment_log.jsonl"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def check_payload(root, registry, case, name):
    relative = f"{case}/{name}"
    with zipfile.ZipFile(root / "logs.zip") as archive:
        payload = archive.read(relative)
    expected = registry[relative]
    require(len(payload) == expected["bytes"] and hashlib.sha256(payload).hexdigest() == expected["sha256"],
            f"Arquivo fora da matriz congelada: {relative}")
    return payload.decode("utf-8-sig")


def pair_inputs(spawns, rows, context):
    notes = defaultdict(list)
    for note in spawns:
        notes[note["lane"]].append(note)

    taps = [
        row for row in rows
        if row.get("input_source") == "validation_driver" and row.get("event") in {"judgement", "input_attempt"}
    ]
    require(len(taps) == context["validation_driver"]["attempted_count"], "Quantidade de toques diverge do driver.")
    paired = {}
    for tap in taps:
        time = tap["input_event_time_ms"]
        require(is_number(time) and tap["event_time_basis"] == "scheduled", "Relógio do toque incompatível.")
        choices = [note for note in notes[tap["lane"]] if abs(time - note["chart_time_ms"]) <= CORRECTION_RANGE_MS]
        require(len(choices) == 1, "O pareamento nominal exige uma única nota na janela de associação.")
        note = choices[0]
        index = int(note["note_index"])
        require(index not in paired, "Dois toques foram pareados à mesma nota.")
        error = note["chart_time_ms"] - time
        require(tap["note_index"] == index and is_number(tap.get("raw_chart_diff_ms"))
                and abs(tap["raw_chart_diff_ms"] - error) <= TOLERANCE_MS,
                "O pareamento recalculado diverge dos campos registrados.")
        paired[index] = {"index": index, "time_ms": time, "raw_error_ms": error,
                         "event": tap["event"], "holdout": note["holdout"]}
    return sorted(paired.values(), key=lambda tap: (tap["time_ms"], tap["index"]))


def residual_summary(holdout, offset):
    if offset is None or len(holdout) < MIN_HOLDOUT_INPUTS:
        return None
    residuals = [tap["raw_error_ms"] + offset for tap in holdout]
    return {"signed_median_ms": statistics.median(residuals),
            "B_ms": abs(statistics.median(residuals)),
            "median_absolute_error_ms": statistics.median(map(abs, residuals))}


def compare_case(result, rows, audit):
    require(result.get("not_human_data") is True and result["full_chart_completed"], "O ensaio deve ser técnico e completo.")
    context = result["context"]
    spawns = result["spawns"]
    require(len(spawns) == context["total_notes"] and {n["note_index"] for n in spawns} == set(range(len(spawns))),
            "Os spawns não cobrem o chart uma vez por nota.")
    require(len({n["chart_time_ms"] for n in spawns}) == len(spawns), "Este replay usa charts sem acordes.")
    require(all(r["match_runtime_id"] == context["match_runtime_id"] for r in rows), "O log mistura partidas.")
    paired = pair_inputs(spawns, rows, context)
    partition = context["transition_probe_partition"]
    acquire_end = partition["acquisition_end_note_index"]
    holdout_start = partition["holdout_start_note_index"]
    require(all(n["holdout"] == (n["note_index"] >= holdout_start) for n in spawns),
            "A fronteira registrada diverge das notas do holdout.")
    first_taps = [tap for tap in paired if tap["index"] < acquire_end][:BUDGET]
    raw_candidate = -statistics.median(tap["raw_error_ms"] for tap in first_taps) if len(first_taps) == BUDGET else None
    holdout = [tap for tap in paired if tap["holdout"]]
    holdout_notes = [note for note in spawns if note["holdout"]]

    auto = context["auto_calibration"]
    snapshot = context["holdout_snapshot"]["total_offset_ms"]
    require(all(abs(note["offset_ms"] - snapshot) <= TOLERANCE_MS for note in holdout_notes),
            "Compensação mudou dentro do holdout.")
    fine = auto["samples_ms"]
    require(len(fine) == auto["sample_count"] and all(is_number(v) for v in fine), "Amostras Fine incompletas.")
    fine_median = -statistics.median(fine) if len(fine) == BUDGET else None
    fine_mean = -statistics.fmean(fine) if len(fine) == BUDGET else None
    require(fine_median is None or abs(snapshot - fine_median) <= TOLERANCE_MS,
            "A mediana Fine não reproduz a compensação do holdout.")

    return {
        "case_id": result["case_id"],
        "raw_acquisition_inputs_used": len(first_taps),
        "raw_acquisition_note_indices": [tap["index"] for tap in first_taps],
        "raw_acquisition_inputs_originally_rejected": sum(tap["event"] == "input_attempt" for tap in first_taps),
        "holdout_expected_notes": len(holdout_notes), "holdout_observed_inputs": len(holdout),
        "holdout_note_indices": [tap["index"] for tap in holdout],
        "raw_median_candidate_ms": raw_candidate,
        "auto_frozen_ms": snapshot, "auto_did_persist": audit["persisted"],
        "auto_holdout_reason": audit["holdout_reason"],
        "auto_fine_n": len(fine), "fine_median_candidate_ms": fine_median, "fine_mean_candidate_ms": fine_mean,
        "raw_median_holdout": residual_summary(holdout, raw_candidate),
        "auto_frozen_holdout": residual_summary(holdout, snapshot),
        "fine_mean_holdout": residual_summary(holdout, fine_mean),
    }


def run(root):
    matrix_bytes = (root / "frozen_matrix_r2_audit.json").read_bytes()
    matrix = json.loads(matrix_bytes)
    require(matrix["passed"] and matrix["one_toolchain_across_cases"], "A matriz de origem precisa estar auditada.")
    registry = {record["path"]: record for record in matrix["artifacts"]}
    outcomes = []
    for audit in matrix["cases"]:
        case = audit["case_id"]
        require(audit["passed"], f"Cenário de origem inválido: {case}")
        result = json.loads(check_payload(root, registry, case, MATCH_REPORT))
        require(result["case_id"] == case, "Identificação do cenário divergente.")
        lines = check_payload(root, registry, case, EXPERIMENT_LOG).splitlines()
        run_rows = [json.loads(line) for line in lines if line.strip()]
        outcomes.append(compare_case(result, run_rows, audit))
    return {
        "matrix_sha256": hashlib.sha256(matrix_bytes).hexdigest(), "technical_qa_only": True,
        "input_budget": BUDGET, "nominal_association_window_ms": CORRECTION_RANGE_MS,
        "min_numeric_holdout_inputs": MIN_HOLDOUT_INPUTS, "cases": outcomes,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    try:
        result = run(ROOT)
        with args.output.open("x", encoding="utf-8") as stream:
            json.dump(result, stream, indent=2, ensure_ascii=False, allow_nan=False)
            stream.write("\n")
        print(f"{len(result['cases'])} casos conferidos.")
        return 0
    except (OSError, KeyError, TypeError, ValueError) as error:
        print(error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
