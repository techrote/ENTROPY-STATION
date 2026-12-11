// Build once per CCD phase, after that phase's endpoint poses are authoritative.
// Never writes relative swept bounds into the persistent shared broadphase.
pub(super) fn entropy_collect_relative_targets(
    bodies: &RigidBodySet,
    colliders: &ColliderSet,
    dt: Real,
    linear_slop: Real,
    mode: PseudoHitMode,
) -> EntropySweptBoundsIndex {
    let cast_slop = linear_slop * 0.1;
    let mut entries = Vec::new();
    if !cast_slop.is_finite() || cast_slop <= 0.0 {
        return EntropySweptBoundsIndex::from_entries(entries);
    }
    for (handle, collider) in colliders.iter_enabled() {
        let Some(parent) = collider.parent.as_ref() else { continue; };
        let Some(body) = bodies.get(parent.handle) else { continue; };
        if !is_bullet(body) || collider.is_sensor()
            || ToiProxy::from_shape(collider.shape.as_ref()).is_none() {
            continue;
        }
        let end_body = if mode == PseudoHitMode::Ignore {
            body.pos.integrate_forces_and_velocities(dt, &body.forces, &body.vels, &body.mprops)
        } else {
            body.pos.next_position
        };
        let start = body.pos.position * parent.pos_wrt_parent;
        let end = end_body * parent.pos_wrt_parent;
        if start.rotation != end.rotation {
            continue; // Preserve the predecessor's translation-only scope.
        }
        let bounds = collider.shape.compute_aabb(&start)
            .merged(&collider.shape.compute_aabb(&end)).loosened(cast_slop);
        entries.push((handle, bounds));
    }
    EntropySweptBoundsIndex::from_entries(entries)
}
