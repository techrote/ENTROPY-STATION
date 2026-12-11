"""Conservatively handle every uncertain prefix after an admitted future hit."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once, FRAGMENTS

PREDECESSOR = "3f49d0a3592439573d76587f439db363bf9d489c7c2c0c530597bf90d98b0a8c"


def apply_conservative_continuation(source: Path, reports: Path):
    path=source / "src/dynamics/ccd/sweeps.rs"
    original=path.read_bytes()
    if hashlib.sha256(original).hexdigest()!=PREDECESSOR:
        raise RuntimeError("Conservative caller contract requires exact plane-v2 predecessor")
    text=original.decode()
    prior=(FRAGMENTS / "zero_gap_plane_continuation.rs.inc").read_text()
    fragment=FRAGMENTS / "zero_gap_conservative_continuation.rs.inc"
    text=_replace_once(text,prior,fragment.read_text())
    before="""        let hit = sweep_time_of_impact(
            &proxy1_gap, &sub.sweep, &proxy2_gap, &sweep2, limit, cast_slop,
        );
        // Keep every positive predecessor result. Only a zero-time proxy
        // result with a proven uninflated future impact may request a finite
        // last-separated continuation on the same native sweeps.
        let accepted_fraction = if hit.fraction == 0.0 {
            let continuation = if ch1.into_raw_parts() < ch2.into_raw_parts() {
                entropy_zero_gap_safe_fraction(dispatcher, fast.collider.shape.as_ref(),
                    &sub.sweep, co2.shape.as_ref(), &sweep2, 1.0)
            } else {
                entropy_zero_gap_safe_fraction(dispatcher, co2.shape.as_ref(),
                    &sweep2, fast.collider.shape.as_ref(), &sub.sweep, 1.0)
            };
            continuation.filter(|fraction| *fraction < limit).unwrap_or(hit.fraction)
        } else { hit.fraction };
        if 0.0 < accepted_fraction && accepted_fraction < limit {
            best = Some(accepted_fraction);
            limit = accepted_fraction;
        }"""
    after="""        let rotating = start.rotation != end.rotation || start2.rotation != end2.rotation;
        // A shared direction/full interval makes the rotating pair's preferred
        // gap endpoint independent of which body asks the question.
        let hit = if !rotating {
            sweep_time_of_impact(&proxy1_gap,&sub.sweep,&proxy2_gap,&sweep2,limit,cast_slop)
        } else if ch1.into_raw_parts() < ch2.into_raw_parts() {
            sweep_time_of_impact(&proxy1_gap,&sub.sweep,&proxy2_gap,&sweep2,1.0,cast_slop)
        } else {
            sweep_time_of_impact(&proxy2_gap,&sweep2,&proxy1_gap,&sub.sweep,1.0,cast_slop)
        };
        let positive_root = hit.status == SweepToiStatus::Hit && hit.fraction.is_finite()
            && hit.fraction > 0.0 && hit.fraction < 1.0;
        let accepted = if !rotating && positive_root {
            Some(hit.fraction) // Preserve the historical translated positive root.
        } else {
            let preferred = if positive_root { hit.fraction } else { 1.0 };
            if ch1.into_raw_parts() < ch2.into_raw_parts() {
                entropy_zero_gap_safe_fraction(dispatcher,fast.collider.shape.as_ref(),
                    &sub.sweep,co2.shape.as_ref(),&sweep2,preferred,!positive_root)
            } else {
                entropy_zero_gap_safe_fraction(dispatcher,co2.shape.as_ref(),
                    &sweep2,fast.collider.shape.as_ref(),&sub.sweep,preferred,!positive_root)
            }
        };
        // Some(0) is a conservative hold after a certified future collision.
        // None is only confirmed initial overlap, left to contact resolution.
        // The unchanged scheduler consumes positive time in at most8 substeps.
        if let Some(fraction) = accepted {
            if fraction.is_finite() && fraction >= 0.0 && fraction < limit {
                best=Some(fraction);limit=fraction;
            }
        }"""
    text=_replace_once(text,before,after)
    # Use identical native pose arithmetic for admission and prefix queries.
    start=text.index("fn entropy_sweep_physical_hit(")
    head,tail=text[:start],text[start:]
    tail=_replace_once(tail,"""    let radius = |shape: &dyn Shape, sweep: &Sweep| {
        let sphere = shape.compute_local_bounding_sphere();
        sphere.radius + (sphere.center - sweep.local_center).length()
    };""", """    let a=sweep1.transform_at(0.0);let b=sweep2.transform_at(0.0);
    let inverse=a.rotation.inverse();
    let initial=Pose::from_parts(inverse*(b.translation-a.translation),inverse*b.rotation);
    // Only an explicitly separated start can admit the new continuation.
    // Initial contact/overlap and unsupported intersection queries retain
    // their existing contact-solver path.
    if !matches!(dispatcher.intersection_test(&initial,shape1,shape2),Ok(result) if !result.intersecting) {
        return None;
    }
    let radius = |shape: &dyn Shape, sweep: &Sweep| {
        let sphere = shape.compute_local_bounding_sphere();
        sphere.radius + (sphere.center - sweep.local_center).length()
    };""")
    tail=_replace_once(tail,"        let pos12 = pose1.inv_mul(&pose2);", """        let inverse = pose1.rotation.inverse();
        let pos12 = Pose::from_parts(inverse*(pose2.translation-pose1.translation),
            inverse*pose2.rotation);""")
    text=head+tail
    row=_record_patch(path,original,text.encode(),reports,"rapier3d-conservative-continuation-caller")
    row.update(disposition="EXPERIMENTAL_HOLD_UNSELECTED",fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
        native_substep_limit_changed=False,maximum_prefix_queries=96,physical_shape_or_solver_tolerance_changed=False,
        uncertain_advance="explicit Some(0) hold or earlier certified prefix; no None-to-full-step conversion",
        initial_overlap="confirmed initial intersection remains None/contact-solver responsibility",
        no_progress="terminate on scalar or actual native-pose representational stall",
        positive_rotating_roots="canonical pair direction, entire prefix certified before use",
        zero_failed_rotating_root="first positive certified prefix; uncertain start conservatively held")
    return row
