#!/usr/bin/env python3
"""Experimental unit-frame inertia probe against an exact completed D021 source.

The original native oracle is byte-unchanged. This changes one general physical
inertia helper, not publication or oracle arithmetic. It is not application or
four-library qualification and is never selected automatically.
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


ORIGINAL = '''    let axes = [frame * Vector::X, frame * Vector::Y, frame * Vector::Z];
    let r = na::Matrix3::from_columns(&axes.map(|v| angular_vector_f64(v)));
    r * na::Matrix3::from_diagonal(&angular_vector_f64(inertia)) * r.transpose()
'''
REPLACEMENT = '''    // A rigid inertia frame is a unit rotation. Preserve that invariant in
    // the f64 retained-momentum coordinate, as the midpoint integrator already
    // does, instead of widening axes that were scaled/rounded by f32 q*v.
    // Authored principal inertia is unchanged; no pair or oracle state enters.
    let unit = na::UnitQuaternion::new_normalize(na::Quaternion::new(
        frame.w as f64, frame.x as f64, frame.y as f64, frame.z as f64));
    let r = unit.to_rotation_matrix().into_inner();
    r * na::Matrix3::from_diagonal(&angular_vector_f64(inertia)) * r.transpose()
'''


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--base-work", type=Path, required=True)
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--reports", type=Path, required=True)
    p.add_argument("--target", type=Path, required=True)
    p.add_argument("--shared-parry", type=Path, help="Read-only authenticated Parry source for warm-target reuse")
    p.add_argument("--inverse", choices=("published-f32", "coherent-f64"), default="published-f32",
                   help="Keep historical midpoint inverse, or derive it from the same principal inertia as retained world-H")
    args = p.parse_args()
    work, reports, target = (x.resolve() for x in (args.work, args.reports, args.target))
    for path in (work, reports, target):
        outside_checkout(path)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Experimental source work must be empty")
    work.mkdir(parents=True, exist_ok=True)
    reports.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "status": "BUILD_FAILED", "commands": [],
               "scope": "Experimental native unit-inertia-frame source; original oracle unchanged; no actual application qualification",
               "physical_correction_selected": False, "tool_sha256": digest(Path(__file__))}
    try:
        base = read_json(args.base_work / "momentum-build.json")
        if base.get("status") != "BUILT_NOT_PHYSICS_QUALIFIED" or base.get("original_probe_sha256") != PROBE_SOURCE_SHA256:
            raise ValueError("Completed source-bound original native oracle is required")
        binding = base["bound_native_candidate"]
        receipt["base_build_sha256"] = digest(args.base_work / "momentum-build.json")
        receipt["base_bound_native_candidate"] = binding
        for name in ("rapier3d", "parry3d"):
            source = args.base_work / name
            if source_rows(source) != canonical_rows(binding["source_inventory"][name]):
                raise ValueError("Base native source changed: " + name)
            shutil.copytree(source, work / name)
        shutil.copytree(args.base_work / "probe", work / "probe")
        original_probe = work / "probe/src/main.rs"
        if digest(original_probe) != PROBE_SOURCE_SHA256:
            raise ValueError("Original native oracle changed")
        native = work / "rapier3d/src/dynamics/rigid_body.rs"
        before, before_sha = native.read_text(), digest(native)
        if before.count(ORIGINAL) != 1:
            raise ValueError("Exact inertia helper does not uniquely match")
        after = before.replace(ORIGINAL, REPLACEMENT, 1)
        native.write_text(after)
        patch = "".join(difflib.unified_diff(before.splitlines(True), after.splitlines(True),
                                           "a/src/dynamics/rigid_body.rs", "b/src/dynamics/rigid_body.rs"))
        (reports / "rigid-unit-inertia.patch").write_text(patch)
        receipt["native_changes"] = [{"path": "rapier3d/src/dynamics/rigid_body.rs", "before_sha256": before_sha,
                                      "after_sha256": digest(native), "patch_sha256": digest(reports / "rigid-unit-inertia.patch")}]
        if args.inverse == "coherent-f64":
            worker = work / "rapier3d/src/dynamics/solver/staged_island_solver/worker.rs"
            worker_before, worker_sha = worker.read_text(), digest(worker)
            anchor = '''let inverse = na::Vector3::new(gyro.inv_principal_inertia.x as f64,
                                gyro.inv_principal_inertia.y as f64, gyro.inv_principal_inertia.z as f64);'''
            replacement = '''// Use the inverse of the same principal inertia that defines
                            // retained world-H. A separately rounded Real inverse is a
                            // different constitutive matrix in the f64 midpoint solve.
                            let inverse = na::Vector3::new(1.0 / gyro.principal_inertia.x as f64,
                                1.0 / gyro.principal_inertia.y as f64, 1.0 / gyro.principal_inertia.z as f64);'''
            if worker_before.count(anchor) != 1:
                raise ValueError("Midpoint inverse-inertia source must uniquely match")
            worker_after = worker_before.replace(anchor, replacement)
            worker.write_text(worker_after)
            patch_path = reports / "coherent-midpoint-inverse.patch"
            patch_path.write_text("".join(difflib.unified_diff(worker_before.splitlines(True), worker_after.splitlines(True),
                                 "a/src/dynamics/solver/staged_island_solver/worker.rs", "b/src/dynamics/solver/staged_island_solver/worker.rs")))
            receipt["native_changes"].append({"path": "rapier3d/src/dynamics/solver/staged_island_solver/worker.rs",
                                               "before_sha256": worker_sha, "after_sha256": digest(worker), "patch_sha256": digest(patch_path)})
        manifest = work / "probe/Cargo.toml"
        manifest.write_text(manifest.read_text().replace(str(args.base_work.resolve()), str(work)))
        if args.shared_parry:
            shared_parry = args.shared_parry.resolve()
            if source_rows(shared_parry) != canonical_rows(binding["source_inventory"]["parry3d"]):
                raise ValueError("Shared Parry source differs from bound inventory")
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
            raise RuntimeError("Experimental native compilation failed")
        if args.shared_parry and source_rows(shared_parry) != canonical_rows(binding["source_inventory"]["parry3d"]):
            raise ValueError("Shared Parry source changed during compilation")
        executable = work / "native-unit-frame-momentum"
        shutil.copy2(target / "debug/entropy-native-momentum", executable)
        receipt.update(status="BUILT_NOT_PHYSICS_QUALIFIED", executable=str(executable), executable_sha256=digest(executable),
                       original_probe_sha256=PROBE_SOURCE_SHA256, mode="state-joints-v2-unit-frame-" + args.inverse + "-prototype",
                       precision=base["precision"], ccd_mode=base["ccd_mode"], probe_feature_union=expected)
        # Keep the actual four-library base binding separate: this modified crate
        # has not been built into the wrapper or authenticated as that package.
        receipt["original_native_oracle_unchanged"] = digest(original_probe) == PROBE_SOURCE_SHA256
        receipt["native_crate"] = base["native_crate"]
        receipt["native_source_files"] = {row["path"]: row["sha256"] for row in source_rows(work / "rapier3d")}
        write_json(work / "momentum-build.json", receipt)
        write_json(reports / "momentum-build.json", receipt)
        # The historical runner retains expected adverse gyro-disabled evidence
        # and reports original check outcomes without reinterpreting its exit.
        result = probe(argparse.Namespace(work=work, reports=reports))
        qualification = read_json(reports / "momentum-qualification.json")
        print(json.dumps({"prototype": receipt["mode"], "original_checks": qualification["checks"],
                          "failed_checks": qualification["failed_checks"], "physical_correction_selected": False}))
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
