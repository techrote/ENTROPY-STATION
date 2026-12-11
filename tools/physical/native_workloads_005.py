"""Build matched native workload probes from authenticated registry/crate inputs.

This instrument times a native PhysicsPipeline step, with separate force-input
cost and raw samples. It neither installs a backend nor claims gameplay FPS.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import time
import tomllib
import traceback

from install_dependencies import acquire, sha256
from native_ccd_experiment import CRATES, RUST_TOOLCHAIN, apply_pair_patch, apply_explicit_ccd_activation, extract_crate
from native_collision_005 import apply_capsule_parallel_patch, apply_swept_index_patch, PARRY3D_ARCHIVE_SHA256
from native_bvh_join_005 import apply_cooperative_bvh_join
from native_lazy_index_005 import apply_lazy_swept_index_patch
from native_momentum_005 import apply_momentum_patch, MODES as MOMENTUM_MODES
from native_momentum_probe import fetch_seed, metadata, resolved_features, registry_rows, SEED_BLOBS
from run_lab import ROOT, run_logged, source_identity

MODES = ("stock", "prior-exhaustive", "capsule-exhaustive", "capsule-index", "capsule-lazy-index")
WORKLOADS = ("sparse_astronauts", "sparse_vessels", "astronaut_pressure_contacts",
             "vessel_pressure_contacts", "docked_vessels", "towed_vessels", "moving_machinery")


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def command(argv, cwd, output, label, receipt, timeout=900):
    row = run_logged([str(x) for x in argv], output / (label + ".log"), cwd=cwd, timeout=timeout)
    receipt.setdefault("commands", []).append(row)
    if row["returncode"]:
        raise RuntimeError(label + " failed; inspect " + str(output / row["log"]))
    return (output / row["log"]).read_text(encoding="utf-8", errors="replace").strip()


def build(args):
    work, output = args.work.resolve(), args.output.resolve()
    if work == ROOT or work.is_relative_to(ROOT) or ROOT.is_relative_to(work):
        raise ValueError("Native workload work must be outside source")
    if work.exists() and any(work.iterdir()):
        raise ValueError("Use a new immutable native workload work directory")
    work.mkdir(parents=True); output.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "mission": "ES-PHYSICAL-BACKEND-RENAISSANCE-005",
        "instrument": "native representative workloads", "source": source_identity(ROOT),
        "host": platform.platform(), "disposition": "EXPERIMENTAL_DRAFT_HOLD",
        "mode": args.mode, "momentum_mode": args.momentum_mode,
        "cooperative_bvh_join": args.cooperative_bvh_join,
        "status": "BUILDING", "profile": "release opt-level=3 lto=false codegen-units=16",
        "owner_hardware_acceptance": "NOT_RUN", "selected_backend_changed": False}
    start = time.monotonic()
    try:
        receipt["rustc"] = command(["rustc", "+" + RUST_TOOLCHAIN, "-vV"], work, output, "rustc", receipt)
        seed = work / "seed"; (seed / "src").mkdir(parents=True)
        receipt["seed_files"] = [fetch_seed(name, seed / name) for name in SEED_BLOBS]
        (seed / "src/lib.rs").write_text("// Dependency metadata only; never compiled.\n")
        command(["cargo", "+" + RUST_TOOLCHAIN, "fetch", "--locked"], seed, output, "seed-fetch", receipt)
        original_metadata = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline", "--format-version=1",
            "--features", "serde-serialize,parallel,single-dim3,api-custom"], seed, output, "seed-metadata", receipt))
        features = resolved_features(original_metadata); receipt["wrapper_feature_union"] = features
        before = tomllib.loads((seed / "Cargo.lock").read_text())
        cache = args.cache.resolve()
        rapier_asset = {"name": "rapier3d-0.36.1.crate", "sha256": CRATES["3d"], "url": "https://static.crates.io/crates/rapier3d/rapier3d-0.36.1.crate"}
        archive, archive_receipt = acquire(rapier_asset, cache)
        rapier = work / "rapier3d"; extract_crate(archive, rapier, "rapier3d-0.36.1")
        receipt["rapier_archive"] = archive_receipt
        patches = output / "patches"; patches.mkdir()
        receipt["patches"] = []
        if args.mode != "stock":
            fragment = ROOT / "addons/rapier/experiments/relative-convex-001/sweep_pair_hit_gap.rs.inc"
            original, modified = apply_pair_patch(rapier / "src/dynamics/ccd/sweeps.rs", fragment.read_text())
            import difflib
            (patches / "original-relative-sweep.patch").write_text("".join(difflib.unified_diff(original.splitlines(True), modified.splitlines(True))), encoding="utf-8")
            receipt["patches"].append({"prior_fragment_sha256": sha256(fragment), "sweeps_sha256": sha256(rapier / "src/dynamics/ccd/sweeps.rs")})
            receipt["patches"].append(apply_explicit_ccd_activation(rapier, "3d", patches))
        parry = None
        if args.mode.startswith("capsule"):
            asset = {"name": "parry3d-0.31.1.crate", "sha256": PARRY3D_ARCHIVE_SHA256, "url": "https://static.crates.io/crates/parry3d/parry3d-0.31.1.crate"}
            archive, ar = acquire(asset, cache); parry = work / "parry3d"; extract_crate(archive, parry, "parry3d-0.31.1")
            receipt["parry_archive"] = ar
            receipt["patches"].append(apply_capsule_parallel_patch(parry, patches))
        if args.mode in ("capsule-index", "capsule-lazy-index"):
            receipt["patches"].append(apply_swept_index_patch(rapier, patches, "3d"))
            if args.mode == "capsule-lazy-index":
                receipt["patches"].append(apply_lazy_swept_index_patch(rapier,patches,"3d"))
        if args.momentum_mode != "stock":
            receipt["patches"].append(apply_momentum_patch(rapier,args.momentum_mode,patches/"momentum"))
        if args.cooperative_bvh_join:
            receipt["patches"].append(apply_cooperative_bvh_join(rapier,patches,"3d"))
        project = work / "probe"; (project / "src").mkdir(parents=True)
        source = ROOT / "tools/physical/native_workloads_005.rs"
        shutil.copy2(source, project / "src/main.rs"); shutil.copy2(source, output / source.name)
        receipt["instrument_sha256"] = sha256(source)
        manifest = '[package]\nname="entropy-native-workloads"\nversion="0.0.1"\nedition="2024"\nrust-version="1.94"\npublish=false\n[dependencies]\n'
        for name, entry in features.items():
            spec = 'path=' + json.dumps(str(rapier)) if name == "rapier3d" else 'version=' + json.dumps("=" + entry["version"])
            manifest += name + '={' + spec + ',default-features=false,features=' + json.dumps(entry["features"]) + '}\n'
        manifest += '\n[profile.release]\nopt-level=3\nlto=false\ncodegen-units=16\ndebug=0\n'
        if parry:
            manifest += '\n[patch.crates-io]\nparry3d={path=' + json.dumps(str(parry)) + '}\n'
        (project / "Cargo.toml").write_text(manifest, encoding="utf-8")
        shutil.copy2(seed / "Cargo.lock", project / "Cargo.lock")
        data = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--offline", "--format-version=1"], project, output, "probe-metadata", receipt))
        actual = resolved_features(data)
        if actual != features: raise RuntimeError("Native workload feature union differs from exact wrapper")
        receipt["probe_feature_union"] = actual
        used = registry_rows(tomllib.loads((project / "Cargo.lock").read_text())); pinned = registry_rows(before)
        if not used or any(pinned.get(k) != v for k, v in used.items()): raise RuntimeError("Unpinned registry dependency")
        rows = []
        for p in data["packages"]:
            if not (p.get("source") or "").startswith("registry+"): continue
            extracted = Path(p["manifest_path"]).parent
            crate = extracted.parents[2] / "cache" / extracted.parent.name / (p["name"] + "-" + p["version"] + ".crate")
            checksum = used[(p["name"], p["version"], p["source"])]
            if sha256(crate) != checksum: raise RuntimeError("Registry archive checksum mismatch: " + p["name"])
            rows.append({"name": p["name"], "version": p["version"], "sha256": checksum})
        receipt["registry_archives"] = rows
        for name in SEED_BLOBS: shutil.copy2(seed / name, output / ("original-" + name))
        for name in ("Cargo.toml", "Cargo.lock"): shutil.copy2(project / name, output / ("resolved-" + name))
        target = args.target.resolve(); target.mkdir(parents=True, exist_ok=True)
        os.environ.update(CARGO_TARGET_DIR=str(target),CARGO_INCREMENTAL="0")
        receipt["environment"]={key:os.environ.get(key) for key in ("CARGO_TARGET_DIR","CARGO_INCREMENTAL","RUSTFLAGS")}
        command(["cargo", "+" + RUST_TOOLCHAIN, "build", "--release", "--offline", "--locked", "-j", str(args.jobs)], project, output, "build", receipt, 1800)
        binary = target / "release" / ("entropy-native-workloads.exe" if os.name == "nt" else "entropy-native-workloads")
        saved = output / binary.name; shutil.copy2(binary, saved)
        receipt["executable"] = str(saved); receipt["executable_sha256"] = sha256(saved)
        receipt["status"] = "BUILT_NOT_PHYSICS_QUALIFIED"
        return 0
    except Exception as e:
        receipt["status"] = "BUILD_FAILED"; receipt["failure"] = str(e)
        (output / "exception.txt").write_text(traceback.format_exc())
        print(traceback.format_exc(), flush=True)
        return 1
    finally:
        receipt["elapsed_s"] = time.monotonic() - start
        write_json(output / "build.json", receipt)
        print(json.dumps({"mode": args.mode, "status": receipt["status"], "output": str(output)}), flush=True)


def measure(args):
    receipt = json.loads((args.package / "build.json").read_text())
    if receipt["status"] != "BUILT_NOT_PHYSICS_QUALIFIED": raise RuntimeError("Native build incomplete")
    binary = Path(receipt["executable"])
    if sha256(binary) != receipt["executable_sha256"]: raise RuntimeError("Benchmark executable changed")
    if args.output.exists() and any(args.output.iterdir()):
        raise ValueError("Use a fresh measurement output; previous failures remain immutable")
    args.output.mkdir(parents=True, exist_ok=True)
    if len(args.case)>3 or (args.case and args.case[0] not in WORKLOADS):
        raise ValueError("Expected workload name, optional body count and optional step count")
    selected=WORKLOADS if not args.case else (args.case[0],)
    requested_count=int(args.case[1]) if len(args.case)>1 else None
    requested_steps=int(args.case[2]) if len(args.case)>2 else 240
    counts=(16,64,256) if requested_count is None else (requested_count,)
    if requested_steps<=0 or any(n not in (16,64,256,1024) for n in counts):
        raise ValueError("Unsupported workload count or step count")
    expected={(kind,n) for kind in selected for n in counts if n!=1024 or kind.startswith("sparse_")}
    if not expected:raise ValueError("1024 bodies are only implemented for sparse workloads")
    host_load_before=list(os.getloadavg()) if hasattr(os,"getloadavg") else None
    start = time.monotonic()
    row = run_logged([str(binary)] + args.case, args.output / "raw.log", timeout=900)
    cases = [json.loads(line.split("ES_NATIVE_WORKLOAD ", 1)[1]) for line in (args.output / "raw.log").read_text().splitlines() if line.startswith("ES_NATIVE_WORKLOAD ")]
    observed={(c["workload"],c["dynamic_bodies"]) for c in cases}
    complete=(not row["returncode"] and observed==expected and len(cases)==len(expected)
              and all(c["all_sampled_states_finite"] and c["measured_steps"]==requested_steps
                      and len(c["raw_native_step_ns"])==requested_steps
                      and len(c["raw_force_submission_ns"])==requested_steps for c in cases))
    result = {"schema_version": 1, "mode": receipt["mode"], "source": receipt["source"],
        "momentum_mode":receipt.get("momentum_mode","stock"),
        "cooperative_bvh_join":receipt.get("cooperative_bvh_join",False),
        "build_receipt_sha256": sha256(args.package / "build.json"), "instrument_sha256": receipt["instrument_sha256"],
        "executable_sha256": receipt["executable_sha256"], "host": platform.platform(),
        "host_cpu_count":os.cpu_count(),"host_processor":platform.processor(),
        "host_load_before":host_load_before,"host_load_after":list(os.getloadavg()) if hasattr(os,"getloadavg") else None,
        "cpu_affinity":sorted(os.sched_getaffinity(0)) if hasattr(os,"sched_getaffinity") else None,
        "expected_cases":[{"workload":k,"dynamic_bodies":n} for k,n in sorted(expected)],
        "process": row, "elapsed_s": time.monotonic() - start, "cases": cases,
        "status": "COMPLETE" if complete else "INCOMPLETE",
        "scope": "3D native pipeline; no gameplay FPS, wrapper callback, rendering or owner acceptance claim",
        "disposition": "EXPERIMENTAL_DRAFT_HOLD"}
    write_json(args.output / "measurements.json", result)
    print(json.dumps({"mode": result["mode"], "status": result["status"], "cases": len(cases), "output": str(args.output)}), flush=True)
    return 0 if result["status"] == "COMPLETE" else 1


def main():
    p = argparse.ArgumentParser(description=__doc__); sub = p.add_subparsers(dest="command", required=True)
    b = sub.add_parser("build"); b.add_argument("--mode", choices=MODES, required=True)
    for flag in ("work", "output", "cache", "target"): b.add_argument("--" + flag, type=Path, required=True)
    b.add_argument("--jobs", type=int, default=2)
    b.add_argument("--cooperative-bvh-join",action="store_true")
    b.add_argument("--momentum-mode",choices=MOMENTUM_MODES,default="stock")
    m = sub.add_parser("measure"); m.add_argument("--package", type=Path, required=True); m.add_argument("--output", type=Path, required=True)
    m.add_argument("case", nargs="*")
    args = p.parse_args(); return build(args) if args.command == "build" else measure(args)


if __name__ == "__main__": raise SystemExit(main())
