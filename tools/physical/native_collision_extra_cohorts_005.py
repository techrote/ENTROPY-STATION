"""Run preserved phase/support and additional rigid-frame cohorts on one exact native binary."""
from __future__ import annotations
import json
import os
from pathlib import Path
from install_dependencies import sha256
from native_momentum_binding_005 import source_rows
from native_collision_campaign_005 import write_json, support_order_diagnostics
from run_lab import run_logged


def run_additional_cohorts(work: Path, original_output: Path, output: Path) -> list[dict]:
    inventory_path = original_output / "native-source-inventory.json"
    inventory = json.loads(inventory_path.read_text())
    for name, rows in inventory.items():
        if source_rows(work / "sources" / name) != rows:
            raise RuntimeError("Derived native source changed before additional cohorts: " + name)
    build_path = original_output / "operational-build.json"
    build = json.loads(build_path.read_text())
    binary = original_output / build["binary"]["path"]
    if sha256(binary) != build["binary"]["sha256"]:
        raise RuntimeError("Additional-cohort executable differs from original990 build")
    result = []
    old = {key:os.environ.get(key) for key in ("ES_OPERATIONAL_COHORT", "ES_OPERATIONAL_RECYCLING", "ES_COLLISION_EXTRA_ENTRY")}
    try:
        for cohort,count,entry,label in [
            ("phase",216,"", "original216-scenario phase/prediction-boundary collision cohort"),
            ("support",144,"support", "additional144-scenario reciprocal capsule support cohort"),
            ("frame",192,"frame", "additional192-scenario simultaneous rigid-frame collision cohort"),
        ]:
            directory = output / cohort;directory.mkdir(parents=True)
            os.environ.update(ES_OPERATIONAL_COHORT=cohort,ES_OPERATIONAL_RECYCLING="selected-default",ES_COLLISION_EXTRA_ENTRY=entry)
            run = run_logged([str(binary)],directory / "raw.log",cwd=directory,timeout=300)
            prefix = "ES_NATIVE_OPERATIONAL005 "
            lines = (directory / "raw.log").read_text().splitlines()
            scenarios = [json.loads(line[len(prefix):]) for line in lines if line.startswith(prefix)]
            if len(scenarios) != count or len({s["case"] for s in scenarios}) != count:
                raise RuntimeError("Additional cohort missing/duplicate cases: " + cohort)
            if any(len(s["trajectory"]) != s["physics_hz"]+1 or len(s["checks"]) != 5 for s in scenarios):
                raise RuntimeError("Additional cohort trajectory or checks incomplete: " + cohort)
            failures = sum(sum(not v for v in s["checks"].values()) for s in scenarios)
            if run["returncode"] not in (0,1) or (failures==0)!=(run["returncode"]==0) or run["timed_out"]:
                raise RuntimeError("Additional scientific ledger/exit mismatch: " + cohort)
            by_case={s["case"]:s for s in scenarios};controls=[]
            for scenario in scenarios:
                if scenario["masked"]:continue
                name,hz=scenario["case"].rsplit("_",1);control=by_case[name+"_masked_"+hz]
                actual=[b["velocity"] for b in control["trajectory"][1]["bodies"]]
                errors=[sum((x-y)**2 for x,y in zip(a,b))**0.5 for a,b in zip(scenario["requested_velocity"],actual)]
                controls.append({"case":scenario["case"],"errors_m_s":errors,"pass":max(errors)<1.0e-6})
            report={"schema_version":1,"test_name":label,"cohort":cohort,
                "status":"COMPLETE_ADVERSE" if failures or any(not c["pass"] for c in controls) else "COMPLETE_BOUNDED_PASS",
                "scenario_count":count,"checks":count*5,"failures":failures,"run":run,
                "incoming_control_failures":sum(not c["pass"] for c in controls),"incoming_control_checks":controls,
                "binary_sha256":sha256(binary),"actual_native_source_inventory_sha256":sha256(inventory_path),
                "original990_build_receipt_sha256":sha256(build_path),"raw_sha256":sha256(directory / "raw.log"),
                "scenarios":[{k:v for k,v in s.items() if k not in ("trajectory","first_contact_incoming_witness")} for s in scenarios]}
            for tag,key in [("ES_NATIVE_NORMAL_REFRESH005 ","normal_cache_observations"),
                            ("ES_NATIVE_SAFE_CONTINUATION005 ","safe_continuation_observations"),
                            ("ES_NATIVE_INTERVAL_ADMISSION005 ","interval_admission_observations"),
                            ("ES_NATIVE_GEOMETRY_AXES005 ","geometry_axis_observations")]:
                counts=[json.loads(line[len(tag):]) for line in lines if line.startswith(tag)]
                if len(counts)>1:raise RuntimeError("Duplicate native query observations")
                if counts:report[key]=counts[0]
            if cohort=="support":
                write_json(directory / "body-order-diagnostics.json",support_order_diagnostics(directory / "raw.log"))
            write_json(directory / "observations.json",report)
            result.append({key:report[key] for key in ("test_name","cohort","status","scenario_count","checks","failures","incoming_control_failures","raw_sha256","binary_sha256","actual_native_source_inventory_sha256")})
            print(json.dumps(result[-1]),flush=True)
        for name, rows in inventory.items():
            if source_rows(work / "sources" / name) != rows:
                raise RuntimeError("Derived source changed during additional cohorts: " + name)
        if sha256(binary)!=build["binary"]["sha256"]:raise RuntimeError("Native binary changed during additional cohorts")
        return result
    finally:
        for key,value in old.items():
            if value is None:os.environ.pop(key,None)
            else:os.environ[key]=value
