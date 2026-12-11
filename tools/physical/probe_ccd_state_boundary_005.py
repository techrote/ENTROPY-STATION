#!/usr/bin/env python3
"""Observe retained per-body state at CCD pose truncation; optional causal fork.

Source-derived native experiment only. The original120 oracle, all thresholds,
gyro-disabled control, collision candidate discovery and sweep fractions remain
unchanged. No original four-library/application qualification is claimed.
"""
from __future__ import annotations

import argparse
import difflib
import json
import os
from pathlib import Path
import shutil
import subprocess
import traceback

from native_candidate import digest, read_json
from native_momentum_005 import outside_checkout, probe, resolved_features, write_json
from native_momentum_binding_005 import canonical_rows, source_rows
from native_momentum_probe import PROBE_SOURCE_SHA256, RUST_TOOLCHAIN


OBSERVE_BEFORE = r'''
                let clamped_pose = sweep.transform_at(result.fraction);
                #[cfg(feature = "dim3")]
                let boundary_observation = {
                    use crate::dynamics::rigid_body::{angular_inertia_f64, angular_vector_f64};
                    let principal = rb.mprops.local_mprops.principal_inertia();
                    let frame = rb.mprops.local_mprops.principal_inertia_local_frame;
                    let angular = angular_vector_f64(rb.vels.angvel);
                    let before_spin = angular_inertia_f64(rb.pos.next_position.rotation * frame, principal) * angular;
                    let after_unchanged_spin = angular_inertia_f64(clamped_pose.rotation * frame, principal) * angular;
                    let before_center = rb.pos.next_position * rb.mprops.local_mprops.local_com;
                    let after_center = clamped_pose * rb.mprops.local_mprops.local_com;
                    let cached = rb.angular_momentum;
                    let angular_valid = cached.is_some_and(|s| s.rotation == rb.pos.next_position.rotation
                        && s.angular == rb.vels.angvel && s.principal == principal && s.frame == frame);
                    let linear_valid = rb.translation_state.is_some_and(|s|
                        s.expected_pose == rb.pos.next_position && s.velocity == rb.vels.linvel
                        && s.mass == rb.mass() && s.local_com == rb.mprops.local_mprops.local_com);
                    (before_spin, after_unchanged_spin, before_center, after_center,
                     angular_valid, linear_valid, cached, rb.vels.angvel)
                };
'''

TRANSPORT_ANGULAR = r'''
                #[cfg(feature = "dim3")]
                if let Some(mut state) = rb.angular_momentum {
                    // This is an internal post-solve pose truncation, not an
                    // authored pose change. Preserve the same body's retained
                    // world spin momentum at the newly published inertia frame.
                    // No pair residual, world-origin adjustment or new impulse.
                    if rb.is_dynamic() && rb.forces.gyroscopic_forces_enabled
                        && rb.is_rotation_locked() == [false; 3]
                        && state.principal.min_element() > 0.0
                        && clamped_pose.rotation != state.rotation
                        && state.rotation == rb.pos.next_position.rotation
                        && state.angular == rb.vels.angvel
                        && state.principal == rb.mprops.local_mprops.principal_inertia()
                        && state.frame == rb.mprops.local_mprops.principal_inertia_local_frame
                    {
                        use crate::dynamics::rigid_body::{angular_inertia_f64, angular_vector_real};
                        let inertia = angular_inertia_f64(clamped_pose.rotation * state.frame, state.principal);
                        if let Some(inverse) = inertia.try_inverse() {
                            rb.vels.angvel = angular_vector_real(inverse * state.world);
                            state.angular = rb.vels.angvel;
                            state.rotation = clamped_pose.rotation;
                            rb.angular_momentum = Some(state);
                        }
                    }
                }
'''

OBSERVE_AFTER = r'''
                #[cfg(all(feature = "dim3", feature = "std"))]
                {
                    use crate::dynamics::rigid_body::{angular_inertia_f64, angular_vector_f64};
                    let (before, unchanged, old_center, new_center, valid, linear_valid, cached, old_omega) = boundary_observation;
                    let principal = rb.mprops.local_mprops.principal_inertia();
                    let frame = rb.mprops.local_mprops.principal_inertia_local_frame;
                    let actual = angular_inertia_f64(clamped_pose.rotation * frame, principal)
                        * angular_vector_f64(rb.vels.angvel);
                    let retained = cached.map(|s| std::format!("{:?}", [s.world.x, s.world.y, s.world.z]))
                        .unwrap_or_else(|| "null".into());
                    let momentum = angular_vector_f64(rb.vels.linvel) * rb.mass() as f64;
                    std::eprintln!("ES005_CCD_BOUNDARY {{\"fraction\":{},\"before_spin\":{:?},\"unchanged_spin_at_clamped_frame\":{:?},\"actual_spin_after\":{:?},\"retained_spin\":{},\"old_center\":{:?},\"clamped_center\":{:?},\"linear_momentum\":{:?},\"angular_cache_valid_before\":{},\"linear_cache_valid_before\":{},\"omega_before\":{:?},\"omega_after\":{:?}}}",
                        result.fraction,
                        [before.x,before.y,before.z], [unchanged.x,unchanged.y,unchanged.z],
                        [actual.x,actual.y,actual.z], retained,
                        [old_center.x,old_center.y,old_center.z], [new_center.x,new_center.y,new_center.z],
                        [momentum.x,momentum.y,momentum.z], valid, linear_valid,
                        [old_omega.x,old_omega.y,old_omega.z],
                        [rb.vels.angvel.x,rb.vels.angvel.y,rb.vels.angvel.z]);
                }
                rb.pos.next_position = clamped_pose;
'''


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--base-work", type=Path, required=True)
    p.add_argument("--derived-source", type=Path, help="Authenticated collision source archive root with operational/native-source-inventory.json")
    p.add_argument("--reference-raw", type=Path, help="Immutable original120 log for observation-only equality proof")
    p.add_argument("--shared-parry", type=Path, help="Read-only previously compiled Parry source with exactly the authenticated inventory")
    p.add_argument("--variant", choices=("observe", "transport-angular", "production-angular"), required=True)
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--reports", type=Path, required=True)
    p.add_argument("--target", type=Path, required=True)
    args = p.parse_args()
    work, reports, target = (x.resolve() for x in (args.work, args.reports, args.target))
    for path in (work, reports, target):
        outside_checkout(path)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Experimental source work must be empty")
    work.mkdir(parents=True, exist_ok=True)
    reports.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "status": "BUILD_FAILED", "commands": [], "variant": args.variant,
               "scope": "Source-derived native CCD state-boundary experiment; original oracle unchanged; no actual application qualification",
               "physical_correction_selected": False, "tool_sha256": digest(Path(__file__))}
    try:
        base = read_json(args.base_work / "momentum-build.json")
        if base.get("status") != "BUILT_NOT_PHYSICS_QUALIFIED" or base.get("original_probe_sha256") != PROBE_SOURCE_SHA256:
            raise ValueError("Completed source-bound original native oracle required")
        binding = base["bound_native_candidate"]
        receipt["base_build_sha256"] = digest(args.base_work / "momentum-build.json")
        receipt["base_bound_native_candidate"] = binding
        inventory = binding["source_inventory"]
        if args.derived_source:
            inventory_file = args.derived_source / "operational/native-source-inventory.json"
            inventory = read_json(inventory_file)
            derived_build = read_json(args.derived_source / "operational/operational-build.json")
            if derived_build["native_source_inventory"]["sha256"] != digest(inventory_file):
                raise ValueError("Derived source inventory is not bound by its completed build")
            receipt["derived_source"] = {"inventory_sha256": digest(inventory_file),
                                          "build_sha256": digest(args.derived_source / "operational/operational-build.json"),
                                          "experimental_derivation": derived_build["experimental_derivation"]}
        for name in ("rapier3d", "parry3d"):
            source = args.derived_source / "sources" / name if args.derived_source else args.base_work / name
            if source_rows(source) != canonical_rows(inventory[name]):
                raise ValueError("Source differs from completed native inventory: " + name)
            shutil.copytree(source, work / name)
        shutil.copytree(args.base_work / "probe", work / "probe")
        original_probe = work / "probe/src/main.rs"
        if digest(original_probe) != PROBE_SOURCE_SHA256:
            raise ValueError("Original native oracle changed")
        native = work / "rapier3d/src/dynamics/ccd/ccd_solver.rs"
        before, before_sha = native.read_text(), digest(native)
        anchor = "                rb.pos.next_position = sweep.transform_at(result.fraction);"
        if before.count(anchor) != 1:
            raise ValueError("Exact CCD pose-clamp insertion point must be unique")
        if args.variant == "production-angular":
            from native_ccd_momentum_005 import apply_ccd_momentum_transport
            receipt["independent_correction"] = apply_ccd_momentum_transport(work / "rapier3d", reports / "correction-source")
            after = native.read_text()
        else:
            after = before.replace(anchor, OBSERVE_BEFORE + (TRANSPORT_ANGULAR if args.variant == "transport-angular" else "") + OBSERVE_AFTER)
            native.write_text(after)
        patch = "".join(difflib.unified_diff(before.splitlines(True), after.splitlines(True),
                                           "a/src/dynamics/ccd/ccd_solver.rs", "b/src/dynamics/ccd/ccd_solver.rs"))
        (reports / "ccd-state-boundary.patch").write_text(patch)
        receipt["native_changes"] = [{"path": "rapier3d/src/dynamics/ccd/ccd_solver.rs", "before_sha256": before_sha,
                                      "after_sha256": digest(native), "patch_sha256": digest(reports / "ccd-state-boundary.patch")}]
        manifest = work / "probe/Cargo.toml"
        manifest.write_text(manifest.read_text().replace(str(args.base_work.resolve()), str(work)))
        if args.shared_parry:
            shared_parry = args.shared_parry.resolve()
            if source_rows(shared_parry) != canonical_rows(inventory["parry3d"]):
                raise ValueError("Shared Parry source differs from authenticated inventory")
            manifest.write_text(manifest.read_text().replace(str(work / "parry3d"), str(shared_parry)))
            receipt["shared_parry_source"] = str(shared_parry)
        env = os.environ.copy()
        env.update(CARGO_TARGET_DIR=str(target), CARGO_BUILD_JOBS="1", CARGO_INCREMENTAL="0",
                   CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_OPT_LEVEL="1")

        def run(command, label, timeout=300):
            result = subprocess.run(command, cwd=work / "probe", env=env, capture_output=True, timeout=timeout)
            for role, data in (("stdout", result.stdout), ("stderr", result.stderr)):
                (reports / (label + "." + role + ".log")).write_bytes(data)
            receipt["commands"].append({"command": command, "returncode": result.returncode,
                                        "stdout_sha256": digest(reports / (label + ".stdout.log")),
                                        "stderr_sha256": digest(reports / (label + ".stderr.log"))})
            return result

        expected = base["probe_feature_union"]
        metadata = run(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline", "--format-version=1"], "metadata")
        if metadata.returncode or resolved_features(json.loads(metadata.stdout), {n: r["version"] for n, r in expected.items()}) != expected:
            raise ValueError("Feature union changed or metadata failed")
        build = run(["cargo", "+" + RUST_TOOLCHAIN, "build", "--locked", "--offline"], "build", 900)
        if build.returncode:
            raise RuntimeError("Native CCD boundary experiment compilation failed")
        if args.shared_parry and source_rows(shared_parry) != canonical_rows(inventory["parry3d"]):
            raise ValueError("Read-only shared Parry source changed during compilation")
        executable = work / ("native-ccd-boundary-" + args.variant)
        shutil.copy2(target / "debug/entropy-native-momentum", executable)
        receipt.update(status="BUILT_NOT_PHYSICS_QUALIFIED", executable=str(executable), executable_sha256=digest(executable),
                       original_probe_sha256=PROBE_SOURCE_SHA256, mode="state-joints-v2-ccd-" + args.variant,
                       precision=base["precision"], ccd_mode="authenticated-derived-source", probe_feature_union=expected)
        receipt["original_native_oracle_unchanged"] = digest(original_probe) == PROBE_SOURCE_SHA256
        receipt["native_crate"] = base["native_crate"]
        receipt["native_source_files"] = {row["path"]: row["sha256"] for row in source_rows(work / "rapier3d")}
        write_json(work / "momentum-build.json", receipt)
        write_json(reports / "momentum-build.json", receipt)
        result = probe(argparse.Namespace(work=work, reports=reports))
        raw = (reports / "native-momentum-raw.log").read_text()
        events = [json.loads(line.split(" ", 1)[1]) for line in raw.splitlines() if line.startswith("ES005_CCD_BOUNDARY ")]
        receipt["clamp_observations"] = len(events)
        if args.reference_raw:
            decode = lambda data: [json.loads(line.split(" ", 1)[1]) for line in data.splitlines() if line.startswith("ES_NATIVE_MOMENTUM ")]
            same = decode(raw) == decode(args.reference_raw.read_text())
            receipt["reference_raw_sha256"] = digest(args.reference_raw)
            receipt["original_observations_equal_reference"] = same
            if args.variant in ("observe", "production-angular") and not same:
                raise ValueError("Observation-only instrumentation changed the reference physics observations")
        qualification = read_json(reports / "momentum-qualification.json")
        print(json.dumps({"variant": args.variant, "clamp_observations": len(events),
                          "original_checks": qualification["checks"], "failed_checks": qualification["failed_checks"],
                          "reference_equal": receipt.get("original_observations_equal_reference"), "physical_correction_selected": False}))
        return result
    except Exception as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        (reports / "exception.txt").write_text(traceback.format_exc())
        print(json.dumps({"status": receipt["status"], "failure": receipt["failure"]}), flush=True)
        return 2
    finally:
        write_json(work / "momentum-build.json", receipt)
        write_json(reports / "momentum-build.json", receipt)


if __name__ == "__main__":
    raise SystemExit(main())
