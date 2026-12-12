"""Download the pinned standard engine and run foundation-only headless checks."""
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
LOCK = json.loads((ROOT / "dependencies.lock.json").read_text(encoding="utf-8"))

def checked_download(asset, directory):
    archive = directory / asset["name"]
    digest = hashlib.sha256()
    with urllib.request.urlopen(asset["url"], timeout=90) as response, archive.open("wb") as out:
        while chunk := response.read(1024 * 1024):
            digest.update(chunk)
            out.write(chunk)
    if digest.hexdigest() != asset["sha256"]:
        raise RuntimeError("Godot archive SHA-256 mismatch")
    print("Verified archive:", digest.hexdigest(), flush=True)
    return archive

def main():
    system = platform.system()
    if platform.machine().lower() not in ("x86_64", "amd64"):
        raise RuntimeError("Foundation smoke supports x86-64 only")
    key = {"Linux": "linux-x86_64", "Windows": "windows-x86_64"}[system]
    asset = LOCK["production"]["godot"]["assets"][key]
    with tempfile.TemporaryDirectory(prefix="entropy-godot-") as work:
        directory = Path(work)
        archive = checked_download(asset, directory)
        with zipfile.ZipFile(archive) as z:
            for info in z.infolist():
                target = (directory / info.filename).resolve()
                if not target.is_relative_to(directory.resolve()):
                    raise RuntimeError("Unsafe archive path")
                if info.is_dir():
                    target.mkdir(parents=True, exist_ok=True)
                    continue
                target.parent.mkdir(parents=True, exist_ok=True)
                with z.open(info) as source, target.open("wb") as out:
                    shutil.copyfileobj(source, out)
        if system == "Linux":
            names = list(directory.rglob("Godot_v4.7.2-stable_linux.x86_64"))
        else:
            names = list(directory.rglob("Godot_v4.7.2-stable_win64_console.exe"))
            if not names:
                names = list(directory.rglob("Godot_v4.7.2-stable_win64.exe"))
        if len(names) != 1:
            raise RuntimeError("Unexpected official archive executable layout")
        exe = names[0]
        if system == "Linux":
            exe.chmod(0o755)
        version = subprocess.check_output([str(exe), "--version"], text=True, timeout=30).strip()
        print("Engine version:", version, flush=True)
        if not version.startswith("4.7.2.stable"):
            raise RuntimeError("Unexpected Godot version")
        # Preserve the historic fixture without making it the ordinary game.
        fixture = directory / "foundation-project"
        fixture.mkdir()
        for relative in ("core/contracts/foundation_contracts.gd", "scenes/foundation/bootstrap.gd",
                         "scenes/foundation/bootstrap.tscn", "tests/foundation/smoke.gd"):
            target = fixture / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / relative, target)
        (fixture / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="ENTROPY STATION historical foundation fixture"\n'
            'run/main_scene="res://scenes/foundation/bootstrap.tscn"\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8")
        base = [str(exe), "--headless", "--path", str(fixture)]
        for args in (["--editor", "--import", "--quit"], ["--script", "tests/foundation/smoke.gd"], ["--quit-after", "2"]):
            print("Running:", args, flush=True)
            subprocess.run(base + args, check=True, timeout=180)
    print("ES-FOUNDATION-000 headless smoke completed. No Rapier, hardware or gameplay qualification.")

if __name__ == "__main__":
    main()
