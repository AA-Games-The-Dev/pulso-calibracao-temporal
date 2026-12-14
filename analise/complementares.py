"""Confere os ensaios complementares da seção 4.4 sem incluí-los nas rodadas R1 a R6."""

import csv
import json
from hashlib import sha256
from pathlib import Path
from statistics import median
from zipfile import ZipFile


DADOS = Path(__file__).resolve().parents[1] / "dados"
LIMITE_MS = 200


def conferir(condicao, origem):
    if not condicao:
        raise ValueError(f"Divergência em {origem}.")


def ler(arquivo, nome, resumo=None):
    dados = arquivo.read(nome)
    if resumo is not None:
        conferir(sha256(dados).hexdigest() == resumo, nome)
    return json.loads(dados)


def julgamentos(eventos, total, origem):
    notas = [e for e in eventos if e["event"] == "judgement"]
    notas.sort(key=lambda e: e["note_index"])
    conferir([n["note_index"] for n in notas] == list(range(total)), origem)
    return notas


def julho():
    for nome, total, iniciadas, aprovados in [("desenvolvimento", 21, 20, 20), ("isolados", 2, 2, 2)]:
        with ZipFile(DADOS / "matriz" / f"{nome}.zip") as arquivo:
            resultados = [ler(arquivo, f) for f in arquivo.namelist() if f.endswith("/result.json")]
            partidas = [r for r in resultados if r["result_kind"] == "runtime_result"]
            conferir(len(resultados) == total and len(partidas) == iniciadas
                     and sum(r["passed"] for r in resultados) == aprovados, nome)
            for r in partidas:
                log = f"runs/{r['run_id']}/cases/{r['case_id']}/experiment_log.jsonl"
                eventos = list(map(json.loads, arquivo.read(log).splitlines()))
                conferir(eventos[0]["event"] == "match_start" and eventos[-1]["event"] == "match_end", log)
                conferir(all(e["case_id"] == r["case_id"] and e["run_id"] == r["run_id"]
                             for e in (eventos[0], eventos[-1])), log)
                julgamentos(eventos, 96, log)

            if nome == "desenvolvimento":
                falha, = [r for r in resultados if not r["passed"]]
                conferir(falha["case_id"] == "holdout_lane_cancellation_rejected", nome)
                # O registro antigo guarda a razão entre a duração do Step e o período-alvo.
                driver = falha["validation_driver"]
                fps, = driver["fps_pattern"]
                pico = max(driver["holdout_step_frame_ratios"]) * 1000 / fps
                conferir(fps == 60 and not driver["forced_holdout_hitches_applied"]
                         and round(pico, 3) == 853.176, nome)
    print(f"Julho | 20/21 casos aprovados | Step de {pico:.3f} ms na falha | 2/2 testes isolados".replace(".", ","))


def transicao(arquivo):
    cobertura = ler(arquivo, "transicao/cobertura_cenarios_html5.json")
    aprovados = set()
    execucoes = aceitas = 0
    for caso, tentativas in cobertura["cases"].items():
        for item in tentativas:
            execucoes += 1
            ficha = ler(arquivo, "transicao/" + item["audit"])
            nome = "transicao/" + item["audit"].replace("/audit.json", "/download.json")
            dados = ler(arquivo, nome, item["download_sha256"])
            conferir(dados["not_human_data"] and ficha["case_id"] == caso and
                     dados["build_identity"]["build_id"] == ficha["build_id"] == cobertura["build_id"], nome)
            eventos = list(map(json.loads, dados["experiment_log_jsonl"].splitlines()))
            julgamentos(eventos, 102 if caso == "web-chord-positive140" else 99, nome)
            contexto = dados["result"]["context"]
            driver = contexto["validation_driver"]
            auto = contexto["auto_calibration"]
            pico = max(driver["step_durations_ms"])
            conferir(not driver["forced_step_count"] and pico == item["max_step_ms"], nome)
            conferir((pico > LIMITE_MS) == ("unprespecified_step_over_200ms" in ficha["errors"]), nome)
            # A gravação do ajuste pelo jogo e a aprovação do ensaio são decisões distintas.
            conferir(ficha["passed"] == item["passed"] == (not ficha["errors"]), nome)
            if ficha["passed"]:
                aprovados.add(caso)
                aceitas += 1
                par = contexto["transition_probe_final_pair"]
                if caso == "web-rollback-asymmetric140":
                    conferir(auto["holdout_validation"]["passed"] and not auto["result_saved"]
                             and par == {"offset_auto": 30, "music": 0}, nome)
                elif caso == "web-loaded-incomplete140":
                    conferir(auto["loaded_offset_revalidation"]["distinct_onset_count"] == 3
                             and not auto["result_saved"] and par["music"] == 140, nome)
                else:
                    conferir(auto["result_saved"] and par["music"] == driver["known_bias_ms"], nome)
                    if caso == "web-loaded-stale-extreme":
                        conferir(auto["loaded_offset_revalidation"]["quarantined"], nome)
            elif caso == "web-variable-zero":
                razao = median(driver["holdout_step_frame_ratios"])
                regra = auto["holdout_validation"]
                conferir(razao == 1.92 and regra["maximum_median_frame_ratio"] == 1.50
                         and regra["reason"] == "regime_de_frames_instavel" and not auto["result_saved"], nome)
    conferir((execucoes, aceitas, len(aprovados)) == (11, 7, 7) and
             set(cobertura["cases"]) - aprovados == {"web-variable-zero"}, "cobertura HTML5")
    print("HTML5 | 7/11 testes aprovados | 7/8 casos com ao menos um teste aprovado")


def avaliar(arquivo, pasta, resumo, total, referencia):
    ficha = ler(arquivo, pasta + resumo)
    dados = ler(arquivo, pasta + "export-qa-local.json", ficha["export_sha256"])
    ataques = set()
    valores = {}
    partidas = 0
    for tentativa in dados["attempts"]:
        # A prévia Manual e o Tap são preparações. A coleta Fix é uma partida sem avaliação.
        etapa = tentativa["stage"]
        if etapa not in ("evaluation", "fix_evaluation", "fix_collection"):
            continue
        partidas += 1
        eventos = [e["payload"] for e in dados["events"] if e["event"] == "runtime_event"
                   and e["attempt_id"] == tentativa["attempt_id"]]
        notas = julgamentos(eventos, total, tentativa["attempt_id"])
        conferir(eventos[-1]["event"] == "match_end", pasta)
        if etapa == "fix_collection":
            continue
        metodo = tentativa["method"]
        finais = [n for n in notas if n["is_holdout_note"]]
        ataques.add(tuple((n["lane"], n["note_chart_time_ms"]) for n in finais))
        conferir(len(finais) == 16 and all(n["active_target_diff_ms"] is not None for n in finais), metodo)
        valores[metodo] = round(abs(median(n["active_target_diff_ms"] for n in finais)), 2)
        if metodo == "auto":
            auto = eventos[-1]["auto_calibration"]
            conferir(auto["session_result_applied"] and not auto["result_saved"], pasta)
    conferir(len(ataques) == 1 and valores == referencia and partidas == (2 if total == 88 else 6), pasta)
    return valores


def navegador(arquivo):
    teclado = avaliar(arquivo, "teclado_v9/", "auditoria_trilha.json", 88, {"control": 61.33, "auto": 2.33})
    tabela = arquivo.read("teclado_v9/tempos_pareados.csv").decode("utf-8-sig")
    linhas = list(csv.DictReader(tabela.splitlines()))
    for metodo, intervalo in [("control", 4.00), ("auto", 10.67)]:
        pares = [r for r in linhas if r["method"] == metodo]
        chegada = median(float(r["browser_audio_ms"]) - float(r["planned_audio_ms"]) for r in pares)
        leitura = median(float(r["game_track_ms"]) - float(r["browser_audio_ms"]) for r in pares)
        conferir(len(pares) == 88 and round(chegada, 2) == 3.33 and round(leitura, 2) == intervalo, metodo)
    print(f"Teclado v9 | 176 julgamentos | B em ms | Controle {teclado['control']:.2f} | "
          f"Auto {teclado['auto']:.2f}".replace(".", ","))

    # As duas interrupções não entram na comparação dos cinco métodos.
    for rodada, nome, pico in [("06", "export-parcial.json", 316), ("07", "export-qa-local.json", 277)]:
        parcial = ler(arquivo, f"swing_wave/rodada-{rodada}/{nome}")
        conferir(any(e["event"] == "attempt_abort" for e in parcial["events"])
                 and any(f[2] == pico for f in parcial["frames"]), rodada)
    valores = avaliar(arquivo, "swing_wave/rodada-08/", "audit.json", 99,
                      {"control": 74.50, "manual": 15.17, "tap_test": 11.00, "fix_offset": 4.69, "auto": 2.17})
    metodos = {"control": "Controle", "manual": "Manual", "tap_test": "Tap", "fix_offset": "Fix", "auto": "Auto"}
    medidas = " | ".join(f"{nome} {valores[chave]:.2f}" for chave, nome in metodos.items())
    print("Swing Wave | 594 julgamentos | B em ms | " + medidas.replace(".", ","))


if __name__ == "__main__":
    julho()
    with ZipFile(DADOS / "html5/ensaios.zip") as arquivo:
        transicao(arquivo)
        navegador(arquivo)
