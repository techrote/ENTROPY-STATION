// Appended to the exact historical oracle after renaming only its entry point.
// This is a separately hashed extended cohort, never the historical 120 checks.

#[derive(Clone, Copy)]
struct CausalCase {
    name: &'static str,
    hz: usize,
    steps: usize,
    spin_scale: f64,
    pair: bool,
    contact: bool,
    coulomb: bool,
    friction: f64,
    restitution: f64,
    shifted_frame: bool,
    torque: bool,
    damping: f64,
    joint: u8,
    allow_fast: bool,
    rotation_lock: bool,
}

fn causal_scenario(case: CausalCase) -> Value {
    let profile = Profile {name:"cutter",capsule:false,mass:1900.0,radius:1.2,height:1.6,depth:8.4,speed:5.0};
    let mut world = World::new(case.hz);
    if case.coulomb {world.params.friction_model = FrictionModel::Coulomb;}
    let separation = if case.joint > 0 {6.0} else {3.2};
    let (a,ca) = world.insert(profile, -separation * 0.5, case.contact);
    let mut handles = vec![a];
    let mut collider_handles = vec![ca];
    if case.pair {
        let (b,cb) = world.insert(profile, separation * 0.5, case.contact);
        handles.push(b);collider_handles.push(cb);
    }
    for (index,&handle) in handles.iter().enumerate() {
        let body = &mut world.bodies[handle];
        body.set_allow_fast_rotation(case.allow_fast);
        body.set_angular_damping(case.damping as Real);
        if case.shifted_frame {
            let local_frame = Rotation::from_rotation_z(0.4) * Rotation::from_rotation_y(0.6);
            body.set_additional_mass_properties(MassProperties::with_principal_inertia_frame(
                Vector::new(0.7,-0.2,0.3),profile.mass as Real,profile.inertia(),local_frame),true);
            body.recompute_mass_properties_from_colliders(&world.colliders);
            body.set_rotation(Rotation::from_rotation_x(0.3) * Rotation::from_rotation_z(0.5),true);
        }
        if case.contact {
            let sign = if index == 0 {1.0} else {-1.0};
            let mut p = body.translation();p.y = sign*0.25;body.set_translation(p,true);
            body.set_rotation(Rotation::from_rotation_z(sign*0.1),true);
        }
        if case.rotation_lock {body.set_locked_axes(LockedAxes::ROTATION_LOCKED_Z,true);}
        let collider = &mut world.colliders[collider_handles[index]];
        collider.set_friction(case.friction as Real);
        collider.set_restitution(case.restitution as Real);
    }
    world.step();world.step();
    if case.joint == 1 {
        world.impulses.insert(handles[0],handles[1],FixedJointBuilder::new()
            .local_anchor1(Vector::new(3.0,0.0,0.0))
            .local_anchor2(Vector::new(-3.0,0.0,0.0)).contacts_enabled(false),true);
    }
    if case.joint == 2 {
        world.impulses.insert(handles[0],handles[1],RopeJointBuilder::new(6.0)
            .local_anchor1(Vector::new(0.0,1.0,0.0))
            .local_anchor2(Vector::new(0.0,1.0,0.0)).contacts_enabled(false),true);
    }
    let spin_axis = if case.name.starts_with("free_intermediate_axis") {
        Vector::new(0.001,1.0,0.001)
    } else {Vector::new(0.31,0.53,0.71)};
    let requested_spin = spin_axis * case.spin_scale as Real;
    let torque = if case.torque {Vector::new(130.0,-70.0,25.0)} else {Vector::ZERO};
    for (index,&handle) in handles.iter().enumerate() {
        let sign = if index == 0 {1.0} else {-1.0};
        let body = &mut world.bodies[handle];
        if case.contact {
            body.set_linvel(Vector::new(sign*profile.speed as Real,0.0,0.0),true);
            body.set_angvel(requested_spin*sign,true);
        } else if case.joint == 1 {
            let omega = if case.name == "fixed_dock_nonprincipal" {
                Vector::new(0.3,0.5,0.7)
            } else {Vector::new(0.0,0.0,0.5)};
            body.set_linvel(omega.cross(body.center_of_mass()),true);
            body.set_angvel(omega,true);
        } else if case.joint == 2 {
            body.set_linvel(Vector::new(-sign,sign*0.3,0.0),true);
            body.set_angvel(Vector::new(0.0,0.0,sign*0.1),true);
        } else {
            body.set_angvel(requested_spin*sign,true);
        }
        if case.torque {body.add_torque(torque,true);}
    }
    let dt = world.params.dt as f64;
    let damping_factor = 1.0 / (1.0 + dt * case.damping);
    let mut initial_p = [0.0;3];let mut initial_h=[0.0;3];let mut initial_effective=[0.0;3];
    let mut expected_h=[0.0;3];let mut initial_energy=0.0;
    let mut peak_h=0.0_f64;let mut peak_effective=0.0_f64;let mut peak_p=0.0_f64;
    let mut peak_energy=0.0_f64;let mut peak_omega=0.0_f64;let mut all_finite=true;
    let mut contact_steps=0;let mut maximum_impulse=0.0_f64;
    let mut final_h_error=0.0;let mut final_effective_error=0.0;let mut final_p_error=0.0;
    let mut final_energy=0.0;
    let mut trajectory=Vec::new();
    for tick in 0..=case.steps {
        if tick > 0 {
            world.step();
            // Independent discrete external-torque/damping ledger. No measured
            // future state is fitted or used to reset this expected momentum.
            expected_h = scale(add(expected_h,scale(v64(torque),dt*handles.len() as f64)),damping_factor);
        }
        let mut p=[0.0;3];let mut h=[0.0;3];let mut effective=[0.0;3];let mut energy=0.0;
        let mut body_records=Vec::new();
        for &handle in &handles {
            let sample=body_sample(&world.bodies[handle]);
            p=add(p,sample.p);h=add(h,sample.h_physical);effective=add(effective,sample.h_effective);energy+=sample.energy;
            all_finite &= sample.finite;
            peak_omega=peak_omega.max(world.bodies[handle].angvel().length() as f64);
            body_records.push(json!({
                "pose":world.bodies[handle].position(),"mass_kg":world.bodies[handle].mass(),
                "v_m_s":v64(world.bodies[handle].linvel()),"omega_rad_s":v64(world.bodies[handle].angvel()),
                "com_world_m":v64(world.bodies[handle].center_of_mass()),
                "principal_inertia_kg_m2":sample.record["principal_inertia_kg_m2"],
                "principal_frame_world_basis_columns":sample.record["principal_frame_world_basis_columns"],
                "spin_physical_kg_m2_s":sample.record["spin_angular_momentum_physical_f64_kg_m2_s"],
                "spin_effective_kg_m2_s":sample.record["spin_angular_momentum_native_effective_kg_m2_s"],
                "native_pose_com_disagreement_m":sample.record["native_pose_com_disagreement_m"]}));
        }
        if tick==0 {initial_p=p;initial_h=h;initial_effective=effective;expected_h=h;initial_energy=energy;}
        let expected_effective=add(initial_effective,sub(expected_h,initial_h));
        final_h_error=norm(sub(h,expected_h));final_effective_error=norm(sub(effective,expected_effective));
        final_p_error=norm(sub(p,initial_p));final_energy=energy;
        peak_h=peak_h.max(final_h_error);peak_effective=peak_effective.max(final_effective_error);
        peak_p=peak_p.max(final_p_error);peak_energy=peak_energy.max(energy);
        let mut active=false;let mut contact_impulse=[0.0;3];let mut contact_magnitude=0.0;
        if handles.len()==2 {
            if let Some(pair)=world.narrow.contact_pair(collider_handles[0],collider_handles[1]) {
                active=pair.has_any_active_contact();contact_impulse=v64(pair.total_impulse());
                contact_magnitude=pair.total_impulse_magnitude() as f64;
                if active {contact_steps+=1;}maximum_impulse=maximum_impulse.max(contact_magnitude);
            }
        }
        trajectory.push(json!({"tick":tick,"time_s":tick as f64*dt,"P":p,"H_physical":h,"H_effective":effective,
            "expected_H_external_ledger":expected_h,"energy_j":energy,"bodies":body_records,
            "contact_active":active,"cached_contact_impulse_ns":contact_impulse,"cached_contact_impulse_magnitude_ns":contact_magnitude}));
    }
    let energy_bound=initial_energy*1.01+0.0001;
    // A rotational lock introduces an external torque. Its conservation values
    // remain reported but are not represented as a closed-pair admission gate.
    let closed_angular=!case.rotation_lock;
    let mut checks=json!({"finite":all_finite,"linear_momentum":final_p_error<0.001,
        "physical_angular_ledger":final_h_error<0.001,
        "effective_angular_ledger":final_effective_error<0.001,
        "peak_no_energy_creation_without_external_work":peak_energy<=energy_bound,
        "contact_scope":if case.contact {contact_steps>0} else {contact_steps==0}});
    if !closed_angular {
        checks.as_object_mut().unwrap().remove("physical_angular_ledger");
        checks.as_object_mut().unwrap().remove("effective_angular_ledger");
    }
    if case.torque {checks.as_object_mut().unwrap().remove("peak_no_energy_creation_without_external_work");}
    let passed=checks.as_object().unwrap().values().all(|x|x.as_bool().unwrap());
    json!({"case":case.name,"cohort":"extended-005-not-historical","hz":case.hz,"steps":case.steps,
        "settings":world.settings(),"checks":checks,"pass":passed,"trajectory":trajectory,
        "requested_spin_rad_s":v64(requested_spin),"maximum_measured_spin_rad_s":peak_omega,
        "requested_incoming_speed_m_s":if case.contact {profile.speed} else {0.0},
        "allow_fast_rotation":case.allow_fast,"shifted_com_and_principal_frame":case.shifted_frame,
        "friction_model":if case.coulomb {"Coulomb"} else {"Simplified"},"friction":case.friction,
        "restitution_each":case.restitution,"joint_kind":case.joint,"contact_steps":contact_steps,
        "angular_damping":case.damping,"external_torque_nm":v64(torque),
        "angular_ledger":"H[n+1]=(H[n]+dt*external_torque)/(1+dt*angular_damping); zero orbital momentum in torque/damping fixtures",
        "angular_gate_applies":closed_angular,"rotation_lock_external_reaction_not_claimed_conserved":case.rotation_lock,
        "energy_gate_applies":!case.torque,
        "incoming_velocity_scope":"requested speed applies to contact cases; tick0 records measured initial state for every body",
        "angular_bound_kg_m2_s":0.001,"linear_bound_kg_m_s":0.001,
        "initial_energy_j":initial_energy,"final_energy_j":final_energy,"peak_energy_j":peak_energy,
        "energy_bound_j":energy_bound,"final_H_physical_error":final_h_error,"peak_H_physical_error":peak_h,
        "final_H_effective_error":final_effective_error,"peak_H_effective_error":peak_effective,
        "final_P_error":final_p_error,"peak_P_error":peak_p,"peak_contact_impulse_ns":maximum_impulse})
}

fn joint_chain_scenario() -> Value {
    let mut world = World::new(60);
    let count=256_usize;let steps=120_usize;
    let profile=Profile{name:"machinery",capsule:false,mass:100.0,radius:0.5,height:0.5,depth:0.25,speed:0.0};
    let mut handles=Vec::new();let mut positions=Vec::new();
    for i in 0..count {
        let row=i/16;let column=if row%2==0 {i%16} else {15-i%16};
        let position=Vector::new(column as Real*2.0-15.0,row as Real*2.0-15.0,0.0);
        let (handle,_)=world.insert(profile,position.x,false);
        world.bodies[handle].set_translation(position,true);
        world.bodies[handle].enable_ccd(false);
        handles.push(handle);positions.push(position);
    }
    world.step();world.step();
    for i in 1..count {
        let half=(positions[i]-positions[i-1])*0.5;
        world.impulses.insert(handles[i-1],handles[i],FixedJointBuilder::new()
            .local_anchor1(half).local_anchor2(-half).contacts_enabled(false),true);
    }
    let omega=Vector::new(0.1,0.2,0.3);
    for (&handle,&position) in handles.iter().zip(positions.iter()) {
        world.bodies[handle].set_linvel(omega.cross(position),true);
        world.bodies[handle].set_angvel(omega,true);
    }
    let mut initial_p=[0.0;3];let mut initial_h=[0.0;3];let mut initial_effective=[0.0;3];
    let mut initial_energy=0.0;let mut peak_energy=0.0_f64;
    let mut peak_h=0.0_f64;let mut peak_effective=0.0_f64;let mut peak_p=0.0_f64;
    let mut final_h=0.0;let mut final_effective=0.0;let mut final_p=0.0;
    let mut finite_states=true;let mut trajectory=Vec::new();
    for tick in 0..=steps {
        if tick>0 {world.step();}
        let mut p=[0.0;3];let mut h=[0.0;3];let mut effective=[0.0;3];let mut energy=0.0;
        let mut body_states=Vec::new();
        for &handle in &handles {
            let body=&world.bodies[handle];let sample=body_sample(body);
            p=add(p,sample.p);h=add(h,sample.h_physical);effective=add(effective,sample.h_effective);
            energy+=sample.energy;finite_states&=sample.finite;
            body_states.push(json!({"pose":body.position(),"v":v64(body.linvel()),"omega":v64(body.angvel()),
                "H_spin":sample.record["spin_angular_momentum_physical_f64_kg_m2_s"]}));
        }
        if tick==0 {initial_p=p;initial_h=h;initial_effective=effective;initial_energy=energy;}
        final_h=norm(sub(h,initial_h));final_effective=norm(sub(effective,initial_effective));final_p=norm(sub(p,initial_p));
        peak_h=peak_h.max(final_h);peak_effective=peak_effective.max(final_effective);peak_p=peak_p.max(final_p);
        peak_energy=peak_energy.max(energy);
        trajectory.push(json!({"tick":tick,"P":p,"H_physical":h,"H_effective":effective,"energy_j":energy,"bodies":body_states}));
    }
    let checks=json!({"finite":finite_states,"linear_momentum":final_p<0.001,
        "physical_angular_ledger":final_h<0.001,"effective_angular_ledger":final_effective<0.001,
        "peak_no_energy_creation_without_external_work":peak_energy<=initial_energy*1.01+0.0001,
        "complete_joint_chain":world.impulses.len()==count-1});
    let passed=checks.as_object().unwrap().values().all(|x|x.as_bool().unwrap());
    json!({"case":"joint_chain_256","cohort":"extended-005-v2-not-historical","settings":world.settings(),
        "body_count":count,"joint_count":world.impulses.len(),"hz":60,"steps":steps,
        "mass_kg_each":profile.mass,"principal_inertia_kg_m2_each":v64(profile.inertia()),
        "requested_angular_velocity_rad_s":v64(omega),"initial_velocities":"rigid assembly omega cross centre relative to origin",
        "collisions":false,"ccd_enabled":false,"angular_bound_kg_m2_s":0.001,"linear_bound_kg_m_s":0.001,
        "checks":checks,"pass":passed,"trajectory":trajectory,"initial_energy_j":initial_energy,"peak_energy_j":peak_energy,
        "final_H_physical_error":final_h,"peak_H_physical_error":peak_h,
        "final_H_effective_error":final_effective,"peak_H_effective_error":peak_effective,
        "final_P_error":final_p,"peak_P_error":peak_p})
}

fn main() {
    let base=CausalCase{name:"unused",hz:60,steps:120,spin_scale:1.0,pair:false,contact:false,
        coulomb:false,friction:0.0,restitution:0.0,shifted_frame:false,torque:false,damping:0.0,
        joint:0,allow_fast:false,rotation_lock:false};
    let mut cases=Vec::new();
    for (hz,name) in [(60,"free_60"),(120,"free_120"),(240,"free_240")] {
        cases.push(CausalCase{name,hz,steps:hz*2,..base});
    }
    for (spin_scale,name) in [(10.0,"free_spin10"),(30.0,"free_spin30"),(100.0,"free_spin100")] {
        cases.push(CausalCase{name,spin_scale,allow_fast:true,..base});
    }
    cases.push(CausalCase{name:"free_spin100_capped",spin_scale:100.0,..base});
    cases.push(CausalCase{name:"free_intermediate_axis",spin_scale:20.0,allow_fast:true,..base});
    cases.push(CausalCase{name:"free_intermediate_axis_fast",spin_scale:100.0,allow_fast:true,..base});
    cases.push(CausalCase{name:"free_spin1000",spin_scale:1000.0,allow_fast:true,..base});
    cases.push(CausalCase{name:"free_shifted_frame",shifted_frame:true,..base});
    cases.push(CausalCase{name:"free_shifted_frame_long",shifted_frame:true,steps:600,..base});
    cases.push(CausalCase{name:"world_torque",torque:true,shifted_frame:true,..base});
    cases.push(CausalCase{name:"angular_damping",damping:0.2,shifted_frame:true,..base});
    cases.push(CausalCase{name:"world_torque_and_damping",torque:true,damping:0.2,shifted_frame:true,..base});
    cases.push(CausalCase{name:"offset_contact_frictionless",pair:true,contact:true,spin_scale:0.0,..base});
    cases.push(CausalCase{name:"offset_contact_twist",pair:true,contact:true,friction:0.7,spin_scale:0.2,..base});
    cases.push(CausalCase{name:"offset_contact_coulomb",pair:true,contact:true,coulomb:true,friction:0.7,spin_scale:0.2,..base});
    cases.push(CausalCase{name:"offset_contact_restitution",pair:true,contact:true,restitution:0.4,spin_scale:0.0,..base});
    cases.push(CausalCase{name:"fixed_dock_rotating",pair:true,joint:1,..base});
    cases.push(CausalCase{name:"fixed_dock_nonprincipal",pair:true,joint:1,..base});
    cases.push(CausalCase{name:"fixed_dock_rotating_long",pair:true,joint:1,steps:600,..base});
    cases.push(CausalCase{name:"offcentre_tether",pair:true,joint:2,..base});
    cases.push(CausalCase{name:"rotation_lock_external",rotation_lock:true,..base});
    cases.push(CausalCase{name:"rotation_lock_contact_external",rotation_lock:true,pair:true,contact:true,friction:0.7,..base});
    let mut failures=0;
    for case in cases {
        let result=causal_scenario(case);
        failures+=usize::from(!result["pass"].as_bool().unwrap());
        println!("ES_NATIVE_MOMENTUM_005 {}",serde_json::to_string(&result).unwrap());
    }
    let batch=joint_chain_scenario();failures+=usize::from(!batch["pass"].as_bool().unwrap());
    println!("ES_NATIVE_MOMENTUM_005 {}",serde_json::to_string(&batch).unwrap());
    eprintln!("ES005 extended native momentum: {failures} adverse scenarios");
    if failures>0 {std::process::exit(1);}
}
