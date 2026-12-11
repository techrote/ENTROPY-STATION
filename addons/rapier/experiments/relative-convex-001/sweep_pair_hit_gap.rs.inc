// ENTROPY STATION experimental relative-convex-hit-gap-001.
// Adds ONLY translational solid convex bullet pairs. The stock CCD paths remain
// unchanged; rotating, composite, pseudo and multi-body suitability is unqualified.
#[allow(clippy::too_many_arguments)]
fn entropy_relative_convex_bullet_fraction(
    handle: RigidBodyHandle,
    ch1: ColliderHandle,
    fast: &FastColliderInfo,
    start: &Pose,
    end: &Pose,
    bodies: &RigidBodySet,
    colliders: &ColliderSet,
    hooks: &dyn PhysicsHooks,
    dispatcher: &dyn QueryDispatcher,
    dt: Real,
    linear_slop: Real,
    max_fraction: Real,
    mode: PseudoHitMode,
) -> Option<Real> {
    if !is_bullet(fast.body) || fast.collider.is_sensor() || start.rotation != end.rotation {
        return None;
    }
    let FastShapeKind::Convex(sub) = &fast.kind else {
        return None;
    };
    let cast_slop = linear_slop * 0.1;
    if !cast_slop.is_finite() || cast_slop <= 0.0 {
        return None;
    }
    let origin_bounds = fast.collider.shape.compute_aabb(start)
        .merged(&fast.collider.shape.compute_aabb(end)).loosened(cast_slop);
    let mut best = None;
    let mut limit = max_fraction;
    // Deliberately local enumeration: no swept boxes are written to the shared
    // broad phase. This is a bounded O(bullets * colliders) experiment.
    for (ch2, co2) in colliders.iter_enabled() {
        let Some(parent2) = co2.parent.as_ref() else {
            continue;
        };
        if parent2.handle == handle || ch2 == ch1 || co2.is_sensor() {
            continue;
        }
        let Some(rb2) = bodies.get(parent2.handle) else {
            continue;
        };
        if !is_bullet(rb2)
            || !fast.collider.flags.collision_groups.test(co2.flags.collision_groups)
            || !fast.collider.flags.solver_groups.test(co2.flags.solver_groups)
        {
            continue;
        }
        let Some(proxy2) = ToiProxy::from_shape(co2.shape.as_ref()) else {
            continue;
        };
        // Before solving, next_position is stale. The splitter must use the
        // same forces/velocities prediction for BOTH members of the pair.
        let end_body2 = if mode == PseudoHitMode::Ignore {
            rb2.pos.integrate_forces_and_velocities(dt, &rb2.forces, &rb2.vels, &rb2.mprops)
        } else {
            rb2.pos.next_position
        };
        let start2 = rb2.pos.position * parent2.pos_wrt_parent;
        let end2 = end_body2 * parent2.pos_wrt_parent;
        if start2.rotation != end2.rotation {
            continue; // Endpoint-union bounds are conservative only for translation.
        }
        let target_bounds = co2.shape.compute_aabb(&start2)
            .merged(&co2.shape.compute_aabb(&end2)).loosened(cast_slop);
        if !origin_bounds.intersects(&target_bounds) {
            continue;
        }
        if pair_filtered_out_by_hooks(
            hooks, bodies, colliders, fast.collider, co2, ch1, ch2,
            handle, Some(parent2.handle),
        ) {
            continue;
        }
        // Confirm an impact of the UNINFLATED physical shapes over the full
        // proposed interval before the conservative gap proxy may stop either
        // body. A shell-only near miss must never become a new fake collision.
        // Relative travel is target minus mover, in the first collider frame.
        // This independent translational query uses normalized time [0, 1].
        let pos12 = start.inv_mul(&start2);
        let relative_travel = (end2.translation - start2.translation)
            - (end.translation - start.translation);
        let local_vel12 = start.rotation.inverse() * relative_travel;
        let physical_hit = dispatcher.cast_shapes(
            &pos12, local_vel12, fast.collider.shape.as_ref(), co2.shape.as_ref(),
            parry::query::ShapeCastOptions {
                max_time_of_impact: 1.0,
                target_distance: 0.0,
                stop_at_penetration: true,
                compute_impact_geometry_on_penetration: true,
            },
        );
        let Ok(Some(physical_hit)) = physical_hit else {
            continue; // No hit or unsupported: do not invent experimental contact.
        };
        if physical_hit.status != parry::query::ShapeCastStatus::Converged
            || !physical_hit.time_of_impact.is_finite()
            || physical_hit.time_of_impact <= 0.0
            || physical_hit.time_of_impact > 1.0
        {
            continue; // Initial overlap and unconverged queries remain unresolved.
        }
        let local_com2 = parent2.pos_wrt_parent
            .inverse_transform_point(rb2.mprops.local_mprops.local_com);
        let sweep2 = Sweep::from_poses(&start2, &end2, local_com2);
        // Isolated positive-gap experiment. Parry's rounded-proxy target is
        // radius_sum - linear_slop. Two temporary radius increments turn that
        // into the REAL surface radius sum + cast_slop instead.
        // At the pinned 5 mm allowed error this targets a 0.5 mm physical gap,
        // with 0.125 mm root tolerance, inside the unchanged 2 mm prediction.
        // Actual colliders, mass, inertia, impulses and velocities are untouched.
        let proxy1_gap = ToiProxy::from_points(
            sub.proxy.points(), sub.proxy.radius + cast_slop,
        );
        let proxy2_gap = ToiProxy::from_points(
            proxy2.points(), proxy2.radius + cast_slop,
        );
        let hit = sweep_time_of_impact(
            &proxy1_gap, &sub.sweep, &proxy2_gap, &sweep2, limit, cast_slop,
        );
        // Preserve stock solid-pair acceptance. Initial penetration remains the
        // contact solver's responsibility; no fake impulse or pose repair here.
        if 0.0 < hit.fraction && hit.fraction < limit {
            best = Some(hit.fraction);
            limit = hit.fraction;
        }
    }
    best
}
