#!/usr/bin/env python3
"""Supplemental rigid-frame diagnostics; original momentum gates stay authoritative."""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
from pathlib import Path

import numpy as np


def multiply(a, b):
    a, b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
    return np.r_[a[3]*b[:3] + b[3]*a[:3] + np.cross(a[:3], b[:3]), a[3]*b[3] - a[:3] @ b[:3]]


def matrix(q):
    q = np.asarray(q, dtype=np.float64)
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
                     [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
                     [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])


def body_readout(body):
    # This independent reference uses actual authored/native principal inertia,
    # native mass and synchronized public COM/velocity. It normalizes the rigid
    # orientation in f64; it never replaces the original f32-axis acceptance.
    rotation = matrix(multiply(body["orientation_native"], body["principal_frame_local_native"]))
    inertia = rotation @ np.diag(body["principal_inertia_kg_m2"]) @ rotation.T
    angular = np.asarray(body["angular_velocity_rad_s"], dtype=np.float64)
    velocity = np.asarray(body["linear_velocity_m_s"], dtype=np.float64)
    spin = inertia @ angular
    orbital = np.cross(body["com_world_m"], body["mass_kg"] * velocity)
    energy = float(0.5 * (body["mass_kg"] * (velocity @ velocity) + angular @ spin))
    return spin + orbital, spin, energy


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--input", action="append", required=True, help="label=native-original.log[.gz]")
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    controls = []
    for entry in args.input:
        label, name = entry.split("=", 1)
        path = Path(name)
        raw = path.read_bytes()
        if path.suffix == ".gz":
            raw = gzip.decompress(raw)
        cases = [json.loads(line.split(" ", 1)[1]) for line in raw.decode().splitlines() if line.startswith("ES_NATIVE_MOMENTUM ")]
        if len(cases) != 20:
            raise ValueError("Complete unchanged native20 population required")
        summaries = []
        for case in cases:
            first = [body_readout(case["trajectory"][0][b]) for b in ("a", "b")]
            initial_h = first[0][0] + first[1][0]
            peak, final_h, final_energy = 0.0, None, None
            for sample in case["trajectory"]:
                bodies = [body_readout(sample[b]) for b in ("a", "b")]
                final_h = bodies[0][0] + bodies[1][0] - initial_h
                final_energy = bodies[0][2] + bodies[1][2]
                peak = max(peak, float(np.linalg.norm(final_h)))
            summaries.append({"case": case["case"], "original_failed_checks": [k for k, v in case["checks"].items() if not v],
                              "original_physical_H_error": case["final_physical_angular_error_kg_m2_s"],
                              "original_effective_H_error": case["final_native_effective_angular_error_kg_m2_s"],
                              "unit_frame_actual_mass_inertia_final_H": final_h.tolist(),
                              "unit_frame_actual_mass_inertia_final_H_error": float(np.linalg.norm(final_h)),
                              "unit_frame_actual_mass_inertia_peak_H_error": peak,
                              "unit_frame_initial_energy": first[0][2] + first[1][2],
                              "unit_frame_final_energy": final_energy})
        controls.append({"label": label, "native_raw_sha256": hashlib.sha256(raw).hexdigest(), "cases": summaries})
    result = {"schema_version": 1, "scope": "Independent supplemental rigid-frame arithmetic only; no gate replaced or waived",
              "tool_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(), "controls": controls,
              "original_failure_authoritative": True, "physical_correction_selected": False}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"controls": len(controls), "cases_each": 20}))


if __name__ == "__main__":
    main()
