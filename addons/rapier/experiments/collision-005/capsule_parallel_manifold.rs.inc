/// Computes the contact manifold between two capsules.
#[cfg(feature = "dim3")]
pub fn contact_manifold_capsule_capsule<'a, ManifoldData, ContactData>(
    pos12: &Pose,
    capsule1: &'a Capsule,
    capsule2: &'a Capsule,
    prediction: Real,
    manifold: &mut ContactManifold<ManifoldData, ContactData>,
) where
    ContactData: Default + Copy,
{
    let seg1 = capsule1.segment;
    let seg2_1 = capsule2.segment.transformed(pos12);
    let (loc1, loc2) =
        crate::query::closest_points::closest_points_segment_segment_with_locations_nD(
            (&seg1.a, &seg1.b),
            (&seg2_1.a, &seg2_1.b),
        );
    let bcoords1 = loc1.barycentric_coordinates();
    let bcoords2 = loc2.barycentric_coordinates();
    let local_p1 = seg1.a * bcoords1[0] + seg1.b * bcoords1[1];
    let local_p2_1 = seg2_1.a * bcoords2[0] + seg2_1.b * bcoords2[1];
    let delta = local_p2_1 - local_p1;
    let local_n1 = delta.try_normalize().unwrap_or(Vector::Y);
    let radius_sum = capsule1.radius + capsule2.radius;
    let dist = delta.dot(local_n1) - radius_sum;
    if dist > prediction {
        manifold.clear();
        return;
    }
    let local_n2 = pos12.rotation.inverse() * -local_n1;

    // ES-PHYSICAL-005 isolated correction: a genuinely parallel lateral
    // capsule contact has an interval of closest points. The stock 3D rule
    // selects one endpoint, injecting an arbitrary 0.58 m lever arm into the
    // selected astronaut fixture. Clip that interval and retain both ends.
    // This deliberately does not generalize a skew 3D pair into a line contact.
    if let (Some(dir1), Some(dir2)) = (seg1.direction(), seg2_1.direction()) {
        let parallel = dir1.cross(dir2).length_squared() <= 1.0e-10;
        let lateral = dir1.dot(local_n1).abs() <= 1.0e-5
            && dir2.dot(local_n1).abs() <= 1.0e-5;
        if parallel && lateral {
            if let Some((clip_a, clip_b)) = crate::query::details::clip_segment_segment(
                (seg1.a, seg1.b), (seg2_1.a, seg2_1.b),
            ) {
                let span_sq = (clip_b.0 - clip_a.0).length_squared();
                // Do not duplicate an endpoint-only contact or a degenerate
                // segment. The geometric separation gate remains prediction.
                if span_sq > 1.0e-10 {
                    let old_points = manifold.points.clone();
                    manifold.clear();
                    manifold.local_n1 = local_n1;
                    manifold.local_n2 = local_n2;
                    for (p1, p2, feature1, feature2) in [clip_a, clip_b] {
                        let separation = (p2 - p1).dot(local_n1) - radius_sum;
                        if separation <= prediction {
                            manifold.points.push(TrackedContact::new(
                                p1 + local_n1 * capsule1.radius,
                                pos12.inverse_transform_point(p2) + local_n2 * capsule2.radius,
                                PackedFeatureId::face(feature1 as u32),
                                PackedFeatureId::face(feature2 as u32),
                                separation,
                            ));
                        }
                    }
                    manifold.match_contacts(&old_points);
                    return;
                }
            }
        }
    }

    // Preserve the original closest-segment contact for nonparallel,
    // end-on, coincident-axis, degenerate and endpoint-only geometry.
    // A previous two-point manifold must not leave a stale second contact.
    let fid = PackedFeatureId::face(0);
    if manifold.points.len() > 1 || manifold.points.first().is_some_and(|point|
        point.fid1 != fid || point.fid2 != fid) {
        // An endpoint impulse from the line manifold is not the warm start
        // for a different closest-point feature. Preserve stock single-point
        // tracking only while that original feature identity remains valid.
        manifold.clear();
    }
    let contact = TrackedContact::new(
        local_p1 + local_n1 * capsule1.radius,
        pos12.inverse_transform_point(local_p2_1) + local_n2 * capsule2.radius,
        fid,
        fid,
        dist,
    );
    if !manifold.points.is_empty() {
        manifold.points[0].copy_geometry_from(contact);
    } else {
        manifold.points.push(contact);
    }
    manifold.local_n1 = local_n1;
    manifold.local_n2 = local_n2;
}
