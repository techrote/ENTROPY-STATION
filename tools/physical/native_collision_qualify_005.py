"""Execute the recovered historical native CCD matrix against an explicit package.

The scientific fixture is preserved byte for byte under a separate path. A
completed adverse simulation returns 1; missing/invalid evidence returns 2.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import shutil
import traceback

from native_ccd_experiment import matrix_profiles, physics_override, scenario_summary
from native_candidate import install_candidate
from run_lab import ROOT, stage_project, run_logged, record_import_metadata
from stage_integrity import verify_stage

FIXTURE = "tests/physical/engine_collision_native_001.gd"
FIXTURE_SHA256 = "4f98ac73281e87aeb2c2bf6f43972bd146d8507d4ca3c40e9d5bc6a0f8a483cd"
FIXTURE_SOURCE = "117959308538c42655174e1b36933e6f851061e1"


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False)+"\n", encoding="utf-8")


def incoming_observation(scenario):
    a, b = scenario["trajectory_a"], scenario["trajectory_b"]
    first = next(((x,y) for x,y in zip(a,b) if x["tick"] == y["tick"]
                  and x["contacts"] == 0 and y["contacts"] == 0), None)
    requested = scenario["speed_each_body_m_s"]
    if first is None:
        return {"status":"NO_CONTACT_FREE_SAMPLE", "requested_each_m_s":requested,
                "measured_velocity_a_m_s":None,"measured_velocity_b_m_s":None,
                "matches_requested":False}
    x,y = first
    av,bv = x["velocity_m_s"],y["velocity_m_s"]
    axis = scenario["approach_axis"]
    error_a=math.sqrt(sum((av[i]-axis[i]*requested)**2 for i in range(3)))
    error_b=math.sqrt(sum((bv[i]+axis[i]*requested)**2 for i in range(3)))
    return {"status":"MEASURED_CONTACT_FREE_SERVER_SAMPLE","tick":x["tick"],
            "requested_each_m_s":requested,"requested_relative_m_s":2*requested,
            "measured_velocity_a_m_s":av,"measured_velocity_b_m_s":bv,
            "measured_relative_speed_m_s":math.sqrt(sum((av[i]-bv[i])**2 for i in range(3))),
            "matches_requested":max(error_a,error_b)<0.001}


def run_profile(stage, engine, output, profile, expected_version):
    label=profile["label"];reports=output/label;reports.mkdir(parents=True)
    before_integrity=verify_stage(stage)
    result_path=stage/"artifacts/physical/engine-collision-adverse-result.json"
    trajectory_path=stage/"artifacts/physical/engine-collision-adverse-trajectories.json"
    for path in (result_path,trajectory_path):path.unlink(missing_ok=True)
    override=stage/"override.cfg";original=override.read_bytes()
    hz=profile.get("physics_hz",60);frequency=profile.get("frequency",30.0)
    settings={"common/physics_ticks_per_second":hz,"rapier/solver/contact_natural_frequency":frequency,
              "rapier/solver/contact_damping_ratio":10.0}
    configured=physics_override(original.decode(),settings).encode()
    saved={key:value for key,value in os.environ.items() if key.startswith("ES_CCD_")}
    for key in saved:os.environ.pop(key)
    os.environ.update(profile.get("environment",{}));override.write_bytes(configured)
    try:
        row=run_logged([str(engine),"--headless","--fixed-fps",str(hz),"--path",str(stage),
                        "--script","res://"+FIXTURE],reports/"collision.log",timeout=240,cwd=stage,
                       abort_on_script_error=True)
    finally:
        override.write_bytes(original)
        for key in list(os.environ):
            if key.startswith("ES_CCD_"):os.environ.pop(key)
        os.environ.update(saved)
    after_integrity=verify_stage(stage)
    result=json.loads(result_path.read_text()) if result_path.is_file() else {}
    trajectory=json.loads(trajectory_path.read_text()) if trajectory_path.is_file() else {}
    for path in (result_path,trajectory_path):
        if path.is_file():shutil.copy2(path,reports/path.name)
    metrics=result.get("metrics",{});identity=metrics.get("identity",{})
    identity_matches=(result.get("backend_2d")=="RapierPhysicsServer2D"
        and result.get("backend_3d")=="RapierPhysicsServer3D"
        and identity.get("rapier_version_2d")==expected_version
        and identity.get("rapier_version_3d")==expected_version)
    config_matches=(metrics.get("physics_hz")==hz
        and metrics.get("contact_natural_frequency")==frequency
        and metrics.get("contact_damping_ratio")==10.0)
    expected_checks=67 if label.startswith("actor-capsule") else (69 if "broadside" in label else 223)
    unexpected=[line for line in row["script_errors"] if "ERROR: ES moving CCD:" not in line]
    complete=bool(result) and bool(trajectory) and identity_matches and config_matches
    complete=complete and not row["timed_out"] and row["returncode"] in (0,1) and not unexpected
    complete=complete and result.get("checks")==expected_checks
    complete=complete and ((result.get("failures")==0)==(row["returncode"]==0))
    summaries=[]
    for scenario in trajectory.get("scenarios",[]):
        summary=scenario_summary(scenario)
        summary["incoming_velocity_witness"]=incoming_observation(scenario)
        summaries.append(summary)
    incoming_failures=sum(not value["incoming_velocity_witness"]["matches_requested"] for value in summaries)
    passed=complete and result["failures"]==0 and incoming_failures==0
    report={"schema_version":1,"status":"COMPLETE_BOUNDED_PASS" if passed else ("COMPLETE_ADVERSE" if complete else "INCOMPLETE"),
        "profile":profile,"run":row,"checks":result.get("checks"),"failures":result.get("failures"),
        "historical_expected_checks":expected_checks,"incoming_velocity_failures":incoming_failures,
        "identity_matches_candidate":identity_matches,"configuration_matches":config_matches,
        "unexpected_errors":unexpected,"settings":settings,"scenarios":summaries,
        "stage_verified_before":before_integrity,"stage_verified_after_restoration":after_integrity,
        "original_override_sha256":hashlib.sha256(original).hexdigest(),
        "profile_override_sha256":hashlib.sha256(configured).hexdigest(),
        "disposition":"EXPERIMENTAL_DRAFT_HOLD"}
    write_json(reports/"profile.json",report)
    print("ES_COLLISION005_PROFILE "+json.dumps({key:report[key] for key in
        ("status","profile","checks","failures","incoming_velocity_failures","identity_matches_candidate","configuration_matches")}),flush=True)
    return report


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-candidate",type=Path)
    parser.add_argument("--engine",choices=["4.7.2-stable","4.8-stable"],default="4.7.2-stable")
    parser.add_argument("--stage",type=Path,required=True);parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--cache",type=Path)
    parser.add_argument("--profiles",choices=["all","baseline","nominal"],default="all")
    args=parser.parse_args();output=args.output.resolve();stage=args.stage.resolve();output.mkdir(parents=True,exist_ok=True)
    report={"schema_version":1,"status":"INCOMPLETE","platform":platform.platform(),"engine":args.engine,
        "profiles_requested":args.profiles,"disposition":"EXPERIMENTAL_DRAFT_HOLD","owner_hardware_qualified":False,
        "fixture":{"path":FIXTURE,"original_path":"tests/physical/engine_collision_adverse.gd",
                   "source_commit":FIXTURE_SOURCE,"git_blob":"61ff072ddc0f829af0d01878f4f66178ca18bb8f","sha256":FIXTURE_SHA256},"profiles":[]}
    try:
        if digest(ROOT/FIXTURE)!=FIXTURE_SHA256:raise RuntimeError("Historical fixture bytes changed")
        # Explicit installation keeps this runner compatible with the original
        # stage helper as well as the additive candidate-aware helper.
        prepared=stage_project(stage,args.engine,args.cache)
        expected_version="v0.36.1"
        if args.native_candidate:
            manifest=args.native_candidate.resolve();native=json.loads(manifest.read_text())
            expected_version=native["runtime_version"]
            prepared["receipt"]["native_candidate"]=install_candidate(stage,prepared["receipt"]["dependencies"],args.engine,manifest)
            write_json(stage/"physical-stage.json",prepared["receipt"])
            report["native_manifest"]={"path":str(manifest),"sha256":digest(manifest),"candidate_id":native["candidate_id"],"runtime_version":expected_version}
        report["source"]=prepared["receipt"]["source"]
        engine=Path(prepared["engine"])
        imported=run_logged([str(engine),"--headless","--path",str(stage),"--editor","--import"],output/"import.log",timeout=240,abort_on_script_error=True)
        report["import"]=imported
        if imported["returncode"] or imported["script_errors"]:raise RuntimeError("Candidate editor import failed")
        record_import_metadata(stage);report["stage_integrity"]=verify_stage(stage)
        profiles=[{"label":"baseline","physics_hz":60,"frequency":30.0}]+matrix_profiles()
        if args.profiles=="baseline":profiles=profiles[:1]
        elif args.profiles=="nominal":profiles=[p for p in profiles if "broadside" in p["label"] or p["label"].startswith("actor-capsule")]
        for profile in profiles:
            report["profiles"].append(run_profile(stage,engine,output,profile,expected_version))
            write_json(output/"collision005-progress.json",report)
        report["checks"]=sum(row.get("checks",0) or 0 for row in report["profiles"])
        report["failures"]=sum(row.get("failures",0) or 0 for row in report["profiles"])
        report["incoming_velocity_failures"]=sum(row["incoming_velocity_failures"] for row in report["profiles"])
        complete=all(row["status"]!="INCOMPLETE" for row in report["profiles"])
        if args.profiles=="all":complete=complete and report["checks"]==3737 and len(report["profiles"])==23
        report["status"]=("COMPLETE_BOUNDED_PASS" if report["failures"]==0 and report["incoming_velocity_failures"]==0 else "COMPLETE_ADVERSE") if complete else "INCOMPLETE"
        print("ES_COLLISION005_MATRIX "+json.dumps({key:report.get(key) for key in
            ("status","checks","failures","incoming_velocity_failures","native_manifest")}),flush=True)
        return 2 if not complete else (1 if report["status"]=="COMPLETE_ADVERSE" else 0)
    except Exception as error:
        report.update(status="INCOMPLETE",failure=type(error).__name__+": "+str(error),traceback=traceback.format_exc())
        print(report["traceback"],flush=True);return 2
    finally:write_json(output/"collision005-qualification.json",report)


if __name__=="__main__":raise SystemExit(main())
