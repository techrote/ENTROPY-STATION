"""Isolated empty-manifold recycling candidate; no global cache/solver disable."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once

PAIR_UPDATE_SHA256 = "3610cb4653cd87cb25e3509a1c2c60063d02a2ca573392ec72fff1f6116b5016"


def apply_empty_contact_recycle(source: Path, reports: Path, dimension: str):
    path = source / "src/geometry/narrow_phase/pair_update.rs"
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != PAIR_UPDATE_SHA256:
        raise RuntimeError("Expected exact original Rapier contact-recycling source")
    before = """            // A pair without contacts has an (unknown) separation larger than
            // the prediction distance. Cap its recycle window by the
            // prediction distance so an incoming contact can't be missed.
            let max_drift = if rigid.has_any_active_contact() {
                contact_recycle_distance
            } else {
                contact_recycle_distance.min(prediction_distance)
            };"""
    after = """            // ES-PHYSICAL-005: an empty manifold has no certified separation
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
    modified = _replace_once(original.decode(), before, after).encode()
    row = _record_patch(path, original, modified, reports, "rapier" + dimension + "-empty-contact-recycle")
    row.update(disposition="EXPERIMENTAL_HOLD", policy="no uncertified relative drift for empty contact manifolds",
        active_contact_recycling_changed=False, prediction_distance_changed=False, solver_settings_changed=False)
    return row
