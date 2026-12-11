"""Source-bound actual-backend qualification with separate adverse capability evidence."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import platform
import shutil
import tempfile
from run_lab import stage_project,run_logged,record_import_metadata,ROOT
from stage_integrity import verify_stage
from native_editor_probe import run_editor_identity

REQUIRED = {"engine","domains","actors","actors_lab","spacecraft","spacecraft_crew","spacecraft_state","spacecraft_assembly","spacecraft_hatch","spacecraft_scaling","expedition","expedition_variants","interpolation"}
SUITE_FILES = {name:name+"_test.gd" for name in REQUIRED}
SUITE_FILES["actors_lab"]="actors_lab_smoke.gd"

def inspect_marker(log: str, suite: str) -> dict:
    markers=[line.split("ES_PHYSICAL_RESULT ",1)[1] for line in log.splitlines() if "ES_PHYSICAL_RESULT " in line]
    if len(markers)!=1: raise ValueError("Expected exactly one suite marker")
    result=json.loads(markers[0])
    if result.get("suite")!=suite: raise ValueError("Suite identity mismatch")
    if type(result.get("checks")) is not int or result["checks"]<=0: raise ValueError("No executed checks")
    if type(result.get("failures")) is not int: raise ValueError("Invalid failure count")
    if result.get("backend_2d")!="RapierPhysicsServer2D" or result.get("backend_3d")!="RapierPhysicsServer3D":
        raise ValueError("Actual Rapier pair was not identified")
    return result

def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine",default="4.7.2-stable",choices=["4.7.2-stable","4.8-stable"])
    parser.add_argument("--output",type=Path,default=ROOT/"artifacts/physical")
    parser.add_argument("--stage",type=Path)
    parser.add_argument("--cache",type=Path)
    parser.add_argument("--native-candidate",type=Path,help="Explicit separately built research native manifest")
    parser.add_argument("--suite",action="append")
    parser.add_argument("--adverse-collisions",action="store_true",help="Retain the complete adverse collision cohort with a focused domain lane")
    parser.add_argument("--fixed-fps",type=int,default=0,help="Explicit accelerated fixed-frame experiment; zero retains normal timing")
    parser.add_argument("--reciprocal-support",action="store_true",help="Explicit application-level magnetic support reaction candidate; original assertions unchanged")
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    wanted=set(args.suite or REQUIRED)
    report={"schema_version":1,"status":"RUNNING","platform":platform.platform(),"engine":args.engine,
            "evidence_class":"headless_functional","hardware_performance_accepted":False,
            "requested_suites":sorted(wanted),"complete_program":wanted==REQUIRED,
            "fixed_fps_experiment":args.fixed_fps,"suites":[],"failures":[],
            "reciprocal_support_candidate":args.reciprocal_support,
            "collision_suitability":"NOT_RUN","disposition":"EXPERIMENTAL_DRAFT_HOLD"}
    stage=args.stage or Path(tempfile.mkdtemp(prefix="entropy-qualification-"))
    try:
        prepared=stage_project(stage,args.engine,args.cache,args.native_candidate)
        report["source"]=prepared["receipt"]["source"]
        report["dependencies"]=prepared["receipt"]["dependencies"]
        report["native_candidate"]=prepared["receipt"].get("native_candidate")
        base=[prepared["engine"],"--headless","--path",str(stage)]
        imported=run_logged(base+["--editor","--import"],args.output/"import.log")
        report["import"]=imported
        if imported["returncode"] or imported["script_errors"]:
            report["failures"].append("import")
            print("FAILED IMPORT LOG:\n"+(args.output/"import.log").read_text(encoding="utf-8",errors="replace"),flush=True)
        else:
            report["import_metadata"]=record_import_metadata(stage)
            report["stage_integrity"]=verify_stage(stage)
            if prepared["receipt"].get("native_candidate"):
                native=json.loads((stage/"native-candidate.json").read_text(encoding="utf-8"))
                expected=native["runtime_version"]
                report["native_identity"]=[]
                for mode in ("editor","runtime"):
                    if mode=="editor":
                        row=run_editor_identity(stage,prepared["engine"],expected,args.output/"native-identity-editor.log")
                    else:
                        row=run_logged(base+["--script","res://tests/physical/native_candidate_identity.gd","--","--expected-native-version="+expected],
                                       args.output/"native-identity-runtime.log",timeout=120,abort_on_script_error=True)
                    text=(args.output/row["log"]).read_text(encoding="utf-8",errors="replace")
                    markers=[line.split("ES_NATIVE_IDENTITY ",1)[1] for line in text.splitlines() if "ES_NATIVE_IDENTITY " in line]
                    result=json.loads(markers[0]) if len(markers)==1 else {}
                    row["result"]=result
                    row["pass"]=bool(not row["returncode"] and not row["script_errors"] and result.get("checks")==5 and result.get("failures")==0
                                     and result.get("version_2d")==expected and result.get("version_3d")==expected
                                     and result.get("editor_hint")==(mode=="editor"))
                    if mode=="editor":
                        row["editor_plugin_exited"]=text.count("ES_NATIVE_EDITOR_EXIT ")==1
                        row["pass"]=row["pass"] and row["editor_plugin_exited"]
                    report["native_identity"].append(row)
                    if not row["pass"]: report["failures"].append("native_identity_"+mode)
                report["stage_integrity_after_native_identity"]=verify_stage(stage)
            compatibility_suites={"godot48_compatibility"} if report.get("native_candidate") and args.engine=="4.8-stable" else set()
            report["additional_compatibility_suites"]=sorted(compatibility_suites)
            timing=["--fixed-fps",str(args.fixed_fps)] if args.fixed_fps else []
            for suite in sorted(wanted | compatibility_suites):
                path=stage/"tests/physical"/SUITE_FILES.get(suite,suite+"_test.gd")
                if not path.is_file():
                    report["failures"].append("missing_suite:"+suite)
                    continue
                support_args=["--","--es-reciprocal-support"] if args.reciprocal_support and suite not in compatibility_suites else []
                row=run_logged(base+timing+["--script","res://"+path.relative_to(stage).as_posix()]+support_args,args.output/(suite+".log"),timeout=300,abort_on_script_error=True)
                row["suite"]=suite
                log=(args.output/row["log"]).read_text(encoding="utf-8",errors="replace")
                try:
                    row["result"]=inspect_marker(log,suite)
                    if row["result"]["failures"]!=0: raise ValueError("Suite contains failed checks")
                    if suite=="godot48_compatibility":
                        row["explicit_capability_warning"]=log.count("quaternion 6DOF angular targets are unsupported")==1
                        if row["result"]["checks"]!=43 or not row["explicit_capability_warning"]:
                            raise ValueError("Godot 4.8 boundary checks or explicit unsupported-capability warning missing")
                except (ValueError,TypeError) as exc:
                    row["marker_error"]=str(exc)
                row["pass"]=not (row["returncode"] or row["script_errors"] or row.get("marker_error"))
                if not row["pass"]:
                    report["failures"].append(suite)
                    print("FAILED SUITE LOG: "+suite+"\n"+log,flush=True)
                report["suites"].append(row)
                print(json.dumps({"suite":suite,"pass":row["pass"],"result":row.get("result"),"elapsed_s":row["elapsed_s"],"timed_out":row["timed_out"],"aborted_script_error":row.get("aborted_script_error")},default=str),flush=True)
                (args.output/"qualification-progress.json").write_text(json.dumps(report,indent=2,default=str)+"\n",encoding="utf-8")
            adverse=stage/"tests/physical/engine_collision_adverse.gd"
            if (wanted==REQUIRED or args.adverse_collisions) and adverse.is_file():
                support_args=["--","--es-reciprocal-support"] if args.reciprocal_support else []
                row=run_logged(base+["--script","res://tests/physical/engine_collision_adverse.gd"]+support_args,args.output/"collision-adverse.log",timeout=300)
                log=(args.output/"collision-adverse.log").read_text(encoding="utf-8",errors="replace")
                try:
                    row["result"]=inspect_marker(log,"engine_collision_adverse")
                    clean_process=row["returncode"]==0 and not row.get("timed_out") and not row["script_errors"]
                    report["collision_suitability"]="FAIL" if row["result"]["failures"] else ("BOUNDED_CASES_PASS" if clean_process else "INCOMPLETE")
                except (ValueError,TypeError) as exc:
                    row["marker_error"]=str(exc)
                    report["collision_suitability"]="INCOMPLETE"
                row["original_nonzero_exit_retained"]=row["returncode"]!=0
                report["collision_probe"]=row
            elif wanted==REQUIRED or args.adverse_collisions:
                report["collision_suitability"]="INCOMPLETE"
                report["collision_probe"]={"error":"Expected adverse collision probe is missing","pass":False}
            for path in (stage/"artifacts/physical").glob("engine-collision-adverse-*.json"):
                shutil.copy2(path,args.output/path.name)
    except Exception as exc:
        report["failures"].append(type(exc).__name__+": "+str(exc))
    for name in ["physical-stage.json","physical-source-files.json","import-metadata-layout.json"]:
        if (stage/name).is_file(): shutil.copy2(stage/name,args.output/name)
    dependency=stage/"artifacts/physical/dependency-install.json"
    if dependency.is_file(): shutil.copy2(dependency,args.output/dependency.name)
    report["status"]="CORE_FAIL" if report["failures"] else "CORE_PASS"
    report["artifact_hashes"]={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(args.output.glob("*")) if p.is_file() and p.name!="qualification.json"}
    (args.output/"qualification.json").write_text(json.dumps(report,indent=2,default=str)+"\n",encoding="utf-8")
    print(json.dumps({"status":report["status"],"source":report.get("source"),"failures":report["failures"],
        "collision_suitability":report["collision_suitability"],"disposition":report["disposition"],
        "suites":[{"suite":x["suite"],"pass":x["pass"],"checks":x.get("result",{}).get("checks"),"failures":x.get("result",{}).get("failures"),"elapsed_s":x["elapsed_s"]} for x in report["suites"]],
        "report":str(args.output/"qualification.json")},indent=2),flush=True)
    return 1 if report["failures"] else 0

if __name__=="__main__":
    raise SystemExit(main())
