// A confirmed future physical impact makes every uncertain advance a stop.
// None is reserved for confirmed initial overlap, which remains a solver case.
// Zero is an explicit conservative hold, handled by the existing bounded CCD
// scheduler; it is never translated back into permission for the full step.
fn entropy_zero_gap_safe_fraction(
    dispatcher: &dyn QueryDispatcher,
    shape1: &dyn Shape, sweep1: &Sweep,
    shape2: &dyn Shape, sweep2: &Sweep,
    limit: Real, first_prefix: bool,
) -> Option<Real> {
    #[cfg(debug_assertions)]
    ENTROPY_ZERO_GAP_CONTINUATION[0].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
    let relative_pose = |a: &Pose, b: &Pose| {
        let inverse = a.rotation.inverse();
        Pose::from_parts(inverse*(b.translation-a.translation), inverse*b.rotation)
    };
    let initial = relative_pose(&sweep1.transform_at(0.0), &sweep2.transform_at(0.0));
    if matches!(dispatcher.intersection_test(&initial,shape1,shape2), Ok(result) if result.intersecting) {
        #[cfg(debug_assertions)]
        ENTROPY_ZERO_GAP_CONTINUATION[3].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
        return None;
    }
    let accept = |fraction: Real| {
        if fraction > 0.0 {
            #[cfg(debug_assertions)]
            ENTROPY_ZERO_GAP_CONTINUATION[1].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
        }
        Some(fraction)
    };
    let (Some(support1),Some(support2)) = (shape1.as_support_map(),shape2.as_support_map())
        else { return accept(0.0); };
    let radius = |shape: &dyn Shape, sweep: &Sweep| {
        let sphere = shape.compute_local_bounding_sphere();
        sphere.radius + (sphere.center-sweep.local_center).length()
    };
    let radius1=radius(shape1,sweep1);let radius2=radius(shape2,sweep2);
    let travel=(sweep2.c2-sweep2.c1)-(sweep1.c2-sweep1.c1);
    let speed=(travel.length()+radius1*entropy_nlerp_angular_speed_bound(sweep1)
        +radius2*entropy_nlerp_angular_speed_bound(sweep2))*(1.0+64.0*Real::EPSILON);
    let scale=radius1+radius2+(sweep2.c1-sweep1.c1).length()+travel.length();
    let coordinate=sweep1.c1.length().max(sweep1.c2.length())
        .max(sweep2.c1.length()).max(sweep2.c2.length());
    let roundoff=Real::EPSILON*(128.0*scale+8.0*coordinate);
    if !speed.is_finite() || speed<=0.0 || !roundoff.is_finite()
        || !limit.is_finite() || limit<=0.0 { return accept(0.0); }
    let margin=scale+speed+roundoff;
    let mut fraction: Real=0.0;
    let mut last_separated: Real=0.0;
    for _ in 0..96 {
        #[cfg(debug_assertions)]
        ENTROPY_ZERO_GAP_CONTINUATION[2].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
        let pose1=sweep1.transform_at(fraction);let pose2=sweep2.transform_at(fraction);
        let pos12=relative_pose(&pose1,&pose2);
        let (p1,p2)=match dispatcher.closest_points(&pos12,shape1,shape2,margin) {
            Ok(parry::query::ClosestPoints::Intersecting) if fraction==0.0 => {
                #[cfg(debug_assertions)]
                ENTROPY_ZERO_GAP_CONTINUATION[3].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
                return None;
            }
            Ok(parry::query::ClosestPoints::WithinMargin(a,b)) => (a,b),
            _ => return accept(last_separated),
        };
        let Some(axis)=(pos12*p2-p1).try_normalize() else { return accept(last_separated); };
        let a=support1.local_support_point(axis);
        let b=support2.local_support_point(pos12.rotation.inverse()*-axis);
        let clearance=(pos12*b-a).dot(axis)-roundoff;
        if !clearance.is_finite() || clearance<=0.0 { return accept(last_separated); }
        last_separated=fraction;
        // The positive gap root is used only after its whole prefix has been
        // conservatively traversed. A zero/failed root returns the first
        // certified positive prefix, letting narrow phase refresh sooner.
        if fraction>0.0 && (first_prefix || fraction>=limit) { return accept(fraction); }
        let next=(fraction+0.5*clearance/speed).min(limit);
        if !next.is_finite() || next<=fraction
            || (sweep1.transform_at(next)==pose1 && sweep2.transform_at(next)==pose2) {
            return accept(last_separated);
        }
        fraction=next;
    }
    accept(last_separated)
}

// Additional debug-only query oracle calls the actual native implementation.
// It does not replace the immutable operational or momentum instruments.
#[cfg(debug_assertions)]
impl super::ccd_solver::CCDSolver {
    pub fn entropy_continuation_contract_probe(
        shape1: &dyn Shape, sweep1: &Sweep, shape2: &dyn Shape, sweep2: &Sweep,
        limit: Real, first_prefix: bool,
    ) -> (Option<Real>,Option<Real>) {
        let dispatcher=parry::query::DefaultQueryDispatcher;
        let hit=entropy_sweep_physical_hit(&dispatcher,shape1,sweep1,shape2,sweep2);
        let prefix=hit.and_then(|_| entropy_zero_gap_safe_fraction(
            &dispatcher,shape1,sweep1,shape2,sweep2,limit,first_prefix));
        (hit,prefix)
    }
}
