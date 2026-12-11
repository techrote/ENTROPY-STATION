"""Opt-in geometric speculative capsule support and incomplete-feature refresh."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once, FRAGMENTS, CAPSULE_SOURCE

PARALLEL_CAPSULE_SHA256 = "313e91a5400a39b71b36b8a980e429701cd68a6e603a8043bf7d73539a2a751c"
EMPTY_RECYCLE_SHA256 = "6060f40471c775122afb7eedcee301df247e98e8e37c6196460c2c5d27e239f5"


def apply_capsule_speculative_support(source: Path, reports: Path):
    path = source / CAPSULE_SOURCE
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != PARALLEL_CAPSULE_SHA256:
        raise RuntimeError("Capsule support requires exact qualified parallel-manifold predecessor")
    fragment = FRAGMENTS / "capsule_speculative_support.rs.inc"
    marker = "    // ES-PHYSICAL-005 isolated correction: a genuinely parallel lateral\n"
    modified = _replace_once(original.decode(), marker, fragment.read_text() + marker).encode()
    row = _record_patch(path, original, modified, reports, "parry3d-capsule-speculative-support")
    row.update(fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
               physical_geometry_changed=False, prediction_distance_changed=False,
               policy="two actual capsule-surface witnesses sharing the contact normal within local floating-point roundoff",
               disposition="EXPERIMENTAL_HOLD_UNSELECTED")
    return row


def apply_capsule_feature_refresh(source: Path, reports: Path):
    path = source / "src/geometry/narrow_phase/pair_update.rs"
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != EMPTY_RECYCLE_SHA256:
        raise RuntimeError("Capsule feature refresh requires exact empty-manifold predecessor")
    before = """            let max_drift = if rigid.has_any_active_contact() {
                contact_recycle_distance"""
    after = """            // A one-point capsule pair does not certify that the opposite
            // endpoint remains outside prediction. In particular, first entry
            // can admit one endpoint just before the second becomes eligible.
            // Refresh this incomplete geometry after relative movement; keep
            // fully represented two-point support and all other shape caches.
            let unresolved_capsule_feature = co1.shape.as_capsule().is_some()
                && co2.shape.as_capsule().is_some()
                && rigid.manifolds.iter().any(|manifold| manifold.points.len() < 2);
            let max_drift = if rigid.has_any_active_contact() && !unresolved_capsule_feature {
                contact_recycle_distance"""
    modified = _replace_once(original.decode(), before, after).encode()
    row = _record_patch(path, original, modified, reports, "rapier3d-capsule-feature-refresh")
    row.update(disposition="EXPERIMENTAL_HOLD_UNSELECTED", non_capsule_recycling_changed=False,
               solver_settings_changed=False, policy="no uncertified drift for incomplete capsule support features")
    return row
