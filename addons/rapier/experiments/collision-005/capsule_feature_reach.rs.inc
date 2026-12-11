    // Ask the actual capsule manifold algorithm whether a second physical
    // support feature is now available. A one-point cache is invalidated only
    // for that witnessed transition; unrelated oblique/grazing pairs retain
    // their original recycling and candidate reach.
    #[cfg(feature = "dim3")]
    let capsule_feature_reach = (|| {
        let (Some(capsule1), Some(capsule2), Some(parent1), Some(parent2)) =
            (co1.shape.as_capsule(), co2.shape.as_capsule(), co1.parent.as_ref(), co2.parent.as_ref())
            else { return None; };
        let (body1, body2) = (&bodies[parent1.handle], &bodies[parent2.handle]);
        if !body1.is_dynamic() || !body2.is_dynamic()
            || !body1.is_ccd_enabled() || !body2.is_ccd_enabled()
            || body1.soft_ccd_prediction() != 0.0 || body2.soft_ccd_prediction() != 0.0 {
            return None;
        }
        let pos12 = co1.pos.inv_mul(&co2.pos);
        let (Some(axis1), Some(axis2)) = (capsule1.segment.direction(), capsule2.segment.direction())
            else { return None; };
        // The historical strict-parallel correction remains independently
        // selected. Its existing admission bound is not widened here.
        if axis1.cross(pos12.rotation * axis2).length_squared() <= 1.0e-10 {
            return None;
        }
        let mut reach = prediction_distance + co1.contact_skin() + co2.contact_skin();
        let end1 = body1.pos.integrate_forces_and_velocities(dt, &body1.forces, &body1.vels, &body1.mprops)
            * parent1.pos_wrt_parent;
        let end2 = body2.pos.integrate_forces_and_velocities(dt, &body2.forces, &body2.vels, &body2.mprops)
            * parent2.pos_wrt_parent;
        if end1.rotation == co1.pos.rotation && end2.rotation == co2.pos.rotation {
            let travel = (end2.translation - co2.pos.translation) - (end1.translation - co1.pos.translation);
            let hit = query_dispatcher.cast_shapes(&pos12, co1.pos.rotation.inverse() * travel,
                co1.shape.as_ref(), co2.shape.as_ref(), parry::query::ShapeCastOptions {
                    max_time_of_impact: 1.0, target_distance: 0.0,
                    stop_at_penetration: true, compute_impact_geometry_on_penetration: true,
                });
            if let Ok(Some(hit)) = hit {
                if hit.status == parry::query::ShapeCastStatus::Converged
                    && hit.time_of_impact.is_finite() && hit.time_of_impact > 0.0
                    && hit.time_of_impact <= 1.0 && travel.length().is_finite() {
                    reach = reach.max(prediction_distance + travel.length());
                }
            }
        }
        // This scratch query cannot alter the persistent manifold or its
        // warm-start impulses. The real update below still matches contacts.
        let mut candidate_manifolds = crate::alloc::vec::Vec::new();
        let mut candidate_workspace = None;
        let result = query_dispatcher.contact_manifolds(&pos12, co1.shape.as_ref(), co2.shape.as_ref(),
            reach, &mut candidate_manifolds, &mut candidate_workspace);
        if result.is_ok() && candidate_manifolds.len() == 1
            && candidate_manifolds[0].points.len() == 2 {
            Some(reach)
        } else { None }
    })();
    #[cfg(not(feature = "dim3"))]
    let capsule_feature_reach: Option<Real> = None;
    let incomplete_capsule_support = capsule_feature_reach.is_some()
        && pair.rigid().is_some_and(|rigid| rigid.manifolds.iter().any(|m| m.points.len() < 2));
