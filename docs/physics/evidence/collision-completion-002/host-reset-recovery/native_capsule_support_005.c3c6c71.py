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
    text = original.decode()
    text = _replace_once(text,
        """    // `has_any_active_contact` walk below (whose result recycling cannot change).
    if contact_recycle_distance > 0.0 {""",
        """    // `has_any_active_contact` walk below (whose result recycling cannot change).
    // A newly published velocity can make the missing endpoint reachable even
    // before relative geometry changes. Always recompute incomplete capsule
    // support, including its velocity-qualified candidate reach.
    let incomplete_capsule_support = co1.shape.as_capsule().is_some()
        && co2.shape.as_capsule().is_some()
        && pair.rigid().is_some_and(|rigid| rigid.manifolds.iter().any(|m| m.points.len() == 1));
    if contact_recycle_distance > 0.0 && !incomplete_capsule_support {""")
    text = _replace_once(text, """        outcome = OUTCOME_FULL;
        let friction""", """        // Only candidate discovery is extended: a converged cast of the
        // actual uninflated translating CCD capsules must certify a real hit.
        // The existing per-point solver reach test below remains unchanged.
        // This allows the second endpoint to be considered when a one-point
        // pair was created just inside prediction before velocity publication.
        #[cfg(feature = "dim3")]
        let effective_prediction_distance = {
            let mut reach = effective_prediction_distance;
            if co1.shape.as_capsule().is_some() && co2.shape.as_capsule().is_some() {
                if let (Some(body1), Some(body2), Some(parent1), Some(parent2)) =
                    (rb1, rb2, co1.parent.as_ref(), co2.parent.as_ref()) {
                    if body1.is_dynamic() && body2.is_dynamic()
                        && body1.is_ccd_enabled() && body2.is_ccd_enabled() {
                        let end1 = body1.pos.integrate_forces_and_velocities(dt, &body1.forces, &body1.vels, &body1.mprops)
                            * parent1.pos_wrt_parent;
                        let end2 = body2.pos.integrate_forces_and_velocities(dt, &body2.forces, &body2.vels, &body2.mprops)
                            * parent2.pos_wrt_parent;
                        if end1.rotation == co1.pos.rotation && end2.rotation == co2.pos.rotation {
                            let travel = (end2.translation - co2.pos.translation)
                                - (end1.translation - co1.pos.translation);
                            let hit = query_dispatcher.cast_shapes(&pos12, co1.pos.rotation.inverse() * travel,
                                co1.shape.as_ref(), co2.shape.as_ref(), parry::query::ShapeCastOptions {
                                    max_time_of_impact: 1.0, target_distance: 0.0,
                                    stop_at_penetration: true, compute_impact_geometry_on_penetration: true,
                                });
                            if let Ok(Some(hit)) = hit {
                                if hit.status == parry::query::ShapeCastStatus::Converged
                                    && hit.time_of_impact.is_finite() && hit.time_of_impact > 0.0
                                    && hit.time_of_impact <= 1.0 && travel.length().is_finite() {
                                    reach = reach.max(prediction_distance + travel.length());
                                }
                            }
                        }
                    }
                }
            }
            reach
        };

        outcome = OUTCOME_FULL;
        let friction""")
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
    modified = _replace_once(text, before, after).encode()
    row = _record_patch(path, original, modified, reports, "rapier3d-capsule-feature-refresh")
    row.update(disposition="EXPERIMENTAL_HOLD_UNSELECTED", non_capsule_recycling_changed=False,
               solver_settings_changed=False, policy="refresh incomplete capsule features; candidate reach requires a true physical cast")
    return row
