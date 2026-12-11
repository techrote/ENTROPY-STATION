"""Build source-authenticated, opt-in collision005 Godot native packages.

The selected application dependencies are never changed. Each package contains
distinct runtime/export and documentation-enabled editor libraries in both
dimensions and is consumed only through an explicit native-candidate manifest.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import time
import tomllib
import traceback

from install_dependencies import acquire, sha256
from native_ccd_experiment import (
    CRATES, WRAPPER_COMMIT, RUST_TOOLCHAIN, apply_pair_patch,
    apply_explicit_ccd_activation, extract_crate,
)
from native_collision_005 import apply_capsule_parallel_patch, apply_swept_index_patch
from native_lazy_index_005 import apply_lazy_swept_index_patch
from native_compatibility_005 import command, acquire_engine, write_json, apply_godot48_contract
from native_candidate import collect_rust_runtime_notices
from native_api_provenance import capture_api_inputs
from native_momentum_005 import apply_momentum_patch, MODES as MOMENTUM_MODES
from run_lab import ROOT, source_identity

MODES = ("stock-rebuild", "hit-gap-all", "capsule", "capsule-bvh", "capsule-bvh-lazy")
PARRY3D = "7b626edc0b497dba4bdf6e1e0797895294ed9f61dac2bd28cb5d34d37ad2ca7e"


def verify_local_lock(original: bytes, resolved: bytes, local_names: set[str]):
    before, after = (tomllib.loads(value.decode())["package"] for value in (original, resolved))
    excluded = local_names | {"godot-rapier"}
    old = {p["name"] + "@" + p["version"]: p for p in before if p["name"] not in excluded}
    new = {p["name"] + "@" + p["version"]: p for p in after if p["name"] not in excluded}
    if old != new:
        raise RuntimeError("Unrelated transitive registry lock changed")
    for name in local_names:
        selected = [p for p in after if p["name"] == name]
        expected = "0.31.1" if name == "parry3d" else "0.36.1"
        if len(selected) != 1 or selected[0]["version"] != expected or "source" in selected[0]:
            raise RuntimeError("Expected one authenticated local native source: " + name)


def prepare_sources(work: Path, output: Path, cache: Path, mode: str,
                    momentum_mode: str = "stock", cooperative_bvh_join: bool = False,
                    empty_contact_recycle: bool = False, relative_rotation: bool = False,
                    gap_continuation: bool = False, capsule_support: bool = False,
                    capsule_empty_scope: bool = False, ccd_spin_transport: bool = False,
                    ccd_empty_cache: bool = False):
    """Authenticate original archives, extract disposable sources and patch independently."""
    sources, derivations = {}, []
    if (relative_rotation or gap_continuation) and mode != "capsule-bvh":
        raise ValueError("Rotational/gap candidates require the exact eager capsule-BVH predecessor")
    if capsule_support and (not empty_contact_recycle or mode not in ("capsule", "capsule-bvh", "capsule-bvh-lazy")):
        raise ValueError("Capsule support requires parallel capsule source and the explicit empty-manifold correction")
    if capsule_empty_scope and not (empty_contact_recycle and capsule_support):
        raise ValueError("Capsule empty scope requires explicit empty recycling and narrowed capsule support")
    if ccd_spin_transport and momentum_mode not in ("state-v1", "state-joints-v1", "state-v2", "state-joints-v2"):
        raise ValueError("CCD spin transport requires an authenticated native angular-state mode")
    if ccd_empty_cache and not (mode == "capsule-bvh" and momentum_mode == "state-joints-v2"
            and cooperative_bvh_join and empty_contact_recycle and capsule_support
            and capsule_empty_scope and ccd_spin_transport and not relative_rotation and not gap_continuation):
        raise ValueError("CCD empty-cache prototype A requires the complete selected D047 predecessor without rotational/continuation experiments")
    for dimension, checksum in CRATES.items():
        name = "rapier" + dimension
        archive, acquired = acquire({"name":name+"-0.36.1.crate", "sha256":checksum,
            "url":"https://static.crates.io/crates/"+name+"/"+name+"-0.36.1.crate"}, cache / "native-crates")
        source = work / "sources" / name
        if source.exists():
            raise RuntimeError("Native source directory already exists; choose an empty work directory")
        extract_crate(archive, source, name+"-0.36.1")
        derivation = {"crate":name,"archive":acquired,"patches":[],
                      "vcs":json.loads((source/".cargo_vcs_info.json").read_text())}
        shutil.copy2(archive, output / archive.name)
        if mode != "stock-rebuild":
            import difflib
            sweep = source / "src/dynamics/ccd/sweeps.rs"
            fragment = ROOT / "addons/rapier/experiments/relative-convex-001/sweep_pair_hit_gap.rs.inc"
            before, after = apply_pair_patch(sweep, fragment.read_text())
            (output/(name+"-predecessor-sweeps.patch")).write_text("".join(difflib.unified_diff(
                before.splitlines(True),after.splitlines(True),fromfile="stock/sweeps.rs",tofile="hit-gap-all/sweeps.rs")))
            derivation["patches"].append({"predecessor_fragment_sha256":sha256(fragment),
                                        "activation":apply_explicit_ccd_activation(source,dimension,output)})
            if mode in ("capsule-bvh", "capsule-bvh-lazy"):
                derivation["patches"].append(apply_swept_index_patch(source,output,dimension))
                if mode == "capsule-bvh-lazy":
                    derivation["patches"].append(apply_lazy_swept_index_patch(source,output,dimension))
        if momentum_mode != "stock":
            derivation["patches"].append(apply_momentum_patch(source, momentum_mode, output / (name+"-momentum")))
        if cooperative_bvh_join:
            from native_bvh_join_005 import apply_cooperative_bvh_join
            derivation["patches"].append(apply_cooperative_bvh_join(source, output, dimension))
        if empty_contact_recycle:
            from native_contact_recycle_005 import apply_empty_contact_recycle
            derivation["patches"].append(apply_empty_contact_recycle(source, output, dimension))
        if dimension == "3d" and capsule_support:
            from native_capsule_support_005 import apply_capsule_feature_refresh
            derivation["patches"].append(apply_capsule_feature_refresh(source, output))
        if capsule_empty_scope:
            from native_capsule_empty_scope_005 import apply_capsule_empty_scope
            derivation["patches"].append(apply_capsule_empty_scope(source, output, dimension))
        if dimension == "3d" and relative_rotation:
            from native_rotation_005 import apply_rotating_relative_sweep
            derivation["patches"].append(apply_rotating_relative_sweep(source, output))
        if dimension == "3d" and gap_continuation:
            from native_gap_continuation_005 import apply_gap_continuation
            derivation["patches"].append(apply_gap_continuation(source, output, dimension))
        if ccd_spin_transport:
            from native_ccd_momentum_005 import apply_ccd_momentum_transport
            derivation["patches"].append(apply_ccd_momentum_transport(source, output / (name+"-ccd-spin")))
        if ccd_empty_cache:
            from native_ccd_empty_cache_005 import apply_ccd_empty_cache_invalidation
            derivation["patches"].append(apply_ccd_empty_cache_invalidation(source, output / (name+"-ccd-empty-cache")))
        sources[name] = source
        derivations.append(derivation)
    if mode in ("capsule", "capsule-bvh", "capsule-bvh-lazy"):
        archive, acquired = acquire({"name":"parry3d-0.31.1.crate", "sha256":PARRY3D,
            "url":"https://static.crates.io/crates/parry3d/parry3d-0.31.1.crate"},cache/"native-crates")
        source = work/"sources/parry3d"
        extract_crate(archive,source,"parry3d-0.31.1")
        shutil.copy2(archive,output/archive.name)
        sources["parry3d"] = source
        parry_patches = [apply_capsule_parallel_patch(source, output)]
        if capsule_support:
            from native_capsule_support_005 import apply_capsule_speculative_support
            parry_patches.append(apply_capsule_speculative_support(source, output))
        derivations.append({"crate":"parry3d","archive":acquired,
            "vcs":json.loads((source/".cargo_vcs_info.json").read_text()),
            "patches":parry_patches})
    for name, source in sources.items():
        shutil.copy2(source/"Cargo.toml", output/(name+"-source-Cargo.toml"))
        for license_name in ("LICENSE", "LICENSE-APACHE", "LICENSE-MIT"):
            if (source/license_name).exists():
                shutil.copy2(source/license_name,output/(name+"-"+license_name))
    return sources, derivations


def native_source_inventory(sources, wrapper):
    """Bind actual crate and wrapper Rust sources, beyond intended selector names."""
    inventory = {}
    for name, root in sorted({**sources, "godot-rapier-wrapper": wrapper}.items()):
        files = [p for p in root.rglob("*.rs") if not any(part in ("target", ".git") for part in p.relative_to(root).parts)]
        files.extend(p for p in (root / "Cargo.toml", root / "Cargo.lock") if p.is_file())
        inventory[name] = [{"path":p.relative_to(root).as_posix(),"bytes":p.stat().st_size,"sha256":sha256(p)}
                           for p in sorted(files)]
    return inventory


def build(args):
    if args.symbols and args.profile != "release":
        raise ValueError("Symbol diagnostics require the explicit release profile")
    work, output, cache = args.work.resolve(), args.output.resolve(), args.cache.resolve()
    if work == ROOT or ROOT.is_relative_to(work) or work.is_relative_to(ROOT):
        raise ValueError("Disposable native work must be outside checkout")
    if work.exists() and any(work.iterdir()):
        raise ValueError("Native work directory must be empty")
    if output.exists() and (output/"native-candidate.json").exists():
        raise ValueError("Completed native packages are immutable")
    work.mkdir(parents=True,exist_ok=True)
    output.mkdir(parents=True,exist_ok=True)
    host = {"Linux":"linux","Windows":"windows"}[platform.system()]
    target = {"linux":"x86_64-unknown-linux-gnu","windows":"x86_64-pc-windows-msvc"}[host]
    identifier = "es-collision-"+args.mode+"-005-godot"+args.engine.removesuffix("-stable").replace(".","-")
    if args.momentum_mode != "stock":
        identifier += "-momentum-" + args.momentum_mode
    if args.symbols:
        identifier += "-symbols"
    if args.cooperative_bvh_join:
        identifier += "-cooperative-join"
    if args.empty_contact_recycle:
        identifier += "-empty-recycle"
    if args.relative_rotation:
        identifier += "-rotation3d"
    if args.gap_continuation:
        identifier += "-gap-continuation3d"
    if args.capsule_support:
        identifier += "-capsule-support3d"
    if args.capsule_empty_scope:
        identifier += "-capsule-empty-scope"
    if args.ccd_spin_transport:
        identifier += "-ccd-spin-transport3d"
    if args.ccd_empty_cache:
        if args.engine != "4.7.2-stable":
            raise ValueError("CCD empty-cache prototype A wrapper scope requires Godot4.7.2")
        identifier += "-ccd-empty-cache3d"
    version = "0.36.1-"+identifier
    receipt = {"schema_version":1,"mission":"ES-PHYSICAL-BACKEND-RENAISSANCE-005",
        "candidate_id":identifier,"status":"BUILDING","disposition":"EXPERIMENTAL_DRAFT_HOLD",
        "source":source_identity(ROOT),"host":platform.platform(),"target":target,"profile":args.profile,
        "mode":args.mode,"momentum_mode":args.momentum_mode,"wrapper_commit":WRAPPER_COMMIT,"engine_version":args.engine,
        "builder_source_sha256":sha256(Path(__file__)),"debug_symbols_requested":args.symbols,
        "runtime_version":version,"native_physics_source_changed":args.mode!="stock-rebuild" or args.momentum_mode!="stock" or args.empty_contact_recycle or args.relative_rotation or args.gap_continuation or args.capsule_support or args.capsule_empty_scope or args.ccd_spin_transport or args.ccd_empty_cache,
        "native_scheduling_changed":args.cooperative_bvh_join,
        "empty_contact_recycle":args.empty_contact_recycle,"relative_rotation_3d":args.relative_rotation,
        "gap_continuation_3d":args.gap_continuation,
        "capsule_support_3d":args.capsule_support,
        "capsule_empty_scope":args.capsule_empty_scope,"ccd_spin_transport_3d":args.ccd_spin_transport,
        "ccd_empty_cache_invalidation_3d":args.ccd_empty_cache,
        "editor_documentation_enabled":True,"selected_backend_changed":False,"owner_hardware_qualified":False}
    started=time.monotonic()
    try:
        receipt["rustc"]=command(["rustc","+"+RUST_TOOLCHAIN,"--version","--verbose"],"rustc",output,receipt)
        receipt["cargo"]=command(["cargo","+"+RUST_TOOLCHAIN,"--version","--verbose"],"cargo",output,receipt)
        receipt["rust_standard_library_notices"]=collect_rust_runtime_notices(output/"toolchain-notices",receipt["rustc"],RUST_TOOLCHAIN)
        engine, engine_archive=acquire_engine(args.engine,cache,host)
        receipt["engine_archive"]=engine_archive
        receipt["engine_binary_sha256"]=sha256(engine)
        api=output/"generated-api";api.mkdir()
        command([engine,"--headless","--dump-extension-api","--dump-gdextension-interface"],"dump-api",output,receipt,api)
        receipt["generated_api"]={"json_sha256":sha256(api/"extension_api.json"),
            "interface_sha256":sha256(api/"gdextension_interface.h"),
            "header":json.loads((api/"extension_api.json").read_text())["header"]}
        wrapper=work/"wrapper";wrapper.mkdir()
        command(["git","init"],"source-init",output,receipt,wrapper)
        command(["git","config","core.autocrlf","false"],"source-eol",output,receipt,wrapper)
        command(["git","fetch","--depth=1","https://github.com/appsinacup/godot-rapier-physics.git",WRAPPER_COMMIT],"source-fetch",output,receipt,wrapper)
        command(["git","checkout","--detach","FETCH_HEAD"],"source-checkout",output,receipt,wrapper)
        if command(["git","rev-parse","HEAD"],"source-identity",output,receipt,wrapper)!=WRAPPER_COMMIT:
            raise RuntimeError("Wrapper source identity mismatch")
        receipt["wrapper_tree"]=command(["git","rev-parse","HEAD^{tree}"],"source-tree",output,receipt,wrapper)
        if args.engine == "4.8-stable":
            receipt["wrapper_api_adaptation"]=apply_godot48_contract(wrapper,output)
        original_lock=(wrapper/"Cargo.lock").read_bytes();original_manifest=(wrapper/"Cargo.toml").read_bytes()
        (output/"Cargo.original.lock").write_bytes(original_lock)
        (output/"Cargo.original.toml").write_bytes(original_manifest)
        receipt["original_cargo_lock_sha256"]=sha256(output/"Cargo.original.lock")
        command(["cargo","+"+RUST_TOOLCHAIN,"fetch","--locked"],"fetch-original-locked",output,receipt,wrapper)
        sources, receipt["native_source_derivation"]=prepare_sources(work,output,cache,args.mode,
            momentum_mode=args.momentum_mode,cooperative_bvh_join=args.cooperative_bvh_join,
            empty_contact_recycle=args.empty_contact_recycle,relative_rotation=args.relative_rotation,
            gap_continuation=args.gap_continuation,capsule_support=args.capsule_support,
            capsule_empty_scope=args.capsule_empty_scope,ccd_spin_transport=args.ccd_spin_transport,
            ccd_empty_cache=args.ccd_empty_cache)
        manifest=original_manifest.decode().replace('version = "0.36.1"','version = "'+version+'"',1)
        manifest+='\n[patch.crates-io]\n'+''.join(name+' = { path = '+json.dumps(str(path))+' }\n' for name,path in sources.items())
        (wrapper/"Cargo.toml").write_text(manifest,encoding="utf-8",newline="\n")
        command(["cargo","+"+RUST_TOOLCHAIN,"metadata","--offline","--format-version=1","--features","single-dim2,single-dim3,api-custom"],"resolve-native-sources",output,receipt,wrapper)
        resolved=(wrapper/"Cargo.lock").read_bytes()
        verify_local_lock(original_lock,resolved,set(sources))
        (output/"Cargo.resolved.lock").write_bytes(resolved)
        (output/"Cargo.candidate.toml").write_text(manifest,encoding="utf-8")
        receipt["resolved_cargo_lock_sha256"]=sha256(output/"Cargo.resolved.lock")
        receipt["unrelated_registry_lock_unchanged"]=True
        cargo_home=Path(os.environ.get("CARGO_HOME",Path.home()/".cargo"))
        receipt["crate_archives"]=[]
        for package in tomllib.loads(original_lock.decode())["package"]:
            if not str(package.get("source","")).startswith("registry+"):continue
            filename=package["name"]+"-"+package["version"]+".crate"
            matching=[p for p in (cargo_home/"registry/cache").glob("*/"+filename) if sha256(p)==package["checksum"]]
            if not matching:raise RuntimeError("Unauthenticated original registry archive: "+filename)
            receipt["crate_archives"].append({"name":package["name"],"version":package["version"],"sha256":package["checksum"],"bytes":matching[0].stat().st_size})
        shutil.copy2(wrapper/"LICENSE",output/"wrapper-LICENSE")
        (output/"wrapper.patch").write_text(command(["git","diff","HEAD","--","Cargo.toml","Cargo.lock"],"wrapper-delta",output,receipt,wrapper))
        target_cache = args.target_cache.resolve() if args.target_cache else wrapper / "target"
        if target_cache == ROOT or target_cache.is_relative_to(ROOT):
            raise ValueError("Native target cache must be outside the checkout")
        os.environ.update(GDRUST_GODOT_BIN=str(engine),CARGO_BUILD_JOBS=str(args.jobs),
                          CARGO_TARGET_DIR=str(target_cache),CARGO_INCREMENTAL="0")
        if args.symbols:
            os.environ.update(CARGO_PROFILE_RELEASE_DEBUG="1",CARGO_PROFILE_RELEASE_STRIP="none")
        if args.profile=="dev":os.environ.update(CARGO_PROFILE_DEV_DEBUG="0",CARGO_PROFILE_DEV_OPT_LEVEL="1")
        source_inventory = native_source_inventory(sources, wrapper)
        write_json(output / "native-source-inventory.json", source_inventory)
        receipt["native_source_inventory"] = {"path":"native-source-inventory.json",
            "sha256":sha256(output / "native-source-inventory.json"),
            "files":sum(len(rows) for rows in source_inventory.values()),
            "verified_before_and_after_build":False}
        receipt["environment"]={key:os.environ.get(key) for key in ("GDRUST_GODOT_BIN","LIBCLANG_PATH","CARGO_BUILD_JOBS","CARGO_TARGET_DIR","CARGO_INCREMENTAL","CARGO_PROFILE_DEV_DEBUG","CARGO_PROFILE_DEV_OPT_LEVEL","CARGO_PROFILE_RELEASE_DEBUG","CARGO_PROFILE_RELEASE_STRIP","RUSTFLAGS")}
        files=[];receipt["feature_unions"]=[]
        for dimension in ("2d","3d"):
            for role in ("runtime","editor"):
                features=["serde-serialize","parallel","single-dim"+dimension[0],"api-custom"]
                if role=="editor":features.append("register-docs")
                flags=["--release"] if args.profile=="release" else []
                label=dimension+"-"+role;feature=",".join(features)
                command(["cargo","+"+RUST_TOOLCHAIN,"tree","--locked","--offline","-e","features","--features",feature],"features-"+label,output,receipt,wrapper)
                receipt["feature_unions"].append({"dimension":dimension,"role":role,"features":features})
                command(["cargo","+"+RUST_TOOLCHAIN,"build","--locked","--offline","--target",target,"--features",feature]+flags,"build-"+label,output,receipt,wrapper,timeout=5400)
                filename="libgodot_rapier.so" if host=="linux" else "godot_rapier.dll"
                binary=target_cache/target/("release" if args.profile=="release" else "debug")/filename
                destination=output/"binaries"/dimension/role/filename;destination.parent.mkdir(parents=True,exist_ok=True)
                shutil.copy2(binary,destination)
                files.append({"dimension":dimension,"role":role,"path":destination.relative_to(output).as_posix(),"sha256":sha256(destination),"bytes":destination.stat().st_size})
                if args.symbols and host=="windows":
                    pdb=binary.with_suffix(".pdb")
                    if not pdb.is_file():raise RuntimeError("Requested matching PDB was not produced: "+str(pdb))
                    saved=output/"symbols"/dimension/role/pdb.name;saved.parent.mkdir(parents=True,exist_ok=True)
                    shutil.copy2(pdb,saved)
                    receipt.setdefault("debug_symbols",[]).append({"dimension":dimension,"role":role,
                        "path":saved.relative_to(output).as_posix(),"sha256":sha256(saved),"bytes":saved.stat().st_size,
                        "binary_sha256":sha256(destination),"scope":"Only the accompanying rebuilt DLL; not symbols for upstream stock DLL"})
                receipt["native_files"]=files.copy();write_json(output/"native-build-progress.json",receipt)
        if (wrapper/"Cargo.lock").read_bytes()!=resolved:raise RuntimeError("Build changed resolved lock")
        if native_source_inventory(sources, wrapper) != source_inventory:
            raise RuntimeError("Actual native/wrapper Rust source changed during the four-library build")
        receipt["native_source_inventory"]["verified_before_and_after_build"] = True
        receipt["actual_generated_api_inputs"]=capture_api_inputs(engine,target_cache,
            output/"Cargo.original.lock",output/"generated-api-inputs",target,args.profile,
            receipt["engine_binary_sha256"])
        receipt.update(status="BUILT_NOT_QUALIFIED",elapsed_s=time.monotonic()-started)
        write_json(output/"native-build.json",receipt)
        source_files=[{"path":p.relative_to(output).as_posix(),"sha256":sha256(p),"bytes":p.stat().st_size}
            for p in sorted(output.rglob("*")) if p.is_file() and "binaries" not in p.parts and "symbols" not in p.parts and p.suffix not in (".log",) and not p.name.startswith("native-build")]
        candidate={"schema_version":1,"candidate_id":identifier,"engine_version":args.engine,"platform":host,
            "runtime_version":version,"disposition":"EXPERIMENTAL_DRAFT_HOLD","status":"BUILT_NOT_QUALIFIED",
            "native_physics_source_changed":receipt["native_physics_source_changed"],"wrapper_commit":WRAPPER_COMMIT,
            "native_scheduling_changed":args.cooperative_bvh_join,
            "empty_contact_recycle":args.empty_contact_recycle,"relative_rotation_3d":args.relative_rotation,
            "gap_continuation_3d":args.gap_continuation,
            "capsule_support_3d":args.capsule_support,
            "capsule_empty_scope":args.capsule_empty_scope,"ccd_spin_transport_3d":args.ccd_spin_transport,
        "ccd_empty_cache_invalidation_3d":args.ccd_empty_cache,
            "native_source_inventory":receipt["native_source_inventory"],
            "build_receipt":{"path":"native-build.json","sha256":sha256(output/"native-build.json")},
            "files":files,"source_files":source_files}
        write_json(output/"native-candidate.json",candidate)
        print("ES_NATIVE_COLLISION005_CANDIDATE "+json.dumps({"manifest":str(output/"native-candidate.json"),"files":files}),flush=True)
        return 0
    except Exception as error:
        receipt.update(status="BUILD_FAILED",failure=type(error).__name__+": "+str(error),traceback=traceback.format_exc())
        print(receipt["traceback"],flush=True)
        return 1
    finally:
        if not (output/"native-candidate.json").exists():
            receipt["elapsed_s"]=time.monotonic()-started;write_json(output/"native-build.json",receipt)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode",choices=MODES,default="capsule-bvh")
    parser.add_argument("--momentum-mode",choices=MOMENTUM_MODES,default="stock",help="Independently selected native momentum experiment; original f32 angular failures remain HOLD")
    parser.add_argument("--engine",choices=["4.7.2-stable","4.8-stable"],default="4.7.2-stable")
    parser.add_argument("--work",type=Path,required=True);parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--cache",type=Path,required=True);parser.add_argument("--jobs",type=int,default=1)
    parser.add_argument("--profile",choices=["dev","release"],default="release")
    parser.add_argument("--symbols",action="store_true",help="Separate native diagnostic build with matching PDB/DWARF; never symbolize a different DLL")
    parser.add_argument("--cooperative-bvh-join",action="store_true",
                        help="Opt in to the independent native deferred-optimizer scheduling correction")
    parser.add_argument("--empty-contact-recycle",action="store_true",
                        help="Independently recheck uncertified empty contact manifolds after relative movement")
    parser.add_argument("--relative-rotation",action="store_true",
                        help="Opt-in 3D actual-Sweep rotational admission; eager capsule-BVH only")
    parser.add_argument("--gap-continuation",action="store_true",
                        help="Experimental 3D query-shell continuation; separate numerical qualification required")
    parser.add_argument("--capsule-support",action="store_true",
                        help="3D certified speculative capsule support and incomplete-feature refresh; requires empty-contact-recycle")
    parser.add_argument("--capsule-empty-scope",action="store_true",
                        help="Restrict empty recycling to 3D capsule pairs and restore original 2D/other-shape policy; requires capsule-support")
    parser.add_argument("--ccd-spin-transport",action="store_true",
                        help="Transport validated per-body world spin across internal CCD pose clamps; requires native angular-state mode")
    parser.add_argument("--ccd-empty-cache",action="store_true",
                        help="Experimental A: invalidate truly empty contact caches after actual internal CCD clamps; requires complete selected D047 recipe")
    parser.add_argument("--target-cache",type=Path,
                        help="Reuse a compiler target directory outside the checkout; builds must be sequential")
    return build(parser.parse_args())


if __name__=="__main__":raise SystemExit(main())
