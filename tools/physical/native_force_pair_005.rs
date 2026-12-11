//! Native planar force-pair precision control; no contact or scripted repair.
use rapier2d::prelude::*;
use serde_json::{json,Value};
fn cross64(a:Vector,b:Vector)->f64 {a.x as f64*b.y as f64-a.y as f64*b.x as f64}
fn scenario(hz:usize,wide_input_cross:bool)->Value {
 let mut pipeline=PhysicsPipeline::new();pipeline.configure_thread_pool(2).unwrap();
 let mut islands=IslandManager::new();let mut broad=BroadPhaseBvh::new();let mut narrow=NarrowPhase::new();let mut bodies=RigidBodySet::new();
 let mut colliders=ColliderSet::new();let mut joints=ImpulseJointSet::new();let mut multi=MultibodyJointSet::new();let mut soft=SoftBodySet::new();let mut ccd=CCDSolver::new();
 let params=IntegrationParameters{dt:1.0/hz as Real,num_solver_iterations:4,num_internal_pgs_iterations:1,num_internal_stabilization_iterations:1,
    normalized_max_linear_velocity:400.0,max_ccd_substeps:0,..Default::default()};
 let mut handles=Vec::new();
 for i in 0..2 {
  let (mass,inertia,p)=if i==0 {(100.0,30.4133333333333,Vector::new(0.0,1.405))}else{(1000.0,1000.0*401.0/12.0,Vector::ZERO)};
  let h=bodies.insert(RigidBodyBuilder::dynamic().translation(p).additional_mass_properties(MassProperties::new(Vector::ZERO,mass,inertia))
    .gravity_scale(0.0).linear_damping(0.0).angular_damping(0.0).can_sleep(false).ccd_enabled(false).build());
  let shape=if i==0 {ColliderBuilder::capsule_y(0.9-0.32,0.32)}else{ColliderBuilder::cuboid(10.0,0.5)};
  let c=shape.density(0.0).friction(0.0).collision_groups(InteractionGroups::new(Group::GROUP_1,Group::NONE,InteractionTestMode::Or)).build();
  colliders.insert_with_parent(c,h,&mut bodies);bodies[h].recompute_mass_properties_from_colliders(&colliders);handles.push(h);
 }
 let force=Vector::new(400.0,-1400.0);let mut trajectory=Vec::new();let mut loaded=Value::Null;let mut flushed=Value::Null;
 let mut predicted_input_H=0.0;let mut max_input_torque_residual=0.0_f64;let mut peak_h=0.0_f64;let mut peak_p=0.0_f64;
 for tick in 0..=2*hz+hz/10 {
  if tick>0 {
   for &h in &handles {bodies[h].reset_forces(false);bodies[h].reset_torques(false);}
   if tick<=2*hz {
    let arm=bodies[handles[0]].center_of_mass()-bodies[handles[1]].center_of_mass();
    let torque=if wide_input_cross {-cross64(arm,force) as Real}else{-(arm.x*force.y-arm.y*force.x)};
    let residual=cross64(arm,force)+torque as f64;predicted_input_H+=residual*params.dt as f64;max_input_torque_residual=max_input_torque_residual.max(residual.abs());
    bodies[handles[0]].add_force(force,false);bodies[handles[1]].add_force(-force,false);bodies[handles[1]].add_torque(torque,false);
   }
   pipeline.step(Vector::ZERO,&params,&mut islands,&mut broad,&mut narrow,&mut bodies,&mut colliders,&mut joints,&mut multi,&mut soft,&mut ccd,&(),&());
  }
  let mut p=[0.0_f64;2];let mut h=0.0;let mut h_effective=0.0;let mut states=Vec::new();let mut energy=0.0;
  for &handle in &handles {
    let b=&bodies[handle];let m=b.mass() as f64;let v=b.linvel();let omega=b.angvel() as f64;let inertia=b.mass_properties().local_mprops.principal_inertia() as f64;
    let orbital=cross64(b.center_of_mass(),v)*m;let spin=inertia*omega;
    p[0]+=m*v.x as f64;p[1]+=m*v.y as f64;h+=orbital+spin;
    h_effective+=orbital+b.mass_properties().effective_angular_inertia() as f64*omega;
    energy+=0.5*m*((v.x as f64).powi(2)+(v.y as f64).powi(2))+0.5*inertia*omega*omega;
    states.push(json!({"pose":b.position(),"com":b.center_of_mass(),"velocity":v,"omega":omega,"mass":m,"inertia":inertia,"orbital_H":orbital,"spin_H":spin}));
  }
  let pn=(p[0]*p[0]+p[1]*p[1]).sqrt();peak_h=peak_h.max(h.abs());peak_p=peak_p.max(pn);
  let state=json!({"tick":tick,"P":p,"P_norm":pn,"H":h,"H_effective":h_effective,"energy":energy,"bodies":states,"predicted_input_H":predicted_input_H});
  if tick==2*hz {loaded=state.clone();}if tick==2*hz+hz/10 {flushed=state.clone();}trajectory.push(state);
 }
 let checks=json!({"loaded_P":loaded["P_norm"].as_f64().unwrap()<0.05,"flushed_P":flushed["P_norm"].as_f64().unwrap()<0.05,
  "loaded_H":loaded["H"].as_f64().unwrap().abs()<0.05,"flushed_H":flushed["H"].as_f64().unwrap().abs()<0.05,
  "finite":peak_h.is_finite()&&peak_p.is_finite(),"no_contacts":narrow.contact_pairs().count()==0});
 let pass=checks.as_object().unwrap().values().all(|x|x.as_bool().unwrap());
 json!({"case":format!("force_{}hz_{}cross",hz,if wide_input_cross {"f64"}else{"native"}),"cohort":"native-planar-force-pair-005-not-historical-Godot",
  "precision_bits":std::mem::size_of::<Real>()*8,"hz":hz,"solver_substeps":4,"loaded":loaded,"flushed":flushed,"force":force,
  "input_torque_cross_uses_f64":wide_input_cross,"maximum_input_torque_rounding_residual":max_input_torque_residual,"predicted_input_H":predicted_input_H,
  "native_cap_m_s":400.0,"requested_force_duration_s":2.0,"requested_actor_delta_velocity_m_s":[8.0,-28.0],
  "H_bound_kg_m2_s":0.05,"P_bound_kg_m_s":0.05,"checks":checks,"pass":pass,"trajectory":trajectory})
}
fn main(){let mut failed=0;for (hz,wide) in [(60,false),(120,false),(240,false),(120,true)] {
 let s=scenario(hz,wide);if !s["pass"].as_bool().unwrap(){failed+=1;}println!("ES_NATIVE_FORCE_PAIR_005 {}",s);
}if failed>0{std::process::exit(1)}}
