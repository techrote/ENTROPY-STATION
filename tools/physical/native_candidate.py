"""Install and verify explicit research native packages without changing stock pins.

The archive receipt remains the original stock record. A separate, byte-bound
derivation ledger names every replacement and its build provenance. These checks
establish identity, not physical qualification or production admission.
"""
from __future__ import annotations
import hashlib
import json
from pathlib import Path, PurePosixPath
import platform
import shutil
import subprocess


def digest(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def relative(value: str) -> str:
    if not isinstance(value, str) or not value or "\\" in value or ":" in value or "\0" in value:
        raise ValueError("Invalid candidate-relative path")
    p = PurePosixPath(value)
    if p.is_absolute() or ".." in p.parts or p.as_posix() != value:
        raise ValueError("Noncanonical candidate-relative path: " + value)
    return value


def read_json(path: Path) -> dict:
    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError("Duplicate candidate JSON key: " + key)
            result[key] = value
        return result
    def nonfinite(value):
        raise ValueError("Nonfinite candidate JSON number: " + value)
    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique, parse_constant=nonfinite)
    if not isinstance(data, dict):
        raise ValueError("Candidate record must be a JSON object")
    return data


def collect_rust_runtime_notices(output: Path, expected_rustc: str, toolchain: str = "1.94.0") -> dict:
    """Retain the compiler distribution's original standard-library notices.

    This is a conservative notice inventory, not a native linkage map. The exact
    compiler identity must match the build receipt; a newer installed Rust cannot
    silently supply a different standard-library notice set.
    """
    command = ["rustc", "+" + toolchain]
    actual = subprocess.check_output(command + ["--version", "--verbose"], text=True, timeout=30).strip()
    if actual != expected_rustc.strip():
        raise ValueError("Packaging Rust compiler differs from native build receipt")
    sysroot = Path(subprocess.check_output(command + ["--print", "sysroot"], text=True, timeout=30).strip())
    source = sysroot / "share/doc/rust"
    required = source / "COPYRIGHT-library.html"
    if not required.is_file() or not (source / "licenses").is_dir():
        raise ValueError("Pinned Rust standard-library original notices are missing")
    output.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(required, output / required.name)
    files = [required]
    for path in sorted((source / "licenses").glob("*")):
        if path.is_file():
            target = output / path.relative_to(source)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
            files.append(path)
    receipt = {"schema_version": 1, "rustc": actual,
               "scope": "Original compiler-distribution standard-library copyright and conservative license-text inventory; not a linkage map",
               "files": {path.relative_to(source).as_posix(): {"sha256": digest(path), "bytes": path.stat().st_size} for path in files}}
    (output / "notice-manifest.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    return receipt


def checked_file(root: Path, path: str, sha256: str, size: int | None = None) -> Path:
    p = root / relative(path)
    if not p.is_file() or not p.resolve().is_relative_to(root.resolve()):
        raise ValueError("Candidate file absent or outside package: " + path)
    if (not isinstance(sha256, str) or len(sha256) != 64 or
            any(c not in "0123456789abcdef" for c in sha256) or digest(p) != sha256):
        raise ValueError("Candidate SHA-256 mismatch: " + path)
    if size is not None and (type(size) is not int or size <= 0 or p.stat().st_size != size):
        raise ValueError("Candidate size mismatch: " + path)
    return p


def destination(dimension: str, role: str, host: str) -> str:
    if dimension not in ("2d", "3d") or role not in ("runtime", "editor"):
        raise ValueError("Invalid native dimension or role")
    suffix = {"linux": "linux.x86_64-unknown-linux-gnu.so", "windows": "windows.x86_64-pc-windows-msvc.dll"}[host]
    folder = "bin/editor/" if role == "editor" else "bin/"
    return "addons/godot-rapier" + dimension + "/" + folder + "libgodot_rapier." + suffix


def validate_manifest(manifest: dict, engine_version: str, host: str) -> None:
    if manifest.get("schema_version") != 1 or manifest.get("disposition") != "EXPERIMENTAL_DRAFT_HOLD":
        raise ValueError("Unsupported native candidate or disposition")
    if manifest.get("engine_version") != engine_version or manifest.get("platform") != host:
        raise ValueError("Native candidate engine/platform mismatch")
    if not isinstance(manifest.get("candidate_id"), str) or not manifest["candidate_id"]:
        raise ValueError("Native candidate identity absent")
    if not isinstance(manifest.get("runtime_version"), str) or not manifest["runtime_version"]:
        raise ValueError("Native runtime version absent")
    files = manifest.get("files")
    if not isinstance(files, list) or len(files) != 4:
        raise ValueError("Candidate must supply both dimensions with separate runtime/editor libraries")
    roles = [(r.get("dimension"), r.get("role")) for r in files]
    if set(roles) != {(d, r) for d in ("2d", "3d") for r in ("runtime", "editor")}:
        raise ValueError("Duplicate or incomplete native dimension/role inventory")
    if not isinstance(manifest.get("build_receipt"), dict):
        raise ValueError("Candidate build provenance absent")
    if not isinstance(manifest.get("source_files"), list) or not manifest["source_files"]:
        raise ValueError("Candidate corresponding source/patch inventory absent")
    paths = [relative(r["path"]) for r in manifest["source_files"]]
    if len(paths) != len(set(paths)):
        raise ValueError("Duplicate candidate source inventory path")


def install_candidate(stage: Path, dependencies: dict, engine_version: str, manifest_path: Path) -> dict:
    host = {"Linux": "linux", "Windows": "windows"}[platform.system()]
    manifest_path = manifest_path.resolve(strict=True)
    manifest = read_json(manifest_path)
    validate_manifest(manifest, engine_version, host)
    package = manifest_path.parent
    build = manifest["build_receipt"]
    build_file = checked_file(package, build["path"], build["sha256"])
    sources = [(checked_file(package, r["path"], r["sha256"], r["bytes"]), r)
               for r in manifest["source_files"]]
    stock = {row["path"]: row["sha256"] for row in dependencies["installed_files"]}
    pending = []
    # Validate the complete package before mutating any staged native binary.
    for row in manifest["files"]:
        source = checked_file(package, row["path"], row["sha256"], row["bytes"])
        dest = destination(row["dimension"], row["role"], host)
        if dest not in stock or digest(stage / dest) != stock[dest]:
            raise ValueError("Candidate replacement lacks the authenticated stock witness: " + dest)
        pending.append((source, dest, row))
    rows = []
    for source, dest, row in pending:
        shutil.copyfile(source, stage / dest)
        rows.append({"path": dest, "dimension": row["dimension"], "role": row["role"],
                     "stock_sha256": stock[dest], "sha256": row["sha256"], "bytes": row["bytes"]})
    shutil.copyfile(manifest_path, stage / "native-candidate.json")
    shutil.copyfile(build_file, stage / "native-candidate-build.json")
    source_rows = []
    for source, row in sources:
        dest = "native-candidate-sources/" + row["path"]
        (stage / dest).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, stage / dest)
        source_rows.append({"path": dest, "sha256": row["sha256"], "bytes": row["bytes"]})
    return {"schema_version": 1, "candidate_id": manifest["candidate_id"],
            "manifest_path": "native-candidate.json", "manifest_sha256": digest(manifest_path),
            "build_receipt_path": "native-candidate-build.json", "build_receipt_sha256": digest(build_file),
            "files": rows, "source_files": source_rows, "qualification": "IDENTITY_ONLY_NOT_PHYSICAL_ADMISSION"}


def verify_native_override(stage: Path, receipt: dict) -> dict:
    override = receipt.get("native_candidate")
    if override is None:
        return {}
    if not isinstance(override, dict) or override.get("schema_version") != 1:
        raise ValueError("Invalid native candidate installation ledger")
    manifest_path = checked_file(stage, override["manifest_path"], override["manifest_sha256"])
    manifest = read_json(manifest_path)
    host = receipt["dependencies"]["host"]
    validate_manifest(manifest, receipt["engine_version"], host)
    if override.get("candidate_id") != manifest["candidate_id"]:
        raise ValueError("Native candidate installation identity changed")
    build = manifest["build_receipt"]
    if override["build_receipt_sha256"] != build["sha256"]:
        raise ValueError("Native build receipt does not match candidate manifest")
    checked_file(stage, override["build_receipt_path"], build["sha256"])
    sources = [{"path": "native-candidate-sources/" + r["path"], "sha256": r["sha256"], "bytes": r["bytes"]}
               for r in manifest["source_files"]]
    if sources != override.get("source_files"):
        raise ValueError("Candidate corresponding source ledger mismatch")
    for row in sources:
        checked_file(stage, row["path"], row["sha256"], row["bytes"])
    stock = {row["path"]: row["sha256"] for row in receipt["dependencies"]["installed_files"]}
    expected = {destination(r["dimension"], r["role"], host): r for r in manifest["files"]}
    files = override.get("files")
    if not isinstance(files, list) or len(files) != 4:
        raise ValueError("Incomplete native replacement ledger")
    replacements = {}
    for row in files:
        path = row["path"]
        if path in replacements or path not in expected or row.get("stock_sha256") != stock.get(path):
            raise ValueError("Native replacement has no unique stock origin: " + path)
        item = expected[path]
        if any(row.get(k) != item.get(k) for k in ("dimension", "role", "sha256", "bytes")):
            raise ValueError("Native replacement differs from build manifest: " + path)
        replacements[path] = row["sha256"]
    return replacements
