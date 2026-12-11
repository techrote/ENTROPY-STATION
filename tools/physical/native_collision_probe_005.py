"""Rebuild and run the source-bound collision005 native causal instruments.

The historical 120 momentum checks, new 191 geometry/discovery checks, and 42
2D discovery checks are reported independently. A completed adverse experiment
returns 1; a build, provenance, process, or completeness failure returns 2.
Nothing here installs a game backend or relaxes a historical numerical gate.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import time
import tomllib
import traceback

from analyze_collision_005 import capsule_summary, parse as parse_momentum
from install_dependencies import sha256
from native_ccd_experiment import RUST_TOOLCHAIN, WRAPPER_COMMIT
from native_collision_build_005 import MODES, prepare_sources
from native_momentum_probe import (
    EXPECTED_CASES, PROBE_SOURCE_SHA256, SEED_BLOBS,
    fetch_seed, metadata, registry_rows, resolved_features,
)
from run_lab import ROOT, run_logged, source_identity


def write_json(path: Path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def command(argv, cwd, output, label, receipt, timeout=1200):
    row = run_logged([str(x) for x in argv], output / (label + ".log"), cwd=cwd, timeout=timeout)
    receipt.setdefault("commands", []).append(row)
    print("ES_COLLISION005_COMMAND " + json.dumps({"label": label, "code": row["returncode"],
        "elapsed_s": row["elapsed_s"]}), flush=True)
    if row["returncode"]:
        raise RuntimeError(label + " failed; inspect " + str(output / row["log"]))
    return (output / row["log"]).read_text(encoding="utf-8", errors="strict").strip()


def acquire_seed(name, destination, seed_root=None):
    """Reuse an explicitly supplied, exact-Git-blob seed; otherwise acquire upstream."""
    if seed_root is None:
        return fetch_seed(name, destination)
    source = seed_root.resolve() / name
    content = source.read_bytes()
    blob = hashlib.sha1(b"blob " + str(len(content)).encode("ascii") + b"\0" + content).hexdigest()
    if blob != SEED_BLOBS[name]:
        raise RuntimeError("Recovered wrapper seed Git blob mismatch: " + name)
    destination.write_bytes(content)
    return {"path": name, "source": str(source), "git_blob": blob,
            "sha256": sha256(destination), "bytes": len(content),
            "acquisition": "explicit authenticated recovered source", "wrapper_commit": WRAPPER_COMMIT}


def feature_package(data, name, version):
    packages = [p for p in data["packages"] if p["name"] == name and p["version"] == version]
    if len(packages) != 1:
        raise RuntimeError("Expected one feature package: " + name)
    nodes = {row["id"]: row for row in data["resolve"]["nodes"]}
    return {"version": version, "features": sorted(nodes[packages[0]["id"]]["features"])}


def outside_source(path):
    if path == ROOT or path.is_relative_to(ROOT) or ROOT.is_relative_to(path):
        raise ValueError("Disposable native work/output must be outside the checkout")


def authenticated_run(binary, label, prefix, output, build):
    row = run_logged([str(binary)], output / (label + ".log"), timeout=120, cwd=binary.parent)
    if row["timed_out"] or row["returncode"] not in (0, 1):
        raise RuntimeError(label + " did not complete normally")
    raw = (output / row["log"]).read_text(encoding="utf-8", errors="strict")
    values = [json.loads(line[len(prefix):]) for line in raw.splitlines() if line.startswith(prefix)]
    return row, values, {"run": row, "binary_sha256": sha256(binary),
        "raw_sha256": sha256(output / row["log"]), "build_receipt_sha256": sha256(build)}


def run_instruments(output, build_receipt):
    build = json.loads(build_receipt.read_text(encoding="utf-8"))
    if build["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
        raise RuntimeError("Native build is incomplete")
    paths = {}
    for row in build["executables"]:
        binary = output / row["path"]
        if sha256(binary) != row["sha256"]:
            raise RuntimeError("Native executable changed: " + row["path"])
        paths[row["instrument"]] = binary
    result = {"schema_version": 1, "mode": build["mode"], "source": build["source"],
        "status": "INCOMPLETE", "disposition": "EXPERIMENTAL_DRAFT_HOLD",
        "selected_backend_changed": False, "owner_hardware_qualified": False,
        "scope": "completed native steps and declared geometry/discovery predicates; no Godot packaging or owner acceptance claim"}
    write_json(output / "native-collision-observations.json", result)
    row, scenarios, witness = authenticated_run(paths["historical_momentum"], "native-momentum",
        "ES_NATIVE_MOMENTUM ", output, build_receipt)
    if len(scenarios) != 20 or {s["case"] for s in scenarios} != EXPECTED_CASES:
        raise RuntimeError("Original native instrument did not return all 20 unique scenarios")
    if any(len(s["trajectory"]) != s["samples"] or len(s["checks"]) != 6 for s in scenarios):
        raise RuntimeError("Historical native trajectory or check ledger is incomplete")
    failures = sum(sum(not value for value in s["checks"].values()) for s in scenarios)
    if (row["returncode"] == 0) != (failures == 0):
        raise RuntimeError("Historical process exit and numerical checks disagree")
    result["historical_momentum"] = {**witness, "checks": 120, "failures": failures,
        "scenarios": [{k: v for k, v in s.items() if k != "trajectory"} for s in scenarios],
        "capsule_geometry": [capsule_summary(s) for s in scenarios if s["profile"] == "capsule" and s["collisions"]]}
    row, values, witness = authenticated_run(paths["collision_3d"], "native-geometry-discovery",
        "ES_NATIVE_COLLISION005 ", output, build_receipt)
    if len(values) != 1 or values[0]["checks"] != 191 or len(values[0]["rows"]) != 191:
        raise RuntimeError("New native 3D instrument is incomplete")
    diagnostic = values[0]
    failures3d = sum(not check["pass"] for check in diagnostic["rows"])
    if failures3d != diagnostic["failures"] or (row["returncode"] == 0) != (failures3d == 0):
        raise RuntimeError("New native 3D checks and process exit disagree")
    if len(diagnostic["nonparallel_reference_geometry"]) != 128 or len(diagnostic["native_scope_traces"]) != 8:
        raise RuntimeError("New native comparison controls are incomplete")
    if any(len(s["trajectory"]) != 64 for s in diagnostic["native_scope_traces"]):
        raise RuntimeError("New native discovery scope trajectory is incomplete")
    result["collision_3d"] = {**witness, "checks": 191, "failures": failures3d,
        "checks_note": "Two-contact parallel-manifold expectations intentionally fail on the unmodified Parry control",
        "rows": diagnostic["rows"], "discovery": diagnostic["discovery"],
        "native_scope_cases": [s["case"] for s in diagnostic["native_scope_traces"]]}
    row, values, witness = authenticated_run(paths["index_2d"], "native-index-2d",
        "ES_NATIVE_INDEX2D005 ", output, build_receipt)
    if len(values) != 1 or values[0]["checks"] != 42 or len(values[0]["rows"]) != 21:
        raise RuntimeError("New native 2D instrument is incomplete")
    diagnostic2d = values[0]
    failures2d = sum(not s["pass"] for s in diagnostic2d["rows"])
    if failures2d != diagnostic2d["failed_scenarios"] or (row["returncode"] == 0) != (failures2d == 0):
        raise RuntimeError("New native 2D checks and process exit disagree")
    result["index_2d"] = {**witness, **diagnostic2d}
    support_failures = 0
    if "capsule_support_3d" in paths:
        row, values, witness = authenticated_run(paths["capsule_support_3d"], "native-capsule-support",
            "ES_NATIVE_CAPSULE_SUPPORT005 ", output, build_receipt)
        if len(values) != 1 or values[0]["checks"] != 298 or len(values[0]["rows"]) != 298:
            raise RuntimeError("Additional capsule support instrument is incomplete")
        diagnostic_support = values[0]
        support_failures = sum(not c["pass"] for c in diagnostic_support["rows"])
        if support_failures != diagnostic_support["failures"] or (row["returncode"] == 0) != (support_failures == 0):
            raise RuntimeError("Capsule support checks and process exit disagree")
        result["capsule_support_3d"] = {**witness, **diagnostic_support}
    result["status"] = "COMPLETE_ADVERSE" if failures or failures3d or failures2d or support_failures else "COMPLETE_BOUNDED_PASS"
    write_json(output / "native-collision-observations.json", result)
    print("ES_COLLISION005_NATIVE " + json.dumps({"status": result["status"],
        "mode": build["mode"], "historical_failed_checks": failures, "geometry_failed_checks": failures3d,
        "index_2d_failed_scenarios": failures2d}), flush=True)
    return 1 if result["status"] == "COMPLETE_ADVERSE" else 0


def build_run(args):
    work, output, cache, target = (getattr(args, name).resolve() for name in ("work", "output", "cache", "target"))
    outside_source(work); outside_source(output); outside_source(target)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Choose an empty immutable native work directory")
    if output.exists() and any(output.iterdir()):
        raise ValueError("Choose an empty native output directory")
    work.mkdir(parents=True, exist_ok=True); output.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "mission": "ES-PHYSICAL-BACKEND-RENAISSANCE-005",
        "source": source_identity(ROOT), "mode": args.mode, "host": platform.platform(),
        "wrapper_commit": WRAPPER_COMMIT, "status": "BUILDING", "disposition": "EXPERIMENTAL_DRAFT_HOLD",
        "profile": "dev opt-level=1 debug=0", "selected_backend_changed": False, "executables": [],
        "cooperative_bvh_join": args.cooperative_bvh_join, "empty_contact_recycle": args.empty_contact_recycle,
        "relative_rotation": args.relative_rotation,
        "gap_continuation": args.gap_continuation,
        "capsule_support": args.capsule_support,
        "incremental_compilation": False}
    build_receipt = output / "native-collision-build.json"
    started = time.monotonic()
    try:
        receipt["rustc"] = command(["rustc", "+" + RUST_TOOLCHAIN, "-vV"], work, output, "rustc", receipt)
        receipt["cargo"] = command(["cargo", "+" + RUST_TOOLCHAIN, "-vV"], work, output, "cargo", receipt)
        seed = work / "seed"; (seed / "src").mkdir(parents=True)
        receipt["seed"] = [acquire_seed(name, seed / name, args.seed_root) for name in SEED_BLOBS]
        (seed / "src/lib.rs").write_text("// Exact lock metadata only, never compiled.\n")
        for name in SEED_BLOBS: shutil.copy2(seed / name, output / ("wrapper-original-" + name))
        original_lock = (seed / "Cargo.lock").read_bytes()
        command(["cargo", "+" + RUST_TOOLCHAIN, "fetch", "--locked", *(["--offline"] if args.seed_root else [])], seed, output, "seed-fetch", receipt)
        data = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline",
            "--format-version=1", "--features", "serde-serialize,parallel,single-dim3,api-custom"],
            seed, output, "seed-3d-features", receipt))
        features = resolved_features(data)
        data2d = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline",
            "--format-version=1", "--features", "serde-serialize,parallel,single-dim2,api-custom"],
            seed, output, "seed-2d-features", receipt))
        parry2d = feature_package(data2d, "parry2d", "0.31.1")
        if (seed / "Cargo.lock").read_bytes() != original_lock:
            raise RuntimeError("Original seed lock changed during feature resolution")
        receipt["wrapper_3d_feature_union"] = features
        receipt["wrapper_parry2d_features"] = parry2d
        native_output = output / "native-source"; native_output.mkdir()
        sources, derivations = prepare_sources(work, native_output, cache, args.mode, cooperative_bvh_join=args.cooperative_bvh_join)
        if args.empty_contact_recycle:
            from native_contact_recycle_005 import apply_empty_contact_recycle
            for dimension in ("2d", "3d"):
                derivations.append(apply_empty_contact_recycle(sources["rapier" + dimension], native_output, dimension))
        if args.relative_rotation:
            if args.mode != "capsule-bvh": raise ValueError("Rotational experiment requires exact capsule-BVH predecessor")
            from native_rotation_005 import apply_rotating_relative_sweep
            derivations.append(apply_rotating_relative_sweep(sources["rapier3d"], native_output))
        if args.gap_continuation:
            from native_gap_continuation_005 import apply_gap_continuation
            derivations.append(apply_gap_continuation(sources["rapier3d"], native_output, "3d"))
        if args.capsule_support:
            from native_capsule_support_005 import apply_capsule_speculative_support, apply_capsule_feature_refresh
            derivations.extend([apply_capsule_speculative_support(sources["parry3d"], native_output),
                apply_capsule_feature_refresh(sources["rapier3d"], native_output)])
        receipt["native_derivations"] = derivations
        from native_collision_inventory_005 import begin_inventory, finish_inventory
        source_inventory = begin_inventory(sources, output, receipt)
        project = work / "probe"; (project / "src").mkdir(parents=True)
        instruments = [("historical_momentum", "native_momentum_probe.rs", "momentum.rs"),
            ("collision_3d", "native_collision_005.rs", "collision.rs"),
            ("index_2d", "native_collision_index_005_2d.rs", "index2d.rs")]
        if args.capsule_support:
            instruments.append(("capsule_support_3d", "native_capsule_support_oracle_005.rs", "capsule_support.rs"))
        if sha256(ROOT / "tools/physical/native_momentum_probe.rs") != PROBE_SOURCE_SHA256:
            raise RuntimeError("Original synchronized native instrument bytes changed")
        receipt["instruments"] = []
        manifest = '[package]\nname="entropy-collision005-native"\nversion="0.0.1"\nedition="2024"\nrust-version="1.94"\npublish=false\n[dependencies]\n'
        for name, entry in features.items():
            spec = "path=" + json.dumps(str(sources[name])) if name in sources else "version=" + json.dumps("=" + entry["version"])
            manifest += name + "={" + spec + ",default-features=false,features=" + json.dumps(entry["features"]) + "}\n"
        manifest += "parry2d={version=\"=0.31.1\",default-features=false,features=" + json.dumps(parry2d["features"]) + "}\n"
        manifest += "\n[profile.dev]\nopt-level=1\ndebug=0\n"
        if "parry3d" in sources:
            manifest += "\n[patch.crates-io]\nparry3d={path=" + json.dumps(str(sources["parry3d"])) + "}\n"
        for kind, filename, compiled in instruments:
            source = ROOT / "tools/physical" / filename
            shutil.copy2(source, project / "src" / compiled); shutil.copy2(source, output / filename)
            receipt["instruments"].append({"instrument": kind, "source": filename, "sha256": sha256(source)})
            manifest += "\n[[bin]]\nname=" + json.dumps(kind) + "\npath=" + json.dumps("src/" + compiled) + "\n"
        fragment = ROOT / "addons/rapier/experiments/collision-005/swept_bounds_index.rs.inc"
        shutil.copy2(fragment, project / "src" / fragment.name); shutil.copy2(fragment, output / fragment.name)
        (project / "Cargo.toml").write_text(manifest, encoding="utf-8")
        (project / "Cargo.lock").write_bytes(original_lock)
        data = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--offline", "--format-version=1"],
            project, output, "resolved-features", receipt))
        if resolved_features(data) != features or feature_package(data, "parry2d", "0.31.1") != parry2d:
            raise RuntimeError("Combined instrument altered the wrapper's native feature unions")
        pinned = registry_rows(tomllib.loads(original_lock.decode()))
        used = registry_rows(tomllib.loads((project / "Cargo.lock").read_text()))
        if not used or any(pinned.get(key) != value for key, value in used.items()):
            raise RuntimeError("Native instruments introduced an unpinned dependency")
        receipt["registry_archives"] = []
        for package in data["packages"]:
            if not (package.get("source") or "").startswith("registry+"): continue
            key = (package["name"], package["version"], package["source"])
            extracted = Path(package["manifest_path"]).parent
            archive = extracted.parents[2] / "cache" / extracted.parent.name / (package["name"] + "-" + package["version"] + ".crate")
            if sha256(archive) != used[key]: raise RuntimeError("Registry archive checksum mismatch: " + package["name"])
            receipt["registry_archives"].append({"name": package["name"], "version": package["version"],
                "sha256": used[key], "bytes": archive.stat().st_size})
        for name in ("Cargo.toml", "Cargo.lock"): shutil.copy2(project / name, output / ("probe-" + name))
        os.environ.update(CARGO_TARGET_DIR=str(target), CARGO_PROFILE_DEV_OPT_LEVEL="1", CARGO_PROFILE_DEV_DEBUG="0", CARGO_INCREMENTAL="0")
        command(["cargo", "+" + RUST_TOOLCHAIN, "build", "--offline", "--locked", "-j", str(args.jobs)],
            project, output, "build", receipt)
        finish_inventory(sources, source_inventory, receipt)
        binary_dir = output / "binaries"; binary_dir.mkdir()
        for kind, _, _ in instruments:
            filename = kind + (".exe" if os.name == "nt" else "")
            binary = binary_dir / filename; shutil.copy2(target / "debug" / filename, binary)
            receipt["executables"].append({"instrument": kind, "path": "binaries/" + filename,
                "sha256": sha256(binary), "bytes": binary.stat().st_size})
        receipt["status"] = "BUILT_NOT_PHYSICS_QUALIFIED"
        receipt["build_elapsed_s"] = time.monotonic() - started
        write_json(build_receipt, receipt)
        return run_instruments(output, build_receipt)
    except Exception as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        receipt["status"] = "INCOMPLETE"
        (output / "exception.txt").write_text(traceback.format_exc(), encoding="utf-8")
        print(traceback.format_exc(), flush=True)
        return 2
    finally:
        receipt["elapsed_s"] = time.monotonic() - started
        # A complete build receipt is immutable once any raw execution binds it.
        if not build_receipt.exists() or receipt["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
            write_json(build_receipt, receipt)


def compare(args):
    reference, candidate = args.reference.resolve(), args.candidate.resolve()
    builds = [json.loads((path / "native-collision-build.json").read_text()) for path in (reference, candidate)]
    results = [json.loads((path / "native-collision-observations.json").read_text()) for path in (reference, candidate)]
    for field in ("wrapper_commit", "wrapper_3d_feature_union", "wrapper_parry2d_features", "profile"):
        if builds[0][field] != builds[1][field]:
            raise RuntimeError("Native comparison setup differs: " + field)
    original_kinds = {"historical_momentum", "collision_3d", "index_2d"}
    original_instruments = [{r["instrument"]:r for r in b["instruments"] if r["instrument"] in original_kinds} for b in builds]
    if any(set(rows) != original_kinds for rows in original_instruments) or original_instruments[0] != original_instruments[1]:
        raise RuntimeError("Original native comparison instrument source identities differ")
    for path, result in zip((reference, candidate), results):
        if result["status"] not in ("COMPLETE_ADVERSE", "COMPLETE_BOUNDED_PASS"):
            raise RuntimeError("Cannot compare incomplete native instruments")
        for name in ("historical_momentum", "collision_3d", "index_2d"):
            row = result[name]
            if sha256(path / row["run"]["log"]) != row["raw_sha256"]:
                raise RuntimeError("Raw native evidence changed")
            if sha256(path / "native-collision-build.json") != row["build_receipt_sha256"]:
                raise RuntimeError("Native build receipt changed")
    a, b = [parse_momentum(path / "native-momentum.log") for path in (reference, candidate)]
    selected = [key for key in a if a[key]["profile"] == "capsule" and a[key]["collisions"]]
    def geometry(path):
        lines = (path / "native-geometry-discovery.log").read_text().splitlines()
        return next(json.loads(line.split(" ", 1)[1]) for line in lines if line.startswith("ES_NATIVE_COLLISION005 "))
    ga, gb = geometry(reference), geometry(candidate)
    report = {"schema_version": 1, "disposition": "EXPERIMENTAL_DRAFT_HOLD",
        "reference_mode": builds[0]["mode"], "candidate_mode": builds[1]["mode"],
        "reference_build_sha256": sha256(reference / "native-collision-build.json"),
        "candidate_build_sha256": sha256(candidate / "native-collision-build.json"),
        "unaffected_trajectories_equal": {key: a[key]["trajectory"] == b[key]["trajectory"] for key in a if key not in selected},
        "all_20_native_scenarios_equal": a == b,
        "nonparallel_geometry_128_equal": ga["nonparallel_reference_geometry"] == gb["nonparallel_reference_geometry"],
        "scope_512_steps_equal": ga["native_scope_traces"] == gb["native_scope_traces"],
        "capsules": [{"reference": capsule_summary(a[key]), "candidate": capsule_summary(b[key])} for key in selected],
        "historical_failures": [r["historical_momentum"]["failures"] for r in results],
        "discovery_equivalence_required": args.require_discovery_equivalence,
        "additional_instruments": [[r for r in build["instruments"] if r["instrument"] not in original_kinds] for build in builds],
        "scope": "exact serialized native trajectory and contact-impulse comparisons; timing fields are excluded"}
    passed = all(report["unaffected_trajectories_equal"].values()) and report["nonparallel_geometry_128_equal"]
    passed &= all(row["candidate"]["passes_original_sampled_overlap_bound"] for row in report["capsules"])
    if args.require_discovery_equivalence:
        passed &= report["all_20_native_scenarios_equal"] and report["scope_512_steps_equal"]
    report["status"] = "BOUNDED_COMPARISON_PASS" if passed else "COMPARISON_ADVERSE"
    write_json(args.output, report)
    print(json.dumps({"status": report["status"], "all_20_native_scenarios_equal": report["all_20_native_scenarios_equal"],
        "nonparallel_geometry_128_equal": report["nonparallel_geometry_128_equal"], "scope_512_steps_equal": report["scope_512_steps_equal"]}))
    return 0 if passed else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    build = sub.add_parser("build-run")
    build.add_argument("--mode", choices=MODES, required=True)
    for name in ("work", "output", "cache", "target"): build.add_argument("--" + name, type=Path, required=True)
    build.add_argument("--seed-root", type=Path, help="Recovered exact wrapper Cargo.toml/Cargo.lock directory")
    build.add_argument("--jobs", type=int, default=2)
    build.add_argument("--cooperative-bvh-join", action="store_true")
    build.add_argument("--empty-contact-recycle", action="store_true")
    build.add_argument("--relative-rotation", action="store_true")
    build.add_argument("--gap-continuation", action="store_true")
    build.add_argument("--capsule-support", action="store_true")
    comparison = sub.add_parser("compare")
    for name in ("reference", "candidate", "output"): comparison.add_argument("--" + name, type=Path, required=True)
    comparison.add_argument("--require-discovery-equivalence", action="store_true")
    args = parser.parse_args()
    return build_run(args) if args.command == "build-run" else compare(args)


if __name__ == "__main__":
    raise SystemExit(main())
