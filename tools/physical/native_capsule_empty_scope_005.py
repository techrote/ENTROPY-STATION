"""Keep the empty-manifold correction inside the qualified 3D capsule scope.

This is an independent derivative of the previously frozen narrowed capsule
candidate. It restores the original empty-pair policy for every other shape
pair and the entire 2D crate; active-contact caching is unchanged everywhere.
"""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once

EXPECTED = {
    "2d": "6060f40471c775122afb7eedcee301df247e98e8e37c6196460c2c5d27e239f5",
    "3d": "99239ff87419ed0dd7d4642c817c2ea41656014c8ff3430b725e9fa65dbd36bd",
}
BEFORE = """            // ES-PHYSICAL-005: an empty manifold has no certified separation
            // margin. It may be only one ulp outside the prediction boundary.
            // Recycling it through a positive drift can suppress the first
            // contact, including at a CCD-clamped positive-gap endpoint. Keep
            // empty-pair reuse only when relative geometry is unchanged; active
            // contact recycling, frozen arms and all thresholds stay intact.
            let max_drift = if rigid.has_any_active_contact() {
                contact_recycle_distance
            } else {
                0.0
            };"""
ORIGINAL = """            // A pair without contacts has an (unknown) separation larger than
            // the prediction distance. Cap its recycle window by the
            // prediction distance so an incoming contact can't be missed.
            let max_drift = if rigid.has_any_active_contact() {
                contact_recycle_distance
            } else {
                contact_recycle_distance.min(prediction_distance)
            };"""
SCOPED = """            // ES-PHYSICAL-005 scoped capsule correction: a separated capsule
            // pair can enter its two-witness support region after any positive
            // relative drift. Only this pair type uses the qualified empty
            // cache policy; other geometry retains its original policy.
            // Active-contact recycling and all numerical thresholds stay intact.
            let max_drift = if rigid.has_any_active_contact() {
                contact_recycle_distance
            } else if co1.shape.as_capsule().is_some() && co2.shape.as_capsule().is_some() {
                0.0
            } else {
                contact_recycle_distance.min(prediction_distance)
            };"""


def apply_capsule_empty_scope(source: Path, reports: Path, dimension: str) -> dict:
    path = source / "src/geometry/narrow_phase/pair_update.rs"
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != EXPECTED.get(dimension):
        raise RuntimeError("Capsule empty scope requires the exact narrowed predecessor")
    modified = _replace_once(original.decode(), BEFORE, SCOPED if dimension == "3d" else ORIGINAL).encode()
    if dimension == "2d" and hashlib.sha256(modified).hexdigest() != "3610cb4653cd87cb25e3509a1c2c60063d02a2ca573392ec72fff1f6116b5016":
        raise RuntimeError("2D original-source restoration mismatch")
    row = _record_patch(path, original, modified, reports, "rapier" + dimension + "-capsule-empty-scope")
    row.update(disposition="EXPERIMENTAL_HOLD_UNSELECTED", active_contact_recycling_changed=False,
               solver_settings_changed=False, original_2d_source_restored=dimension == "2d",
               scope="3D capsule/capsule empty contacts only; original policy for every other pair")
    return row
