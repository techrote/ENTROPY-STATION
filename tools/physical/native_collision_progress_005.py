"""Retain the additional contact-progress population on the exact original990 binary."""
from __future__ import annotations
import json
import os
from pathlib import Path
from install_dependencies import sha256
from native_collision_campaign_005 import write_json
from native_momentum_binding_005 import source_rows
from run_lab import run_logged


def run_progress(work: Path, operational: Path, output: Path) -> dict:
    output.mkdir(parents=True)
    inventory_path=operational / "native-source-inventory.json"
    inventory=json.loads(inventory_path.read_text())
    def verify():
        for name,rows in inventory.items():
            if source_rows(work / "sources" / name)!=rows:raise RuntimeError("Progress source changed: "+name)
    verify();build=json.loads((operational / "operational-build.json").read_text())
    binary=operational / build["binary"]["path"]
    if sha256(binary)!=build["binary"]["sha256"]:raise RuntimeError("Progress binary changed")
    old={k:os.environ.get(k) for k in ("ES_OPERATIONAL_COHORT","ES_COLLISION_EXTRA_ENTRY")}
    os.environ.update(ES_OPERATIONAL_COHORT="progress",ES_COLLISION_EXTRA_ENTRY="progress")
    try:
        run=run_logged([str(binary)],output / "raw.log",cwd=output,timeout=300)
    finally:
        for k,v in old.items():
            if v is None:os.environ.pop(k,None)
            else:os.environ[k]=v
    tag="ES_NATIVE_OPERATIONAL005 "
    rows=[json.loads(l[len(tag):]) for l in (output / "raw.log").read_text().splitlines() if l.startswith(tag)]
    if len(rows)!=72 or len({r["case"] for r in rows})!=72:raise RuntimeError("Progress population incomplete")
    if any(len(r["checks"])!=7 or len(r["trajectory"])!=r["physics_hz"]+1 for r in rows):raise RuntimeError("Progress observations incomplete")
    failures=sum(not v for r in rows for v in r["checks"].values())
    if run["returncode"] not in (0,1) or (failures==0)!=(run["returncode"]==0):raise RuntimeError("Progress scientific exit mismatch")
    controls=[];by={r["case"]:r for r in rows}
    for r in rows:
        if r["masked"]:continue
        name,hz=r["case"].rsplit("_",1);control=by[name+"_masked_"+hz]
        velocities=[b["velocity"] for b in control["trajectory"][1]["bodies"]]
        errors=[sum((a-b)**2 for a,b in zip(x,y))**0.5 for x,y in zip(r["requested_velocity"],velocities)]
        controls.append(dict(case=r["case"],errors_m_s=errors,pass_=max(errors)<1e-6))
    verify()
    result=dict(schema_version=1,test_name="additional72 common-velocity contact progress / 504",checks=504,scenario_count=72,
        failures=failures,status="COMPLETE_ADVERSE" if failures else "COMPLETE_BOUNDED_PASS",run=run,
        raw_sha256=sha256(output / "raw.log"),native_inventory_sha256=sha256(inventory_path),
        binary_sha256=sha256(binary),incoming_control_failures=sum(not c["pass_"] for c in controls),incoming_control_checks=controls,
        scenarios=[{k:v for k,v in r.items() if k not in ("trajectory","first_contact_incoming_witness")} for r in rows])
    write_json(output / "observations.json",result)
    return {k:result[k] for k in ("test_name","checks","scenario_count","failures","status","raw_sha256","native_inventory_sha256","binary_sha256","incoming_control_failures")}
