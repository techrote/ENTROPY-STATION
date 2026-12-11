"""Pinned visual-mission tool acquisition. Standard library, no global install."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import stat
import subprocess
import tarfile
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[2]
BLENDER_VERSION = "4.3.2"
BLENDER_NAME = "blender-4.3.2-linux-x64.tar.xz"
BLENDER_BASE = "https://download.blender.org/release/Blender4.3/"
# Independently downloaded and verified by CI run 48677489923.
BLENDER_SHA256 = "4da1c956673c0485e63054e563ee69198cc8f80d8157dd7592dffc8a6a5592e6"

def download(url: str, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_suffix(target.suffix + ".partial")
    try:
        with urllib.request.urlopen(url, timeout=120) as source, partial.open("wb") as dest:
            shutil.copyfileobj(source, dest)
        partial.replace(target)
    finally:
        partial.unlink(missing_ok=True)

def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for part in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(part)
    return digest.hexdigest()

def safe_path(root: Path, name: str) -> Path:
    target = (root / name).resolve()
    if not target.is_relative_to(root.resolve()):
        raise RuntimeError("Archive escapes destination: " + name)
    return target

def install_godot(cache: Path) -> dict:
    lock = json.loads((ROOT / "dependencies.lock.json").read_text(encoding="utf-8"))
    key = {"Linux": "linux-x86_64", "Windows": "windows-x86_64"}[platform.system()]
    asset = lock["production"]["godot"]["assets"][key]
    archive = cache / asset["name"]
    if not archive.exists() or sha256(archive) != asset["sha256"]:
        download(asset["url"], archive)
    actual = sha256(archive)
    if actual != asset["sha256"]:
        raise RuntimeError("Pinned Godot digest mismatch")
    dest = cache / key
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            target = safe_path(dest, info.filename)
            if stat.S_ISLNK(info.external_attr >> 16):
                raise RuntimeError("Symlink in Godot archive")
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with z.open(info) as source, target.open("wb") as out:
                    shutil.copyfileobj(source, out)
    candidates = list(dest.rglob("*_console.exe")) if platform.system() == "Windows" else list(dest.rglob("Godot*_linux.x86_64"))
    if len(candidates) != 1:
        raise RuntimeError("Unexpected official Godot archive layout")
    executable = candidates[0]
    if platform.system() == "Linux":
        executable.chmod(0o755)
    version = subprocess.check_output([str(executable), "--version"], text=True, timeout=30).strip()
    if not version.startswith("4.7.2.stable"):
        raise RuntimeError("Engine version does not match shared baseline")
    return {"kind": "godot", "version": version, "executable": str(executable.resolve()),
            "archive": str(archive.resolve()), "url": asset["url"], "sha256": actual}

def install_blender(cache: Path) -> dict:
    if platform.system() != "Linux":
        raise RuntimeError("Offline foundry renderer is currently packaged for Linux")
    checksum = cache / "blender-4.3.2.sha256"
    # The archive pin was authenticated independently in run 48677489923.
    # Requiring a new checksum-text HTTP request on every isolated runner made
    # an otherwise authenticated dependency unavailable when that endpoint 403s.
    # Every archive is still hashed before extraction. A cached official digest,
    # when supplied, must agree with the pin; it can never override the pin.
    expected = BLENDER_SHA256
    checksum_policy = "authenticated_archive_pin"
    if checksum.exists():
        observed = None
        for line in checksum.read_text().splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[-1].lstrip("*") == BLENDER_NAME:
                observed = parts[0].lower()
        if observed != expected:
            raise RuntimeError("Cached upstream checksum disagrees with the authenticated archive pin")
        checksum_policy = "authenticated_archive_pin_and_cached_upstream_digest"
    archive = cache / BLENDER_NAME
    if not archive.exists() or sha256(archive) != expected:
        download(BLENDER_BASE + BLENDER_NAME, archive)
    actual = sha256(archive)
    if actual != expected:
        raise RuntimeError("Official Blender archive digest mismatch")
    dest = cache / "blender"
    executable = dest / "blender-4.3.2-linux-x64" / "blender"
    if not executable.exists():
        dest.mkdir(parents=True, exist_ok=True)
        with tarfile.open(archive, "r:xz") as archive_file:
            for entry in archive_file.getmembers():
                safe_path(dest, entry.name)
                if entry.issym() or entry.islnk():
                    # Official relative library links may only stay within extraction root.
                    link_root = (dest / entry.name).parent if entry.issym() else dest
                    safe_path(dest, str((link_root / entry.linkname).relative_to(dest)))
            archive_file.extractall(dest, filter="data")
    version = subprocess.check_output([str(executable), "--version"], text=True, timeout=30).splitlines()[0]
    if version != "Blender 4.3.2":
        raise RuntimeError("Unexpected Blender version: " + version)
    return {"kind": "blender", "version": version, "executable": str(executable.resolve()),
            "archive": str(archive.resolve()), "url": BLENDER_BASE + BLENDER_NAME, "sha256": actual,
            "checksum_source": BLENDER_BASE + checksum.name,
            "checksum_policy": checksum_policy,
            "pin_authentication": "https://github.com/techrote/ENTROPY-STATION/actions/runs/48677489923"}

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--cache", type=Path, default=ROOT / "out" / "visual-toolchain")
    parser.add_argument("--blender", action="store_true")
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    # Godot's filesystem scanner does not use Git's ignore rules. In-project
    # tool caches include Blender startup .blend files and must never become
    # game resources during native editor import.
    output_root = (ROOT / "out").resolve()
    if args.cache.resolve().is_relative_to(output_root):
        ignored = output_root / ".gdignore"
        if ignored.is_symlink():
            raise RuntimeError("Output ignore marker must be a regular file")
        if not ignored.exists():
            ignored.write_bytes(b"")
    receipt = install_blender(args.cache) if args.blender else install_godot(args.cache)
    path = args.cache / (receipt["kind"] + "-receipt.json")
    path.write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt), flush=True)
    if os.environ.get("GITHUB_ENV"):
        with open(os.environ["GITHUB_ENV"], "a") as env:
            env.write(("ES_BLENDER" if args.blender else "ES_GODOT") + "=" + receipt["executable"] + "\n")

if __name__ == "__main__":
    main()
