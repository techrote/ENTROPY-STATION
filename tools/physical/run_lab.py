"""Stage the physical laboratory without modifying the shared foundation."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import time
from install_dependencies import install
from native_candidate import install_candidate

ROOT = Path(__file__).resolve().parents[2]
EXCLUDED = {".git",".godot",".physical-stage","__pycache__","artifacts","exports",".pytest_cache",".mypy_cache"}

def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024*1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

def source_identity(source: Path) -> dict:
    result = {"commit":"UNAVAILABLE","tree":"UNAVAILABLE","dirty":True}
    try:
        result["commit"] = subprocess.check_output(["git","-C",str(source),"rev-parse","HEAD"],text=True).strip()
        result["tree"] = subprocess.check_output(["git","-C",str(source),"rev-parse","HEAD^{tree}"],text=True).strip()
        result["dirty"] = bool(subprocess.check_output(["git","-C",str(source),"status","--porcelain"],text=True).strip())
    except (OSError,subprocess.CalledProcessError):
        pass
    return result

def stage_project(destination: Path, version: str, cache: Path|None = None,
                  native_candidate: Path|None = None) -> dict:
    destination = destination.resolve()
    if destination == ROOT or ROOT.is_relative_to(destination) or destination.is_relative_to(ROOT):
        raise ValueError("Stage must be outside the source and its ancestors")
    if destination.exists() and any(destination.iterdir()):
        raise ValueError("Stage destination must be empty: "+str(destination))
    shutil.copytree(ROOT,destination,dirs_exist_ok=True,ignore=lambda _path,names:[n for n in names if n in EXCLUDED])
    manifest = {p.relative_to(destination).as_posix():sha256(p) for p in sorted(destination.rglob("*")) if p.is_file()}
    encoded = (json.dumps(manifest,sort_keys=True,separators=(",",":"))+"\n").encode("utf-8")
    source = source_identity(ROOT)
    source.update(content_sha256=hashlib.sha256(encoded).hexdigest(),file_count=len(manifest))
    (destination/"physical-source-files.json").write_bytes(encoded)
    dependency = install(destination,engine_version=version,cache_dir=cache)
    override = destination/"override.cfg"
    original = override.read_text(encoding="utf-8")
    original += '\n[application]\nrun/main_scene="res://scenes/laboratories/physical/expedition.tscn"\n'
    original += '\n[display]\nwindow/size/window_width_override=1280\nwindow/size/window_height_override=720\n'
    override.write_text(original,encoding="utf-8")
    dependencies = json.loads(Path(dependency["receipt"]).read_text(encoding="utf-8"))
    dependencies["engine_binary_sha256"] = sha256(Path(dependency["engine"]))
    receipt = {"schema_version":2,"source":source,"engine_version":version,"dependencies":dependencies,
               "generated_configuration":{relative:sha256(destination/relative) for relative in
                   ("override.cfg",".godot/extension_list.cfg")},
               "scene":"res://scenes/laboratories/physical/expedition.tscn",
               "disposition":"EXPERIMENTAL_DRAFT_HOLD","created_unix":time.time()}
    if native_candidate is not None:
        receipt["native_candidate"] = install_candidate(destination, dependencies, version, native_candidate)
    (destination/"physical-stage.json").write_text(json.dumps(receipt,indent=2)+"\n",encoding="utf-8")
    return {"project":str(destination),"engine":str(dependency["engine"]),"receipt":receipt}

def run_logged(command: list[str], output: Path, timeout: int = 240, cwd: Path|None = None,
               abort_on_script_error: bool = False) -> dict:
    begin = time.monotonic()
    output.parent.mkdir(parents=True,exist_ok=True)
    timed_out = False
    aborted_script_error = False
    observed = ""
    cursor = 0
    with output.open("wb") as stream:
        options = {"creationflags":subprocess.CREATE_NEW_PROCESS_GROUP} if os.name=="nt" else {"start_new_session":True}
        process = subprocess.Popen(command,stdout=stream,stderr=subprocess.STDOUT,cwd=cwd,**options)
        while True:
            try:
                code = process.wait(timeout=0.1)
                break
            except subprocess.TimeoutExpired:
                if abort_on_script_error:
                    with output.open("rb") as reader:
                        reader.seek(cursor)
                        chunk = reader.read()
                        cursor = reader.tell()
                    observed = (observed[-512:] + chunk.decode("utf-8",errors="replace"))
                    # A GDScript runtime failure can strand SceneTree indefinitely.
                    # Failed scientific assertions use ERROR, not SCRIPT ERROR, and
                    # must finish their cohort to retain every adverse case.
                    aborted_script_error = any(token in observed for token in
                        ("SCRIPT ERROR:", "Parse Error:", "Failed to load script"))
                timed_out = time.monotonic()-begin >= timeout
                if not timed_out and not aborted_script_error:
                    continue
                if os.name=="nt":
                    subprocess.run(["taskkill","/PID",str(process.pid),"/T","/F"],
                        stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30,check=False)
                else:
                    try: os.killpg(process.pid,signal.SIGKILL)
                    except ProcessLookupError: pass
                process.wait(timeout=30)
                code = 124 if timed_out else 125
                break
    log = output.read_text(encoding="utf-8",errors="replace")
    errors = [line for line in log.splitlines() if any(token in line for token in ("ERROR:","Parse Error:","Failed to load script"))]
    return {"command":command,"working_directory":str(cwd) if cwd else None,"returncode":code,
            "process_returncode":process.returncode,"elapsed_s":time.monotonic()-begin,
            "timed_out":timed_out,"aborted_script_error":aborted_script_error,
            "script_errors":errors,"log":output.name}

def record_import_metadata(stage: Path) -> list[dict]:
    receipt = json.loads((stage/"physical-stage.json").read_text(encoding="utf-8"))
    rows = []
    for entry in receipt["dependencies"]["installed_files"]:
        relative = entry["path"]
        if not relative.endswith(".import"): continue
        path = stage/relative
        digest = sha256(path)
        if digest != entry["sha256"]:
            if 'importer="texture"' not in path.read_text(encoding="utf-8"):
                raise ValueError("Unexpected nontexture import metadata change: "+relative)
            rows.append({"path":relative,"upstream_sha256":entry["sha256"],"generated_sha256":digest,
                         "generator_engine_sha256":receipt["dependencies"]["engine_binary_sha256"],
                         "transformation":"Godot texture import metadata regeneration"})
    (stage/"import-metadata-layout.json").write_text(json.dumps(rows,indent=2)+"\n",encoding="utf-8")
    if receipt.get("schema_version")==2:
        relative=".godot/extension_list.cfg"
        registry=stage/relative
        upstream=receipt["generated_configuration"][relative]
        generated=sha256(registry)
        expected=sorted("res://"+entry["path"] for entry in receipt["dependencies"]["installed_files"]
                        if entry["path"].endswith(".gdextension"))
        actual=[line.strip() for line in registry.read_text(encoding="utf-8").splitlines() if line.strip()]
        if len(expected)!=2 or sorted(actual)!=expected:
            raise ValueError("Engine extension registry differs from the two authenticated descriptors")
        ledger=stage/"extension-list-layout.json"
        if generated!=upstream:
            ledger.write_text(json.dumps({"upstream_sha256":upstream,"generated_sha256":generated,
                "generator_engine_sha256":receipt["dependencies"]["engine_binary_sha256"],
                "registered_extension_paths":expected},indent=2)+"\n",encoding="utf-8")
        elif ledger.exists():
            ledger.unlink()
    return rows

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine",default="4.7.2-stable",choices=["4.7.2-stable","4.8-stable"])
    parser.add_argument("--stage",type=Path)
    parser.add_argument("--cache",type=Path)
    parser.add_argument("--native-candidate",type=Path,help="Explicit research package manifest; stock pins remain unchanged")
    parser.add_argument("--headless",action="store_true")
    parser.add_argument("--prepare-only",action="store_true")
    parser.add_argument("--compatibility",action="store_true")
    args,extra = parser.parse_known_args()
    if extra and extra[0]=="--": extra=extra[1:]
    destination = args.stage or Path(tempfile.mkdtemp(prefix="entropy-physical-"))
    prepared = stage_project(destination,args.engine,args.cache,args.native_candidate)
    base = [prepared["engine"],"--path",str(destination)]
    imported = run_logged(base+["--headless","--editor","--import"],destination/"physical-import.log")
    print(json.dumps({"stage":str(destination),"source":prepared["receipt"]["source"],"import":imported}),flush=True)
    if imported["returncode"] or imported["script_errors"]: return 1
    record_import_metadata(destination)
    if args.prepare_only: return 0
    flags = ["--headless"] if args.headless else []
    if args.compatibility: flags += ["--rendering-method","gl_compatibility"]
    return subprocess.call(base+flags+extra)

if __name__=="__main__":
    raise SystemExit(main())
