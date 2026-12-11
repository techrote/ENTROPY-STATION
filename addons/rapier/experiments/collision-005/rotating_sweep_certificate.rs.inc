// ES-PHYSICAL-005 separate rotational-admission experiment.
// The sweep is exactly Parry's endpoint COM interpolation plus quaternion nlerp,
// as used by the conservative gap TOI. This does not substitute constant-rate
// exponential angular motion or alter physical shape dimensions.

fn entropy_rotating_sweep_bounds(
    shape: &dyn Shape, start: &Pose, end: &Pose, local_com: Vector, slop: Real,
) -> Aabb {
    if start.rotation == end.rotation {
        // Keep the predecessor's translated bounds byte-for-byte equivalent.
        return shape.compute_aabb(start).merged(&shape.compute_aabb(end)).loosened(slop);
    }
    let sphere = shape.compute_local_bounding_sphere();
    let radius = sphere.radius + (sphere.center - local_com).length();
    let c1 = start * local_com;
    let c2 = end * local_com;
    Aabb::from_half_extents(c1, Vector::splat(radius))
        .merged(&Aabb::from_half_extents(c2, Vector::splat(radius))).loosened(slop)
}

fn entropy_nlerp_angular_speed_bound(sweep: &Sweep) -> Real {
    let n1 = sweep.q1.length();
    let n2 = sweep.q2.length();
    if n1 <= 0.0 || n2 <= 0.0 { return Real::INFINITY; }
    let q1 = sweep.q1 * n1.recip();
    let q2 = sweep.q2 * n2.recip();
    let q2 = if q1.dot(q2) < 0.0 { -q2 } else { q2 };
    let chord = (q2-q1).length();
    // For unit endpoint quaternions at half-angle alpha, normalized lerp has
    // maximum angular speed 4*tan(alpha/2), attained at the midpoint. Unequal
    // endpoint magnitudes introduce at most the max/min norm ratio through
    // their reparameterization. A small arithmetic factor makes the bound
    // conservative under ordinary unit-quaternion float roundoff.
    // The quaternion chord avoids acos(dot) rounding small real rotations to
    // zero. tan(alpha/2) = chord/sqrt(4-chord^2) on the shortest quaternion arc.
    4.0 * chord / (4.0-chord*chord).max(Real::EPSILON).sqrt()
        * (n1.max(n2)/n1.min(n2)) * (1.0+32.0*Real::EPSILON)
}

fn entropy_sweep_physical_hit(
    dispatcher: &dyn QueryDispatcher,
    shape1: &dyn Shape, sweep1: &Sweep,
    shape2: &dyn Shape, sweep2: &Sweep,
) -> Option<Real> {
    let radius = |shape: &dyn Shape, sweep: &Sweep| {
        let sphere = shape.compute_local_bounding_sphere();
        sphere.radius + (sphere.center - sweep.local_center).length()
    };
    // Global Lipschitz bound for distance between any two material points over
    // normalized sweep time. Angular terms use the same nlerp as the TOI.
    let speed_bound = ((sweep2.c2-sweep2.c1)-(sweep1.c2-sweep1.c1)).length()
        + radius(shape1,sweep1)*entropy_nlerp_angular_speed_bound(sweep1)
        + radius(shape2,sweep2)*entropy_nlerp_angular_speed_bound(sweep2);
    if !speed_bound.is_finite() || speed_bound <= 0.0 { return None; }
    let mut fraction = 0.0;
    for _ in 0..96 {
        let pose1 = sweep1.transform_at(fraction);
        let pose2 = sweep2.transform_at(fraction);
        let pos12 = pose1.inv_mul(&pose2);
        let remaining = 1.0-fraction;
        let margin = speed_bound*remaining + 64.0*Real::EPSILON;
        let query = dispatcher.closest_points(&pos12,shape1,shape2,margin).ok()?;
        match query {
            parry::query::ClosestPoints::Intersecting => {
                // A physical uninflated intersection is the sole admission
                // certificate. Initial overlap remains a contact-solver case.
                return (fraction > 0.0).then_some(fraction);
            }
            parry::query::ClosestPoints::Disjoint => return None,
            parry::query::ClosestPoints::WithinMargin(p1,p2) => {
                if remaining <= 0.0 { return None; }
                let distance = (pos12*p2-p1).length();
                if !distance.is_finite() { return None; }
                // The tiny fraction floor escapes a floating-point fixed point;
                // it never certifies collision by itself. The following query
                // must observe an actual intersection of the original shapes.
                let advance = (distance/speed_bound).max(4.0*Real::EPSILON);
                fraction = (fraction+advance).min(1.0);
            }
        }
    }
    // Exhaustion is retained as unsupported admission, never a fake impact.
    None
}
