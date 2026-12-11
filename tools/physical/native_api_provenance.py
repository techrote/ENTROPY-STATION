"""Retain the exact JSON inputs consumed by pinned godot-rust 0.5.5.

The bindings use extension_api.json *with documentation*. Their FFI generator
uses the authenticated prebuilt interface JSON through Godot 4.7, and dumps the
actual engine interface for newer minors. No bindgen/Clang input is involved.
This helper compares retained Cargo OUT_DIR inputs and never rebuilds physics.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tomllib

from native_candidate import checked_file, digest, read_json


def locked_member(lock: dict, name: str, version: str, member: str, cargo_home: Path) -> tuple[bytes, dict]:
    packages=[p for p in lock["package"] if p["name"]==name]
    if len(packages)!=1 or packages[0]["version"]!=version:
        raise ValueError("API provenance helper requires the authenticated pinned "+name+" "+version)
    package=packages[0]
    prefix=name+"-"+version
    candidates=list((cargo_home/"registry/cache").glob("*/"+prefix+".crate"))
    matching=[p for p in candidates if digest(p)==package["checksum"]]
    if not matching:
        raise ValueError("Authenticated API-generator crate archive absent: "+prefix)
    path=prefix+"/"+member
    with tarfile.open(matching[0],"r:gz") as archive:
        entry=archive.getmember(path)
        if not entry.isfile() or entry.size>32*1024*1024:
            raise ValueError("Invalid locked API source member: "+path)
        stream=archive.extractfile(entry)
        if stream is None:
            raise ValueError("Locked API source member cannot be read: "+path)
        data=stream.read()
    return data,{"crate":name,"version":version,"archive_sha256":package["checksum"],
                 "member":member,"member_sha256":hashlib.sha256(data).hexdigest(),"bytes":len(data)}


def capture_api_inputs(engine: Path, target_root: Path, original_lock: Path, output: Path,
                       target: str, profile: str, expected_engine_sha256: str,
                       cargo_home: Path|None=None) -> dict:
    """Capture after the native builds, before finalizing a new package receipt.

    output must be fresh. An already completed package instead uses the CLI,
    which creates a separate supplement tied to its immutable manifest/build.
    target_root is Cargo's actual target directory, including an explicit cache.
    """
    engine=engine.resolve();target_root=target_root.resolve();output=output.resolve()
    if digest(engine)!=expected_engine_sha256:
        raise ValueError("API-dump engine differs from the native build identity")
    if output.exists() and any(output.iterdir()):
        raise ValueError("API provenance output must be fresh")
    output.mkdir(parents=True,exist_ok=True)
    cargo_home=(cargo_home or Path(os.environ.get("CARGO_HOME",Path.home()/".cargo"))).resolve()
    lock=tomllib.loads(original_lock.read_text(encoding="utf-8"))
    prebuilt,prebuilt_source=locked_member(lock,"gdextension-api","0.5.1","src/gdextension_interface.json",cargo_home)
    selector,selector_source=locked_member(lock,"godot-bindings","0.5.5","src/godot_exe.rs",cargo_home)
    (output/"pinned-godot-bindings-godot_exe.rs").write_bytes(selector)
    if b"--dump-extension-api-with-docs" not in selector or b"prebuilt_max_supported_minor" not in selector:
        raise ValueError("Pinned API selection implementation changed")
    maximum=max(int(v) for v in re.findall(rb'"since"\s*:\s*"4\.(\d+)"',prebuilt))
    engine_dump=output/"engine-dump";engine_dump.mkdir()
    command=[str(engine),"--headless","--dump-extension-api-with-docs","--dump-gdextension-interface-json"]
    result=subprocess.run(command,cwd=engine_dump,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=90)
    (output/"engine-dump.log").write_text(result.stdout,encoding="utf-8")
    if result.returncode:
        raise ValueError("Actual engine API dump failed; retained engine-dump.log")
    classes=engine_dump/"extension_api.json"
    interface=engine_dump/"gdextension_interface.json"
    header=json.loads(classes.read_text(encoding="utf-8"))["header"]
    if header["version_major"]!=4:
        raise ValueError("Pinned godot-rust provenance helper only supports Godot 4")
    use_prebuilt=header["version_minor"]<=maximum
    selected=prebuilt if use_prebuilt else interface.read_bytes()
    selected_path=output/"selected-gdextension-interface.json"
    selected_path.write_bytes(selected)
    api_hash=digest(classes);ffi_hash=digest(selected_path)
    build_root=target_root/target/("release" if profile=="release" else "debug")/"build"
    class_inputs=sorted(build_root.glob("godot-*/out/extension_api.json"))
    ffi_inputs=sorted(build_root.glob("godot-ffi-*/out/gdextension_interface.json"))
    if not class_inputs or not any(p.parent.parent.name.startswith("godot-ffi-") for p in class_inputs):
        raise ValueError("Actual godot-core/godot-ffi Cargo OUT_DIR inputs are required")
    observed=[]
    for path in class_inputs:
        actual=digest(path)
        if actual!=api_hash:
            raise ValueError("Retained Cargo class API differs from the exact engine dump: "+str(path))
        observed.append({"path":path.relative_to(target_root).as_posix(),"sha256":actual,"kind":"class_api_with_documentation"})
    if not use_prebuilt and not ffi_inputs:
        raise ValueError("Newer engine requires the actual Cargo FFI JSON input witness")
    for path in ffi_inputs:
        actual=digest(path)
        if actual!=ffi_hash:
            raise ValueError("Retained Cargo FFI API differs from the selected source: "+str(path))
        observed.append({"path":path.relative_to(target_root).as_posix(),"sha256":actual,"kind":"ffi_interface"})
    generated=[]
    for directory in sorted(build_root.glob("godot-ffi-*/out")):
        for path in sorted(directory.glob("*.rs")):
            destination=output/"cargo-generated"/directory.parent.name/path.name
            destination.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(path,destination)
            generated.append({"cargo_path":path.relative_to(target_root).as_posix(),
                              "retained_path":destination.relative_to(output).as_posix(),"sha256":digest(destination)})
    if not generated:
        raise ValueError("Generated Rust FFI/table output is absent")
    report={"schema_version":1,"status":"GENERATED_INPUTS_MATCH","disposition":"EXPERIMENTAL_DRAFT_HOLD",
            "capture_tool_sha256":digest(Path(__file__)),
            "physical_qualification":False,"native_binaries_modified":False,"engine_binary_sha256":expected_engine_sha256,
            "engine_dump_command":command,"header":header,"cargo_target":target,"cargo_profile":profile,
            "class_api_with_documentation_sha256":api_hash,"selected_interface_sha256":ffi_hash,
            "engine_interface_sha256":digest(interface),"prebuilt_maximum_minor":maximum,
            "selected_interface_kind":"authenticated_prebuilt_crate" if use_prebuilt else "actual_engine_dump",
            "prebuilt_interface_source":prebuilt_source,"pinned_selector_source":selector_source,
            "actual_cargo_input_witnesses":observed,"retained_generated_rust":generated,
            "scope":"Exact generated API inputs and FFI tables; source/identity evidence, not physical qualification"}
    report["files"]={p.relative_to(output).as_posix():{"sha256":digest(p),"bytes":p.stat().st_size}
                     for p in sorted(output.rglob("*")) if p.is_file()}
    (output/"api-input-provenance.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    return report


def main() -> int:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package",type=Path,required=True,help="Existing immutable native package directory")
    parser.add_argument("--engine-executable",type=Path,required=True)
    parser.add_argument("--target-dir",type=Path,required=True,help="Actual retained Cargo target directory")
    parser.add_argument("--output",type=Path,required=True,help="Fresh separate provenance supplement")
    parser.add_argument("--cargo-home",type=Path)
    args=parser.parse_args()
    package=args.package.resolve();output=args.output.resolve()
    if output==package or output.is_relative_to(package) or package.is_relative_to(output):
        raise ValueError("Completed native packages are immutable; use a separate supplement directory")
    manifest_path=package/"native-candidate.json"
    manifest=read_json(manifest_path)
    receipt=manifest["build_receipt"]
    build_path=checked_file(package,receipt["path"],receipt["sha256"])
    build=read_json(build_path)
    for row in manifest["files"]+manifest["source_files"]:
        checked_file(package,row["path"],row["sha256"],row["bytes"])
    result=capture_api_inputs(args.engine_executable,args.target_dir,package/"Cargo.original.lock",output,
                              build["target"],build["profile"],build["engine_binary_sha256"],args.cargo_home)
    binding={"schema_version":1,"scope":"Separate derivation supplement; original manifest/build/native bytes remain unchanged",
             "candidate_id":manifest["candidate_id"],"original_manifest_sha256":digest(manifest_path),
             "original_build_sha256":digest(build_path),"native_files":manifest["files"],
             "api_input_provenance_sha256":digest(output/"api-input-provenance.json"),
             "source":build["source"],"status":result["status"]}
    (output/"native-api-supplement.json").write_text(json.dumps(binding,indent=2)+"\n",encoding="utf-8")
    print(json.dumps(binding,indent=2),flush=True)
    return 0


if __name__=="__main__":
    raise SystemExit(main())
