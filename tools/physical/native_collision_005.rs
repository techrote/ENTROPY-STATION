//! Geometry and discovery oracles for isolated ES-PHYSICAL-005 native candidates.
//! This is a diagnostic executable, not a Godot addon or an accepted backend.
use rapier3d::prelude::*;
use rapier3d::parry;
use serde_json::{json, Value};
use std::time::Instant;

mod index {
    use super::parry;
    use parry::bounding_volume::{Aabb, BoundingVolume};
    use parry::partitioning::Bvh;
    type ColliderHandle = usize;
    include!("swept_bounds_index.rs.inc");
}

struct Oracle {
    checks: Vec<Value>,
}
impl Oracle {
    fn check(&mut self, name: impl Into<String>, pass: bool, observed: Value) {
        self.checks.push(json!({"name":name.into(),"pass":pass,"observed":observed}));
    }
}

fn manifold_oracle(oracle: &mut Oracle) {
    use parry::query::{ContactManifold, details::contact_manifold_capsule_capsule};
    use parry::shape::Capsule;
    let mut manifold = ContactManifold::<(), u32>::new();
    let capsule = Capsule::new(-Vector::Y * 0.58, Vector::Y * 0.58, 0.32);
    let cases = [
        ("parallel", Pose::translation(0.64, 0.0, 0.0), capsule, 2),
        ("antiparallel", Pose::from_parts(Vector::new(0.64, 0.0, 0.0), Rotation::from_rotation_z(std::f32::consts::PI)), capsule, 2),
        ("partial_interval", Pose::translation(0.64, 0.7, 0.0), capsule, 2),
        ("endpoint_only", Pose::translation(0.64, 1.16, 0.0), capsule, 1),
        ("near_parallel_outside", Pose::from_parts(Vector::new(0.64, 0.0, 0.0), Rotation::from_rotation_z(0.001)), capsule, 1),
        ("skew", Pose::from_parts(Vector::new(0.64, 0.0, 0.0), Rotation::from_rotation_x(0.4)), capsule, 1),
        ("zero_segment", Pose::translation(0.64, 0.0, 0.0), Capsule::new(Vector::ZERO, Vector::ZERO, 0.32), 1),
        ("short_segment", Pose::translation(0.64, 0.0, 0.0), Capsule::new(-Vector::Y * 0.001, Vector::Y * 0.001, 0.32), 2),
        ("unequal_radius_length", Pose::translation(0.45, 0.25, 0.0), Capsule::new(-Vector::Y * 0.2, Vector::Y * 0.2, 0.13), 2),
        ("outside_prediction", Pose::translation(0.661, 0.0, 0.0), capsule, 0),
        ("tight_positive_separation", Pose::translation(0.64025, 0.0, 0.0), capsule, 2),
    ];
    for (name, position, other, expected) in cases {
        contact_manifold_capsule_capsule(&position, &capsule, &other, 0.02, &mut manifold);
        oracle.check(format!("manifold_count_{name}"), manifold.points.len() == expected,
            json!({"count":manifold.points.len(),"expected":expected}));
        oracle.check(format!("finite_geometry_{name}"), manifold.points.iter().all(|p|
            p.local_p1.is_finite() && p.local_p2.is_finite() && p.dist.is_finite()), json!(null));
        // The stored signed distance must agree with the two actual surface points.
        oracle.check(format!("surface_witness_{name}"), manifold.points.iter().all(|p|
            (((position * p.local_p2) - p.local_p1).dot(manifold.local_n1) - p.dist).abs() < 2.0e-6), json!(null));
    }
    // Rotate both local capsule axes and the separation together: world-axis
    // assumptions must not manufacture a missing or extra contact.
    for i in 0..48 {
        let rotation = Rotation::from_euler(parry::glamx::EulerRot::XYZ,
            i as Real * 0.113, i as Real * -0.271, i as Real * 0.317);
        let axis = rotation * Vector::Y;
        let normal = rotation * Vector::X;
        let a = Capsule::new(-axis * 0.58, axis * 0.58, 0.32);
        let b = if i % 2 == 0 { a } else { Capsule::new(axis * 0.58, -axis * 0.58, 0.32) };
        let pose = Pose::from_translation(normal * 0.639);
        contact_manifold_capsule_capsule(&pose, &a, &b, 0.02, &mut manifold);
        oracle.check(format!("rotated_line_{i}"), manifold.points.len() == 2
            && manifold.points.iter().all(|p| (p.dist + 0.001).abs() < 2.0e-6),
            json!({"count":manifold.points.len(),"distances":manifold.points.iter().map(|p|p.dist).collect::<Vec<_>>()}));
        let mut reverse = ContactManifold::<(), u32>::new();
        contact_manifold_capsule_capsule(&pose.inverse(), &b, &a, 0.02, &mut reverse);
        oracle.check(format!("swapped_line_{i}"), reverse.points.len() == manifold.points.len()
            && reverse.points.iter().all(|p| (p.dist + 0.001).abs() < 2.0e-6), json!(null));
    }
    let pose = Pose::translation(0.64, 0.0, 0.0);
    contact_manifold_capsule_capsule(&pose, &capsule, &capsule, 0.02, &mut manifold);
    if manifold.points.len() == 2 {
        manifold.points[0].data = 17;
        manifold.points[1].data = 43;
    }
    contact_manifold_capsule_capsule(&pose, &capsule, &capsule, 0.02, &mut manifold);
    oracle.check("persistent_two_endpoint_data", manifold.points.len() == 2
        && manifold.points[0].data == 17 && manifold.points[1].data == 43, json!(null));
    let skew = Pose::from_parts(Vector::new(0.64, 0.0, 0.0), Rotation::from_rotation_x(0.4));
    contact_manifold_capsule_capsule(&skew, &capsule, &capsule, 0.02, &mut manifold);
    oracle.check("line_to_point_retires_unmatched_impulse", manifold.points.len() == 1
        && manifold.points[0].data == 0, json!(null));
    contact_manifold_capsule_capsule(&Pose::translation(4.0, 0.0, 0.0), &capsule, &capsule, 0.02, &mut manifold);
    oracle.check("retired_contact_has_no_stale_point", manifold.points.is_empty(), json!(null));
}

fn random_u32(state: &mut u64) -> u32 {
    *state = state.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
    (*state >> 32) as u32
}
fn random_real(state: &mut u64) -> Real { random_u32(state) as Real / u32::MAX as Real }

fn discovery_oracle(oracle: &mut Oracle) -> Vec<Value> {
    use parry::bounding_volume::{Aabb, BoundingVolume};
    let mut performance = Vec::new();
    for layout in ["sparse", "dense", "opposing_sweeps"] {
        for count in [0, 1, 2, 32, 128, 512, 2048] {
            let mut seed = 0x50cd05_u64;
            let mut entries = Vec::new();
            let mut motions = Vec::new();
            for i in 0..count {
                let extent = if layout == "dense" { 1.0 } else { (count as Real).cbrt() * 3.0 + 1.0 };
                let position = Vector::new(random_real(&mut seed), random_real(&mut seed), random_real(&mut seed)) * extent;
                let travel = if layout == "opposing_sweeps" {
                    Vector::X * if i % 2 == 0 { extent } else { -extent }
                } else { Vector::new(random_real(&mut seed)-0.5, random_real(&mut seed)-0.5, random_real(&mut seed)-0.5) * 0.2 };
                let radius = 0.05 + random_real(&mut seed) * 0.2;
                let aabb = Aabb::from_half_extents(position, Vector::splat(radius))
                    .merged(&Aabb::from_half_extents(position+travel,Vector::splat(radius)));
                entries.push((i,aabb));
                motions.push((position,travel,radius));
            }
            let build_start = Instant::now();
            let tree = index::EntropySweptBoundsIndex::from_entries(entries.clone());
            let build_ns = build_start.elapsed().as_nanos();
            let query_start = Instant::now();
            let queries: Vec<_> = entries.iter().map(|(_,aabb)| tree.query(*aabb)).collect();
            let query_ns = query_start.elapsed().as_nanos();
            let mut ordered_equal = true;
            let mut missed_physical_hits = 0;
            let mut candidate_pairs = 0;
            let mut physical_hits = 0;
            let oracle_start = Instant::now();
            for (i,(_,aabb)) in entries.iter().enumerate() {
                let exhaustive: Vec<_> = entries.iter().filter(|(_,other)| other.intersects(aabb)).map(|(id,_)|*id).collect();
                ordered_equal &= exhaustive == queries[i];
                for j in i+1..count {
                    let (p1,v1,r1) = motions[i]; let (p2,v2,r2) = motions[j];
                    let relative_position=p2-p1; let relative_travel=v2-v1;
                    let norm_sq=relative_travel.length_squared();
                    let time=if norm_sq>0.0 { (-relative_position.dot(relative_travel)/norm_sq).clamp(0.0,1.0) } else {0.0};
                    let hit=(relative_position+relative_travel*time).length_squared() <= (r1+r2)*(r1+r2);
                    let admitted=queries[i].binary_search(&j).is_ok();
                    if admitted { candidate_pairs+=1; }
                    if hit { physical_hits+=1; if !admitted {missed_physical_hits+=1;} }
                }
            }
            let exhaustive_ns=oracle_start.elapsed().as_nanos();
            oracle.check(format!("bvh_exhaustive_{layout}_{count}"),ordered_equal,json!({"bodies":count}));
            oracle.check(format!("bvh_no_missed_physical_hit_{layout}_{count}"),missed_physical_hits==0,json!({"missed":missed_physical_hits}));
            performance.push(json!({"layout":layout,"colliders":count,"build_ns":build_ns,"query_ns":query_ns,
                "exhaustive_geometry_oracle_ns":exhaustive_ns,"all_unordered_pairs":count*(count.saturating_sub(1))/2,
                "candidate_pairs":candidate_pairs,"physical_ball_hits":physical_hits,
                "aabb_false_positive_pairs":candidate_pairs-physical_hits,
                "scope":"same native BVH core; AABB candidate oracle plus exact translational balls; no solver/render timing"}));
        }
    }
    performance
}

fn main() {
    let mut oracle=Oracle{checks:Vec::new()};
    manifold_oracle(&mut oracle);
    let discovery=discovery_oracle(&mut oracle);
    let failures=oracle.checks.iter().filter(|row|row["pass"]==false).count();
    println!("ES_NATIVE_COLLISION005 {}",json!({"schema_version":1,"checks":oracle.checks.len(),"failures":failures,
        "rows":oracle.checks,"discovery":discovery,"disposition":"EXPERIMENTAL_HOLD"}));
    if failures>0 {std::process::exit(1);}
}
