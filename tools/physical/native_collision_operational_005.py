"""Build matched ordinary-speed capsule and Wren native causal experiments.

The exact original synchronized native World and conservation helpers are an
unaltered prefix of a generated Rust module. The additional instrument only
sets initial conditions and observes completed native steps; it never repairs
positions or replaces post-impact velocities. All native source alternatives
are opt-in disposable copies with full derivations and original wrapper locks.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import time
import tomllib
import traceback

from install_dependencies import acquire, sha256
from native_ccd_experiment import RUST_TOOLCHAIN, WRAPPER_COMMIT, extract_crate
from native_collision_build_005 import MODES, PARRY3D, prepare_sources
from native_collision_probe_005 import acquire_seed, command, outside_source, write_json
from native_collision_derivation_005 import DERIVATIONS, apply_derivation
from native_momentum_probe import (PROBE_SOURCE_SHA256, SEED_BLOBS, fetch_seed,
                                   metadata, registry_rows, resolved_features)
from run_lab import ROOT, run_logged, source_identity


def build_run(args):
    work, output, target, cache = (getattr(args, name).resolve() for name in ("work", "output", "target", "cache"))
    for path in (work, output, target): outside_source(path)
    for path in (work, output):
        if path.exists() and any(path.iterdir()): raise ValueError("Choose empty immutable work/output directories")
        path.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "mission": "ES-PHYSICAL-BACKEND-RENAISSANCE-005",
        "source": source_identity(ROOT), "mode": args.mode, "wrapper_commit": WRAPPER_COMMIT,
        "status": "BUILDING", "disposition": "EXPERIMENTAL_DRAFT_HOLD", "host": platform.platform(),
        "selected_backend_changed": False, "owner_hardware_qualified": False,
        "cooperative_bvh_join": True, "profile": "dev opt-level=1 debug=0 incremental=false",
        "contact_mechanism": args.contact_mechanism, "diagnostic_disable_all_contact_recycling": args.disable_contact_recycling,
        "cohort": args.cohort,
        "relative_rotation": args.relative_rotation,
        "gap_continuation": args.gap_continuation,
        "capsule_support": args.capsule_support,
        "experimental_derivation": args.experimental_derivation,
        "ccd_momentum_transport": args.ccd_momentum_transport,
        "operational_probe_workers": 1, "worker_scope": "geometry causality only; two-worker application gates are separate"}
    build = output / "operational-build.json"
    started = time.monotonic()
    try:
        binding = None
        if args.experimental_derivation != "none" and not args.native_candidate:
            raise ValueError("Explicit collision derivation requires an authenticated native baseline")
        if args.ccd_momentum_transport and not args.native_candidate:
            raise ValueError("CCD spin transport experiment requires an authenticated native baseline")
        if args.native_candidate or args.native_source_work:
            if not args.native_candidate or not args.native_source_work:
                raise ValueError("Exact-source qualification requires both native candidate and source work")
            if args.relative_rotation or args.gap_continuation or args.capsule_support or args.contact_mechanism != "control":
                raise ValueError("Exact-source qualification cannot reapply selector patches")
            from native_momentum_binding_005 import authenticate_binding, overlay_bound_crate, source_rows
            binding = authenticate_binding(args.native_candidate, args.native_source_work)
            if args.mode != binding["build"]["mode"]:
                raise ValueError("Declared mode differs from the bound native candidate")
            receipt["native_source_binding"] = binding["receipt"]
            receipt["cooperative_bvh_join"] = binding["build"]["native_scheduling_changed"]
            receipt["momentum_mode"] = binding["build"]["momentum_mode"]
            receipt["selector_scope"] = "All native behavior comes from the authenticated four-library source inventory"
        receipt["rustc"] = command(["rustc", "+" + RUST_TOOLCHAIN, "-vV"], work, output, "rustc", receipt)
        receipt["cargo"] = command(["cargo", "+" + RUST_TOOLCHAIN, "-vV"], work, output, "cargo", receipt)
        seed = work / "seed"; (seed / "src").mkdir(parents=True)
        receipt["seed"] = [acquire_seed(name, seed / name, args.seed_root) for name in SEED_BLOBS]
        (seed / "src/lib.rs").write_text("// Authenticated original wrapper lock metadata only.\n")
        for name in SEED_BLOBS: shutil.copy2(seed / name, output / ("wrapper-original-" + name))
        original_lock = (seed / "Cargo.lock").read_bytes()
        command(["cargo", "+" + RUST_TOOLCHAIN, "fetch", "--locked",
            *(["--offline"] if args.seed_root else [])], seed, output, "seed-fetch", receipt)
        data = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline", "--format-version=1",
            "--features", "serde-serialize,parallel,single-dim3,api-custom"], seed, output, "wrapper-features", receipt))
        features = resolved_features(data); receipt["wrapper_3d_feature_union"] = features
        if (seed / "Cargo.lock").read_bytes() != original_lock: raise RuntimeError("Original wrapper lock changed")
        native = output / "native-source"; native.mkdir()
        sources, receipt["native_derivations"] = prepare_sources(work, native, cache,
            "stock-rebuild" if binding else args.mode, cooperative_bvh_join=binding is None)
        if binding:
            if "parry3d" in binding["roots"]:
                archive, acquired = acquire({"name":"parry3d-0.31.1.crate", "sha256":PARRY3D,
                    "url":"https://static.crates.io/crates/parry3d/parry3d-0.31.1.crate"},cache/"native-crates")
                sources["parry3d"] = work / "sources/parry3d"
                extract_crate(archive, sources["parry3d"], "parry3d-0.31.1")
                shutil.copy2(archive,native/archive.name)
                receipt["native_derivations"].append({"crate":"parry3d", "archive":acquired, "patches":[]})
            for name, root in sources.items():
                overlay_bound_crate(binding, name, root)
                shutil.copy2(root / "Cargo.toml", native / (name + "-source-Cargo.toml"))
            if args.experimental_derivation != "none":
                receipt["baseline_native_source_binding"] = receipt.pop("native_source_binding")
                receipt["selector_scope"] = "Explicit standalone derived source; the input four native libraries are baseline evidence only"
                receipt["experimental_collision_derivation"] = apply_derivation(sources, native, args.experimental_derivation)
                receipt["relative_rotation"] = "rotation" in args.experimental_derivation
                receipt["capsule_support"] = args.experimental_derivation.startswith("empty-capsule")
                receipt["contact_mechanism"] = "empty-recycle" if receipt["capsule_support"] else "control"
            if args.ccd_momentum_transport:
                if "native_source_binding" in receipt:
                    receipt["baseline_native_source_binding"] = receipt.pop("native_source_binding")
                donor = ROOT / "tools/physical/native_ccd_momentum_005.py"
                if sha256(donor) != "8a137e66606f012c8370a2236cc93171036c8b48bf0f48e784f6a85aa804bf9f":
                    raise RuntimeError("Published independently qualified CCD spin donor changed")
                from native_ccd_momentum_005 import apply_ccd_momentum_transport
                receipt["ccd_spin_transport_derivation"] = apply_ccd_momentum_transport(sources["rapier3d"],native)
                receipt["ccd_spin_transport_donor_commit"] = "d52c057d542b1ec92da293e3707c9649973f94bb"
                receipt["selector_scope"] = "Explicit standalone native derivative, CCD spin donor applied after frozen collision patches; input four libraries remain unchanged"
        if args.relative_rotation:
            if args.mode != "capsule-bvh": raise ValueError("Rotational experiment requires exact capsule-BVH predecessor")
            from native_rotation_005 import apply_rotating_relative_sweep
            receipt["rotational_derivation"] = apply_rotating_relative_sweep(sources["rapier3d"], native)
        if args.gap_continuation:
            from native_gap_continuation_005 import apply_gap_continuation
            receipt["gap_continuation_derivation"] = apply_gap_continuation(sources["rapier3d"], native, "3d")
        if args.contact_mechanism == "empty-recycle":
            from native_contact_recycle_005 import apply_empty_contact_recycle
            receipt["contact_mechanism_derivation"] = apply_empty_contact_recycle(sources["rapier3d"], native, "3d")
        if args.capsule_support:
            from native_capsule_support_005 import apply_capsule_speculative_support, apply_capsule_feature_refresh
            receipt["capsule_support_derivation"] = [apply_capsule_speculative_support(sources["parry3d"], native),
                apply_capsule_feature_refresh(sources["rapier3d"], native)]
        from native_collision_inventory_005 import begin_inventory, finish_inventory
        source_inventory = begin_inventory(sources, output, receipt)
        project = work / "probe"; (project / "src").mkdir(parents=True)
        historical = ROOT / "tools/physical/native_momentum_probe.rs"
        fragment = ROOT / "tools/physical/native_collision_operational_005.rs"
        if sha256(historical) != PROBE_SOURCE_SHA256: raise RuntimeError("Historical native module changed")
        combined = historical.read_bytes() + b"\n" + fragment.read_bytes()
        runtime_extra = ROOT / "tools/physical/native_capsule_support_runtime_005.rs"
        combined += b"\n" + runtime_extra.read_bytes()
        normal_observer = None
        continuation_observer = None
        interval_observer = None
        geometry_axis_observer = None
        if args.cohort != "support" and "normal" in args.experimental_derivation:
            normal_observer = ROOT / "tools/physical/native_contact_normal_observer_005.rs"
            observed = normal_observer.read_bytes()
            if "continuation" in args.experimental_derivation:
                continuation_observer = ROOT / "tools/physical/native_safe_continuation_observer_005.rs"
                combined += b"\n" + continuation_observer.read_bytes()
                marker = b"    let counts = NarrowPhase::entropy_normal_refresh_counts();"
                if observed.count(marker) != 1:
                    raise RuntimeError("Unexpected normal-count observer injection point")
                observed = observed.replace(marker, b"    emit_safe_continuation_counts();\n" + marker)
            if "continuation-v4" in args.experimental_derivation or "continuation-v5" in args.experimental_derivation:
                interval_observer = ROOT / "tools/physical/native_interval_admission_observer_005.rs"
                combined += b"\n" + interval_observer.read_bytes()
                marker = b"    let counts = NarrowPhase::entropy_normal_refresh_counts();"
                observed = observed.replace(marker, b"    emit_interval_admission_counts();\n" + marker)
            if "continuation-v5" in args.experimental_derivation:
                geometry_axis_observer=ROOT / "tools/physical/native_geometry_axes_observer_005.rs"
                combined += b"\n" + geometry_axis_observer.read_bytes()
                observed=observed.replace(marker,b"    emit_geometry_axis_counts();\n"+marker)
            combined += b"\n" + observed
        from native_collision_frame_probe_005 import frame_probe_source
        frame_extra = frame_probe_source(fragment)
        combined += b"\n" + frame_extra
        from native_collision_progress_probe_005 import progress_probe_source
        progress_extra = progress_probe_source(fragment)
        combined += b"\n" + progress_extra
        (project / "src/combined.rs").write_bytes(combined)
        entry = "capsule_support_runtime_main" if args.cohort == "support" else "operational_main"
        if normal_observer is not None:
            entry = "normal_refresh_observed_main"
        (project / "src/main.rs").write_text('#![recursion_limit="512"]\n#[path="combined.rs"]\n#[allow(dead_code)]\nmod probe;\nfn main(){match std::env::var("ES_COLLISION_EXTRA_ENTRY").as_deref(){Ok("support")=>probe::capsule_support_runtime_main(),Ok("frame")=>probe::collision_frame_main(),Ok("progress")=>probe::collision_progress_main(),_=>probe::' + entry + '()}}\n')
        for source in (historical, fragment): shutil.copy2(source, output / source.name)
        receipt["instruments"] = {"historical_sha256": sha256(historical), "additional_sha256": sha256(fragment),
            "combined_sha256": sha256(project / "src/combined.rs"), "historical_prefix_unmodified": combined.startswith(historical.read_bytes())}
        (output / "additional-progress-probe.rs").write_bytes(progress_extra)
        receipt["instruments"]["additional_progress_probe_sha256"] = sha256(output / "additional-progress-probe.rs")
        if runtime_extra is not None:
            shutil.copy2(runtime_extra, output / runtime_extra.name)
            receipt["instruments"]["support_runtime_sha256"] = sha256(runtime_extra)
        if normal_observer is not None:
            shutil.copy2(normal_observer, output / normal_observer.name)
            receipt["instruments"]["normal_refresh_observer_sha256"] = sha256(normal_observer)
        if continuation_observer is not None:
            shutil.copy2(continuation_observer, output / continuation_observer.name)
            receipt["instruments"]["safe_continuation_observer_sha256"] = sha256(continuation_observer)
        if interval_observer is not None:
            shutil.copy2(interval_observer, output / interval_observer.name)
            receipt["instruments"]["interval_admission_observer_sha256"] = sha256(interval_observer)
        (output / "generated-frame-probe.rs").write_bytes(frame_extra)
        receipt["instruments"]["additional_frame_probe_sha256"] = sha256(output / "generated-frame-probe.rs")
        if geometry_axis_observer is not None:
            shutil.copy2(geometry_axis_observer,output / geometry_axis_observer.name)
            receipt["instruments"]["geometry_axis_observer_sha256"]=sha256(geometry_axis_observer)
        manifest = '[package]\nname="entropy-operational005-native"\nversion="0.0.1"\nedition="2024"\nrust-version="1.94"\npublish=false\n[dependencies]\n'
        for name, spec in features.items():
            selection = "path=" + json.dumps(str(sources[name])) if name in sources else "version=" + json.dumps("=" + spec["version"])
            manifest += name + "={" + selection + ",default-features=false,features=" + json.dumps(spec["features"]) + "}\n"
        manifest += "\n[profile.dev]\nopt-level=1\ndebug=0\n"
        if "parry3d" in sources: manifest += "\n[patch.crates-io]\nparry3d={path=" + json.dumps(str(sources["parry3d"])) + "}\n"
        (project / "Cargo.toml").write_text(manifest); (project / "Cargo.lock").write_bytes(original_lock)
        data = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--offline", "--format-version=1"],
            project, output, "resolved-features", receipt))
        if resolved_features(data) != features: raise RuntimeError("Operational instrument altered native feature union")
        pinned = registry_rows(tomllib.loads(original_lock.decode()))
        used = registry_rows(tomllib.loads((project / "Cargo.lock").read_text()))
        if not used or any(pinned.get(key) != value for key, value in used.items()): raise RuntimeError("Unpinned registry dependency")
        receipt["registry_archives"] = []
        for package in data["packages"]:
            if not (package.get("source") or "").startswith("registry+"): continue
            key = (package["name"], package["version"], package["source"])
            extracted = Path(package["manifest_path"]).parent
            archive = extracted.parents[2] / "cache" / extracted.parent.name / (package["name"] + "-" + package["version"] + ".crate")
            if sha256(archive) != used[key]: raise RuntimeError("Registry archive changed")
            receipt["registry_archives"].append({"name": package["name"], "version": package["version"], "sha256": used[key]})
        for name in ("Cargo.toml", "Cargo.lock"): shutil.copy2(project / name, output / ("probe-" + name))
        os.environ.update(CARGO_TARGET_DIR=str(target), CARGO_INCREMENTAL="0", CARGO_PROFILE_DEV_OPT_LEVEL="1", CARGO_PROFILE_DEV_DEBUG="0")
        command(["cargo", "+" + RUST_TOOLCHAIN, "build", "--offline", "--locked", "-j", str(args.jobs)],
            project, output, "build", receipt)
        finish_inventory(sources, source_inventory, receipt)
        if binding:
            if args.experimental_derivation == "none" and not args.ccd_momentum_transport:
                for name, root in sources.items():
                    if source_rows(root) != binding["inventory"][name]:
                        raise RuntimeError("Native source changed during exact-source operational build: " + name)
                receipt["native_source_binding"]["verified_after_operational_build"] = True
            else:
                authenticate_binding(args.native_candidate, args.native_source_work)
                receipt["baseline_native_source_binding"]["input_libraries_and_source_reauthenticated_after_derived_build"] = True
        name = "entropy-operational005-native" + (".exe" if os.name == "nt" else "")
        binary = output / name; shutil.copy2(target / "debug" / name, binary)
        receipt["binary"] = {"path": binary.name, "sha256": sha256(binary), "bytes": binary.stat().st_size}
        receipt["status"] = "BUILT_NOT_PHYSICS_QUALIFIED"; receipt["build_elapsed_s"] = time.monotonic() - started
        write_json(build, receipt)
        os.environ["ES_OPERATIONAL_RECYCLING"] = "disabled" if args.disable_contact_recycling else "selected-default"
        os.environ["ES_OPERATIONAL_COHORT"] = args.cohort
        row = run_logged([str(binary)], output / "raw.log", timeout=240, cwd=output)
        if row["timed_out"] or row["returncode"] not in (0, 1): raise RuntimeError("Native operational simulation did not complete")
        prefix = "ES_NATIVE_OPERATIONAL005 "
        scenarios = [json.loads(line[len(prefix):]) for line in (output / "raw.log").read_text().splitlines() if line.startswith(prefix)]
        expected_count = {"phase":216,"operational":198,"support":144}[args.cohort]
        if len(scenarios) != expected_count or len({s["case"] for s in scenarios}) != expected_count: raise RuntimeError("Missing or duplicate scenarios for declared cohort")
        if any(len(s["trajectory"]) != s["physics_hz"] + 1 or len(s["checks"]) != 5 for s in scenarios): raise RuntimeError("Incomplete native trajectory/checks")
        failures = sum(sum(not p for p in s["checks"].values()) for s in scenarios)
        if (failures == 0) != (row["returncode"] == 0): raise RuntimeError("Check ledger and process exit disagree")
        by_name = {s["case"]: s for s in scenarios}
        incoming_controls = []
        for scenario in scenarios:
            if scenario["masked"]: continue
            name, hz = scenario["case"].rsplit("_", 1)
            control = by_name[name + "_masked_" + hz]
            measured = [b["velocity"] for b in control["trajectory"][1]["bodies"]]
            velocity_errors = [sum((x-y)**2 for x, y in zip(request, actual))**0.5 for request, actual in zip(scenario["requested_velocity"], measured)]
            incoming_controls.append({"case": scenario["case"], "matched_masked_control": control["case"],
                "requested": scenario["requested_velocity"], "measured_after_first_completed_native_step": measured,
                "errors_m_s": velocity_errors, "pass": max(velocity_errors) < 1.0e-6})
        incoming_failures = sum(not c["pass"] for c in incoming_controls)
        report = {"schema_version": 1, "status": "COMPLETE_ADVERSE" if failures or incoming_failures else "COMPLETE_BOUNDED_PASS",
            "mode": args.mode, "build_receipt_sha256": sha256(build), "raw_sha256": sha256(output / "raw.log"),
            "checks": sum(len(s["checks"]) for s in scenarios), "failures": failures, "scenario_count": len(scenarios), "run": row,
            "incoming_control_checks": incoming_controls, "incoming_control_failures": incoming_failures,
            "contact_mechanism": receipt["contact_mechanism"], "diagnostic_disable_all_contact_recycling": args.disable_contact_recycling,
            "cohort": args.cohort,
            "relative_rotation": receipt["relative_rotation"],
            "gap_continuation": args.gap_continuation,
            "capsule_support": receipt["capsule_support"],
            "experimental_derivation": args.experimental_derivation,
            "ccd_momentum_transport": args.ccd_momentum_transport,
            "scenarios": [{k: v for k, v in s.items() if k not in ("trajectory", "first_contact_incoming_witness")} for s in scenarios]}
        if normal_observer is not None:
            prefix = "ES_NATIVE_NORMAL_REFRESH005 "
            counts = [json.loads(line[len(prefix):]) for line in (output / "raw.log").read_text().splitlines() if line.startswith(prefix)]
            if len(counts) != 1:
                raise RuntimeError("Missing or duplicate native normal-cache observations")
            report["normal_cache_observations"] = counts[0]
        if continuation_observer is not None:
            prefix = "ES_NATIVE_SAFE_CONTINUATION005 "
            counts = [json.loads(line[len(prefix):]) for line in (output / "raw.log").read_text().splitlines() if line.startswith(prefix)]
            if len(counts) != 1:
                raise RuntimeError("Missing or duplicate finite continuation observations")
            report["safe_continuation_observations"] = counts[0]
        if interval_observer is not None:
            prefix = "ES_NATIVE_INTERVAL_ADMISSION005 "
            counts = [json.loads(line[len(prefix):]) for line in (output / "raw.log").read_text().splitlines() if line.startswith(prefix)]
            if len(counts) != 1: raise RuntimeError("Missing or duplicate interval-admission observations")
            report["interval_admission_observations"] = counts[0]
        if geometry_axis_observer is not None:
            tag="ES_NATIVE_GEOMETRY_AXES005 "
            values=[json.loads(line[len(tag):]) for line in (output / "raw.log").read_text().splitlines() if line.startswith(tag)]
            if len(values)!=1:raise RuntimeError("Missing or duplicate geometry-axis observations")
            report["geometry_axis_observations"]=values[0]
        write_json(output / "operational-observations.json", report)
        print(json.dumps({k: report[k] for k in ("status", "mode", "checks", "failures", "scenario_count")}), flush=True)
        return int(failures > 0 or incoming_failures > 0)
    except Exception as error:
        (output / "exception.txt").write_text(traceback.format_exc())
        if receipt["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
            receipt["status"] = "INCOMPLETE"; receipt["failure"] = str(error); write_json(build, receipt)
        write_json(output / "operational-observations.json", {"status": "INCOMPLETE", "error": str(error)})
        print(traceback.format_exc(), flush=True); return 2


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=MODES, required=True)
    parser.add_argument("--contact-mechanism", choices=("control", "empty-recycle"), default="control")
    parser.add_argument("--cohort", choices=("operational", "phase", "support"), default="operational")
    parser.add_argument("--relative-rotation", action="store_true", help="Separate actual-Sweep rotational admission experiment")
    parser.add_argument("--gap-continuation", action="store_true", help="Query-only shell continuation after an earlier CCD substep")
    parser.add_argument("--capsule-support", action="store_true", help="Geometrically certified speculative capsule support plus incomplete-feature refresh; requires empty-recycle")
    parser.add_argument("--disable-contact-recycling", action="store_true", help="Separate diagnostic parameter control; never selected implicitly")
    for name in ("work", "output", "target", "cache"): parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--seed-root", type=Path, help="Recovered exact wrapper Cargo.toml/Cargo.lock directory")
    parser.add_argument("--native-candidate", type=Path, help="Authenticate and replay the actual completed four-library candidate source")
    parser.add_argument("--native-source-work", type=Path, help="Actual source work root named by the candidate's before/after inventory")
    parser.add_argument("--experimental-derivation", choices=DERIVATIONS, default="none",
        help="Explicit independently inventoried standalone derivative of the authenticated native source; never claims the original libraries contain it")
    parser.add_argument("--ccd-momentum-transport", action="store_true", help="Explicit independently qualified donor d52c057: retained per-body spin across internal CCD pose truncation")
    parser.add_argument("--jobs", type=int, default=2)
    return build_run(parser.parse_args())


if __name__ == "__main__": raise SystemExit(main())
