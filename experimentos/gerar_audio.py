"""Gera dois sons de teste para a compilação local do projeto Windows.

O metrônomo segue os instantes do mapa técnico, inclusive a pausa antes
das últimas 16 notas. A gravação das rodadas de julho não integra a cópia.
"""

import json
import math
from pathlib import Path
import struct
import wave


PROJETO = Path(__file__).resolve().parents[1] / "gamemaker"
TAXA = 44_100
SEGUNDOS = 70
AMOSTRAS_ACERTO = 45_587  # Duração indicada em snd_hit.yy, em amostras a 44,1 kHz.


def pulso(frequencia, duracao_ms):
    """Produz um tom curto com ataque suave e queda de amplitude."""
    total = round(TAXA * duracao_ms / 1000)
    valores = (
        round(12_000 * math.sin(math.tau * frequencia * i / TAXA)
              * min(1, i / 32) * (1 - i / (total - 1)) ** 3)
        for i in range(total)
    )
    return struct.pack(f"<{total}h", *valores)


def gravar(nome, amostras, instantes_ms, tom):
    """Insere os pulsos em uma faixa mono de 16 bits sem substituir arquivos."""
    destino = PROJETO / "sounds" / nome / f"{nome}.wav"
    faixa = bytearray(2 * amostras)
    for instante in sorted(set(instantes_ms)):
        inicio = 2 * round(TAXA * instante / 1000)
        if inicio < 0 or inicio + len(tom) > len(faixa):
            raise ValueError(f"Nota fora do intervalo do áudio em {instante} ms.")
        faixa[inicio:inicio + len(tom)] = tom
    try:
        with destino.open("xb") as arquivo, wave.open(arquivo, "wb") as som:
            som.setnchannels(1)
            som.setsampwidth(2)
            som.setframerate(TAXA)
            som.writeframes(faixa)
    except FileExistsError:
        print(f"Arquivo preservado: {destino.name}")
    else:
        print(f"Arquivo criado: {destino.name}")


if __name__ == "__main__":
    mapa = PROJETO / "datafiles/charts/tutorial_chart.json"
    notas = json.loads(mapa.read_text(encoding="utf-8-sig"))["notes"]
    gravar("snd_song", TAXA * SEGUNDOS, [n["time"] for n in notas], pulso(880, 45))
    gravar("snd_hit", AMOSTRAS_ACERTO, [0], pulso(1320, 80))
