"""Opt-in positive-gap CCD continuation inside the predecessor proxy shell."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once

PREDECESSORS = {
    "2d12706d01ad63921c2823c640e01eb99f218f05b1fa4768655f2208ae34d480": "capsule-bvh",
    "0889e8dc52adfcc6376887c9baeac13a3478e36198dfea16b5ba5de07daf2811": "capsule-bvh-rotating",
}


def apply_gap_continuation(source: Path, reports: Path, dimension: str):
    path = source / "src/dynamics/ccd/sweeps.rs"
    original = path.read_bytes()
    digest = hashlib.sha256(original).hexdigest()
    if digest not in PREDECESSORS:
        raise RuntimeError("Gap continuation requires exact authenticated swept-BVH predecessor")
    text = original.decode()
    before = """        let proxy1_gap = ToiProxy::from_points(
            sub.proxy.points(), sub.proxy.radius + cast_slop,
        );"""
    after = """        // A valid prior CCD substep may finish inside the positive-gap
        // proxy shell while the uninflated physical shapes are still separate.
        // The fixed shell then reports initial overlap (fraction zero), which
        // must not make a later certified physical impact disappear. Contract
        // only the temporary query shell to half the real current separation.
        // Physical colliders, solver slop and original acceptance bounds stay
        // unchanged. Actual initial penetration remains a contact-solver case.
        let cast_slop = match dispatcher.contact(
            &start.inv_mul(&start2), fast.collider.shape.as_ref(), co2.shape.as_ref(),
            2.0 * cast_slop,
        ) {
            Ok(Some(contact)) if contact.dist.is_finite() && contact.dist > 0.0 =>
                cast_slop.min(contact.dist * 0.5),
            _ => cast_slop,
        };
        let proxy1_gap = ToiProxy::from_points(
            sub.proxy.points(), sub.proxy.radius + cast_slop,
        );"""
    modified = _replace_once(text, before, after).encode()
    row = _record_patch(path, original, modified, reports, "rapier" + dimension + "-gap-continuation")
    row.update(disposition="EXPERIMENTAL_HOLD_UNSELECTED", predecessor=PREDECESSORS[digest],
               physical_geometry_changed=False, solver_tolerances_changed=False,
               policy="contract query-only shell below actual positive initial separation")
    return row
