//! Sweep machinery of the continuous-collision pass: fast-collider descriptions,
//! per-pair time-of-impact casts (proxy sweeps + nonlinear fallback),
//! and the per-body continuous solve.

use crate::alloc_prelude::*;
use crate::dynamics::{RigidBody, RigidBodyHandle, RigidBodySet, SoftBodySet};
use crate::geometry::{Collider, ColliderHandle, ColliderSet};
use crate::math::{Pose, Real, Vector};
use crate::parry::bounding_volume::Aabb;
use crate::parry::bounding_volume::BoundingVolume;
use crate::parry::partitioning::Bvh;
use crate::pipeline::{ActiveHooks, PairFilterContext, PhysicsHooks};
#[cfg(feature = "dim2")]
use parry::query::sweep_toi::CORE_FRACTION;
use parry::query::sweep_toi::{
    Sweep, SweepCompositeFastShape, SweepToiStatus, ToiProxy, sweep_time_of_impact,
    sweep_time_of_impact_composite,
};
use parry::query::{NonlinearRigidMotion, QueryDispatcher};
use parry::shape::{Shape, TypedShape};

/// Is `rb` a *fixed* CCD target? A parentless collider (`rb == None`) and a
/// `Fixed` parent body are both fixed. Kinematic and dynamic parents are not.
fn is_fixed_target(rb: Option<&RigidBody>) -> bool {
    rb.map(|b| b.is_fixed()).unwrap_or(true)
}

/// Is `co` a target of the automatic (non-bullet) tier: fixed geometry, plus the deformable
/// collision meshes of soft bodies (surfaces of no thickness, never swept, taken at their
/// start-of-step geometry).
fn is_auto_target(rb: Option<&RigidBody>, co: &Collider) -> bool {
    is_fixed_target(rb) || co.is_deformable_collider()
}

/// Is `rb` a bullet (a dynamic body with the full-CCD upgrade)? Bullets never sweep against
/// other bullets.
pub(super) fn is_bullet(rb: &RigidBody) -> bool {
    rb.is_dynamic() && rb.ccd.ccd_enabled
}

/// The target-selection rule for a fast body `rb1`: a non-bullet fast body only sweeps
/// against automatic targets (fixed geometry and soft-body meshes); a bullet sweeps against
/// every body type except other bullets.
fn tier_allows(rb1: &RigidBody, rb2: Option<&RigidBody>, co2: &Collider) -> bool {
    if is_bullet(rb1) {
        !rb2.map(is_bullet).unwrap_or(false)
    } else {
        is_auto_target(rb2, co2)
    }
}

/// Returns `true` if the user's `filter_contact_pair` hook rejected this pair. Mirrors the
/// narrow-phase filter in `NarrowPhase::compute_contacts` so CCD respects the same user-level
/// filtering (issue #754).
#[inline]
#[allow(clippy::too_many_arguments)]
fn pair_filtered_out_by_hooks(
    hooks: &dyn PhysicsHooks,
    bodies: &RigidBodySet,
    colliders: &ColliderSet,
    co1: &Collider,
    co2: &Collider,
    ch1: ColliderHandle,
    ch2: ColliderHandle,
    bh1: RigidBodyHandle,
    bh2: Option<RigidBodyHandle>,
) -> bool {
    let active_hooks = co1.flags.active_hooks | co2.flags.active_hooks;
    if !active_hooks.contains(ActiveHooks::FILTER_CONTACT_PAIRS) {
        return false;
    }
    let context = PairFilterContext {
        bodies,
        colliders,
        rigid_body1: Some(bh1),
        rigid_body2: bh2,
        collider1: ch1,
        collider2: ch2,
    };
    hooks.filter_contact_pair(&context).is_none()
}

/// Is this shape one of the composite shapes handled by
/// [`sweep_time_of_impact_composite`]?
fn is_composite_shape(shape: &dyn Shape) -> bool {
    matches!(
        shape.as_typed_shape(),
        TypedShape::TriMesh(_)
            | TypedShape::Polyline(_)
            | TypedShape::HeightField(_)
            | TypedShape::Compound(_)
    )
}

/// Is this a shape the continuous phase never sweeps as the *fast* (moving) shape?
/// Mesh-like bodies rely on speculative contacts only. Also kept out of `ccd_thickness`:
/// a mesh's zero thickness would flag the body fast every step for nothing.
pub(crate) fn shape_never_ccd_swept(shape: &dyn Shape) -> bool {
    matches!(
        shape.as_typed_shape(),
        TypedShape::TriMesh(_)
            | TypedShape::Polyline(_)
            | TypedShape::HeightField(_)
            | TypedShape::Voxels(_)
    )
}

/// The pose a target collider holds during the continuous pass. Targets are stationary at
/// their end-of-step pose (static targets trivially; dynamic/kinematic targets of bullets
/// read the — possibly already clamped — solved `next_position`).
fn target_collider_pose(co: &Collider, rb: Option<&RigidBody>) -> Pose {
    match (rb, co.parent.as_ref()) {
        (Some(rb), Some(parent)) => rb.pos.next_position * parent.pos_wrt_parent,
        _ => co.pos.0,
    }
}

/// Iterates the enabled colliders whose broad-phase (swept) AABB intersects `aabb`. Queries the
/// BVH directly (not via `QueryPipeline`) so the closure stays `Sync` for the parallel per-body
/// sweeps; the CCD sites use the default, pass-everything query filter anyway.
fn intersect_swept_aabb<'a>(
    bvh: &'a Bvh,
    colliders: &'a ColliderSet,
    aabb: Aabb,
) -> impl Iterator<Item = (ColliderHandle, &'a Collider)> + 'a {
    bvh.leaves(move |node| node.aabb().intersects(&aabb))
        .filter_map(move |leaf| {
            // NOTE: do **not** recompute and check the latest collider AABB: checking only
            //       against the one in the BVH is what makes the query conservative (the
            //       leaves hold the swept AABBs).
            let (co, ch) = colliders.get_unknown_gen(leaf)?;
            Some((ch, co))
        })
}

/// The targets a fast body sweeps against. Non-bullets only hit automatic targets, so flat AABB
/// lists skip walking the shared BVH; bullets and fixed-heavy worlds use the full BVH.
#[derive(Copy, Clone)]
pub(super) enum CcdTargets<'a> {
    /// Flat lists of the automatic targets and their (slightly fattened) AABBs: the cached
    /// fixed colliders, and the soft-body collision meshes (rebuilt every step, as they deform).
    Lists {
        /// The fixed colliders.
        fixed: &'a [(ColliderHandle, Aabb)],
        /// The soft-body collision meshes.
        soft: &'a [(ColliderHandle, Aabb)],
    },
    /// The full broad-phase BVH.
    FullBvh(&'a Bvh),
}

/// Maximum number of fixed colliders stored in the flat list before falling back to the
/// full broad-phase BVH.
const FIXED_TARGETS_LIST_MAX: usize = 512;

/// Collects the enabled fixed-target colliders (parentless + attached to `Fixed` bodies),
/// AABBs fattened by the prediction (speculative) distance. Returns `None` when there are
/// more than [`FIXED_TARGETS_LIST_MAX`] of them.
pub(super) fn collect_fixed_targets(
    bodies: &RigidBodySet,
    colliders: &ColliderSet,
    prediction_distance: Real,
) -> Option<Vec<(ColliderHandle, Aabb)>> {
    let mut fixed = Vec::new();
    for (ch, co) in colliders.iter_enabled() {
        let rb = co.parent.and_then(|p| bodies.get(p.handle));
        if is_fixed_target(rb) {
            if fixed.len() == FIXED_TARGETS_LIST_MAX {
                return None;
            }
            let aabb = co.shape.compute_aabb(&co.pos).loosened(prediction_distance);
            fixed.push((ch, aabb));
        }
    }
    Some(fixed)
}

/// Collects the enabled soft-body collision meshes and their AABBs, fattened by the prediction
/// (speculative) distance. Rebuilt every step: unlike the fixed targets, a mesh deforms with its
/// particles without any scene change.
pub(super) fn collect_soft_targets(
    soft_bodies: &SoftBodySet,
    colliders: &ColliderSet,
    prediction_distance: Real,
) -> Vec<(ColliderHandle, Aabb)> {
    let mut soft = Vec::new();
    for (_, sb) in soft_bodies.iter() {
        for mesh in sb.meshes() {
            let ch = mesh.collider();
            let Some(co) = colliders.get(ch).filter(|co| co.is_enabled()) else {
                continue;
            };
            let aabb = co.shape.compute_aabb(&co.pos).loosened(prediction_distance);
            soft.push((ch, aabb));
        }
    }
    soft
}

/// A convex piece of the fast collider: its point-cloud proxy plus its own sweep (the
/// collider's sweep composed with the piece's local pose for compound children).
struct FastSubShape<'a> {
    proxy: ToiProxy<'a>,
    sweep: Sweep,
    /// The piece's centroid in its sweep's local frame, used for the initial-overlap core
    /// ball.
    local_centroid: Vector,
    /// The piece's smallest extent (inner radius).
    min_extent: Real,
}

/// How the continuous phase sweeps the fast collider's shape.
// Only ever a stack local, built once per fast collider per step: boxing the convex variant
// to even out the sizes would buy an allocation on that path and nothing else.
#[allow(clippy::large_enum_variant)]
enum FastShapeKind<'a> {
    /// A single convex point-cloud shape: the exact proxy sweep.
    Convex(FastSubShape<'a>),
    /// A compound: each point-cloud child sweeps independently, each running its own TOI.
    /// Children without a point-cloud proxy are skipped.
    Compound(Vec<FastSubShape<'a>>),
    /// Cylinders, cones, half-spaces, custom shapes: nonlinear shape-cast fallback.
    Nonlinear,
}

/// Description of the fast collider shared by all its pair casts.
struct FastColliderInfo<'a> {
    collider: &'a Collider,
    body: &'a RigidBody,
    kind: FastShapeKind<'a>,
}

impl<'a> FastColliderInfo<'a> {
    /// Builds the fast-collider description for a sweep from collider pose `start` to `end`, or
    /// `None` for never-swept shapes (meshes, heightfields, polylines, voxels — and compounds with
    /// no point-cloud child). `local_com` makes every sweep rotate about the true center of mass.
    fn new(
        collider: &'a Collider,
        body: &'a RigidBody,
        start: &Pose,
        end: &Pose,
        local_com: Vector,
    ) -> Option<Self> {
        let shape = collider.shape.as_ref();
        if shape_never_ccd_swept(shape) {
            return None;
        }

        let kind = if let Some(proxy) = ToiProxy::from_shape(shape) {
            FastShapeKind::Convex(FastSubShape {
                proxy,
                sweep: Sweep::from_poses(start, end, local_com),
                local_centroid: shape.mass_properties(1.0).local_com,
                min_extent: shape.ccd_thickness(),
            })
        } else if let TypedShape::Compound(compound) = shape.as_typed_shape() {
            let children: Vec<_> = compound
                .shapes()
                .iter()
                .filter_map(|(child_pose, child_shape)| {
                    let proxy = ToiProxy::from_shape(child_shape.as_ref())?;
                    Some(FastSubShape {
                        proxy,
                        sweep: Sweep::from_poses(
                            &(*start * *child_pose),
                            &(*end * *child_pose),
                            child_pose.inverse_transform_point(local_com),
                        ),
                        local_centroid: child_shape.mass_properties(1.0).local_com,
                        min_extent: child_shape.ccd_thickness(),
                    })
                })
                .collect();
            if children.is_empty() {
                return None;
            }
            FastShapeKind::Compound(children)
        } else {
            FastShapeKind::Nonlinear
        };

        Some(Self {
            collider,
            body,
            kind,
        })
    }
}

/// A target collider's shape, classified once per pair before the per-piece casts.
// Stack-local per pair, like [`FastShapeKind`] — indirection would only add an allocation.
#[allow(clippy::large_enum_variant)]
enum TargetKind<'a> {
    /// Point-cloud target: the exact proxy-vs-proxy sweep.
    Proxy(ToiProxy<'a>),
    /// Composite target handled by [`sweep_time_of_impact_composite`].
    Composite,
}

/// A hit against a sensor (or a pair with mismatched solver groups), recorded during the
/// sweep for later intersection-event emission. Never clamps positions.
pub(super) struct PseudoHit {
    pub(super) ch1: ColliderHandle,
    pub(super) ch2: ColliderHandle,
    pub(super) fraction: Real,
}

/// Result of the continuous solve of one fast body.
pub(super) struct BodyContinuousResult {
    pub(super) handle: RigidBodyHandle,
    /// The earliest solid impact fraction in `[0, 1]`; `1.0` if the body sweeps freely.
    pub(super) fraction: Real,
    pub(super) pseudo_hits: Vec<PseudoHit>,
}

/// Casts the fast collider against one target and returns the accepted impact fraction.
/// Solid pairs stop only at strictly >0 fractions (on initial overlap, 2D retries with a core
/// ball while 3D advances); pseudo pairs (sensors, mismatched groups) report any genuine impact.
#[allow(clippy::too_many_arguments)]
fn cast_collider_pair(
    dispatcher: &dyn QueryDispatcher,
    fast: &FastColliderInfo,
    co2: &Collider,
    rb2: Option<&RigidBody>,
    max_fraction: Real,
    dt: Real,
    linear_slop: Real,
    is_pseudo: bool,
) -> Option<Real> {
    let target_pose = target_collider_pose(co2, rb2);

    let sub_shapes: &[FastSubShape] = match &fast.kind {
        FastShapeKind::Convex(sub) => core::slice::from_ref(sub),
        FastShapeKind::Compound(children) => children,
        FastShapeKind::Nonlinear => {
            return fallback_nonlinear_fraction(
                dispatcher,
                fast,
                co2,
                &target_pose,
                max_fraction,
                dt,
                is_pseudo,
            );
        }
    };

    let shape2 = co2.shape.as_ref();
    let target = match ToiProxy::from_shape(shape2) {
        Some(proxy) => TargetKind::Proxy(proxy),
        None if is_composite_shape(shape2) => TargetKind::Composite,
        // Targets with neither a point-cloud proxy nor a supported composite sweep
        // (cylinders, cones, voxels, custom shapes): one whole-collider nonlinear cast.
        None => {
            return fallback_nonlinear_fraction(
                dispatcher,
                fast,
                co2,
                &target_pose,
                max_fraction,
                dt,
                is_pseudo,
            );
        }
    };

    // Each accepted piece fraction tightens `max_fraction`, so the returned value is the
    // earliest impact across all the pieces (both the solid and pseudo accept conditions
    // only pass at or below the current bound).
    let mut best = None;
    let mut max_fraction = max_fraction;
    for sub in sub_shapes {
        if let Some(fraction) = cast_sub_shape(
            sub,
            &target,
            shape2,
            &target_pose,
            max_fraction,
            linear_slop,
            is_pseudo,
        ) {
            best = Some(fraction);
            max_fraction = fraction;
        }
    }
    best
}

/// Casts one convex piece of the fast collider against the target collider's shape and
/// returns the accepted impact fraction (see [`cast_collider_pair`]), or `None`.
fn cast_sub_shape(
    sub: &FastSubShape,
    target: &TargetKind,
    shape2: &dyn Shape,
    target_pose: &Pose,
    max_fraction: Real,
    linear_slop: Real,
    is_pseudo: bool,
) -> Option<Real> {
    let output = match target {
        TargetKind::Proxy(target_proxy) => {
            let target_sweep = Sweep::constant(target_pose, Vector::ZERO);
            sweep_time_of_impact(
                target_proxy,
                &target_sweep,
                &sub.proxy,
                &sub.sweep,
                max_fraction,
                linear_slop,
            )
        }
        TargetKind::Composite => {
            // Heightfields are treated as one-sided in 3D; oriented polylines and
            // oriented meshes enable the one-sided early-outs from their own flags inside
            // the composite dispatch.
            #[cfg(feature = "dim2")]
            let one_sided = false;
            #[cfg(feature = "dim3")]
            let one_sided = matches!(shape2.as_typed_shape(), TypedShape::HeightField(_));

            let fast_desc = SweepCompositeFastShape {
                proxy: &sub.proxy,
                sweep: &sub.sweep,
                local_centroid: sub.local_centroid,
                min_extent: sub.min_extent,
            };
            sweep_time_of_impact_composite(
                shape2,
                target_pose,
                fast_desc,
                one_sided,
                is_pseudo,
                max_fraction,
                linear_slop,
            )?
        }
    };

    if is_pseudo {
        // Any genuine impact counts (initial overlaps are filtered later by the endpoint
        // intersection re-check); `Separated` does not.
        return match output.status {
            SweepToiStatus::Hit | SweepToiStatus::Failed | SweepToiStatus::Overlapped
                if output.fraction <= max_fraction =>
            {
                Some(output.fraction)
            }
            _ => None,
        };
    }

    if 0.0 < output.fraction && output.fraction < max_fraction {
        return Some(output.fraction);
    }

    #[cfg(feature = "dim2")]
    if output.fraction == 0.0 {
        // Fallback to the TOI of a small core circle around the fast shape centroid,
        // so a body already touching a surface isn't pinned at fraction 0.
        if let TargetKind::Proxy(target_proxy) = target {
            let core = ToiProxy::point(sub.local_centroid, CORE_FRACTION * sub.min_extent);
            let target_sweep = Sweep::constant(target_pose, Vector::ZERO);
            let output = sweep_time_of_impact(
                target_proxy,
                &target_sweep,
                &core,
                &sub.sweep,
                max_fraction,
                linear_slop,
            );
            if 0.0 < output.fraction && output.fraction < max_fraction {
                return Some(output.fraction);
            }
        }
    }

    None
}

/// Nonlinear shape-cast fallback for pairs the proxy sweep can't handle (cylinder, cone or
/// custom fast shapes; cylinder, cone, voxels or custom targets). Motion is derived from
/// the solved effective velocities, like rapier's historical CCD.
fn fallback_nonlinear_fraction(
    dispatcher: &dyn QueryDispatcher,
    fast: &FastColliderInfo,
    co2: &Collider,
    target_pose: &Pose,
    max_fraction: Real,
    dt: Real,
    is_pseudo: bool,
) -> Option<Real> {
    if dt == 0.0 {
        return None;
    }

    let rb1 = fast.body;
    let parent1 = fast.collider.parent.as_ref()?;
    let motion1 = NonlinearRigidMotion::new(
        rb1.pos.position,
        rb1.mprops.local_mprops.local_com,
        rb1.ccd_vels.linvel,
        rb1.ccd_vels.angvel,
    )
    .prepend(parent1.pos_wrt_parent);
    let motion2 = NonlinearRigidMotion::constant_position(*target_pose);

    let hit = dispatcher
        .cast_shapes_nonlinear(
            &motion1,
            fast.collider.shape.as_ref(),
            &motion2,
            co2.shape.as_ref(),
            0.0,
            dt,
            is_pseudo, // Sensors stop at the first penetration.
        )
        .ok()??;

    let fraction = hit.time_of_impact / dt;
    if is_pseudo {
        (fraction <= max_fraction).then_some(fraction)
    } else {
        (0.0 < fraction && fraction < max_fraction).then_some(fraction)
    }
}

/// How the per-body sweep treats *pseudo* pairs (a sensor collider, or mismatched solver
/// groups): the continuous pass records them for intersection-event emission; the substep
/// splitter ignores them since they never clamp motion.
#[derive(Copy, Clone, PartialEq, Eq)]
pub(super) enum PseudoHitMode {
    Record,
    Ignore,
}

/// Runs the continuous sweep of a single fast body from its current pose to `end_body_pose`:
/// sweeps each of its colliders through `targets`, keeps the earliest solid impact fraction,
/// and records sensor crossings in [`PseudoHitMode::Record`] mode. Shared by the continuous
/// pass (end pose = solved `next_position`) and the substep splitter (end pose = the
/// forces/velocities integration, pseudo pairs ignored).
#[allow(clippy::too_many_arguments)]
pub(super) fn sweep_fast_body(
    handle: RigidBodyHandle,
    bodies: &RigidBodySet,
    colliders: &ColliderSet,
    end_body_pose: Pose,
    targets: CcdTargets,
    relative_targets: Option<&EntropySweptBoundsIndex>,
    dispatcher: &dyn QueryDispatcher,
    hooks: &dyn PhysicsHooks,
    dt: Real,
    linear_slop: Real,
    pseudo_mode: PseudoHitMode,
) -> BodyContinuousResult {
    let rb1 = &bodies[handle];
    let mut fraction: Real = 1.0;
    let mut pseudo_hits = Vec::new();

    for ch1 in &rb1.colliders.0 {
        let co1 = &colliders[*ch1];
        let Some(parent1) = co1.parent.as_ref() else {
            continue;
        };
        if pseudo_mode == PseudoHitMode::Ignore && co1.is_sensor() {
            continue; // Sensors never clamp motion, so they can't affect the earliest impact.
        }

        let start = rb1.pos.position * parent1.pos_wrt_parent;
        let end = end_body_pose * parent1.pos_wrt_parent;
        let local_com = parent1
            .pos_wrt_parent
            .inverse_transform_point(rb1.mprops.local_mprops.local_com);
        let Some(fast) = FastColliderInfo::new(co1, rb1, &start, &end, local_com) else {
            // Never-swept shape (mesh, heightfield, polyline, voxels): no CCD.
            continue;
        };

        // Swept box: union of the collider's AABBs at the start and end poses.
        let start_aabb = co1.shape.compute_aabb(&start);
        let end_aabb = co1.shape.compute_aabb(&end);
        let swept_aabb = start_aabb.merged(&end_aabb);

        let mut handle_candidate = |ch2: ColliderHandle, co2: &Collider| {
            if ch2 == *ch1 {
                return;
            }
            let bh2 = co2.parent.map(|p| p.handle);
            if bh2 == Some(handle) {
                return; // Skip same body.
            }
            let rb2 = bh2.and_then(|h| bodies.get(h));
            if !tier_allows(rb1, rb2, co2) {
                return;
            }
            if !co1.flags.collision_groups.test(co2.flags.collision_groups) {
                return;
            }

            let is_pseudo = co1.is_sensor()
                || co2.is_sensor()
                || !co1.flags.solver_groups.test(co2.flags.solver_groups);
            if is_pseudo && pseudo_mode == PseudoHitMode::Ignore {
                return;
            }
            if pair_filtered_out_by_hooks(
                hooks, bodies, colliders, co1, co2, *ch1, ch2, handle, bh2,
            ) {
                return;
            }
            if let Some(hit_fraction) = cast_collider_pair(
                dispatcher,
                &fast,
                co2,
                rb2,
                fraction,
                dt,
                linear_slop,
                is_pseudo,
            ) {
                if is_pseudo {
                    pseudo_hits.push(PseudoHit {
                        ch1: *ch1,
                        ch2,
                        fraction: hit_fraction,
                    });
                } else {
                    fraction = hit_fraction;
                }
            }
        };

        match targets {
            CcdTargets::Lists { fixed, soft } => {
                for (ch2, aabb2) in fixed.iter().chain(soft.iter()) {
                    if aabb2.intersects(&swept_aabb) {
                        handle_candidate(*ch2, &colliders[*ch2]);
                    }
                }
            }
            CcdTargets::FullBvh(bvh) => {
                for (ch2, co2) in intersect_swept_aabb(bvh, colliders, swept_aabb) {
                    handle_candidate(ch2, co2);
                }
            }
        }
        if let Some(relative_targets) = relative_targets {
            if let Some(hit_fraction) = entropy_relative_convex_bullet_fraction(
                handle, *ch1, &fast, &start, &end, bodies, colliders, hooks, dispatcher,
                dt, linear_slop, fraction, pseudo_mode, relative_targets,
            ) {
                fraction = hit_fraction;
            }
        }
    }

    BodyContinuousResult {
        handle,
        fraction,
        pseudo_hits,
    }
}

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
    relative_targets: &EntropySweptBoundsIndex,
) -> Option<Real> {
    if !is_bullet(fast.body) || fast.collider.is_sensor() {
        return None;
    }
    let FastShapeKind::Convex(sub) = &fast.kind else {
        return None;
    };
    let cast_slop = linear_slop * 0.1;
    if !cast_slop.is_finite() || cast_slop <= 0.0 {
        return None;
    }
    let origin_bounds = entropy_rotating_sweep_bounds(fast.collider.shape.as_ref(), start, end, sub.sweep.local_center, cast_slop);
    let mut best = None;
    let mut limit = max_fraction;
    // Phase-local swept BVH, sorted in the original exhaustive order.
    for ch2 in relative_targets.query(origin_bounds) {
        let co2 = &colliders[ch2];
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
        let local_com2 = parent2.pos_wrt_parent.inverse_transform_point(rb2.mprops.local_mprops.local_com);
        let sweep2 = Sweep::from_poses(&start2, &end2, local_com2);
        let target_bounds = entropy_rotating_sweep_bounds(co2.shape.as_ref(), &start2, &end2, local_com2, cast_slop);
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
        if start.rotation == end.rotation && start2.rotation == end2.rotation {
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
        } else {
            // Both bodies must ask the identical physical question. A common
            // pair direction avoids independent finite-precision truncation
            // fractions whose combined poses were never queried together.
            let physical_hit = if ch1.into_raw_parts() < ch2.into_raw_parts() {
                entropy_sweep_physical_hit(dispatcher, fast.collider.shape.as_ref(),
                    &sub.sweep, co2.shape.as_ref(), &sweep2)
            } else {
                entropy_sweep_physical_hit(dispatcher, co2.shape.as_ref(),
                    &sweep2, fast.collider.shape.as_ref(), &sub.sweep)
            };
            match physical_hit {
                EntropySweepAdmission::Separated | EntropySweepAdmission::InitialContact => continue,
                EntropySweepAdmission::Impact(_) => {},
                EntropySweepAdmission::Uncertain { certified_prefix } => {
                    // Exhaustion/unsupported admission is not permission for
                    // the rest of the step. This prefix consists only of
                    // contiguous intervals with a conservative plane proof.
                    if certified_prefix.is_finite() && certified_prefix>=0.0 && certified_prefix<limit {
                        best=Some(certified_prefix);limit=certified_prefix;
                    }
                    continue;
                }
            }
        }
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
        let rotating = start.rotation != end.rotation || start2.rotation != end2.rotation;
        // A shared direction/full interval makes the rotating pair's preferred
        // gap endpoint independent of which body asks the question.
        let hit = if !rotating {
            sweep_time_of_impact(&proxy1_gap,&sub.sweep,&proxy2_gap,&sweep2,limit,cast_slop)
        } else if ch1.into_raw_parts() < ch2.into_raw_parts() {
            sweep_time_of_impact(&proxy1_gap,&sub.sweep,&proxy2_gap,&sweep2,1.0,cast_slop)
        } else {
            sweep_time_of_impact(&proxy2_gap,&sweep2,&proxy1_gap,&sub.sweep,1.0,cast_slop)
        };
        let positive_root = hit.status == SweepToiStatus::Hit && hit.fraction.is_finite()
            && hit.fraction > 0.0 && hit.fraction < 1.0;
        let accepted = if !rotating && positive_root {
            Some(hit.fraction) // Preserve the historical translated positive root.
        } else {
            let preferred = if positive_root { hit.fraction } else { 1.0 };
            if ch1.into_raw_parts() < ch2.into_raw_parts() {
                entropy_zero_gap_safe_fraction(dispatcher,fast.collider.shape.as_ref(),
                    &sub.sweep,co2.shape.as_ref(),&sweep2,preferred,!positive_root)
            } else {
                entropy_zero_gap_safe_fraction(dispatcher,co2.shape.as_ref(),
                    &sweep2,fast.collider.shape.as_ref(),&sub.sweep,preferred,!positive_root)
            }
        };
        // Some(0) is a conservative hold after a certified future collision.
        // None is only confirmed initial overlap, left to contact resolution.
        // The unchanged scheduler consumes positive time in at most8 substeps.
        if let Some(fraction) = accepted {
            if fraction.is_finite() && fraction >= 0.0 && fraction < limit {
                best=Some(fraction);limit=fraction;
            }
        }
    }
    best
}

// Ephemeral relative-motion broadphase. This exact core is also compiled into
// the independent exhaustive-oracle/throughput diagnostic.
pub(super) struct EntropySweptBoundsIndex {
    bvh: Bvh,
    handles: Vec<ColliderHandle>,
}

impl EntropySweptBoundsIndex {
    pub(super) fn from_entries(entries: Vec<(ColliderHandle, Aabb)>) -> Self {
        let (handles, bounds): (Vec<_>, Vec<_>) = entries.into_iter().unzip();
        Self {
            bvh: Bvh::from_leaves(parry::partitioning::BvhBuildStrategy::Binned, &bounds),
            handles,
        }
    }

    pub(super) fn query(&self, aabb: Aabb) -> Vec<ColliderHandle> {
        let mut indices: Vec<_> = self.bvh.leaves(|node| node.aabb().intersects(&aabb)).collect();
        // Match the exhaustive collider iteration order. The preceding native
        // experiment reduces a finite-precision TOI limit sequentially, so a
        // different candidate order could change even a geometrically equal set.
        indices.sort_unstable();
        indices.into_iter().map(|index| self.handles[index as usize]).collect()
    }
}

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
        let local_com = parent.pos_wrt_parent.inverse_transform_point(body.mprops.local_mprops.local_com);
        let bounds = entropy_rotating_sweep_bounds(collider.shape.as_ref(), &start, &end, local_com, cast_slop);
        entries.push((handle, bounds));
    }
    EntropySweptBoundsIndex::from_entries(entries)
}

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
    entropy_geometry_count(5,1);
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
    entropy_geometry_count(4,1);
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
                let mut separated=entropy_interval_plane_separated(shape1,sweep1,shape2,sweep2,lo,hi,axis);
                if !separated {
                    let pose1=sweep1.transform_at(mid);let pose2=sweep2.transform_at(mid);
                    for candidate in entropy_geometry_axes(shape1,&pose1,shape2,&pose2) {
                        if entropy_interval_plane_separated(shape1,sweep1,shape2,sweep2,lo,hi,candidate) {
                            separated=true;break;
                        }
                    }
                }
                if separated {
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


// A positive proxy shell may overlap even though the real surfaces are still
// separated. Only after a real future impact has been admitted, retain the
// last strictly separated sample reached by conservative advancement on the
// SAME native COM/nlerp Sweep. This never repairs a pose or changes a collider.
#[cfg(debug_assertions)]
static ENTROPY_ZERO_GAP_CONTINUATION: [core::sync::atomic::AtomicU64; 4] = [
    core::sync::atomic::AtomicU64::new(0), core::sync::atomic::AtomicU64::new(0),
    core::sync::atomic::AtomicU64::new(0), core::sync::atomic::AtomicU64::new(0),
];

#[cfg(debug_assertions)]
pub(super) fn entropy_zero_gap_continuation_counts() -> [u64; 4] {
    ENTROPY_ZERO_GAP_CONTINUATION.each_ref().map(|v|
        v.load(core::sync::atomic::Ordering::Relaxed))
}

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
        let point_certificate=|direction:Vector| {
            entropy_geometry_count(2,1);
            let Some(axis)=direction.try_normalize() else {return Real::NEG_INFINITY;};
            entropy_geometry_count(3,2);
            let a=support1.local_support_point(axis);
            let b=support2.local_support_point(pos12.rotation.inverse()*-axis);
            (pos12*b-a).dot(axis)-roundoff
        };
        // Preserve an existing GJK-axis proof byte-for-byte in arithmetic.
        let mut clearance=point_certificate(pos12*p2-p1);
        if !clearance.is_finite() || clearance<=0.0 {
            for world_axis in entropy_geometry_axes(shape1,&pose1,shape2,&pose2) {
                let candidate=point_certificate(pose1.rotation.inverse()*world_axis);
                if candidate.is_finite() && candidate>clearance {clearance=candidate;}
            }
        }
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
        match entropy_sweep_physical_hit(&dispatcher,shape1,sweep1,shape2,sweep2) {
            EntropySweepAdmission::Impact(hit) => (Some(hit),entropy_zero_gap_safe_fraction(
                &dispatcher,shape1,sweep1,shape2,sweep2,limit,first_prefix)),
            EntropySweepAdmission::Uncertain{certified_prefix} => (None,Some(certified_prefix)),
            _ => (None,None),
        }
    }
}

/// Fake hook that simply detects if hooks are enabled during CCD.
///
/// This lets us know if another pass is needed when the hooks are non-sync.
#[cfg(all(feature = "parallel", feature = "unsync-callbacks"))]
#[derive(Default)]
struct HookProbe(core::sync::atomic::AtomicBool);

#[cfg(all(feature = "parallel", feature = "unsync-callbacks"))]
impl PhysicsHooks for HookProbe {
    fn filter_contact_pair(
        &self,
        _: &crate::pipeline::PairFilterContext,
    ) -> Option<crate::geometry::SolverFlags> {
        self.0.store(true, core::sync::atomic::Ordering::Relaxed);
        // Irrelevant: reaching this discards the whole pass in favour of the serial redo.
        Some(crate::geometry::SolverFlags::COMPUTE_RIGID_IMPULSES)
    }
}

/// Maps `f` (typically an expensive time-of-impact computation) over the given body handles,
/// in parallel when the `parallel` feature is enabled.
///
/// `f` takes the hooks rather than capturing them, so that a non-`Sync` build can hand the
/// workers a stand-in and keep the user's callback on this thread.
#[cfg(feature = "parallel")]
pub(super) fn map_bodies_parallel<T: Send>(
    handles: &[RigidBodyHandle],
    hooks: &dyn PhysicsHooks,
    f: impl Fn(RigidBodyHandle, &dyn PhysicsHooks) -> T + Sync + Send,
) -> Vec<T> {
    // Below a few dozen bodies the rayon fan-out (pool wake + join) costs more
    // than the sweeps themselves.
    let map_with = |hooks: &(dyn PhysicsHooks + Sync)| {
        if handles.len() >= 64 {
            use rayon::prelude::*;
            return handles.par_iter().map(|h| f(*h, hooks)).collect();
        }
        handles.iter().map(|h| f(*h, hooks)).collect()
    };

    #[cfg(not(feature = "unsync-callbacks"))]
    return map_with(hooks);

    #[cfg(feature = "unsync-callbacks")]
    {
        let probe = HookProbe::default();
        let swept = map_with(&probe);
        if !probe.0.load(core::sync::atomic::Ordering::Relaxed) {
            // No sweep met a hook-flagged pair, so the stand-in answered nothing.
            return swept;
        }
        // One did: redo on this thread with the real hooks. Sweeps only read the body and
        // collider sets and return their result — the caller applies it — so throwing the
        // first pass away is free of side effects.
        drop(swept);
        handles.iter().map(|h| f(*h, hooks)).collect()
    }
}

/// Serial fallback for non-`parallel` builds. Keeps the same shape as the parallel one so
/// both call sites read alike; nothing here needs the hooks to be `Sync`.
#[cfg(not(feature = "parallel"))]
pub(super) fn map_bodies_parallel<T>(
    handles: &[RigidBodyHandle],
    hooks: &dyn PhysicsHooks,
    f: impl Fn(RigidBodyHandle, &dyn PhysicsHooks) -> T,
) -> Vec<T> {
    handles.iter().map(|h| f(*h, hooks)).collect()
}
