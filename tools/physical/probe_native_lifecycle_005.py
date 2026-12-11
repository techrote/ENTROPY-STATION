#!/usr/bin/env python3
"""Replay the preserved native lifecycle cohort on a completed source-bound probe.

The original lifecycle fixture and limits are unchanged. This supplements, and
does not replace, actual Godot application/lifecycle qualification.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import traceback

from native_candidate import digest, read_json
from native_momentum_005 import outside_checkout, resolved_features, write_json
from native_momentum_probe import PROBE_SOURCE_SHA256, RUST_TOOLCHAIN


CASES = {"angular_setter", "orientation_setter", "mass_frame_setter", "torque_impulse",
         "repeated_torque_impulse", "point_impulse", "serde_roundtrip", "sleep_wake",
         "retire_reinsert", "gyro_reenabled"}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--native-work", type=Path, required=True)
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--reports", type=Path, required=True)
    p.add_argument("--target", type=Path, required=True)
    p.add_argument("--reference-raw", type=Path)
    args = p.parse_args()
    work, reports, target = (x.resolve() for x in (args.work, args.reports, args.target))
    for path in (work, reports, target):
        outside_checkout(path)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Lifecycle build work must be empty")
    (work / "src").mkdir(parents=True)
    reports.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "status": "LIFECYCLE_PROBE_FAILED", "commands": [],
               "scope": "Preserved native lifecycle controls, not actual Godot qualification",
               "tool_sha256": digest(Path(__file__)), "physical_owner_acceptance": False}
    try:
        base_path = args.native_work / "momentum-build.json"
        base = read_json(base_path)
        if base["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
            raise ValueError("Completed native source work required")
        for name, expected in base["native_source_files"].items():
            if digest(args.native_work / "rapier3d" / name) != expected:
                raise ValueError("Completed native source changed: " + name)
        original = args.native_work / "probe/src/main.rs"
        if digest(original) != PROBE_SOURCE_SHA256:
            raise ValueError("Historical native source oracle changed")
        extension = Path(__file__).with_name("native_momentum_lifecycle_005.rs.inc")
        text = original.read_text()
        if text.count("fn main() {") != 1:
            raise ValueError("Historical oracle entry point must uniquely match")
        (work / "src/main.rs").write_text(text.replace("fn main() {", "fn historical_main() {", 1) + "\n" + extension.read_text())
        manifest = (args.native_work / "probe/Cargo.toml").read_text()
        if manifest.count('name="entropy-native-momentum"') != 1:
            raise ValueError("Original probe package name changed")
        (work / "Cargo.toml").write_text(manifest.replace('name="entropy-native-momentum"', 'name="entropy-native-lifecycle"', 1))
        lock = (args.native_work / "probe/Cargo.lock").read_text()
        if lock.count('name = "entropy-native-momentum"') != 1:
            raise ValueError("Original probe root lock entry changed")
        (work / "Cargo.lock").write_text(lock.replace('name = "entropy-native-momentum"', 'name = "entropy-native-lifecycle"', 1))
        receipt.update(native_build_sha256=digest(base_path), native_mode=base["mode"],
                       original_probe_sha256=PROBE_SOURCE_SHA256, lifecycle_fixture_sha256=digest(extension),
                       generated_source_sha256=digest(work / "src/main.rs"),
                       source_generation="Rename only historical main; append byte-unchanged preserved lifecycle fixture; registry lock entries unchanged")
        env = os.environ.copy()
        env.update(CARGO_TARGET_DIR=str(target), CARGO_BUILD_JOBS="1", CARGO_INCREMENTAL="0",
                   CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_OPT_LEVEL="1")
        def run(command, label, timeout=300):
            result = subprocess.run(command, cwd=work, env=env, capture_output=True, timeout=timeout)
            for role, data in (("stdout", result.stdout), ("stderr", result.stderr)):
                (reports / (label + "." + role + ".log")).write_bytes(data)
            receipt["commands"].append({"command": command, "returncode": result.returncode,
                                       "stdout_sha256": digest(reports / (label + ".stdout.log")),
                                       "stderr_sha256": digest(reports / (label + ".stderr.log"))})
            return result
        metadata = run(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline", "--format-version=1"], "metadata")
        expected = base["probe_feature_union"]
        if metadata.returncode or resolved_features(json.loads(metadata.stdout), {n: r["version"] for n, r in expected.items()}) != expected:
            raise ValueError("Lifecycle native feature union changed")
        build = run(["cargo", "+" + RUST_TOOLCHAIN, "build", "--locked", "--offline"], "build", 900)
        if build.returncode:
            raise RuntimeError("Native lifecycle compilation failed")
        executable = work / "native-lifecycle"
        shutil.copy2(target / "debug/entropy-native-lifecycle", executable)
        receipt["executable_sha256"] = digest(executable)
        result = run([str(executable)], "lifecycle", 180)
        decode = lambda raw: [json.loads(line.split(" ", 1)[1]) for line in raw.decode().splitlines() if line.startswith("ES_NATIVE_LIFECYCLE_005 ")]
        rows = decode(result.stdout)
        if len(rows) != 10 or {x["case"] for x in rows} != CASES:
            raise ValueError("Preserved lifecycle cases missing, duplicated or changed")
        if any(len(x["trajectory"]) != 121 or x["angular_bound_kg_m2_s"] != 0.001 or x["linear_bound_kg_m_s"] != 0.001 for x in rows):
            raise ValueError("Preserved lifecycle bounds or sample population changed")
        failures = sum(sum(not v for v in row["checks"].values()) for row in rows)
        if result.returncode not in (0, 1) or (result.returncode == 0) != (failures == 0):
            raise ValueError("Lifecycle process exit does not match actual checks")
        receipt.update(status="BOUNDED_NATIVE_LIFECYCLE_PASS" if failures == 0 else "NATIVE_LIFECYCLE_ADVERSE",
                       checks=sum(len(x["checks"]) for x in rows), failed_checks=failures,
                       scenarios=[{k: v for k, v in row.items() if k != "trajectory"} for row in rows])
        if args.reference_raw:
            same = rows == decode(args.reference_raw.read_bytes())
            receipt["reference_raw_sha256"] = digest(args.reference_raw)
            receipt["all1210_lifecycle_samples_identical_to_reference"] = same
        return 1 if failures else 0
    except Exception as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        (reports / "exception.txt").write_text(traceback.format_exc())
        return 2
    finally:
        for name in ("Cargo.toml", "Cargo.lock", "src/main.rs"):
            path = work / name
            if path.exists():
                shutil.copy2(path, reports / path.name)
        write_json(reports / "native-lifecycle-qualification.json", receipt)
        print(json.dumps({k: receipt.get(k) for k in ("status", "checks", "failed_checks", "all1210_lifecycle_samples_identical_to_reference", "failure")}))


if __name__ == "__main__":
    raise SystemExit(main())
