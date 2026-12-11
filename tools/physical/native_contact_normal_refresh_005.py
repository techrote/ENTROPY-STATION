"""Invalidate only contact caches whose frozen world normal is no longer covariant."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once

PAIR_PREDECESSORS = {
    "3610cb4653cd87cb25e3509a1c2c60063d02a2ca573392ec72fff1f6116b5016": "original",
    "6060f40471c775122afb7eedcee301df247e98e8e37c6196460c2c5d27e239f5": "empty-manifold",
    "99239ff87419ed0dd7d4642c817c2ea41656014c8ff3430b725e9fa65dbd36bd": "narrowed-capsule940f0587",
    "103aac56e5cc000efb60cc674b1450b815f0a368c95284a7b6fe752ef7495b8b": "D047-scoped-capsule2b251ecf",
}


def apply_contact_normal_refresh(source: Path, reports: Path):
    path = source / "src/geometry/narrow_phase/pair_update.rs"
    original = path.read_bytes()
    before_hash = hashlib.sha256(original).hexdigest()
    if before_hash not in PAIR_PREDECESSORS:
        raise RuntimeError("Contact-normal refresh requires an authenticated independently selected predecessor")
    before = "                if drift <= state.max_drift && rot_cos > 0.98 {"
    after = """                // The cache stores a world-space solver normal. A body's
                // current material frame must still transform each manifold's
                // local normal to that same vector (opposite on body2).
                // Subshape poses are included exactly as in the full update.
                // A failed geometric invariant requires a normal narrow-phase
                // update; all prediction/drift/solver tolerances stay intact.
                let normal_roundoff = 32.0 * Real::EPSILON;
                let original_cache_eligible = drift <= state.max_drift && rot_cos > 0.98;
                let cached_normals_current = !original_cache_eligible || pair.rigid().is_none_or(|rigid| {
                    rigid.manifolds.iter().all(|manifold| {
                        if manifold.points.is_empty() { return true; }
                        let world1 = manifold.subshape_pos1().prepend_to(&co1.pos);
                        let world2 = manifold.subshape_pos2().prepend_to(&co2.pos);
                        let normal = manifold.data.normal;
                        (world1.rotation * manifold.local_n1 - normal).length_squared()
                            <= normal_roundoff * normal_roundoff
                            && (world2.rotation * manifold.local_n2 + normal).length_squared()
                                <= normal_roundoff * normal_roundoff
                    })
                });
                #[cfg(debug_assertions)]
                {
                    if original_cache_eligible {
                        ENTROPY_NORMAL_CACHE_CHECKS.fetch_add(1, core::sync::atomic::Ordering::Relaxed);
                        if !cached_normals_current {
                            ENTROPY_NORMAL_CACHE_REFRESHES.fetch_add(1, core::sync::atomic::Ordering::Relaxed);
                        }
                    }
                }
                if original_cache_eligible && cached_normals_current {"""
    text = _replace_once(original.decode(), before, after)
    marker = "use parry::utils::PoseOpt;\n"
    counters = """
#[cfg(debug_assertions)]
static ENTROPY_NORMAL_CACHE_CHECKS: core::sync::atomic::AtomicU64 = core::sync::atomic::AtomicU64::new(0);
#[cfg(debug_assertions)]
static ENTROPY_NORMAL_CACHE_REFRESHES: core::sync::atomic::AtomicU64 = core::sync::atomic::AtomicU64::new(0);
#[cfg(debug_assertions)]
pub(super) fn entropy_normal_refresh_counts() -> [u64; 2] {
    [ENTROPY_NORMAL_CACHE_CHECKS.load(core::sync::atomic::Ordering::Relaxed),
     ENTROPY_NORMAL_CACHE_REFRESHES.load(core::sync::atomic::Ordering::Relaxed)]
}
"""
    text = _replace_once(text, marker, marker + counters)
    row = _record_patch(path, original, text.encode(), reports, "rapier3d-contact-normal-refresh")
    row.update(predecessor=PAIR_PREDECESSORS[before_hash], disposition="EXPERIMENTAL_HOLD_UNSELECTED",
               solver_parameters_changed=False, contact_recycle_distance_changed=False,
               additional_substeps=False, normal_comparison_roundoff_units=32,
               normal_frame="current collider and manifold subshape frames; body2 normal sign reversed",
               diagnostic_counts="debug builds only; atomics are absent from release builds")
    return row


def expose_normal_refresh_counts(source: Path, reports: Path):
    path = source / "src/geometry/narrow_phase/mod.rs"
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != NORMAL_MODULE_SHA256:
        raise RuntimeError("Unexpected original NarrowPhase module")
    text = _replace_once(original.decode(), "impl NarrowPhase {\n", """impl NarrowPhase {
    /// Experimental debug-only completed-run normal-cache counters.
    #[cfg(debug_assertions)]
    pub fn entropy_normal_refresh_counts() -> [u64; 2] {
        pair_update::entropy_normal_refresh_counts()
    }
""")
    return _record_patch(path, original, text.encode(), reports, "rapier3d-normal-refresh-observer")


NORMAL_MODULE_SHA256 = "6acba93ea61a967c78a49a140b9f77e3d6ba7e4143fb5cbfee302e3fc91a8283"
