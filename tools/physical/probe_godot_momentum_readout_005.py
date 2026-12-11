#!/usr/bin/env python3
"""Replay the pinned wrapper/Godot readout on unchanged, source-bound native states.

This is an observation diagnostic, never an alternative acceptance oracle.  The
counterfactual publication variants do not simulate physics and are not selected
corrections.  Original application gates and their unchanged limits still apply.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

import numpy as np


F = np.float32
FIXTURE_SHA256 = "4f98ac73281e87aeb2c2bf6f43972bd146d8507d4ca3c40e9d5bc6a0f8a483cd"
PROFILES = {"utility_60hz_head_on": "utility-broadside-60",
            "utility_120hz_head_on": "utility-broadside-120",
            "cutter_60hz_head_on": "cutter-broadside-60",
            "cutter_120hz_head_on": "cutter-broadside-120"}
VARIANTS = ("current-wrapper", "native-axes", "f64-unit-recomputed-scale",
            "f64-unit-authored-scale")


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_json(path: Path):
    data = path.read_bytes()
    return json.loads(gzip.decompress(data) if path.suffix == ".gz" else data)


def write_json(path: Path, data):
    path.write_text(json.dumps(data, indent=2) + "\n")


def current_columns(q):
    """Exact scalar f32 operation order of pinned glam Mat3::from_quat."""
    x, y, z, w = np.asarray(q, dtype=np.float32)
    x2, y2, z2 = F(x + x), F(y + y), F(z + z)
    xx, xy, xz = F(x * x2), F(x * y2), F(x * z2)
    yy, yz, zz = F(y * y2), F(y * z2), F(z * z2)
    wx, wy, wz = F(w * x2), F(w * y2), F(w * z2)
    return np.array([[F(1) - F(yy + zz), F(xy + wz), F(xz - wy)],
                     [F(xy - wz), F(1) - F(xx + zz), F(yz + wx)],
                     [F(xz + wy), F(yz - wx), F(1) - F(xx + yy)]], dtype=np.float32)


def unit_columns(q):
    """Independent f64 unit-quaternion reference, rounded once to public Real."""
    q = np.asarray(q, dtype=np.float64)
    x, y, z, w = q / np.linalg.norm(q)
    return np.asarray([[1 - 2 * (y*y + z*z), 2 * (x*y + z*w), 2 * (x*z - y*w)],
                       [2 * (x*y - z*w), 1 - 2 * (x*x + z*z), 2 * (y*z + x*w)],
                       [2 * (x*z + y*w), 2 * (y*z - x*w), 1 - 2 * (x*x + y*y)]], dtype=np.float32)


def column_scale(columns):
    # The pinned wrapper takes three scalar f32 column lengths and assigns a
    # mirrored determinant sign to X.  This unit-authored corpus has det > 0.
    lengths = np.asarray([F(np.sqrt(F(F(c[0]*c[0] + c[1]*c[1]) + c[2]*c[2])))
                          for c in columns], dtype=np.float32)
    if np.linalg.det(columns.astype(np.float64)) < 0:
        lengths[0] = -lengths[0]
    return lengths


def f32_bits(value):
    return np.asarray(value, dtype=np.float32).view(np.uint32).tolist()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--native-log", type=Path, required=True)
    p.add_argument("--native-build", type=Path, required=True)
    p.add_argument("--collision-report", type=Path, required=True)
    p.add_argument("--source-work", type=Path, required=True)
    p.add_argument("--engine", type=Path, required=True)
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--reports", type=Path, required=True)
    args = p.parse_args()
    work, reports = args.work.resolve(), args.reports.resolve()
    if work.exists() and any(work.iterdir()):
        raise ValueError("Readout work directory must be empty")
    work.mkdir(parents=True, exist_ok=True)
    reports.mkdir(parents=True, exist_ok=True)
    raw = args.native_log.read_bytes()
    if args.native_log.suffix == ".gz":
        raw = gzip.decompress(raw)
    cases = [json.loads(line.split(" ", 1)[1]) for line in raw.decode().splitlines()
             if line.startswith("ES_NATIVE_MOMENTUM ")]
    if len(cases) != 20:
        raise ValueError("The complete original native20 population is required")
    build = read_json(args.native_build)
    if build.get("status") != "BUILT_NOT_PHYSICS_QUALIFIED" or not build.get("bound_native_candidate"):
        raise ValueError("A completed source-bound original native build is required")
    application = read_json(args.collision_report)
    if application["checks"] != 3737 or application["fixture"]["sha256"] != FIXTURE_SHA256:
        raise ValueError("The unchanged original full3737 application population is required")
    wrapper = args.source_work / "wrapper/src/types.rs"
    text = wrapper.read_text()
    for anchor in ("let rot_matrix = rapier::prelude::Mat3::from_quat(rotation);",
                   "let scale = transform_scale(transform);", "let col0 = rot_matrix.x_axis;"):
        if text.count(anchor) != 1:
            raise ValueError("Pinned wrapper publication path changed")
    prepared = []
    geometry = []
    for case in cases:
        if case["case"] not in PROFILES:
            continue
        for variant in VARIANTS:
            scales = {b: np.ones(3, dtype=np.float32) for b in ("a", "b")}
            samples = []
            worst_scale = 0.0
            worst_rigid = 0.0
            for sample in case["trajectory"]:
                record = {"tick": sample["tick"]}
                for b in ("a", "b"):
                    body = sample[b]
                    if variant == "current-wrapper":
                        columns = current_columns(body["orientation_native"])
                    elif variant == "native-axes":
                        columns = np.asarray(body["orientation_basis_columns"], dtype=np.float32)
                    else:
                        columns = unit_columns(body["orientation_native"])
                    applied_scale = np.ones(3, dtype=np.float32) if variant.endswith("authored-scale") else scales[b]
                    published = (columns * applied_scale[:, None]).astype(np.float32)
                    scales[b] = column_scale(published)
                    worst_scale = max(worst_scale, float(np.max(np.abs(scales[b].astype(np.float64) - 1))))
                    r = columns.astype(np.float64).T
                    worst_rigid = max(worst_rigid, float(np.max(np.abs(r.T @ r - np.eye(3)))))
                    record[b] = {"position": body["position_m"], "velocity": body["linear_velocity_m_s"],
                                 "spin": body["angular_velocity_rad_s"], "basis_columns": published.tolist()}
                samples.append(record)
            prepared.append({"case": case["case"], "publication": variant,
                             "mass": case["requested_mass_kg_each"], "size": case["size_m"], "samples": samples})
            geometry.append({"case": case["case"], "publication": variant,
                             "max_unit_authored_column_scale_drift": worst_scale,
                             "max_unscaled_rotation_orthogonality_error": worst_rigid})
    (work / "project.godot").write_text('config_version=5\n[application]\nconfig/name="ES005 readout observation only"\n')
    script = Path(__file__).with_suffix(".gd")
    shutil.copy2(script, work / script.name)
    write_json(work / "input.json", {"cases": prepared})
    command = [str(args.engine.resolve()), "--headless", "--path", str(work), "--script", "res://" + script.name,
               "--", str(work / "input.json"), str(work / "result.json")]
    result = subprocess.run(command, capture_output=True, timeout=120)
    (work / "godot.log").write_bytes(result.stdout + result.stderr)
    if result.returncode:
        raise RuntimeError("Godot readout observation failed")
    readings = read_json(work / "result.json")
    comparisons, finals = [], []
    for case in cases:
        if case["case"] not in PROFILES:
            continue
        profile = next(x for x in application["profiles"] if x["profile"]["label"] == PROFILES[case["case"]])
        scenario = next(x for x in profile["scenarios"] if x["case"] == f'3d_head_on_{case["speed_m_s_each"]:.1f}')
        native = {x["tick"]: x for x in case["trajectory"]}
        replay = next(x for x in readings["cases"] if x["case"] == case["case"] and x["publication"] == "current-wrapper")
        replay_samples = {int(x["tick"]): x for x in replay["samples"]}
        quaternion_matches, phase_matches = [], []
        for t in scenario["selected_trajectory"]:
            tick = t["tick"] - 4
            for b in ("a", "b"):
                quaternion_matches.append(f32_bits(t[b]["orientation"]) == f32_bits(replay_samples[tick]["quaternion_" + b]))
                for app_key, native_key in (("position_m", "position_m"), ("velocity_m_s", "linear_velocity_m_s"),
                                            ("spin_rad_s", "angular_velocity_rad_s")):
                    phase_matches.append(f32_bits(t[b][app_key]) == f32_bits(native[tick][b][native_key]))
        final_equal = f32_bits(replay["samples"][-1]["angular"]) == f32_bits(scenario["angular_momentum_error_kg_m2_s"])
        comparisons.append({"case": case["case"], "profile": profile["profile"]["label"],
                            "native_tick_offset": 4, "selected_samples": len(scenario["selected_trajectory"]),
                            "position_velocity_spin_all_f32_bits_equal": all(phase_matches),
                            "quaternion_components_compared": len(quaternion_matches) * 4,
                            "all_quaternion_f32_bits_equal": all(quaternion_matches),
                            "final_original_H_vector_all_f32_bits_equal": final_equal})
        for variant in VARIANTS:
            reading = next(x for x in readings["cases"] if x["case"] == case["case"] and x["publication"] == variant)
            finals.append({"case": case["case"], "publication": variant,
                           "final_H": reading["samples"][-1]["angular"],
                           "final_H_norm": reading["samples"][-1]["angular_norm"],
                           "unchanged_original_limit": 0.001,
                           "counterfactual_readout_only": variant != "current-wrapper"})
    identical = all(x["position_velocity_spin_all_f32_bits_equal"] and x["all_quaternion_f32_bits_equal"]
                    and x["final_original_H_vector_all_f32_bits_equal"] for x in comparisons)
    receipt = {"schema_version": 1, "status": "EXACT_APPLICATION_READOUT_REPLAY" if identical else "REPLAY_MISMATCH",
               "scope": "Readout diagnostic only. No physical implementation changed and no acceptance gate waived.",
               "source_build_sha256": digest(args.native_build), "source_bound_candidate": build["bound_native_candidate"]["candidate_id"],
               "native_original_raw_sha256": hashlib.sha256(raw).hexdigest(),
               "application_report_sha256": digest(args.collision_report), "fixture_sha256": FIXTURE_SHA256,
               "wrapper_types_sha256": digest(wrapper), "python_tool_sha256": digest(Path(__file__)),
               "godot_tool_sha256": digest(script), "engine_sha256": digest(args.engine), "engine": readings["engine"],
               "command": command, "returncode": result.returncode, "comparisons": comparisons,
               "counterfactual_final_readouts": finals, "publication_geometry_diagnostics": geometry,
               "limitations": ["Counterfactual basis variants reuse unchanged trajectories; they are not actual application qualification.",
                               "All fixtures here author unit scale. General nonuniform/mirrored scale and lifecycle are unqualified.",
                               "Different f32 representations can change the original score without fixing physics; no variant is selected on this evidence.",
                               "The authored-unit f64 reference still fails cutter60; normalization alone does not establish closure."],
               "physical_correction_selected": False, "original_application_failure_retained": True}
    for name in ("input.json", "result.json", "godot.log"):
        data = (work / name).read_bytes()
        (reports / (name + ".gz")).write_bytes(gzip.compress(data, mtime=0))
    write_json(reports / "readout-replay.json", receipt)
    compact = {k: receipt[k] for k in ("schema_version", "status", "scope", "comparisons", "counterfactual_final_readouts",
                                     "limitations", "physical_correction_selected", "original_application_failure_retained")}
    compact["complete_receipt_sha256"] = digest(reports / "readout-replay.json")
    write_json(reports / "director-review.json", compact)
    print(json.dumps({"status": receipt["status"], "case_count": len(comparisons), "physical_correction_selected": False}))
    return 0 if identical else 1


if __name__ == "__main__":
    raise SystemExit(main())
