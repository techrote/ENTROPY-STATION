"""Additional rigid-frame cohort; the original operational program is unchanged."""
from pathlib import Path
from install_dependencies import sha256

OPERATIONAL_SHA256 = "a1396935a733c0acf9af47bb3508af7e5ed1e8e78358d949e73eb2208d11f29d"


def frame_probe_source(original: Path) -> bytes:
    if sha256(original) != OPERATIONAL_SHA256:
        raise RuntimeError("Rigid-frame diagnostic requires the immutable original operational instrument")
    text = original.read_text()
    start = text.index("fn operational_run(case:&OperationalCase,hz:usize)->Value {")
    end = text.index("\npub fn operational_main()", start)
    run = text[start:end]
    run = run.replace("fn operational_run(case:&OperationalCase,hz:usize)->Value {",
                      "fn operational_frame_run(case:&OperationalCase,hz:usize,origin:Vector)->Value {", 1)
    position = "let position=case.global_rotation*Vector::new(side*(ext+case.initial_gap_m*0.5),side*case.transverse_offset*0.5,0.0);"
    if run.count(position) != 1:
        raise RuntimeError("Unknown original rigid-body placement expression")
    run = run.replace(position, position[:-1] + "+origin;", 1)
    header = "// ADDITIONAL diagnostic only. Byte-derived from original operational_run.\n// The two edits rename this separate function and add a common origin to initial positions.\n// Original program bytes, five physical checks and native settings remain unchanged.\n"
    entry = r'''
pub fn collision_frame_main() {
    let chosen = ["capsule_parallel_1mps", "capsule_near_parallel_z001_1mps",
        "capsule_near_parallel_z001_4.5mps", "capsule_opposed_tumble", "wren_yaw15",
        "capsule_tight_nearmiss", "capsule_axial_spin_tight_nearmiss", "wren_yaw_tight_nearmiss"];
    let cases = operational_cases().into_iter().filter(|c|
        chosen.contains(&c.name.strip_suffix("_masked").unwrap_or(&c.name))).collect::<Vec<_>>();
    assert_eq!(cases.len(),16);
    let frames = [
        (Rotation::IDENTITY,Vector::ZERO),
        (Rotation::IDENTITY,Vector::new(4.0,-2.0,3.0)),
        (Rotation::from_xyzw(0.5,0.5,0.5,0.5),Vector::ZERO),
        (Rotation::from_euler(rapier3d::parry::glamx::EulerRot::XYZ,0.43,0.77,-0.29),Vector::new(4.0,-2.0,3.0)),
    ];
    let mut scenarios=0usize;let mut failures=0usize;
    for (index,(rotation,origin)) in frames.into_iter().enumerate() {
        for base in &cases {for hz in [60,120,240] {
            let mut case=base.clone();case.name=format!("frame{index}_{}",base.name);
            case.global_rotation=rotation*base.global_rotation;
            let mut result=operational_frame_run(&case,hz,origin);
            result["frame_index"]=serde_json::json!(index);
            result["frame_base_case"]=serde_json::json!(format!("{}_{}hz",base.name,hz));
            result["frame_rotation"]=serde_json::json!(rotation);
            result["frame_origin"]=serde_json::json!(origin);
            result["frame_scope"]=serde_json::json!("Common rigid rotation of poses, velocities and spins, with independent common translation; physical bounds unchanged; float equality is diagnostic only");
            failures+=result["checks"].as_object().unwrap().values().filter(|p|!p.as_bool().unwrap()).count();
            println!("ES_NATIVE_OPERATIONAL005 {}",serde_json::to_string(&result).unwrap());scenarios+=1;
        }}
    }
    eprintln!("rigid frame diagnostic: {scenarios} scenarios, {} checks, {failures} adverse checks",scenarios*5);
    if failures>0 {std::process::exit(1);}
}
'''
    return (header + run + entry).encode()
