#!/usr/bin/env python3
"""Read-only review of the two D028 stock-CCD application regressions."""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import math
from pathlib import Path


PROFILES = ("utility-broadside-120", "utility-broadside-60")
CASE = "3d_head_on_12.0"
FIXTURE_SHA256 = "4f98ac73281e87aeb2c2bf6f43972bd146d8507d4ca3c40e9d5bc6a0f8a483cd"


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def norm(v) -> float:
    return math.sqrt(sum(x * x for x in v))


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def matvec(a, b):
    return [sum(x * y for x, y in zip(row, b)) for row in a]


def angular_readout(body: dict, mass: float, inertia: list[float], normalize: bool):
    q = body["orientation"]
    if normalize:
        q = [v / norm(q) for v in q]
    x, y, z, w = q
    rotation = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    local = matvec(list(zip(*rotation)), body["spin_rad_s"])
    spin = matvec(rotation, [i * v for i, v in zip(inertia, local)])
    orbital = cross(body["position_m"], body["velocity_m_s"])
    return [mass * o + s for o, s in zip(orbital, spin)]


def review(label: str, path: Path) -> dict:
    compressed = path.read_bytes()
    raw = gzip.decompress(compressed)
    result = json.loads(raw)
    assert result["checks"] == 3737
    assert result["fixture"]["sha256"] == FIXTURE_SHA256
    manifest_raw = gzip.decompress((path.parent / "native__native-candidate.json.gz").read_bytes())
    manifest = json.loads(manifest_raw)
    build_raw = gzip.decompress((path.parent / "native__native-build.json.gz").read_bytes())
    build = json.loads(build_raw)
    assert sha(manifest_raw) == result["native_manifest"]["sha256"]
    assert sha(build_raw) == manifest["build_receipt"]["sha256"]
    assert build["mode"] == "stock-rebuild" and build["native_scheduling_changed"]
    assert build["candidate_id"].endswith("-cooperative-join")
    output = {
        "control": label, "artifact_id": path.parent.name,
        "collision_report_gzip_sha256": sha(compressed), "collision_report_json_sha256": sha(raw),
        "application_source": result["source"], "native_build_source": build["source"],
        "fixture": result["fixture"], "native_manifest_sha256": sha(manifest_raw),
        "native_build_receipt_sha256": sha(build_raw), "candidate_id": manifest["candidate_id"],
        "native_libraries": manifest["files"], "momentum_mode": build["momentum_mode"],
        "native_build_profile": build["profile"], "requested_feature_unions": build["feature_unions"],
        "build_time_source_inventory_present": "native_source_inventory" in build,
        "original_registry_lock_sha256": build["original_cargo_lock_sha256"],
        "full_population_checks": result["checks"], "full_population_failures": result["failures"],
        "cases": [],
    }
    for name in PROFILES:
        profile = next(x for x in result["profiles"] if x["profile"]["label"] == name)
        scenario = next(x for x in profile["scenarios"] if x["case"] == CASE)
        assert profile["identity_matches_candidate"] and profile["configuration_matches"]
        assert profile["stage_verified_before"]["accepted"] and profile["stage_verified_after_restoration"]["accepted"]
        samples = scenario["selected_trajectory"]
        assert all(t["tick"] == t["a"]["tick"] == t["b"]["tick"] for t in samples)
        assert scenario["geometry"] == "box" and scenario["approach_axis"] == [1.0, 0.0, 0.0]
        mass = scenario["mass_kg_each_body"]
        sx, sy, sz = scenario["size_m"]
        inertia = [mass / 12 * (sy * sy + sz * sz), mass / 12 * (sx * sx + sz * sz), mass / 12 * (sx * sx + sy * sy)]
        readings = []
        for t in samples:
            pair = []
            for normalize in (True, False):
                ha = angular_readout(t["a"], mass, inertia, normalize)
                hb = angular_readout(t["b"], mass, inertia, normalize)
                pair.append([a + b for a, b in zip(ha, hb)])
            readings.append({"tick": t["tick"],
                             "analytic_requested_inertia_f64_H_norm": norm(pair[0]),
                             "raw_quaternion_requested_inertia_f64_H_norm": norm(pair[1]),
                             "a_contacts": t["a"]["contacts"], "b_contacts": t["b"]["contacts"],
                             "a_ccd_active": t["a"]["ccd_active"], "b_ccd_active": t["b"]["ccd_active"]})
        output["cases"].append({
            "profile": name, "case": CASE, "original_H_limit_kg_m2_s": 0.001,
            "original_reported_H_vector": scenario["angular_momentum_error_kg_m2_s"],
            "original_reported_H_norm_recomputed_f64": norm(scenario["angular_momentum_error_kg_m2_s"]),
            "original_reported_P": scenario["linear_momentum_kg_m_s"],
            "engine": profile["stage_verified_before"]["engine_binary"],
            "profile_override_sha256": profile["profile_override_sha256"],
            "settings": profile["settings"], "first_contact_tick": scenario["first_contact_tick"],
            "full_observation_contact_sample_count": scenario["contact_sample_count"],
            "full_observation_ccd_active_sample_count": scenario["ccd_active_sample_count"],
            "fixed_steps_observed": scenario["fixed_steps_observed"],
            "selected_samples_only": True, "synchronized_selected_body_ticks": True,
            "mass_kg": mass, "size_m": scenario["size_m"], "analytical_requested_inertia": inertia,
            "selected_readouts": readings, "selected_native_observations": samples,
        })
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", action="append", required=True, help="label=aggregate.json.gz")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    controls = []
    for text in args.input:
        label, path = text.split("=", 1)
        controls.append(review(label, Path(path)))
    report = {
        "schema_version": 1, "scope": "Read-only D028 actual application contact-regression review; no new execution or modified acceptance oracle",
        "controls": controls,
        "phase_contract": "The unchanged fixture records each body's PhysicsDirectBodyState in _integrate_forces, checks equal physics tick IDs, and evaluates both final bodies from the same final index and common world origin.",
        "original_gate_remains_authoritative": True,
        "diagnostic_limitations": [
            "f64 diagnostics use the unchanged published native state with analytical requested box inertia. They do not expose actual private momentum state, unreported native mass/inertia rounding, or per-substep constraint impulses.",
            "Both normalized and raw published quaternion variants are recorded. This is a readout diagnostic only and cannot replace the original f32 Vector3 expression or its unchanged0.001 limit.",
            "Only the seven selected samples already retained by the qualification report are analyzed; intermediate peaks are not reconstructed.",
            "Legacy matched stock builds have source/patch/library provenance but predate the new before/after compiled-source inventory; the final D021 candidate requires that stronger independent binding.",
        ],
        "decision": "Global stock-v2 selection remains rejected. Wait for independent D021 exact-source populations before choosing a causal source correction; no pair-wide residual repair or threshold change.",
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    comparisons = []
    for baseline in (c for c in controls if c["control"].endswith("-v1")):
        successor = next(c for c in controls if c["control"] == baseline["control"][:-1] + "2")
        for old, new in zip(baseline["cases"], successor["cases"]):
            assert old["profile"] == new["profile"]
            assert baseline["application_source"] == successor["application_source"]
            first = []
            for a, b in zip(old["selected_native_observations"][:4], new["selected_native_observations"][:4]):
                first.append({"tick": a["tick"], "max_body_state_delta": {
                    field: max(math.dist(a[body][field], b[body][field]) for body in ("a", "b"))
                    for field in ("position_m", "velocity_m_s", "spin_rad_s", "orientation", "contact_impulse_ns")}})
            comparisons.append({"platform": baseline["control"][:-3], "profile": old["profile"],
                "original_H_v1": old["original_reported_H_norm_recomputed_f64"],
                "original_H_v2": new["original_reported_H_norm_recomputed_f64"],
                "analytic_f64_H_v1": old["selected_readouts"][-1]["analytic_requested_inertia_f64_H_norm"],
                "analytic_f64_H_v2": new["selected_readouts"][-1]["analytic_requested_inertia_f64_H_norm"],
                "precontact_difference_tick": first[1]["tick"],
                "precontact_translation_difference_m": first[1]["max_body_state_delta"]["position_m"],
                "precontact_other_state_equal": all(value == 0.0 for key, value in first[1]["max_body_state_delta"].items() if key != "position_m")})
    compact = {"schema_version": 1, "scope": report["scope"], "complete_report": args.output.name,
        "complete_report_sha256": sha(args.output.read_bytes()), "fixture_sha256": FIXTURE_SHA256,
        "comparisons": comparisons,
        "observations": [
            "Within each OS the v1/v2 application source identity, original fixture, registry lock, requested native feature union and settings match; distinct native library hashes and both OS content-manifest identities are retained.",
            "Both bodies share every selected sample tick. First contact is tick6 in both modes; the full observation reports zero CCD-active samples and identical contact sample counts in each compared case.",
            "The first selected state difference is translation before first contact (tick5, about1.19e-7m at120Hz or2.38e-7m at60Hz); velocities, spin and orientation still match there. Later contact responses diverge.",
            "The original fixture's actual final H failures remain authoritative. Higher-precision analytical-inertia readouts of the same published states also increase, but do not expose private native angular state or establish a complete internal mechanism.",
        ], "decision": report["decision"]}
    args.output.with_name("stock-contact-review-director.json").write_text(json.dumps(compact, indent=2) + "\n")
    print(json.dumps({"controls": len(controls), "cases": sum(len(c["cases"]) for c in controls), "source_fixture_sha256": FIXTURE_SHA256}))


if __name__ == "__main__":
    main()
