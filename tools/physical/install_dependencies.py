"""Pinned isolated Godot/Rapier installation for ES-PHYSICAL-FOUNDATION-001.

This module never modifies the foundation project's settings. The caller supplies
a disposable copied project. Archives are verified before extraction; both
dimension packages retain separate paths and unmodified native binaries.
"""
from __future__ import annotations

import argparse
from contextlib import contextmanager
import errno
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import shutil
import stat
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[2]
LOCK_PATH = ROOT / "addons/rapier/dependencies.physical.lock.json"
DEFAULT_ENGINE = "4.7.2-stable"


def load_lock():
    return json.loads(LOCK_PATH.read_text(encoding="utf-8"))


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


@contextmanager
def cache_publication_lock(path, timeout=120):
    """Serialize cache publication across threads and processes on both hosts.

    Atomic replacement alone is insufficient on Windows: another installer can
    be reading the old destination while replacement and its verification both
    receive sharing violations. The OS releases this advisory lock if an
    installer dies; an abandoned lock file does not block the next installer.
    Keep the lock outside the extracted tree so it is never part of a package.
    """
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a+b") as stream:
        if os.name == "nt":
            import msvcrt
            def lock():
                stream.seek(0)
                msvcrt.locking(stream.fileno(), msvcrt.LK_NBLCK, 1)
            def unlock():
                stream.seek(0)
                msvcrt.locking(stream.fileno(), msvcrt.LK_UNLCK, 1)
        else:
            import fcntl
            def lock():
                fcntl.flock(stream.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            def unlock():
                fcntl.flock(stream.fileno(), fcntl.LOCK_UN)
        deadline = time.monotonic() + timeout
        while True:
            try:
                lock()
                break
            except OSError as exc:
                if exc.errno not in (errno.EACCES, errno.EAGAIN, errno.EDEADLK):
                    raise
                if time.monotonic() >= deadline:
                    raise TimeoutError("Dependency cache publication lock: " + str(path)) from exc
                time.sleep(0.025)
        try:
            yield
        finally:
            unlock()


def acquire(asset, cache_dir):
    """Return (archive_path, immutable-byte verification receipt)."""
    cache_dir = Path(cache_dir)
    cache_dir.mkdir(parents=True, exist_ok=True)
    # Digest namespace prevents same-name SHA512 files or a changed asset colliding.
    target = cache_dir / (asset["sha256"][:16] + "-" + asset["name"])
    with cache_publication_lock(target.with_name(target.name + ".lock")):
        return _acquire_locked(asset, target)


def _acquire_locked(asset, target):
    cache_dir = target.parent
    reused = target.is_file() and sha256(target) == asset["sha256"]
    if not reused:
        last_error = None
        for attempt in range(3):
            # Independent stages may share an authenticated archive cache. A
            # fixed .part name lets one downloader truncate another's bytes.
            handle, name = tempfile.mkstemp(prefix=target.name + ".", suffix=".part", dir=cache_dir)
            os.close(handle)
            temporary = Path(name)
            try:
                request = urllib.request.Request(
                    asset["url"], headers={"User-Agent": "EntropyStation-PhysicalQualification/1"}
                )
                with urllib.request.urlopen(request, timeout=90) as response, temporary.open("wb") as out:
                    while chunk := response.read(1024 * 1024):
                        out.write(chunk)
                actual = sha256(temporary)
                if actual != asset["sha256"]:
                    raise RuntimeError(f"SHA-256 mismatch for {asset['name']}: {actual}")
                if "size" in asset and temporary.stat().st_size != asset["size"]:
                    raise RuntimeError(f"Archive size mismatch for {asset['name']}")
                temporary.replace(target)
                break
            except (urllib.error.URLError, OSError) as exc:
                last_error = exc
                if attempt == 2:
                    raise RuntimeError(f"Dependency acquisition failed: {asset['name']}") from last_error
                time.sleep(1 + attempt)
            finally:
                temporary.unlink(missing_ok=True)
    return target, {
        "name": asset["name"], "url": asset["url"],
        "expected_sha256": asset["sha256"], "actual_sha256": sha256(target),
        "bytes": target.stat().st_size, "reused_verified_cache": reused,
    }


def safe_member(info, destination):
    """Reject traversal, symlinks, devices and Windows drive paths."""
    name = PurePosixPath(info.filename)
    if name.is_absolute() or ".." in name.parts or "\\" in info.filename or ":" in info.filename:
        raise RuntimeError(f"Unsafe archive member: {info.filename}")
    mode = (info.external_attr >> 16) & 0xFFFF
    if stat.S_ISLNK(mode) or stat.S_ISCHR(mode) or stat.S_ISBLK(mode):
        raise RuntimeError(f"Unsupported archive member: {info.filename}")
    target = (Path(destination) / str(name)).resolve()
    if not target.is_relative_to(Path(destination).resolve()):
        raise RuntimeError(f"Archive member leaves destination: {info.filename}")
    return target


def extract_archive(archive, destination):
    """Publish complete members atomically, preserving an identical live engine.

    Opening an existing executable for writing fails with ETXTBSY on Linux and
    can break concurrent launches elsewhere. Compare against the authenticated
    archive, then replace only different bytes through a unique sibling file.
    ZIP CRC validation completes before a replacement becomes visible.
    """
    destination = Path(destination)
    destination.mkdir(parents=True, exist_ok=True)
    lock_path = destination.parent / ("." + destination.name + ".extract.lock")
    with cache_publication_lock(lock_path):
        return _extract_archive_locked(archive, destination)


def _extract_archive_locked(archive, destination):
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            target = safe_member(info, destination)
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.is_file() and target.stat().st_size == info.file_size:
                with z.open(info) as source, target.open("rb") as existing:
                    identical = True
                    while chunk := source.read(1024 * 1024):
                        if existing.read(len(chunk)) != chunk:
                            identical = False
                            break
                if identical:
                    continue
            handle, name = tempfile.mkstemp(prefix=target.name + ".", suffix=".extracting", dir=target.parent)
            temporary = Path(name)
            try:
                with os.fdopen(handle, "wb") as out, z.open(info) as source:
                    shutil.copyfileobj(source, out)
                # Preserve ordinary executable permissions without carrying
                # privileged archive bits into an extracted dependency.
                mode = ((info.external_attr >> 16) & 0o777) or 0o644
                temporary.chmod(mode)
                try:
                    temporary.replace(target)
                except PermissionError:
                    # On Windows another installer may already have published
                    # and started these exact bytes since the initial check.
                    if not target.is_file() or sha256(target) != sha256(temporary):
                        raise
            finally:
                temporary.unlink(missing_ok=True)
    return destination


def install_rapier_package(archive, destination, dimension, platforms):
    """Select x86-64 runtime/editor binaries while retaining upstream metadata."""
    plugin_name = "godot-rapier" + dimension
    installed = []
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            safe_member(info, destination)
            parts = PurePosixPath(info.filename).parts
            if plugin_name not in parts:
                continue
            parts = parts[parts.index(plugin_name):]
            if "bin" in parts:
                if info.is_dir():
                    continue
                selected = (
                    "linux" in platforms and info.filename.endswith("x86_64-unknown-linux-gnu.so")
                ) or (
                    "windows" in platforms and info.filename.endswith("x86_64-pc-windows-msvc.dll")
                )
                if not selected:
                    continue
            target = Path(destination) / "addons" / Path(*parts)
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(info) as source, target.open("wb") as out:
                shutil.copyfileobj(source, out)
            installed.append({
                "path": target.relative_to(destination).as_posix(),
                "sha256": sha256(target), "bytes": target.stat().st_size,
            })
    descriptor = Path(destination) / "addons" / plugin_name / (plugin_name + ".gdextension")
    if not descriptor.is_file():
        raise RuntimeError(f"Unexpected Rapier archive layout; missing {descriptor.name}")
    config = descriptor.read_text(encoding="utf-8")
    if f'rapier_{dimension}_init' not in config or "compatibility_minimum = 4.7" not in config:
        raise RuntimeError(f"Unexpected Rapier ABI descriptor: {descriptor}")
    for target_platform in platforms:
        suffix = {"linux": "x86_64-unknown-linux-gnu.so",
                  "windows": "x86_64-pc-windows-msvc.dll"}[target_platform]
        for folder in ("bin", "bin/editor"):
            if not any(p.name.endswith(suffix) for p in (descriptor.parent / folder).glob("*")):
                raise RuntimeError(f"Missing Rapier {dimension} {target_platform} {folder} library")
    return descriptor.relative_to(destination).as_posix(), installed


def install(destination_project, engine_version=DEFAULT_ENGINE, cache_dir=None,
            include_platforms=("linux", "windows")):
    """Install into an isolated project and return engine + receipt + extensions."""
    destination = Path(destination_project).resolve()
    if destination == ROOT.resolve():
        raise ValueError("Use a copied evaluation project; do not install over foundation source")
    if not (destination / "project.godot").is_file():
        raise ValueError("Destination must contain a copied Godot project.godot")
    if platform.machine().lower() not in ("x86_64", "amd64"):
        raise RuntimeError("Physical qualification currently supports x86-64 hosts")
    host = {"Linux": "linux", "Windows": "windows"}.get(platform.system())
    if host is None:
        raise RuntimeError("Physical qualification requires Linux or Windows")
    platforms = tuple(include_platforms)
    if not platforms or any(p not in ("linux", "windows") for p in platforms):
        raise ValueError("Supported package platforms: linux, windows")
    if host not in platforms:
        raise ValueError("Host platform must be included")
    lock = load_lock()
    if engine_version not in lock["engines"]:
        raise ValueError(f"Unpinned engine requested: {engine_version}")
    cache = Path(cache_dir or (Path(tempfile.gettempdir()) / "entropy-physical-toolchain"))
    downloads = cache / "archives"
    engine_asset = lock["engines"][engine_version]["assets"][host]
    engine_archive, engine_receipt = acquire(engine_asset, downloads)
    engine_directory = cache / ("engine-" + engine_version + "-" + host)
    extract_archive(engine_archive, engine_directory)
    if host == "linux":
        engine = engine_directory / f"Godot_v{engine_version}_linux.x86_64"
        engine.chmod(0o755)
    else:
        engine = engine_directory / f"Godot_v{engine_version}_win64_console.exe"
        if not engine.is_file():
            engine = engine_directory / f"Godot_v{engine_version}_win64.exe"
    if not engine.is_file():
        raise RuntimeError("Official engine executable absent after verified extraction")
    version = subprocess.check_output([str(engine), "--version"], text=True, timeout=30).strip()
    expected_prefix = engine_version.replace("-stable", ".stable")
    if not version.startswith(expected_prefix):
        raise RuntimeError(f"Unexpected executable version: {version}")
    receipts = [engine_receipt]
    extensions = []
    installed_files = []
    for dimension in ("2d", "3d"):
        asset = lock["rapier"]["assets"][dimension]
        archive, receipt = acquire(asset, downloads)
        relative, installed = install_rapier_package(archive, destination, dimension, platforms)
        receipts.append(receipt)
        extensions.append("res://" + relative)
        installed_files.extend(installed)
    # An isolated override is intentionally explicit, readable and reversible.
    override = destination / "override.cfg"
    if override.exists():
        previous = override.read_text(encoding="utf-8")
        if "ES-PHYSICAL-FOUNDATION-001 isolated evaluation" not in previous:
            raise RuntimeError("Refusing to overwrite an unrelated evaluation override.cfg")
    override.write_text(
        '; ES-PHYSICAL-FOUNDATION-001 isolated evaluation\n'
        '[physics]\n'
        'common/physics_ticks_per_second=60\n'
        '2d/physics_engine="Rapier2D"\n'
        '3d/physics_engine="Rapier3D"\n'
        '2d/run_on_separate_thread=false\n'
        '3d/run_on_separate_thread=false\n'
        'rapier/solver/length_unit_2d=64.0\n'
        'rapier/solver/length_unit_3d=1.0\n'
        'rapier/solver/max_ccd_substeps=8\n'
        'rapier/solver/num_threads=2\n',
        encoding="utf-8",
    )
    godot_cache = destination / ".godot"
    godot_cache.mkdir(exist_ok=True)
    (godot_cache / "extension_list.cfg").write_text("\n".join(extensions) + "\n", encoding="utf-8")
    evidence = destination / "artifacts/physical"
    evidence.mkdir(parents=True, exist_ok=True)
    receipt = {
        "schema_version": 1, "mission": "ES-PHYSICAL-FOUNDATION-RENAISSANCE-001",
        "engine_version": version, "engine_path": str(engine),
        "rapier_tag": lock["rapier"]["tag"], "rapier_source_commit": lock["rapier"]["source_commit"],
        "platform": platform.platform(), "host": host,
        "archives": receipts, "installed_files": installed_files,
        "extensions": extensions, "backend_qualification": "NOT_RUN",
        "isolation": "Only destination project override.cfg and addons were changed",
    }
    receipt_path = evidence / "dependency-install.json"
    receipt_path.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    return {"engine": str(engine), "receipt": str(receipt_path),
            "extensions": extensions, "engine_version": version, "manifest": str(LOCK_PATH)}


def install_templates(engine_version, cache_dir, destination, platforms=("linux", "windows")):
    """Verify the entire official template archive, extract selected x86-64 templates."""
    lock = load_lock()
    archive, receipt = acquire(lock["engines"][engine_version]["assets"]["templates"], Path(cache_dir) / "archives")
    destination = Path(destination).resolve()
    names = {"version.txt"}
    if "linux" in platforms:
        names.update(("linux_debug.x86_64", "linux_release.x86_64"))
    if "windows" in platforms:
        names.update(("windows_debug_x86_64.exe", "windows_release_x86_64.exe",
                      "windows_debug_x86_64_console.exe", "windows_release_x86_64_console.exe"))
    installed = []
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            safe_member(info, destination)
            if PurePosixPath(info.filename).name not in names:
                continue
            target = destination / PurePosixPath(info.filename).name
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(info) as source, target.open("wb") as out:
                shutil.copyfileobj(source, out)
            if target.suffix != ".exe":
                target.chmod(0o755)
            installed.append({"path": str(target), "sha256": sha256(target)})
    for target_platform in platforms:
        required = ("linux_release.x86_64" if target_platform == "linux" else "windows_release_x86_64.exe")
        if not (destination / required).is_file():
            raise RuntimeError("Expected template absent: " + required)
    return {"archive": receipt, "installed": installed}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--engine", default=DEFAULT_ENGINE)
    parser.add_argument("--cache", type=Path)
    parser.add_argument("--platforms", nargs="+", default=["linux", "windows"])
    args = parser.parse_args()
    result = install(args.project, args.engine, args.cache, tuple(args.platforms))
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
