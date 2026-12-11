// A positive proxy shell may overlap even though the real surfaces are still
// separated. Only after a real future impact has been admitted, retain the
// last strictly separated sample reached by conservative advancement on the
// SAME native COM/nlerp Sweep. This never repairs a pose or changes a collider.
#[cfg(debug_assertions)]
static ENTROPY_ZERO_GAP_CONTINUATION: [core::sync::atomic::AtomicU64; 4] = [
    core::sync::atomic::AtomicU64::new(0), core::sync::atomic::AtomicU64::new(0),
    core::sync::atomic::AtomicU64::new(0), core::sync::atomic::AtomicU64::new(0),
];

#[cfg(debug_assertions)]
pub(super) fn entropy_zero_gap_continuation_counts() -> [u64; 4] {
    ENTROPY_ZERO_GAP_CONTINUATION.each_ref().map(|v|
        v.load(core::sync::atomic::Ordering::Relaxed))
}

fn entropy_zero_gap_safe_fraction(
    dispatcher: &dyn QueryDispatcher,
    shape1: &dyn Shape, sweep1: &Sweep,
    shape2: &dyn Shape, sweep2: &Sweep,
    limit: Real,
) -> Option<Real> {
    #[cfg(debug_assertions)]
    ENTROPY_ZERO_GAP_CONTINUATION[0].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
    let radius = |shape: &dyn Shape, sweep: &Sweep| {
        let sphere = shape.compute_local_bounding_sphere();
        sphere.radius + (sphere.center - sweep.local_center).length()
    };
    let speed_bound = ((sweep2.c2-sweep2.c1)-(sweep1.c2-sweep1.c1)).length()
        + radius(shape1,sweep1)*entropy_nlerp_angular_speed_bound(sweep1)
        + radius(shape2,sweep2)*entropy_nlerp_angular_speed_bound(sweep2);
    if !speed_bound.is_finite() || speed_bound <= 0.0 || limit <= 0.0 { return None; }
    let mut fraction: Real = 0.0;
    let mut last_separated: Real = 0.0;
    for _ in 0..96 {
        #[cfg(debug_assertions)]
        ENTROPY_ZERO_GAP_CONTINUATION[2].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
        let pose1 = sweep1.transform_at(fraction);
        let pose2 = sweep2.transform_at(fraction);
        let pos12 = pose1.inv_mul(&pose2);
        let remaining = limit-fraction;
        let margin = speed_bound*remaining.max(0.0) + 64.0*Real::EPSILON;
        match dispatcher.closest_points(&pos12,shape1,shape2,margin).ok()? {
            parry::query::ClosestPoints::Intersecting => {
                // The initial-overlap/contact path is never suppressed. The
                // new result must be a positive, actually queried separated
                // pose; the intersecting endpoint is only an admission proof.
                if fraction == 0.0 {
                    #[cfg(debug_assertions)]
                    ENTROPY_ZERO_GAP_CONTINUATION[3].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
                    return None;
                }
                if last_separated > 0.0 && last_separated < limit {
                    #[cfg(debug_assertions)]
                    ENTROPY_ZERO_GAP_CONTINUATION[1].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
                    return Some(last_separated);
                }
                return None;
            }
            parry::query::ClosestPoints::Disjoint => return None,
            parry::query::ClosestPoints::WithinMargin(p1,p2) => {
                let distance = (pos12*p2-p1).length();
                if !distance.is_finite() || distance <= 0.0 || remaining <= 0.0 {
                    return None;
                }
                last_separated = fraction;
                // Distance / a global material-point speed bound advances
                // monotonically without crossing an unqueried real contact.
                // next_up only escapes representational stalling; a result
                // still requires a later real intersection and returns the
                // PREVIOUS strictly separated sample. Iterations are bounded.
                let next = (fraction + distance/speed_bound).min(limit);
                fraction = if next > fraction { next } else { fraction.next_up().min(limit) };
                if fraction <= last_separated { return None; }
            }
        }
    }
    None // Exhaustion is evidence of no certified continuation, never a hit.
}
