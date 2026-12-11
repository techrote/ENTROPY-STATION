#!/usr/bin/env python3
"""Attribute observed CCD pose-clamp momentum discontinuities without changing gates."""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
from pathlib import Path

import numpy as np


def analyse(path):
    raw = path.read_bytes()
    if path.suffix == ".gz":
        raw = gzip.decompress(raw)
    pending, cases = [], []
    for line in raw.decode().splitlines():
        if line.startswith("ES005_CCD_BOUNDARY "):
            pending.append(json.loads(line.split(" ", 1)[1]))
        elif line.startswith("ES_NATIVE_MOMENTUM "):
            case = json.loads(line.split(" ", 1)[1])
            observations = []
            summed_same = np.zeros(3)
            summed_actual = np.zeros(3)
            for event in pending:
                before, unchanged, actual = (np.asarray(event[key], dtype=np.float64)
                                               for key in ("before_spin", "unchanged_spin_at_clamped_frame", "actual_spin_after"))
                orbital = np.cross(np.asarray(event["clamped_center"]) - np.asarray(event["old_center"]), event["linear_momentum"])
                summed_same += unchanged - before + orbital
                summed_actual += actual - before + orbital
                observations.append({"fraction": event["fraction"],
                                     "angular_cache_valid_before": event["angular_cache_valid_before"],
                                     "linear_cache_valid_before": event["linear_cache_valid_before"],
                                     "spin_jump_if_omega_unchanged": float(np.linalg.norm(unchanged - before)),
                                     "actual_spin_jump": float(np.linalg.norm(actual - before)),
                                     "orbital_jump": float(np.linalg.norm(orbital)),
                                     "actual_total_jump": float(np.linalg.norm(actual - before + orbital)),
                                     "actual_retained_spin_difference": None if event["retained_spin"] is None else
                                         float(np.linalg.norm(actual - event["retained_spin"]))})
            cases.append({"case": case["case"], "clamp_count": len(pending),
                          "angular_cache_valid_count": sum(x["angular_cache_valid_before"] for x in pending),
                          "linear_cache_valid_count": sum(x["linear_cache_valid_before"] for x in pending),
                          "positive_fraction_count": sum(x["fraction"] > 0 for x in pending),
                          "original_failed_checks": [key for key, value in case["checks"].items() if not value],
                          "original_final_physical_H_error": case["final_physical_angular_error_kg_m2_s"],
                          "original_final_effective_H_error": case["final_native_effective_angular_error_kg_m2_s"],
                          "sum_same_omega_clamp_H_jump": summed_same.tolist(),
                          "sum_actual_clamp_H_jump": summed_actual.tolist(),
                          "peak_clamp_spin_jump_if_omega_unchanged": max((x["spin_jump_if_omega_unchanged"] for x in observations), default=0),
                          "peak_actual_clamp_H_jump": max((x["actual_total_jump"] for x in observations), default=0),
                          "clamps": observations})
            pending = []
    if pending or len(cases) != 20:
        raise ValueError("Incomplete original20 record stream or unassigned boundary observations")
    return {"raw_sha256": hashlib.sha256(raw).hexdigest(), "cases": cases}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--input", action="append", required=True, help="label=raw.log[.gz]")
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    controls = []
    for entry in args.input:
        label, path = entry.split("=", 1)
        controls.append({"label": label, **analyse(Path(path))})
    result = {"schema_version": 1, "scope": "Observed per-body internal pose-clamp discontinuity; unchanged original gates retained",
              "controls": controls, "tool_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
              "interpretation": "Spin/COM are compared immediately before and after the same internal CCD pose clamp. The original public native mass, principal inertia and synchronized omega define the diagnostic. Summed local jumps do not replace full trajectory conservation checks.",
              "physical_correction_selected": False}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"controls": len(controls), "clamps": [sum(x["clamp_count"] for x in c["cases"]) for c in controls]}))


if __name__ == "__main__":
    main()
