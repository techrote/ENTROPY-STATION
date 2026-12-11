//! Additional geometry contracts for speculative capsule support.
//! The original 191-check instrument remains a separate unchanged executable.
use rapier3d::prelude::*;
use rapier3d::parry;
use parry::query::{ContactManifold, details::contact_manifold_capsule_capsule};
use parry::shape::Capsule;
use serde_json::{json, Value};

fn surface_error(p: Vector, capsule: Capsule) -> f64 {
    let a = capsule.segment.a;
    let d = capsule.segment.b - a;
    let cv = |v: Vector| [v.x as f64, v.y as f64, v.z as f64];
    let a = cv(a); let d = cv(d); let p = cv(p);
    let n: f64 = d.iter().map(|v|v*v).sum();
    let t = if n > 0.0 { ((0..3).map(|i|(p[i]-a[i])*d[i]).sum::<f64>()/n).clamp(0.0,1.0) } else {0.0};
    let distance = (0..3).map(|i|(p[i]-a[i]-t*d[i]).powi(2)).sum::<f64>().sqrt();
    (distance-capsule.radius as f64).abs()
}

fn geometry_valid(pose: Pose, a: Capsule, b: Capsule, m: &ContactManifold<(),u32>, scale: f64) -> bool {
    m.points.iter().all(|p| {
        p.dist >= 0.0 && p.dist <= 0.02 * scale as Real
            && p.local_p1.is_finite() && p.local_p2.is_finite()
            && surface_error(p.local_p1,a) <= 2.0e-6*scale
            && surface_error(p.local_p2,b) <= 2.0e-6*scale
            && (((pose*p.local_p2)-p.local_p1).dot(m.local_n1)-p.dist).abs() <= 2.0e-6*scale as Real
    })
}

fn main() {
    let mut rows: Vec<Value> = Vec::new();
    let mut check = |name: String, pass: bool, observed: Value| rows.push(json!({"name":name,"pass":pass,"observed":observed}));
    for scale in [0.01_f32, 1.0, 10.0] {
        for angle in [-0.001_f32, 0.001] {
            for reverse_endpoints in [false,true] {
                for common in 0..12 {
                    let rot = Rotation::from_euler(parry::glamx::EulerRot::XYZ,
                        common as Real*0.13,common as Real*-0.23,common as Real*0.31);
                    let axis=rot*Vector::Y;
                    let mut a=Capsule::new(-axis*(0.58*scale),axis*(0.58*scale),0.32*scale);
                    if reverse_endpoints { core::mem::swap(&mut a.segment.a,&mut a.segment.b); }
                    let b=a;
                    let relative = rot*Rotation::from_rotation_z(angle)*rot.inverse();
                    let pose=Pose::from_parts(rot*(Vector::X*((0.641+0.58*angle.abs())*scale)),relative);
                    let mut m=ContactManifold::<(),u32>::new();
                    contact_manifold_capsule_capsule(&pose,&a,&b,0.02*scale,&mut m);
                    let label=format!("s{scale}_a{angle}_r{reverse_endpoints}_frame{common}");
                    check(label.clone()+"_two_true_surface_contacts",m.points.len()==2&&geometry_valid(pose,a,b,&m,scale as f64),
                        json!({"count":m.points.len(),"distances":m.points.iter().map(|p|p.dist).collect::<Vec<_>>()}));
                    let mut reverse=ContactManifold::<(),u32>::new();
                    let inverse=pose.inverse();
                    contact_manifold_capsule_capsule(&inverse,&b,&a,0.02*scale,&mut reverse);
                    let mut left=m.points.iter().map(|p|p.dist).collect::<Vec<_>>(); left.sort_by(Real::total_cmp);
                    let mut right=reverse.points.iter().map(|p|p.dist).collect::<Vec<_>>(); right.sort_by(Real::total_cmp);
                    let witnesses_equal = m.points.iter().all(|p| reverse.points.iter().any(|r|
                        (p.local_p1-r.local_p2).length()<=2.0e-6*scale
                            && ((pose*p.local_p2)-(pose*r.local_p1)).length()<=2.0e-6*scale));
                    let normals_reversed = (m.local_n1+pose.rotation*reverse.local_n1).length()<=2.0e-6;
                    check(label+"_swapped_pair",reverse.points.len()==2&&geometry_valid(inverse,b,a,&reverse,scale as f64)
                        && left.iter().zip(right.iter()).all(|(a,b)|(a-b).abs()<=2.0e-6*scale)
                        && witnesses_equal && normals_reversed,
                        json!({"distances":right,"unordered_world_witnesses_equal":witnesses_equal,"normals_reversed":normals_reversed}));
                }
            }
        }
    }
    let a=Capsule::new(-Vector::Y*0.58,Vector::Y*0.58,0.32);
    let mut m=ContactManifold::<(),u32>::new();
    let near=Rotation::from_rotation_z(0.001);
    for (name,x,y,rotation,expected) in [
        ("one_endpoint_enters_prediction",0.66048,0.0,near,1usize),
        ("second_endpoint_enters_prediction",0.65848,0.0,near,2),
        ("genuine_endpoint_only",0.64,1.16,Rotation::IDENTITY,1),
        ("grazing_no_axis_interval",0.64,1.16025,near,1),
        ("actual_initial_penetration",0.64,0.0,near,1),
        ("skew_does_not_gain_line_support",0.641,0.0,Rotation::from_rotation_x(0.4),1),
        ("outside_prediction",0.68,0.0,near,0),
    ] {
        let pose=Pose::from_parts(Vector::new(x,y,0.0),rotation);
        contact_manifold_capsule_capsule(&pose,&a,&a,0.02,&mut m);
        check(name.to_string(),m.points.len()==expected,json!({"expected":expected,"count":m.points.len()}));
    }
    let pose=Pose::from_parts(Vector::new(0.64158,0.0,0.0),near);
    contact_manifold_capsule_capsule(&pose,&a,&a,0.02,&mut m);
    if m.points.len()==2 {m.points[0].data=17;m.points[1].data=43;}
    contact_manifold_capsule_capsule(&pose,&a,&a,0.02,&mut m);
    check("two_endpoint_warm_starts_preserved".into(),m.points.len()==2&&m.points[0].data==17&&m.points[1].data==43,json!(null));
    contact_manifold_capsule_capsule(&Pose::from_parts(Vector::new(0.64,0.0,0.0),near),&a,&a,0.02,&mut m);
    check("two_to_one_retires_unmatched_support".into(),m.points.len()==1&&m.points[0].data==0,json!(null));
    contact_manifold_capsule_capsule(&Pose::translation(2.0,0.0,0.0),&a,&a,0.02,&mut m);
    check("empty_retires_all_support".into(),m.points.is_empty(),json!(null));
    let failures=rows.iter().filter(|r|!r["pass"].as_bool().unwrap()).count();
    println!("ES_NATIVE_CAPSULE_SUPPORT005 {}",json!({"checks":rows.len(),"failures":failures,"rows":rows}));
    if failures>0 {std::process::exit(1);}
}
