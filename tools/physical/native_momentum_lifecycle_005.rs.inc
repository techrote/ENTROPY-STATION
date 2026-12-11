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
