#!/usr/bin/env python3
"""Check retained ES-006 passage calibration against actual shipped source assets.

This is offline provenance/registration QA, never an image-to-collision engine.
The explicitly authored route boundary is retained in JSON. Artwork, transforms,
capsules and route edits invalidate it; they do not silently recalibrate it.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]


def read(path: Path) -> dict:
    return json.loads(path.read_text())


def resource(root: Path, value: str) -> Path:
    if not value.startswith("res://"):
        raise ValueError(f"Not a project resource: {value}")
    path = (root / value[6:]).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError(f"Resource escapes project: {value}")
    return path


def near(a: float, b: float) -> bool:
    return math.isfinite(a) and math.isfinite(b) and abs(a - b) <= 1e-7


class Validator:
    def __init__(self, project: Path, authoring: Path):
        self.project = project.resolve()
        self.authoring = authoring.resolve()
        self.checks: list[dict] = []
        self.measurements: dict = {}

    def check(self, name: str, ok: bool, **detail) -> None:
        self.checks.append({"id": name, "ok": bool(ok), **detail})

    def mechanism(self, machine_id: str, record: dict) -> None:
        c = record["passage_clearance"]
        b = c["binding"]
        prefix = machine_id + "/"
        machinery = read(self.project / record["machinery_path"])
        mechanism = next(m for m in machinery["mechanisms"] if m["id"] == machine_id)
        component = next(p for p in mechanism["components"] if p["id"] == c["component_id"])
        spatial = read(resource(self.project, b["spatial_sidecar"]))
        capsule = b["standing_capsule"]
        gate = next(g for g in spatial["obstacles"] if g["id"] == b["gate_id"])
        support = next(g for g in spatial["surfaces"] if g["id"] == b["support_surface"]["id"])

        self.check(prefix + "retained_record_matches_runtime", mechanism["fixture"].get("passage_clearance") == c)
        self.check(prefix + "schema_model", c.get("schema_version") == 1 and c.get("model") in ("horizontal_boundary", "overhead_boundary"))
        self.check(prefix + "explicit_authored_scope", "authored route cross-section proxy" in c.get("measurement", ""))
        defaults = {"offset_m": [0, 0], "depth_m": 0, "parallax": 1}
        for field in ("albedo", "translation_m", "offset_m", "dimensions_px", "extent_m", "depth_m", "parallax"):
            self.check(prefix + "bound_component_" + field, component.get(field, defaults.get(field)) == b[field])
        self.check(prefix + "bound_source_frame", spatial["image_size_px"] == b["dimensions_px"] and spatial["extent_m"] == b["extent_m"])
        self.check(prefix + "bound_actor", all(spatial["actor"][k] == capsule[k] for k in ("height_m", "crouch_height_m", "radius_m", "z_m")))
        self.check(prefix + "bound_gate", gate["points_px"] == b["gate_points_px"] and gate.get("machinery_id") == machine_id and gate["z_m"] == capsule["z_m"])
        self.check(prefix + "bound_support_surface", support == b["support_surface"])

        albedo = resource(self.project, b["albedo"])
        actual_sha = hashlib.sha256(albedo.read_bytes()).hexdigest()
        self.check(prefix + "source_albedo_sha256", actual_sha == c["source_albedo_sha256"], actual_sha256=actual_sha)
        with Image.open(albedo) as source:
            self.check(prefix + "source_native_dimensions", list(source.size) == b["dimensions_px"])
            witness = c["source_witness_px"]
            x, y = int(witness[0]), int(witness[1])
            in_frame = 0 <= x < source.width and 0 <= y < source.height
            alpha = source.convert("RGBA").getpixel((x, y))[3] if in_frame else -1
        self.check(prefix + "independent_alpha_support_witness", in_frame and alpha > c["source_alpha_threshold"], pixel_xy=[x, y], actual_alpha=alpha, threshold=c["source_alpha_threshold"])

        px_m = [b["dimensions_px"][i] / b["extent_m"][i] for i in (0, 1)]
        overhead = c["model"] == "overhead_boundary"
        axis = 1 if overhead else 0
        screen_sign = -1 if overhead else 1
        rest = c["source_witness_px"][axis] + b["offset_m"][axis] * px_m[axis] * screen_sign
        opened = rest + b["translation_m"][axis] * px_m[axis] * screen_sign
        self.check(prefix + "registered_rest_boundary", near(rest, c["rest_boundary_px"]))
        self.check(prefix + "registered_open_boundary", near(opened, c["open_boundary_px"]))
        if overhead:
            limit = capsule["reference_foot_px"][1] - capsule["height_m"] * px_m[1] - c["margin_px"]
            crouch_limit = capsule["reference_foot_px"][1] - capsule["crouch_height_m"] * px_m[1] - c["margin_px"]
        else:
            side = 1 if opened > rest else -1
            gate_x = b["gate_points_px"][0][0]
            limit = gate_x + side * (capsule["radius_m"] * px_m[0] + c["margin_px"])
            crouch_limit = limit
        self.check(prefix + "capsule_clearance_limit", near(limit, c["capsule_limit_px"]))
        self.check(prefix + "one_source_pixel_margin", c["margin_px"] == 1)
        denominator = opened - rest
        standing = (limit - rest) / denominator if denominator else float("nan")
        crouched = (crouch_limit - rest) / denominator if denominator else float("nan")
        self.check(prefix + "standing_crossing_within_travel", math.isfinite(standing) and 0 <= standing <= 1)
        self.check(prefix + "crouching_crossing_within_travel", math.isfinite(crouched) and 0 <= crouched <= 1)
        self.measurements[machine_id] = {"source_witness_alpha": alpha, "registered_rest_boundary_px": rest,
            "registered_open_boundary_px": opened, "standing_capsule_limit_px": limit, "crouching_capsule_limit_px": crouch_limit,
            "standing_clearance_fraction": standing, "crouching_clearance_fraction": crouched}

    def run(self) -> dict:
        doc = read(self.authoring)
        self.check("authoring/schema", doc.get("schema_version") == 1 and doc.get("classification") == "authored_capsule_passage_clearance")
        self.check("authoring/three_declared_passages", set(doc.get("mechanisms", {})) == {"low_bell_privacy_curtain", "inversion_clinic_divider", "breath_cistern_membrane"})
        for machine_id, record in doc.get("mechanisms", {}).items():
            try:
                self.mechanism(machine_id, record)
            except (KeyError, ValueError, StopIteration, OSError, TypeError) as error:
                self.check(machine_id + "/readable_bound_inputs", False, error=str(error))
        passed = sum(item["ok"] for item in self.checks)
        return {"schema_version": 1, "qualification": "offline authored-source registration; native movement qualification is separate",
            "authoring_sha256": hashlib.sha256(self.authoring.read_bytes()).hexdigest(),
            "total": len(self.checks), "passed": passed, "failed": len(self.checks) - passed,
            "measurements": self.measurements, "checks": self.checks}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=ROOT)
    parser.add_argument("--authoring", type=Path, default=ROOT / "art_source/006_passage_clearance.json")
    parser.add_argument("--output", type=Path, default=ROOT / "art_source/006_qa/passage-clearance-source.json")
    args = parser.parse_args()
    result = Validator(args.project, args.authoring).run()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(f'Authored passage source checks: {result["passed"]}/{result["total"]} passed; {result["failed"]} failed.')
    for item in result["checks"]:
        if not item["ok"]:
            print("FAIL " + item["id"])
    return 1 if result["failed"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
