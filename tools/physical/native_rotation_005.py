"""Independent rotational relative-sweep admission experiment (3D only)."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once, FRAGMENTS

SWEPT_INDEX_SHA256 = "2d12706d01ad63921c2823c640e01eb99f218f05b1fa4768655f2208ae34d480"


def apply_rotating_relative_sweep(source: Path, reports: Path):
    path = source / "src/dynamics/ccd/sweeps.rs"
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != SWEPT_INDEX_SHA256:
        raise RuntimeError("Rotational experiment requires exact eager capsule-BVH predecessor source")
    text = original.decode()
    text = _replace_once(text, "if !is_bullet(fast.body) || fast.collider.is_sensor() || start.rotation != end.rotation {",
        "if !is_bullet(fast.body) || fast.collider.is_sensor() {")
    text = _replace_once(text,
        "    let origin_bounds = fast.collider.shape.compute_aabb(start)\n        .merged(&fast.collider.shape.compute_aabb(end)).loosened(cast_slop);",
        "    let origin_bounds = entropy_rotating_sweep_bounds(fast.collider.shape.as_ref(), start, end, sub.sweep.local_center, cast_slop);")
    text = _replace_once(text,
        "        if start2.rotation != end2.rotation {\n            continue; // Endpoint-union bounds are conservative only for translation.\n        }\n        let target_bounds = co2.shape.compute_aabb(&start2)\n            .merged(&co2.shape.compute_aabb(&end2)).loosened(cast_slop);",
        "        let local_com2 = parent2.pos_wrt_parent.inverse_transform_point(rb2.mprops.local_mprops.local_com);\n"
        "        let sweep2 = Sweep::from_poses(&start2, &end2, local_com2);\n"
        "        let target_bounds = entropy_rotating_sweep_bounds(co2.shape.as_ref(), &start2, &end2, local_com2, cast_slop);")
    start = text.index("        let pos12 = start.inv_mul(&start2);", text.index("fn entropy_relative_convex_bullet_fraction"))
    end_marker = "        let sweep2 = Sweep::from_poses(&start2, &end2, local_com2);\n"
    end = text.index(end_marker, start) + len(end_marker)
    block = text[start:end]
    remove = "        let local_com2 = parent2.pos_wrt_parent\n            .inverse_transform_point(rb2.mprops.local_mprops.local_com);\n" + end_marker
    if not block.endswith(remove): raise RuntimeError("Unexpected physical-hit gate boundary")
    translation_gate = block[:-len(remove)]
    replacement = "        if start.rotation == end.rotation && start2.rotation == end2.rotation {\n" + translation_gate + "        } else if entropy_sweep_physical_hit(\n" \
        "            dispatcher, fast.collider.shape.as_ref(), &sub.sweep, co2.shape.as_ref(), &sweep2,\n" \
        "        ).is_none() {\n            continue;\n        }\n"
    text = text[:start] + replacement + text[end:]
    text = _replace_once(text,
        "        if start.rotation != end.rotation {\n            continue; // Preserve the predecessor's translation-only scope.\n        }\n"
        "        let bounds = collider.shape.compute_aabb(&start)\n            .merged(&collider.shape.compute_aabb(&end)).loosened(cast_slop);",
        "        let local_com = parent.pos_wrt_parent.inverse_transform_point(body.mprops.local_mprops.local_com);\n"
        "        let bounds = entropy_rotating_sweep_bounds(collider.shape.as_ref(), &start, &end, local_com, cast_slop);")
    fragment = FRAGMENTS / "rotating_sweep_certificate.rs.inc"
    marker = "/// Fake hook that simply detects if hooks are enabled during CCD."
    text = _replace_once(text, marker, fragment.read_text() + "\n" + marker)
    row = _record_patch(path, original, text.encode(), reports, "rapier3d-rotating-relative-sweep")
    row.update(fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
        disposition="EXPERIMENTAL_HOLD_UNSELECTED", physical_admission="uninflated actual-Sweep intersection certificate",
        motion_model="Parry Sweep COM interpolation plus quaternion nlerp in admission and gap TOI",
        translated_pair_gate_changed=False, physical_shapes_inflated=False,
        limits="96 conservative-advance iterations; exhausted or unsupported queries do not admit a collision")
    return row
