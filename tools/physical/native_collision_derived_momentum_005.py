"""Run the byte-identical original120 oracle against already-inventoried derived crates."""
from __future__ import annotations
import json
import os
from pathlib import Path
import shutil

from install_dependencies import sha256
from native_momentum_binding_005 import source_rows
from native_momentum_probe import EXPECTED_CASES, PROBE_SOURCE_SHA256, RUST_TOOLCHAIN, metadata, resolved_features
from run_lab import ROOT, run_logged
from native_collision_campaign_005 import write_json


def run_original_momentum(work: Path, operational_output: Path, output: Path, target: Path, jobs: int) -> dict:
    project = work.parent / "original120-project"
    (project / "src").mkdir(parents=True)
    output.mkdir(parents=True)
    original = ROOT / "tools/physical/native_momentum_probe.rs"
    if sha256(original) != PROBE_SOURCE_SHA256:
        raise RuntimeError("Original120 source changed")
    shutil.copy2(original, project / "src/main.rs")
    shutil.copy2(original, output / original.name)
    target_name="entropy-original-momentum120005-native"
    manifest=(work / "probe/Cargo.toml").read_text()
    if "[[bin]]" in manifest:raise RuntimeError("Unexpected original operational targets")
    (project / "Cargo.toml").write_text(manifest+'\n[[bin]]\nname='+json.dumps(target_name)+'\npath="src/main.rs"\n')
    shutil.copy2(work / "probe/Cargo.lock",project / "Cargo.lock")
    for name in ("Cargo.toml", "Cargo.lock"):shutil.copy2(project / name, output / name)
    inventory_path = operational_output / "native-source-inventory.json"
    inventory = json.loads(inventory_path.read_text())
    roots = {name:work / "sources" / name for name in inventory}
    for name, root in roots.items():
        if source_rows(root) != inventory[name]:
            raise RuntimeError("Derived source differs before original120 build: " + name)
    receipt = {"schema_version":1, "test_name":"original synchronized native momentum120",
        "status":"INCOMPLETE", "original_probe_sha256":PROBE_SOURCE_SHA256,
        "operational_build_sha256":sha256(operational_output / "operational-build.json"),
        "actual_derived_source_inventory_sha256":sha256(inventory_path),
        "manifest_byte_identical_to_operational_probe":False, "explicit_cargo_target":target_name,
        "manifest_change":"Unique explicit binary target only; dependency/feature selections unchanged",
        "source_verified_before_and_after":False,
        "scope":"Same derived native crates and exact feature/lock manifest; original120 program bytes unchanged; no wrapper rebuild"}
    previous = {key:os.environ.get(key) for key in ("CARGO_TARGET_DIR", "CARGO_INCREMENTAL", "CARGO_PROFILE_DEV_OPT_LEVEL", "CARGO_PROFILE_DEV_DEBUG")}
    os.environ.update(CARGO_TARGET_DIR=str(target), CARGO_INCREMENTAL="0", CARGO_PROFILE_DEV_OPT_LEVEL="1", CARGO_PROFILE_DEV_DEBUG="0")
    try:
        locked_hash=sha256(project / "Cargo.lock")
        meta=run_logged(["cargo","+"+RUST_TOOLCHAIN,"metadata","--offline","--locked","--format-version=1"],output / "resolved-features.log",cwd=project,timeout=240)
        receipt["metadata"]=meta
        if meta["returncode"]!=0 or resolved_features(metadata((output / "resolved-features.log").read_text()))!=json.loads((operational_output / "operational-build.json").read_text())["wrapper_3d_feature_union"]:
            raise RuntimeError("Original120 target changed native feature union")
        receipt["original_native_feature_union_verified"]=True
        row = run_logged(["cargo", "+" + RUST_TOOLCHAIN, "build", "--offline", "--locked", "--bin", target_name, "-j", str(jobs)], output / "build.log", cwd=project, timeout=900)
        receipt["build"] = row
        if row["returncode"] != 0:
            raise RuntimeError("Derived original120 compilation failed")
        for name, root in roots.items():
            if source_rows(root) != inventory[name]:
                raise RuntimeError("Derived source changed during original120 build: " + name)
        receipt["source_verified_before_and_after"] = True
        if sha256(project / "Cargo.lock")!=locked_hash:raise RuntimeError("Original120 lock changed during build")
        built = target / "debug" / (target_name + (".exe" if os.name == "nt" else ""))
        binary = output / ("original-momentum120" + (".exe" if os.name == "nt" else ""))
        shutil.copy2(built,binary)
        receipt["binary"] = {"path":binary.name, "bytes":binary.stat().st_size, "sha256":sha256(binary)}
        receipt["status"] = "BUILT_NOT_PHYSICS_QUALIFIED"
        build_path = output / "derived-momentum-build.json"
        write_json(build_path,receipt)
        row = run_logged([str(binary)], output / "raw.log", cwd=output, timeout=240)
        prefix = "ES_NATIVE_MOMENTUM "
        scenarios = [json.loads(line[len(prefix):]) for line in (output / "raw.log").read_text().splitlines() if line.startswith(prefix)]
        if len(scenarios) != 20 or {s["case"] for s in scenarios} != EXPECTED_CASES or any(len(s["checks"]) != 6 for s in scenarios):
            raise RuntimeError("Incomplete unchanged original120 population")
        failed = [{"case":s["case"], "check":k} for s in scenarios for k,v in s["checks"].items() if not v]
        expected = {("cutter_60hz_free_rotor_gyro_off", key) for key in ("final_physical_angular_momentum", "final_native_effective_angular_momentum")}
        unexpected = [r for r in failed if (r["case"],r["check"]) not in expected]
        expected_failed = {(r["case"],r["check"]) for r in failed} & expected
        if row["returncode"] not in (0,1) or (len(failed)==0) != (row["returncode"]==0):
            raise RuntimeError("Original120 scientific ledger disagrees with actual exit")
        result = {"schema_version":1, "test_name":receipt["test_name"], "status":"COMPLETE_FOR_REVIEW",
            "checks":120, "failures":len(failed), "unexpected_failures":unexpected,
            "deliberate_gyro_disabled_negative_control_preserved":expected_failed==expected,
            "original_probe_sha256":PROBE_SOURCE_SHA256, "build_receipt_sha256":sha256(build_path),
            "raw_sha256":sha256(output / "raw.log"), "run":row,
            "scenarios":[{k:v for k,v in s.items() if k!="trajectory"} for s in scenarios]}
        write_json(output / "derived-momentum-observations.json",result)
        return {key:result[key] for key in ("test_name","status","checks","failures","unexpected_failures",
            "deliberate_gyro_disabled_negative_control_preserved","build_receipt_sha256","raw_sha256")}
    finally:
        if receipt["status"] == "INCOMPLETE":
            write_json(output / "derived-momentum-build.json",receipt)
        for key,value in previous.items():
            if value is None: os.environ.pop(key,None)
            else: os.environ[key]=value
