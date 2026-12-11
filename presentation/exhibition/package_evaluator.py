"""Build a self-contained visual evaluator from an authenticated, qualified checkout.

Uses the official Godot executable and project resources; no export-template
download is required. The copied layout is exercised with that executable.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import stat
import subprocess
import sys
import zipfile

from bootstrap_tools import ROOT, install_godot, sha256
from source_identity import snapshot_source, require_clean
from portable_launcher_probe import probe_launcher

ERROR = re.compile(r"^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:)", re.MULTILINE)
INCLUDE = {"addons", "art_source", "content", "core", "docs", "gameplay",
           "presentation", "scenes", "schemas", "simulation", "tests", "tools"}
ROOT_FILES = {"project.godot", "README.md", "AGENTS.md", "LICENSE_STATUS.md",
              "dependencies.lock.json", "LICENSE", "LICENSE.md"}
SKIP_PARTS = {".git", ".github", ".godot", "__pycache__", ".pytest_cache",
              "out", "build", "node_modules"}
SCENE = "res://scenes/laboratories/visual/exhibition.tscn"
BENCHMARK = "res://presentation/telemetry/exhibition_benchmark.gd"

def command_output(command, cwd=ROOT, timeout=120):
    return subprocess.check_output(command, cwd=cwd, text=True, timeout=timeout).strip()

def write_json(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")

def copy_project(project, commit):
    objects = {}
    for record in subprocess.check_output(["git", "ls-tree", "-rz", commit], cwd=ROOT).split(b"\0"):
        if record:
            prefix, name = record.split(b"\t", 1)
            mode, kind, sha = prefix.decode().split()
            objects[name.decode()] = (mode, kind, sha)
    copied = []
    selected = []
    for name in objects:
        path = Path(name)
        if any(part in SKIP_PARTS for part in path.parts):
            continue
        if path.parts[0] not in INCLUDE and name not in ROOT_FILES:
            continue
        if path.parts[:3] == ("presentation", "exhibition", "evidence"):
            continue
        if objects[name][0] == "120000" or objects[name][1] != "blob" or (ROOT / path).is_symlink():
            raise RuntimeError("Project symlinks must be reviewed before distribution: " + name)
        selected.append(name)
    # Read canonical Git bytes in one batch, including on autocrlf Windows hosts.
    batch = subprocess.Popen(["git", "cat-file", "--batch"], cwd=ROOT,
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    try:
        for name in selected:
            mode, kind, sha = objects[name]
            batch.stdin.write((sha + "\n").encode()); batch.stdin.flush()
            header = batch.stdout.readline().decode().split()
            if len(header) != 3 or header[:2] != [sha, "blob"]:
                raise RuntimeError("Could not read authenticated Git object for " + name)
            remaining = int(header[2])
            target = project / name
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("wb") as dest:
                while remaining:
                    chunk = batch.stdout.read(min(1024 * 1024, remaining))
                    if not chunk: raise RuntimeError("Truncated Git object: " + name)
                    dest.write(chunk); remaining -= len(chunk)
            if batch.stdout.read(1) != b"\n":
                raise RuntimeError("Malformed Git batch separator")
            target.chmod(int(mode, 8) & 0o777)
            copied.append(name)
            remap = Path(str(ROOT / name) + ".import")
            if name + ".import" not in objects and remap.is_file():
                if remap.is_symlink():
                    raise RuntimeError("Unreviewed import-remap symlink: " + str(remap))
                shutil.copy2(remap, Path(str(target) + ".import"))
        batch.stdin.close()
        if batch.wait(timeout=30): raise RuntimeError("Git batch reader failed")
    finally:
        if batch.poll() is None:
            batch.kill(); batch.wait()
    # Import resources on the package's native OS. Do not redistribute shader caches.
    imported = ROOT / ".godot" / "imported"
    if not imported.is_dir():
        raise RuntimeError("Native project import has not run")
    if imported.is_symlink() or any(path.is_symlink() for path in imported.rglob("*")):
        raise RuntimeError("Unreviewed symlink in native imported resources")
    shutil.copytree(imported, project / ".godot" / "imported")
    for name in ("global_script_class_cache.cfg", "uid_cache.bin", "extension_list.cfg"):
        source = ROOT / ".godot" / name
        if source.exists():
            shutil.copy2(source, project / ".godot" / name)
    return copied

def write_launchers(package, receipt):
    windows = platform.system() == "Windows"
    engine_path = Path(receipt["executable"])
    engine = engine_path.name
    launcher_engine = engine.replace("_console.exe", ".exe") if windows else engine
    scene_args = '--path "project" --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080'
    benchmark_args = '--audio-driver Dummy --disable-vsync --script ' + BENCHMARK + ' -- --seconds=300 --quality=balanced'
    smoke_args = '--headless --audio-driver Dummy --path "project" --script res://tests/visual/portable_smoke.gd --'
    if windows:
        normal = (
            '@echo off\r\nsetlocal DisableDelayedExpansion\r\ncd /d "%~dp0"\r\n'
            'if "%~1"=="--portable-smoke" goto portable_smoke\r\n'
            '"engine\\' + launcher_engine + '" ' + scene_args + ' ' + SCENE + ' -- %*\r\n'
            'exit /b %errorlevel%\r\n'
            ':portable_smoke\r\n'
            '"engine\\' + engine + '" ' + smoke_args + ' %*\r\n'
            'exit /b %errorlevel%\r\n'
        )
        lab = '@echo off\r\nsetlocal DisableDelayedExpansion\r\ncd /d "%~dp0"\r\n"engine\\' + launcher_engine + '" ' + scene_args + ' ' + SCENE + ' -- --visual-lab %*\r\n'
        benchmark = '@echo off\r\nsetlocal DisableDelayedExpansion\r\ncd /d "%~dp0"\r\n"engine\\' + engine + '" ' + scene_args + ' ' + benchmark_args + ' "--output=%CD%\\captures" %*\r\npause\r\n'
        for name, text in (("000PLAY.bat", normal), ("VISUAL_LAB.bat", lab), ("RUN_BENCHMARK.bat", benchmark)):
            (package / name).write_bytes(text.encode("utf-8"))
    else:
        for name, suffix in (("000PLAY.sh", SCENE + ' -- "$@"'),
                             ("VISUAL_LAB.sh", SCENE + ' -- --visual-lab "$@"'),
                             ("RUN_BENCHMARK.sh", benchmark_args + ' "--output=$PWD/captures" "$@"')):
            text = '#!/usr/bin/env sh\nset -eu\ncd -- "$(dirname -- "$0")"\n'
            if name == "000PLAY.sh":
                text += 'if [ "${1-}" = "--portable-smoke" ]; then\n  exec "./engine/' + engine + '" ' + smoke_args + ' "$@"\nfi\n'
            text += 'exec "./engine/' + engine + '" ' + scene_args + ' ' + suffix + '\n'
            target = package / name
            target.write_text(text, encoding="utf-8")
            target.chmod(0o755)


def smoke_layout(package):
    receipt = probe_launcher(package, package / "PORTABLE_SMOKE.log")
    write_json(package / "PORTABLE_SMOKE.json", receipt)
    if receipt["status"] != "PASS":
        raise RuntimeError("Shipped portable launcher failed: " + json.dumps(receipt))
    return receipt


def verify_source_copy(project, copied, commit, tree):
    verification = snapshot_source(ROOT)
    require_clean(verification)
    if verification["source_commit"] != commit or verification["source_tree"] != tree:
        raise RuntimeError("Source identity changed while packaging; discard and rebuild")
    objects = {}
    for record in subprocess.check_output(["git", "ls-tree", "-rz", commit], cwd=ROOT).split(b"\0"):
        if record:
            prefix, name = record.split(b"\t", 1)
            objects[name.decode()] = prefix.decode().split()[2]
    for name in copied:
        data = (project / name).read_bytes()
        digest = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if digest != objects[name]:
            raise RuntimeError("Copied project bytes differ from the authenticated Git blob: " + name)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "out" / "delivery")
    parser.add_argument("--tool-cache", type=Path, default=ROOT / "out" / "visual-toolchain")
    parser.add_argument("--qualification", type=Path, required=True)
    parser.add_argument("--allow-failed-evidence", action="store_true",
                        help="Explicit experimental comparison package; retains failed qualification.")
    args = parser.parse_args()
    source_verification = snapshot_source(ROOT)
    require_clean(source_verification)
    commit = source_verification["source_commit"]
    tree = source_verification["source_tree"]
    qualification = json.loads(args.qualification.read_text(encoding="utf-8"))
    if qualification.get("source_commit") != commit or qualification.get("source_tree") != tree:
        raise RuntimeError("Qualification belongs to a different source identity")
    if qualification.get("source_dirty") or not qualification.get("source_unchanged"):
        raise RuntimeError("Tracked source is dirty; commit and requalify first")
    if qualification.get("status") != "PASS" and not args.allow_failed_evidence:
        raise RuntimeError("Qualification failed; a selected evaluator cannot silently waive it")
    catalogue = json.loads((ROOT / "content/architecture/catalogue.json").read_text())
    count = len(catalogue["environments"])
    if count < 5:
        raise RuntimeError("Selected exhibition requires the five reviewed environments")
    if not (ROOT / BENCHMARK.removeprefix("res://")).is_file():
        raise RuntimeError("Owner benchmark runner is missing")
    args.output.mkdir(parents=True, exist_ok=True)
    args.tool_cache.mkdir(parents=True, exist_ok=True)
    engine = install_godot(args.tool_cache)
    suffix = "Windows-x64" if platform.system() == "Windows" else "Linux-x64"
    artifact_name = "ENTROPY-STATION-Visual002-" + suffix + "-" + commit[:12]
    # Keep the extracted root compact while the archive retains its descriptive identity.
    package = args.output.resolve() / ("ES-V002-" + suffix + "-" + commit[:12])
    if package.exists():
        raise RuntimeError("Refusing to overwrite an existing evaluator: " + str(package))
    project = package / "project"
    project.mkdir(parents=True)
    tracked = copy_project(project, commit)
    bindir = package / "engine"
    bindir.mkdir()
    engine_source = Path(engine["executable"])
    # Distribute only members of the checksum-verified official archive, never
    # unrelated leftovers in the tool-cache directory.
    with zipfile.ZipFile(engine["archive"]) as official:
        for member in official.infolist():
            if member.is_dir():
                continue
            path = Path(member.filename)
            if path.parent != Path("."):
                raise RuntimeError("Official engine archive layout changed; review before packaging")
            shutil.copy2(engine_source.parent / path, bindir / path)
    for name in ("GODOT_LICENSE.txt", "GODOT_COPYRIGHT.txt"):
        shutil.copy2(ROOT / "presentation/exhibition" / name, bindir / name)
    (package / "captures").mkdir()
    identity = {"schema_version": 1, "mission": "ES-LAYERED-VISUAL-RENAISSANCE-002",
                "source_commit": commit, "source_tree": tree, "disposition": "Draft/HOLD",
                "platform": suffix, "engine": engine, "environment_count": count,
                "qualification_status": qualification["status"],
                "hardware_acceptance": "PENDING_OWNER_HARDWARE",
                "format": "Official standard Godot runtime plus native imported source project",
                "tracked_project_files": len(tracked),
                "source_content_inventory_sha256": source_verification["canonical_inventory_sha256"],
                "source_content_files_verified": source_verification["hashed_working_files"]}
    write_json(package / "BUILD_IDENTITY.json", identity)
    write_json(project / "presentation/exhibition/BUILD_IDENTITY.json", identity)
    shutil.copy2(args.qualification, package / "QUALIFICATION.json")
    write_launchers(package, engine)
    start = """ENTROPY STATION — VISUAL EXHIBITION 002
Experimental / Draft / HOLD. Do not treat this evaluator as a merged release.

Extract the whole folder, then run 000PLAY.bat on Windows or 000PLAY.sh on Linux.
No Godot installation, export templates, Blender or source checkout is needed.
Windows requires a Vulkan-capable hardware driver. The target is 1920x1080 Forward+.
The packaged official engine is pinned to the shared Godot 4.7.2 baseline.
This package includes the source project and native imported resources.

Portable diagnostic
000PLAY.bat --portable-smoke (Windows) or ./000PLAY.sh --portable-smoke (Linux)
runs a fixed headless scene/streaming check and exits. Put this explicit mode first.
It does not measure ordinary graphical startup or hardware performance. Remaining
arguments are forwarded unchanged as user arguments; no engine override is accepted.

Controls
A / D: move. W / S: float. Z / X: move through the authored depth interval.
Mouse: aim the survey light. Q / E: previous / next location.
F1 or Tab: visual laboratory. Space: pause visual motion. L: survey light.
C: hide or show the presentation. Escape: close the lab.
The quality selector and laboratory remain available during ordinary exploration.

VISUAL_LAB starts with the diagnostic panel. It exposes layers, light response,
normal/emissive/depth maps, effects, camera, manifest preview and capture controls.

RUN_BENCHMARK runs a repeatable 300-second total dwell sweep of the five environments
at Balanced quality (approximately 60 seconds per environment). Transitions add
to wall-clock duration and their hitches remain in the evidence. The --seconds
argument always sets total dwell across the selected views and quality settings.
Examples: RUN_BENCHMARK.bat --seconds=900 --sweep-quality
           RUN_BENCHMARK.bat --environment=0 --seconds=180
Captures are written in the captures folder beside the launcher. Escape cancels.
Actual hardware identity and rendering mode are recorded. Software rendering and
headless checks never qualify the TITAN RTX target. Hardware acceptance remains open.

The moving astronaut and machinery cues are explicitly visual fixtures. Read-only
adapters for sibling missions are present; this mission owns no physics or habitat
simulation. Source geometry is original Blender work; distant paintings are
original AI-generated radiance with no invented metric normals or depth.

See project/presentation/exhibition/README.md, BUILD_IDENTITY.json and
QUALIFICATION.json for provenance, limitations and validation scope.
"""
    (package / "START_HERE.txt").write_text(start, encoding="utf-8")
    smoke = smoke_layout(package)
    verify_source_copy(project, tracked, commit, tree)
    write_json(package / "PORTABLE_SMOKE.json", smoke)
    files = [{"path": path.relative_to(package).as_posix(), "bytes": path.stat().st_size,
              "sha256": sha256(path)}
             for path in sorted(package.rglob("*")) if path.is_file()]
    write_json(package / "MANIFEST.json", {"schema_version": 1, "files": files,
                                         "total_bytes": sum(item["bytes"] for item in files),
                                         "longest_relative_path_characters": max(len(item["path"]) for item in files),
                                         "extracted_root": package.name})
    archive = args.output.resolve() / (artifact_name + ".zip")
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as out:
        for path in sorted(package.rglob("*")):
            if path.is_file():
                out.write(path, package.name + "/" + path.relative_to(package).as_posix())
    digest = sha256(archive)
    archive.with_suffix(".zip.sha256").write_text(digest + "  " + archive.name + "\n")
    print(json.dumps({"archive": str(archive), "sha256": digest,
                      "bytes": archive.stat().st_size, "identity": identity, "smoke": smoke}, indent=2))

if __name__ == "__main__":
    main()

