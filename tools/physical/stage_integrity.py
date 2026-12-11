"""Verify staged source and dependency bytes before rendering or exporting.

Recovered from the recorded implementation after executor loss. No downloads,
mutations or engine execution occur here. Requalify this recovered commit.
"""
from __future__ import annotations
import hashlib
import json
from pathlib import Path, PurePosixPath
from typing import Any

EXECUTABLE_SOURCE_SUFFIXES = {".gd", ".gdshader", ".tscn", ".tres", ".gdextension", ".scn", ".res"}
GENERATED_DIRECTORIES = {".godot", "__pycache__", ".pytest_cache", ".mypy_cache", "artifacts"}

class StageIntegrityError(ValueError):
    """The stage no longer matches its recorded source or dependencies."""

def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

def _digest(value: Any, label: str) -> str:
    if not isinstance(value, str) or len(value) != 64 or any(c not in "0123456789abcdef" for c in value):
        raise StageIntegrityError("Invalid SHA-256: " + label)
    return value

def _unique_object(pairs: list[tuple[str, Any]]) -> dict:
    result = {}
    for key, value in pairs:
        if key in result:
            raise StageIntegrityError("Duplicate JSON object key: " + key)
        result[key] = value
    return result

def _reject_constant(value: str) -> None:
    raise StageIntegrityError("Nonfinite JSON value: " + value)

def _json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=_unique_object,
                          parse_constant=_reject_constant)
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise StageIntegrityError("Cannot read stage record: " + str(path)) from exc

def _relative(value: Any) -> str:
    if not isinstance(value, str) or not value or "\\" in value or ":" in value or "\x00" in value:
        raise StageIntegrityError("Invalid stage-relative path: " + repr(value))
    path = PurePosixPath(value)
    if path.is_absolute() or ".." in path.parts or path.as_posix() != value:
        raise StageIntegrityError("Noncanonical stage-relative path: " + value)
    return value

def _file(stage: Path, relative: str) -> Path:
    relative = _relative(relative)
    try:
        path = (stage / relative).resolve(strict=True)
        path.relative_to(stage)
    except (OSError, ValueError) as exc:
        raise StageIntegrityError("Missing file or file outside stage: " + relative) from exc
    if not path.is_file():
        raise StageIntegrityError("Not a regular staged file: " + relative)
    return path

def _expect_file(stage: Path, relative: str, expected: str, label: str) -> str:
    actual = _sha256(_file(stage, relative))
    if actual != expected:
        raise StageIntegrityError(label + " hash mismatch: " + relative)
    return actual

def verify_stage(stage: Path | str) -> dict:
    """Return concrete byte-verification evidence or raise StageIntegrityError."""
    try:
        root = Path(stage).resolve(strict=True)
    except OSError as exc:
        raise StageIntegrityError("Stage directory is missing") from exc
    if not root.is_dir():
        raise StageIntegrityError("Stage is not a directory")
    receipt = _json(_file(root, "physical-stage.json"))
    if not isinstance(receipt, dict) or not isinstance(receipt.get("source"), dict) or not isinstance(receipt.get("dependencies"), dict):
        raise StageIntegrityError("Stage receipt lacks source/dependencies")
    source = receipt["source"]
    dependencies = receipt["dependencies"]
    manifest_path = _file(root, "physical-source-files.json")
    manifest_digest = _sha256(manifest_path)
    if manifest_digest != _digest(source.get("content_sha256"), "source.content_sha256"):
        raise StageIntegrityError("Source manifest digest does not match stage receipt")
    manifest = _json(manifest_path)
    if not isinstance(manifest, dict) or type(source.get("file_count")) is not int or source["file_count"] != len(manifest):
        raise StageIntegrityError("Source manifest file count does not match stage receipt")
    if "project.godot" not in manifest:
        raise StageIntegrityError("Source manifest does not contain project.godot")
    project_layout = None
    if (root / "export-project-layout.json").exists():
        project_layout = _json(_file(root, "export-project-layout.json"))
        if not isinstance(project_layout, dict):
            raise StageIntegrityError("Invalid generated project ledger")
        if _digest(project_layout.get("source_sha256"), "project source") != manifest["project.godot"]:
            raise StageIntegrityError("Generated project ledger names a different source project")
        _digest(project_layout.get("generated_sha256"), "generated project")
    for relative, expected in manifest.items():
        relative = _relative(relative)
        expected = _digest(expected, relative)
        if relative == "project.godot" and project_layout is not None:
            expected = project_layout["generated_sha256"]
        _expect_file(root, relative, expected, "Source")

    engine_expected = _digest(dependencies.get("engine_binary_sha256"), "dependencies.engine_binary_sha256 (rebuild an older stage)")
    engine_value = dependencies.get("engine_path")
    if not isinstance(engine_value, str) or not engine_value:
        raise StageIntegrityError("Dependency receipt lacks engine_path")
    try:
        engine = Path(engine_value).resolve(strict=True)
        if not engine.is_file():
            raise OSError("not a file")
        engine_actual = _sha256(engine)
    except OSError as exc:
        raise StageIntegrityError("Recorded engine binary is missing") from exc
    if engine_actual != engine_expected:
        raise StageIntegrityError("Recorded engine binary hash mismatch")
    installed = dependencies.get("installed_files")
    if not isinstance(installed, list) or not installed:
        raise StageIntegrityError("No installed dependency file inventory")
    expected_files = {}
    for row in installed:
        if not isinstance(row, dict):
            raise StageIntegrityError("Invalid installed dependency record")
        relative = _relative(row.get("path"))
        if relative in expected_files:
            raise StageIntegrityError("Duplicate installed dependency path: " + relative)
        expected_files[relative] = _digest(row.get("sha256"), relative)
    layouts = []
    if (root / "export-library-layout.json").exists():
        layouts = _json(_file(root, "export-library-layout.json"))
        if not isinstance(layouts, list):
            raise StageIntegrityError("Invalid export library layout")
    transformations = {}
    export_paths = set()
    descriptor_count = 0
    native_count = 0
    for row in layouts:
        if not isinstance(row, dict):
            raise StageIntegrityError("Invalid export library layout row")
        original = _relative(row.get("upstream_path"))
        exported = _relative(row.get("export_path"))
        if original not in expected_files or original in transformations or exported in export_paths:
            raise StageIntegrityError("Unknown or duplicate library transformation: " + original)
        digest = _digest(row.get("sha256"), exported)
        dimension = row.get("dimension")
        if dimension not in ("2d", "3d") or ("godot-rapier" + dimension) not in PurePosixPath(original).parts:
            raise StageIntegrityError("Library transformation dimension does not match its path")
        old_path = PurePosixPath(original)
        if old_path.suffix == ".gdextension":
            if exported != original or _digest(row.get("upstream_sha256"), original + " upstream") != expected_files[original]:
                raise StageIntegrityError("Descriptor transformation does not match authenticated upstream bytes")
            descriptor_count += 1
        else:
            expected_name = old_path.name.replace("libgodot_rapier.", "libgodot_rapier" + dimension + ".", 1)
            if old_path.suffix not in (".so", ".dll") or expected_name == old_path.name:
                raise StageIntegrityError("Only Rapier native library names may change")
            if exported != str(old_path.with_name(expected_name)) or digest != expected_files[original] or row.get("native_bytes_changed") is not False:
                raise StageIntegrityError("Native transformation changes bytes or uses an unexpected namespace")
            native_count += 1
        transformations[original] = (exported, digest)
        export_paths.add(exported)
    for relative, expected in expected_files.items():
        exported, digest = transformations.get(relative, (relative, expected))
        _expect_file(root, exported, digest, "Dependency")
    known_paths = set(manifest) | set(expected_files) | export_paths
    executable_count = 0
    for path in root.rglob("*"):
        relative = path.relative_to(root)
        if relative.parts[0] in GENERATED_DIRECTORIES:
            continue
        if path.is_symlink() and path.is_dir():
            raise StageIntegrityError("Unrecorded directory link may hide executable source: " + relative.as_posix())
        if not path.is_file() or path.suffix.lower() not in EXECUTABLE_SOURCE_SUFFIXES:
            continue
        if relative.as_posix() not in known_paths:
            raise StageIntegrityError("Unrecorded executable source: " + relative.as_posix())
        executable_count += 1
    return {
        "schema_version": 1, "accepted": True, "evidence_class": "stage_byte_integrity",
        "source": source.copy(), "source_manifest_sha256": manifest_digest,
        "source_files_verified": len(manifest), "generated_project_verified": project_layout is not None,
        "engine_binary": {"path": str(engine), "sha256": engine_actual},
        "dependency_files_verified": len(expected_files), "native_libraries_renamed": native_count,
        "extension_descriptors_transformed": descriptor_count,
        "executable_source_files_inventoried": executable_count,
    }
