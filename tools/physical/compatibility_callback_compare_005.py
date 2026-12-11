"""A/B/A/B of the unchanged allocator/control fixture on one Linux host.

This measures script callback cost. It does not measure isolated native solver
cost, renderer cost, total application frame time or owner hardware acceptance.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import platform

from run_lab import ROOT,stage_project,run_logged,record_import_metadata,sha256
from stage_integrity import verify_stage
from qualify import inspect_marker


def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference-stage",type=Path,required=True,help="Fresh disposable stock 4.7.2 stage")
    parser.add_argument("--candidate-stage",type=Path,required=True,help="Existing qualified 4.8 stage")
    parser.add_argument("--cache",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    if platform.system()!="Linux":
        raise ValueError("This paired local comparison records Linux CPU affinity explicitly")
    if args.output.exists() and any(args.output.iterdir()):
        raise ValueError("Callback comparison requires fresh evidence output")
    args.output.mkdir(parents=True,exist_ok=True)
    available=sorted(os.sched_getaffinity(0));selected=available[:2]
    os.sched_setaffinity(0,set(selected))
    report={"schema_version":1,"status":"RUNNING","scope":"Existing script/control callback fixture only",
            "native_solver_cost_measured":False,"renderer_cost_measured":False,"hardware_owner_acceptance":False,
            "host":platform.platform(),"available_cpu_affinity":available,"applied_cpu_affinity":selected,
            "order":["A","B","A","B"],"runs":[],"failures":[],"disposition":"EXPERIMENTAL_DRAFT_HOLD"}
    try:
        a=stage_project(args.reference_stage,"4.7.2-stable",args.cache)
        b=json.loads((args.candidate_stage/"physical-stage.json").read_text(encoding="utf-8"))
        if b["engine_version"]!="4.8-stable" or not b.get("native_candidate"):
            raise ValueError("Candidate must be an explicit corrected 4.8 native stage")
        report["reference"]=a["receipt"];report["candidate"]=b
        imported=run_logged([a["engine"],"--headless","--path",str(args.reference_stage),"--editor","--import"],args.output/"reference-import.log",timeout=120)
        report["reference_import"]=imported
        if imported["returncode"] or imported["script_errors"]:
            raise ValueError("Reference import failed")
        record_import_metadata(args.reference_stage)
        report["stage_integrity"]={"A":verify_stage(args.reference_stage),"B":verify_stage(args.candidate_stage)}
        original=json.loads((args.reference_stage/"physical-source-files.json").read_text(encoding="utf-8"))
        compared=[]
        for name in sorted(original):
            if name.startswith(("core/","gameplay/","scenes/laboratories/physical/")) or name=="tests/physical/spacecraft_scaling_test.gd":
                first=sha256(args.reference_stage/name);second=sha256(args.candidate_stage/name)
                if first!=second:
                    raise ValueError("Application/scaling fixture differs between stages: "+name)
                compared.append({"path":name,"sha256":first})
        report["matched_application_files"]=compared
        configurations={"A":(a["engine"],args.reference_stage),"B":(b["dependencies"]["engine_path"],args.candidate_stage)}
        for number,label in enumerate(report["order"],1):
            engine,stage=configurations[label]
            path=args.output/(str(number)+"-"+label+".log")
            row=run_logged([engine,"--headless","--path",str(stage),"--script","res://tests/physical/spacecraft_scaling_test.gd"],path,timeout=90,abort_on_script_error=True)
            row.update(label=label,order=number)
            try:
                row["result"]=inspect_marker(path.read_text(encoding="utf-8",errors="replace"),"spacecraft_scaling")
                if row["result"]["checks"]!=130 or row["result"]["failures"]:
                    raise ValueError("Original scaling checks failed or count changed")
            except (ValueError,TypeError) as exc:
                row["marker_error"]=str(exc)
            row["pass"]=not(row["returncode"] or row["script_errors"] or row.get("marker_error"))
            if not row["pass"]:report["failures"].append(str(number)+"-"+label)
            report["runs"].append(row)
            (args.output/"callback-comparison-progress.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
            print(json.dumps({"order":number,"variant":label,"pass":row["pass"],"timed_out":row["timed_out"],"elapsed_s":row["elapsed_s"]}),flush=True)
        # Failed/timed-out runs never contribute timing statistics.
        cohorts={}
        for row in report["runs"]:
            if not row["pass"]:continue
            for metric in row["result"]["metrics"]["active_body_scaling"]:
                key=f"{metric['dimensions']}d/{metric['active_bodies']}/cached={metric['cached']}"
                cohorts.setdefault(key,{"A":[],"B":[]})[row["label"]].append(metric["aggregate_control_callback_us"])
        report["cohorts"]=cohorts
        report["status"]="COMPLETE_CALLBACK_COMPARISON" if not report["failures"] else "INCOMPLETE_CALLBACK_COMPARISON"
    except Exception as error:
        report["status"]="INCOMPLETE_CALLBACK_COMPARISON";report["failures"].append(type(error).__name__+": "+str(error))
    (args.output/"callback-comparison.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    print(json.dumps({"status":report["status"],"failures":report["failures"],"report":str(args.output/"callback-comparison.json")}),flush=True)
    return 0 if not report["failures"] else 1


if __name__=="__main__":
    raise SystemExit(main())
