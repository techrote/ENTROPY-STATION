"""Build additional54/216 query contracts against the actual inventoried native crates."""
from __future__ import annotations
import json
import os
from pathlib import Path
import shutil
from install_dependencies import sha256
from native_collision_campaign_005 import write_json
from native_momentum_binding_005 import source_rows
from native_momentum_probe import RUST_TOOLCHAIN, metadata, resolved_features
from run_lab import ROOT,run_logged


def run_contracts(work: Path, operational: Path, output: Path, target: Path, jobs: int) -> dict:
    output.mkdir(parents=True);project=work.parent / "continuation-contract-project";(project / "src").mkdir(parents=True)
    instrument=ROOT / "tools/physical/native_continuation_contract_005.rs"
    shutil.copy2(instrument,project / "src/main.rs");shutil.copy2(instrument,output / instrument.name)
    # Explicit target identity prevents Cargo from selecting a cached binary
    # belonging to another copied probe with the same package/default name.
    target_name="entropy-continuation-contract005-native"
    manifest=(work / "probe/Cargo.toml").read_text()
    if "[[bin]]" in manifest:raise RuntimeError("Unexpected original operational targets")
    (project / "Cargo.toml").write_text(manifest+'\n[[bin]]\nname='+json.dumps(target_name)+'\npath="src/main.rs"\n')
    shutil.copy2(work / "probe/Cargo.lock",project / "Cargo.lock")
    for name in ("Cargo.toml","Cargo.lock"):shutil.copy2(project / name,output / name)
    inv=operational / "native-source-inventory.json";inventory=json.loads(inv.read_text())
    def verify():
        for name,rows in inventory.items():
            if source_rows(work / "sources" / name)!=rows:raise RuntimeError("Contract source changed: "+name)
    verify();receipt=dict(schema_version=1,status="INCOMPLETE",test_name="additional54 actual-native prefix query contracts / 216",
        instrument_sha256=sha256(instrument),native_inventory_sha256=sha256(inv),
        manifest_byte_identical_to_original990=False,manifest_change="Unique explicit bin target only; dependencies and features unchanged",
        explicit_cargo_target=target_name,lock_sha256=sha256(project / "Cargo.lock"))
    old={k:os.environ.get(k) for k in ("CARGO_TARGET_DIR","CARGO_INCREMENTAL","CARGO_PROFILE_DEV_OPT_LEVEL","CARGO_PROFILE_DEV_DEBUG")}
    os.environ.update(CARGO_TARGET_DIR=str(target),CARGO_INCREMENTAL="0",CARGO_PROFILE_DEV_OPT_LEVEL="1",CARGO_PROFILE_DEV_DEBUG="0")
    try:
        receipt["metadata"]=run_logged(["cargo","+"+RUST_TOOLCHAIN,"metadata","--offline","--locked","--format-version=1"],output / "metadata.log",cwd=project,timeout=240)
        expected=json.loads((operational / "operational-build.json").read_text())["wrapper_3d_feature_union"]
        if receipt["metadata"]["returncode"]!=0 or resolved_features(metadata((output / "metadata.log").read_text()))!=expected:
            raise RuntimeError("Unique contract target changed the native feature union")
        receipt["original_native_feature_union_verified"]=True
        receipt["build"]=run_logged(["cargo","+"+RUST_TOOLCHAIN,"build","--offline","--locked","--bin",target_name,"-j",str(jobs)],output / "build.log",cwd=project,timeout=900)
        if receipt["build"]["returncode"]!=0:raise RuntimeError("Native continuation contract build failed")
        verify()
        if sha256(project / "Cargo.lock")!=receipt["lock_sha256"]:raise RuntimeError("Contract lock changed during compilation")
        name=target_name+(".exe" if os.name=="nt" else "")
        binary=output / name;shutil.copy2(target / "debug" / name,binary)
        receipt.update(status="BUILT_NOT_PHYSICS_QUALIFIED",source_verified_before_and_after=True,binary=dict(path=binary.name,bytes=binary.stat().st_size,sha256=sha256(binary)))
        write_json(output / "build.json",receipt)
        run=run_logged([str(binary)],output / "raw.log",cwd=output,timeout=240)
        tag="ES_NATIVE_CONTINUATION_CONTRACT005 "
        rows=[json.loads(l[len(tag):]) for l in (output / "raw.log").read_text().splitlines() if l.startswith(tag)]
        if len(rows)!=1 or rows[0]["scenarios"]!=54 or rows[0]["checks"]!=216:raise RuntimeError("Native query contract population incomplete")
        if len(rows[0]["rows"])!=54 or any(len(r["checks"])!=4 for r in rows[0]["rows"]):raise RuntimeError("Query contract check shape changed")
        if len({(r["case"],r["axis"],r["reversed"]) for r in rows[0]["rows"]})!=54:raise RuntimeError("Duplicate query contract scenario")
        result=rows[0]
        if run["returncode"] not in (0,1) or (result["failures"]==0)!=(run["returncode"]==0):raise RuntimeError("Native query contract exit mismatch")
        result.update(test_name=receipt["test_name"],run=run,raw_sha256=sha256(output / "raw.log"),build_receipt_sha256=sha256(output / "build.json"))
        write_json(output / "observations.json",result)
        return {k:result[k] for k in ("test_name","scenarios","checks","failures","raw_sha256","build_receipt_sha256")}
    finally:
        if receipt["status"]=="INCOMPLETE":write_json(output / "build.json",receipt)
        for k,v in old.items():
            if v is None:os.environ.pop(k,None)
            else:os.environ[k]=v
