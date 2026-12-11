//! Compiles the exact CCD swept-index core against Parry2D, independently of 3D.
use parry2d as parry;
use parry::bounding_volume::{Aabb, BoundingVolume};
use parry::math::{Real, Vector};
use serde_json::json;
use std::time::Instant;

mod index {
    use super::parry;
    use parry::bounding_volume::{Aabb, BoundingVolume};
    use parry::partitioning::Bvh;
    type ColliderHandle=usize;
    include!("swept_bounds_index.rs.inc");
}

fn next(state:&mut u64)->Real {
    *state=state.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
    (*state>>32) as u32 as Real/u32::MAX as Real
}

fn main() {
    let mut rows=Vec::new();let mut failures=0;
    for layout in ["sparse","dense","opposing_sweeps"] {
        for count in [0usize,1,2,32,128,512,2048] {
            let mut seed=0x50cd05;let mut entries=Vec::new();let mut motions=Vec::new();
            for i in 0..count {
                let extent=if layout=="dense"{1.0}else{(count as Real).sqrt()*3.0+1.0};
                let position=Vector::new(next(&mut seed),next(&mut seed))*extent;
                let travel=if layout=="opposing_sweeps"{Vector::X*if i%2==0{extent}else{-extent}}
                    else{Vector::new(next(&mut seed)-0.5,next(&mut seed)-0.5)*0.2};
                let radius=0.05+next(&mut seed)*0.2;
                let bounds=Aabb::from_half_extents(position,Vector::splat(radius))
                    .merged(&Aabb::from_half_extents(position+travel,Vector::splat(radius)));
                // Deliberately different from iteration order, like recycled
                // generational handles. Queries must preserve entry order.
                let handle=((i%7)<<32)+(count-i+10000);
                entries.push((handle,bounds));motions.push((position,travel,radius));
            }
            let start=Instant::now();let tree=index::EntropySweptBoundsIndex::from_entries(entries.clone());
            let build_ns=start.elapsed().as_nanos();let start=Instant::now();
            let queries:Vec<_>=entries.iter().map(|(_,bounds)|tree.query(*bounds)).collect();
            let query_ns=start.elapsed().as_nanos();let start=Instant::now();
            let exhaustive:Vec<Vec<usize>>=entries.iter().map(|(_,bounds)|entries.iter()
                .filter(|(_,other)|bounds.intersects(other)).map(|(h,_)|*h).collect()).collect();
            let exhaustive_ns=start.elapsed().as_nanos();let equal=queries==exhaustive;
            let mut missed=0;let mut candidates=0;let mut physical=0;
            for i in 0..count {for j in i+1..count {
                let (p1,v1,r1)=motions[i];let (p2,v2,r2)=motions[j];let p=p2-p1;let v=v2-v1;
                let t=if v.length_squared()>0.0{(-p.dot(v)/v.length_squared()).clamp(0.0,1.0)}else{0.0};
                let hit=(p+v*t).length_squared()<=(r1+r2)*(r1+r2);
                let admitted=queries[i].contains(&entries[j].0);
                if admitted{candidates+=1;}if hit{physical+=1;if !admitted{missed+=1;}}
            }}
            let pass=equal&&missed==0;if !pass{failures+=1;}
            rows.push(json!({"layout":layout,"colliders":count,"ordered_oracle_match":equal,
                "missed_physical_ball_hits":missed,"candidate_pairs":candidates,"physical_ball_hits":physical,
                "false_positive_pairs":candidates-physical,"build_ns":build_ns,"query_ns":query_ns,
                "exhaustive_bounds_queries_ns":exhaustive_ns,"pass":pass}));
        }
    }
    println!("ES_NATIVE_INDEX2D005 {}",json!({"checks":rows.len()*2,"failed_scenarios":failures,"rows":rows,
        "scope":"exact native index core; ordered exhaustive AABBs and independent relative translating circle oracle",
        "disposition":"EXPERIMENTAL_HOLD"}));
    if failures>0{std::process::exit(1);}
}
