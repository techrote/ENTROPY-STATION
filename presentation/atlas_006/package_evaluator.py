"""Package qualified ES-006 source with its authenticated native Godot runtime.

Reuses the predecessor's byte-authenticated copy and launcher probe without
changing its exhibition, build recipe, or reference acceptance evidence.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import platform
import shutil
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "presentation/exhibition"))
import package_evaluator as retained
import portable_launcher_probe as launcher_probe
from bootstrap_tools import install_godot, sha256
from source_identity import snapshot_source, require_clean

SCENE = "res://scenes/laboratories/environmental_006/atlas.tscn"
STUDIES = "res://scenes/laboratories/environmental_006/machinery_studies.tscn"
ORIGINAL = "res://scenes/laboratories/visual/exhibition.tscn"
BENCHMARK = "res://presentation/atlas_006/benchmark.gd"
SMOKE = "res://tests/environmental006_portable.gd"


def write_launchers(package: Path, engine: dict) -> None:
    windows = platform.system() == "Windows"
    console_name = Path(engine["executable"]).name
    ordinary_name = console_name.replace("_console.exe", ".exe") if windows else console_name
    scene_args = '--path "project" --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080'
    diagnostic_args = '--headless --audio-driver Dummy --path "project" --script ' + SMOKE + ' --'
    benchmark_args = '--audio-driver Dummy --disable-vsync --script ' + BENCHMARK + ' -- --seconds=300 --warmup=3 --quality=balanced'
    ordinary = {
        "000PLAY": SCENE + " --",
        "VISUAL_LAB": SCENE + " -- --visual-lab",
        "MACHINERY_STUDIES": STUDIES + " -- --visual-lab",
        "ORIGINAL_EXHIBITION_002": ORIGINAL + " --",
    }
    if windows:
        header = '@echo off\r\nsetlocal DisableDelayedExpansion\r\ncd /d "%~dp0"\r\n'
        for name, suffix in ordinary.items():
            text = header
            if name == "000PLAY":
                text += 'if "%~1"=="--portable-smoke" goto portable_smoke\r\n'
            text += '"engine\\' + ordinary_name + '" ' + scene_args + ' ' + suffix + ' %*\r\nexit /b %errorlevel%\r\n'
            if name == "000PLAY":
                text += ':portable_smoke\r\n"engine\\' + console_name + '" ' + diagnostic_args + ' %*\r\nexit /b %errorlevel%\r\n'
            (package / (name + ".bat")).write_bytes(text.encode("utf-8"))
        text = header + '"engine\\' + console_name + '" ' + scene_args + ' ' + benchmark_args + ' "--output=%CD%\\captures" %*\r\n'
        text += 'set "es006_benchmark_exit=%errorlevel%"\r\npause\r\nexit /b %es006_benchmark_exit%\r\n'
        (package / "RUN_BENCHMARK.bat").write_bytes(text.encode("utf-8"))
        (package / "OPEN_AUTHORING.bat").write_bytes((header + '"engine\\' + ordinary_name + '" --path "project" --editor\r\nexit /b %errorlevel%\r\n').encode("utf-8"))
    else:
        header = '#!/usr/bin/env sh\nset -eu\ncd -- "$(dirname -- "$0")"\n'
        for name, suffix in ordinary.items():
            text = header
            if name == "000PLAY":
                text += 'if [ "${1-}" = "--portable-smoke" ]; then\n  exec "./engine/' + console_name + '" ' + diagnostic_args + ' "$@"\nfi\n'
            text += 'exec "./engine/' + ordinary_name + '" ' + scene_args + ' ' + suffix + ' "$@"\n'
            target = package / (name + ".sh")
            target.write_text(text, encoding="utf-8")
            target.chmod(0o755)
        for name, arguments in (
            ("RUN_BENCHMARK", scene_args + ' ' + benchmark_args + ' "--output=$PWD/captures" "$@"'),
            ("OPEN_AUTHORING", '--path "project" --editor'),
        ):
            target = package / (name + ".sh")
            target.write_text(header + 'exec "./engine/' + console_name + '" ' + arguments + '\n', encoding="utf-8")
            target.chmod(0o755)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "out/environmental006-delivery")
    parser.add_argument("--tool-cache", type=Path, default=ROOT / "out/visual-toolchain")
    parser.add_argument("--qualification", type=Path, required=True)
    args = parser.parse_args()
    if platform.system() not in ("Windows", "Linux") or platform.machine().lower() not in ("amd64", "x86_64"):
        raise RuntimeError("The pinned evaluator is built and exercised on native x64 Windows or Linux")
    source = snapshot_source(ROOT)
    require_clean(source)
    commit, tree = source["source_commit"], source["source_tree"]
    qualification = json.loads(args.qualification.read_text(encoding="utf-8"))
    if qualification.get("source_commit") != commit or qualification.get("source_tree") != tree:
        raise RuntimeError("Qualification belongs to a different committed source")
    if qualification.get("source_dirty") or not qualification.get("source_unchanged") or qualification.get("development_only"):
        raise RuntimeError("Development or changing-source evidence cannot admit a portable evaluator")
    if qualification.get("status") != "PASS":
        raise RuntimeError("All native qualification groups must pass before packaging")
    names = {item["name"] for item in qualification.get("tests", []) if item.get("passed")}
    required = {"retained-es002-suite", "source-assets-and-preservation", "production-asset-pipeline", "atlas-integration", "portable-scene", "machinery-contracts", "authored-traversal",
                "machinery-clearance-bindings", "registered-passage-source-geometry", "restored-passage-traversal",
                "three-gate-save-writer", "three-gate-fresh-process-reader", "authoring-workbench", "package-authoring-roundtrip", "strict-production-import"}
    if not required.issubset(names):
        raise RuntimeError("Required native evidence is missing: " + ", ".join(sorted(required - names)))
    main_catalogue = json.loads((ROOT / "content/environments_006/catalogue.json").read_text(encoding="utf-8"))
    study_catalogue = json.loads((ROOT / "content/environments_006/studies/catalogue.json").read_text(encoding="utf-8"))
    original = json.loads((ROOT / "content/architecture/catalogue.json").read_text(encoding="utf-8"))
    if len(main_catalogue["environments"]) != 5 or len(original["environments"]) != 5 or len(study_catalogue["environments"]) != 2:
        raise RuntimeError("Reviewed package requires five new locations, five original locations, and two separately classified studies")
    args.output.mkdir(parents=True, exist_ok=True)
    args.tool_cache.mkdir(parents=True, exist_ok=True)
    engine = install_godot(args.tool_cache)
    target = "Windows-x64" if platform.system() == "Windows" else "Linux-x64"
    artifact_name = "ENTROPY-STATION-Environmental006-" + target + "-" + commit[:12]
    package = args.output.resolve() / ("ES-006-" + target + "-" + commit[:12])
    if package.exists():
        raise RuntimeError("Refusing to overwrite a previously built evaluator: " + str(package))
    project = package / "project"
    project.mkdir(parents=True)
    tracked = retained.copy_project(project, commit)
    bindir = package / "engine"
    bindir.mkdir()
    engine_source = Path(engine["executable"])
    with zipfile.ZipFile(engine["archive"]) as official:
        for member in official.infolist():
            if member.is_dir():
                continue
            name = Path(member.filename)
            if name.parent != Path("."):
                raise RuntimeError("Official runtime archive layout changed; inspect before distribution")
            shutil.copy2(engine_source.parent / name, bindir / name)
    for name in ("GODOT_LICENSE.txt", "GODOT_COPYRIGHT.txt"):
        shutil.copy2(ROOT / "presentation/exhibition" / name, bindir / name)
    (package / "captures").mkdir()
    identity = {
        "schema_version": 1, "mission": "ES-ENVIRONMENTAL-ART-AND-INTERACTION-RENAISSANCE-006",
        "source_commit": commit, "source_tree": tree, "disposition": "Experimental / Draft / HOLD",
        "platform": target, "engine": engine, "environment_count": 5,
        "retained_environment_count": 5, "separate_diagnostic_study_count": 2,
        "catalogue_sha256": sha256(ROOT / "content/environments_006/catalogue.json"),
        "qualification_status": qualification["status"], "hardware_acceptance": "PENDING_OWNER_HARDWARE",
        "physics": "Isolated Godot built-in CharacterBody3D laboratory fixture; not Rapier gameplay acceptance",
        "machinery_authority": "Explicit replaceable laboratory snapshot authority; not mission003 infrastructure",
        "format": "Checksum-verified official Godot runtime with native imported source project",
        "tracked_project_files": len(tracked),
        "source_content_inventory_sha256": source["canonical_inventory_sha256"],
        "source_content_files_verified": source["hashed_working_files"],
    }
    retained.write_json(package / "BUILD_IDENTITY.json", identity)
    retained.write_json(project / "presentation/atlas_006/BUILD_IDENTITY.json", identity)
    # The original exhibition receives the same package source identity, while its
    # runtime and artwork remain the selected predecessor's canonical Git bytes.
    retained.write_json(project / "presentation/exhibition/BUILD_IDENTITY.json", identity)
    shutil.copy2(args.qualification, package / "QUALIFICATION.json")
    write_launchers(package, engine)
    shutil.copy2(ROOT / "presentation/atlas_006/OWNER_GUIDE.md", package / "START_HERE.md")
    (package / "START_HERE.txt").write_text(
        "ENTROPY STATION — ENVIRONMENTAL ATLAS 006\nExperimental / Draft / HOLD\n\n"
        "Extract this entire folder. Run 000PLAY.bat on Windows or 000PLAY.sh on Linux.\n"
        "The pinned Godot runtime is included; no separate engine installation is needed.\n"
        "Read START_HERE.md for controls, the five-location tour, machinery studies,\n"
        "the authoring toolkit, session restoration, and hardware benchmark instructions.\n"
        "Target: 1920x1080, Forward+, Vulkan-capable hardware driver.\n\n"
        "F1 opens the visual laboratory. A/D walk, Space jumps, Ctrl crouches, F interacts.\n"
        "Q/E change location. C toggles the presentation. F5 saves the lab session, F9 restores.\n\n"
        "000PLAY.bat --portable-smoke performs a fixed headless layout test and exits.\n"
        "RUN_BENCHMARK records actual adapter identity and complete frame observations.\n"
        "Hardware acceptance is pending; software-rendered receipts are not GPU results.\n",
        encoding="utf-8",
    )
    launcher_probe.SCRIPT = SMOKE
    smoke = launcher_probe.probe_launcher(package, package / "PORTABLE_SMOKE.log")
    retained.write_json(package / "PORTABLE_SMOKE.json", smoke)
    if smoke["status"] != "PASS":
        raise RuntimeError("Actual shipped launcher failed: " + json.dumps(smoke))
    retained.verify_source_copy(project, tracked, commit, tree)
    files = [{"path": path.relative_to(package).as_posix(), "bytes": path.stat().st_size, "sha256": sha256(path)}
             for path in sorted(package.rglob("*")) if path.is_file()]
    retained.write_json(package / "MANIFEST.json", {
        "schema_version": 1, "files": files, "total_bytes": sum(row["bytes"] for row in files),
        "longest_relative_path_characters": max(len(row["path"]) for row in files), "extracted_root": package.name,
    })
    archive = args.output.resolve() / (artifact_name + ".zip")
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as output:
        for path in sorted(package.rglob("*")):
            if path.is_file():
                output.write(path, package.name + "/" + path.relative_to(package).as_posix())
    digest = sha256(archive)
    archive.with_suffix(".zip.sha256").write_text(digest + "  " + archive.name + "\n", encoding="utf-8")
    print(json.dumps({"archive": str(archive), "sha256": digest, "bytes": archive.stat().st_size,
                      "identity": identity, "launcher_status": smoke["status"]}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
