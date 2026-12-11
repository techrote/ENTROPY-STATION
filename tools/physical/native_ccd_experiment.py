"""Isolated native CCD build/probe; selected dependencies remain unchanged."""
from __future__ import annotations
import argparse, difflib, hashlib, json, os, platform, shutil, subprocess, tarfile, time, tomllib, traceback
from pathlib import Path, PurePosixPath
from install_dependencies import acquire, sha256
from run_lab import ROOT, run_logged, source_identity, stage_project
WRAPPER_COMMIT="7bd25b62de20078419f059e6a157df5ded350902"
RUST_TOOLCHAIN="1.94.0"
CRATES={"2d":"b73d84c8e78f4fbd46fb5c800bbdb15cad6ef2bd517de6a4d31fe60edd838f8d","3d":"033e2edc815d61ab97bd74ed5d1cbea5ebe575218774a7cfedbd3551f0033317"}
SWEEPS_SHA256="c0b9d1b1defea1a0aa1ef839421f4d5de9932c8e849bc56e247115fe8e84d4f9"
FRAGMENT=ROOT/"addons/rapier/experiments/relative-convex-001/sweep_pair.rs.inc"
VERSIONS={"stock-rebuild":"0.36.1-es-stock-rebuild-001","relative-convex":"0.36.1-es-relative-convex-001"}
def write_json(path,value):
    Path(path).parent.mkdir(parents=True,exist_ok=True)
    Path(path).write_text(json.dumps(value,indent=2)+"\n",encoding="utf-8")
def command(argv,label,reports,receipt,cwd=None,timeout=1500):
    row=run_logged([str(x) for x in argv],reports/(label+".log"),timeout=timeout,cwd=cwd)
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
    text=text.replace(marker,replacement)
    marker="/// Fake hook that simply detects if hooks are enabled during CCD."
    if text.count(marker)!=1: raise RuntimeError("Unexpected helper insertion site")
    text=text.replace(marker,fragment+"\n"+marker)
    source.write_bytes(text.encode("utf-8"))
    return original.decode("utf-8"),text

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
        fragment=FRAGMENT.read_text(encoding="utf-8")
        shutil.copyfile(FRAGMENT,reports/"sweep_pair.rs.inc")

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
            if args.mode=="relative-convex": original,modified=apply_pair_patch(sweep,fragment)
            diff="".join(difflib.unified_diff(original.splitlines(True),modified.splitlines(True),
                                             fromfile=name+"/stock/sweeps.rs",tofile=name+"/candidate/sweeps.rs"))
            (reports/(name+".patch")).write_text(diff,encoding="utf-8")
            (reports/(name+"-modified-sweeps.rs")).write_bytes(sweep.read_bytes())
            shutil.copyfile(archive,reports/(name+"-0.36.1.crate"))
            local_sources[name]=source
            receipt["crates"].append({"name":name,"archive":acquired,"original_sweeps_sha256":SWEEPS_SHA256,
                                     "modified_sweeps_sha256":sha256(sweep),
                                     "vcs":json.loads((source/".cargo_vcs_info.json").read_text(encoding="utf-8"))})
        manifest=original_toml.decode("utf-8").replace('version = "0.36.1"','version = "'+version+'"',1)
        manifest+="\n[patch.crates-io]\n"
        for name,path in local_sources.items(): manifest+=name+" = { path = "+json.dumps(str(path))+" }\n"
        (wrapper/"Cargo.toml").write_text(manifest,encoding="utf-8",newline="\n")
        command(["cargo","+"+RUST_TOOLCHAIN,"metadata","--offline","--format-version=1"],"resolve-local-patch",reports,receipt,wrapper)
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
        receipt["source_patch_sha256"]=sha256(FRAGMENT)
        return 0
    except Exception as error:
        receipt["status"]="BUILD_FAILED"
        receipt["failure"]=type(error).__name__+": "+str(error)
        (reports/"build-exception.txt").write_text(traceback.format_exc(),encoding="utf-8")
        return 1
    finally:
        receipt["build_elapsed_s"]=time.monotonic()-start
        write_json(reports/"native-build.json",receipt)
        write_json(work/"native-build.json",receipt)

def probe(args):
    work,reports=args.work.resolve(),args.reports.resolve()
    receipt=json.loads((work/"native-build.json").read_text(encoding="utf-8"))
    if receipt["status"]!="BUILT_AND_IMPORTED_NOT_PHYSICS_QUALIFIED":
        raise RuntimeError("Probe requires a completed native build and editor import")
    stage,engine=Path(receipt["stage"]),Path(receipt["engine"])
    row=run_logged([str(engine),"--headless","--fixed-fps","60","--path",str(stage),
                    "--script","res://tests/physical/engine_collision_adverse.gd"],
                   reports/"native-collision-adverse.log",timeout=240,cwd=stage)
    result_path=stage/"artifacts/physical/engine-collision-adverse-result.json"
    trajectory=stage/"artifacts/physical/engine-collision-adverse-trajectories.json"
    result=json.loads(result_path.read_text(encoding="utf-8")) if result_path.is_file() else {}
    for path in (result_path,trajectory):
        if path.is_file(): shutil.copyfile(path,reports/path.name)
    identity=result.get("metrics",{}).get("identity",{})
    expected=receipt["runtime_plugin_version"]
    actual=identity.get("rapier_version_2d")==expected and identity.get("rapier_version_3d")==expected
    actual=actual and result.get("backend_2d")=="RapierPhysicsServer2D" and result.get("backend_3d")=="RapierPhysicsServer3D"
    complete=bool(result) and actual and not row["timed_out"] and row["returncode"] in (0,1)
    failures=result.get("failures")
    # Expected adverse check failures remain real failures and preserve exit 1.
    # A clean numerical result additionally requires a clean process and log.
    passed=complete and failures==0 and row["returncode"]==0 and not row["script_errors"]
    report={"schema_version":1,"experiment":"relative-convex-001","mode":receipt["mode"],
            "status":"BOUNDED_FIXTURE_PASS_ONLY" if passed else ("ADVERSE_FAIL" if complete else "INCOMPLETE"),
            "disposition":"EXPERIMENTAL_HOLD","run":row,"identity_matches_custom_build":actual,
            "checks":result.get("checks"),"failures":failures,
            "ordinary_slow_contact_m_s":3,"equal_body_speeds_m_s":[3,30,60,180,300],
            "limits":["translation-only convex proxies","equal-mass paired fixture",
                      "no rotating/compound/multi-body qualification","no owner-hardware performance"],
            "fixed_fps_mode":60,"native_build_sha256":sha256(reports/"native-build.json")}
    write_json(reports/"native-qualification.json",report)
    print(json.dumps(report,indent=2))
    return 0 if passed else 1

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action",choices=["build","probe"])
    parser.add_argument("--mode",choices=sorted(VERSIONS),default="relative-convex")
    parser.add_argument("--work",type=Path,required=True)
    parser.add_argument("--reports",type=Path,required=True)
    parser.add_argument("--cache",type=Path)
    parser.add_argument("--engine",choices=["4.7.2-stable","4.8-stable"],default="4.7.2-stable")
    args=parser.parse_args()
    return build(args) if args.action=="build" else probe(args)
if __name__=="__main__": raise SystemExit(main())
