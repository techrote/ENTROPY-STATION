//! Matched native-pipeline workload measurements, not rendered game benchmarks.
//! Shapes/masses use the selected astronaut and Wren hull. No script position or
//! velocity repair occurs during sampling. External pressure/tow forces are
//! explicit inputs, outside the timed pipeline interval.
#![recursion_limit = "256"]
use rapier3d::prelude::*;
use serde_json::{json, Value};
use std::time::Instant;

struct World {
    pipeline: PhysicsPipeline,
    params: IntegrationParameters,
    islands: IslandManager,
    broad: BroadPhaseBvh,
    narrow: NarrowPhase,
    bodies: RigidBodySet,
    colliders: ColliderSet,
    joints: ImpulseJointSet,
    multibodies: MultibodyJointSet,
    soft: SoftBodySet,
    ccd: CCDSolver,
    moving: Vec<RigidBodyHandle>,
    forces: Vec<Vector>,
}
impl World {
    fn new() -> Self {
        let mut pipeline = PhysicsPipeline::new();
        pipeline.configure_thread_pool(2).expect("dedicated two-thread native pool");
        Self {
            pipeline,
            params: IntegrationParameters {
                dt: 1.0 / 60.0,
                length_unit: 1.0,
                contact_softness: SpringCoefficients { natural_frequency: 30.0, damping_ratio: 10.0 },
                normalized_allowed_linear_error: 0.005,
                normalized_prediction_distance: 0.02,
                normalized_max_corrective_velocity: 3.0,
                normalized_max_linear_velocity: 400.0,
                max_ccd_substeps: 8,
                num_solver_iterations: 4,
                num_internal_pgs_iterations: 1,
                num_internal_stabilization_iterations: 1,
                warmstart_joints: true,
                ..Default::default()
            },
            islands: IslandManager::new(), broad: BroadPhaseBvh::new(),
            narrow: NarrowPhase::new(), bodies: RigidBodySet::new(),
            colliders: ColliderSet::new(), joints: ImpulseJointSet::new(),
            multibodies: MultibodyJointSet::new(), soft: SoftBodySet::new(),
            ccd: CCDSolver::new(), moving: Vec::new(), forces: Vec::new(),
        }
    }
    fn dynamic(&mut self, position: Vector, capsule: bool, velocity: Vector, force: Vector) -> RigidBodyHandle {
        let (mass, inertia, shape) = if capsule {
            (100.0, Vector::new(29.56, 5.12, 29.56), ColliderBuilder::capsule_y(0.58, 0.32))
        } else {
            (2400.0, Vector::new(6632.0, 8424.0, 3392.0), ColliderBuilder::cuboid(1.8, 1.0, 2.7))
        };
        let handle = self.bodies.insert(RigidBodyBuilder::dynamic()
            .translation(position).linvel(velocity).ccd_enabled(true).can_sleep(false)
            .linear_damping(0.0).angular_damping(0.0).gravity_scale(0.0)
            .additional_mass_properties(MassProperties::new(Vector::ZERO, mass, inertia)));
        self.colliders.insert_with_parent(shape.density(0.0).friction(0.0).restitution(0.0)
            .contact_skin(0.0).build(), handle, &mut self.bodies);
        self.bodies[handle].recompute_mass_properties_from_colliders(&self.colliders);
        self.moving.push(handle); self.forces.push(force);
        handle
    }
    fn step(&mut self) -> (u64, u64) {
        let input = Instant::now();
        for (handle, force) in self.moving.iter().zip(&self.forces) {
            self.bodies[*handle].reset_forces(false);
            self.bodies[*handle].add_force(*force, false);
        }
        let control_ns = input.elapsed().as_nanos() as u64;
        let native = Instant::now();
        self.pipeline.step(Vector::ZERO, &self.params, &mut self.islands, &mut self.broad,
            &mut self.narrow, &mut self.bodies, &mut self.colliders, &mut self.joints,
            &mut self.multibodies, &mut self.soft, &mut self.ccd, &(), &());
        (native.elapsed().as_nanos() as u64, control_ns)
    }
    fn state(&self) -> Value {
        json!(self.moving.iter().map(|h| {
            let b = &self.bodies[*h];
            json!({"p": b.translation(), "q": b.rotation(), "v": b.linvel(), "w": b.angvel()})
        }).collect::<Vec<_>>())
    }
}

fn populate(kind: &str, count: usize) -> World {
    let mut world = World::new();
    if kind == "sparse_vessels" || kind == "sparse_astronauts" {
        for i in 0..count {
            let position = Vector::new((i % 32) as Real * 40.0, ((i / 32) % 32) as Real * 40.0,
                (i / 1024) as Real * 40.0);
            world.dynamic(position, kind == "sparse_astronauts", Vector::new(4.5, 0.0, 0.0), Vector::ZERO);
        }
    } else if kind == "moving_machinery" {
        for i in 0..count {
            let origin = Vector::new((i % 16) as Real * 15.0, (i / 16) as Real * 15.0, 0.0);
            let anchor = world.bodies.insert(RigidBodyBuilder::fixed().translation(origin));
            let arm = world.dynamic(origin, false, Vector::ZERO, Vector::ZERO);
            world.bodies[arm].set_angvel(Vector::new(0.0, 0.3, 0.0), true);
            world.joints.insert(anchor, arm, RevoluteJointBuilder::new(Vector::Y)
                .motor_velocity(0.3, 0.5).motor_max_force(1500.0), true);
        }
    } else {
        assert_eq!(count % 2, 0);
        for pair in 0..count / 2 {
            let capsule = kind == "astronaut_pressure_contacts";
            let cell = if capsule { 6.0 } else { 30.0 };
            let origin = Vector::new((pair % 32) as Real * cell, (pair / 32) as Real * cell, 0.0);
            let half = match kind { "astronaut_pressure_contacts" => 0.37,
                "vessel_pressure_contacts" => 1.85, "docked_vessels" => 2.0,
                "towed_vessels" => 2.3, _ => panic!("unknown workload") };
            let pressure = if capsule { 220.0 } else if kind == "towed_vessels" { -1800.0 } else { 2400.0 };
            let speed = if kind.contains("pressure") { if capsule { 4.5 } else { 12.0 } } else { 0.0 };
            let a = world.dynamic(origin - Vector::X * half, capsule, Vector::X * speed, Vector::X * pressure);
            let b = world.dynamic(origin + Vector::X * half, capsule, -Vector::X * speed, -Vector::X * pressure);
            if kind == "docked_vessels" {
                world.joints.insert(a, b, FixedJointBuilder::new().contacts_enabled(false)
                    .local_anchor1(Vector::X * half).local_anchor2(-Vector::X * half), true);
            } else if kind == "towed_vessels" {
                world.joints.insert(a, b, RopeJointBuilder::new(1.0).contacts_enabled(false)
                    .local_anchor1(Vector::X * 1.8).local_anchor2(-Vector::X * 1.8), true);
            }
        }
    }
    world
}

fn statistics(values: &[u64]) -> Value {
    let mut sorted = values.to_vec(); sorted.sort_unstable();
    let quantile = |p: f64| sorted[((sorted.len() - 1) as f64 * p).round() as usize] as f64 / 1e6;
    json!({"samples": sorted.len(), "p50_ms": quantile(0.5), "p95_ms": quantile(0.95),
        "p99_ms": quantile(0.99), "max_ms": *sorted.last().unwrap() as f64 / 1e6,
        "mean_ms": values.iter().map(|x| *x as f64).sum::<f64>() / values.len() as f64 / 1e6})
}

fn run_case(kind: &str, count: usize, warmup: usize, ticks: usize) -> Value {
    let mut world = populate(kind, count);
    let initial = world.state();
    let mut native = Vec::with_capacity(ticks);
    let mut controls = Vec::with_capacity(ticks);
    let mut contacts = Vec::with_capacity(ticks);
    let mut active_ccd = Vec::with_capacity(ticks);
    let mut all_finite = true;
    for tick in 0..warmup + ticks {
        let (n, c) = world.step();
        if tick < warmup { continue; }
        native.push(n); controls.push(c);
        contacts.push(world.narrow.contact_pairs().filter(|p| p.has_any_active_contact()).count());
        active_ccd.push(world.moving.iter().filter(|h| world.bodies[**h].is_ccd_active()).count());
        all_finite &= world.moving.iter().all(|h| {
            let b = &world.bodies[*h];
            b.translation().is_finite() && b.linvel().is_finite() && b.angvel().is_finite()
                && b.rotation().is_finite()
        });
    }
    json!({"workload": kind, "dynamic_bodies": count, "total_bodies": world.bodies.len(),
        "colliders": world.colliders.len(), "impulse_joints": world.joints.len(),
        "warmup_steps": warmup, "measured_steps": ticks, "physics_hz": 60,
        "threads": world.pipeline.num_threads(), "all_sampled_states_finite": all_finite,
        "native_pipeline": statistics(&native), "force_submission": statistics(&controls),
        "raw_native_step_ns": native, "raw_force_submission_ns": controls,
        "active_contact_pair_counts": contacts, "active_ccd_body_counts": active_ccd,
        "initial_state": initial, "final_state": world.state(),
        "scope": "native pipeline wall time; excludes Godot wrapper, gameplay scripts and rendering",
        "physical_acceptance": "NOT_AN_ORACLE; original separate collision/conservation gates remain"})
}

fn main() {
    let args: Vec<_> = std::env::args().collect();
    let one = args.get(1).map(|x| x.as_str());
    let count = args.get(2).and_then(|x| x.parse::<usize>().ok());
    let measured = args.get(3).and_then(|x| x.parse::<usize>().ok()).unwrap_or(240);
    assert!(measured > 0);
    let cases = ["sparse_astronauts", "sparse_vessels", "astronaut_pressure_contacts",
        "vessel_pressure_contacts", "docked_vessels", "towed_vessels", "moving_machinery"];
    for kind in cases {
        if one.is_some_and(|requested| requested != kind) { continue; }
        for bodies in [16, 64, 256] {
            if count.is_some_and(|requested| requested != bodies) { continue; }
            println!("ES_NATIVE_WORKLOAD {}", run_case(kind, bodies, 30, measured));
        }
        if count == Some(1024) && kind.starts_with("sparse_") {
            println!("ES_NATIVE_WORKLOAD {}", run_case(kind, 1024, 30, measured));
        }
    }
}
