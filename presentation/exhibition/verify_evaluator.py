"""Verify all archived evaluator bytes, extract afresh, and exercise its bundled engine."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import platform
import re
import stat
import subprocess
import zipfile

def digest(path):
    result = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            result.update(chunk)
    return result.hexdigest()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--extract-to", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    if args.extract_to.exists():
        raise RuntimeError("Fresh extraction directory must not already exist")
    args.extract_to.mkdir(parents=True)
    root = args.extract_to.resolve()
    with zipfile.ZipFile(args.archive) as archive:
        entries = archive.infolist()
        if len(entries) > 10000 or sum(item.file_size for item in entries) > 8 * 1024**3:
            raise RuntimeError("Evaluator archive exceeds the reviewed bounds")
        for entry in entries:
            target = (root / entry.filename).resolve()
            if not target.is_relative_to(root) or stat.S_ISLNK(entry.external_attr >> 16):
                raise RuntimeError("Archive has an unsafe path or symlink")
            if entry.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(entry) as source, target.open("wb") as dest:
                for data in iter(lambda: source.read(1024 * 1024), b""):
                    dest.write(data)
            mode = entry.external_attr >> 16
            if mode:
                target.chmod(mode & 0o777)
    candidates = list(root.glob("*/MANIFEST.json"))
    if len(candidates) != 1:
        raise RuntimeError("Expected one evaluator root and complete file manifest")
    package = candidates[0].parent
    manifest = json.loads(candidates[0].read_text(encoding="utf-8"))
    recorded = set()
    for item in manifest["files"]:
        name = item["path"]
        path = (package / name).resolve()
        if name in recorded or not path.is_relative_to(package):
            raise RuntimeError("Invalid or duplicate manifest path: " + name)
        recorded.add(name)
        if path.stat().st_size != item["bytes"] or digest(path) != item["sha256"]:
            raise RuntimeError("Archived file differs from its recorded bytes: " + name)
    actual = {p.relative_to(package).as_posix() for p in package.rglob("*") if p.is_file()}
    if actual != recorded | {"MANIFEST.json"}:
        raise RuntimeError("Archive contains unrecorded or missing files")
    identity = json.loads((package / "BUILD_IDENTITY.json").read_text(encoding="utf-8"))
    expected_platform = "Windows-x64" if platform.system() == "Windows" else "Linux-x64"
    if identity["platform"] != expected_platform:
        raise RuntimeError("Run fresh native layout validation on the package's operating system")
    executable = package / "engine" / Path(identity["engine"]["executable"]).name
    command = [str(executable), "--headless", "--audio-driver", "Dummy",
               "--path", str(package / "project"), "--script", "res://tests/visual/portable_smoke.gd"]
    process = subprocess.run(command, cwd=package, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True, timeout=180)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    logfile = args.report.with_suffix(".log")
    logfile.write_text(process.stdout, encoding="utf-8")
    engine_errors = re.findall(r"^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:)", process.stdout, re.MULTILINE)
    evidence = {
        "schema_version": 1,
        "classification": "fresh_extracted_native_os_headless_layout",
        "archive": args.archive.name, "archive_sha256": digest(args.archive),
        "source_commit": identity["source_commit"], "source_tree": identity["source_tree"],
        "verified_files": len(recorded), "verified_bytes": sum(x["bytes"] for x in manifest["files"]),
        "platform": expected_platform, "exit_code": process.returncode,
        "engine_error_count": len(engine_errors),
        "scene_probe_ran": "ES_PORTABLE_SMOKE=" in process.stdout,
        "hardware_rendered_acceptance": False, "log": logfile.name,
    }
    evidence["status"] = "PASS" if process.returncode == 0 and not engine_errors and evidence["scene_probe_ran"] else "FAIL"
    args.report.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(evidence, indent=2))
    if evidence["status"] != "PASS":
        print(process.stdout[-10000:])
        raise SystemExit(1)

if __name__ == "__main__":
    main()

