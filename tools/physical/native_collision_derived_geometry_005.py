"""Bind unchanged191/42 and additional298 instruments to already inventoried native crates."""
from __future__ import annotations
import json
import os
from pathlib import Path
import shutil
import tomllib
from install_dependencies import sha256
from native_collision_campaign_005 import ORIGINAL_INSTRUMENTS, write_json
from native_collision_probe_005 import command, feature_package
from native_momentum_probe import RUST_TOOLCHAIN, metadata, registry_rows, resolved_features
from native_momentum_binding_005 import source_rows
from run_lab import ROOT, run_logged


def run_derived_geometry(work: Path, operational_output: Path, output: Path, target: Path, jobs: int) -> list[dict]:
    output.mkdir(parents=True)
    project=work.parent / "derived-geometry-project";(project / "src").mkdir(parents=True)
    inventory_path=operational_output / "native-source-inventory.json"
    inventory=json.loads(inventory_path.read_text())
    def verify():
        for name,rows in inventory.items():
            if source_rows(work / "sources" / name)!=rows:raise RuntimeError("Geometry source differs: "+name)
    verify()
    original_build=json.loads((operational_output / "operational-build.json").read_text())
    receipt={"schema_version":1,"status":"INCOMPLETE","commands":[],
        "actual_native_source_inventory_sha256":sha256(inventory_path),
        "operational_build_sha256":sha256(operational_output / "operational-build.json"),
        "original_instruments_changed":False,"source_verified_before_and_after":False,
        "scope":"Original191 native geometry/scope, original42 2D index core and additional298 capsule geometry; discovery cost distinct from physical qualification"}
    old={k:os.environ.get(k) for k in ("CARGO_TARGET_DIR","CARGO_INCREMENTAL","CARGO_PROFILE_DEV_OPT_LEVEL","CARGO_PROFILE_DEV_DEBUG")}
    os.environ.update(CARGO_TARGET_DIR=str(target),CARGO_INCREMENTAL="0",CARGO_PROFILE_DEV_OPT_LEVEL="1",CARGO_PROFILE_DEV_DEBUG="0")
    try:
        data=metadata(command(["cargo","+"+RUST_TOOLCHAIN,"metadata","--locked","--offline","--format-version=1",
            "--features","serde-serialize,parallel,single-dim2,api-custom"],work / "seed",output,"original-wrapper-2d-features",receipt))
        parry2d=feature_package(data,"parry2d","0.31.1")
        receipt["original_wrapper_parry2d_features"]=parry2d
        manifest=(work / "probe/Cargo.toml").read_text()
        marker="\n[profile.dev]"
        if manifest.count(marker)!=1:raise RuntimeError("Unknown operational manifest")
        manifest=manifest.replace(marker,"\nparry2d={version=\"=0.31.1\",default-features=false,features="+json.dumps(parry2d["features"])+"}\n"+marker)
        instruments=[("collision191","native_collision_005.rs","ES_NATIVE_COLLISION005 ",191),
                     ("index42","native_collision_index_005_2d.rs","ES_NATIVE_INDEX2D005 ",42),
                     ("capsule298","native_capsule_support_oracle_005.rs","ES_NATIVE_CAPSULE_SUPPORT005 ",298)]
        receipt["instruments"]=[]
        for label,name,_,_ in instruments:
            source=ROOT / "tools/physical" / name
            expected=ORIGINAL_INSTRUMENTS.get(name,"cc8a645c90ac843e577ac5bcddea8bf416e688f1ee1baa4320ce4c108f2a0da3")
            if sha256(source)!=expected:raise RuntimeError("Original/additional geometry instrument changed: "+name)
            shutil.copy2(source,project / "src" / name);shutil.copy2(source,output / name)
            receipt["instruments"].append({"label":label,"source":name,"sha256":expected})
            manifest+='\n[[bin]]\nname='+json.dumps(label)+'\npath='+json.dumps('src/'+name)+'\n'
        core=ROOT / "addons/rapier/experiments/collision-005/swept_bounds_index.rs.inc"
        for name in ("rapier2d","rapier3d"):
            if core.read_bytes() not in (work / "sources" / name / "src/dynamics/ccd/sweeps.rs").read_bytes():
                raise RuntimeError("Native indexed-discovery core differs from its original independent oracle")
        shutil.copy2(core,project / "src" / core.name);shutil.copy2(core,output / core.name)
        receipt["actual_index_core_sha256"]=sha256(core)
        (project / "Cargo.toml").write_text(manifest);shutil.copy2(work / "probe/Cargo.lock",project / "Cargo.lock")
        resolved=metadata(command(["cargo","+"+RUST_TOOLCHAIN,"metadata","--offline","--format-version=1"],project,output,"resolved-features",receipt))
        if resolved_features(resolved)!=original_build["wrapper_3d_feature_union"] or feature_package(resolved,"parry2d","0.31.1")!=parry2d:
            raise RuntimeError("Geometry instrumentation altered original native feature unions")
        pinned=registry_rows(tomllib.loads((work / "seed/Cargo.lock").read_text()))
        used=registry_rows(tomllib.loads((project / "Cargo.lock").read_text()))
        if any(pinned.get(k)!=v for k,v in used.items()):raise RuntimeError("Geometry instrumentation introduced unpinned dependency")
        for name in ("Cargo.toml","Cargo.lock"):shutil.copy2(project / name,output / name)
        command(["cargo","+"+RUST_TOOLCHAIN,"build","--offline","--locked","-j",str(jobs)],project,output,"build",receipt)
        verify();receipt["source_verified_before_and_after"]=True;receipt["executables"]=[]
        for label,_,_,_ in instruments:
            name=label+(".exe" if os.name=="nt" else "");binary=output / name;shutil.copy2(target / "debug" / name,binary)
            receipt["executables"].append({"label":label,"path":name,"bytes":binary.stat().st_size,"sha256":sha256(binary)})
        receipt["status"]="BUILT_NOT_PHYSICS_QUALIFIED";build_path=output / "derived-geometry-build.json";write_json(build_path,receipt)
        result=[]
        for (label,_,prefix,count),executable in zip(instruments,receipt["executables"]):
            raw=output / (label+"-raw.log");run=run_logged([str(output / executable["path"])],raw,cwd=output,timeout=240)
            rows=[json.loads(l[len(prefix):]) for l in raw.read_text().splitlines() if l.startswith(prefix)]
            if len(rows)!=1 or rows[0]["checks"]!=count:raise RuntimeError("Incomplete independent geometry/index population: "+label)
            expected_rows=21 if label=="index42" else count
            if len(rows[0]["rows"])!=expected_rows:raise RuntimeError("Changed native geometry/index check population")
            failures=rows[0].get("failures",rows[0].get("failed_scenarios"))
            if run["returncode"] not in (0,1) or (failures==0)!=(run["returncode"]==0):raise RuntimeError("Geometry numerical ledger/exit mismatch")
            report={"schema_version":1,"test_name":{"collision191":"original191 native geometry/index/scope","index42":"original42 2D indexed candidate discovery","capsule298":"additional298 reciprocal capsule geometry"}[label],
                "checks":count,"failures":failures,"raw_sha256":sha256(raw),"build_receipt_sha256":sha256(build_path),
                "actual_native_source_inventory_sha256":sha256(inventory_path),"run":run,"result":rows[0]}
            write_json(output / (label+"-observations.json"),report)
            result.append({k:report[k] for k in ("test_name","checks","failures","raw_sha256","build_receipt_sha256","actual_native_source_inventory_sha256")})
        return result
    finally:
        if receipt["status"]=="INCOMPLETE":write_json(output / "derived-geometry-build.json",receipt)
        for k,v in old.items():
            if v is None:os.environ.pop(k,None)
            else:os.environ[k]=v
