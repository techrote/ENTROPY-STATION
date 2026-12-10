"""Stage the isolated physical laboratory without changing shared project settings.

Official engine/addon bytes are obtained by install_dependencies.py.  The source
project remains the ES-FOUNDATION-000 shell.  The stage is a disposable derivative
with its exact source and dependencies recorded in physical-stage.json.
"""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
from install_dependencies import install

ROOT = Path(__file__).resolve().parents[2]
EXCLUDED = {".git", ".godot", ".physical-stage", "__pycache__", "artifacts",
            "exports", ".pytest_cache", ".mypy_cache"}

def source_identity(source: Path) -> dict:
    result = {"commit": "UNAVAILABLE", "tree": "UNAVAILABLE"}
    try:
        result["commit"] = subprocess.check_output(
            ["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
        result["tree"] = subprocess.check_output(
            ["git", "-C", str(source), "rev-parse", "HEAD^{tree}"], text=True).strip()
        result["dirty"] = bool(subprocess.check_output(
            ["git", "-C", str(source), "status", "--porcelain"], text=True).strip())
    except (OSError, subprocess.CalledProcessError):
        pass
    return result

def stage_project(destination: Path, version: str, cache: Path | None = None) -> dict:
    destination = destination.resolve()
    if destination == ROOT or ROOT.is_relative_to(destination) or destination.is_relative_to(ROOT):
        raise ValueError("Stage must not replace the source or its parent")
    if destination.exists() and any(destination.iterdir()):
        raise ValueError("Stage destination must be empty: " + str(destination))
    shutil.copytree(ROOT, destination, dirs_exist_ok=True,
                    ignore=lambda _path, names: [n for n in names if n in EXCLUDED])
    dependency = install(destination, engine_version=version, cache_dir=cache)
    override = destination / "override.cfg"
    original = override.read_text(encoding="utf-8") if override.exists() else ""
    # Installer owns backend selection.  This additive section only chooses our lab.
    original += '\n[application]\nrun/main_scene="res://scenes/laboratories/physical/expedition.tscn"\n'
    original += '\n[display]\nwindow/size/window_width_override=1280\nwindow/size/window_height_override=720\n'
    override.write_text(original, encoding="utf-8")
    dependency_receipt = json.loads(Path(dependency["receipt"]).read_text(encoding="utf-8"))
    receipt = {"schema_version": 1, "source": source_identity(ROOT),
               "engine_version": version, "dependencies": dependency_receipt,
               "scene": "res://scenes/laboratories/physical/expedition.tscn",
               "disposition": "EXPERIMENTAL_DRAFT_HOLD",
               "created_unix": time.time()}
    (destination / "physical-stage.json").write_text(
        json.dumps(receipt, indent=2, default=str) + "\n", encoding="utf-8")
    return {"project": str(destination), "engine": str(dependency["engine"]), "receipt": receipt}

def run_logged(command: list[str], output: Path, timeout: int = 240) -> dict:
    begin = time.monotonic()
    try:
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, encoding="utf-8", errors="replace", timeout=timeout)
        log = result.stdout
        code = result.returncode
        timed_out = False
    except subprocess.TimeoutExpired as exc:
        log = exc.stdout or ""
        if isinstance(log, bytes):
            log = log.decode("utf-8", "replace")
        code, timed_out = 124, True
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(log, encoding="utf-8")
    errors = [line for line in log.splitlines() if
              any(token in line for token in ("SCRIPT ERROR:", "Parse Error:", "Failed to load script"))]
    return {"command": command, "returncode": code, "elapsed_s": time.monotonic() - begin,
            "timed_out": timed_out, "script_errors": errors, "log": output.name}

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", default="4.7.2-stable",
                        choices=["4.7.2-stable", "4.8-stable"])
    parser.add_argument("--stage", type=Path)
    parser.add_argument("--cache", type=Path)
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--prepare-only", action="store_true")
    parser.add_argument("--compatibility", action="store_true",
                        help="Explicit diagnostic rendering override, not GPU acceptance")
    args, extra = parser.parse_known_args()
    if extra and extra[0] == "--":
        extra = extra[1:]
    dest = args.stage or Path(tempfile.mkdtemp(prefix="entropy-physical-"))
    staged = stage_project(dest, args.engine, args.cache)
    base = [staged["engine"], "--path", str(dest)]
    imported = run_logged(base + ["--headless", "--editor", "--import"],
                          dest / "physical-import.log")
    print(json.dumps({"stage": staged["project"], "import": imported}), flush=True)
    if imported["returncode"] or imported["script_errors"]:
        return 1
    if args.prepare_only:
        return 0
    flags = ["--headless"] if args.headless else []
    if args.compatibility:
        flags += ["--rendering-method", "gl_compatibility"]
    print("Launching experimental laboratory; original shared project is unchanged.", flush=True)
    return subprocess.call(base + flags + extra)

if __name__ == "__main__":
    raise SystemExit(main())
