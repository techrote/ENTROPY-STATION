"""Run long-duration and retained adverse experiments on an authenticated stage."""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import shutil
from run_lab import run_logged
from stage_integrity import verify_stage
from qualify import inspect_marker

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    report={"schema_version":1,"disposition":"EXPERIMENTAL_DRAFT_HOLD",
            "timing_mode":"accelerated_fixed_fps_60","hardware_performance_accepted":False,
            "selection_policy":"Exchange experiment is isolated; passing does not select it for gameplay.",
            "suites":[],"failures":[]}
    try:
        report["stage_integrity"]=verify_stage(args.stage)
        receipt=json.loads((args.stage/"physical-stage.json").read_text(encoding="utf-8"))
        report["source"]=receipt["source"]
        engine=receipt["dependencies"]["engine_path"]
        for suite,required in [("actors_soak",True),("actors_support_momentum",False),("actors_support_exchange_experiment",False)]:
            path=args.stage/"tests/physical"/(suite+".gd")
            if not path.is_file():
                row={"suite":suite,"status":"INCOMPLETE","required":required,"error":"Missing source"}
            else:
                row=run_logged([engine,"--headless","--path",str(args.stage),"--fixed-fps","60",
                    "--script","res://tests/physical/"+path.name],args.output/(suite+".log"),timeout=300,abort_on_script_error=True)
                row.update(suite=suite,required=required,timing_mode="accelerated_fixed_fps_60")
                try:
                    log=(args.output/(suite+".log")).read_text(encoding="utf-8",errors="replace")
                    row["result"]=inspect_marker(log,suite)
                    clean=row["returncode"]==0 and not row["timed_out"] and not row["script_errors"]
                    row["status"]="FAIL" if row["result"]["failures"] else ("PASS" if clean else "INCOMPLETE")
                except (ValueError,TypeError) as exc:
                    row.update(status="INCOMPLETE",error=str(exc))
            if required and row["status"]!="PASS": report["failures"].append(suite)
            report["suites"].append(row)
            print(json.dumps(row,default=str),flush=True)
        for path in (args.stage/"artifacts/physical").glob("actors*.json"):
            shutil.copy2(path,args.output/path.name)
    except Exception as exc:
        report["failures"].append(type(exc).__name__+": "+str(exc))
    report["status"]="FAIL" if report["failures"] else "REQUIRED_SOAK_PASS_ADVERSE_RETAINED"
    (args.output/"extended-qualification.json").write_text(json.dumps(report,indent=2,default=str)+"\n",encoding="utf-8")
    print(json.dumps({"status":report["status"],"failures":report["failures"],"report":str(args.output/"extended-qualification.json")}),flush=True)
    return 1 if report["failures"] else 0

if __name__=="__main__":
    raise SystemExit(main())
