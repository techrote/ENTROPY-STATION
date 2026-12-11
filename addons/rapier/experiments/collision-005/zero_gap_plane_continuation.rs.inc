// SUCCESSOR EXPERIMENT: query witnesses need not be the exact closest pair.
// Their Euclidean distance is an upper bound and MUST NOT drive conservative
// advancement. A support plane in their direction supplies a lower bound.
fn entropy_zero_gap_safe_fraction(
    dispatcher: &dyn QueryDispatcher,
    shape1: &dyn Shape, sweep1: &Sweep,
    shape2: &dyn Shape, sweep2: &Sweep,
    limit: Real,
) -> Option<Real> {
    #[cfg(debug_assertions)]
    ENTROPY_ZERO_GAP_CONTINUATION[0].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
    let support1 = shape1.as_support_map()?;
    let support2 = shape2.as_support_map()?;
    let radius = |shape: &dyn Shape, sweep: &Sweep| {
        let sphere = shape.compute_local_bounding_sphere();
        sphere.radius + (sphere.center - sweep.local_center).length()
    };
    let radius1 = radius(shape1,sweep1);
    let radius2 = radius(shape2,sweep2);
    let relative_travel = (sweep2.c2-sweep2.c1)-(sweep1.c2-sweep1.c1);
    let speed_bound = (relative_travel.length()
        + radius1*entropy_nlerp_angular_speed_bound(sweep1)
        + radius2*entropy_nlerp_angular_speed_bound(sweep2))*(1.0+64.0*Real::EPSILON);
    if !speed_bound.is_finite() || speed_bound <= 0.0 || limit <= 0.0 { return None; }
    // Relative geometry bounds support/rotation arithmetic. A separate native
    // COM-coordinate term covers rounding in Sweep's world-space lerp. At a
    // very large origin uncertainty therefore blocks an advance instead of
    // pretending that finite-precision translation has no error.
    // These are query arithmetic allowances, not physical contact or
    // acceptance tolerances, and are subtracted from certified clearance.
    let scale = radius1+radius2+(sweep2.c1-sweep1.c1).length()+relative_travel.length();
    let coordinate_scale = sweep1.c1.length().max(sweep1.c2.length())
        .max(sweep2.c1.length()).max(sweep2.c2.length());
    let roundoff = Real::EPSILON*(128.0*scale+8.0*coordinate_scale);
    if !roundoff.is_finite() { return None; }
    let margin = scale+speed_bound+roundoff;
    let accept = |fraction: Real| {
        if fraction > 0.0 && fraction < limit {
            #[cfg(debug_assertions)]
            ENTROPY_ZERO_GAP_CONTINUATION[1].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
            Some(fraction)
        } else { None }
    };
    let mut fraction: Real = 0.0;
    let mut last_separated: Real = 0.0;
    for _ in 0..96 {
        #[cfg(debug_assertions)]
        ENTROPY_ZERO_GAP_CONTINUATION[2].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
        let pose1 = sweep1.transform_at(fraction);
        let pose2 = sweep2.transform_at(fraction);
        // Subtract current native translations before rotating, avoiding a
        // cancellation of independently rotated large absolute origins.
        let inverse_rotation = pose1.rotation.inverse();
        let pos12 = Pose::from_parts(inverse_rotation*(pose2.translation-pose1.translation),
            inverse_rotation*pose2.rotation);
        match dispatcher.closest_points(&pos12,shape1,shape2,margin).ok()? {
            parry::query::ClosestPoints::Intersecting => {
                if fraction == 0.0 {
                    #[cfg(debug_assertions)]
                    ENTROPY_ZERO_GAP_CONTINUATION[3].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
                    return None;
                }
                return accept(last_separated);
            }
            parry::query::ClosestPoints::Disjoint => return None,
            parry::query::ClosestPoints::WithinMargin(p1,p2) => {
                let Some(axis) = (pos12*p2-p1).try_normalize() else {
                    return accept(last_separated);
                };
                let extreme1 = support1.local_support_point(axis);
                let extreme2 = support2.local_support_point(pos12.rotation.inverse()*-axis);
                let clearance = ((pos12*extreme2)-extreme1).dot(axis)-roundoff;
                if !clearance.is_finite() || clearance <= 0.0 {
                    // Unknown separation cannot authorize new advancement.
                    // A previously certified prefix remains a safe result;
                    // actual future impact was independently admitted before
                    // entering this zero-time fallback.
                    return accept(last_separated);
                }
                last_separated = fraction;
                // Half the certified material-point separation interval is
                // conservative even with the same current nlerp rotations.
                // A representational stall terminates, it never steps over an
                // uncertified point or starts an unbounded tiny-step loop.
                let next = (fraction+0.5*clearance/speed_bound).min(limit);
                if next <= fraction { return accept(last_separated); }
                fraction = next;
            }
        }
    }
    // Bounded work may return only the already certified positive prefix.
    accept(last_separated)
}
