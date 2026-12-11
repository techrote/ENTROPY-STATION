"""Verify and launch the evaluator bytes downloaded from this Actions run."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "habitat-output"

def digest(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for data in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(data)
    return h.hexdigest()

def contained(root, name):
    relative = PurePosixPath(name)
    if relative.is_absolute() or ".." in relative.parts:
        raise ValueError("Artifact path escapes its root")
    path = root.joinpath(*relative.parts).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError("Artifact path resolves outside its root")
    return path

def verify(download, expected_source, receipt):
    expected_tree = subprocess.check_output(
        ["git", "rev-parse", "HEAD^{tree}"], cwd=ROOT, text=True).strip()
    current_source = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    if current_source != expected_source:
        raise RuntimeError("Verification checkout is not the selected source")
    system = platform.system().lower()
    if system == "linux":
        archive = download / "ES-Habitat-003-linux.tar.gz"
        receipt["archive_sha256"] = digest(archive)
        stage = Path(tempfile.mkdtemp(prefix="habitat extracted ", dir=OUT))
        with tarfile.open(archive, "r:gz") as bundle:
            for member in bundle.getmembers():
                contained(stage, member.name)
                if not (member.isfile() or member.isdir()):
                    raise ValueError("Unexpected linked or special archive entry")
            bundle.extractall(stage, filter="data")
        package = stage / "ES-Habitat-003-linux"
        launcher = package / "000PLAY.sh"
        engines = list(package.glob("Godot*_linux.x86_64"))
        if len(engines) != 1:
            raise RuntimeError("Unexpected Linux engine layout")
        for executable in [launcher, engines[0]]:
            if executable.stat().st_mode & 0o111 == 0:
                raise RuntimeError("Downloaded tar lost executable permission")
        receipt["executable_modes"] = {
            path.name: oct(path.stat().st_mode & 0o777) for path in [launcher, engines[0]]
        }
        command = [str(launcher), "--headless", "--quit-after", "5"]
        use_shell = False
    elif system == "windows":
        package = download
        launcher = package / "000PLAY.bat"
        engines = list(package.glob("Godot*_console.exe"))
        if len(engines) != 1:
            raise RuntimeError("Unexpected Windows engine layout")
        command = 'call "' + str(launcher) + '" --headless --quit-after 5'
        use_shell = True
    else:
        raise RuntimeError("Unsupported evaluator target")
    package = package.resolve()
    manifest_path = package / "MANIFEST.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    qualification = json.loads((package / "qualification.json").read_text(encoding="utf-8"))
    for name, data in [("manifest", manifest), ("qualification", qualification)]:
        if data.get("source_commit") != expected_source or data.get("source_tree") != expected_tree:
            raise RuntimeError(name + " source identity does not match selected checkout")
    if qualification.get("ok") is not True or qualification.get("qualification_scope") != "complete-headless":
        raise RuntimeError("Downloaded evaluator does not contain a complete passing receipt")
    files = manifest.get("files")
    if not isinstance(files, dict) or not files:
        raise RuntimeError("Empty or invalid manifest")
    actual_files = {p.relative_to(package).as_posix() for p in package.rglob("*") if p.is_file()}
    if actual_files != set(files) | {"MANIFEST.json"}:
        raise RuntimeError("Downloaded artifact file set differs from its manifest")
    for name, expected in files.items():
        path = contained(package, name)
        if path.is_symlink() or not path.is_file():
            raise RuntimeError("Manifest entry is missing or linked: " + name)
        if path.stat().st_size != expected["bytes"] or digest(path) != expected["sha256"]:
            raise RuntimeError("Downloaded file differs from manifest: " + name)
    if digest(engines[0]) != qualification["engine_executable_sha256"]:
        raise RuntimeError("Engine executable differs from the qualified engine")
    imported = package / "project" / ".godot" / "imported"
    if not imported.is_dir() or not any(imported.iterdir()):
        raise RuntimeError("Downloaded game is missing imported resources")
    unrelated = Path(tempfile.mkdtemp(prefix="habitat unrelated cwd ", dir=OUT))
    receipt.update(
        source_commit=expected_source,
        source_tree=expected_tree,
        manifest_files_verified=len(files),
        manifest_sha256=digest(manifest_path),
        package_qualification_sha256=digest(package / "qualification.json"),
        engine_executable_sha256=digest(engines[0]),
        engine_version=qualification["engine_version"],
        habitat_assertions=sum(s.get("checks", 0) for c in qualification["checks"]
                               for s in c.get("suite_receipts", [])),
        command=command,
        launch_working_directory=str(unrelated),
    )
    proc = subprocess.run(command, cwd=unrelated, shell=use_shell, capture_output=True,
                          text=True, encoding="utf-8", errors="replace", timeout=90)
    receipt.update(returncode=proc.returncode, stdout=proc.stdout, stderr=proc.stderr)
    output = proc.stdout + proc.stderr
    (OUT / "artifact-roundtrip.log").write_text(output, encoding="utf-8")
    if proc.returncode or any(marker in output for marker in ["SCRIPT ERROR:", "Parse Error:", "ERROR:"]):
        raise RuntimeError("Downloaded evaluator launcher did not pass")
    receipt["ok"] = True

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--download-dir", type=Path, required=True)
    parser.add_argument("--expected-source", default=os.environ.get("HABITAT_SOURCE_SHA"))
    args = parser.parse_args()
    if not args.expected_source:
        raise ValueError("The selected source commit is required")
    OUT.mkdir(exist_ok=True)
    receipt = {
        "schema_version": 1,
        "audit": "uploaded artifact download, exact manifest and shipped launcher",
        "platform": platform.platform(),
        "ok": False,
        "hardware_gameplay_qualified": False,
        "disposition": "Experimental / Draft / HOLD",
        "verification_script_sha256": digest(__file__),
    }
    try:
        verify(args.download_dir.resolve(), args.expected_source, receipt)
    except Exception as error:
        receipt["exception"] = repr(error)
        raise
    finally:
        (OUT / "artifact-roundtrip.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(receipt), flush=True)

if __name__ == "__main__":
    main()
