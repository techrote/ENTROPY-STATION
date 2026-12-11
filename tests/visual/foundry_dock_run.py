"""Bounded actual authoring-dock and EditorPlugin qualification in isolated projects."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "presentation" / "exhibition"))
from run_checks import run
from source_identity import snapshot_source

PROBE_FILES = ["foundry_dock_harness.gd", "foundry_dock_render.gd", "foundry_dock_editor_probe.gd"]
PROJECT = """config_version=5
[application]
config/name="Entropy Authoring Dock Qualification"
config/features=PackedStringArray("4.7", "Forward Plus")
[display]
window/size/viewport_width=720
window/size/viewport_height=1080
[rendering]
renderer/rendering_method="forward_plus"
renderer/rendering_method.mobile="forward_plus"
"""
PLUGINS = """[editor_plugins]
enabled=PackedStringArray("res://addons/entropy_authoring/plugin.cfg", "res://addons/foundry_probe/plugin.cfg")
"""
PROBE_CONFIG = """[plugin]
name="Foundry Qualification Automation"
description="Isolated qualification-only control driver."
author="ENTROPY STATION"
version="1"
script="plugin.gd"
"""

def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()

def make_project(path: Path, renderer: bool, editor: bool) -> dict:
    path.mkdir(parents=True, exist_ok=False)
    mappings = []
    def copy(source: Path, relative: Path) -> None:
        target = path / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
        mappings.append({"source":source.relative_to(ROOT).as_posix(),
                         "destination":relative.as_posix(), "sha256":digest(target), "bytes":target.stat().st_size})
    for source in sorted((ROOT / "addons" / "entropy_authoring").glob("*")):
        if source.is_file() and source.suffix in {".gd", ".cfg", ".uid"}:
            copy(source,source.relative_to(ROOT))
    for source in sorted((ROOT / "content" / "architecture" / "ossuary_conduit").glob("*")):
        if source.is_file():
            copy(source,source.relative_to(ROOT))
    for source in sorted((ROOT / "content" / "architecture" / "shared").glob("ossuary_conduit_vista.png*")):
        if source.is_file():
            copy(source,source.relative_to(ROOT))
    if renderer:
        for source in sorted((ROOT / "presentation" / "layered").rglob("*")):
            if source.is_file() and (source.name in {"layered_environment.gd", "manifest_guard.gd", "layer_material.gd"} or "shaders" in source.parts):
                copy(source,source.relative_to(ROOT))
    for name in PROBE_FILES:
        copy(ROOT / "tests" / "visual" / name,Path("tests/visual") / name)
    (path / "project.godot").write_text(PROJECT + (PLUGINS if editor else ""),encoding="utf-8")
    if editor:
        plugin = path / "addons" / "foundry_probe"
        plugin.mkdir()
        copy(ROOT / "tests" / "visual" / "foundry_dock_editor_probe.gd",Path("addons/foundry_probe/plugin.gd"))
        (plugin / "plugin.cfg").write_text(PROBE_CONFIG,encoding="utf-8")
    return {"project":str(path), "editor_plugins_enabled":editor,
            "compositor_present":renderer, "project_godot_sha256":digest(path/"project.godot"),
            "copied_authenticated_files":mappings,
            "qualification_plugin_cfg":PROBE_CONFIG if editor else None}

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--modes", nargs="+", choices=["runtime","editor","standalone","editor-scroll"],
                        default=["runtime","editor","standalone"])
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True,exist_ok=True)
    scratch = ROOT / "out" / "foundry-dock-projects"
    scratch.mkdir(parents=True,exist_ok=True)
    (ROOT / "out" / ".gdignore").touch()
    source_start = snapshot_source(ROOT)
    project_settings_before = digest(ROOT / "project.godot")
    receipt = {"schema_version":1, "suite":"foundry-dock-controls-and-editor",
               "source_start":source_start, "tests":[], "isolated_projects":[],
               "shared_project_godot_sha256":project_settings_before,
               "hardware_acceptance":False,
               "classification":"Actual Godot Forward+ software Vulkan viewport and EditorPlugin qualification",
               "requested_components":args.modes}
    version = subprocess.check_output([args.godot,"--version"],text=True,timeout=30).strip()
    receipt["engine_version"] = version
    if not version.startswith("4.7.2.stable"):
        raise RuntimeError("Expected authenticated shared-baseline Godot 4.7.2")
    for mode in args.modes:
        project = scratch / mode
        if project.exists():
            raise RuntimeError("Qualification requires fresh isolated projects: "+str(project))
        manifest = make_project(project,renderer=mode!="standalone",editor=mode!="runtime")
        receipt["isolated_projects"].append(manifest)
        result_dir = output / mode
        result_dir.mkdir()
        (result_dir / "isolated-source.json").write_text(json.dumps(manifest,indent=2)+"\n",encoding="utf-8")
        clean_env = os.environ.copy()
        clean_env.pop("ES_FOUNDRY_PROBE_ACTIVE",None)
        clean_env["ES_FOUNDRY_EVIDENCE_DIR"] = str(result_dir)
        preset = [sys.executable,str(ROOT/"addons/entropy_authoring/apply_import_presets.py"),
                  "--project",str(project),"--output",str(result_dir/"import-presets.json")]
        receipt["tests"].append(run(preset,mode+"-presets",output,120,clean_env))
        imported = run([args.godot,"--headless","--editor","--import","--audio-driver","Dummy","--path",str(project)],
                       mode+"-import",output,240,clean_env)
        receipt["tests"].append(imported)
        if not imported["passed"]:
            continue
        command = [args.godot,"--audio-driver","Dummy","--path",str(project),
                   "--rendering-method","forward_plus","--rendering-driver","vulkan"]
        if mode == "runtime":
            command += ["--resolution","720x1080","--script","tests/visual/foundry_dock_render.gd"]
        else:
            command += ["--editor","--resolution","1920x1080","--position","0,0"]
            clean_env["ES_FOUNDRY_PROBE_ACTIVE"] = "1"
            clean_env["ES_FOUNDRY_MODE"] = mode
        receipt["tests"].append(run(command,mode+"-controls",output,240,clean_env))
        report_path = result_dir / "dock-result.json"
        if report_path.exists():
            data = json.loads(report_path.read_text(encoding="utf-8"))
            valid_report = not data["failures"] and data["checks"] >= ({"standalone":15,"editor-scroll":25}.get(mode,50))
            if mode != "runtime":
                valid_report = valid_report and data["editor_hint"] is True
            receipt["tests"].append({"name":mode+"-receipt","passed":valid_report,
                                      "checks":data["checks"],"failures":data["failures"],
                                      "editor_hint":data["editor_hint"]})
        else:
            receipt["tests"].append({"name":mode+"-receipt","passed":False,"reason":"Missing control receipt"})
    source_end = snapshot_source(ROOT)
    receipt["source_end"] = source_end
    unchanged = (source_start["canonical_source_clean"] and source_end["canonical_source_clean"]
                 and source_start["source_commit"] == source_end["source_commit"]
                 and source_start["source_tree"] == source_end["source_tree"]
                 and source_start["canonical_inventory_sha256"] == source_end["canonical_inventory_sha256"]
                 and digest(ROOT/"project.godot") == project_settings_before)
    receipt["tests"].append({"name":"shared-source-and-project-unchanged","passed":unchanged})
    receipt["status"] = "PASS" if all(t["passed"] for t in receipt["tests"]) else "FAIL"
    (output/"qualification.json").write_text(json.dumps(receipt,indent=2)+"\n",encoding="utf-8")
    print(json.dumps({"status":receipt["status"],"tests":receipt["tests"]}))
    return 0 if receipt["status"] == "PASS" else 1

if __name__ == "__main__":
    raise SystemExit(main())
