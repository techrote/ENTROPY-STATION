"""Additional common-velocity contact progress cases, original source unchanged."""
from pathlib import Path
from install_dependencies import sha256
from native_collision_frame_probe_005 import OPERATIONAL_SHA256


def progress_probe_source(original: Path) -> bytes:
    if sha256(original)!=OPERATIONAL_SHA256:
        raise RuntimeError("Continuation progress requires immutable original operational instrument")
    text=original.read_text();start=text.index("fn operational_run(case:&OperationalCase,hz:usize)->Value {")
    end=text.index("\npub fn operational_main()",start);run=text[start:end]
    run=run.replace("fn operational_run(case:&OperationalCase,hz:usize)->Value {",
        "fn operational_progress_run(case:&OperationalCase,hz:usize,boost:Vector)->Value {",1)
    expected="case.global_rotation*(Vector::X*case.speeds[i])"
    if run.count(expected)!=3:raise RuntimeError("Unknown original velocity/publication expressions")
    run=run.replace(expected,"("+expected+"+boost)")
    expected="case.global_rotation*(Vector::X**s)"
    if run.count(expected)!=1:raise RuntimeError("Unknown original requested velocity expression")
    run=run.replace(expected,"("+expected+"+boost)")
    entry=r'''
pub fn collision_progress_main() {
    let names=["capsule_near_parallel_z001_1mps","capsule_opposed_tumble","wren_yaw15","wren_yaw_tight_nearmiss"];
    let base=operational_cases().into_iter().filter(|c|names.contains(&c.name.as_str())).collect::<Vec<_>>();
    assert_eq!(base.len(),4);let mut failures=0usize;let mut count=0usize;
    for (gap_index,gap) in [0.000001,0.0001,0.00049].into_iter().enumerate() {
        for original in &base {for masked in [false,true] {for hz in [60,120,240] {
            let mut case=original.clone();case.initial_gap_m=gap;
            case.name=format!("progress{gap_index}_{}{}",original.name,if masked {"_masked"} else {""});
            case.masked=masked;case.noncontact|=masked;
            let boost=Vector::Y;let mut row=operational_progress_run(&case,hz,boost);
            let trace=row["trajectory"].as_array().unwrap();
            let center_y=|sample:&Value| (sample["bodies"][0]["position"][1].as_f64().unwrap()
                +sample["bodies"][1]["position"][1].as_f64().unwrap())*0.5;
            let quarter_start=hz*3/4;
            let final_progress=center_y(&trace[hz])-center_y(&trace[quarter_start]);
            let expected=(hz-quarter_start) as f64/hz as f64;
            let total_progress=center_y(&trace[hz])-center_y(&trace[0]);
            let longest_static=trace.windows(2).fold((0usize,0usize),|(streak,longest),pair| {
                let same=(0..2).all(|i|pair[0]["bodies"][i]["position"]==pair[1]["bodies"][i]["position"]
                    &&pair[0]["bodies"][i]["rotation"]==pair[1]["bodies"][i]["rotation"]);
                let now=if same {streak+1} else {0};(now,longest.max(now))
            }).1;
            row["common_velocity_boost"]=json!([0.0,1.0,0.0]);
            row["final_quarter_expected_com_motion_m"]=json!(expected);
            row["final_quarter_actual_com_motion_m"]=json!(final_progress);
            row["whole_second_actual_com_motion_m"]=json!(total_progress);
            row["longest_exact_pair_pose_stall_ticks"]=json!(longest_static);
            row["checks"]["continued_common_motion_after_contact"]=json!(final_progress>1.0e-6);
            row["checks"]["final_quarter_common_motion_within_original5mm_bound"]=json!((final_progress-expected).abs()<=0.005);
            row["progress_scope"]=json!("Additional72-case contact/recontact and uninflated-near-miss cohort; common1m/s boost must continue after contact.5mm position bound is additional; no original gate changed.");
            failures+=row["checks"].as_object().unwrap().values().filter(|v|!v.as_bool().unwrap()).count();count+=1;
            println!("ES_NATIVE_OPERATIONAL005 {}",serde_json::to_string(&row).unwrap());
        }}}
    }
    eprintln!("additional continuation progress: {count} scenarios, {} checks, {failures} adverse checks",count*7);
    if failures>0 {std::process::exit(1);}
}
'''
    return ("// Separate additional source; original operational program remains byte-identical.\n"+run+entry).encode()
