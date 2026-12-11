"""Isolated native CCD build/probe; selected dependencies remain unchanged."""
from __future__ import annotations
import argparse, difflib, hashlib, json, math, os, platform, re, shutil, subprocess, tarfile, time, tomllib, traceback
from pathlib import Path, PurePosixPath
from install_dependencies import acquire, sha256
from run_lab import ROOT, run_logged, source_identity, stage_project
WRAPPER_COMMIT="7bd25b62de20078419f059e6a157df5ded350902"
RUST_TOOLCHAIN="1.94.0"
CRATES={"2d":"b73d84c8e78f4fbd46fb5c800bbdb15cad6ef2bd517de6a4d31fe60edd838f8d","3d":"033e2edc815d61ab97bd74ed5d1cbea5ebe575218774a7cfedbd3551f0033317"}
SWEEPS_SHA256="c0b9d1b1defea1a0aa1ef839421f4d5de9932c8e849bc56e247115fe8e84d4f9"
FRAGMENT=ROOT/"addons/rapier/experiments/relative-convex-001/sweep_pair.rs.inc"
VERSIONS={"stock-rebuild":"0.36.1-es-stock-rebuild-001","relative-convex":"0.36.1-es-relative-convex-001","relative-convex-gap":"0.36.1-es-relative-convex-gap-001",
          "relative-convex-hit-gap":"0.36.1-es-relative-convex-hit-gap-001",
          "relative-convex-hit-gap-all":"0.36.1-es-relative-convex-hit-gap-all-001"}
def write_json(path,value):
    Path(path).parent.mkdir(parents=True,exist_ok=True)
    Path(path).write_text(json.dumps(value,indent=2)+"\n",encoding="utf-8")
def command(argv,label,reports,receipt,cwd=None,timeout=1500):
    print("ES_NATIVE_COMMAND_START "+json.dumps({"label":label,"command":[str(x) for x in argv]}),flush=True)
    row=run_logged([str(x) for x in argv],reports/(label+".log"),timeout=timeout,cwd=cwd)
    print("ES_NATIVE_COMMAND_END "+json.dumps({"label":label,"elapsed_s":row["elapsed_s"],"returncode":row["returncode"]}),flush=True)
    receipt.setdefault("commands",[]).append(row)
    if row["returncode"]!=0: raise RuntimeError(label+" failed; see "+row["log"])
    return (reports/row["log"]).read_text(encoding="utf-8",errors="replace").strip()
def extract_crate(archive,destination,expected_root):
    destination.mkdir(parents=True,exist_ok=True)
    with tarfile.open(archive,"r:gz") as stream:
        for entry in stream.getmembers():
            p=PurePosixPath(entry.name)
            if p.is_absolute() or ".." in p.parts or "\\" in entry.name or ":" in entry.name: raise RuntimeError("Unsafe crate path")
            if not p.parts or p.parts[0]!=expected_root: raise RuntimeError("Unexpected crate root")
            if entry.isdir(): continue
            if not entry.isfile(): raise RuntimeError("Unsupported crate member")
            target=destination.joinpath(*p.parts[1:])
            target.parent.mkdir(parents=True,exist_ok=True)
            with stream.extractfile(entry) as source,target.open("wb") as out: shutil.copyfileobj(source,out)

def apply_pair_patch(source,fragment):
    original=source.read_bytes()
    if hashlib.sha256(original).hexdigest()!=SWEEPS_SHA256: raise RuntimeError("Exact upstream sweep hash mismatch")
    text=original.decode("utf-8")
    marker="        }\n    }\n\n    BodyContinuousResult {\n"
    if text.count(marker)!=1: raise RuntimeError("Unexpected sweep insertion site")
    replacement="""        }
        if let Some(hit_fraction) = entropy_relative_convex_bullet_fraction(
            handle, *ch1, &fast, &start, &end, bodies, colliders, hooks,
            dt, linear_slop, fraction, pseudo_mode,
        ) {
            fraction = hit_fraction;
        }
    }

    BodyContinuousResult {
"""
    if "dispatcher: &dyn QueryDispatcher" in fragment:
        replacement=replacement.replace("bodies, colliders, hooks,","bodies, colliders, hooks, dispatcher,")
    text=text.replace(marker,replacement)
    marker="/// Fake hook that simply detects if hooks are enabled during CCD."
    if text.count(marker)!=1: raise RuntimeError("Unexpected helper insertion site")
    text=text.replace(marker,fragment+"\n"+marker)
    source.write_bytes(text.encode("utf-8"))
    return original.decode("utf-8"),text

def apply_explicit_ccd_activation(source,dimension,reports):
    # Each source is authenticated by its original crate SHA and this exact file witness.
    specs=[["src/dynamics/ccd/ccd_solver.rs","0543f497406c6d404b6b214d42333532bfe97fc07180da2c946d196d60b7fee8",None,"                rb.ccd.ccd_active = moving_fast;\n                ccd_active = ccd_active || moving_fast;","                // ENTROPY experiment: explicitly requested CCD also sweeps\n                // below the stock half-thickness activation threshold.\n                let selected = moving_fast || rb.ccd.ccd_enabled;\n                rb.ccd.ccd_active = selected;\n                ccd_active = ccd_active || selected;"],["src/pipeline/physics_pipeline/substep.rs",None,"913cc7ac7458fb6091d8f3396143ad0746758369","                // The staged solver's body writeback already computed the post-solve CCD flags;\n                // a serial walk is only needed when that verdict is unavailable (multibodies).\n                // NOTE: don't include forces — the solver already integrated them into the velocities.\n                let ccd_active = match self.staged_solver.post_solve_ccd_active {\n                    Some(any_active) => any_active,\n                    None => ccd_solver.update_ccd_active_flags(\n                        islands,\n                        bodies,\n                        integration_parameters.dt,\n                        false,\n                    ),\n                };","                // ENTROPY experiment: recompute post-solve eligibility so the\n                // staged solver's cached fast-motion-only verdict cannot omit\n                // awake dynamic bodies with explicitly enabled full CCD.\n                // Forces are already integrated; this deliberately adds a scan.\n                let ccd_active = ccd_solver.update_ccd_active_flags(\n                    islands,\n                    bodies,\n                    integration_parameters.dt,\n                    false,\n                );"]]
    rows=[]
    for relative,expected_sha256,expected_blob,old,new in specs:
        path=source/relative
        original=path.read_bytes()
        original_sha=hashlib.sha256(original).hexdigest()
        blob=hashlib.sha1(b"blob "+str(len(original)).encode("ascii")+b"\0"+original).hexdigest()
        if expected_sha256 and original_sha!=expected_sha256:
            raise RuntimeError("Activation source SHA mismatch: "+relative)
        if expected_blob and blob!=expected_blob:
            raise RuntimeError("Activation source Git blob mismatch: "+relative)
        text=original.decode("utf-8")
        if text.count(old)!=1:
            raise RuntimeError("Activation patch site changed: "+relative)
        modified=text.replace(old,new,1)
        path.write_bytes(modified.encode("utf-8"))
        label="rapier"+dimension+"-"+path.stem
        (reports/(label+".patch")).write_text("".join(difflib.unified_diff(
            text.splitlines(True),modified.splitlines(True),fromfile="stock/"+relative,
            tofile="candidate/"+relative)),encoding="utf-8")
        (reports/(label+"-modified.rs")).write_bytes(path.read_bytes())
        rows.append({"source":relative,"original_sha256":original_sha,"original_git_blob":blob,
                     "modified_sha256":sha256(path)})
    return rows

def verify_lock_delta(before,after):
    def registry(packages):
        return {(p["name"],p["version"]):p for p in packages if p["name"] not in ("godot-rapier","rapier2d","rapier3d")}
    old,new=registry(before["package"]),registry(after["package"])
    if old!=new: raise RuntimeError("Transitive registry lock changed beyond two explicit local Rapier sources")
    for name in ("rapier2d","rapier3d"):
        selected=[p for p in after["package"] if p["name"]==name]
        if len(selected)!=1 or selected[0]["version"]!="0.36.1" or "source" in selected[0]:
            raise RuntimeError("Expected explicit local source: "+name)

def build(args):
    work,reports=args.work.resolve(),args.reports.resolve()
    if work==ROOT or ROOT.is_relative_to(work) or work.is_relative_to(ROOT):
        raise ValueError("Disposable native work must be outside the checkout")
    if work.exists() and any(work.iterdir()): raise ValueError("Native work directory must be empty")
    work.mkdir(parents=True,exist_ok=True)
    reports.mkdir(parents=True,exist_ok=True)
    receipt={"schema_version":1,"experiment":"relative-convex-001","mode":args.mode,
             "status":"BUILDING","disposition":"EXPERIMENTAL_HOLD","source":source_identity(ROOT),
             "wrapper_commit":WRAPPER_COMMIT,"profile":"dev opt-level=1 debug=0","commands":[],
             "host":platform.platform(),"host_image":os.environ.get("ImageVersion"),
             "libclang_path":os.environ.get("LIBCLANG_PATH"),"owner_hardware_qualified":False}
    start=time.monotonic()
    try:
        version=VERSIONS[args.mode]+"-godot"+args.engine.replace("-stable","").replace(".","-")
        receipt["runtime_plugin_version"]=version
        receipt["rustc"]=command(["rustc","+"+RUST_TOOLCHAIN,"--version","--verbose"],"rustc",reports,receipt)
        receipt["cargo"]=command(["cargo","+"+RUST_TOOLCHAIN,"--version","--verbose"],"cargo",reports,receipt)
        prepared=stage_project(work/"evaluation",args.engine,args.cache)
        stage=Path(prepared["project"])
        engine=Path(prepared["engine"])
        receipt["stage"]=str(stage)
        receipt["engine"]=str(engine)
        receipt["engine_sha256"]=sha256(engine)
        receipt["engine_version"]=prepared["receipt"]["dependencies"]["engine_version"]
        wrapper=work/"wrapper"
        wrapper.mkdir()
        if args.engine=="4.7.2-stable":
            checked=command([engine,"--headless","--path",stage,"--editor","--import"],"prebuild-script-import",reports,receipt,timeout=240)
            if receipt["commands"][-1]["script_errors"] or "panicked at" in checked:
                raise RuntimeError("Fixture import failed before native compilation")
        command(["git","init"],"source-init",reports,receipt,wrapper)
        command(["git","config","core.autocrlf","false"],"source-eol",reports,receipt,wrapper)
        command(["git","fetch","--depth=1","https://github.com/appsinacup/godot-rapier-physics.git",WRAPPER_COMMIT],"source-fetch",reports,receipt,wrapper)
        command(["git","checkout","--detach","FETCH_HEAD"],"source-checkout",reports,receipt,wrapper)
        observed=command(["git","rev-parse","HEAD"],"source-identity",reports,receipt,wrapper)
        if observed!=WRAPPER_COMMIT: raise RuntimeError("Wrapper commit mismatch")
        receipt["wrapper_tree"]=command(["git","rev-parse","HEAD^{tree}"],"source-tree",reports,receipt,wrapper)
        original_lock=(wrapper/"Cargo.lock").read_bytes()
        original_toml=(wrapper/"Cargo.toml").read_bytes()
        before=tomllib.loads(original_lock.decode("utf-8"))
        command(["cargo","+"+RUST_TOOLCHAIN,"fetch","--locked"],"fetch-locked",reports,receipt,wrapper)
        receipt["original_cargo_lock_sha256"]=hashlib.sha256(original_lock).hexdigest()
        (reports/"Cargo.original.lock").write_bytes(original_lock)
        (reports/"wrapper-original-LICENSE").write_bytes((wrapper/"LICENSE").read_bytes())
        local_sources={}
        receipt["crates"]=[]
        fragment_names={"relative-convex-gap":"sweep_pair_gap.rs.inc",
                        "relative-convex-hit-gap":"sweep_pair_hit_gap.rs.inc",
                        "relative-convex-hit-gap-all":"sweep_pair_hit_gap.rs.inc"}
        selected_fragment=FRAGMENT.with_name(fragment_names.get(args.mode,FRAGMENT.name))
        fragment=selected_fragment.read_text(encoding="utf-8")
        shutil.copyfile(selected_fragment,reports/"sweep_pair.rs.inc")

        for dimension,checksum in CRATES.items():
            name="rapier"+dimension
            asset={"name":name+"-0.36.1.crate","sha256":checksum,
                   "url":"https://static.crates.io/crates/"+name+"/"+name+"-0.36.1.crate"}
            archive,acquired=acquire(asset,Path(args.cache or work/"cache")/"native-crates")
            source=work/"sources"/name
            extract_crate(archive,source,name+"-0.36.1")
            sweep=source/"src/dynamics/ccd/sweeps.rs"
            if sha256(sweep)!=SWEEPS_SHA256: raise RuntimeError("Pinned sweep content differs")
            original=sweep.read_text(encoding="utf-8")
            modified=original
            if args.mode!="stock-rebuild": original,modified=apply_pair_patch(sweep,fragment)
            activation_sources=apply_explicit_ccd_activation(source,dimension,reports) if args.mode=="relative-convex-hit-gap-all" else []
            diff="".join(difflib.unified_diff(original.splitlines(True),modified.splitlines(True),
                                             fromfile=name+"/stock/sweeps.rs",tofile=name+"/candidate/sweeps.rs"))
            (reports/(name+".patch")).write_text(diff,encoding="utf-8")
            (reports/(name+"-modified-sweeps.rs")).write_bytes(sweep.read_bytes())
            shutil.copyfile(archive,reports/(name+"-0.36.1.crate"))
            local_sources[name]=source
            receipt["crates"].append({"name":name,"archive":acquired,"original_sweeps_sha256":SWEEPS_SHA256,
                                     "modified_sweeps_sha256":sha256(sweep),"activation_sources":activation_sources,
                                     "vcs":json.loads((source/".cargo_vcs_info.json").read_text(encoding="utf-8"))})
        manifest=original_toml.decode("utf-8").replace('version = "0.36.1"','version = "'+version+'"',1)
        manifest+="\n[patch.crates-io]\n"
        for name,path in local_sources.items(): manifest+=name+" = { path = "+json.dumps(str(path))+" }\n"
        (wrapper/"Cargo.toml").write_text(manifest,encoding="utf-8",newline="\n")
        metadata_text=command(["cargo","+"+RUST_TOOLCHAIN,"metadata","--offline","--format-version=1","--features","single-dim2,single-dim3"],"resolve-local-patch",reports,receipt,wrapper)
        metadata_start=metadata_text.find('{"packages"')
        if metadata_start<0: raise RuntimeError("Cargo metadata JSON missing")
        metadata=json.JSONDecoder().raw_decode(metadata_text[metadata_start:])[0]
        parry_pins={"parry2d":"fe1ba500175e957aaa27ddc92290ec8ff503d73331365443660816d6302e2a31",
                    "parry3d":"7b626edc0b497dba4bdf6e1e0797895294ed9f61dac2bd28cb5d34d37ad2ca7e"}
        receipt["parry_sweep_sources"]=[]
        for name,checksum in parry_pins.items():
            candidates=[p for p in metadata["packages"] if p["name"]==name and p["version"]=="0.31.1"]
            if len(candidates)!=1: raise RuntimeError("Unexpected Parry package resolution")
            package=Path(candidates[0]["manifest_path"]).parent
            archive=package.parents[2]/"cache"/package.parent.name/(name+"-0.31.1.crate")
            sweep=package/"src/query/sweep_toi/sweep_toi.rs"
            if sha256(archive)!=checksum or sha256(sweep)!="29ea7906d88e10c2853888979cf47df008ab09dd52f4191c58b905736d078479":
                raise RuntimeError("Parry crate/source authentication failed: "+name)
            shutil.copyfile(archive,reports/archive.name)
            shutil.copyfile(sweep,reports/(name+"-sweep_toi.rs"))
            receipt["parry_sweep_sources"].append({"name":name,"version":"0.31.1","archive_sha256":checksum,
                "sweep_sha256":sha256(sweep),"source_commit_witness":"3383f51cbbe9af70565427e7a66c605e1557c1fc",
                "vcs":json.loads((package/".cargo_vcs_info.json").read_text(encoding="utf-8"))})
        resolved=(wrapper/"Cargo.lock").read_bytes()
        verify_lock_delta(before,tomllib.loads(resolved.decode("utf-8")))
        (reports/"Cargo.resolved.lock").write_bytes(resolved)
        (reports/"Cargo.candidate.toml").write_text(manifest,encoding="utf-8")
        receipt["resolved_cargo_lock_sha256"]=hashlib.sha256(resolved).hexdigest()
        receipt["transitive_registry_lock_unchanged"]=True
        target={"Linux":"x86_64-unknown-linux-gnu","Windows":"x86_64-pc-windows-msvc"}[platform.system()]
        receipt["target"]=target
        receipt["features"]=["serde-serialize","parallel","api-custom"]
        receipt["api_generator_engine_sha256"]=sha256(engine)
        os.environ.update(GDRUST_GODOT_BIN=str(engine),CARGO_PROFILE_DEV_DEBUG="0",CARGO_PROFILE_DEV_OPT_LEVEL="1",CARGO_BUILD_JOBS="2")
        receipt["native_files"]=[]

        for dimension in ("2d","3d"):
            features="serde-serialize,parallel,single-dim"+dimension[0]+",api-custom"
            command(["cargo","+"+RUST_TOOLCHAIN,"build","--locked","--offline","--target",target,"--features",features],
                    "build-"+dimension,reports,receipt,wrapper,timeout=1800)
            filename="libgodot_rapier.so" if platform.system()=="Linux" else "godot_rapier.dll"
            binary=wrapper/"target"/target/"debug"/filename
            if not binary.is_file(): raise RuntimeError("Native output absent: "+str(binary))
            suffix=".so" if platform.system()=="Linux" else ".dll"
            installed=list((stage/"addons"/("godot-rapier"+dimension)/"bin").rglob("*"+suffix))
            if len(installed)!=2: raise RuntimeError("Expected exactly runtime/editor host libraries")
            for destination in installed:
                old_hash=sha256(destination)
                shutil.copyfile(binary,destination)
                receipt["native_files"].append({"path":destination.relative_to(stage).as_posix(),
                    "stock_sha256":old_hash,"candidate_sha256":sha256(destination),"bytes":destination.stat().st_size,
                    "dimension":dimension,"profile":"dev","register_docs":False})
        # This derived receipt explicitly invalidates any stock archive-only claim.
        staged_receipt=json.loads((stage/"physical-stage.json").read_text(encoding="utf-8"))
        staged_receipt["experimental_native_override"]={"experiment":receipt["experiment"],"mode":args.mode,
            "runtime_plugin_version":version,"native_files":receipt["native_files"],"disposition":"UNQUALIFIED_HOLD"}
        write_json(stage/"physical-stage.json",staged_receipt)
        imported=command([engine,"--headless","--path",stage,"--editor","--import"],"candidate-editor-import",reports,receipt,timeout=240)
        if receipt["commands"][-1]["script_errors"] or "panicked at" in imported:
            raise RuntimeError("Candidate editor import reported errors")
        receipt["status"]="BUILT_AND_IMPORTED_NOT_PHYSICS_QUALIFIED"
        receipt["source_patch_sha256"]=sha256(selected_fragment)
        receipt["ccd_geometry_policy"]="positive physical gap of 0.1 times allowed linear error, TOI proxy only" if "gap" in args.mode else "unmodified Parry target separation"
        receipt["true_geometry_hit_confirmation"]=args.mode in ("relative-convex-hit-gap","relative-convex-hit-gap-all")
        receipt["explicit_ccd_below_fast_threshold"]=args.mode=="relative-convex-hit-gap-all"
        return 0
    except Exception as error:
        receipt["status"]="BUILD_FAILED"
        receipt["failure"]=type(error).__name__+": "+str(error)
        trace=traceback.format_exc()
        (reports/"build-exception.txt").write_text(trace,encoding="utf-8")
        print("ES_NATIVE_BUILD_FAILURE "+json.dumps({"failure":receipt["failure"],"traceback":trace}),flush=True)
        return 1
    finally:
        receipt["build_elapsed_s"]=time.monotonic()-start
        write_json(reports/"native-build.json",receipt)
        write_json(work/"native-build.json",receipt)

def physics_override(original, values):
    lines=original.splitlines()
    result=[]
    remaining=dict(values)
    in_physics=False
    found=False
    for line in lines:
        if line.strip().startswith("[") and line.strip().endswith("]"):
            if in_physics:
                result.extend(key+"="+json.dumps(value) for key,value in remaining.items())
                remaining.clear()
            in_physics=line.strip()=="[physics]"
            found=found or in_physics
        if in_physics and "=" in line and not line.lstrip().startswith(";"):
            key=line.split("=",1)[0].strip()
            if key in remaining:
                result.append(key+"="+json.dumps(remaining.pop(key)))
                continue
        result.append(line)
    if remaining:
        if not in_physics: result.append("[physics]")
        result.extend(key+"="+json.dumps(value) for key,value in remaining.items())
    if not found and not values: raise RuntimeError("Missing physics configuration")
    return "\n".join(result)+"\n"

def scenario_summary(scenario):
    a,b=scenario["trajectory_a"],scenario["trajectory_b"]
    count=min(len(a),len(b))
    overlaps=scenario.get("sampled_shape_overlap_m",[])
    if len(overlaps)!=count:
        raise RuntimeError("Missing actual shape-overlap samples")
    hz=scenario["physics_hz"]
    first_contact=next((i for i in range(count) if a[i]["contacts"] or b[i]["contacts"]),None)
    settled=None
    if first_contact is not None:
        for i in range(first_contact,count):
            rest=range(i,count)
            if all(overlaps[j]<=0.005 and max(sum(x*x for x in a[j]["velocity_m_s"])**0.5,
                sum(x*x for x in b[j]["velocity_m_s"])**0.5)<=0.01 for j in rest):
                settled=(a[i]["tick"]-a[first_contact]["tick"])/hz
                break
    selected=set(range(min(4,count)))
    if overlaps:
        peak_index=max(range(count),key=lambda i:overlaps[i])
        selected.update(range(max(0,peak_index-1),min(count,peak_index+3)))
    selected.update(range(max(0,count-3),count))
    trace=[{"tick":a[i]["tick"],"overlap_m":overlaps[i],"a":a[i],"b":b[i]} for i in sorted(selected)]
    result={k:v for k,v in scenario.items() if k not in ("trajectory_a","trajectory_b","sampled_shape_overlap_m","events_a","events_b")}
    result.update(last_overlap_m=overlaps[-1] if overlaps else None,
        tail_max_overlap_m=max(overlaps[-max(1,round(0.1*hz)):]) if overlaps else None,
        settled_after_first_contact_s=settled,settling_observation_censored=first_contact is not None and settled is None,
        observation_interval_s=(a[-1]["tick"]-a[0]["tick"])/hz if count>1 else 0,
        first_contact_tick=a[first_contact]["tick"] if first_contact is not None else None,
        selected_trajectory=trace)
    return result

def evaluate_case(args,profile):
    work,report_root=args.work.resolve(),args.reports.resolve()
    receipt=json.loads((work/"native-build.json").read_text(encoding="utf-8"))
    if receipt["status"]!="BUILT_AND_IMPORTED_NOT_PHYSICS_QUALIFIED":
        raise RuntimeError("Probe requires completed native build and editor import")
    label=profile["label"]
    reports=report_root if label=="baseline" else report_root/"matrix"/label
    reports.mkdir(parents=True,exist_ok=True)
    stage,engine=Path(receipt["stage"]),Path(receipt["engine"])
    result_path=stage/"artifacts/physical/engine-collision-adverse-result.json"
    trajectory_path=stage/"artifacts/physical/engine-collision-adverse-trajectories.json"
    for path in (result_path,trajectory_path):
        path.unlink(missing_ok=True)
    override=stage/"override.cfg"
    original=override.read_bytes()
    hz=profile.get("physics_hz",60)
    frequency=profile.get("frequency",30.0)
    settings={"common/physics_ticks_per_second":hz,
              "rapier/solver/contact_natural_frequency":frequency,
              "rapier/solver/contact_damping_ratio":10.0}
    overrides=physics_override(original.decode("utf-8"),settings).encode("utf-8")
    override.write_bytes(overrides)
    environment=dict(profile.get("environment",{}))
    saved={key:value for key,value in os.environ.items() if key.startswith("ES_CCD_")}
    for key in saved: os.environ.pop(key,None)
    os.environ.update(environment)
    try:
        row=run_logged([str(engine),"--headless","--fixed-fps",str(hz),"--path",str(stage),
                        "--script","res://tests/physical/engine_collision_adverse.gd"],
                       reports/"native-collision-adverse.log",timeout=240,cwd=stage)
    finally:
        override.write_bytes(original)
        for key in list(os.environ):
            if key.startswith("ES_CCD_"): os.environ.pop(key,None)
        os.environ.update(saved)
    result=json.loads(result_path.read_text(encoding="utf-8")) if result_path.is_file() else {}
    trajectory=json.loads(trajectory_path.read_text(encoding="utf-8")) if trajectory_path.is_file() else {}
    for path in (result_path,trajectory_path):
        if path.is_file(): shutil.copyfile(path,reports/path.name)
    metrics=result.get("metrics",{})
    identity=metrics.get("identity",{})
    expected=receipt["runtime_plugin_version"]
    actual=identity.get("rapier_version_2d")==expected and identity.get("rapier_version_3d")==expected
    actual=actual and result.get("backend_2d")=="RapierPhysicsServer2D" and result.get("backend_3d")=="RapierPhysicsServer3D"
    configuration=metrics.get("physics_hz")==hz and metrics.get("contact_natural_frequency")==frequency and metrics.get("contact_damping_ratio")==10.0
    unexpected=[line for line in row["script_errors"] if "ERROR: ES moving CCD:" not in line]
    complete=bool(result) and bool(trajectory) and actual and configuration and not row["timed_out"] and row["returncode"] in (0,1) and not unexpected
    failures=result.get("failures")
    passed=complete and failures==0 and row["returncode"]==0 and not row["script_errors"]
    summaries=[scenario_summary(s) for s in trajectory.get("scenarios",[])]
    report={"schema_version":1,"experiment":"relative-convex-001","mode":receipt["mode"],
            "status":"BOUNDED_FIXTURE_PASS_ONLY" if passed else ("ADVERSE_FAIL" if complete else "INCOMPLETE"),
            "disposition":"EXPERIMENTAL_HOLD","run":row,"identity_matches_custom_build":actual,
            "configuration_matches":configuration,"unexpected_errors":unexpected,"profile":profile,
            "checks":result.get("checks"),"failures":failures,"metrics":metrics,
            "settings":settings,"generated_override_sha256":hashlib.sha256(overrides).hexdigest(),
            "baseline_override_sha256":hashlib.sha256(original).hexdigest(),
            "limits":["translation-only convex proxies","equal-mass paired fixture",
                      "no rotating/compound/multi-body qualification","no owner-hardware performance",
                      "nonround swept-chord metric is an inscribed-sphere lower bound; sampled shape depth is exact"],
            "fixed_fps_mode":hz,"native_build_sha256":sha256(work/"native-build.json"),
            "scenarios":summaries}
    write_json(reports/"native-qualification.json",report)
    # Full trajectories and per-step metrics remain in the artifact; short
    # selected traces make a failed native case inspectable in the job log.
    displayed=dict(report)
    displayed["scenarios"]=[{k:v for k,v in scenario.items() if k!="selected_trajectory"} for scenario in summaries]
    print("ES_NATIVE_CASE "+json.dumps(displayed,separators=(",",":")),flush=True)
    return report

def probe(args):
    report=evaluate_case(args,{"label":"baseline","physics_hz":60,"frequency":30.0})
    return 0 if report["status"]=="BOUNDED_FIXTURE_PASS_ONLY" else 1

def matrix_profiles():
    profiles=[]
    for frequency in (30.0,60.0,120.0,240.0,1000.0):
        profiles.append({"label":"round-frequency-"+str(int(frequency)),"physics_hz":60,"frequency":frequency,
                         "environment":{"ES_CCD_OBSERVE_S":"1.0"}})
    for hz in (120,240):
        profiles.append({"label":"round-rate-"+str(hz),"physics_hz":hz,"frequency":30.0,
                         "environment":{"ES_CCD_OBSERVE_S":"1.0"}})
    for clearance in (0.00025,0.00075,0.0015):
        for angle in (0.0,math.pi/4):
            profiles.append({"label":"round-near-"+str(clearance)+"-angle-"+str(round(angle,5)),
                "physics_hz":60,"frequency":30.0,
                "environment":{"ES_CCD_OBSERVE_S":"1.0","ES_CCD_NEAR_CLEARANCE_M":str(clearance),
                               "ES_CCD_APPROACH_ANGLE_RAD":str(angle)}})
    nominal=[
        ("actor-capsule",100.0,0.32,1.8,0.64,4.5,"capsule"),
        ("utility-broadside",2400.0,1.8,2.0,5.4,12.0,"box"),
        ("cutter-broadside",1900.0,1.2,1.6,8.4,28.0,"box"),
    ]
    for name,mass,radius,height,depth,speed,geometry in nominal:
        for hz in (60,120,240):
            profiles.append({"label":name+"-"+str(hz),"physics_hz":hz,"frequency":30.0,
                "environment":{"ES_CCD_OBSERVE_S":"1.0","ES_CCD_MASS_KG":str(mass),
                    "ES_CCD_RADIUS_M":str(radius),"ES_CCD_HEIGHT_M":str(height),"ES_CCD_DEPTH_M":str(depth),
                    "ES_CCD_SPEEDS":str(speed),"ES_CCD_GEOMETRY":geometry}})
    return profiles

def probe_matrix(args):
    reports=[]
    for profile in matrix_profiles():
        reports.append(evaluate_case(args,profile))
    result={"schema_version":1,"disposition":"EXPERIMENTAL_HOLD","cases":len(reports),
        "complete_cases":sum(r["status"]!="INCOMPLETE" for r in reports),
        "failed_cases":sum(r["status"]!="BOUNDED_FIXTURE_PASS_ONLY" for r in reports),
        "rows":[{k:r[k] for k in ("profile","status","checks","failures","configuration_matches")} for r in reports],
        "selected_backend_changed":False,"owner_hardware_qualified":False}
    write_json(args.reports.resolve()/"native-matrix.json",result)
    print("ES_NATIVE_MATRIX "+json.dumps(result,separators=(",",":")),flush=True)
    return 0 if result["failed_cases"]==0 else 1

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action",choices=["build","probe","probe-matrix"])
    parser.add_argument("--mode",choices=sorted(VERSIONS),default="relative-convex")
    parser.add_argument("--work",type=Path,required=True)
    parser.add_argument("--reports",type=Path,required=True)
    parser.add_argument("--cache",type=Path)
    parser.add_argument("--engine",choices=["4.7.2-stable","4.8-stable"],default="4.7.2-stable")
    args=parser.parse_args()
    if args.action=="build": return build(args)
    return probe(args) if args.action=="probe" else probe_matrix(args)
if __name__=="__main__": raise SystemExit(main())
