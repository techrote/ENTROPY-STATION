#!/usr/bin/env python3
"""Instrument a source-bound native oracle with read-only per-body state access."""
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
from native_momentum_binding_005 import canonical_rows, source_rows
from native_momentum_probe import PROBE_SOURCE_SHA256, RUST_TOOLCHAIN


GETTER = r'''
    /// ES005 diagnostic-only observation. This method never changes native state.
    #[cfg(feature = "dim3")]
    pub fn experimental_internal_state_005(&self) -> (
        Option<[f64; 3]>, Option<[f64; 3]>, Option<[f64; 3]>, [bool; 2]
    ) {
        let angular = self.angular_momentum.map(|s| [s.world.x, s.world.y, s.world.z]);
        let linear = self.translation_state.map(|s| [s.momentum[0], s.momentum[1], s.momentum[2]]);
        let center = self.translation_state.map(|s| [s.center[0], s.center[1], s.center[2]]);
        let angular_valid = self.angular_momentum.is_some_and(|s|
            self.is_dynamic() && self.forces.gyroscopic_forces_enabled
            && self.is_rotation_locked() == [false; 3]
            && self.mprops.local_mprops.inv_principal_inertia.min_element() > 0.0
            && s.angular == self.vels.angvel && s.rotation == self.pos.position.rotation
            && s.principal == self.mprops.local_mprops.principal_inertia()
            && s.frame == self.mprops.local_mprops.principal_inertia_local_frame);
        let linear_valid = self.translation_state.is_some_and(|s|
            self.is_dynamic() && !self.is_soft_frame() && self.mass().is_finite() && self.mass() > 0.0
            && self.mprops.effective_inv_mass.min_element() > 0.0
            && s.velocity == self.vels.linvel && s.mass == self.mass()
            && s.expected_pose == self.pos.position && s.local_com == self.mprops.local_mprops.local_com);
        (angular, linear, center, [angular_valid, linear_valid])
    }
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-work", type=Path, required=True)
    parser.add_argument("--base-reports", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--reports", type=Path, required=True)
    parser.add_argument("--target", type=Path, required=True)
    args = parser.parse_args()
    work, reports, target = args.work.resolve(), args.reports.resolve(), args.target.resolve()
    for path in (work, reports, target):
        outside_checkout(path)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Diagnostic work must be empty")
    work.mkdir(parents=True, exist_ok=True)
    reports.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "status": "DIAGNOSTIC_FAILED",
               "scope": "Read-only diagnostic fork of source-bound original oracle; not a replacement acceptance oracle or Godot application qualification",
               "tool_sha256": digest(Path(__file__)), "physical_correction_selected": False,
               "commands": [], "changes": []}
    try:
        base = read_json(args.base_work / "momentum-build.json")
        if base.get("status") != "BUILT_NOT_PHYSICS_QUALIFIED" or base.get("original_probe_sha256") != PROBE_SOURCE_SHA256:
            raise ValueError("Completed exact original oracle build is required")
        binding = base["bound_native_candidate"]
        receipt["base_build_sha256"] = digest(args.base_work / "momentum-build.json")
        receipt["bound_native_candidate"] = binding
        receipt["base_executable_sha256"] = digest(Path(base["executable"]))
        if receipt["base_executable_sha256"] != base["executable_sha256"]:
            raise ValueError("Base executable bytes changed")
        for name in ("rapier3d", "parry3d"):
            original = args.base_work / name
            if source_rows(original) != canonical_rows(binding["source_inventory"][name]):
                raise ValueError("Base source differs from bound native inventory: " + name)
            shutil.copytree(original, work / name)
        shutil.copytree(args.base_work / "probe", work / "probe")
        original_probe = work / "probe/src/main.rs"
        if digest(original_probe) != PROBE_SOURCE_SHA256:
            raise ValueError("Original oracle source changed before diagnostic instrumentation")
        native = work / "rapier3d/src/dynamics/rigid_body.rs"
        before = digest(native)
        text = native.read_text()
        anchor = "impl RigidBody {\n    fn new() -> Self {"
        if text.count(anchor) != 1:
            raise ValueError("Native observation insertion point is not unique")
        native.write_text(text.replace(anchor, "impl RigidBody {\n" + GETTER + "\n    fn new() -> Self {", 1))
        receipt["changes"].append({"path": native.relative_to(work).as_posix(), "before_sha256": before,
                                    "after_sha256": digest(native), "change": "Read-only public cache snapshot method only"})
        text = original_probe.read_text()
        marker = '            "position_m": position,'
        if text.count(marker) != 1:
            raise ValueError("Native body observation insertion point is not unique")
        original_probe.write_text(text.replace(marker, '            "experimental_internal_state_005": body.experimental_internal_state_005(),\n' + marker))
        receipt["changes"].append({"path": "probe/src/main.rs", "before_sha256": PROBE_SOURCE_SHA256,
                                    "after_sha256": digest(original_probe), "change": "Additional observation field only; original cases/checks unchanged"})
        manifest = work / "probe/Cargo.toml"
        text = manifest.read_text().replace(str(args.base_work.resolve()), str(work))
        manifest.write_text(text)
        shutil.copy2(original_probe, reports / "instrumented-main.rs")
        (reports / "native-observation-method.rs.inc").write_text(GETTER)
        env = os.environ.copy()
        env.update(CARGO_TARGET_DIR=str(target), CARGO_BUILD_JOBS="1", CARGO_INCREMENTAL="0",
                   CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_OPT_LEVEL="1")
        def run(command, label, timeout=300):
            result = subprocess.run(command, cwd=work / "probe", env=env, capture_output=True, timeout=timeout)
            (reports / (label + ".stdout.log")).write_bytes(result.stdout)
            (reports / (label + ".stderr.log")).write_bytes(result.stderr)
            receipt["commands"].append({"command": command, "returncode": result.returncode,
                                        "stdout_sha256": digest(reports / (label + ".stdout.log")),
                                        "stderr_sha256": digest(reports / (label + ".stderr.log"))})
            return result
        metadata = run(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline", "--format-version=1"], "metadata")
        if metadata.returncode:
            raise RuntimeError("Diagnostic metadata failed")
        expected = base["probe_feature_union"]
        if resolved_features(json.loads(metadata.stdout), {n: r["version"] for n, r in expected.items()}) != expected:
            raise ValueError("Diagnostic feature union changed")
        build = run(["cargo", "+" + RUST_TOOLCHAIN, "build", "--locked", "--offline"], "build", 900)
        if build.returncode:
            raise RuntimeError("Diagnostic compilation failed")
        executable = work / "observed-native-momentum"
        shutil.copy2(target / "debug/entropy-native-momentum", executable)
        receipt["executable_sha256"] = digest(executable)
        result = run([str(executable)], "observed-native", 180)
        if result.returncode not in (0, 1):
            raise RuntimeError("Unexpected native diagnostic exit")
        decode = lambda data: [json.loads(line.split(" ", 1)[1]) for line in data.decode().splitlines() if line.startswith("ES_NATIVE_MOMENTUM ")]
        observed = decode(result.stdout)
        original_raw = (args.base_reports / "native-momentum-raw.log").read_bytes()
        original = decode(original_raw)
        stripped = json.loads(json.dumps(observed))
        for case in stripped:
            for sample in case["trajectory"]:
                for body in ("a", "b"):
                    del sample[body]["experimental_internal_state_005"]
        receipt["base_raw_sha256"] = digest(args.base_reports / "native-momentum-raw.log")
        receipt["case_count"] = len(observed)
        receipt["all_original_observations_unchanged"] = stripped == original
        receipt["changed_original_cases"] = [a["case"] for a, b in zip(stripped, original) if a != b]
        if len(observed) != 20 or stripped != original:
            raise ValueError("Diagnostic instrumentation changed original observations")
        receipt["status"] = "READ_ONLY_DIAGNOSTIC_TRAJECTORIES_IDENTICAL"
        return 0
    except Exception as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        (reports / "exception.txt").write_text(traceback.format_exc())
        return 1
    finally:
        write_json(reports / "native-internal-state-diagnostic.json", receipt)
        print(json.dumps({k: receipt.get(k) for k in ("status", "case_count", "all_original_observations_unchanged", "failure")}), flush=True)


if __name__ == "__main__":
    raise SystemExit(main())
