"""Matched stock/corrected native by stock/reciprocal application support experiment.

Every original assertion and nonzero numerical result is retained. Exit 0 means
the requested records are complete, not that both angular support gates passed.
"""
from __future__ import annotations
import argparse
from collections import Counter
import json
from pathlib import Path
import platform
import shutil
import traceback
from qualify import inspect_marker
from run_lab import ROOT, stage_project, run_logged, record_import_metadata, source_identity, sha256
from stage_integrity import verify_stage


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False)+"\n", encoding="utf-8")


def inspect_support_observation(row, log, suite, expected, required_zero):
    """Adverse assertions are complete evidence only with an exact error ledger."""
    result=inspect_marker(log,suite)
    if result["checks"]!=expected or not 0<=result["failures"]<=expected:
        raise ValueError("Original fixture assertion count mismatch")
    failures=result.get("retained_failures")
    if not isinstance(failures,list) or len(failures)!=result["failures"] or any(not isinstance(x,str) for x in failures):
        raise ValueError("Scientific failure ledger is incomplete")
    expected_errors=Counter("ERROR: ACTORS: "+message for message in failures)
    if Counter(row["script_errors"])!=expected_errors:
        raise ValueError("Unexpected engine/script error or missing scientific assertion message")
    if row["returncode"] not in (0,1) or row["timed_out"]:
        raise ValueError("Incomplete native/application process")
    if row["returncode"]!=(1 if result["failures"] else 0):
        raise ValueError("Exit and assertion result disagree")
    if required_zero and result["failures"]:
        raise ValueError("Required actuator/lifecycle/soak checks failed")
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--native-candidate",type=Path,required=True)
    p.add_argument("--work",type=Path,required=True)
    p.add_argument("--output",type=Path,required=True)
    p.add_argument("--cache",type=Path)
    args=p.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    report={"schema_version":1,"mission":"ES-PHYSICAL-BACKEND-RENAISSANCE-005",
        "source":source_identity(ROOT),"host":platform.platform(),
        "disposition":"EXPERIMENTAL_DRAFT_HOLD","status":"RUNNING",
        "scope":"independent native backend and application actuator controls",
        "fixed_fps":60,"original_angular_support_bound_kg_m2_s":2.0,
        "original_linear_support_bound_kg_m_s":0.05,
        "native_angular_probe_bound_unchanged_kg_m2_s":0.001,
        "owner_hardware_qualified":False,"stages":[],"cases":[],"incomplete":[]}
    try:
        for native_label,candidate in (("stock",None),("corrected",args.native_candidate)):
            directory=args.output/native_label;directory.mkdir(exist_ok=True)
            stage=args.work/native_label
            prepared=stage_project(stage,"4.7.2-stable",args.cache,candidate)
            base=[prepared["engine"],"--headless","--fixed-fps","60","--path",str(stage)]
            imported=run_logged(base+["--editor","--import"],directory/"import.log",timeout=240)
            stage_row={"native":native_label,"receipt":prepared["receipt"],"import":imported}
            report["stages"].append(stage_row)
            if imported["returncode"] or imported["script_errors"]:
                report["incomplete"].append(native_label+":import");continue
            record_import_metadata(stage)
            stage_row["integrity_before"]=verify_stage(stage)
            for paired in (False,True,None):
                label=native_label+("-predecessor-isolated" if paired is None else "-reciprocal" if paired else "-original")
                extra=["--","--es-reciprocal-support"] if paired else []
                suites=([("actors_support_exchange_experiment",148,False)] if paired is None else
                        [("actors_support_momentum",6,False),("actors_soak",21,True)])
                if paired:suites.append(("support_exchange_005",102,True))
                for suite,expected,required_zero in suites:
                    log_path=directory/(label+"-"+suite+".log")
                    row=run_logged(base+["--script","res://tests/physical/"+suite+".gd"]+extra,
                        log_path,timeout=300,abort_on_script_error=True)
                    row.update(native=native_label,reciprocal_support=paired,suite=suite,
                        application_controller="predecessor_isolated_exchange" if paired is None else "selected_actor_with_optional_reciprocal_exchange",
                        expected_checks=expected,required_zero_failures=required_zero,
                        log=log_path.relative_to(args.output).as_posix(),sha256=sha256(log_path))
                    try:
                        result=inspect_marker(log_path.read_text(encoding="utf-8",errors="replace"),suite)
                        row["result"]=result
                        inspect_support_observation(row,log_path.read_text(encoding="utf-8",errors="replace"),suite,expected,required_zero)
                        row["complete"]=True
                    except (ValueError,TypeError) as error:
                        row.update(complete=False,error=str(error));report["incomplete"].append(label+":"+suite)
                    report["cases"].append(row)
                    write_json(args.output/"support-native-matrix.json",report)
                    print("ES_SUPPORT_NATIVE005 "+json.dumps({"label":label,"suite":suite,
                        "complete":row["complete"],"checks":row.get("result",{}).get("checks"),
                        "failures":row.get("result",{}).get("failures"),"returncode":row["returncode"]}),flush=True)
            stage_row["integrity_after"]=verify_stage(stage)
            shutil.copy2(stage/"physical-stage.json",directory/"physical-stage.json")
        report["numerical_failures"]=sum(r.get("result",{}).get("failures",0) for r in report["cases"])
        report["checks"]=sum(r.get("result",{}).get("checks",0) for r in report["cases"])
        report["status"]="INCOMPLETE" if report["incomplete"] or len(report["cases"])!=12 else (
            "COMPLETE_ADVERSE" if report["numerical_failures"] else "COMPLETE_BOUNDED_PASS")
        return 2 if report["status"]=="INCOMPLETE" else 0
    except Exception as error:
        report.update(status="INCOMPLETE",exception=str(error),traceback=traceback.format_exc())
        print(report["traceback"],flush=True)
        return 2
    finally:
        write_json(args.output/"support-native-matrix.json",report)


if __name__=="__main__":raise SystemExit(main())
