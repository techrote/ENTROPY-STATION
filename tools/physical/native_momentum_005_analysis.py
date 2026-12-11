"""Read-only inertia/quantization analysis of synchronized native trajectories.

This tool never changes or replays native state. The adjacent-float search is a
diagnostic of local representability, not a proposed runtime velocity repair.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import itertools
import json
import math
import struct
from pathlib import Path


def add(a, b):
    return [x + y for x, y in zip(a, b)]


def sub(a, b):
    return [x - y for x, y in zip(a, b)]


def norm(value):
    return math.sqrt(sum(x * x for x in value))


def transpose(columns):
    return [list(row) for row in zip(*columns)]


def mv(matrix, vector):
    return [sum(a * b for a, b in zip(row, vector)) for row in matrix]


def mm(a, b):
    return transpose([mv(a, col) for col in transpose(b)])


def inverse(m):
    a, b, c = m[0]
    d, e, f = m[1]
    g, h, i = m[2]
    det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
    if det == 0 or not math.isfinite(det):
        raise ValueError("Noninvertible inertia in diagnostic")
    return [[(e*i-f*h)/det, (c*h-b*i)/det, (b*f-c*e)/det],
            [(f*g-d*i)/det, (a*i-c*g)/det, (c*d-a*f)/det],
            [(d*h-e*g)/det, (b*g-a*h)/det, (a*e-b*d)/det]]


def matrix_error(a, b):
    return norm([a[i][j] - b[i][j] for i in range(3) for j in range(3)])


IDENTITY = [[float(i == j) for j in range(3)] for i in range(3)]


def inertia(body):
    axes = body["principal_frame_world_basis_columns"]
    principal = body["principal_inertia_kg_m2"]
    return [[sum(axes[k][i] * principal[k] * axes[k][j] for k in range(3))
             for j in range(3)] for i in range(3)]


def adjacent_f32(value):
    rounded = struct.unpack("<f", struct.pack("<f", value))[0]
    bits = struct.unpack("<I", struct.pack("<f", rounded))[0]
    values = [struct.unpack("<f", struct.pack("<I", (bits + offset) & 0xffffffff))[0]
              for offset in (-1, 0, 1)]
    return [x for x in values if math.isfinite(x)]


def local_representability(body, target):
    physical = inertia(body)
    exact_omega = mv(inverse(physical), target)
    rounded = [struct.unpack("<f", struct.pack("<f", x))[0] for x in exact_omega]
    candidates = itertools.product(*(adjacent_f32(x) for x in exact_omega))
    best = min((norm(sub(mv(physical, trial), target)), list(trial)) for trial in candidates)
    return {
        "scope": "read-only local 3x3x3 float32 representation diagnostic, not global lower bound or native correction",
        "rounded_target_spin_error_kg_m2_s": norm(sub(mv(physical, rounded), target)),
        "best_adjacent_target_spin_error_kg_m2_s": best[0],
        "actual_spin_error_from_initial_kg_m2_s": norm(sub(body["spin_angular_momentum_physical_f64_kg_m2_s"], target)),
        "actual_omega_distance_from_f64_target_rad_s": norm(sub(body["angular_velocity_rad_s"], exact_omega)),
    }


def analyse(path: Path):
    encoded = path.read_bytes()
    raw = gzip.decompress(encoded) if path.suffix == ".gz" else encoded
    rows = [json.loads(line.split(" ", 1)[1]) for line in raw.decode("utf-8").splitlines()
            if line.startswith("ES_NATIVE_MOMENTUM ")]
    result = {"schema_version": 1, "scope": "read-only native inertia and quantization diagnosis",
              "raw_sha256": hashlib.sha256(raw).hexdigest(), "scenarios": []}
    for row in rows:
        diagnostics = {"case": row["case"], "sample_count": row["samples"],
                       "final_physical_H_error": row["final_physical_angular_error_kg_m2_s"],
                       "final_effective_H_error": row["final_native_effective_angular_error_kg_m2_s"],
                       "peak_basis_orthogonality_error": 0.0,
                       "peak_effective_vs_physical_inertia_frobenius_kg_m2": 0.0,
                       "peak_inverse_times_physical_identity_error": 0.0,
                       "peak_effective_times_inverse_identity_error": 0.0,
                       "peak_inverse_physical_omega_roundtrip_error_rad_s": 0.0}
        for sample in row["trajectory"]:
            for side in ("a", "b"):
                body = sample[side]
                physical = inertia(body)
                effective = transpose(body["native_effective_inertia_world_columns_kg_m2"])
                native_inverse = transpose(body["native_effective_inverse_inertia_world_columns"])
                basis = transpose(body["principal_frame_world_basis_columns"])
                omega = body["angular_velocity_rad_s"]
                measurements = {
                    "peak_basis_orthogonality_error": matrix_error(mm(transpose(basis), basis), IDENTITY),
                    "peak_effective_vs_physical_inertia_frobenius_kg_m2": matrix_error(effective, physical),
                    "peak_inverse_times_physical_identity_error": matrix_error(mm(native_inverse, physical), IDENTITY),
                    "peak_effective_times_inverse_identity_error": matrix_error(mm(effective, native_inverse), IDENTITY),
                    "peak_inverse_physical_omega_roundtrip_error_rad_s": norm(sub(mv(native_inverse, mv(physical, omega)), omega)),
                }
                for key, value in measurements.items():
                    diagnostics[key] = max(diagnostics[key], value)
        if row["case"].endswith("free_rotor_gyro_on"):
            first, last = row["trajectory"][0], row["trajectory"][-1]
            diagnostics["individual_free_rotation"] = {}
            for side in ("a", "b"):
                target = first[side]["spin_angular_momentum_physical_f64_kg_m2_s"]
                drift = [norm(sub(row["trajectory"][i][side]["spin_angular_momentum_physical_f64_kg_m2_s"],
                                  row["trajectory"][i-1][side]["spin_angular_momentum_physical_f64_kg_m2_s"]))
                         for i in range(1, len(row["trajectory"]))]
                diagnostics["individual_free_rotation"][side] = {
                    "initial_spin_norm_kg_m2_s": norm(target),
                    "final_spin_error_kg_m2_s": norm(sub(last[side]["spin_angular_momentum_physical_f64_kg_m2_s"], target)),
                    "maximum_single_pipeline_step_spin_error_kg_m2_s": max(drift, default=0.0),
                    "final_state_representability": local_representability(last[side], target),
                }
        result["scenarios"].append(diagnostics)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = analyse(args.raw)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    print(json.dumps(next(x for x in result["scenarios"] if x["case"].endswith("free_rotor_gyro_on")), indent=2))


if __name__ == "__main__":
    main()
