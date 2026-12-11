// Additional query-contract population; original native instruments unchanged.
use rapier3d::math::{Pose,Rotation,Vector};
use rapier3d::parry::{query::{QueryDispatcher,DefaultQueryDispatcher,Sweep},shape::Cuboid};
use rapier3d::dynamics::CCDSolver;
use serde_json::json;

fn main() {
    let shape=Cuboid::new(Vector::splat(1.0));
    let dispatcher=DefaultQueryDispatcher;
    let mut rows=Vec::new();
    for axis_index in 0..3 {for reverse in [false,true] {for case_index in 0..9 {
        let axis=[Vector::X,Vector::Y,Vector::Z][axis_index];
        let transverse=[Vector::Y,Vector::Z,Vector::X][axis_index];
        let (name,gap,receding,offset,origin,limit,policy)=match case_index {
            0=>("first_positive_prefix",0.1,false,0.0,Vector::ZERO,1.0,"positive"),
            1=>("initial_arithmetic_uncertainty",0.000001,false,0.0,Vector::ZERO,1.0,"hold"),
            2=>("no_representable_pose_progress",0.1,false,0.0,Vector::ZERO,f32::from_bits(1),"hold"),
            3=>("initial_overlap",-0.01,false,0.0,Vector::ZERO,1.0,"none"),
            4=>("initial_touch",0.0,false,0.0,Vector::ZERO,1.0,"none"),
            5=>("no_future_hit_receding",0.1,true,0.0,Vector::ZERO,1.0,"none"),
            6=>("uninflated_near_miss",0.1,false,2.00025,Vector::ZERO,1.0,"none"),
            7=>("large_origin_uncertainty",0.125,false,0.0,Vector::splat(1_000_000.0),1.0,"hold"),
            _=>("nonfinite_prefix_request",0.1,false,0.0,Vector::ZERO,f32::NAN,"hold"),
        };
        let start1=Pose::from_parts(origin,Rotation::IDENTITY);
        let start2=Pose::from_parts(origin+axis*(2.0+gap)+transverse*offset,Rotation::IDENTITY);
        let travel=axis*if receding {-0.5} else {0.5};
        let end1=Pose::from_parts(start1.translation+travel,start1.rotation);
        let end2=Pose::from_parts(start2.translation-travel,start2.rotation);
        let a=Sweep::from_poses(&start1,&end1,Vector::ZERO);
        let b=Sweep::from_poses(&start2,&end2,Vector::ZERO);
        let (a,b)=if reverse {(b,a)} else {(a,b)};
        let before=CCDSolver::entropy_zero_gap_continuation_counts();
        let (future,prefix)=CCDSolver::entropy_continuation_contract_probe(&shape,&a,&shape,&b,limit,true);
        let after=CCDSolver::entropy_zero_gap_continuation_counts();
        let endpoint_separated=prefix.is_none_or(|t| {
            let p=a.transform_at(t);let q=b.transform_at(t);let inv=p.rotation.inverse();
            let relative=Pose::from_parts(inv*(q.translation-p.translation),inv*q.rotation);
            matches!(dispatcher.intersection_test(&relative,&shape,&shape),Ok(result) if !result.intersecting)
        });
        let expected_policy=match policy {
            "positive"=>prefix.is_some_and(|t| t>0.0&&t<1.0),
            "hold"=>prefix==Some(0.0),
            _=>prefix.is_none(),
        };
        let checks=json!({"actual_future_hit_admission":future.is_some()==(policy!="none"),
            "conservative_prefix_policy":expected_policy,"returned_pose_separated":endpoint_separated,
            "prefix_query_bound_unchanged":after[2]-before[2]<=96});
        rows.push(json!({"case":name,"axis":axis_index,"reversed":reverse,
            "future_hit":future,"prefix":prefix,"expected_policy":policy,
            "prefix_queries":after[2]-before[2],"checks":checks}));
    }}}
    let failures=rows.iter().map(|r|r["checks"].as_object().unwrap().values().filter(|v|!v.as_bool().unwrap()).count()).sum::<usize>();
    println!("ES_NATIVE_CONTINUATION_CONTRACT005 {}",json!({"scenarios":rows.len(),"checks":rows.len()*4,"failures":failures,"rows":rows}));
    if failures>0 {std::process::exit(1);}
}
