    // Separated capsules may have a second upcoming endpoint contact within
    // the unchanged prediction distance. Admit it only when both witnesses
    // lie on the actual capsule surfaces and share the existing normal, to
    // local floating-point resolution. This is a geometric certificate, not
    // a widened angular parallelism threshold or an inflated collider.
    // Penetrating/skew/endpoint-only pairs retain their original closest point.
    if dist >= 0.0 {
        if let (Some(dir1), Some(dir2)) = (seg1.direction(), seg2_1.direction()) {
            let already_parallel = dir1.cross(dir2).length_squared() <= 1.0e-10
                && dir1.dot(local_n1).abs() <= 1.0e-5
                && dir2.dot(local_n1).abs() <= 1.0e-5;
            if !already_parallel {
                // Project onto the shared contact plane, not whichever capsule
                // happened to be first. The axis bisector is symmetric under
                // swapping bodies; endpoint orientation only reverses ordering.
                let axis = dir1 + dir2 * dir1.dot(dir2).signum();
                let tangent = (axis - local_n1 * axis.dot(local_n1)).try_normalize();
                let clip = |tangent: Vector| {
                    let mut a = [seg1.a, seg1.b];
                    let mut b = [seg2_1.a, seg2_1.b];
                    let mut ra = [a[0].dot(tangent), a[1].dot(tangent)];
                    let mut rb = [b[0].dot(tangent), b[1].dot(tangent)];
                    let mut fa = [0usize, 2usize];
                    let mut fb = [0usize, 2usize];
                    if ra[1] < ra[0] { a.swap(0,1); ra.swap(0,1); fa.swap(0,1); }
                    if rb[1] < rb[0] { b.swap(0,1); rb.swap(0,1); fb.swap(0,1); }
                    let da = ra[1] - ra[0];
                    let db = rb[1] - rb[0];
                    if da <= 0.0 || db <= 0.0 || rb[0] > ra[1] || ra[0] > rb[1] {
                        return None;
                    }
                    let lo = if rb[0] > ra[0] {
                        (a[0] + (a[1]-a[0])*((rb[0]-ra[0])/da), b[0], 1, fb[0])
                    } else {
                        (a[0], b[0] + (b[1]-b[0])*((ra[0]-rb[0])/db), fa[0], 1)
                    };
                    let hi = if rb[1] < ra[1] {
                        (a[0] + (a[1]-a[0])*((rb[1]-ra[0])/da), b[1], 1, fb[1])
                    } else {
                        (a[1], b[0] + (b[1]-b[0])*((ra[1]-rb[0])/db), fa[1], 1)
                    };
                    Some((lo, hi))
                };
                if let Some((clip_a, clip_b)) = tangent.and_then(clip) {
                    let scale = radius_sum.max((seg1.b - seg1.a).length())
                        .max((seg2_1.b - seg2_1.a).length());
                    let roundoff = 8.0 * Real::EPSILON * scale;
                    let on_surface = |point: Vector, a: Vector, b: Vector, radius: Real| {
                        let axis = b - a;
                        let denominator = axis.length_squared();
                        let t = if denominator > 0.0 {
                            ((point - a).dot(axis) / denominator).clamp(0.0, 1.0)
                        } else { 0.0 };
                        ((point - (a + axis * t)).length() - radius).abs() <= roundoff
                    };
                    let certified = |clip: (Vector, Vector, usize, usize)| {
                        let (p1, p2, _, _) = clip;
                        let delta = p2 - p1;
                        let separation = delta.dot(local_n1) - radius_sum;
                        let surface1 = p1 + local_n1 * capsule1.radius;
                        let surface2 = p2 - local_n1 * capsule2.radius;
                        separation >= 0.0 && separation <= prediction
                            && (delta - local_n1 * delta.dot(local_n1)).length() <= roundoff
                            && on_surface(surface1, seg1.a, seg1.b, capsule1.radius)
                            && on_surface(surface2, seg2_1.a, seg2_1.b, capsule2.radius)
                    };
                    // A rounded endcap can look planar over a tiny chord at
                    // floating-point resolution. That does not certify a line
                    // of support. Its curvature bound scales with the actual
                    // physical radius and the surface-witness roundoff budget.
                    let cap_patch_squared = 8.0 * capsule1.radius.max(capsule2.radius) * roundoff;
                    if (clip_b.0 - clip_a.0).length_squared() > cap_patch_squared.max(1.0e-10)
                        && certified(clip_a) && certified(clip_b) {
                        let old_points = manifold.points.clone();
                        manifold.clear();
                        manifold.local_n1 = local_n1;
                        manifold.local_n2 = local_n2;
                        for (p1, p2, feature1, feature2) in [clip_a, clip_b] {
                            manifold.points.push(TrackedContact::new(
                                p1 + local_n1 * capsule1.radius,
                                pos12.inverse_transform_point(p2) + local_n2 * capsule2.radius,
                                PackedFeatureId::face(feature1 as u32),
                                PackedFeatureId::face(feature2 as u32),
                                (p2 - p1).dot(local_n1) - radius_sum,
                            ));
                        }
                        manifold.match_contacts(&old_points);
                        return;
                    }
                }
            }
        }
    }

