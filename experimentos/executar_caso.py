"""Executa um cenário da matriz de julho em um perfil de teste do Windows.

O jogo cria seus próprios arquivos. A pasta do jogo e a de saída precisam
ser novas. A conferência abaixo cobre a identificação e o registro da partida.
Não refaz a auditoria do compilador nem a comparação entre rodadas.
"""

import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import uuid


MATRIZ = Path(__file__).resolve().parents[1] / "gamemaker/tools/auto_calibration_stress_cases.json"
SHA256 = "e644e266706e3988027d7f736ccca57bd790fca88311d7dd3b1c34e44dd59aa9"
SEQUENCIA = "auto_calibration_stress_validation"
JOGO = "TCC_auto_calibration"
TEMPO_MAXIMO = 240
TOTAL_NOTAS = 96


def ler_casos(dezembro=False):
    arquivo = MATRIZ
    esperado = SHA256
    if dezembro:
        arquivo = Path(__file__).resolve().parents[1] / "dados/autosync/cenarios.json"
        esperado = "b26b4cca846dd16a15edbbccf9d191667e0e71c5b567566a68ca4af2f1f9867e"
    dados = arquivo.read_bytes().replace(b"\r\n", b"\n")
    if hashlib.sha256(dados).hexdigest() != esperado:
        raise ValueError("Os cenários diferem dos usados no ensaio.")
    return {c["case_id"]: c for c in json.loads(dados)}


def pedido(caso):
    # Os casos restritos à sessão omitem um dos dois identificadores.
    return {
        "sequence": SEQUENCIA,
        "run_id": uuid.uuid4().hex,
        "restore_settings_at_end": True,
        "device_context_id": "technical_validation_runner_output",
        "presentation_context_id": "technical_validation_runner_presentation",
        **{k: v for k, v in caso.items() if k != "tier"},
    }


def pasta_do_jogo():
    # Uma variável de ambiente alterada pode apontar para outro perfil.
    if os.name != "nt":
        raise ValueError("A execução requer Windows.")
    local = ctypes.create_unicode_buffer(260)
    if ctypes.windll.shell32.SHGetFolderPathW(None, 0x001C, None, 0, local) != 0:
        raise ValueError("Não foi possível identificar a pasta local do perfil.")
    base = Path(local.value)
    if not base.is_absolute() or base != Path(os.environ.get("LOCALAPPDATA", "")):
        raise ValueError("O Windows e LOCALAPPDATA indicam pastas diferentes.")
    return base / JOGO


def conferir_caminho(caminho):
    # Recusa links e junções, inclusive em diretórios intermediários.
    for parte in (*reversed(caminho.parents), caminho):
        info = parte.lstat()
        if info.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            raise ValueError(f"Há um link ou uma junção em {parte}.")


def novo(arquivo, dados):
    with arquivo.open("xb") as destino:
        destino.write(dados)


def copiar(origem, destino):
    conferir_caminho(origem)
    dados = origem.read_bytes()
    novo(destino, dados)
    return dados.decode("utf-8-sig")


def conferir(requisicao, resultado, log):
    # A recusa do viés de +301 ms ocorre antes da criação da partida.
    recusa = requisicao["expected_outcome"] == "request_rejected"
    identidade = {"schema_version": 4, "case_id": requisicao["case_id"],
                  "run_id": requisicao["run_id"]}
    esperado = {
        **identidade,
        "sequence": SEQUENCIA,
        "expected_outcome": requisicao["expected_outcome"],
        "result_kind": "request_rejection" if recusa else "runtime_result",
        "stop_reason": "passed",
    }
    if resultado.get("passed") is not True or not esperado.items() <= resultado.items():
        raise ValueError("O resultado diverge do pedido ou o jogo reprovou o cenário.")
    if recusa:
        if log is not None or resultado.get("request_rejection_reason") != requisicao["expected_error"]:
            raise ValueError("A recusa diverge da prevista ou gerou um registro de partida.")
        return

    eventos = [json.loads(linha) for linha in (log or "").splitlines()]
    tipos = [evento["event"] for evento in eventos]
    if (not tipos or tipos[0] != "match_start" or tipos[-1] != "match_end"
            or tipos.count("match_start") != 1 or tipos.count("match_end") != 1
            or "match_abort" in tipos):
        raise ValueError("O registro precisa conter uma única partida completa.")
    identidade["match_runtime_id"] = eventos[0]["match_runtime_id"]
    if not identidade["match_runtime_id"] or any(
        not identidade.items() <= evento.items() for evento in eventos
    ):
        raise ValueError("Há eventos sem identificação ou de outra partida.")
    indices = [e["note_index"] for e in eventos if e["event"] == "judgement"]
    if sorted(indices) != list(range(TOTAL_NOTAS)):
        raise ValueError("Esperavam-se 96 julgamentos, um para cada nota do mapa.")


def executar(caso, exe, saida):
    raiz = pasta_do_jogo()
    conferir_caminho(raiz.parent)
    conferir_caminho(exe)
    conferir_caminho(saida.parent)
    if not exe.is_file() or exe.stem.replace(" ", "_") != JOGO or exe.suffix.lower() != ".exe":
        raise ValueError("Indique o executável Windows do projeto TCC auto calibration.")
    pastas_do_pacote = (exe.parent / "save", exe.parent / "debug_logs")
    for pasta in (raiz, saida, *pastas_do_pacote):
        if os.path.lexists(pasta):
            raise ValueError(f"A pasta já existe. Use um perfil e uma saída limpos. {pasta}")
    if saida == raiz or saida in pastas_do_pacote:
        raise ValueError("Escolha uma pasta de saída separada dos arquivos do jogo.")

    # As duas criações são exclusivas. Não se apagam arquivos de execuções anteriores.
    saida.mkdir()
    raiz.mkdir()
    debug = raiz / "debug_logs"
    debug.mkdir()
    requisicao = pedido(caso)
    dados = json.dumps(requisicao, allow_nan=False).encode("utf-8")
    novo(saida / "debug_request.json", dados)
    arquivo = debug / "debug_request.json"
    novo(arquivo, dados)
    try:
        processo = subprocess.run([str(exe)], cwd=exe.parent, timeout=TEMPO_MAXIMO)
    finally:
        # O próprio jogo consome o pedido. Não deixe uma execução pendente se a abertura falhar.
        if os.path.lexists(arquivo):
            conferir_caminho(arquivo)
            if arquivo.read_bytes() == dados:
                arquivo.unlink()
    registro = raiz / "save/experiment_log.jsonl"
    log = copiar(registro, saida / registro.name) if os.path.lexists(registro) else None
    resultado = copiar(debug / "auto_calibration_validation_result.json", saida / "result.json")
    processo.check_returncode()
    conferir(requisicao, json.loads(resultado), log)
    print(f"O jogo aprovou o cenário {caso['case_id']}. Arquivos em {saida}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("caso", nargs="?", help="identificador do cenário")
    parser.add_argument("--listar", action="store_true", help="lista os cenários sem abrir o jogo")
    parser.add_argument("--exe", type=Path, help="executável extraído do pacote Windows")
    parser.add_argument("--saida", type=Path, help="pasta nova para as cópias")
    parser.add_argument("--perfil-de-teste", action="store_true",
                        help="confirma o uso de um perfil isolado, sem outra instância do jogo")
    parser.add_argument("--dezembro", action="store_true", help="usa os dez casos da comparação com o AutoSync")
    args = parser.parse_args()
    try:
        casos = ler_casos(args.dezembro)
        if args.listar:
            print(*casos, sep="\n")
            return
        if not (args.caso in casos and args.exe and args.saida and args.perfil_de_teste):
            parser.error("Informe um caso de --listar, --exe, --saida e --perfil-de-teste.")
        executar(casos[args.caso], Path(os.path.abspath(args.exe)), Path(os.path.abspath(args.saida)))
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as erro:
        parser.exit(1, f"Não foi possível confirmar o cenário. {erro}\n")


if __name__ == "__main__":
    # Preserva os acentos quando a saída é redirecionada para arquivo.
    if not sys.stdout.isatty():
        sys.stdout.reconfigure(encoding="utf-8")
    main()
