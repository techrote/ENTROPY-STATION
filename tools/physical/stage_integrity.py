"""Verify staged source and dependency bytes before rendering or exporting.

Recovered from the recorded implementation after executor loss. No downloads,
mutations or engine execution occur here. Requalify this recovered commit.
"""
from __future__ import annotations
import re
import importlib.util
import hashlib
import json
from pathlib import Path, PurePosixPath
from typing import Any

EXECUTABLE_SOURCE_SUFFIXES = {".gd", ".gdshader", ".tscn", ".tres", ".gdextension", ".scn", ".res"}
GENERATED_DIRECTORIES = {".godot", "__pycache__", ".pytest_cache", ".mypy_cache", "artifacts"}
REQUIRED_GENERATED_CONFIGURATION = {"override.cfg", ".godot/extension_list.cfg"}
REGISTERED_EXTENSION_PATHS = {
    "res://addons/godot-rapier2d/godot-rapier2d.gdextension",
    "res://addons/godot-rapier3d/godot-rapier3d.gdextension",
}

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

def _texture_importer(path: Path, relative: str) -> None:
    """Read only the remap importer scalar, not Godot's full Variant grammar."""
    if path.stat().st_size > 1024 * 1024:
        raise StageIntegrityError("Texture import metadata exceeds size bound: " + relative)
    in_remap = False
    remap_seen = False
    importer = None
    try:
        with path.open("r", encoding="utf-8") as stream:
            for index, raw in enumerate(stream):
                if index >= 4096 or len(raw) > 8192:
                    raise StageIntegrityError("Texture import metadata exceeds line bound: " + relative)
                line = raw.strip()
                if not line or line.startswith((";", "#")):
                    continue
                if line == "[remap]":
                    if remap_seen:
                        raise StageIntegrityError("Duplicate texture remap section: " + relative)
                    in_remap = True
                    remap_seen = True
                    continue
                if re.fullmatch(r"\[[A-Za-z_][A-Za-z0-9_/ -]*\]", line):
                    in_remap = False
                    continue
                if in_remap and re.match(r"importer\b", line):
                    if importer is not None:
                        raise StageIntegrityError("Duplicate texture importer scalar: " + relative)
                    match = re.fullmatch(r'importer\s*=\s*"([^"\\]*)"\s*', line)
                    if match is None:
                        raise StageIntegrityError("Invalid texture importer scalar: " + relative)
                    importer = match.group(1)
    except (OSError, UnicodeError) as exc:
        raise StageIntegrityError("Invalid texture import metadata contents: " + relative) from exc
    if not remap_seen or importer != "texture":
        raise StageIntegrityError("Only the texture importer may regenerate authenticated metadata: " + relative)

def _registered_extensions(path: Path) -> list[str]:
    """Godot's registry is one res:// descriptor path per line, not ConfigFile."""
    if path.stat().st_size > 65536:
        raise StageIntegrityError("Extension registry exceeds size bound")
    result = []
    try:
        with path.open("r", encoding="utf-8") as stream:
            for index, raw in enumerate(stream):
                if index >= 256 or len(raw) > 4096:
                    raise StageIntegrityError("Extension registry exceeds line bound")
                value = raw.strip()
                if not value:
                    continue
                if value not in REGISTERED_EXTENSION_PATHS:
                    raise StageIntegrityError("Unexpected registered extension path: " + value)
                if value in result:
                    raise StageIntegrityError("Duplicate registered extension path: " + value)
                result.append(value)
    except (OSError, UnicodeError) as exc:
        raise StageIntegrityError("Cannot read generated extension registry") from exc
    if set(result) != REGISTERED_EXTENSION_PATHS:
        raise StageIntegrityError("Extension registry does not register both authenticated backends")
    return result

def _verify_generated_configuration(root: Path, receipt: dict, manifest: dict,
                                    project_layout: dict | None,
                                    dependencies: dict[str, str],
                                    engine_actual: str) -> dict:
    if receipt["schema_version"] == 1:
        # Historical receipts did not bind these files. This result must not
        # retroactively attribute schema-2 guarantees to already recorded runs.
        return {"status": "legacy_unbound_configuration", "files_verified": 0,
                "stage_schema_version": 1, "override_removed_for_export": False,
                "extension_registry_regenerated": False, "registered_extension_paths": []}
    configured = receipt.get("generated_configuration")
    if not isinstance(configured, dict) or not REQUIRED_GENERATED_CONFIGURATION.issubset(configured):
        raise StageIntegrityError("Schema-2 stage requires both generated configuration hashes")
    if len(configured) > 1024:
        raise StageIntegrityError("Generated configuration inventory exceeds bound")
    expected = {_relative(path): _digest(value, "generated configuration " + path)
                for path, value in configured.items()}
    for extension in REGISTERED_EXTENSION_PATHS:
        if extension.removeprefix("res://") not in dependencies:
            raise StageIntegrityError("Missing authenticated registered extension descriptor: " + extension)
    generator_evidence = None
    if project_layout is not None:
        generator = _relative(project_layout.get("generator_source_path"))
        if generator not in manifest:
            raise StageIntegrityError("Unrecorded project generator source: " + generator)
        generator_sha = _digest(project_layout.get("generator_source_sha256"), "project generator source")
        if generator_sha != manifest[generator]:
            raise StageIntegrityError("Project generator source hash differs from authenticated source")
        # The normal source loop already checked this file; keep the binding
        # explicit here so this helper is safe if its calling order changes.
        _expect_file(root, generator, generator_sha, "Project generator source")
        generator_evidence = {"path": generator, "sha256": generator_sha}

    registry_layout = None
    if (root / "extension-list-layout.json").exists():
        registry_layout = _json(_file(root, "extension-list-layout.json"))
        if not isinstance(registry_layout, dict):
            raise StageIntegrityError("Invalid extension registry regeneration ledger")
        upstream = _digest(registry_layout.get("upstream_sha256"), "extension registry upstream")
        generated = _digest(registry_layout.get("generated_sha256"), "extension registry generated")
        generator = _digest(registry_layout.get("generator_engine_sha256"), "extension registry engine")
        if upstream != expected[".godot/extension_list.cfg"]:
            raise StageIntegrityError("Extension registry ledger names different source configuration")
        if generator != engine_actual:
            raise StageIntegrityError("Extension registry ledger names a different generator engine")
        paths = registry_layout.get("registered_extension_paths")
        if (not isinstance(paths, list) or len(paths) != 2
                or any(not isinstance(value, str) for value in paths)
                or set(paths) != REGISTERED_EXTENSION_PATHS):
            raise StageIntegrityError("Extension registry ledger has unexpected registered paths")
        _expect_file(root, ".godot/extension_list.cfg", generated, "Generated extension registry")

    verified = {}
    removed_override = False
    for relative, original in expected.items():
        if relative == "override.cfg" and not (root / relative).exists():
            if project_layout is None:
                raise StageIntegrityError("Missing override has no authenticated export project ledger")
            removed = _digest(project_layout.get("removed_override_sha256"), "removed override")
            if removed != original:
                raise StageIntegrityError("Export ledger names a different removed override")
            removed_override = True
            continue
        actual_expected = original
        if relative == ".godot/extension_list.cfg" and registry_layout is not None:
            actual_expected = registry_layout["generated_sha256"]
        verified[relative] = _expect_file(root, relative, actual_expected, "Generated configuration")
    registered = _registered_extensions(_file(root, ".godot/extension_list.cfg"))
    return {"status": "generated_configuration_verified", "files_verified": len(verified),
            "stage_schema_version": 2, "sha256": verified,
            "override_removed_for_export": removed_override,
            "removed_override_sha256": expected["override.cfg"] if removed_override else None,
            "project_generator_source": generator_evidence,
            "extension_registry_regenerated": registry_layout is not None,
            "registered_extension_paths": registered,
            "extension_registry_layout": registry_layout}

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
    stage_schema = receipt.get("schema_version")
    if type(stage_schema) is not int or stage_schema not in (1, 2):
        raise StageIntegrityError("Unsupported stage receipt schema_version")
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
    source_imports = {"transformations": {}, "evidence": []}
    if (root / "source-import-metadata-layout.json").exists():
        # Additive SOURCE policy; keep the selected donor's dependency ledger
        # and every existing verification gate intact. Original source bytes
        # remain bound to the canonical manifest, never replaced in it.
        spec = importlib.util.spec_from_file_location(
            "es_source_texture_imports", Path(__file__).with_name("source_texture_imports.py"))
        helper = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(helper)
        try:
            source_imports = helper.verify_source_import_metadata(root, manifest, manifest_digest,
                _digest(dependencies.get("engine_binary_sha256"), "source import generator engine"))
        except (ValueError, OSError, TypeError, KeyError) as exc:
            raise StageIntegrityError("Source texture import verification failed: " + str(exc)) from exc
    for relative, expected in manifest.items():
        relative = _relative(relative)
        expected = _digest(expected, relative)
        if relative == "project.godot" and project_layout is not None:
            expected = project_layout["generated_sha256"]
        if relative in source_imports["transformations"]:
            expected = source_imports["transformations"][relative]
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
    import_rows = []
    if (root / "import-metadata-layout.json").exists():
        import_rows = _json(_file(root, "import-metadata-layout.json"))
        if not isinstance(import_rows, list):
            raise StageIntegrityError("Invalid texture import metadata layout")
    import_transformations = {}
    import_evidence = []
    for row in import_rows:
        if not isinstance(row, dict):
            raise StageIntegrityError("Invalid texture import metadata row")
        relative = _relative(row.get("path"))
        if relative not in expected_files or not relative.endswith(".import"):
            raise StageIntegrityError("Texture import transformation is not an authenticated import file: " + relative)
        if relative in import_transformations or relative in transformations:
            raise StageIntegrityError("Duplicate texture import transformation: " + relative)
        upstream = _digest(row.get("upstream_sha256"), relative + " import upstream")
        generated = _digest(row.get("generated_sha256"), relative + " regenerated import")
        generator = _digest(row.get("generator_engine_sha256"), relative + " import generator")
        if upstream != expected_files[relative]:
            raise StageIntegrityError("Texture import ledger does not match authenticated upstream bytes: " + relative)
        if generator != engine_actual:
            raise StageIntegrityError("Texture import ledger names a different generator engine: " + relative)
        path = _file(root, relative)
        _expect_file(root, relative, generated, "Texture import metadata")
        _texture_importer(path, relative)
        import_transformations[relative] = generated
        import_evidence.append({"path": relative, "upstream_sha256": upstream,
                                "generated_sha256": generated, "generator_engine_sha256": generator})
    for relative, expected in expected_files.items():
        exported, digest = transformations.get(relative, (relative, expected))
        if relative in import_transformations:
            digest = import_transformations[relative]
        _expect_file(root, exported, digest, "Dependency")
    configuration_evidence = _verify_generated_configuration(root, receipt, manifest, project_layout, expected_files, engine_actual)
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
        "schema_version": 2, "accepted": True, "evidence_class": "stage_byte_integrity",
        "stage_schema_version": stage_schema, "generated_configuration": configuration_evidence,
        "source": source.copy(), "source_manifest_sha256": manifest_digest,
        "source_files_verified": len(manifest), "generated_project_verified": project_layout is not None,
        "engine_binary": {"path": str(engine), "sha256": engine_actual},
        "dependency_files_verified": len(expected_files), "native_libraries_renamed": native_count,
        "extension_descriptors_transformed": descriptor_count,
        "texture_import_metadata_transformed": len(import_transformations),
        "texture_import_metadata": import_evidence,
        "source_texture_import_metadata_transformed": len(source_imports["transformations"]),
        "source_texture_import_metadata": source_imports["evidence"],
        "executable_source_files_inventoried": executable_count,
    }
