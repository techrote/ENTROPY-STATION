"""Authenticate LF/CRLF-only changes to SOURCE texture import metadata.

This does not change the source manifest or authorize image/parameter changes.
The dependency import policy remains in stage_integrity.py and run_lab.py.
Observed Windows 2ea00e evidence contains 137 EOL-only changes and no field
changes. Cache remaps and other generated fields therefore remain unqualified.
"""
from __future__ import annotations

import base64
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
from typing import Any

ORIGINALS = "source-import-originals.json"
LAYOUT = "source-import-metadata-layout.json"
MAX_IMPORT_BYTES = 1024 * 1024
MAX_IMPORT_FILES = 16384


class SourceTextureImportError(ValueError):
    """Source metadata changed beyond authenticated LF/CRLF conversion."""


def _sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _pairs(pairs: list[tuple[str, Any]]) -> dict:
    result = {}
    for key, value in pairs:
        if key in result:
            raise SourceTextureImportError("Duplicate JSON key: " + key)
        result[key] = value
    return result


def _constant(value: str) -> None:
    raise SourceTextureImportError("Nonfinite JSON value: " + value)


def _json(data: str) -> Any:
    return json.loads(data, object_pairs_hook=_pairs, parse_constant=_constant)


def _read(path: Path) -> Any:
    try:
        return _json(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise SourceTextureImportError("Cannot read source import record: " + str(path)) from exc


def _write(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, ensure_ascii=True) + "\n", encoding="utf-8")


def _digest(value: Any) -> str:
    if not isinstance(value, str) or re.fullmatch(r"[0-9a-f]{64}", value) is None:
        raise SourceTextureImportError("Invalid source import SHA-256")
    return value


def _relative(value: Any) -> str:
    if not isinstance(value, str) or not value or "\\" in value or ":" in value or "\x00" in value:
        raise SourceTextureImportError("Invalid source import relative path: " + repr(value))
    parsed = PurePosixPath(value)
    if parsed.is_absolute() or ".." in parsed.parts or parsed.as_posix() != value:
        raise SourceTextureImportError("Noncanonical source import path: " + value)
    return value


def _file(root: Path, relative: str) -> Path:
    relative = _relative(relative)
    try:
        path = (root / relative).resolve(strict=True)
        path.relative_to(root)
    except (ValueError, OSError) as exc:
        raise SourceTextureImportError("Missing source import file or path outside stage: " + relative) from exc
    if not path.is_file():
        raise SourceTextureImportError("Source import path is not a file: " + relative)
    return path


def _bytes(value: Any) -> bytes:
    if not isinstance(value, str) or len(value) > (MAX_IMPORT_BYTES + 2) // 3 * 4:
        raise SourceTextureImportError("Invalid source import byte record")
    try:
        result = base64.b64decode(value, validate=True)
    except (ValueError, TypeError) as exc:
        raise SourceTextureImportError("Invalid source import base64 bytes") from exc
    if len(result) > MAX_IMPORT_BYTES:
        raise SourceTextureImportError("Source import metadata exceeds size bound")
    return result


def _encoded(data: bytes) -> str:
    return base64.b64encode(data).decode("ascii")


def _normalized_eol(data: bytes) -> bytes:
    # The observed platform transformation is LF <-> CRLF. Preserve bare CR,
    # all Unicode separators, whitespace, comments and every field verbatim.
    return data.replace(b"\r\n", b"\n")


def _parse(data: bytes) -> dict:
    """Bounded ConfigFile framing, preserving protected bytes; never eval Variant."""
    if len(data) > MAX_IMPORT_BYTES:
        raise SourceTextureImportError("Source import metadata exceeds size bound")
    try:
        text = _normalized_eol(data).decode("utf-8")
    except UnicodeError as exc:
        raise SourceTextureImportError("Source import metadata is not UTF-8") from exc
    lines = text.splitlines(keepends=True)
    if len(lines) > 4096 or any(len(line) > 8192 for line in lines):
        raise SourceTextureImportError("Source import metadata exceeds line bound")
    sections: dict[str, dict[str, str]] = {}
    protected: list[str] = []
    section = ""
    index = 0
    while index < len(lines):
        raw = lines[index]
        line = raw.strip()
        if not line or line.startswith((";", "#")):
            protected.append(raw)
            index += 1
            continue
        header = re.fullmatch(r"\[([A-Za-z_][A-Za-z0-9_]*)\]", line)
        if header:
            section = header.group(1)
            if section in sections:
                raise SourceTextureImportError("Duplicate source import section: " + section)
            sections[section] = {}
            protected.append(raw)
            index += 1
            continue
        match = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_/.:-]*)\s*=(.*)", line)
        if not section or match is None:
            raise SourceTextureImportError("Unrecognized source import assignment")
        key = match.group(1)
        if key in sections[section]:
            raise SourceTextureImportError("Duplicate source import field: " + section + "." + key)
        block = [raw]
        value_parts = [match.group(2)]
        stack: list[str] = []
        quoted = False
        escaped = False
        scan = match.group(2)
        while True:
            for char in scan:
                if quoted:
                    if escaped:
                        escaped = False
                    elif char == "\\":
                        escaped = True
                    elif char == '"':
                        quoted = False
                elif char == '"':
                    quoted = True
                elif char in "[{(":
                    stack.append(char)
                elif char in "]})":
                    if not stack or stack.pop() != {"]": "[", "}": "{", ")": "("}[char]:
                        raise SourceTextureImportError("Unbalanced source import value")
            if not stack and not quoted:
                break
            index += 1
            if index >= len(lines):
                raise SourceTextureImportError("Unterminated source import value")
            block.append(lines[index])
            scan = lines[index].rstrip("\n")
            value_parts.append(scan)
        sections[section][key] = "\n".join(value_parts)
        protected.extend(block)
        index += 1
    if set(sections) != {"remap", "deps", "params"}:
        raise SourceTextureImportError("Unexpected source texture import sections")
    return {"sections": sections, "protected": "".join(protected)}


def _scalar(value: Any, label: str) -> str:
    try:
        result = _json(value) if isinstance(value, str) else None
    except (ValueError, json.JSONDecodeError) as exc:
        raise SourceTextureImportError("Invalid source import scalar: " + label) from exc
    if not isinstance(result, str):
        raise SourceTextureImportError("Expected source import string: " + label)
    return result


def _cache_path(value: str) -> str:
    if not value.startswith("res://.godot/imported/"):
        raise SourceTextureImportError("Generated texture path leaves imported cache: " + value)
    relative = _relative(value.removeprefix("res://"))
    if PurePosixPath(relative).suffix != ".ctex":
        raise SourceTextureImportError("Generated texture path is not a compressed texture")
    return value


def compare_imports(original: bytes, generated: bytes, relative: str) -> dict:
    """Report every field delta; only exact LF/CRLF conversion is qualified."""
    before = _parse(original)
    after = _parse(generated)
    changes = []
    for section in sorted(set(before["sections"]) | set(after["sections"])):
        old = before["sections"].get(section, {})
        new = after["sections"].get(section, {})
        for key in sorted(set(old) | set(new)):
            if old.get(key) != new.get(key):
                changes.append({"section": section, "field": key, "original": old.get(key),
                                "generated": new.get(key), "allowed": False})
    errors = []
    if changes:
        errors.append("Source import field changes are not qualified; only LF/CRLF conversion is allowed")
    normalized_equal = _normalized_eol(original) == _normalized_eol(generated)
    if not normalized_equal:
        errors.append("Source import bytes changed beyond qualified LF/CRLF normalization")
    try:
        for parsed in (before, after):
            sections = parsed["sections"]
            remap = sections["remap"]
            if _scalar(remap.get("importer"), "importer") != "texture":
                raise SourceTextureImportError("Only source texture imports may regenerate")
            if _scalar(remap.get("type"), "type") != "CompressedTexture2D":
                raise SourceTextureImportError("Only CompressedTexture2D source imports may regenerate")
            _scalar(remap.get("uid"), "uid")
            source = _scalar(sections["deps"].get("source_file"), "source_file")
            if source != "res://" + relative.removesuffix(".import"):
                raise SourceTextureImportError("Source import names a different source image")
            paths = {_cache_path(_scalar(value, key)) for key, value in remap.items()
                     if key == "path" or re.fullmatch(r"path\.[A-Za-z0-9_-]+", key)}
            destinations = _json(sections["deps"].get("dest_files", "null"))
            if (not isinstance(destinations, list) or not destinations or
                    any(not isinstance(value, str) for value in destinations) or
                    len(set(destinations)) != len(destinations) or
                    {_cache_path(value) for value in destinations} != paths):
                raise SourceTextureImportError("Texture remap paths and destination files disagree")
            if not isinstance(_json(remap.get("metadata", "null")), dict):
                raise SourceTextureImportError("Texture import metadata must be a plain JSON dictionary")
    except (ValueError, TypeError, json.JSONDecodeError) as exc:
        errors.append(str(exc))
    return {"changed_fields": changes, "errors": errors, "policy": "source_texture_lf_crlf_only",
            "eol_only": original != generated and normalized_equal}


def _context(root: Path) -> tuple[dict, dict, str, str]:
    receipt = _read(_file(root, "physical-stage.json"))
    manifest_bytes = _file(root, "physical-source-files.json").read_bytes()
    manifest_hash = _sha(manifest_bytes)
    manifest = _json(manifest_bytes.decode("utf-8"))
    if (receipt.get("schema_version") != 2 or not isinstance(manifest, dict) or
            manifest_hash != _digest(receipt["source"].get("content_sha256")) or
            receipt["source"].get("file_count") != len(manifest)):
        raise SourceTextureImportError("Source import preparation requires an authenticated schema-2 manifest")
    engine_hash = _digest(receipt["dependencies"].get("engine_binary_sha256"))
    engine = Path(receipt["dependencies"].get("engine_path", ""))
    if not engine.is_file() or _sha(engine.read_bytes()) != engine_hash:
        raise SourceTextureImportError("Source import generator engine bytes changed")
    return receipt, manifest, manifest_hash, engine_hash


def capture_source_import_originals(stage: Path | str) -> dict:
    """Run before Godot import; bind original bytes to the unchanged manifest."""
    root = Path(stage).resolve(strict=True)
    _, manifest, manifest_hash, engine_hash = _context(root)
    if ORIGINALS in manifest or LAYOUT in manifest or (root / ORIGINALS).exists():
        raise SourceTextureImportError("Source import capture would overwrite existing provenance")
    files = {}
    for relative, expected in manifest.items():
        if not relative.endswith(".import"):
            continue
        data = _file(root, relative).read_bytes()
        if len(data) > MAX_IMPORT_BYTES or _sha(data) != _digest(expected):
            raise SourceTextureImportError("Original source import does not match canonical bytes: " + relative)
        files[relative] = {"sha256": expected, "bytes_base64": _encoded(data)}
    if len(files) > MAX_IMPORT_FILES:
        raise SourceTextureImportError("Source import inventory exceeds bound")
    record = {"schema_version": 1, "source_manifest_sha256": manifest_hash,
              "generator_engine_sha256": engine_hash, "files": files}
    _write(root / ORIGINALS, record)
    return record


def _verify_row(root: Path, row: dict, manifest: dict, engine_hash: str) -> dict:
    relative = _relative(row.get("path"))
    if relative not in manifest or not relative.endswith(".import"):
        raise SourceTextureImportError("Source texture ledger path is absent from canonical manifest: " + relative)
    original = _bytes(row.get("upstream_bytes_base64"))
    generated = _bytes(row.get("generated_bytes_base64"))
    if (_sha(original) != _digest(row.get("upstream_sha256")) or
            row["upstream_sha256"] != _digest(manifest[relative])):
        raise SourceTextureImportError("Source texture ledger original bytes differ from canonical manifest: " + relative)
    if row.get("generator_engine_sha256") != engine_hash:
        raise SourceTextureImportError("Source texture ledger names a different generator engine")
    if _sha(generated) != _digest(row.get("generated_sha256")) or _file(root, relative).read_bytes() != generated:
        raise SourceTextureImportError("Source texture ledger generated bytes do not match staged file: " + relative)
    image = relative.removesuffix(".import")
    if (row.get("source_file") != image or image not in manifest or
            row.get("source_sha256") != manifest[image] or
            _sha(_file(root, image).read_bytes()) != _digest(manifest[image])):
        raise SourceTextureImportError("Original source image bytes are not canonical: " + image)
    comparison = compare_imports(original, generated, relative)
    if comparison["errors"]:
        raise SourceTextureImportError(relative + ": " + "; ".join(comparison["errors"]))
    return {"path": relative, "upstream_sha256": row["upstream_sha256"],
            "generated_sha256": row["generated_sha256"], "generator_engine_sha256": engine_hash,
            "source_file": image, "source_sha256": manifest[image], **comparison}


def verify_source_import_metadata(stage: Path | str, manifest: dict,
                                  manifest_hash: str, engine_hash: str) -> dict:
    root = Path(stage).resolve(strict=True)
    ledger = _read(_file(root, LAYOUT))
    if (not isinstance(ledger, dict) or ledger.get("schema_version") != 1 or
            ledger.get("source_manifest_sha256") != manifest_hash or
            ledger.get("generator_engine_sha256") != engine_hash or
            not isinstance(ledger.get("rows"), list) or len(ledger["rows"]) > MAX_IMPORT_FILES):
        raise SourceTextureImportError("Invalid authenticated source texture import ledger")
    evidence = []
    transformations = {}
    for row in ledger["rows"]:
        if not isinstance(row, dict):
            raise SourceTextureImportError("Invalid source texture import ledger row")
        item = _verify_row(root, row, manifest, engine_hash)
        if item["path"] in transformations:
            raise SourceTextureImportError("Duplicate source texture import transformation")
        transformations[item["path"]] = item["generated_sha256"]
        evidence.append(item)
    return {"transformations": transformations, "evidence": evidence}


def record_source_import_metadata(stage: Path | str, diagnostics_path: Path | str) -> dict:
    """After import, always preserve diagnostic bytes/deltas before refusal."""
    root = Path(stage).resolve(strict=True)
    diagnostics: dict[str, Any] = {"schema_version": 1, "status": "FAIL", "rows": [], "errors": []}
    try:
        _, manifest, manifest_hash, engine_hash = _context(root)
        diagnostics.update(source_manifest_sha256=manifest_hash, generator_engine_sha256=engine_hash)
        originals = _read(_file(root, ORIGINALS))
        expected = {name for name in manifest if name.endswith(".import")}
        if (originals.get("schema_version") != 1 or originals.get("source_manifest_sha256") != manifest_hash or
                originals.get("generator_engine_sha256") != engine_hash or
                not isinstance(originals.get("files"), dict) or set(originals["files"]) != expected or
                len(expected) > MAX_IMPORT_FILES):
            raise SourceTextureImportError("Original source import capture is incomplete or bound to another stage")
        for relative in sorted(expected):
            saved = originals["files"][relative]
            original = _bytes(saved.get("bytes_base64"))
            if _sha(original) != _digest(manifest[relative]) or saved.get("sha256") != manifest[relative]:
                raise SourceTextureImportError("Captured original source import bytes changed: " + relative)
            generated = _file(root, relative).read_bytes()
            if generated == original:
                continue
            image = relative.removesuffix(".import")
            row = {"path": relative, "upstream_sha256": manifest[relative],
                   "upstream_bytes_base64": _encoded(original), "generated_sha256": _sha(generated),
                   "generated_bytes_base64": _encoded(generated), "generator_engine_sha256": engine_hash,
                   "source_file": image, "source_sha256": manifest.get(image)}
            try:
                row.update(compare_imports(original, generated, relative))
                _verify_row(root, row, manifest, engine_hash)
                row["accepted"] = True
            except (ValueError, OSError, UnicodeError) as exc:
                row["accepted"] = False
                row["error"] = str(exc)
                diagnostics["errors"].append(relative + ": " + str(exc))
            diagnostics["rows"].append(row)
        diagnostics["source_import_files_inspected"] = len(expected)
        if diagnostics["errors"]:
            raise SourceTextureImportError("Source texture regeneration exceeded the qualified LF/CRLF-only policy; see " + str(diagnostics_path))
        ledger = {"schema_version": 1, "source_manifest_sha256": manifest_hash,
                  "generator_engine_sha256": engine_hash, "rows": diagnostics["rows"]}
        _write(root / LAYOUT, ledger)
        verified = verify_source_import_metadata(root, manifest, manifest_hash, engine_hash)
        diagnostics["status"] = "PASS"
        diagnostics["transformed_source_imports"] = len(verified["transformations"])
        return verified
    except (ValueError, OSError, UnicodeError, KeyError, TypeError) as exc:
        diagnostics["error"] = str(exc)
        raise SourceTextureImportError(str(exc)) from exc
    finally:
        _write(Path(diagnostics_path), diagnostics)
