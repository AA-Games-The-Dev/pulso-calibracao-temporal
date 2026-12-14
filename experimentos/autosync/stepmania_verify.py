"""Differential checks for the compiled core against a separately coded f32 oracle."""
import argparse
import gzip
import hashlib
import json
import math
import random
import struct
from pathlib import Path

from stepmania import replay

def single(x):
    return struct.unpack("=f", struct.pack("=f", x))[0]

def float_sum(values):
    total = 0.0
    for v in values:
        total = single(total + v)
    return total

def independent(events, initial):
    """Pseudocode from the published algorithm, evaluated by the Python process."""
    offset = single(initial / 1000)
    batch, logs, history = [], [], []
    eligible = missing = rejected = 0
    for event in events:
        if event["u"] is None:
            missing += 1
            continue
        target = single(single(event["t"] / 1000) + offset)
        error = single(single(event["u"] / 1000) - target)
        if abs(error) > single(0.090):
            continue
        eligible += 1
        batch.append(error)
        if len(batch) < 24:
            continue
        mean = single(float_sum(batch) / 24)
        deviations = (single(e - mean) for e in batch)
        variance = single(float_sum(single(d * d) for d in deviations) / 24)
        sigma = single(math.sqrt(variance))
        approved = sigma < single(0.030)
        if approved:
            offset = single(offset + mean)
            history.append([event["i"], 1000 * offset])
        else:
            rejected += 1
        logs.append([event["i"], 1000 * sigma, approved])
        batch.clear()
    return {"offset":1000 * offset, "eligible":eligible, "omitted":missing, "partial":len(batch),
            "blocks":len(logs), "rejections":rejected, "history":history, "block_log":logs}

def schedule(deviations, start=3000):
    return [dict(i=i, lane=i%4, t=start+i*500, u=None if d is None else start+i*500+d)
            for i,d in enumerate(deviations)]

def check(events, initial=0):
    result = replay(events, initial)
    expected = independent(events, initial)
    if result != expected:
        raise AssertionError((result, expected))
    return result

def fixtures():
    outcomes = {}
    for delta in (-300,-100,-40,0,40,100,300):
        result = check(schedule([delta]*96))
        if abs(delta) <= 40:
            assert abs(result["offset"]-delta)<.001 and len(result["history"])==4
        else:
            assert result["offset"] == 0 and result["eligible"]==0
        outcomes[f"fixed_{delta}"] = result
    assert check(schedule([10]*23))["partial"] == 23
    assert check(schedule([10]*24))["history"][0][0] == 23
    assert check(schedule([10]*23+[None,10]))["history"][0][0] == 24
    for mult, expected in ((-1,1),(1,1)):
        for offset_ms, n in [(89.999,expected),(90.0,expected),(90.001,0)]:
            assert check(schedule([mult*offset_ms],start=0))["eligible"]==n
    stable_after_noise = check(schedule([-40,40]*12+[30]*24))
    assert stable_after_noise["rejections"]==1 and stable_after_noise["history"][0][0]==47
    # Choose 24 scheduled events with f32 calculated population SD exactly .03f.
    # A small perturbation of the first event sets the last bits of the accumulated variance.
    edge = [30*(-1)**i for i in range(24)]
    edge[0] += 0.0006561279296875
    threshold = check(schedule(edge, start=0))
    assert threshold["block_log"]==[[23, 1000*single(.03),False]]
    outcomes["strict_threshold"] = threshold
    edge[0] -= 0.02
    assert check(schedule(edge,start=0))["rejections"] == 0
    # Differentiates dividing by 24 from dividing by 23: sample SD exceeds 30 ms.
    assert check(schedule([29.65,-29.65]*12))["rejections"] == 0
    assert check(schedule([140]*96),initial=140)["eligible"]==96
    repeats = schedule([(-1)**i * 4 + 40 for i in range(96)])
    assert check(repeats) == check(repeats)
    for broken in (
        [dict(i=0,lane=0,t=500,u=980),dict(i=1,lane=0,t=1000,u=None)],
        [dict(i=0,lane=0,t=500,u=900),dict(i=1,lane=1,t=600,u=650)],
    ):
        try: replay(broken)
        except ValueError: pass
        else: raise AssertionError("Invalid trace was accepted")
    # Fuzzed oracle comparison. Independent of the primary experimental cohort.
    rng = random.Random(7331)
    for _ in range(100):
        bias = rng.uniform(-75,75)
        deltas=[None if rng.random()<.08 else bias+rng.uniform(-85,85) for _ in range(120)]
        check(schedule(deltas),initial=rng.choice([-55,0,35]))
    return outcomes

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cohorts",nargs="*",type=Path)
    parser.add_argument("--output",type=Path)
    options=parser.parse_args()
    report={"scope":"Compiled original core and independent binary32 oracle", "fixtures":fixtures(),
            "random_traces":100, "cohorts":[]}
    for src in options.cohorts:
        checked=0
        with gzip.open(src,"rt",encoding="utf-8") as stream:
            for line in stream:
                record=json.loads(line)
                if record.get("events"):
                    check(record["events"],record["initial"])
                    checked+=1
        assert checked > 0
        report["cohorts"].append({"file":src.name,"sha256":hashlib.sha256(src.read_bytes()).hexdigest(),
                                  "replayed_for_numeric_equivalence_including_invalid_runs":checked})
    result=json.dumps(report,indent=2,allow_nan=False)+"\n"
    if options.output: options.output.write_text(result,encoding="utf-8",newline="\n")
    print("All fixtures and 100 seeded traces passed.",report["cohorts"])

if __name__=="__main__":
    main()
