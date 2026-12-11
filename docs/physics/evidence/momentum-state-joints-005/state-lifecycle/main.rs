//! Isolated native-state diagnostic for ES-PHYSICAL-FOUNDATION-RENAISSANCE-001.
//!
//! Compile only against the source-audited experimental Rapier3D 0.36.1 crate.
//! This file changes no solver settings at runtime beyond the matched fixture.
//! It is not a selected backend, a replacement game controller, or a waiver of
//! the public fixture's 1e-3 kg*m^2/s angular-momentum bound.
//!
//! API/source audit: Rapier 3406750a38286a0d3c7d0f4be2f9d53153e81d90;
//! Godot wrapper 7bd25b62de20078419f059e6a157df5ded350902.
//! The surrounding build must retain the exact crate/patch/Cargo.lock hashes.
#![recursion_limit = "256"]

use rapier3d::prelude::*;
use serde_json::{json, Value};

type V64 = [f64; 3];

#[derive(Clone, Copy)]
struct Profile {
    name: &'static str,
    capsule: bool,
    mass: f64,
    radius: f64,
    height: f64,
    depth: f64,
    speed: f64,
}

impl Profile {
    fn inertia(self) -> Vector {
        if self.capsule {
            // Matches the explicitly assigned public fixture inertia, not an
            // independently inferred capsule-density tensor.
            let transverse =
                self.mass * (self.height * self.height + 3.0 * self.radius * self.radius) / 12.0;
            Vector::new(
                transverse as Real,
                (self.mass * 0.5 * self.radius * self.radius) as Real,
                transverse as Real,
            )
        } else {
            // Godot fixture computes scalar squared lengths as doubles, creates
            // the float32 Vector3, then multiplies mass and divides by twelve.
            Vector::new(
                (self.height * self.height + self.depth * self.depth) as Real,
                (4.0 * self.radius * self.radius + self.depth * self.depth) as Real,
                (4.0 * self.radius * self.radius + self.height * self.height) as Real,
            ) * self.mass as Real
                / 12.0
        }
    }

    fn separation(self) -> f64 {
        // Fixed across rates, exactly as the original Godot fixture.
        (2.0 * self.radius + 0.1).max(2.0 * self.speed / 60.0 * 0.45)
    }

    fn shape(self) -> ColliderBuilder {
        if self.capsule {
            // Rapier takes half the straight segment, not half total height.
            ColliderBuilder::capsule_y(
                (self.height * 0.5 - self.radius) as Real,
                self.radius as Real,
            )
        } else {
            ColliderBuilder::cuboid(
                self.radius as Real,
                (self.height * 0.5) as Real,
                (self.depth * 0.5) as Real,
            )
        }
    }
}

fn v64(v: Vector) -> V64 {
    [v.x as f64, v.y as f64, v.z as f64]
}
fn add(a: V64, b: V64) -> V64 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
fn sub(a: V64, b: V64) -> V64 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
fn scale(a: V64, s: f64) -> V64 {
    [a[0] * s, a[1] * s, a[2] * s]
}
fn dot(a: V64, b: V64) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
fn cross(a: V64, b: V64) -> V64 {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}
fn norm(a: V64) -> f64 {
    dot(a, a).sqrt()
}
fn finite(a: V64) -> bool {
    a.iter().all(|v| v.is_finite())
}
fn axes(rotation: Rotation) -> [V64; 3] {
    [
        v64(rotation * Vector::X),
        v64(rotation * Vector::Y),
        v64(rotation * Vector::Z),
    ]
}
fn physical_spin(frame: [V64; 3], inertia: V64, omega: V64) -> V64 {
    // Independent f64 R*diag(I)*R^T*omega reconstruction from actual native
    // frame columns. No normalization, native-state mutation, or fitted tensor.
    let local = [
        dot(frame[0], omega),
        dot(frame[1], omega),
        dot(frame[2], omega),
    ];
    add(
        add(
            scale(frame[0], inertia[0] * local[0]),
            scale(frame[1], inertia[1] * local[1]),
        ),
        scale(frame[2], inertia[2] * local[2]),
    )
}

struct BodySample {
    record: Value,
    p: V64,
    h_physical: V64,
    h_effective: V64,
    h_physical_f32: V64,
    energy: f64,
    finite: bool,
}

fn body_sample(body: &RigidBody) -> BodySample {
    let mass = body.mass() as f64;
    let position = v64(body.translation());
    let com = v64(body.center_of_mass());
    let pose_com = v64(*body.position() * body.local_center_of_mass());
    let velocity = v64(body.linvel());
    let omega = v64(body.angvel());
    let rotation = *body.rotation();
    let props = body.mass_properties();
    let principal = props.local_mprops.principal_inertia();
    let local_frame = props.local_mprops.principal_inertia_local_frame;
    let world_frame = rotation * local_frame;
    let frame_columns = axes(world_frame);
    let spin = physical_spin(frame_columns, v64(principal), omega);
    // The pinned source's stale docs call this a "square root", but its actual
    // implementation inverts world_inv_inertia and returns I, not sqrt(I).
    // Do not square it. This second oracle intentionally uses the native matrix.
    let effective = props.effective_angular_inertia();
    let effective_spin = v64(effective * body.angvel());
    let physical_float32 =
        v64(world_frame * (principal * (world_frame.inverse() * body.angvel())));
    let momentum = scale(velocity, mass);
    let orbital = cross(pose_com, momentum);
    let native_orbital = cross(com, momentum);
    let energy = 0.5 * mass * dot(velocity, velocity) + 0.5 * dot(omega, spin);
    let effective_columns = [
        v64(effective * Vector::X),
        v64(effective * Vector::Y),
        v64(effective * Vector::Z),
    ];
    let native_inverse_columns = [
        v64(props.effective_world_inv_inertia * Vector::X),
        v64(props.effective_world_inv_inertia * Vector::Y),
        v64(props.effective_world_inv_inertia * Vector::Z),
    ];
    let finite_state = mass.is_finite()
        && mass > 0.0
        && finite(position)
        && finite(com)
        && finite(pose_com)
        && finite(velocity)
        && finite(omega)
        && finite(v64(principal))
        && finite(v64(body.local_center_of_mass()))
        && finite(v64(props.effective_inv_mass))
        && finite(spin)
        && finite(effective_spin)
        && finite(physical_float32)
        && frame_columns.iter().all(|v| finite(*v))
        && effective_columns.iter().all(|v| finite(*v))
        && native_inverse_columns.iter().all(|v| finite(*v))
        && energy.is_finite();
    BodySample {
        record: json!({
            "position_m": position,
            "pose_native": body.position(),
            "orientation_native": rotation,
            "orientation_basis_columns": axes(rotation),
            "linear_velocity_m_s": velocity,
            "angular_velocity_rad_s": omega,
            "mass_kg": mass,
            "com_world_m": com,
            "com_world_reconstructed_from_pose_m": pose_com,
            "native_pose_com_disagreement_m": norm(sub(com, pose_com)),
            "com_local_m": v64(body.local_center_of_mass()),
            "principal_inertia_kg_m2": v64(principal),
            "principal_frame_local_basis_columns": axes(local_frame),
            "principal_frame_local_native": local_frame,
            "principal_frame_world_basis_columns": frame_columns,
            "native_effective_inertia_world_columns_kg_m2": effective_columns,
            "native_effective_inverse_inertia_world_columns": native_inverse_columns,
            "effective_inverse_mass": v64(props.effective_inv_mass),
            "linear_momentum_kg_m_s": momentum,
            "orbital_angular_momentum_from_pose_kg_m2_s": orbital,
            "orbital_angular_momentum_from_native_com_kg_m2_s": native_orbital,
            "spin_angular_momentum_physical_f64_kg_m2_s": spin,
            "spin_angular_momentum_physical_f32_kg_m2_s": physical_float32,
            "spin_angular_momentum_native_effective_kg_m2_s": effective_spin,
            "kinetic_energy_physical_f64_j": energy,
            "ccd_enabled": body.is_ccd_enabled(),
            "gyroscopic_forces_enabled": body.gyroscopic_forces_enabled(),
            "ccd_active": body.is_ccd_active(),
            "sleeping": body.is_sleeping(),
            "gravity_scale": body.gravity_scale(),
            "linear_damping": body.linear_damping(),
            "angular_damping": body.angular_damping(),
            "finite": finite_state
        }),
        p: momentum,
        h_physical: add(orbital, spin),
        h_effective: add(native_orbital, effective_spin),
        h_physical_f32: add(orbital, physical_float32),
        energy,
        finite: finite_state,
    }
}

struct World {
    pipeline: PhysicsPipeline,
    params: IntegrationParameters,
    islands: IslandManager,
    broad: BroadPhaseBvh,
    narrow: NarrowPhase,
    bodies: RigidBodySet,
    colliders: ColliderSet,
    impulses: ImpulseJointSet,
    multibodies: MultibodyJointSet,
    soft_bodies: SoftBodySet,
    ccd: CCDSolver,
}

impl World {
    fn new(hz: usize) -> Self {
        let params = IntegrationParameters {
            dt: 1.0 / hz as Real,
            length_unit: 1.0,
            contact_softness: SpringCoefficients {
                natural_frequency: 30.0,
                damping_ratio: 10.0,
            },
            normalized_allowed_linear_error: 0.005,
            normalized_max_corrective_velocity: 3.0,
            normalized_prediction_distance: 0.02,
            normalized_max_linear_velocity: 400.0,
            max_ccd_substeps: 8,
            num_solver_iterations: 4,
            num_internal_pgs_iterations: 1,
            num_internal_stabilization_iterations: 1,
            warmstart_joints: true,
            // In the wrapper min_ccd_dt remains 1/60/100 at every nominal rate.
            // Default contact clustering/recycling and default gyro stay on.
            ..Default::default()
        };
        let mut pipeline = PhysicsPipeline::new();
        pipeline.configure_thread_pool(2).expect("dedicated two-thread pool");
        Self {
            pipeline,
            params,
            islands: IslandManager::new(),
            broad: BroadPhaseBvh::new(),
            narrow: NarrowPhase::new(),
            bodies: RigidBodySet::new(),
            colliders: ColliderSet::new(),
            impulses: ImpulseJointSet::new(),
            multibodies: MultibodyJointSet::new(),
            soft_bodies: SoftBodySet::new(),
            ccd: CCDSolver::new(),
        }
    }

    fn insert(&mut self, profile: Profile, x: Real, collisions: bool) -> (RigidBodyHandle, ColliderHandle) {
        let body = RigidBodyBuilder::dynamic()
            .translation(Vector::new(x, 0.0, 0.0))
            .additional_mass_properties(MassProperties::new(
                Vector::ZERO,
                profile.mass as Real,
                profile.inertia(),
            ))
            .gravity_scale(0.0)
            .linear_damping(0.0)
            .angular_damping(0.0)
            .can_sleep(false)
            .ccd_enabled(true)
            .build();
        let body_handle = self.bodies.insert(body);
        let collision_groups = InteractionGroups::new(
            Group::GROUP_1,
            if collisions { Group::GROUP_1 } else { Group::NONE },
            InteractionTestMode::Or,
        );
        let solver_groups =
            InteractionGroups::new(Group::GROUP_1, Group::GROUP_1, InteractionTestMode::Or);
        let collider = profile
            .shape()
            .density(0.0)
            .friction(0.0)
            .restitution(0.0)
            .friction_combine_rule(CoefficientCombineRule::Min)
            .restitution_combine_rule(CoefficientCombineRule::ClampedSum)
            .collision_groups(collision_groups)
            .solver_groups(solver_groups)
            .active_hooks(ActiveHooks::empty())
            .active_events(ActiveEvents::CONTACT_FORCE_EVENTS)
            .contact_force_event_threshold(-Real::MAX)
            .contact_skin(0.0)
            .build();
        let collider_handle =
            self.colliders.insert_with_parent(collider, body_handle, &mut self.bodies);
        self.bodies[body_handle].recompute_mass_properties_from_colliders(&self.colliders);
        (body_handle, collider_handle)
    }

    fn step(&mut self) {
        self.pipeline.step(
            Vector::ZERO,
            &self.params,
            &mut self.islands,
            &mut self.broad,
            &mut self.narrow,
            &mut self.bodies,
            &mut self.colliders,
            &mut self.impulses,
            &mut self.multibodies,
            &mut self.soft_bodies,
            &mut self.ccd,
            &(),
            &(),
        );
    }

    fn settings(&self) -> Value {
        let p = &self.params;
        json!({
            "dt_s": p.dt,
            "min_ccd_dt_s": p.min_ccd_dt,
            "max_ccd_substeps": p.max_ccd_substeps,
            "length_unit_m": p.length_unit,
            "contact_natural_frequency_hz": p.contact_softness.natural_frequency,
            "contact_damping_ratio": p.contact_softness.damping_ratio,
            "allowed_linear_error_m": p.normalized_allowed_linear_error * p.length_unit,
            "prediction_distance_m": p.normalized_prediction_distance * p.length_unit,
            "max_corrective_velocity_m_s": p.normalized_max_corrective_velocity * p.length_unit,
            "max_linear_velocity_m_s": p.normalized_max_linear_velocity * p.length_unit,
            "solver_iterations": p.num_solver_iterations,
            "internal_pgs_iterations": p.num_internal_pgs_iterations,
            "internal_stabilization_iterations": p.num_internal_stabilization_iterations,
            "contact_clustering": p.contact_clustering,
            "contact_recycling": p.contact_recycling,
            "normalized_contact_recycle_distance": p.normalized_contact_recycle_distance,
            "warmstart_joints": p.warmstart_joints,
            "thread_count": self.pipeline.num_threads(),
            "active_hooks": "empty; ordinary fixture has no exceptions/one-way/conveyor",
            "contact_events": "CONTACT_FORCE_EVENTS; no-op event handler",
            "collision_group_test": "Or, membership1, mask1 for colliding or mask0 for free",
            "solver_groups": "Or, membership1, mask1",
            "friction": 0.0,
            "restitution": 0.0,
            "friction_combine_rule": "Min",
            "restitution_combine_rule": "ClampedSum",
            "contact_skin_m": 0.0,
            "density": 0.0,
            "gyroscopic_forces": "actual per-body flag read each sample; nominal scenarios keep pinned builder default",
            "all_other_integration_fields": "pinned Rapier 0.36.1 default"
        })
    }
}

fn scenario(profile: Profile, hz: usize, collisions: bool, rotor_gyro: Option<bool>) -> (Value, bool) {
    let mut world = World::new(hz);
    let half_separation = (profile.separation() * 0.5) as Real;
    let (a, ca) = world.insert(profile, -half_separation, collisions);
    let (b, cb) = world.insert(profile, half_separation, collisions);
    world.step();
    world.step();
    let speed = if rotor_gyro.is_some() { 0.0 } else { profile.speed };
    world.bodies[a].set_linvel(Vector::new(speed as Real, 0.0, 0.0), true);
    world.bodies[b].set_linvel(Vector::new(-speed as Real, 0.0, 0.0), true);
    let initial_spin = if let Some(enabled) = rotor_gyro {
        world.bodies[a].enable_gyroscopic_forces(enabled);
        world.bodies[b].enable_gyroscopic_forces(enabled);
        // Opposite nonprincipal spins make total initial H exactly zero.
        // The absolute 1e-3 gate therefore remains unchanged even for these
        // separately labelled, non-public-fixture free-rotor controls.
        let spin = Vector::new(0.31, 0.53, 0.71);
        world.bodies[a].set_angvel(spin, true);
        world.bodies[b].set_angvel(-spin, true);
        spin
    } else {
        Vector::ZERO
    };
    let settings = world.settings();
    let mut trajectory = Vec::with_capacity(hz);
    let mut initial_p = [0.0; 3];
    let mut initial_h = [0.0; 3];
    let mut initial_native_h = [0.0; 3];
    let mut initial_energy = 0.0;
    let mut final_p = [0.0; 3];
    let mut final_h = [0.0; 3];
    let mut final_native_h = [0.0; 3];
    let mut final_energy = 0.0;
    let mut peak_p_error = 0.0_f64;
    let mut peak_h_error = 0.0_f64;
    let mut peak_native_h_error = 0.0_f64;
    let mut peak_oracle_disagreement = 0.0_f64;
    let mut peak_energy = 0.0_f64;
    let mut all_finite = true;
    let mut active_contact_samples = 0_usize;
    let mut peak_contact_impulse = 0.0_f64;
    // Tick0 is the native state immediately after initial velocity publication.
    // Ticks1..hz-1 follow completed pipeline steps, giving the same native
    // one-second public-callback endpoint without a hidden extra integration.
    for tick in 0..hz {
        if tick > 0 {
            world.step();
        }
        let sample_a = body_sample(&world.bodies[a]);
        let sample_b = body_sample(&world.bodies[b]);
        let p = add(sample_a.p, sample_b.p);
        let h = add(sample_a.h_physical, sample_b.h_physical);
        let native_h = add(sample_a.h_effective, sample_b.h_effective);
        let physical_float32_h = add(sample_a.h_physical_f32, sample_b.h_physical_f32);
        let energy = sample_a.energy + sample_b.energy;
        if tick == 0 {
            initial_p = p;
            initial_h = h;
            initial_native_h = native_h;
            initial_energy = energy;
        }
        all_finite &= sample_a.finite && sample_b.finite;
        peak_p_error = peak_p_error.max(norm(sub(p, initial_p)));
        peak_h_error = peak_h_error.max(norm(sub(h, initial_h)));
        peak_native_h_error = peak_native_h_error.max(norm(sub(native_h, initial_native_h)));
        peak_oracle_disagreement = peak_oracle_disagreement.max(norm(sub(h, native_h)));
        peak_energy = peak_energy.max(energy);
        final_p = p;
        final_h = h;
        final_native_h = native_h;
        final_energy = energy;
        let contact = if let Some(pair) = world.narrow.contact_pair(ca, cb) {
            active_contact_samples += usize::from(pair.has_any_active_contact());
            peak_contact_impulse = peak_contact_impulse.max(pair.total_impulse_magnitude() as f64);
            json!({
                "pair_exists": true,
                "active": pair.has_any_active_contact(),
                "manifold_count": pair.manifolds().len(),
                "solver_manifold_count": pair.solver_manifolds().len(),
                "reported_total_impulse_ns": v64(pair.total_impulse()),
                "reported_total_impulse_magnitude_ns": pair.total_impulse_magnitude(),
                "impulse_scope": "pair cached solver manifold aggregate; not an independent momentum oracle"
            })
        } else {
            json!({"pair_exists": false, "active": false})
        };
        trajectory.push(json!({
            "tick": tick,
            "elapsed_s": tick as f64 * world.params.dt as f64,
            "sample_phase": "synchronized native RigidBodySet after completed pipeline step (tick0 before motion)",
            "a": sample_a.record,
            "b": sample_b.record,
            "linear_momentum_kg_m_s": p,
            "angular_momentum_physical_f64_kg_m2_s": h,
            "angular_momentum_with_physical_f32_spin_kg_m2_s": physical_float32_h,
            "angular_momentum_native_effective_kg_m2_s": native_h,
            "physical_native_angular_disagreement_kg_m2_s": norm(sub(h, native_h)),
            "kinetic_energy_physical_f64_j": energy,
            "contacts": contact
        }));
    }
    let h_limit = 0.001_f64.max(norm(initial_h) * 0.001);
    let p_limit = 0.001_f64.max(profile.mass * speed * 0.0001);
    let h_error = norm(sub(final_h, initial_h));
    let native_h_error = norm(sub(final_native_h, initial_native_h));
    let p_error = norm(sub(final_p, initial_p));
    let energy_limit = initial_energy * 1.01 + 0.0001;
    let checks = json!({
        "finite_native_states": all_finite,
        "final_physical_angular_momentum": h_error < h_limit,
        "final_native_effective_angular_momentum": native_h_error < h_limit,
        "final_linear_momentum": p_error < p_limit,
        "final_no_energy_creation": final_energy <= energy_limit,
        "free_control_has_no_contacts": collisions || active_contact_samples == 0
    });
    let passed = all_finite
        && h_error < h_limit
        && native_h_error < h_limit
        && p_error < p_limit
        && final_energy <= energy_limit
        && (collisions || active_contact_samples == 0);
    (
        json!({
            "schema_version": 1,
            "case": format!("{}_{}hz_{}", profile.name, hz,
                match rotor_gyro { Some(true) => "free_rotor_gyro_on", Some(false) => "free_rotor_gyro_off", None if collisions => "head_on", None => "free" }),
            "matches_public_nominal_setup": rotor_gyro.is_none(),
            "additional_control": if rotor_gyro.is_some() { "anisotropic opposite-spin cutter pair; no collisions" } else { "none" },
            "initial_angular_velocity_a_rad_s": v64(initial_spin),
            "initial_angular_velocity_b_rad_s": v64(-initial_spin),
            "profile": profile.name,
            "dimension": "3d",
            "physics_hz": hz,
            "collisions": collisions,
            "backend_scope": "isolated experimental native Rapier; exact patched crate receipt supplied by harness",
            "observation_scope": "actual native states after full pipeline return; no Godot Node/direct-state getters",
            "fresh_world_per_scenario": true,
            "orientation_representation": "right-handed basis columns; no quaternion normalization or conversion",
            "shape": if profile.capsule {"capsule_y"} else {"cuboid"},
            "size_m": [2.0 * profile.radius, profile.height, profile.depth],
            "requested_mass_kg_each": profile.mass,
            "requested_inertia_kg_m2": v64(profile.inertia()),
            "speed_m_s_each": speed,
            "initial_center_separation_m": profile.separation(),
            "warmup_zero_velocity_steps": 2,
            "samples": hz,
            "motion_pipeline_steps": hz - 1,
            "elapsed_motion_s": (hz - 1) as f64 * world.params.dt as f64,
            "settings": settings,
            "checks": checks,
            "pass": passed,
            "gate_semantics": "original final H bound1e-3 and original final P/E bounds retained; peak errors are diagnostics, not relaxed admission",
            "angular_momentum_limit_kg_m2_s": h_limit,
            "linear_momentum_limit_kg_m_s": p_limit,
            "final_energy_upper_bound_j": energy_limit,
            "initial_linear_momentum_kg_m_s": initial_p,
            "final_linear_momentum_kg_m_s": final_p,
            "final_linear_momentum_error_kg_m_s": p_error,
            "peak_linear_momentum_error_kg_m_s": peak_p_error,
            "initial_physical_angular_momentum_kg_m2_s": initial_h,
            "final_physical_angular_momentum_kg_m2_s": final_h,
            "final_physical_angular_error_kg_m2_s": h_error,
            "peak_physical_angular_error_kg_m2_s": peak_h_error,
            "initial_native_effective_angular_momentum_kg_m2_s": initial_native_h,
            "final_native_effective_angular_momentum_kg_m2_s": final_native_h,
            "final_native_effective_angular_error_kg_m2_s": native_h_error,
            "peak_native_effective_angular_error_kg_m2_s": peak_native_h_error,
            "peak_physical_native_angular_disagreement_kg_m2_s": peak_oracle_disagreement,
            "initial_energy_j": initial_energy,
            "final_energy_j": final_energy,
            "peak_energy_j": peak_energy,
            "active_contact_samples": active_contact_samples,
            "peak_reported_contact_impulse_ns": peak_contact_impulse,
            "trajectory": trajectory
        }),
        passed,
    )
}

fn historical_main() {
    let profiles = [
        Profile {name: "capsule", capsule: true, mass: 100.0, radius: 0.32, height: 1.8, depth: 0.64, speed: 4.5},
        Profile {name: "utility", capsule: false, mass: 2400.0, radius: 1.8, height: 2.0, depth: 5.4, speed: 12.0},
        Profile {name: "cutter", capsule: false, mass: 1900.0, radius: 1.2, height: 1.6, depth: 8.4, speed: 28.0},
    ];
    let mut failures = 0_usize;
    let mut scenarios = 0_usize;
    for profile in profiles {
        for hz in [60_usize, 120, 240] {
            for collisions in [true, false] {
                let (record, passed) = scenario(profile, hz, collisions, None);
                println!("ES_NATIVE_MOMENTUM {}", serde_json::to_string(&record).expect("scenario JSON"));
                scenarios += 1;
                failures += usize::from(!passed);
            }
        }
    }
    for gyro_enabled in [true, false] {
        let (record, passed) = scenario(profiles[2], 60, false, Some(gyro_enabled));
        println!("ES_NATIVE_MOMENTUM {}", serde_json::to_string(&record).expect("rotor JSON"));
        scenarios += 1;
        failures += usize::from(!passed);
    }
    eprintln!("native momentum diagnostic: {scenarios} scenarios, {failures} adverse scenarios");
    if failures > 0 {
        std::process::exit(1);
    }
}

// Separate ordinary-speed authored-state/impulse lifecycle controls.
// The historical oracle above remains byte-identical except its entry name.
fn lifecycle_case(name:&str)->Value {
 let profile=Profile{name:"cutter",capsule:false,mass:1900.0,radius:1.2,height:1.6,depth:8.4,speed:0.0};
 let mut w=World::new(60);let (mut h,_)=w.insert(profile,-1.6,false);w.step();w.step();
 w.bodies[h].set_angvel(Vector::new(0.31,0.53,0.71),true);
 if name=="gyro_reenabled" {w.bodies[h].enable_gyroscopic_forces(false);for _ in 0..20{w.step();}w.bodies[h].enable_gyroscopic_forces(true);}
 let first=body_sample(&w.bodies[h]);let mut expected_h=first.h_physical;let mut expected_p=first.p;
 let effective_offset=sub(first.h_effective,first.h_physical);
 let mut peak_h=0.0_f64;let mut peak_effective=0.0_f64;let mut peak_p=0.0_f64;
 let mut final_h=0.0;let mut final_effective=0.0;let mut final_p=0.0;let mut finite_states=true;
 let mut trajectory=Vec::new();let mut actions=Vec::new();let mut cache_hidden=true;let mut generation_changed=true;
 for tick in 0..=120 {
  if tick>0 {
   let before=body_sample(&w.bodies[h]);let mut declared_h=[0.0;3];let mut declared_p=[0.0;3];let mut action="none";
   if name=="repeated_torque_impulse" || (name=="torque_impulse" && tick==30) {
     let j=if name=="repeated_torque_impulse" {Vector::new(0.013,-0.007,0.0025)}else{Vector::new(13.0,-7.0,2.5)};
     w.bodies[h].apply_torque_impulse(j,true);declared_h=v64(j);action="native applied torque impulse";
   } else if tick==30 {
    match name {
     "angular_setter"=>{w.bodies[h].set_angvel(Vector::new(0.4,-0.3,0.2),true);action="authored angular velocity";},
     "orientation_setter"=>{let q=Rotation::from_rotation_z(0.3)**w.bodies[h].rotation();w.bodies[h].set_rotation(q,true);action="authored orientation";},
     "mass_frame_setter"=>{w.bodies[h].set_additional_mass_properties(MassProperties::with_principal_inertia_frame(
       Vector::new(0.3,-0.2,0.1),profile.mass as Real,profile.inertia()*Vector::new(1.2,0.8,1.1),
       Rotation::from_rotation_y(0.4)),true);w.bodies[h].recompute_mass_properties_from_colliders(&w.colliders);action="authored COM inertia and frame";},
     "point_impulse"=>{let j=Vector::new(13.0,-7.0,2.5);let p=w.bodies[h].center_of_mass()+Vector::new(0.7,0.3,-0.2);
       declared_h=cross(v64(p),v64(j));declared_p=v64(j);w.bodies[h].apply_impulse_at_point(j,p,true);action="native applied impulse at world point";},
     "serde_roundtrip"=>{let encoded=serde_json::to_string(&w.bodies[h]).unwrap();cache_hidden=!encoded.contains("angular_momentum");
       let decoded:RigidBody=serde_json::from_str(&encoded).unwrap();w.bodies[h].copy_from(&decoded);action="serde state roundtrip";},
     "sleep_wake"=>{w.bodies[h].sleep();w.bodies[h].wake_up(true);w.bodies[h].set_angvel(Vector::new(0.2,-0.1,0.3),true);action="authored sleep and wake state";},
     "retire_reinsert"=>{let clone=w.bodies[h].clone();let old=h;w.bodies.remove(h,&mut w.islands,&mut w.colliders,&mut w.impulses,&mut w.multibodies,&mut w.soft_bodies,true);
       h=w.bodies.insert(clone);generation_changed=h!=old;
       let c=profile.shape().density(0.0).collision_groups(InteractionGroups::new(Group::GROUP_1,Group::NONE,InteractionTestMode::Or)).build();
       w.colliders.insert_with_parent(c,h,&mut w.bodies);w.bodies[h].recompute_mass_properties_from_colliders(&w.colliders);action="native body retirement and generation replacement";},
     _=>{},
    }
    if ["angular_setter","orientation_setter","mass_frame_setter","sleep_wake"].contains(&name) {
      let after=body_sample(&w.bodies[h]);declared_h=sub(after.h_physical,before.h_physical);declared_p=sub(after.p,before.p);
    }
   }
   expected_h=add(expected_h,declared_h);expected_p=add(expected_p,declared_p);
   if action!="none" {actions.push(json!({"tick":tick,"action":action,"external_H_delta":declared_h,"external_P_delta":declared_p}));}
   w.step();
  }
  let s=body_sample(&w.bodies[h]);finite_states&=s.finite;
  final_h=norm(sub(s.h_physical,expected_h));final_effective=norm(sub(s.h_effective,add(expected_h,effective_offset)));final_p=norm(sub(s.p,expected_p));
  peak_h=peak_h.max(final_h);peak_effective=peak_effective.max(final_effective);peak_p=peak_p.max(final_p);
  trajectory.push(json!({"tick":tick,"body":s.record,"expected_H_external_ledger":expected_h,"expected_P_external_ledger":expected_p,
      "H_error":final_h,"effective_H_error":final_effective,"P_error":final_p}));
 }
 let mut checks=json!({"finite":finite_states,"physical_H_external_ledger":final_h<0.001,"effective_H_external_ledger":final_effective<0.001,
    "P_external_ledger":final_p<0.001,"native_cache_omitted_from_serialized_state":cache_hidden,"retirement_generation_changed":generation_changed});
 if name!="serde_roundtrip" {checks.as_object_mut().unwrap().remove("native_cache_omitted_from_serialized_state");}
 if name!="retire_reinsert" {checks.as_object_mut().unwrap().remove("retirement_generation_changed");}
 let pass=checks.as_object().unwrap().values().all(|x|x.as_bool().unwrap());
 json!({"case":name,"cohort":"native-momentum-lifecycle-005-not-historical","checks":checks,"pass":pass,
   "angular_bound_kg_m2_s":0.001,"linear_bound_kg_m_s":0.001,"actions":actions,"trajectory":trajectory,
   "external_edit_ledger":"Only an explicitly authored state edit adds its immediate pre/post H/P delta; future step state is never fitted. Native impulses use requested physical impulse.",
   "gyro_reenabled_scope":"gyro-off preconditioning precedes tick0; closed ledger starts after explicit enable",
   "final_H_error":final_h,"peak_H_error":peak_h,"final_effective_H_error":final_effective,"peak_effective_H_error":peak_effective,
   "final_P_error":final_p,"peak_P_error":peak_p})
}
fn main(){let mut failed=0;for name in ["angular_setter","orientation_setter","mass_frame_setter","torque_impulse","repeated_torque_impulse",
 "point_impulse","serde_roundtrip","sleep_wake","retire_reinsert","gyro_reenabled"] {
 let s=lifecycle_case(name);if !s["pass"].as_bool().unwrap(){failed+=1;}println!("ES_NATIVE_LIFECYCLE_005 {}",s);
}if failed>0{std::process::exit(1)}}
