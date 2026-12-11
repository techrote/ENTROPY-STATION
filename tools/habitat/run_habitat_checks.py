"""Pinned ES-003 runtime qualification and portable source+engine evaluator.
No third-party Python dependencies. Runtime errors fail even if Godot exits zero.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "habitat-output"
SCENE = "res://scenes/laboratories/habitat/habitat_lab.tscn"
EXPECTED = [
    "tests/habitat/test_infrastructure.gd",
    "tests/habitat/test_world.gd",
    "tests/habitat/test_persistence.gd",
    "tests/habitat/test_gameplay.gd",
    "tests/habitat/test_expedition.gd",
    "tests/habitat/test_world_integration_edges.gd",
    "tests/habitat/test_cascade_recovery.gd",
    "tests/habitat/test_player_construction.gd",
]
BAD_LOG = ("SCRIPT ERROR:", "Parse Error:", "Compile Error:", "ERROR:")
RESULTS = []

def digest(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()

def run(command, name, timeout=180, cwd=ROOT):
    start = time.monotonic()
    try:
        proc = subprocess.run(command, cwd=cwd, capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=timeout)
        output = proc.stdout + proc.stderr
        failed = proc.returncode != 0 or any(marker in output for marker in BAD_LOG)
        result = {"name": name, "command": [str(c) for c in command],
                  "returncode": proc.returncode, "ok": not failed,
                  "elapsed_s": round(time.monotonic()-start, 6)}
        suite_receipts = []
        for line in output.splitlines():
            if line.startswith("{"):
                try:
                    record = json.loads(line)
                    if isinstance(record, dict) and "suite" in record:
                        suite_receipts.append(record)
                except ValueError:
                    pass
        if suite_receipts:
            result["suite_receipts"] = suite_receipts
    except subprocess.TimeoutExpired as error:
        output = "TIMEOUT\n" + str(error.stdout or "") + str(error.stderr or "")
        result = {"name": name, "command": [str(c) for c in command],
                  "returncode": -1, "ok": False,
                  "elapsed_s": round(time.monotonic()-start, 6)}
    (OUT / (name + ".log")).write_text(output, encoding="utf-8")
    RESULTS.append(result)
    print(json.dumps(result), flush=True)
    print(output[-18000:], flush=True)
    return result["ok"]

def download_engine(cache):
    lock = json.loads((ROOT / "dependencies.lock.json").read_text(encoding="utf-8"))
    key = {"Linux": "linux-x86_64", "Windows": "windows-x86_64"}[platform.system()]
    asset = lock["production"]["godot"]["assets"][key]
    cache.mkdir(parents=True, exist_ok=True)
    archive = cache / asset["name"]
    if not archive.exists() or digest(archive) != asset["sha256"]:
        part = archive.with_suffix(".download")
        with urllib.request.urlopen(asset["url"], timeout=90) as response, part.open("wb") as target:
            shutil.copyfileobj(response, target)
        if digest(part) != asset["sha256"]:
            part.unlink(missing_ok=True)
            raise RuntimeError("Pinned Godot archive digest mismatch")
        part.replace(archive)
    extract = cache / "engine"
    extract.mkdir(exist_ok=True)
    with zipfile.ZipFile(archive) as source:
        for entry in source.infolist():
            target = (extract / entry.filename).resolve()
            if not target.is_relative_to(extract.resolve()):
                raise RuntimeError("Unsafe engine archive path")
            if entry.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with source.open(entry) as src, target.open("wb") as dst:
                    shutil.copyfileobj(src, dst)
    pattern = "Godot*_console.exe" if platform.system() == "Windows" else "Godot*_linux.x86_64"
    binaries = list(extract.glob(pattern))
    if len(binaries) != 1:
        raise RuntimeError("Unexpected standard engine layout")
    exe = binaries[0]
    if platform.system() == "Linux":
        exe.chmod(0o755)
    version = subprocess.check_output([str(exe), "--version"], text=True, timeout=30).strip()
    if not version.startswith("4.7.2.stable"):
        raise RuntimeError("Unexpected engine version " + version)
    return exe, asset, version

def publish_receipt(info):
    info["checks"] = RESULTS
    info["ok"] = bool(RESULTS) and all(x["ok"] for x in RESULTS)
    info["hardware_gameplay_qualified"] = False
    info["disposition"] = "Experimental / Draft / HOLD"
    (OUT / "qualification.json").write_text(json.dumps(info, indent=2)+"\n", encoding="utf-8")

def require_unchanged_source(info):
    current = subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip()
    dirty = subprocess.run(["git","diff","--quiet","HEAD","--"],cwd=ROOT).returncode != 0
    if current != info["source_commit"] or dirty:
        raise RuntimeError("Source changed during qualification; no portable may claim the earlier identity")

def package(exe, info):
    require_unchanged_source(info)
    system = platform.system().lower()
    target = OUT / ("ES-Habitat-003-" + system)
    # Only this generated evaluator is replaced; never reuse stale tracked files.
    if target.exists():
        shutil.rmtree(target)
    target.mkdir()
    source = target / "project"
    source.mkdir(exist_ok=True)
    tracked = subprocess.check_output(["git", "ls-tree", "-r", "--name-only", "-z", info["source_commit"]],
                                      cwd=ROOT).decode().split("\0")
    for name in tracked:
        if not name or name.startswith(".github/"):
            continue
        dst = source / name
        dst.parent.mkdir(parents=True, exist_ok=True)
        # Publish the selected Git object bytes, not a mutable working copy or
        # platform-specific automatic line-ending conversion.
        dst.write_bytes(subprocess.check_output(["git","show",info["source_commit"]+":"+name],cwd=ROOT))
    for binary in exe.parent.iterdir():
        if binary.is_file():
            shutil.copy2(binary, target / binary.name)
    if system == "windows":
        launch = '@echo off\r\ncd /d "%~dp0"\r\n"' + exe.name + '" --path "%~dp0project" --scene ' + SCENE + ' %*\r\n'
        (target / "000PLAY.bat").write_bytes(launch.encode("utf-8"))
        (target / "000PLAY-Compatibility.bat").write_bytes(
            ('@echo off\r\ncall "%~dp0000PLAY.bat" --rendering-method gl_compatibility %*\r\n').encode("utf-8"))
    else:
        launch = '#!/bin/sh\nSCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)\nexec "$SCRIPT_DIR/' + exe.name + '" --path "$SCRIPT_DIR/project" --scene ' + SCENE + ' "$@"\n'
        (target / "000PLAY.sh").write_text(launch, encoding="utf-8")
        (target / "000PLAY.sh").chmod(0o755)
        (target / exe.name).chmod(0o755)
    readme = (
        "ENTROPY STATION - Habitat Expedition 003\n"
        "Experimental / Draft / HOLD. Godot 4.7.2 standard engine plus exact source.\n"
        "Windows: extract the complete artifact, then run 000PLAY.bat.\n"
        "Linux: extract the enclosed tar.gz, then run ./000PLAY.sh from its folder.\n"
        "Default renderer is Forward+. Compatibility is an explicit diagnostic override.\n"
        "This portable evaluator includes the official standard Godot executable, not a standalone export.\n"
        "Controls and difficulty are accessible in the game. F5 saves; F9 reloads.\n"
        "Save files use the operating system's Godot user data directory.\n"
        "No physical or hardware acceptance is claimed by headless qualification.\n"
        "See project/docs/habitat/ for model assumptions, gameplay guide and limitations.\n"
        "Engine licence and third-party notices: project/docs/habitat/licenses/.\n"
    )
    (target / "START-HERE.txt").write_text(readme, encoding="utf-8")
    # A second fresh copied project import and scene boot catches missing tracked resources.
    ok = run([str(target/exe.name), "--headless", "--path", str(source), "--editor", "--import"],
             "portable-import", cwd=target)
    ok = run([str(target/exe.name), "--headless", "--path", str(source), "--scene", SCENE,
              "--quit-after", "5"], "portable-boot", cwd=target) and ok
    if not ok:
        raise RuntimeError("Extracted portable evaluator failed")
    # Imported textures are needed by a game launch without the editor. Keep them
    # and the resource cache; remove only regenerable editor UI state.
    shutil.rmtree(source / ".godot" / "editor", ignore_errors=True)
    if not run([str(target/exe.name), "--headless", "--path", str(source), "--scene", SCENE,
                "--quit-after", "5"], "portable-final-boot", cwd=target):
        raise RuntimeError("Final portable file set did not launch")
    require_unchanged_source(info)
    info["portable_directory"] = target.name
    if system == "linux":
        info["portable_archive"] = target.name + ".tar.gz"
    publish_receipt(info)
    (target / "qualification.json").write_text(json.dumps(info, indent=2)+"\n", encoding="utf-8")
    manifest = {"source_commit": info["source_commit"], "source_tree": info["source_tree"],
                "files": {}}
    for path in sorted(target.rglob("*")):
        if path.is_file():
            manifest["files"][path.relative_to(target).as_posix()] = {
                "bytes": path.stat().st_size, "sha256": digest(path)}
    (target / "MANIFEST.json").write_text(json.dumps(manifest, indent=2)+"\n", encoding="utf-8")
    if system == "linux":
        # upload-artifact ZIPs lose Unix execute bits. A tar member retains them.
        archive = OUT / info["portable_archive"]
        with tarfile.open(archive, "w:gz") as bundle:
            bundle.add(target, arcname=target.name)
        info["portable_archive_sha256"] = digest(archive)
    return target.name

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", type=Path)
    parser.add_argument("--package", action="store_true")
    parser.add_argument("--development", action="store_true", help="Run existing suites only; incomplete integration is explicitly unqualified")
    args = parser.parse_args()
    if args.package and args.development:
        raise ValueError("Development checks cannot publish a portable evaluator")
    dirty = subprocess.run(["git","diff","--quiet","HEAD","--"],cwd=ROOT).returncode != 0
    if args.package and dirty:
        raise RuntimeError("Portable evaluators require committed tracked source")
    OUT.mkdir(exist_ok=True)
    info = {"schema_version": 1, "mission": "ES-HABITAT-SIMULATION-RENAISSANCE-003",
            "platform": platform.platform(), "python": sys.version, "tracked_source_dirty":dirty,
            "qualification_scope": "development-partial" if args.development else "complete-headless",
            "started_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "source_commit": subprocess.check_output(["git","rev-parse","HEAD"], cwd=ROOT, text=True).strip(),
            "source_tree": subprocess.check_output(["git","rev-parse","HEAD^{tree}"], cwd=ROOT, text=True).strip()}
    try:
        if args.godot:
            exe = args.godot.resolve()
            version = subprocess.check_output([str(exe),"--version"], text=True, timeout=30).strip()
            if not version.startswith("4.7.2.stable"):
                raise RuntimeError("Only the current pinned baseline qualifies here")
            asset = None
        else:
            cache = Path(os.environ.get("RUNNER_TEMP", tempfile.gettempdir())) / "entropy-habitat-godot472"
            exe, asset, version = download_engine(cache)
        info.update(engine_version=version, engine_executable_sha256=digest(exe), upstream_archive=asset)
        run([sys.executable, "tools/validate_foundation.py"], "foundation-static")
        imported = run([str(exe),"--headless","--path",str(ROOT),"--editor","--import"], "import")
        if imported:
            run([str(exe),"--headless","--path",str(ROOT),"--script","tests/foundation/smoke.gd"], "foundation-smoke")
            discovered = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT/"tests/habitat").glob("test_*.gd"))
            for expected in EXPECTED:
                if expected not in discovered and not args.development:
                    RESULTS.append({"name": expected, "ok": False, "reason": "required suite missing"})
            for test in discovered:
                run([str(exe),"--headless","--path",str(ROOT),"--script",test],
                    Path(test).stem, timeout=240)
            if not args.development or (ROOT / SCENE.removeprefix("res://")).is_file():
                run([str(exe),"--headless","--path",str(ROOT),"--scene",SCENE,"--quit-after","10"], "habitat-boot")
        publish_receipt(info)
        if info["ok"] and args.package:
            info["portable_directory"] = package(exe, info)
            publish_receipt(info)
    except Exception as error:
        info["exception"] = repr(error)
        RESULTS.append({"name": "runner", "ok": False, "reason": repr(error)})
        publish_receipt(info)
        raise
    finally:
        publish_receipt(info)
    if not info["ok"]:
        raise SystemExit(1)
    print("ES-003 development checks PASS; integration is still unqualified." if args.development else "ES-003 headless qualification PASS; hardware and owner acceptance remain HOLD.", flush=True)

if __name__ == "__main__":
    main()
