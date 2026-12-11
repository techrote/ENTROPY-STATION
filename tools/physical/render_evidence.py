"""Photograph the cumulative route on a live renderer; hosted timing is not GPU acceptance."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shutil
from run_lab import run_logged
from stage_integrity import verify_stage

def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    if args.output.exists() and any(args.output.iterdir()): raise ValueError("Render evidence needs a fresh output directory")
    args.output.mkdir(parents=True,exist_ok=True)
    receipt=json.loads((args.stage/"physical-stage.json").read_text(encoding="utf-8"))
    integrity=verify_stage(args.stage)
    xvfb=shutil.which("xvfb-run")
    if not xvfb: raise RuntimeError("xvfb-run unavailable; rendered evidence has not run")
    command=[xvfb,"-a","-s","-screen 0 1920x1080x24",receipt["dependencies"]["engine_path"],
             "--path",str(args.stage),"--audio-driver","Dummy","--rendering-method","gl_compatibility","--resolution","1920x1080",
             "--script","res://tests/physical/expedition_test.gd","--","--capture-directory="+str(args.output.resolve())]
    row=run_logged(command,args.output/"rendered-route.log",timeout=300,abort_on_script_error=True)
    log=(args.output/"rendered-route.log").read_text(encoding="utf-8",errors="replace")
    markers=[line.split("ES_PHYSICAL_RESULT ",1)[1] for line in log.splitlines() if "ES_PHYSICAL_RESULT " in line]
    row.update(source=receipt["source"],stage_integrity=integrity,evidence_class="rendered_functional_uncontrolled_host",owner_hardware_acceptance=False,audio_driver="Dummy",audio_qualification="NOT_RUN")
    row["images"]={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(args.output.glob("*.png"))}
    expected={"01-interior-arrival.png","02-interior-hatch.png","03-utility-cockpit.png","04-salvage-dock.png","05-tethered-eva.png","06-cargo-recovery.png","07-returned-to-vessel.png"}
    row["result"]=json.loads(markers[0]) if len(markers)==1 else None
    row["pass"]=bool(not row["returncode"] and not row["script_errors"] and row["result"] and row["result"].get("suite")=="expedition" and row["result"].get("failures")==0 and row["result"].get("backend_2d")=="RapierPhysicsServer2D" and row["result"].get("backend_3d")=="RapierPhysicsServer3D" and set(row["images"])==expected)
    (args.output/"rendered-qualification.json").write_text(json.dumps(row,indent=2)+"\n",encoding="utf-8")
    print(json.dumps(row,indent=2),flush=True)
    for line in log.splitlines():
        if line.startswith("ES_RENDER_PREVIEW_"): print(line,flush=True)
    if not row["pass"]: print(log,flush=True)
    return 0 if row["pass"] else 1

if __name__=="__main__":
    raise SystemExit(main())
