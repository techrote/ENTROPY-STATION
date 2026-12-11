"""D059 observer-only replay of two rejected interval-admission trajectories."""
from __future__ import annotations
import argparse
import collections
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import tomllib
import zipfile
from install_dependencies import sha256
from native_collision_campaign_005 import archive_sources, write_json, ORIGINAL_INSTRUMENTS
from native_interval_observer_005 import apply_observer
from native_momentum_binding_005 import source_rows
from native_momentum_probe import RUST_TOOLCHAIN, metadata, resolved_features
from run_lab import ROOT, run_logged, source_identity

SOURCE="9ece5bffa933b27673b71e36f056230c7ea3df0e"
CASES=("wren_yaw_tight_nearmiss_60hz","progress1_capsule_near_parallel_z001_1mps_240hz")
INVENTORY_SHA="a58372624dd222d6f14c9b4785102104924c915bca1030c2c021c5aa03952b23"
OPERATIONAL_RAW_SHA="c0c2f6c3b60c368db5415cbe53083ff3c4d2f786718f5035e8d9ae461dd68c62"


def records(raw):
    prefix="ES_NATIVE_OPERATIONAL005 "
    lines=[line[len(prefix):] for line in raw.splitlines() if line.startswith(prefix)]
    result={json.loads(line)["case"]:line for line in lines}
    assert len(result)==len(lines)
    return result


def marked_steps(text):
    assert text.count("    world.step();world.step();")==1
    text=text.replace("    world.step();world.step();",'''    eprintln!("ES_CCD_DIAGNOSTIC_TICK {}",json!({"case":case.name,"hz":hz,"outgoing_tick":-2}));
    world.step();
    eprintln!("ES_CCD_DIAGNOSTIC_TICK {}",json!({"case":case.name,"hz":hz,"outgoing_tick":-1}));
    world.step();''',1)
    assert text.count("        if tick<hz {world.step();}")==1
    text=text.replace("        if tick<hz {world.step();}",'''        if tick<hz {
            eprintln!("ES_CCD_DIAGNOSTIC_TICK {}",json!({"case":case.name,"hz":hz,"outgoing_tick":tick}));
            world.step();
        }''',1)
    return text


def diagnostic_source(original,progress):
    assert sha256(original)==ORIGINAL_INSTRUMENTS[original.name]
    text=original.read_text();start=text.index("fn operational_run(case:&OperationalCase,hz:usize)->Value {")
    run=text[start:text.index("\npub fn operational_main()",start)]
    run=marked_steps(run.replace("fn operational_run(","fn operational_diagnostic_run(",1))
    progress=progress.decode();assert progress.count('operational_progress_run')==2
    progress=progress.replace('operational_progress_run','operational_diagnostic_progress_run')
    progress=progress.replace('pub fn collision_progress_main()','fn collision_diagnostic_progress_main()')
    progress=marked_steps(progress)
    marker='            let boost=Vector::Y;let mut row=operational_diagnostic_progress_run(&case,hz,boost);'
    assert progress.count(marker)==1
    progress=progress.replace(marker,'            if format!("{}_{}hz",case.name,hz)!=std::env::var("ES_DIAGNOSTIC_CASE").unwrap() {continue;}\n'+marker)
    marker='    if failures>0 {std::process::exit(1);}'
    assert progress.count(marker)==1
    progress=progress.replace(marker,'''    assert_eq!(count,1);
    println!("ES_NATIVE_OBSERVER_REPLAY005 {}",json!({"case":std::env::var("ES_DIAGNOSTIC_CASE").unwrap(),"records":1,"checks":7,"physics_candidate":"rejected B unchanged; observer only"}));''')
    entry=r'''
pub fn collision_diagnostic_main() {
    let choice=std::env::var("ES_DIAGNOSTIC_CASE").expect("Explicit diagnostic case required");
    if choice=="progress1_capsule_near_parallel_z001_1mps_240hz" {collision_diagnostic_progress_main();return;}
    assert_eq!(choice,"wren_yaw_tight_nearmiss_60hz");
    let case=operational_cases().into_iter().find(|c|c.name=="wren_yaw_tight_nearmiss").unwrap();
    let result=operational_diagnostic_run(&case,60);
    println!("ES_NATIVE_OPERATIONAL005 {}",serde_json::to_string(&result).unwrap());
    println!("ES_NATIVE_OBSERVER_REPLAY005 {}",json!({"case":choice,"records":1,"checks":5,"physics_candidate":"rejected B unchanged; observer only"}));
}
'''
    return ("// Separate diagnostic clones; original programs remain present.\n"+run+progress+entry).encode()


def verify(roots,expected):
    actual={name:source_rows(path) for name,path in roots.items()}
    for name,rows in actual.items():
        by_path={r["path"]:r for r in rows};assert len(by_path)==len(rows)
        assert by_path=={r["path"]:r for r in expected[name]},name
    return actual


def freeze_summary(raw,physical):
    events=collections.Counter();steps={};tick=-3
    for line in raw.splitlines():
        if line.startswith("ES_CCD_DIAGNOSTIC_TICK "):tick=json.loads(line.split(" ",1)[1])["outgoing_tick"]
        if not line.startswith("ES_CCD_DIAGNOSTIC "):continue
        event=json.loads(line.split(" ",1)[1]);events[event["event"]]+=1
        step=steps.setdefault(tick,dict(outgoing_tick=tick,events=collections.Counter(),per_body={},empty_cache_reuses=0,empty_cache_drifts=[],admission_exhaustions=0))
        step["events"][event["event"]]+=1
        if event["event"]=="actual_ccd_clamp":
            body=step["per_body"].setdefault(str(event["body"]),dict(clamps=0,allocated_ccd_dt_s=0.0,zero_fraction_hold_s=0.0,fraction_motion_loss_s=0.0,zero_fraction_clamps=0))
            body["clamps"]+=1;body["allocated_ccd_dt_s"]+=event["dt"]
            body["fraction_motion_loss_s"]+=event["dt"]*(1.0-event["fraction"])
            if event["fraction"]==0.0:body["zero_fraction_clamps"]+=1;body["zero_fraction_hold_s"]+=event["dt"]
        if event["event"]=="empty_or_active_cache_reuse" and not event["active"]:
            step["empty_cache_reuses"]+=1
            step["empty_cache_drifts"].append({k:event[k] for k in ("drift","max_drift","points","manifolds")})
        if event["event"]=="admission_exhausted":step["admission_exhaustions"]+=1
    totals={}
    for tick,step in steps.items():
        if tick<0:continue
        for handle,values in step["per_body"].items():
            total=totals.setdefault(handle,{key:0 for key in values})
            for key,value in values.items():total[key]+=value
    longest=current=0
    for a,b in zip(physical["trajectory"],physical["trajectory"][1:]):
        unchanged=all(x["position"]==y["position"] and x["rotation"]==y["rotation"] for x,y in zip(a["bodies"],b["bodies"]))
        current=current+1 if unchanged else 0;longest=max(longest,current)
    return dict(case=physical["case"],event_counts=events,diagnostic_log_limit_per_module=20000,per_body_clamp_time_totals=totals,
        longest_consecutive_identical_pair_pose_ticks=longest,reaction_steps=physical["reaction_steps"],first_reaction_tick=physical["first_reaction_tick"],
        peak_depth_m=physical["peak_depth_m"],retained_original_checks=physical["checks"],steps=list(steps.values()),
        scope="Per-body charged time uses actual post-solve clamp results; pre-solve query counts are separate. No pose/COM repair.")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream",type=Path,required=True);parser.add_argument("--root",type=Path,required=True);parser.add_argument("--jobs",type=int,default=2)
    args=parser.parse_args();upstream,root=args.upstream.resolve(),args.root.resolve()
    assert not root.exists() or not any(root.iterdir())
    evidence=root/"evidence";evidence.mkdir(parents=True)
    report=dict(schema_version=1,status="INCOMPLETE",source=source_identity(ROOT),frozen_physical_source=SOURCE,
        frozen_artifact_id=16567994382,frozen_workflow_run=48872064148,physical_candidate_status="D058_REJECTED_UNCHANGED",
        implementation_scope="Observer only; no new physical variant",cases=list(CASES),commands=[])
    old={k:os.environ.get(k) for k in ("CARGO_TARGET_DIR","CARGO_INCREMENTAL","CARGO_PROFILE_DEV_OPT_LEVEL","CARGO_PROFILE_DEV_DEBUG","ES_CCD_DIAGNOSTIC","ES_DIAGNOSTIC_CASE")}
    try:
        build=json.loads((upstream/"operational/operational-build.json").read_text());assert build["source"]["commit"]==SOURCE and not build["source"]["dirty"]
        inv_path=upstream/"operational/native-source-inventory.json";assert sha256(inv_path)==INVENTORY_SHA
        inventory=json.loads(inv_path.read_text());assert sum(map(len,inventory.values()))==1039
        assert sha256(upstream/"operational/raw.log")==OPERATIONAL_RAW_SHA
        reference=records((upstream/"operational/raw.log").read_text());assert len(reference)==198
        assert sha256(upstream/"progress/raw.log")=="8fbbdf42fbe28c28764e8397c0e592c2bac960a3f77f672f7f039c5cff49531a"
        progress_reference=records((upstream/"progress/raw.log").read_text());assert len(progress_reference)==72
        reference.update(progress_reference);assert all(n in reference for n in CASES)
        bound=json.loads((upstream/"bound-replay.json").read_text());archive_receipt=bound["actual_derived_source_archive"]
        archive=upstream/"actual-native-source.zip";assert sha256(archive)==archive_receipt["sha256"] and archive.stat().st_size==archive_receipt["bytes"]
        work=root/"work"
        with zipfile.ZipFile(archive) as z:
            for info in z.infolist():
                name=PurePosixPath(info.filename)
                assert name.parts and name.parts[0]=="sources" and not name.is_absolute() and ".." not in name.parts
                assert ((info.external_attr>>16)&0o170000)!=0o120000
                path=work.joinpath(*name.parts);path.parent.mkdir(parents=True,exist_ok=True)
                if not info.is_dir():path.write_bytes(z.read(info))
        roots={n:work/"sources"/n for n in inventory};verify(roots,inventory)
        shutil.copy2(archive,evidence/"frozen-native-source.zip")
        shutil.copytree(upstream/"query-contract",evidence/"retained-first-query-contract-failure")
        operational=evidence/"frozen-operational";operational.mkdir()
        for name in ("operational-build.json","native-source-inventory.json","probe-Cargo.toml","probe-Cargo.lock"):
            shutil.copy2(upstream/"operational"/name,operational/name)
        project=work/"probe";(project/"src").mkdir(parents=True)
        manifest=(upstream/"operational/probe-Cargo.toml").read_text();parsed=tomllib.loads(manifest)
        for name in ("rapier3d","parry3d"):
            manifest=manifest.replace(json.dumps(parsed["dependencies"][name]["path"]),json.dumps(str(roots[name])))
        original_lock=(upstream/"operational/probe-Cargo.lock").read_bytes()
        (project/"Cargo.toml").write_text(manifest);(project/"Cargo.lock").write_bytes(original_lock)
        pieces=[]
        for name in ("native_momentum_probe.rs","native_collision_operational_005.rs","native_capsule_support_runtime_005.rs",
                "native_safe_continuation_observer_005.rs","native_interval_admission_observer_005.rs","native_contact_normal_observer_005.rs","generated-frame-probe.rs","additional-progress-probe.rs"):
            data=(upstream/"operational"/name).read_bytes()
            if name=="native_contact_normal_observer_005.rs":
                marker=b"    let counts = NarrowPhase::entropy_normal_refresh_counts();";assert data.count(marker)==1
                data=data.replace(marker,b"    emit_safe_continuation_counts();\n    emit_interval_admission_counts();\n"+marker)
            pieces.append(data)
        combined=b"\n".join(pieces);assert hashlib.sha256(combined).hexdigest()==build["instruments"]["combined_sha256"]
        for name,expected in ORIGINAL_INSTRUMENTS.items():assert sha256(ROOT/"tools/physical"/name)==expected
        diagnostic=diagnostic_source(ROOT/"tools/physical/native_collision_operational_005.rs",(upstream/"operational/additional-progress-probe.rs").read_bytes())
        (project/"src/combined.rs").write_bytes(combined+b"\n"+diagnostic)
        (project/"src/main.rs").write_text('#![recursion_limit="512"]\n#[path="combined.rs"]\n#[allow(dead_code)]\nmod probe;\nfn main(){probe::collision_diagnostic_main()}\n')
        for name in ("combined.rs","main.rs"):shutil.copy2(project/"src"/name,evidence/name)
        (evidence/"separate-diagnostic-function.rs").write_bytes(diagnostic)
        report["instrument"]=dict(original_combined_sha256=build["instruments"]["combined_sha256"],executed_combined_sha256=sha256(project/"src/combined.rs"),
            diagnostic_sha256=sha256(evidence/"separate-diagnostic-function.rs"),original_modules_byte_identical=True,
            additional_driver_change="Separate clone adds before-step log markers and bounded case entry")
        os.environ.update(CARGO_TARGET_DIR=str(root/"target"),CARGO_INCREMENTAL="0",CARGO_PROFILE_DEV_OPT_LEVEL="1",CARGO_PROFILE_DEV_DEBUG="0")
        fetch=run_logged(["cargo","+"+RUST_TOOLCHAIN,"fetch","--locked"],evidence/"fetch.log",cwd=project,timeout=300);report["commands"].append(fetch)
        assert fetch["returncode"]==0 and (project/"Cargo.lock").read_bytes()==original_lock
        verify(roots,inventory);report["runs"]=[]
        for phase in ("unobserved","observed"):
            output=evidence/phase;output.mkdir()
            if phase=="observed":
                report["observer_source_delta"]=apply_observer(roots["rapier3d"])
                report["observed_native_source_archive"]=archive_sources(work,evidence)
            actual={n:source_rows(p) for n,p in roots.items()};write_json(output/"native-source-inventory.json",actual)
            target="entropy-ccd-diagnostic-"+phase+"005-native"
            (project/"Cargo.toml").write_text(manifest+'\n[[bin]]\nname='+json.dumps(target)+'\npath="src/main.rs"\n')
            receipt=dict(status="INCOMPLETE",native_source_inventory_sha256=sha256(output/"native-source-inventory.json"),target_name=target,
                original_lock_sha256=sha256(project/"Cargo.lock"),commands=[])
            for name in ("Cargo.toml","Cargo.lock"):shutil.copy2(project/name,output/name)
            run=run_logged(["cargo","+"+RUST_TOOLCHAIN,"metadata","--offline","--locked","--format-version=1"],output/"metadata.log",cwd=project,timeout=240)
            receipt["commands"].append(run);assert run["returncode"]==0
            assert resolved_features(metadata((output/"metadata.log").read_text()))==build["wrapper_3d_feature_union"]
            receipt["original_resolved_native_feature_union_verified"]=True
            run=run_logged(["cargo","+"+RUST_TOOLCHAIN,"build","--offline","--locked","--bin",target,"-j",str(args.jobs)],output/"build.log",cwd=project,timeout=900)
            receipt["commands"].append(run);write_json(output/"build.json",receipt)
            assert run["returncode"]==0,phase+" native diagnostic compilation failed"
            verify(roots,actual);assert (project/"Cargo.lock").read_bytes()==original_lock
            binary=output/target;shutil.copy2(root/"target/debug"/target,binary)
            receipt.update(status="BUILT_OBSERVER_NOT_NEW_PHYSICS",source_verified_before_and_after=True,binary=dict(path=binary.name,sha256=sha256(binary),bytes=binary.stat().st_size))
            write_json(output/"build.json",receipt)
            for name in CASES:
                os.environ["ES_DIAGNOSTIC_CASE"]=name
                if phase=="observed":os.environ["ES_CCD_DIAGNOSTIC"]="1"
                else:os.environ.pop("ES_CCD_DIAGNOSTIC",None)
                raw=output/(name+".log");run=run_logged([str(binary)],raw,cwd=output,timeout=240);assert run["returncode"]==0
                chosen=records(raw.read_text());assert list(chosen)==[name]
                identity=[json.loads(l.split(" ",1)[1]) for l in raw.read_text().splitlines() if l.startswith("ES_NATIVE_OBSERVER_REPLAY005 ")]
                assert len(identity)==1 and identity[0]["case"]==name and identity[0]["records"]==1 and identity[0]["checks"]==(7 if name.startswith("progress") else 5)
                physical=json.loads(chosen[name]);identical=chosen[name]==reference[name]
                report["runs"].append(dict(phase=phase,case=name,run=run,raw_sha256=sha256(raw),binary_sha256=sha256(binary),
                    build_receipt_sha256=sha256(output/"build.json"),complete_physical_record_byte_identical_to_frozen_B=identical,
                    retained_checks=physical["checks"],peak_depth_m=physical["peak_depth_m"],reaction_steps=physical["reaction_steps"]))
                if phase=="observed":write_json(output/(name+"-causal-summary.json"),freeze_summary(raw.read_text(),physical))
        report["observed_native_source_archive"]=archive_sources(work,evidence)
        assert all(r["complete_physical_record_byte_identical_to_frozen_B"] for r in report["runs"]),"Observer changed a frozen physical record"
        assert "query_contract_failure" not in report,"Query contracts still incomplete"
        report["status"]="COMPLETE_OBSERVER_IDENTITY_CONFIRMED_ADVERSE_PHYSICS_RETAINED"
        return 0
    except Exception as error:
        report["failure"]=type(error).__name__+": "+str(error);return 2
    finally:
        write_json(evidence/"observer-replay.json",report)
        for key,value in old.items():
            if value is None:os.environ.pop(key,None)
            else:os.environ[key]=value
        print(json.dumps({k:report.get(k) for k in ("status","failure","query_contracts","query_contract_failure")}),flush=True)


if __name__=="__main__":raise SystemExit(main())
