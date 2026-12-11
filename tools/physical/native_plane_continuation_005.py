"""Use a certified support-plane lower bound and shared pair query direction."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once, FRAGMENTS

PREDECESSOR_SHA256 = "29df92cfb2d09b856532adac9b06286486675970ae9a70561ffa6bb40cca8e75"


def apply_plane_continuation(source: Path, reports: Path):
    path = source / "src/dynamics/ccd/sweeps.rs"
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != PREDECESSOR_SHA256:
        raise RuntimeError("Plane continuation requires the exact retained first-continuation source")
    text = original.decode()
    prior = (FRAGMENTS / "zero_gap_safe_continuation.rs.inc").read_text()
    prior_function = prior[prior.index("fn entropy_zero_gap_safe_fraction("):]
    fragment = FRAGMENTS / "zero_gap_plane_continuation.rs.inc"
    text = _replace_once(text, prior_function, fragment.read_text())
    before = """        } else if entropy_sweep_physical_hit(
            dispatcher, fast.collider.shape.as_ref(), &sub.sweep, co2.shape.as_ref(), &sweep2,
        ).is_none() {
            continue;
        }"""
    after = """        } else {
            // Both bodies must ask the identical physical question. A common
            // pair direction avoids independent finite-precision truncation
            // fractions whose combined poses were never queried together.
            let physical_hit = if ch1.into_raw_parts() < ch2.into_raw_parts() {
                entropy_sweep_physical_hit(dispatcher, fast.collider.shape.as_ref(),
                    &sub.sweep, co2.shape.as_ref(), &sweep2)
            } else {
                entropy_sweep_physical_hit(dispatcher, co2.shape.as_ref(),
                    &sweep2, fast.collider.shape.as_ref(), &sub.sweep)
            };
            if physical_hit.is_none() { continue; }
        }"""
    text = _replace_once(text,before,after)
    before = """            entropy_zero_gap_safe_fraction(
                dispatcher, fast.collider.shape.as_ref(), &sub.sweep,
                co2.shape.as_ref(), &sweep2, limit,
            ).unwrap_or(hit.fraction)"""
    after = """            let continuation = if ch1.into_raw_parts() < ch2.into_raw_parts() {
                entropy_zero_gap_safe_fraction(dispatcher, fast.collider.shape.as_ref(),
                    &sub.sweep, co2.shape.as_ref(), &sweep2, 1.0)
            } else {
                entropy_zero_gap_safe_fraction(dispatcher, co2.shape.as_ref(),
                    &sweep2, fast.collider.shape.as_ref(), &sub.sweep, 1.0)
            };
            continuation.filter(|fraction| *fraction < limit).unwrap_or(hit.fraction)"""
    text = _replace_once(text,before,after)
    row = _record_patch(path,original,text.encode(),reports,"rapier3d-zero-gap-plane-continuation")
    row.update(disposition="EXPERIMENTAL_HOLD_UNSELECTED",fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
        positive_predecessor_gap_toi_unchanged=True,initial_overlap_unchanged=True,native_substep_limit_changed=False,
        advance_clearance="support-plane lower separation bound minus epsilon times128relative-geometry-scale plus8native-COM-coordinate-scale",
        no_progress="stop on non-increasing representable fraction; uncertainty permits only a previously certified prefix",
        pair_order="same collider-handle canonical direction and full Sweep interval; per-body TOI limit applied after common query",
        floating_error_guard_is_not_acceptance_tolerance=True,maximum_queries_per_zero_time_candidate=96)
    return row
