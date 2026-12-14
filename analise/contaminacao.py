"""Gera a figura a partir dos resultados e do plano arquivados."""

import json
import sys
import matplotlib
matplotlib.use("Agg")
from pathlib import Path

import matplotlib.pyplot as plt


def main():
    root = Path(__file__).resolve().parents[1] / "dados/sensibilidade"
    out = Path(sys.argv[1])
    out.mkdir(exist_ok=True, parents=True)
    result = json.loads((root / "resultados.json").read_text(encoding="utf-8"))
    plan = result["plan"]
    cases = [row for row in result["cases"] if row["id"].startswith("one_sided_")]
    levels = [100 * len(row["outliers_ms"]) / plan["acquisition_inputs"] for row in cases]

    fig, axis = plt.subplots(figsize=(7.2, 3.8), layout="constrained")
    fig.patch.set_facecolor("white")
    axis.set_title("Atrasos adicionais na aquisição", loc="left", fontweight="bold", pad=12)
    axis.plot(levels, [row["mean"]["oracle_abs_error_median_ms"] for row in cases],
              color="#ab421e", marker="^", linewidth=2.2, label="Média")
    axis.plot(levels, [row["median"]["oracle_abs_error_median_ms"] for row in cases],
              color="#006565", marker="o", linewidth=2.2, label="Mediana")
    axis.axhline(plan["diagnostic_tolerance_ms"], color="#505963", linewidth=1.1, linestyle="--",
                label="Limite descritivo de 15 ms")
    axis.set_xlabel("Toques com atraso adicional de 100 ms (%)")
    axis.set_ylabel("Mediana do erro absoluto (ms)")
    axis.set_xticks(levels, [f"{x:g}".replace(".", ",") for x in levels])
    axis.set_ylim(bottom=0)
    axis.grid(axis="y", color="#e5e8e9", linewidth=0.7)
    axis.spines["top"].set_visible(False)
    axis.spines["right"].set_visible(False)
    axis.legend(loc="upper left", frameon=False)
    fig.savefig(out / "sensibilidade_contaminacao.pdf", metadata={"CreationDate": None})
    plt.close(fig)


if __name__ == "__main__":
    main()
