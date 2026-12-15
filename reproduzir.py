"""Confere os dados das partidas e refaz as tabelas e os gráficos do capítulo 4."""

import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

RAIZ = Path(__file__).resolve().parent
DADOS = RAIZ / "dados"


def conferir_arquivos():
    # A soma é calculada sobre os arquivos distribuídos, inclusive os ZIPs de logs.
    registros = (DADOS / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
    for linha in registros:
        esperado, nome = linha.split("  ", 1)
        if hashlib.sha256((DADOS / nome).read_bytes()).hexdigest() != esperado:
            raise ValueError(f"O conteúdo de {nome} mudou.")
    print(f"{len(registros)} arquivos conferidos.", flush=True)


def executar(programa, *argumentos):
    subprocess.run([sys.executable, "-B", "-X", "utf8", RAIZ / programa, *argumentos],
                   cwd=RAIZ, check=True, env={**os.environ, "PYTHONIOENCODING": "utf-8"})


def linhas(caminho):
    with caminho.open(encoding="utf-8-sig", newline="") as arquivo:
        return list(csv.reader(arquivo))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("destino", nargs="?", type=Path, default=Path("saida"),
                   help="Pasta nova para os resultados (padrão: saida).")
    destino = p.parse_args().destino.resolve()
    if destino.exists() or destino.is_relative_to(DADOS):
        p.error("Escolha uma pasta nova fora de dados.")
    if not __debug__ or os.environ.get("PYTHONOPTIMIZE"):
        p.error("A conferência usa as asserções do Python. Desative a otimização.")
    conferir_arquivos()
    executar("experimentos/autosync/pulso.py")
    executar("analise/complementares.py")
    destino.mkdir(parents=True)
    executar("analise/graficos.py", destino)
    executar("analise/tabelas.py", destino)
    executar("analise/contaminacao.py", destino / "figuras")

    # Cada linha deve corresponder à da edição da defesa, inclusive as células vazias.
    referencias = sorted((DADOS / "tabelas").glob("*.csv"))
    for original in referencias:
        if linhas(original) != linhas(destino / "tabelas" / original.name):
            raise ValueError(f"Diferença em {original.name}.")
    figuras = sorted((destino / "figuras").glob("*.pdf"))
    if len(figuras) != 5 or len(referencias) != 8:
        raise ValueError("Conjunto de tabelas ou figuras incompleto.")
    registro = destino / "tabelas/origens.json"
    origens = json.loads(registro.read_text(encoding="utf-8"))
    origens["figuras"] = {f.name: hashlib.sha256(f.read_bytes()).hexdigest() for f in figuras}
    registro.write_text(json.dumps(origens, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"As oito tabelas coincidem com as da defesa. Os cinco gráficos estão em {destino / 'figuras'}.")


if __name__ == "__main__":
    # Os subprocessos e o resumo final escrevem no mesmo arquivo quando há redirecionamento.
    if not sys.stdout.isatty():
        sys.stdout.reconfigure(encoding="utf-8")
    main()
