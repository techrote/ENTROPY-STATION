// Admission has three geometric outcomes and a distinct initial-contact path.
// A finite search budget is never a proof that the rest of the sweep is clear.
#[derive(Copy, Clone, Debug)]
enum EntropySweepAdmission {
    InitialContact,
    Separated,
    Impact(Real),
    Uncertain { certified_prefix: Real },
}

#[cfg(debug_assertions)]
static ENTROPY_INTERVAL_ADMISSION: [core::sync::atomic::AtomicU64; 4] = [
    core::sync::atomic::AtomicU64::new(0), core::sync::atomic::AtomicU64::new(0),
    core::sync::atomic::AtomicU64::new(0), core::sync::atomic::AtomicU64::new(0),
];

#[cfg(debug_assertions)]
impl super::ccd_solver::CCDSolver {
    pub fn entropy_interval_admission_counts() -> [u64; 4] {
        ENTROPY_INTERVAL_ADMISSION.each_ref().map(|n| n.load(core::sync::atomic::Ordering::Relaxed))
    }
}

fn entropy_interval_count(index: usize) {
    #[cfg(debug_assertions)]
    ENTROPY_INTERVAL_ADMISSION[index].fetch_add(1, core::sync::atomic::Ordering::Relaxed);
    #[cfg(not(debug_assertions))]
    let _ = index;
}

// For a fixed material point and world plane normal, its rotational projection
// under quaternion nlerp is a quadratic numerator / positive quadratic norm.
// In Bernstein form, positive denominator coefficients make that quotient a
// convex combination of the three coefficient ratios. Their maximum therefore
// bounds the ENTIRE interval, rather than treating endpoint sampling as proof.
fn entropy_rotated_projection_upper(
    sweep: &Sweep, point: [f64; 3], axis: [f64; 3], lo: Real, hi: Real,
) -> Option<f64> {
    let mut q1 = sweep.q1.to_array().map(f64::from);
    let q2 = sweep.q2.to_array().map(f64::from);
    // Match the pinned native nlerp sign choice exactly.
    if sweep.q1.dot(sweep.q2) < 0.0 { q1 = q1.map(|x| -x); }
    let q = |t: f64| core::array::from_fn::<_,4,_>(|i| q1[i]*(1.0-t)+q2[i]*t);
    let a=q(lo as f64);let b=q(hi as f64);
    let dot4 = |u: [f64;4],v: [f64;4]| (0..4).map(|i|u[i]*v[i]).sum::<f64>();
    let numerator = |q: [f64;4]| {
        let v=[q[0],q[1],q[2]];
        let vp=(0..3).map(|i|v[i]*point[i]).sum::<f64>();
        let vn=(0..3).map(|i|v[i]*axis[i]).sum::<f64>();
        let pn=(0..3).map(|i|point[i]*axis[i]).sum::<f64>();
        let vv=(0..3).map(|i|v[i]*v[i]).sum::<f64>();
        let cross=[v[1]*point[2]-v[2]*point[1],v[2]*point[0]-v[0]*point[2],v[0]*point[1]-v[1]*point[0]];
        (q[3]*q[3]-vv)*pn+2.0*vp*vn+2.0*q[3]*(0..3).map(|i|cross[i]*axis[i]).sum::<f64>()
    };
    let n0=numerator(a);let n2=numerator(b);
    let sum=core::array::from_fn::<_,4,_>(|i|a[i]+b[i]);
    let n1=(numerator(sum)-n0-n2)*0.5;
    let den=[dot4(a,a),dot4(a,b),dot4(b,b)];
    if den.iter().any(|v|!v.is_finite() || *v<=0.0) { return None; }
    let upper=(n0/den[0]).max(n1/den[1]).max(n2/den[2]);
    upper.is_finite().then_some(upper)
}

fn entropy_shape_projection_upper(
    shape: &dyn Shape, sweep: &Sweep, axis: [f64;3], lo: Real, hi: Real,
) -> Option<f64> {
    let center=sweep.local_center.to_array().map(f64::from);
    let mut points=Vec::<[f64;3]>::new();
    let radius;
    if let Some(cuboid)=shape.as_cuboid() {
        let h=cuboid.half_extents.to_array().map(f64::from);
        for x in [-1.0,1.0] { for y in [-1.0,1.0] { for z in [-1.0,1.0] {
            points.push([x*h[0]-center[0],y*h[1]-center[1],z*h[2]-center[2]]);
        }}}
        radius=0.0;
    } else if let Some(capsule)=shape.as_capsule() {
        for point in [capsule.segment.a,capsule.segment.b] {
            let p=point.to_array().map(f64::from);
            points.push(core::array::from_fn(|i|p[i]-center[i]));
        }
        radius=capsule.radius as f64;
    } else if let Some(ball)=shape.as_ball() {
        points.push(center.map(|x|-x));radius=ball.radius as f64;
    } else { return None; }
    let mut upper=f64::NEG_INFINITY;
    for point in points { upper=upper.max(entropy_rotated_projection_upper(sweep,point,axis,lo,hi)?); }
    Some(upper+radius)
}

fn entropy_interval_plane_separated(
    shape1: &dyn Shape,sweep1: &Sweep,shape2: &dyn Shape,sweep2: &Sweep,
    lo: Real,hi: Real,world_axis: Vector,
) -> bool {
    let raw=world_axis.to_array().map(f64::from);
    let length=raw.iter().map(|v|v*v).sum::<f64>().sqrt();
    if !length.is_finite() || length<=0.0 { return false; }
    let axis=raw.map(|v|v/length);
    let (Some(first),Some(second))=(entropy_shape_projection_upper(shape1,sweep1,axis,lo,hi),
        entropy_shape_projection_upper(shape2,sweep2,axis.map(|x|-x),lo,hi)) else { return false; };
    let start1=sweep1.c1.to_array().map(f64::from);let end1=sweep1.c2.to_array().map(f64::from);
    let start2=sweep2.c1.to_array().map(f64::from);let end2=sweep2.c2.to_array().map(f64::from);
    let relative_projection=|t: f64| (0..3).map(|i|
        ((start2[i]-start1[i])*(1.0-t)+(end2[i]-end1[i])*t)*axis[i]).sum::<f64>();
    let minimum=relative_projection(lo as f64).min(relative_projection(hi as f64));
    let radius=|shape: &dyn Shape,sweep: &Sweep| {
        let sphere=shape.compute_local_bounding_sphere();
        (sphere.radius+(sphere.center-sweep.local_center).length()) as f64
    };
    let travel=(sweep2.c2-sweep2.c1)-(sweep1.c2-sweep1.c1);
    let scale=radius(shape1,sweep1)+radius(shape2,sweep2)+(sweep2.c1-sweep1.c1).length() as f64+travel.length() as f64;
    let coordinate=sweep1.c1.length().max(sweep1.c2.length()).max(sweep2.c1.length()).max(sweep2.c2.length()) as f64;
    // Preserve the predecessor's conservative native-f32 arithmetic allowance.
    // f64 evaluates the rational interval bound; it does not change the native
    // poses, contact reach, colliders, solver tolerance or output precision.
    let roundoff=Real::EPSILON as f64*(128.0*scale+8.0*coordinate);
    let clearance=minimum-first-second-roundoff;
    clearance.is_finite() && clearance>0.0
}

fn entropy_sweep_physical_hit(
    dispatcher: &dyn QueryDispatcher,
    shape1: &dyn Shape,sweep1: &Sweep,shape2: &dyn Shape,sweep2: &Sweep,
) -> EntropySweepAdmission {
    let relative=|fraction: Real| {
        let a=sweep1.transform_at(fraction);let b=sweep2.transform_at(fraction);
        let inverse=a.rotation.inverse();
        Pose::from_parts(inverse*(b.translation-a.translation),inverse*b.rotation)
    };
    entropy_interval_count(0);
    match dispatcher.intersection_test(&relative(0.0),shape1,shape2) {
        Ok(result) if result.intersecting => return EntropySweepAdmission::InitialContact,
        Ok(_) => {},
        Err(_) => {entropy_interval_count(2);return EntropySweepAdmission::Uncertain{certified_prefix:0.0};}
    }
    entropy_interval_count(0);
    if matches!(dispatcher.intersection_test(&relative(1.0),shape1,shape2),Ok(result) if result.intersecting) {
        return EntropySweepAdmission::Impact(1.0);
    }
    let mut pending: Vec<(Real,Real)>=Vec::with_capacity(96);pending.push((0.0,1.0));
    let mut prefix: Real=0.0;
    // Initial+endpoint queries plus at most94 interval queries:96 in total.
    for _ in 0..94 {
        let Some((lo,hi))=pending.pop() else {entropy_interval_count(3);return EntropySweepAdmission::Separated;};
        let mid=lo+(hi-lo)*0.5;
        if !mid.is_finite() || mid<=lo || mid>=hi {entropy_interval_count(2);return EntropySweepAdmission::Uncertain{certified_prefix:prefix};}
        let pos12=relative(mid);
        let margin=(sweep2.c1-sweep1.c1).length()+(sweep2.c2-sweep1.c2).length()
            +shape1.compute_local_bounding_sphere().radius+shape2.compute_local_bounding_sphere().radius+1.0;
        entropy_interval_count(0);
        match dispatcher.closest_points(&pos12,shape1,shape2,margin) {
            Ok(parry::query::ClosestPoints::Intersecting) => return EntropySweepAdmission::Impact(mid),
            Ok(parry::query::ClosestPoints::WithinMargin(a,b)) => {
                let axis=sweep1.transform_at(mid).rotation*(pos12*b-a);
                if entropy_interval_plane_separated(shape1,sweep1,shape2,sweep2,lo,hi,axis) {
                    entropy_interval_count(1);
                    // Left-first traversal certifies a contiguous prefix only.
                    if lo<=prefix { prefix=hi; }
                    continue;
                }
            }
            _ => {entropy_interval_count(2);return EntropySweepAdmission::Uncertain{certified_prefix:prefix};}
        }
        pending.push((mid,hi));pending.push((lo,mid));
    }
    if pending.is_empty() {entropy_interval_count(3);EntropySweepAdmission::Separated}
    else {entropy_interval_count(2);EntropySweepAdmission::Uncertain{certified_prefix:prefix}}
}
