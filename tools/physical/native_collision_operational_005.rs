// Appended inside the exact historical native momentum module by the runner.
// Its original World, mass-property setup and independent f64 ledgers are reused
// without changing any original instrument byte or original acceptance bound.

use rapier3d::parry::bounding_volume::BoundingVolume;
use rapier3d::parry::query::{self, Sweep, ToiProxy, sweep_time_of_impact};

#[derive(Clone)]
struct OperationalCase {
    name: String,
    profiles: [Profile; 2],
    rotations: [Rotation; 2],
    spins: [Vector; 2],
    speeds: [Real; 2],
    initial_gap_m: Real,
    transverse_offset: Real,
    global_rotation: Rotation,
    noncontact: bool,
    masked: bool,
}

fn operational_cases() -> Vec<OperationalCase> {
    let capsule = Profile {name:"astronaut",capsule:true,mass:100.0,radius:0.32,height:1.8,depth:0.64,speed:4.5};
    let wren = Profile {name:"wren",capsule:false,mass:2400.0,radius:1.8,height:2.0,depth:5.4,speed:12.0};
    let basic = |name:&str, profiles:[Profile;2], speed:Real| OperationalCase {
        name:name.into(), profiles, rotations:[Rotation::IDENTITY;2], spins:[Vector::ZERO;2],
        speeds:[speed,-speed], initial_gap_m:0.12, transverse_offset:0.0, global_rotation:Rotation::IDENTITY,
        noncontact:false, masked:false,
    };
    let mut cases=Vec::new();
    if std::env::var("ES_OPERATIONAL_COHORT").as_deref()==Ok("phase") {
        for speed in [1.0,4.5] {for gap in [0.001,0.0049,0.0051,0.0099,0.01,0.0199,0.02,0.0201,
            0.025,0.0333,0.04,0.05,0.06,0.08,0.10,0.12,0.14,0.2] {
            let mut case=basic(&format!("capsule_phase_{gap}m_{speed}mps"),[capsule;2],speed);
            case.initial_gap_m=gap;cases.push(case.clone());
            case.name.push_str("_masked");case.masked=true;case.noncontact=true;cases.push(case);
        }}
        return cases;
    }
    for speed in [1.0,4.5] {
        for (name,rotation) in [("parallel",Rotation::IDENTITY),
            ("z15",Rotation::from_rotation_z(15.0_f32.to_radians())),
            ("z45",Rotation::from_rotation_z(45.0_f32.to_radians())),
            ("z90",Rotation::from_rotation_z(90.0_f32.to_radians())),
            ("skew_x45",Rotation::from_rotation_x(45.0_f32.to_radians())),
            ("near_parallel_z001",Rotation::from_rotation_z(0.001))] {
            let mut case=basic(&format!("capsule_{name}_{speed}mps"),[capsule;2],speed);
            case.rotations[1]=rotation;cases.push(case);
        }
    }
    let mut common=basic("capsule_common_frame",[capsule;2],4.5);
    common.global_rotation=Rotation::from_euler(rapier3d::parry::glamx::EulerRot::XYZ,0.43,0.77,-0.29);
    cases.push(common);
    for (name,spins) in [("axial_spin",[Vector::Y*0.8,-Vector::Y*0.8]),
        ("opposed_tumble",[Vector::Z*0.8,-Vector::Z*0.8]),
        ("same_tumble",[Vector::Z*0.8,Vector::Z*0.8]),
        ("nonprincipal_spin",[Vector::new(0.31,0.53,0.71),Vector::new(-0.31,-0.53,-0.71)])] {
        let mut case=basic(&format!("capsule_{name}"),[capsule;2],4.5);
        case.spins=spins;cases.push(case);
    }
    for (name,rotation) in [("parallel",Rotation::IDENTITY),
        ("yaw15",Rotation::from_rotation_y(15.0_f32.to_radians())),
        ("yaw45",Rotation::from_rotation_y(45.0_f32.to_radians())),
        ("yaw90",Rotation::from_rotation_y(90.0_f32.to_radians())),
        ("roll15",Rotation::from_rotation_z(15.0_f32.to_radians()))] {
        let mut case=basic(&format!("wren_{name}"),[wren;2],12.0);
        case.rotations[1]=rotation;cases.push(case);
    }
    for (name,spins) in [("opposed_yaw",[Vector::Y*0.8,-Vector::Y*0.8]),
        ("same_yaw",[Vector::Y*0.8,Vector::Y*0.8]),
        ("nonprincipal_spin",[Vector::new(0.31,0.53,0.71),Vector::new(-0.31,-0.53,-0.71)])] {
        let mut case=basic(&format!("wren_{name}"),[wren;2],12.0);
        case.spins=spins;cases.push(case);
    }
    for speed in [1.0,12.0] {
        let mut case=basic(&format!("astronaut_wren_{speed}mps"),[capsule,wren],4.5);
        case.speeds[1]=-speed;cases.push(case.clone());
        case.name.push_str("_rotating");case.spins[1]=Vector::Y*0.8;cases.push(case);
    }
    let mut pure=basic("rotating_wren_stationary_astronaut",[wren,capsule],0.0);
    pure.spins[0]=Vector::Y*0.8;cases.push(pure);
    for (name,profile,speed,spin) in [("capsule_tight_nearmiss",capsule,4.5,Vector::ZERO),
        ("capsule_axial_spin_tight_nearmiss",capsule,4.5,Vector::Y*0.8),
        ("wren_yaw_tight_nearmiss",wren,12.0,Vector::Y*0.8)] {
        let mut case=basic(name,[profile;2],speed);
        case.transverse_offset=profile.height as Real+0.00025;
        case.spins=[spin,-spin];case.noncontact=true;cases.push(case);
    }
    // Every ordinary contact family has a matched zero-mask control. This
    // isolates contact response from free gyroscopic/orientation integration.
    let controls:Vec<_>=cases.iter().cloned().map(|mut c|{
        c.name.push_str("_masked");c.masked=true;c.noncontact=true;c
    }).collect();
    cases.extend(controls);cases
}

fn segment_distance64(p0:V64,p1:V64,q0:V64,q1:V64)->f64 {
    let d1=sub(p1,p0);let d2=sub(q1,q0);let r=sub(p0,q0);
    let a=dot(d1,d1);let e=dot(d2,d2);let f=dot(d2,r);
    let (s,t)=if a<=1.0e-24 && e<=1.0e-24 {(0.0,0.0)} else if a<=1.0e-24 {(0.0,(f/e).clamp(0.0,1.0))}
    else {let c=dot(d1,r);if e<=1.0e-24 {((-c/a).clamp(0.0,1.0),0.0)} else {
        let b=dot(d1,d2);let denominator=a*e-b*b;
        let mut s=if denominator>1.0e-24 {((b*f-c*e)/denominator).clamp(0.0,1.0)} else {0.0};
        let mut t=(b*s+f)/e;
        if t<0.0 {t=0.0;s=(-c/a).clamp(0.0,1.0);} else if t>1.0 {t=1.0;s=((b-c)/a).clamp(0.0,1.0);}
        (s,t)
    }};
    norm(sub(add(p0,scale(d1,s)),add(q0,scale(d2,t))))
}

fn capsule_segment(profile:Profile,pose:Pose)->(V64,V64) {
    let half=(profile.height*0.5-profile.radius) as Real;
    (v64(pose*Vector::new(0.0,-half,0.0)),v64(pose*Vector::new(0.0,half,0.0)))
}

fn box_sat_signed_gap(a:Profile,pa:Pose,b:Profile,pb:Pose)->f64 {
    let aa=axes(pa.rotation);let ab=axes(pb.rotation);
    let ha=[a.radius,a.height*0.5,a.depth*0.5];let hb=[b.radius,b.height*0.5,b.depth*0.5];
    let delta=sub(v64(pb.translation),v64(pa.translation));
    let mut candidates=Vec::from(aa);candidates.extend(ab);
    for x in aa {for y in ab {candidates.push(cross(x,y));}}
    let mut separation=f64::NEG_INFINITY;
    for axis in candidates {let length=norm(axis);if length<=1.0e-12 {continue;}
        let unit=scale(axis,1.0/length);
        let ra=(0..3).map(|i|ha[i]*dot(aa[i],unit).abs()).sum::<f64>();
        let rb=(0..3).map(|i|hb[i]*dot(ab[i],unit).abs()).sum::<f64>();
        separation=separation.max(dot(delta,unit).abs()-ra-rb);
    } separation
}

fn segment_box_distance64(p0:V64,p1:V64,half:V64)->f64 {
    // Exact piecewise-quadratic segment-to-AABB distance. Breakpoints occur
    // where a segment coordinate enters or leaves an AABB slab.
    let direction=sub(p1,p0);let mut times=vec![0.0,1.0];
    for i in 0..3 {if direction[i].abs()>1.0e-18 {for boundary in [-half[i],half[i]] {
        let t=(boundary-p0[i])/direction[i];if t>0.0&&t<1.0 {times.push(t);}
    }}}
    times.sort_by(f64::total_cmp);let mut best=f64::INFINITY;
    let squared=|t:f64|{let p=add(p0,scale(direction,t));(0..3).map(|i|{
        let d=p[i]-p[i].clamp(-half[i],half[i]);d*d
    }).sum::<f64>()};
    for pair in times.windows(2) {let lo=pair[0];let hi=pair[1];let mid=(lo+hi)*0.5;
        let p=add(p0,scale(direction,mid));let mut numerator=0.0;let mut denominator=0.0;
        for i in 0..3 {if p[i] < -half[i]||p[i]>half[i] {let boundary=p[i].clamp(-half[i],half[i]);
            numerator+=direction[i]*(p0[i]-boundary);denominator+=direction[i]*direction[i];
        }}
        let t=if denominator>0.0 {(-numerator/denominator).clamp(lo,hi)}else{mid};
        best=best.min(squared(lo)).min(squared(hi)).min(squared(t));
    } best.sqrt()
}

fn independent_gap(profiles:[Profile;2],poses:[Pose;2])->f64 {
    if profiles[0].capsule&&profiles[1].capsule {
        let (p0,p1)=capsule_segment(profiles[0],poses[0]);let(q0,q1)=capsule_segment(profiles[1],poses[1]);
        segment_distance64(p0,p1,q0,q1)-profiles[0].radius-profiles[1].radius
    } else if !profiles[0].capsule&&!profiles[1].capsule {box_sat_signed_gap(profiles[0],poses[0],profiles[1],poses[1])}
    else {let (ci,bi)=if profiles[0].capsule {(0,1)}else{(1,0)};
        let relative=poses[bi].inverse()*poses[ci];let(p0,p1)=capsule_segment(profiles[ci],relative);
        segment_box_distance64(p0,p1,[profiles[bi].radius,profiles[bi].height*0.5,profiles[bi].depth*0.5])-profiles[ci].radius
    }
}

fn operational_run(case:&OperationalCase,hz:usize)->Value {
    let mut world=World::new(hz);
    // One worker intentionally removes deferred-worker scheduling from this
    // geometry causality experiment; application qualification uses two.
    world.pipeline.configure_thread_pool(1).unwrap();
    if std::env::var("ES_OPERATIONAL_RECYCLING").as_deref()==Ok("disabled") {
        world.params.contact_recycling=false;
    }
    let mut hs=Vec::new();let mut cs=Vec::new();
    for i in 0..2 {
        let shape=case.profiles[i].shape().build();
        let oriented=Pose::from_parts(Vector::ZERO,case.rotations[i]);
        let ext=shape.shape().compute_aabb(&oriented).half_extents().x;
        let side=if i==0 {-1.0}else{1.0};
        let position=case.global_rotation*Vector::new(side*(ext+case.initial_gap_m*0.5),side*case.transverse_offset*0.5,0.0);
        let (h,c)=world.insert(case.profiles[i],0.0,!case.masked);
        world.bodies[h].set_position(Pose::from_parts(position,case.global_rotation*case.rotations[i]),true);
        hs.push(h);cs.push(c);
    }
    world.step();world.step();
    for i in 0..2 {
        world.bodies[hs[i]].set_linvel(case.global_rotation*(Vector::X*case.speeds[i]),true);
        world.bodies[hs[i]].set_angvel(case.global_rotation*case.spins[i],true);
    }
    let initial=hs.iter().map(|h|body_sample(&world.bodies[*h])).collect::<Vec<_>>();
    let p0=add(initial[0].p,initial[1].p);let h0=add(initial[0].h_physical,initial[1].h_physical);
    let mut trajectory=Vec::new();let mut peak_depth=0.0_f64;let mut peak_native_depth=0.0_f64;
    let mut peak_h_error=0.0_f64;let mut max_velocity_deviation=0.0_f64;let mut finite_states=true;
    let mut impulse_steps=0usize;let mut reaction_steps=0usize;let mut swept_witness_without_translation_scope=0usize;
    let mut first_impulse_tick=None;let mut first_reaction_tick=None;let mut first_incoming=None;
    let mut last_velocities=[world.bodies[hs[0]].linvel(),world.bodies[hs[1]].linvel()];
    for tick in 0..=hz {
        let poses=[*world.bodies[hs[0]].position(),*world.bodies[hs[1]].position()];
        let samples=hs.iter().map(|h|body_sample(&world.bodies[*h])).collect::<Vec<_>>();
        let gap=independent_gap(case.profiles,poses);peak_depth=peak_depth.max((-gap).max(0.0));
        let native=query::contact(&poses[0],world.colliders[cs[0]].shape(),&poses[1],world.colliders[cs[1]].shape(),100.0).unwrap().map(|c|c.dist);
        if let Some(distance)=native {peak_native_depth=peak_native_depth.max((-distance as f64).max(0.0));}
        let momentum=add(samples[0].p,samples[1].p);let angular=add(samples[0].h_physical,samples[1].h_physical);
        peak_h_error=peak_h_error.max(norm(sub(angular,h0)));finite_states&=samples.iter().all(|s|s.finite)&&gap.is_finite();
        for i in 0..2 {max_velocity_deviation=max_velocity_deviation.max((world.bodies[hs[i]].linvel()-case.global_rotation*(Vector::X*case.speeds[i])).length() as f64);}
        let velocity_impulses=[(world.bodies[hs[0]].linvel()-last_velocities[0])*world.bodies[hs[0]].mass(),
            (world.bodies[hs[1]].linvel()-last_velocities[1])*world.bodies[hs[1]].mass()];
        if velocity_impulses.iter().any(|p|p.length()>1.0e-5) {
            reaction_steps+=1;if first_reaction_tick.is_none(){first_reaction_tick=Some(tick);first_incoming=trajectory.last().cloned();}
        }
        last_velocities=[world.bodies[hs[0]].linvel(),world.bodies[hs[1]].linvel()];
        let contact=if let Some(pair)=world.narrow.contact_pair(cs[0],cs[1]) {
            let impulse=pair.total_impulse_magnitude();
            if impulse>1.0e-7 {impulse_steps+=1;if first_impulse_tick.is_none(){first_impulse_tick=Some(tick);}}
            json!({"active":pair.has_any_active_contact(),"impulse_ns":pair.total_impulse(),
                "manifolds":pair.manifolds().iter().map(|m|json!({"normal1":m.local_n1,"normal2":m.local_n2,
                    "points":m.points.iter().map(|p|json!({"p1":p.local_p1,"p2":p.local_p2,"distance":p.dist,
                        "impulse":p.data.impulse,"arm1":p.data.solver_dp1,"arm2":p.data.solver_dp2})).collect::<Vec<_>>()})).collect::<Vec<_>>()})
        }else{json!({"active":false,"manifolds":[]})};
        let mut sweep_diagnostic=Value::Null;
        if tick<hz {
            let ends=[world.bodies[hs[0]].predict_position_using_velocity_and_forces(world.params.dt),
                world.bodies[hs[1]].predict_position_using_velocity_and_forces(world.params.dt)];
            let sweeps=[Sweep::from_poses(&poses[0],&ends[0],world.bodies[hs[0]].local_center_of_mass()),
                Sweep::from_poses(&poses[1],&ends[1],world.bodies[hs[1]].local_center_of_mass())];
            let eligible=poses[0].rotation==ends[0].rotation&&poses[1].rotation==ends[1].rotation;
            let shape1=world.colliders[cs[0]].shape();let shape2=world.colliders[cs[1]].shape();
            let bounds1=shape1.compute_aabb(&poses[0]).merged(&shape1.compute_aabb(&ends[0]));
            let bounds2=shape2.compute_aabb(&poses[1]).merged(&shape2.compute_aabb(&ends[1]));
            if bounds1.loosened(0.02).intersects(&bounds2.loosened(0.02)) {
                let proxy1=ToiProxy::from_shape(shape1).unwrap();let proxy2=ToiProxy::from_shape(shape2).unwrap();
                let gap1=ToiProxy::from_points(proxy1.points(),proxy1.radius+0.0005);
                let gap2=ToiProxy::from_points(proxy2.points(),proxy2.radius+0.0005);
                let hit=sweep_time_of_impact(&gap1,&sweeps[0],&gap2,&sweeps[1],1.0,0.0005);
                let mut dense_min=f64::INFINITY;
                for k in 0..=32 {let t=k as Real/32.0;dense_min=dense_min.min(independent_gap(case.profiles,[sweeps[0].transform_at(t),sweeps[1].transform_at(t)]));}
                if !eligible&&gap>0.0&&dense_min<0.0 {swept_witness_without_translation_scope+=1;}
                sweep_diagnostic=json!({"translated_pair_helper_eligible":eligible,"endpoint_bounds_intersect":bounds1.intersects(&bounds2),
                    "gap_toi_status":format!("{:?}",hit.status),"gap_toi_fraction":hit.fraction,"gap_toi_normal":hit.normal,
                    "sampled_sweep_minimum_gap_m":dense_min,"sample_count":33,"sample_scope":"penetration witnesses only; sampling absence is not a continuous noncollision proof"});
            }
        }
        trajectory.push(json!({"tick":tick,"elapsed_s":tick as f64/hz as f64,"signed_gap_m":gap,"native_contact_distance_m":native,
            "bodies":hs.iter().map(|h|{let b=&world.bodies[*h];json!({"position":b.translation(),"rotation":b.rotation(),
                "velocity":b.linvel(),"omega":b.angvel(),"ccd_enabled":b.is_ccd_enabled(),"ccd_active":b.is_ccd_active()})}).collect::<Vec<_>>(),
            "linear_momentum":momentum,"angular_momentum":angular,"linear_momentum_error":norm(sub(momentum,p0)),
            "angular_momentum_error":norm(sub(angular,h0)),"per_body_velocity_impulse_ns":velocity_impulses,
            "velocity_impulse_scope":"completed-step m*delta-v with zero external forces; cached contact impulses may represent only the last CCD substep",
            "contact":contact,"prediction":sweep_diagnostic}));
        if tick<hz {world.step();}
    }
    let measured=[v64(world.bodies[hs[0]].linvel()),v64(world.bodies[hs[1]].linvel())];
    let initial_actual=trajectory[0]["bodies"].as_array().unwrap().iter().map(|b|b["velocity"].clone()).collect::<Vec<_>>();
    let checks=json!({"finite":finite_states,"requested_initial_velocity_published":initial_actual.iter().enumerate().all(|(i,v)|{
        let observed:Vec<f64>=serde_json::from_value(v.clone()).unwrap();norm(sub([observed[0],observed[1],observed[2]],v64(case.global_rotation*(Vector::X*case.speeds[i]))))<1.0e-6
    }),"unmodified_5mm_exploratory_depth":case.masked||peak_depth<=0.005&&peak_native_depth<=0.005,
      "noncontact_has_no_reaction":!case.noncontact||(impulse_steps==0&&max_velocity_deviation<1.0e-5),
      "contact_fixture_has_reaction":case.noncontact||reaction_steps>0});
    json!({"case":format!("{}_{}hz",case.name,hz),"physics_hz":hz,"profiles":case.profiles.iter().map(|p|json!({"name":p.name,
        "mass":p.mass,"size_m":[2.0*p.radius,p.height,p.depth],"inertia":p.inertia()})).collect::<Vec<_>>(),
        "requested_velocity":case.speeds.iter().map(|s|v64(case.global_rotation*(Vector::X**s))).collect::<Vec<_>>(),
        "requested_initial_axial_aabb_gap_m":case.initial_gap_m,
        "measured_initial_velocity":initial_actual,"measured_final_velocity":measured,"first_contact_incoming_witness":first_incoming,
        "requested_omega":case.spins.iter().map(|w|case.global_rotation**w).collect::<Vec<_>>(),
        "initial_velocity_sample_phase":"immediately after requested initial publication; matched masked control records actual velocity after native integration separately",
        "masked":case.masked,"noncontact":case.noncontact,"settings":world.settings(),
        "geometry_oracle":if case.profiles.iter().all(|p|p.capsule){"independent f64 segment distance minus physical radii"}
            else if case.profiles.iter().all(|p|!p.capsule){"independent f64 oriented-box SAT signed separation"}
            else{"independent f64 piecewise-quadratic segment/OBB distance minus physical capsule radius; lower bound on depth when centreline is interior; native signed contact recorded separately"},
        "depth_gate_scope":"5mm retained as an additional stringent exploratory operational bound; does not replace or waive any original fixture",
        "peak_depth_m":peak_depth,"peak_native_depth_m":peak_native_depth,"peak_angular_momentum_error":peak_h_error,
        "momentum_scope":"diagnostic ledger only here; original 0.001 kg m2/s fixture remains independently executed",
        "cached_impulse_steps":impulse_steps,"first_cached_impulse_tick":first_impulse_tick,
        "reaction_steps":reaction_steps,"first_reaction_tick":first_reaction_tick,"max_linear_velocity_change_m_s":max_velocity_deviation,
        "rotating_hit_witnesses_excluded_by_translational_helper":swept_witness_without_translation_scope,"checks":checks,"trajectory":trajectory})
}

pub fn operational_main() {
    let cases=operational_cases();let mut scenarios=0;let mut failures=0;
    for case in &cases {for hz in [60,120,240] {
        let result=operational_run(case,hz);
        failures+=result["checks"].as_object().unwrap().values().filter(|p|!p.as_bool().unwrap()).count();
        println!("ES_NATIVE_OPERATIONAL005 {}",serde_json::to_string(&result).unwrap());scenarios+=1;
    }}
    eprintln!("operational native geometry: {scenarios} scenarios, {} checks, {failures} adverse checks",scenarios*5);
    if failures>0 {std::process::exit(1);}
}
