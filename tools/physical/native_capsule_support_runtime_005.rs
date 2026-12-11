// Additional native runtime population. Original World, operational runner,
// independent shape-distance/conservation oracles and thresholds are unchanged.
pub fn capsule_support_runtime_main() {
    let capsule=Profile {name:"astronaut",capsule:true,mass:100.0,radius:0.32,height:1.8,depth:0.64,speed:4.5};
    let mut cases=Vec::new();
    for speed in [1.0,4.5] {for angle in [-0.001_f32,0.001] {for gap in [0.01999,0.02001,0.12] {for order in [0,1] {
        let rotations=if order==0 {[Rotation::IDENTITY,Rotation::from_rotation_z(angle)]}
            else {[Rotation::from_rotation_z(angle),Rotation::IDENTITY]};
        let common=if order==0 {Rotation::IDENTITY}else{Rotation::from_rotation_z(std::f32::consts::PI)};
        let c=OperationalCase {name:format!("support_s{speed}_a{angle}_g{gap}_order{order}"),profiles:[capsule;2],
            rotations,spins:[Vector::ZERO;2],speeds:[speed,-speed],initial_gap_m:gap,transverse_offset:0.0,
            global_rotation:common,noncontact:false,masked:false};
        cases.push(c.clone());
        let mut control=c;control.name.push_str("_masked");control.masked=true;control.noncontact=true;cases.push(control);
    }}}}
    let mut failures=0usize;let mut scenarios=0usize;
    for c in cases {for hz in [60,120,240] {
        let result=operational_run(&c,hz);
        failures+=result["checks"].as_object().unwrap().values().filter(|p|!p.as_bool().unwrap()).count();
        println!("ES_NATIVE_OPERATIONAL005 {}",serde_json::to_string(&result).unwrap());scenarios+=1;
    }}
    eprintln!("capsule support runtime: {scenarios} scenarios, {} checks, {failures} failed checks",scenarios*5);
    if failures>0 {std::process::exit(1);}
}
