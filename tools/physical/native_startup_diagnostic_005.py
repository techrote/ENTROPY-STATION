"""Bounded repeat-launch investigation; original qualification deadlines stay intact."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import signal
import subprocess
import time
from native_ccd_experiment import physics_override
from run_lab import ROOT, stage_project, run_logged, record_import_metadata
from stage_integrity import verify_stage


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage",type=Path,required=True);parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--cache",type=Path);parser.add_argument("--attempts",type=int,default=2)
    parser.add_argument("--diagnostic-deadline",type=float,default=90)
    parser.add_argument("--native-candidate",type=Path)
    parser.add_argument("--symbol-path",default="")
    args=parser.parse_args();args.output.mkdir(parents=True,exist_ok=True)
    prepared=stage_project(args.stage,"4.7.2-stable",args.cache,args.native_candidate)
    engine=prepared["engine"];base=[engine,"--headless","--path",str(args.stage)]
    imported=run_logged(base+["--editor","--import"],args.output/"import.log")
    if imported["returncode"] or imported["script_errors"]:raise RuntimeError("Diagnostic import failed")
    record_import_metadata(args.stage)
    report={"schema_version":1,"source":prepared["receipt"]["source"],"host":platform.platform(),
        "disposition":"EXPERIMENTAL_DRAFT_HOLD","purpose":"reproduce native startup/process stalls and retain thread stacks",
        "original_core_deadline_unchanged_s":300,"diagnostic_deadline_s":args.diagnostic_deadline,
        "dependencies":prepared["receipt"]["dependencies"],"native_candidate":prepared["receipt"].get("native_candidate"),
        "symbol_path":args.symbol_path,"launches":[]}
    override=args.stage/"override.cfg";original=override.read_bytes()
    try:
        for attempt in range(args.attempts):
            for threads in ((2,1) if attempt%2==0 else (1,2)):
                for suite in ("spacecraft_scaling","actors"):
                    verify_stage(args.stage)
                    label=f"attempt-{attempt+1}-{suite}-{threads}threads"
                    directory=args.output/label;directory.mkdir()
                    configuration=physics_override(original.decode(),{"rapier/solver/num_threads":threads}).encode()
                    override.write_bytes(configuration)
                    command=base+["--verbose","--script",f"res://tests/physical/{suite}_test.gd"]
                    start=time.monotonic();log=directory/"process.log";timed_out=False
                    try:
                        with log.open("wb") as stream:
                            flags={"creationflags":subprocess.CREATE_NEW_PROCESS_GROUP} if os.name=="nt" else {"start_new_session":True}
                            child=subprocess.Popen(command,stdout=stream,stderr=subprocess.STDOUT,**flags)
                            try:code=child.wait(timeout=args.diagnostic_deadline)
                            except subprocess.TimeoutExpired:
                                timed_out=True
                                if os.name=="nt":
                                    dump=["powershell","-NoProfile","-ExecutionPolicy","Bypass","-File",str(ROOT/"tools/physical/native_startup_dump_005.ps1"),"-RootProcessId",str(child.pid),"-OutputDirectory",str(directory/"native-dump")]
                                    if args.symbol_path:dump += ["-SymbolPath",args.symbol_path]
                                    run_logged(dump,directory/"dump-command.log",timeout=60)
                                    subprocess.run(["taskkill","/PID",str(child.pid),"/T","/F"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30,check=False)
                                else:
                                    os.killpg(child.pid,signal.SIGKILL)
                                child.wait(timeout=30);code=124
                    finally:override.write_bytes(original)
                    integrity=verify_stage(args.stage)
                    lines=log.read_text(encoding="utf-8",errors="replace").splitlines()
                    markers=[json.loads(l.split("ES_PHYSICAL_RESULT ",1)[1]) for l in lines if "ES_PHYSICAL_RESULT " in l]
                    row={"label":label,"attempt":attempt+1,"suite":suite,"requested_native_threads":threads,
                        "elapsed_s":time.monotonic()-start,"returncode":code,"timed_out":timed_out,
                        "source_configuration_sha256":hashlib.sha256(original).hexdigest(),
                        "diagnostic_configuration_sha256":hashlib.sha256(configuration).hexdigest(),
                        "phases":[l for l in lines if "ES_ACTOR_PHASE " in l or "ES_SCALING_PHASE " in l],
                        "result":markers[0] if len(markers)==1 else None,
                        "stage_restored":integrity["accepted"],"log":str(log.relative_to(args.output))}
                    report["launches"].append(row)
                    (args.output/"startup-diagnostic.json").write_text(json.dumps(report,indent=2)+"\n")
                    print("ES_STARTUP_DIAGNOSTIC "+json.dumps({k:row[k] for k in ("label","elapsed_s","returncode","timed_out")}),flush=True)
    finally:override.write_bytes(original)
    report["timeouts"]=sum(r["timed_out"] for r in report["launches"])
    report["status"]="STALLED_PROCESS_RETAINED" if report["timeouts"] else "NO_STALL_OBSERVED"
    (args.output/"startup-diagnostic.json").write_text(json.dumps(report,indent=2)+"\n")
    return 0


if __name__=="__main__":raise SystemExit(main())
