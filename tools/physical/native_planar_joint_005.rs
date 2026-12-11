//! Separate ES005 planar joint control, not the historical Godot support test.
use rapier2d::prelude::*;
use serde_json::{json,Value};
fn cross(a:Vector,b:Vector)->f64 {(a.x as f64)*(b.y as f64)-(a.y as f64)*(b.x as f64)}
fn scenario(name:&str,count:usize,steps:usize,rope:bool)->Value {
 let mut pipeline=PhysicsPipeline::new();pipeline.configure_thread_pool(2).unwrap();
 let mut islands=IslandManager::new();let mut broad=BroadPhaseBvh::new();let mut narrow=NarrowPhase::new();
 let mut bodies=RigidBodySet::new();let mut colliders=ColliderSet::new();let mut joints=ImpulseJointSet::new();
 let mut multi=MultibodyJointSet::new();let mut soft=SoftBodySet::new();let mut ccd=CCDSolver::new();
 let params=IntegrationParameters{dt:1.0/60.0,num_solver_iterations:4,num_internal_pgs_iterations:1,
   num_internal_stabilization_iterations:1,max_ccd_substeps:0,warmstart_joints:true,..Default::default()};
 let mass=100.0;let inertia=mass*(1.0+0.25)/12.0;let omega=0.3;
 let mut handles=Vec::new();let mut positions=Vec::new();
 for i in 0..count {
   let (x,y)=if count==2 {(i as Real*4.0-2.0,0.0)} else {let row=i/16;let col=if row%2==0 {i%16}else{15-i%16};(col as Real*2.0-15.0,row as Real*2.0-15.0)};
   let p=Vector::new(x,y);let v=if rope {Vector::new(if i==0 {-1.0}else{1.0},0.0)} else {Vector::new(-omega*y,omega*x)};
   let handle=bodies.insert(RigidBodyBuilder::dynamic().translation(p).linvel(v).angvel(omega)
     .additional_mass_properties(MassProperties::new(Vector::ZERO,mass,inertia))
     .gravity_scale(0.0).linear_damping(0.0).angular_damping(0.0).can_sleep(false).ccd_enabled(false).build());
   let collider=ColliderBuilder::cuboid(0.5,0.25).density(0.0).collision_groups(InteractionGroups::new(
       Group::GROUP_1,Group::NONE,InteractionTestMode::Or)).build();
   colliders.insert_with_parent(collider,handle,&mut bodies);bodies[handle].recompute_mass_properties_from_colliders(&colliders);
   handles.push(handle);positions.push(p);
 }
 for i in 1..count {
   let half=(positions[i]-positions[i-1])*0.5;
   if rope {joints.insert(handles[i-1],handles[i],RopeJointBuilder::new(4.0).local_anchor1(Vector::new(0.0,1.0)).local_anchor2(Vector::new(0.0,1.0)).contacts_enabled(false),true);}
   else {joints.insert(handles[i-1],handles[i],FixedJointBuilder::new().local_anchor1(half).local_anchor2(-half).contacts_enabled(false),true);}
 }
 let mut initial_p=[0.0_f64;2];let mut initial_h=0.0;let mut initial_e=0.0;let mut peak_h=0.0_f64;let mut peak_p=0.0_f64;let mut peak_e=0.0_f64;
 let mut final_h=0.0;let mut final_p=0.0;let mut finite=true;let mut trajectory=Vec::new();
 for tick in 0..=steps {
  if tick>0 {pipeline.step(Vector::ZERO,&params,&mut islands,&mut broad,&mut narrow,&mut bodies,&mut colliders,&mut joints,&mut multi,&mut soft,&mut ccd,&(),&());}
  let mut p=[0.0_f64;2];let mut h=0.0;let mut e=0.0;let mut states=Vec::new();
  for &handle in &handles {
   let b=&bodies[handle];let m=b.mass() as f64;let v=b.linvel();let w=b.angvel() as f64;let i=b.mass_properties().local_mprops.principal_inertia() as f64;
   p[0]+=m*v.x as f64;p[1]+=m*v.y as f64;h+=cross(b.center_of_mass(),v)*m+i*w;
   e+=0.5*m*((v.x as f64).powi(2)+(v.y as f64).powi(2))+0.5*i*w*w;
   finite&=b.position().is_finite()&&v.is_finite()&&w.is_finite();
   states.push(json!({"pose":b.position(),"linear_velocity":v,"omega":w,"mass":m,"inertia":i}));
  }
  if tick==0 {initial_p=p;initial_h=h;initial_e=e;}
  final_p=((p[0]-initial_p[0]).powi(2)+(p[1]-initial_p[1]).powi(2)).sqrt();final_h=(h-initial_h).abs();
  peak_p=peak_p.max(final_p);peak_h=peak_h.max(final_h);peak_e=peak_e.max(e);
  trajectory.push(json!({"tick":tick,"P":p,"H":h,"energy":e,"bodies":states}));
 }
 let checks=json!({"finite":finite,"linear_ledger":final_p<0.001,"angular_ledger":final_h<0.001,
    "no_energy_creation":peak_e<=initial_e*1.01+0.0001,"complete_joints":joints.len()==count-1});
 let pass=checks.as_object().unwrap().values().all(|x|x.as_bool().unwrap());
 json!({"case":name,"cohort":"native-planar-joints-005-not-historical","precision":std::mem::size_of::<Real>()*8,
    "body_count":count,"joint_count":joints.len(),"steps":steps,"hz":60,"checks":checks,"pass":pass,
    "angular_bound_kg_m2_s":0.001,"linear_bound_kg_m_s":0.001,"final_H_error":final_h,"peak_H_error":peak_h,
    "final_P_error":final_p,"peak_P_error":peak_p,"peak_energy_ratio":peak_e/initial_e,"trajectory":trajectory})
}
fn main(){let mut failed=0;for(name,count,steps,rope)in[("fixed_pair",2,120,false),("fixed_pair_long",2,600,false),
("offcentre_rope",2,120,true),("fixed_chain_256",256,120,false)]{let s=scenario(name,count,steps,rope);if !s["pass"].as_bool().unwrap(){failed+=1;}println!("ES_NATIVE_PLANAR_JOINT_005 {}",s);}if failed>0{std::process::exit(1)}}
