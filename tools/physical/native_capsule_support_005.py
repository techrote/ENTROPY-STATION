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
    fragment = FRAGMENTS / "capsule_feature_reach.rs.inc"
    marker = "    // `has_any_active_contact` walk below (whose result recycling cannot change).\n"
    text = _replace_once(original.decode(),
        marker + "    if contact_recycle_distance > 0.0 {",
        marker + fragment.read_text() + "    if contact_recycle_distance > 0.0 && !incomplete_capsule_support {")
    text = _replace_once(text, "        outcome = OUTCOME_FULL;\n        let friction", """        // The geometry certificate above changes candidate collection only.
        // Existing per-point solver reach/admission remains unchanged below.
        let effective_prediction_distance = capsule_feature_reach
            .map_or(effective_prediction_distance, |reach| reach.max(effective_prediction_distance));

        outcome = OUTCOME_FULL;
        let friction""")
    modified = text.encode()
    row = _record_patch(path, original, modified, reports, "rapier3d-capsule-feature-refresh")
    row.update(disposition="EXPERIMENTAL_HOLD_UNSELECTED", non_capsule_recycling_changed=False,
               solver_settings_changed=False, fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
               policy="refresh a one-to-two physical capsule feature transition; extra candidate reach requires a true physical cast")
    return row
