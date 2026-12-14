"""Fresh isolated browser trials, immutable per-attempt evidence and paired independent readback."""
import argparse
from collections import Counter
import gzip
import hashlib
import json
import math
from pathlib import Path
from statistics import median
import subprocess
import sys
from zipfile import ZipFile

from stepmania import replay

ROOT = Path(__file__).resolve().parent
KEYS = ["KeyD", "KeyF", "KeyJ", "KeyK"]


def load(p):
    return json.loads(p.read_text(encoding="utf-8-sig"))


def save(p, value):
    p.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False)+"\n", encoding="utf-8")


def require(condition, failure):
    if not condition:
        raise ValueError(failure)


def distribution(values):
    require(len(values)>0 and all(math.isfinite(v) for v in values), "missing or non-finite samples")
    return {"n":len(values), "min":min(values), "median":median(values), "max":max(values)}


def read_attempt(folder, identity, notes, method, bias):
    w = load(folder / "browser.json")
    require("error" not in w and not w["blocked"] and w["snapshot_requests"]>=1 and w["build"]==identity["build_id"], "browser error, blocked resource or snapshot/build mismatch")
    require(not any(m["type"] in ("pageerror", "error", "http") for m in w["issues"]), "browser error or missing asset")
    require(w["method"]==method and w["bias"]==bias and len(w["keys"])==len(w["sent"])==len(notes)==99, "missing/wrong browser input")
    raw = gzip.decompress((folder/"export.json.gz").read_bytes())
    require(hashlib.sha256(raw).hexdigest()==w["original_export_sha256"], "export checksum mismatch")
    data = json.loads(raw)
    identity_fields = ("schema_version","build_id","source_fingerprint_sha256","audio_sha256","chart_sha256","runtime_version","compiled_at_utc")
    require(all(data["build_identity"].get(k)==identity[k] for k in identity_fields), "build identity mismatch")
    require(data["study_started"] and not data["completed"] and not data["any_aborted_attempt"] and data["evaluation_match_ends"]==1, "study scope/termination")
    require(len(data["attempts"])==1, "unexpected extra attempt")
    a = data["attempts"][0]
    require((a["method"],a["stage"],a["data_scope"],a["terminal"])==(method,"evaluation","study","match_end"), "attempt scope/termination")
    ctx = a["context"]
    require(ctx["chart_file"]=="charts/library/swing-wave-easy.json" and ctx["lane_count"]==4 and ctx["total_notes"]==99, "wrong chart")
    partition = ctx["transition_partition"]
    require(partition["valid"] and (partition["acquisition_end_note_index"],partition["transition_note_count"],partition["holdout_start_note_index"])==(80,3,83), "partition mismatch")
    log = ctx["experiment_log"]
    require(all(log[k] for k in ("match_start_flush_ok","match_end_flush_ok","boundary_flush_ok")) and log["pending_event_count"]==0, "missing flush/readback")
    fields = ["offset_user_active_ms","offset_global_jogador_active_ms","offset_auto_musica_active_ms","offset_perfil_active_ms","offset_live_session_ms"]
    require(all(ctx["initial_state"][k]==0 for k in fields), "not zero initially")
    require(all(ctx["final_state"][k]==0 for k in fields if k!="offset_auto_musica_active_ms"), "additional final offset")
    require(not data["offset_disk_writes_allowed"] and not data["forms_submission_verified"], "scope mismatch")
    events = [e["payload"] for e in data["events"] if e["event"]=="runtime_event" and e["attempt_id"]==a["attempt_id"]]
    counts = Counter(e["event"] for e in events)
    require(counts["match_start"]==1 and counts["match_end"]==1 and not counts["match_abort"] and counts["judgement"]==99, "missing boundaries/judgements")
    require(all(e["match_runtime_id"]==ctx["match_runtime_id"] for e in events), "runtime mismatch")
    js = {e["note_index"]:e for e in events if e["event"]=="judgement"}
    require(set(js)==set(range(99)), "missing/duplicate index")
    trace, errors, clock_diff = [], [], []
    previous_dom = -math.inf
    for i,(note,key,sent) in enumerate(zip(notes,w["keys"],w["sent"])):
        lane, t = note["lane"],note["time"]
        e = js[i]
        require((sent["i"],sent["lane"],sent["t"],sent["requested"])==(i,lane,t,t+bias) and key["trusted"] and key["code"]==KEYS[lane], f"browser association {i}")
        require(key["timestamp_ms"]>previous_dom, "unordered DOM input")
        previous_dom = key["timestamp_ms"]
        require((e["lane"],e["note_chart_time_ms"],e["input_source"],e["event_time_basis"])==(lane,t,"manual","runtime"), f"GML association {i}")
        u=e["input_event_time_ms"]
        require(isinstance(u,(int,float)) and math.isfinite(u),f"absent GML time {i}")
        require(math.isclose(e["raw_chart_diff_ms"], t-u, abs_tol=1e-7), "sign/reference mismatch")
        require(not trace or (trace[-1]["u"]<u and trace[-1]["t"]<t),"nonmonotonic chart/press")
        if method=="control":
            require(e["note_target_time_ms"]==t, "control target changed")
        trace.append(dict(i=i,lane=lane,t=t,u=u))
        errors.append(key["audio_ms"]-sent["requested"])
        clock_diff.append(u-key["audio_ms"])
    times = [e["u"]-e["t"] for e in trace]
    f = [dict(zip(data["frame_columns"],row,strict=True)) for row in data["frames"] if row[0]==a["attempt_id"]]
    require(len(f)>99 and max(r["song_time_ms"] for r in f)>=trace[-1]["u"] and min(r["song_time_ms"] for r in f)<=200,"incomplete frame coverage")
    active = [r for r in f if 200 <= r["song_time_ms"] <= trace[-1]["u"]]
    steps = distribution([r["step_ms"] for r in active])
    require(steps["max"]<=200, f'game Step {steps["max"]:.3f} ms exceeds 200')
    for label,values in [("DOM dispatch",errors),("GML–DOM",clock_diff)]:
        require(max(map(abs,values))<=200, f"{label} exceeds 200 ms")
    offset = ctx["final_state"]["offset_auto_musica_active_ms"]
    require(math.isfinite(offset) and (method=="auto" or offset==0), "unexpected effective offset")
    auto=ctx["auto_calibration"]
    result = dict(attempt=a["attempt_id"], session=data["session_id"], valid=True, method=method, requested_ms=bias,
                  offset=offset, session_result_applied=auto["session_result_applied"], persistence=auto["persistence_mode"],
                  internal_B=ctx["primary_evaluation"]["active_target_absolute_median_ms"],
                  decision_stage=auto["stage"], holdout_validation=auto["holdout_validation"],
                  dispatch_ms=distribution(errors), gml_minus_dom_ms=distribution(clock_diff),
                  gml_minus_chart_ms=distribution(times), observed_steps_ms=steps, nkeys=len(trace),
                  export_sha256=w["original_export_sha256"], chrome=w["chrome"])
    if method=="auto":
        result["autosync"] = replay(trace)
    return result,trace


def score(trace,offset):
    signed = [e["u"]-e["t"]-offset for e in trace]
    return {"median_absolute_ms":median(list(map(abs,signed))), "absolute_signed_median_ms":abs(median(signed)),
            "pg_count":sum(abs(x)<=80 for x in signed), "miss_count":sum(abs(x)>200 for x in signed),
            "denominator":len(trace)}


def run(root,output,execute):
    chart_path = "html5game/charts/library/swing-wave-easy.json"
    if root.is_file():
        require(not execute, "live browser sessions require the extracted full package")
        assets=load(ROOT.parents[1]/"dados/autosync/web_publicacao.json")["assets"]
        with ZipFile(root) as sealed:
            raw = {p: sealed.read(p) for p in ("research-build.json",chart_path)}
        for name,source in raw.items():
            require(hashlib.sha256(source).hexdigest()==assets[name]["v13"]==assets[name]["hosted"],name)
        identity=json.loads(raw["research-build.json"])
        notes=json.loads(raw[chart_path])["notes"]
    else:
        dist = root
        identity=load(dist/"research-build.json")
        notes=load(dist/chart_path)["notes"]
    output.mkdir(parents=True,exist_ok=True)
    report={"build":identity["build_id"],"attempts":[],"pairs":[]}
    for bias in (40,55,100):
        training=None
        for method in ("auto","control"):
            for rep in (1,2):
                folder=output/f"{bias}_{method}_{rep}"
                if not folder.exists() and execute:
                    # Every attempt is new. The driver refuses to overwrite a directory.
                    subprocess.run(["node",str(ROOT/"web_ensaio.cjs"),str(root),str(folder),method,str(bias)],check=False)
                if not folder.is_dir(): break
                try:
                    validated,trace=read_attempt(folder,identity,notes,method,bias)
                    if method=="auto":
                        training = validated
                    elif training:
                        require(training["session"]!=validated["session"] and training["attempt"]!=validated["attempt"],"same calibration and control session")
                        report["pairs"].append({"delay":bias, "training_export":training["export_sha256"],
                            "independent_export":validated["export_sha256"],
                            "pulso_offset":training["offset"], "autosync_offset":training["autosync"]["offset"],
                            "pulso":score(trace,training["offset"]),"autosync":score(trace,training["autosync"]["offset"])})
                    entry={"path":folder.name, **validated}
                except (ValueError,KeyError,OSError,TypeError,IndexError) as e:
                    entry={"path":folder.name,"valid":False,"reason":str(e)}
                report["attempts"].append(entry)
                if execute:
                    target=folder/"audit.json"
                    if target.exists():
                        require(load(target)==entry,"audit disagrees with previous run")
                    else:
                        save(target,entry)
                print(folder.name,"valid" if entry["valid"] else entry["reason"],flush=True)
                if entry["valid"]: break
    return report


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("study",type=Path)
    p.add_argument("output",type=Path)
    p.add_argument("--executar",action="store_true",help="launch fresh local sessions for missing attempts")
    p.add_argument("--report",type=Path)
    a=p.parse_args()
    results=run(a.study.resolve(),a.output.resolve(),a.executar)
    if a.report: save(a.report,results)
    sys.exit(0 if len(results["pairs"])==3 else 1)
