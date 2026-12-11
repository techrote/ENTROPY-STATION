// Bounded geometry-derived directions only. No candidate is itself a proof:
// the unchanged support/roundoff certificate decides every use of an axis.
#[cfg(debug_assertions)]
static ENTROPY_GEOMETRY_AXES: [core::sync::atomic::AtomicU64;6]=[
    core::sync::atomic::AtomicU64::new(0),core::sync::atomic::AtomicU64::new(0),
    core::sync::atomic::AtomicU64::new(0),core::sync::atomic::AtomicU64::new(0),
    core::sync::atomic::AtomicU64::new(0),core::sync::atomic::AtomicU64::new(0),
];
#[cfg(debug_assertions)]
impl super::ccd_solver::CCDSolver {
    pub fn entropy_geometry_axis_counts()->[u64;6] {
        ENTROPY_GEOMETRY_AXES.each_ref().map(|n|n.load(core::sync::atomic::Ordering::Relaxed))
    }
}
fn entropy_geometry_count(index:usize,amount:u64) {
    #[cfg(debug_assertions)]
    ENTROPY_GEOMETRY_AXES[index].fetch_add(amount,core::sync::atomic::Ordering::Relaxed);
    #[cfg(not(debug_assertions))]
    let _=(index,amount);
}
fn entropy_geometry_axes(shape1:&dyn Shape,pose1:&Pose,shape2:&dyn Shape,pose2:&Pose)->Vec<Vector> {
    entropy_geometry_count(0,1);
    let center=|shape:&dyn Shape,pose:&Pose| {
        if let Some(cap)=shape.as_capsule() {pose.transform_point((cap.segment.a+cap.segment.b)*0.5)}
        else {pose.translation}
    };
    let delta=center(shape2,pose2)-center(shape1,pose1);
    let mut axes=Vec::with_capacity(16);
    axes.push(delta);
    let mut box_edges=[Vec::new(),Vec::new()];
    for (index,(shape,pose)) in [(shape1,pose1),(shape2,pose2)].into_iter().enumerate() {
        if shape.as_cuboid().is_some() {
            // These rotate with the body. No fixed world-axis or fixture rule.
            for local in [Vector::X,Vector::Y,Vector::Z] {
                let axis=pose.rotation*local;axes.push(axis);box_edges[index].push(axis);
            }
        }
        if let Some(cap)=shape.as_capsule() {
            if let Some(direction)=(pose.rotation*(cap.segment.b-cap.segment.a)).try_normalize() {
                axes.push(delta-direction*delta.dot(direction));
            }
        }
    }
    for a in &box_edges[0] {for b in &box_edges[1] {axes.push(a.cross(*b));}}
    if let (Some(first),Some(second))=(shape1.as_capsule(),shape2.as_capsule()) {
        let a1=pose1.transform_point(first.segment.a);let b1=pose1.transform_point(first.segment.b);
        let a2=pose2.transform_point(second.segment.a);let b2=pose2.transform_point(second.segment.b);
        let nearest=|point:Vector,a:Vector,b:Vector| {
            let edge=b-a;let length2=edge.length_squared();
            if length2.is_finite() && length2>0.0 {a+edge*((point-a).dot(edge)/length2).clamp(0.0,1.0)} else {a}
        };
        for point in [a1,b1] {axes.push(nearest(point,a2,b2)-point);}
        for point in [a2,b2] {axes.push(point-nearest(point,a1,b1));}
        axes.push((b1-a1).cross(b2-a2));
    }
    // All primitives above are centrally symmetric. Orient each plane toward
    // the other shape's geometric center; invalid directions remain rejected.
    for axis in &mut axes {if axis.dot(delta)<0.0 {*axis=-*axis;}}
    entropy_geometry_count(1,axes.len() as u64);
    axes
}
