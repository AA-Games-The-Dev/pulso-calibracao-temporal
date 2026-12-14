"""Comparação pareada entre o PULSO e o AutoSync Song sobre os mesmos toques."""
import argparse
import csv
import gzip
import hashlib
import io
import json
import random
import statistics as st
from collections import Counter
from pathlib import Path

import pulso
import stepmania

HERE = Path(__file__).resolve().parent
EPS = .001
SEEDS = range(20261204, 20261236)


def scenarios(schedule):
    base = schedule["known_bias_ms"]
    lanes = schedule["lane_bias_ms"]
    change = schedule["holdout_lane_bias_ms"]
    lane_offsets = [(lanes[i] if i < len(lanes) else 0) + base for i in range(4)]
    initial = [v + schedule["drift_start_ms"] for v in lane_offsets]
    final = [v + schedule["drift_end_ms"] + schedule["holdout_shift_ms"]
             + (change[i] if i < len(change) else 0) for i, v in enumerate(lane_offsets)]
    yield "terminal", final
    if initial != final:
        yield "retorno", initial


def metrics(residuals):
    numeric = [v for v in residuals if v is not None]
    n = len(residuals)
    return dict(
        med_abs=st.median(map(abs, numeric)) if numeric else None,
        B=abs(st.median(numeric)) if numeric else None,
        pg_pct=100 * sum(abs(v) <= 80 for v in numeric) / n,
        miss_pct=100 * (n - sum(abs(v) <= 200 for v in numeric)) / n,
    )


def trajectory(events, history, initial):
    updates = dict(history)
    active = initial
    first = last = None
    changes = 0
    residuals = []
    for e in events:
        i = e["i"]
        applied = updates.get(i, active)
        if abs(applied - active) > EPS:
            first = i if first is None else first
            last = i
            changes += 1
        active = applied
        residuals.append(None if e["u"] is None else e["t"] + applied - e["u"])
    return dict(first_note=None if first is None else first + 1,
                first_ms=None if first is None else events[first]["t"],
                last_note=None if last is None else last + 1,
                changes=changes, **metrics(residuals))


def write_csv(path, rows, compress=False):
    buffer = io.StringIO(newline="")
    writer = csv.DictWriter(buffer, fieldnames=list(rows[0]), lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
    data = buffer.getvalue().encode("utf8")
    path.write_bytes(gzip.compress(data, mtime=0) if compress else data)


def evaluate(records, out):
    inventory, paired, seeds = [], [], []
    for cohort, r in records:
        id_cols = dict(cohort=cohort, run=r["run"], case=r["case"])
        inventory.append(dict(**id_cols, status=r["applicability"], temporal=r["valid"],
                              contract=r["integral"], reason=r["reason"],
                              clock_errors="|".join(map(str,r.get("execution_errors",[])))))
        if not r["valid"] or r["applicability"] != "gameplay":
            continue
        events = r["events"]
        sm = stepmania.replay(events, initial=r["initial"])
        if sm["eligible"] != 24 * sm["blocks"] + sm["partial"]:
            raise ValueError("inconsistent AutoSync sample accounting")
        pul = trajectory(events, r["history"], r["initial"])
        # StepMania updates after observing the trigger, effective for subsequent input.
        sm_path = [(i+1, v) for i, v in sm["history"]]
        stm = trajectory(events, sm_path, r["initial"])
        trace = hashlib.sha256(json.dumps(events, sort_keys=True).encode()).hexdigest()
        for phase, truth in scenarios(r["schedule"]):
            seq = []
            for seed in SEEDS:
                rng = random.Random(seed)
                actual = [truth[i%4] + rng.uniform(-12,12) for i in range(32)]
                a = metrics([r["effective"] - v for v in actual])
                b = metrics([sm["offset"] - v for v in actual])
                line = {**id_cols, "continuation":phase, "seed":seed}
                for k in a:
                    line["pulso_"+k] = a[k]
                    line["sm_"+k] = b[k]
                    line["delta_"+k] = a[k] - b[k]
                seeds.append(line)
                seq.append(line)
            keys = [k for k in seq[0] if k.startswith(("pulso_","sm_","delta_"))]
            paired.append(dict(**id_cols, continuation=phase, trace=trace,
                L=r["nominal_bias"], truth="/".join(format(v,"g") for v in truth),
                initial=r["initial"], pulso_offset=r["effective"], sm_offset=sm["offset"],
                pulso_gate=r["gate"], pulso_reason=r["reason"], destination=r["destination"],
                sm_eligible=sm["eligible"], sm_blocks=sm["blocks"], sm_rejections=sm["rejections"],
                pulso_truth_med_abs=st.median(abs(r["effective"]-v) for v in truth),
                sm_truth_med_abs=st.median(abs(sm["offset"]-v) for v in truth),
                **{"online_pulso_"+k:v for k,v in pul.items()},
                **{"online_sm_"+k:v for k,v in stm.items()},
                **{k:st.fmean(row[k] for row in seq) for k in keys}))
    if not out.is_dir():
        out.mkdir(parents=True)
    write_csv(out/"inventario.csv", inventory)
    write_csv(out/"pares.csv", paired)
    write_csv(out/"sementes.csv.gz", seeds, True)
    return inventory, paired


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--historico", type=Path, default=pulso.ARCHIVE)
    parser.add_argument("--novos", type=Path, default=HERE.parents[1]/"dados/autosync/pulso_novo.jsonl.gz")
    parser.add_argument("--saida", type=Path, default=HERE.parents[1]/"saida/autosync")
    args = parser.parse_args()
    records = [(name, row) for name,path in (("historico",args.historico),("novo",args.novos))
               for row in pulso.load_records(path)]
    ids = [(name,r["run"],r["case"]) for name,r in records]
    if len(set(ids)) != len(ids):
        raise ValueError("duplicate run-case")
    inventory, paired = evaluate(records, args.saida)
    print(dict(Counter((r["cohort"],r["temporal"]) for r in inventory)), len(paired))
