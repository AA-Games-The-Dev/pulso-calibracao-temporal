"""Confere os dados do PULSO usados na comparação com o AutoSync Song.

Os horários dos toques vêm dos registros das partidas. Os tempos programados
servem para conferir a associação de cada toque à nota correspondente.
A verificação abrange os resultados e os logs publicados. Os resumos originais
das rodadas e os arquivos de execução do GameMaker não acompanham esta seleção.
"""

import gzip
import hashlib
import json
import math
from collections import Counter
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "dados"
ARCHIVE = DATA / "autosync/pulso_native.jsonl.gz"
NEW_ARCHIVE = DATA / "autosync/pulso_novo.jsonl.gz"
SCHEMA = "pulso-paired-native/1"
RUNS = (
    "20260731T110644508Z-662d3e59",
    "20260731T124919957Z-7516cd68",
    "20260731T131345000Z-a2c24e25",
    "20260731T141743064Z-fe50d85f",
    "20260731T144251464Z-e08e272f",
    "20260731T150743246Z-639a3738",
)

# O protocolo de dezembro usa o mesmo mapa das rodadas de julho.
NEW_RUN = "20261204T211857364Z-806b8c21"
NEW_CASES = {
    "fixed_p0": 0, "fixed_p40": 40, "fixed_m40": -40,
    "fixed_p80": 80, "fixed_m80": -80, "fixed_p100": 100, "fixed_m100": -100,
    "jitter_p40": 40, "outliers_p40": 40, "shift_p40": 40,
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def close(left, right):
    return math.isclose(left, right, abs_tol=1e-6, rel_tol=0)


def expected_delay(i, lane, size, split, v):
    final = i >= split
    phase = v["outlier_phase"]
    cadence = v["outlier_every_n"]
    enabled = v["outlier_apply_to_holdout" if final else "outlier_apply_to_acquisition"]
    extra = 0
    if enabled and cadence and i >= phase and (i - phase) % cadence == 0:
        signed = -1 if v["outlier_alternating"] and ((i - phase) // cadence) % 2 else 1
        extra = signed * v["outlier_offset_ms"]
    drift = v["drift_start_ms"] + (v["drift_end_ms"] - v["drift_start_ms"]) * i / (size - 1)
    jitter = v["jitter_pattern_ms"]
    lane_bias = v["lane_bias_ms"]
    final_lane = v["holdout_lane_bias_ms"]
    return (v["known_bias_ms"] + drift + jitter[i % len(jitter)] + extra
            + (lane_bias[lane] if lane < len(lane_bias) else 0)
            + (final_lane[lane] if final and lane < len(final_lane) else 0)
            + (v["holdout_shift_ms"] if final else 0))


def skipped(i, split, v):
    prefix, local_index = ("holdout", i - split) if i >= split else ("acquisition", i)
    phase, cadence = v[prefix + "_miss_phase"], v[prefix + "_miss_every_n"]
    return cadence > 0 and local_index >= phase and (local_index - phase) % cadence == 0


def read_events(log, result, notes):
    start, end = log[0], log[-1]
    counts = Counter(e["event"] for e in log)
    require(start["event"] == "match_start" and end["event"] == "match_end" and
            counts["match_start"] == counts["match_end"] == counts["holdout_frozen"] == 1
            and counts["match_abort"] == 0, "limites da partida")
    frozen = next(e for e in log if e["event"] == "holdout_frozen")
    split = int(frozen["holdout_start_note_index"])
    size = len(notes)
    require(start["chart_id"] == result["chart_id"] == frozen["chart_id"], "identificação do mapa")
    require(start["total_notes"] == result["total_notes"] == size and 0 < split < size, "quantidade de notas")
    for e in log:
        require((e["run_id"], e["case_id"], e["match_runtime_id"]) ==
                (result["run_id"], result["case_id"], start["match_runtime_id"]), "identificação do evento")
    judgements = sorted((e for e in log if e["event"] == "judgement"), key=lambda e:e["note_index"])
    require([j["note_index"] for j in judgements] == list(range(size)), "um julgamento por nota")
    inputs = [e for e in log if e["event"] in ("input_attempt", "judgement")
              and e["input_source"] == "validation_driver"]
    require(all(e["event_time_basis"] == "scheduled" and
                close(e["runtime_song_time_ms"] - e["input_event_time_ms"], e["input_event_lateness_ms"])
                for e in inputs), "relógio ou atraso do evento")
    v = result["validation_driver"]
    events, history, seen = [], [], set()
    previous = None
    for i, (note, j) in enumerate(zip(notes, judgements)):
        t, lane = note["time"], note["lane"]
        require(lane == j["lane"] and close(t, j["note_chart_time_ms"]) and
                bool(j["is_holdout_note"]) == (i >= split), "identificação ou trecho da nota")
        expected = t + expected_delay(i, lane, size, split, v)
        matches = [idx for idx, e in enumerate(inputs)
                   if e["lane"] == lane and close(e["input_event_time_ms"], expected)]
        omitted = skipped(i, split, v)
        require(len(matches) == (0 if omitted else 1), f"toques previstos para a nota {i}")
        u = None
        if matches:
            idx = matches[0]
            require(idx not in seen, "toque contado duas vezes")
            seen.add(idx)
            source = inputs[idx]
            u = source["input_event_time_ms"]
        events.append({"i": i, "lane": lane, "t": t, "u": u})
        offset = j["note_applied_total_offset_ms"]
        require(close(j["note_target_time_ms"], t + offset), "instante de julgamento da nota")
        if i >= split:
            require(close(offset, frozen["total_offset_ms"]), "alteração do ajuste no trecho final")
        if previous is None or not close(offset, previous):
            history.append([i, offset])
        previous = offset
    c = result["event_conservation"]
    require(len(seen) == len(inputs) == c["attempted_count"] == v["attempted_count"],
            "contagem de toques")
    require(size - len(inputs) == c["planned_miss_count"] == v["planned_miss_count"],
            "contagem de omissões")
    return events, history, split, counts


def fields(result, log):
    initial_state = log[0]["initial_state"]
    require(initial_state["calibration_method"] == "auto", "modo Auto desativado")
    require(all(close(initial_state[k], 0) for k in
                ("offset_user_active_ms", "offset_global_jogador_active_ms",
                 "offset_perfil_active_ms", "offset_live_session_ms")), "ajustes iniciais adicionais")
    initial = initial_state["offset_auto_musica_active_ms"]
    a = result["auto_calibration"]
    end = log[-1]["final_state"]
    learned = result["learned_offset_ms"]
    require(close(end["offset_auto_musica_active_ms"], learned), "ajuste após a partida")
    before, after = result["persistence_snapshot_before"], result["persistence_snapshot_after"]
    if a["persistence_mode"] == "session_only_memory":
        require(before == after, "gravação em disco no modo de sessão")
        require(a["session_result_applied"] or close(learned, initial), "resultado em memória")
        destination = "session"
    else:
        require(before["chart_music_ms"] is not None and close(initial, before["chart_music_ms"]), "ajuste inicial em disco")
        require(after["chart_music_ms"] is not None and close(learned, after["chart_music_ms"]), "ajuste final em disco")
        destination = "declared_context"
    h = result["holdout_validation"]
    return {"initial": initial, "effective": learned, "candidate": result["candidate_offset_ms"],
            "gate": h["passed"], "reason": h["reason"], "destination": destination,
            "holdout_errors": h["errors"], "gate_evaluated": h["evaluated"],
            "product_persisted": result["product_persisted"],
            "holdout_offset": result["holdout_snapshot"]["total_offset_ms"],
            "holdout_B": h["absolute_median_ms"], "persistence_error": a["persistence_error"]}


def load_records(path=ARCHIVE):
    with gzip.open(path, "rt", encoding="utf8") as stream:
        rows = [json.loads(line) for line in stream]
    require(all(r["schema"] == SCHEMA for r in rows), "formato de registro desconhecido")
    return rows


def rebuild(result, log, notes, chart_sha, bias):
    """Reconstrói os campos que podem ser verificados com os arquivos publicados."""
    row = dict(schema=SCHEMA, run=result["run_id"], case=result["case_id"],
               kind=result["result_kind"], expected_outcome=result["expected_outcome"],
               integral=result["passed"], nominal_bias=bias, chart_sha256=chart_sha)
    if row["kind"] == "request_rejection":
        require(result["request_rejected"] and log is None, "solicitação recusada com partida")
        row.update(applicability="no_gameplay", events=[], history=[], initial=None, effective=None,
                   candidate=None, gate=None, valid=False, reason=result["request_rejection_reason"],
                   schedule=None)
        return row

    require(row["kind"] == "runtime_result" and log, "partida sem registros")
    require(result["experiment_log_boundary_ok"] and result["settings_binary_restore_verified"],
            "falha no registro ou na restauração das configurações")
    driver = result["validation_driver"]
    require(result["known_bias_ms"] == driver["known_bias_ms"] == bias, "viés programado")
    events, history, split, counts = read_events(log, result, notes)
    require(split == 80, "início do trecho de validação")
    row["schedule"] = {key: driver[key] for key in (
        "known_bias_ms", "drift_start_ms", "drift_end_ms", "lane_bias_ms",
        "holdout_lane_bias_ms", "holdout_shift_ms",
    )}
    row.update(fields(result, log))
    row.update(applicability="gameplay", valid=result["technical_execution_gate_valid"],
               execution_errors=result["unexpected_execution_gate_errors"], split=split,
               max_unforced_step=result["maximum_unforced_step_ms"],
               max_dispatch_lateness=result["maximum_input_event_lateness_ms"],
               events=events, history=history, logged_input_attempts=counts["input_attempt"])
    # O limite de tempo exclui as pausas provocadas de propósito pelo ensaio.
    timely = max(row["max_unforced_step"], row["max_dispatch_lateness"]) <= 200
    require(row["valid"] == timely == (not row["execution_errors"]), "validade temporal")
    return row


def check_case(archive, prefix, row, notes, chart_sha, bias):
    base = f"{prefix}{row['run']}/cases/{row['case']}/"
    hashes = row["artifact_sha256"]
    files = {base + "result.json": "result"}
    if "experiment_log" in hashes:
        files[base + "experiment_log.jsonl"] = "experiment_log"

    payload = {}
    for path, key in files.items():
        raw = archive.read(path)
        require(hashlib.sha256(raw).hexdigest() == hashes[key], f"SHA-256 de {path}")
        payload[key] = raw
    result = json.loads(payload["result"])
    log = None
    if "experiment_log" in payload:
        log = [json.loads(line) for line in payload["experiment_log"].splitlines()]

    # Os arquivos de infraestrutura não estão nos ZIPs. Seus hashes foram preservados
    # no registro de origem, mas só os dois arquivos acima podem ser relidos aqui.
    expected = {k: v for k, v in row.items() if k not in ("artifact_sha256", "summary_sha256")}
    actual = rebuild(result, log, notes, chart_sha, bias)
    for key in sorted(set(actual) | set(expected)):
        require(key in actual and key in expected and actual[key] == expected[key],
                f"divergência no campo {key}")
    return files


def check_series(path, logs, prefix, runs, cases, notes, chart_sha, expected_sha):
    require(digest(path) == expected_sha, f"SHA-256 de {path.name}")
    rows = load_records(path)
    expected = {(run, case) for run in runs for case in cases}
    require(len(rows) == len(expected) and {(r["run"], r["case"]) for r in rows} == expected,
            f"rodada ou cenário ausente, repetido ou inesperado em {path.name}")
    with ZipFile(logs) as archive:
        files = set()
        for row in rows:
            try:
                files.update(check_case(archive, prefix, row, notes, chart_sha, cases[row["case"]]))
            except (KeyError, ValueError) as exc:
                raise ValueError(f"{row['run']}/{row['case']}: {exc}") from exc
        require(len(archive.namelist()) == len(files) and set(archive.namelist()) == files,
                f"conteúdo inesperado em {logs.name}")
    started = sum(r["kind"] == "runtime_result" for r in rows)
    valid = sum(r["valid"] for r in rows)
    return len(rows), started, valid


def main():
    chart = ROOT / "gamemaker/datafiles/charts/tutorial_chart.json"
    notes = read_json(chart)["notes"]
    require(len(notes) == 96 and all(n["lane"] in range(4) and n["time"] >= 0 for n in notes)
            and all(a["time"] < b["time"] for a, b in zip(notes, notes[1:])), "mapa de 96 notas")
    matrix = read_json(ROOT / "gamemaker/tools/auto_calibration_stress_cases.json")
    cases = {case["case_id"]: case["known_bias_ms"] for case in matrix}
    require(len(cases) == len(matrix) == 23, "matriz de julho")
    hashes = read_json(DATA / "autosync/resultados/validacao_independente.json")["native_archives"]
    july = check_series(ARCHIVE, DATA / "matriz/rodadas.zip", "runs/", RUNS, cases,
                        notes, digest(chart), hashes["historico"])
    december = check_series(NEW_ARCHIVE, DATA / "autosync/brutos_windows.zip", "", (NEW_RUN,),
                            NEW_CASES, notes, digest(chart), hashes["novo"])
    require(july == (138, 132, 124) and december == (10, 10, 10), "contagens por série")
    for month, (total, started, valid) in [("Julho", july), ("Dezembro", december)]:
        print(f"{month} de 2026 | {total} casos | {started} partidas iniciadas | "
              f"{valid} dentro do limite de tempo | {started - valid} invalidadas")


if __name__ == "__main__":
    main()
