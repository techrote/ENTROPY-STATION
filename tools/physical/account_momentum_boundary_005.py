#!/usr/bin/env python3
"""Vector accounting from retained native state to the unchanged Godot H gate.

No state, fixture, threshold or production code changes. Additive contributions
are vectors; their norms are deliberately not treated as additive error budgets.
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

from probe_godot_momentum_readout_005 import FIXTURE_SHA256, PROFILES, f32_bits
from review_rigid_inertia_precision_005 import matrix, multiply


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_raw(path):
    raw = path.read_bytes()
    return gzip.decompress(raw) if path.suffix == ".gz" else raw


def write(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n")


def spin(rotation, principal, omega):
    return rotation @ (np.asarray(principal) * (rotation.T @ np.asarray(omega)))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--observed-native-log", type=Path, required=True)
    p.add_argument("--collision-report", type=Path, required=True)
    p.add_argument("--engine", type=Path, required=True)
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--reports", type=Path, required=True)
    args = p.parse_args()
    work, reports = args.work.resolve(), args.reports.resolve()
    if work.exists() and any(work.iterdir()):
        raise ValueError("Accounting work must be empty")
    work.mkdir(parents=True, exist_ok=True)
    reports.mkdir(parents=True, exist_ok=True)
    raw = read_raw(args.observed_native_log)
    records = [json.loads(s.split(" ", 1)[1]) for s in raw.decode().splitlines() if s.startswith("ES_NATIVE_MOMENTUM ")]
    if len(records) != 20:
        raise ValueError("Complete original20 observer input required")
    application = json.loads(read_raw(args.collision_report))
    if application["fixture"]["sha256"] != FIXTURE_SHA256 or application["checks"] != 3737:
        raise ValueError("Unchanged full3737 application evidence required")
    inputs, cases = [], []
    for case in records:
        if case["case"] not in PROFILES:
            continue
        profile = next(x for x in application["profiles"] if x["profile"]["label"] == PROFILES[case["case"]])
        scenario = next(x for x in profile["scenarios"] if x["case"] == f'3d_head_on_{case["speed_m_s_each"]:.1f}')
        actual = scenario["selected_trajectory"][-1]
        native = case["trajectory"][-1]
        if actual["tick"] - native["tick"] != 4:
            raise ValueError("Native/application phase mismatch")
        entry = {"case": case["case"], "requested_mass": scenario["mass_kg_each_body"], "size": scenario["size_m"]}
        for b in ("a", "b"):
            body = native[b]
            if body["experimental_internal_state_005"][3] != [True, True]:
                raise ValueError("Final retained native state must be valid")
            for app_key, native_key in (("position_m", "position_m"), ("velocity_m_s", "linear_velocity_m_s"), ("spin_rad_s", "angular_velocity_rad_s")):
                if f32_bits(actual[b][app_key]) != f32_bits(body[native_key]):
                    raise ValueError("Actual/native state mismatch at final sample")
            entry[b] = {"orientation": actual[b]["orientation"], "position": body["position_m"],
                        "velocity": body["linear_velocity_m_s"], "spin": body["angular_velocity_rad_s"],
                        "native_principal_inertia": body["principal_inertia_kg_m2"], "native_mass": body["mass_kg"]}
        if entry["a"]["native_mass"] != entry["b"]["native_mass"]:
            raise ValueError("Common-mass original operation-order replay requires equal body masses")
        inputs.append(entry)
        cases.append((case, scenario, entry))
    script = Path(__file__).with_suffix(".gd")
    shutil.copy2(script, work / script.name)
    (work / "project.godot").write_text('config_version=5\n[application]\nconfig/name="ES005 unchanged-state accounting"\n')
    write(work / "input.json", {"cases": inputs})
    command = [str(args.engine.resolve()), "--headless", "--path", str(work), "--script", "res://" + script.name,
               "--", str(work / "input.json"), str(work / "result.json")]
    result = subprocess.run(command, capture_output=True, timeout=120)
    (work / "godot.log").write_bytes(result.stdout + result.stderr)
    if result.returncode:
        raise RuntimeError("Godot accounting process failed")
    response = json.loads((work / "result.json").read_text())
    summaries = []
    for case, scenario, entry in cases:
        godot = next(x for x in response["cases"] if x["case"] == case["case"])
        if f32_bits(godot["original_H"]) != f32_bits(scenario["angular_momentum_error_kg_m2_s"]):
            raise ValueError("Original actual Godot final H did not reproduce exactly")
        native = case["trajectory"][-1]
        retained_spin = np.zeros(3)
        private_orbit = np.zeros(3)
        public_spin = np.zeros(3)
        public_p_private_c_orbit = np.zeros(3)
        public_orbit = np.zeros(3)
        unit_native_spin = np.zeros(3)
        published_unit_spin = np.zeros(3)
        godot_basis_native_spin = np.zeros(3)
        godot_basis_requested_spin = np.zeros(3)
        requested_orbit = np.zeros(3)
        effective_matrix_spin = np.zeros(3)
        effective_original_spin = np.zeros(3)
        for index, b in enumerate(("a", "b")):
            body = native[b]
            state = body["experimental_internal_state_005"]
            private_h, private_p, private_c = (np.asarray(x, dtype=np.float64) for x in state[:3])
            center = np.asarray(body["com_world_reconstructed_from_pose_m"], dtype=np.float64)
            public_p = np.asarray(body["linear_velocity_m_s"], dtype=np.float64) * body["mass_kg"]
            principal, omega = body["principal_inertia_kg_m2"], body["angular_velocity_rad_s"]
            axes = np.asarray(body["principal_frame_world_basis_columns"], dtype=np.float64).T
            local = body["principal_frame_local_native"]
            if f32_bits(local) != f32_bits([0, 0, 0, 1]):
                raise ValueError("This four-case decomposition assumes the fixtures' identity local inertia frame")
            unit_native = matrix(multiply(body["orientation_native"], local))
            published_unit = matrix(entry[b]["orientation"])
            published_basis = np.asarray(godot["basis_columns"][index], dtype=np.float64).T
            retained_spin += private_h
            private_orbit += np.cross(private_c, private_p)
            public_spin += spin(axes, principal, omega)
            public_p_private_c_orbit += np.cross(private_c, public_p)
            public_orbit += np.cross(center, public_p)
            unit_native_spin += spin(unit_native, principal, omega)
            published_unit_spin += spin(published_unit, principal, omega)
            godot_basis_native_spin += spin(published_basis, principal, omega)
            godot_basis_requested_spin += spin(published_basis, godot["requested_inertia"], omega)
            requested_orbit += np.cross(center, np.asarray(body["linear_velocity_m_s"]) * entry["requested_mass"])
            effective_matrix = np.asarray(body["native_effective_inertia_world_columns_kg_m2"], dtype=np.float64).T
            effective_matrix_spin += effective_matrix @ np.asarray(omega)
            effective_original_spin += np.asarray(body["spin_angular_momentum_native_effective_kg_m2_s"])
        stages = [
            ("retained_private_world_spin_and_compensated_COM_P", retained_spin + private_orbit),
            ("public_omega_native_f32_axes_f64_arithmetic", public_spin + private_orbit),
            ("public_velocity_and_native_mass_at_private_COM", public_spin + public_p_private_c_orbit),
            ("public_pose_COM_original_native_physical_oracle", public_spin + public_orbit),
            ("unit_rigid_native_quaternion_reference", unit_native_spin + public_orbit),
            ("unit_rigid_published_Godot_quaternion", published_unit_spin + public_orbit),
            ("actual_Godot_Basis_columns_native_parameters_f64", godot_basis_native_spin + public_orbit),
            ("actual_Godot_Basis_columns_requested_parameters_f64", godot_basis_requested_spin + requested_orbit),
            ("original_actual_Godot_f32_expression", np.asarray(godot["original_H"])),
        ]
        rows = []
        for index, (name, value) in enumerate(stages):
            delta = value - stages[index - 1][1] if index else np.zeros(3)
            rows.append({"stage": name, "H": value.tolist(), "H_norm": float(np.linalg.norm(value)),
                         "delta_from_previous": delta.tolist(), "delta_norm": float(np.linalg.norm(delta))})
        closure = stages[-1][1] - stages[0][1] - sum((np.asarray(x["delta_from_previous"]) for x in rows[1:]), np.zeros(3))
        native_reconstruction_error = float(np.linalg.norm(stages[3][1] - native["angular_momentum_physical_f64_kg_m2_s"]))
        if np.linalg.norm(closure) > 1e-12 or native_reconstruction_error > 1e-9:
            raise ValueError("Diagnostic vector-accounting identity failed (not a physics threshold)")
        summaries.append({"case": case["case"], "profile": PROFILES[case["case"]], "original_H_bound": 0.001,
                          "actual_original_H_f32_bits_equal": True, "same_final_simulation_phase": True,
                          "actual_original_Godot_H_norm": godot["original_H_norm"],
                          "stages": rows, "vector_accounting_residual": closure.tolist(),
                          "native_original_oracle_reconstruction_error": native_reconstruction_error,
                          "native_effective_side_branch": {
                              "f64_multiply_of_actual_effective_I": (effective_matrix_spin + public_orbit).tolist(),
                              "original_native_f32_effective_oracle": (effective_original_spin + public_orbit).tolist(),
                              "original_native_effective_H_norm": case["final_native_effective_angular_error_kg_m2_s"]},
                          "actual_native_parameters_Godot_f32_diagnostic_H": godot["native_parameters_H"],
                          "native_mass": entry["a"]["native_mass"], "requested_mass": entry["requested_mass"],
                          "native_inertia": entry["a"]["native_principal_inertia"], "requested_inertia": godot["requested_inertia"]})
    receipt = {"schema_version": 1, "status": "EXACT_UNCHANGED_STATE_VECTOR_ACCOUNTING",
               "scope": "Causal component accounting only; no acceptance oracle, fixture, state or native code changed",
               "observer_raw_sha256": hashlib.sha256(raw).hexdigest(), "application_report_sha256": sha(args.collision_report),
               "fixture_sha256": FIXTURE_SHA256, "python_tool_sha256": sha(Path(__file__)), "godot_tool_sha256": sha(script),
               "engine_sha256": sha(args.engine), "engine": response["engine"], "command": command,
               "cases": summaries, "physical_global_selection": False,
               "limitations": ["Stage contributions are signed vectors. Norm differences are not additive error budgets.",
                               "The unit-rigid reference is supplemental and cannot replace the original native f32-axis or Godot expression gates.",
                               "Only the unchanged four final states are decomposed. No future trajectory or new physical candidate is inferred.",
                               "CCD transport has zero original D021 trajectory changes; its separately qualified continuation benefit does not close these failures."]}
    write(reports / "boundary-accounting.json", receipt)
    for name in ("input.json", "result.json", "godot.log"):
        (reports / (name + ".gz")).write_bytes(gzip.compress((work / name).read_bytes(), mtime=0))
    compact = {"schema_version": 1, "status": receipt["status"], "scope": receipt["scope"],
               "complete_receipt_sha256": sha(reports / "boundary-accounting.json"),
               "cases": [{"case": x["case"], "exact_original_Godot_vector_match": True,
                          "actual_original_Godot_H_norm": x["actual_original_Godot_H_norm"],
                          "H_norms_in_stage_order": {s["stage"]: s["H_norm"] for s in x["stages"]}}
                         for x in summaries], "limitations": receipt["limitations"], "physical_global_selection": False}
    write(reports / "director-review.json", compact)
    print(json.dumps({"status": receipt["status"], "cases": len(summaries), "original_gates_retained": True}))


if __name__ == "__main__":
    main()
