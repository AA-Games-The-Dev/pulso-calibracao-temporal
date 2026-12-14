"""Second calculation from sealed browser exports, without importing the web scorer."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
from stepmania_verify import independent


def check(folder, reportfile):
    report=json.loads(reportfile.read_bytes())
    inspected=[]
    for pair in report["pairs"]:
        runs={}
        for method in ("auto","control"):
            path=next(folder/a["path"] for a in report["attempts"] if a["valid"] and a["method"]==method and a["requested_ms"]==pair["delay"])
            packet=gzip.decompress((path/"export.json.gz").read_bytes())
            digest=hashlib.sha256(packet).hexdigest()
            assert digest==pair["training_export" if method=="auto" else "independent_export"]
            export=json.loads(packet)
            owner=export["attempts"][0]
            taps=[]
            for e in export["events"]:
                obj=e["payload"]
                if e["event"]=="runtime_event" and obj["event"]=="judgement":
                    assert e["attempt_id"]==owner["attempt_id"]
                    assert obj["match_runtime_id"]==owner["context"]["match_runtime_id"]
                    assert obj["input_source"]=="manual"
                    taps.append(dict(i=obj["note_index"],lane=obj["lane"],
                                     t=obj["note_chart_time_ms"],u=obj["runtime_song_time_ms"]))
            assert len(taps)==99
            assert [x["i"] for x in taps]==list(range(99))
            nominal=[(e["lane"],e["t"]) for e in taps]
            runs[method]=(owner,taps,digest,nominal)
        a, b = runs["auto"],runs["control"]
        assert a[0]["attempt_id"]!=b[0]["attempt_id"] and a[2]!=b[2] and a[3]==b[3]
        auto=independent(a[1],0)
        assert auto["offset"]==pair["autosync_offset"]
        archived_auto=next(entry["autosync"] for entry in report["attempts"]
                           if entry["valid"] and entry["export_sha256"]==a[2])
        assert auto==archived_auto
        assert a[0]["context"]["final_state"]["offset_auto_musica_ms"]==pair["pulso_offset"]
        for label in ("pulso","autosync"):
            o=pair[label+"_offset"]
            delta=[e["u"]-e["t"]-o for e in b[1]]
            assert len(delta)==99
            expected=pair[label]
            assert abs(sorted(delta)[49])==expected["absolute_signed_median_ms"]
            assert sorted(abs(x) for x in delta)[49]==expected["median_absolute_ms"]
            assert sum(-80<=x<=80 for x in delta)==expected["pg_count"]
            assert sum(x>200 or x < -200 for x in delta)==expected["miss_count"]
            assert expected["denominator"]==99
        signs={}
        for method,run in runs.items():
            actual=[tap["u"]-tap["t"] for tap in run[1]]
            signs[method]={"early":sum(x<0 for x in actual),"on_time":sum(x==0 for x in actual),
                           "late":sum(x>0 for x in actual)}
        inspected.append({"delay_ms":pair["delay"],"identical_gml_chart":True,"n_each":99,
                          "observed_gml_input_sign":signs,"independent_binary32_offset":auto["offset"],
                          "all_endpoints_agree":True})
    return inspected


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("folder",type=Path)
    parser.add_argument("report",type=Path)
    parser.add_argument("--output",type=Path)
    args=parser.parse_args()
    evidence=check(args.folder,args.report)
    print(json.dumps(evidence))
    if args.output: args.output.write_text(json.dumps(evidence,indent=2)+"\n",encoding="utf-8")
