"""Authenticate the exact built native source used by the unchanged momentum oracle."""
from __future__ import annotations

import copy
import json
import tomllib
from pathlib import Path

from native_candidate import checked_file, digest, read_json, relative


def source_rows(root: Path) -> list[dict]:
    files = [p for p in root.rglob("*.rs")
             if not any(part in ("target", ".git") for part in p.relative_to(root).parts)]
    files.extend(p for p in (root / "Cargo.toml", root / "Cargo.lock") if p.is_file())
    return [{"path": p.relative_to(root).as_posix(), "bytes": p.stat().st_size,
             "sha256": digest(p)} for p in sorted(files, key=lambda p: p.relative_to(root).as_posix())]


def canonical_rows(rows: list[dict]) -> list[dict]:
    """Inventory order follows host Path semantics; file identities do not."""
    if len({row["path"] for row in rows}) != len(rows):
        raise ValueError("Native source inventory contains duplicate paths")
    return sorted(rows, key=lambda row: row["path"])


def authenticate_binding(manifest_path: Path, source_work: Path) -> dict:
    """Require a completed four-library build and its before/after source proof.

    A source inventory reconstructed after compilation is deliberately
    insufficient. Older candidates without that receipt remain legacy controls.
    """
    manifest_path = manifest_path.resolve(strict=True)
    package = manifest_path.parent
    manifest = read_json(manifest_path)
    build_spec = manifest["build_receipt"]
    build_path = checked_file(package, build_spec["path"], build_spec["sha256"])
    build = read_json(build_path)
    if build.get("status") != "BUILT_NOT_QUALIFIED":
        raise ValueError("Source binding requires a completed native build")
    spec = build.get("native_source_inventory", {})
    if spec.get("verified_before_and_after_build") is not True or manifest.get("native_source_inventory") != spec:
        raise ValueError("Native candidate lacks the before/after actual-source inventory")
    inventory_path = checked_file(package, spec["path"], spec["sha256"])
    inventory = read_json(inventory_path)
    allowed = {"rapier2d", "rapier3d", "parry3d", "godot-rapier-wrapper"}
    if not {"rapier2d", "rapier3d", "godot-rapier-wrapper"} <= inventory.keys() or inventory.keys() - allowed:
        raise ValueError("Unsupported or incomplete native source family")
    source_work = source_work.resolve(strict=True)
    roots = {}
    for name, expected in inventory.items():
        root = source_work / ("wrapper" if name == "godot-rapier-wrapper" else "sources/" + name)
        for row in expected:
            local = root / relative(row["path"])
            if not local.resolve(strict=True).is_relative_to(root.resolve(strict=True)):
                raise ValueError("Native source escaped its authenticated crate")
        if source_rows(root) != canonical_rows(expected):
            raise ValueError("Actual native source differs from the four-library build: " + name)
        roots[name] = root
    files = manifest.get("files", [])
    if len(files) != 4 or {(r.get("dimension"), r.get("role")) for r in files} != {
            (d, role) for d in ("2d", "3d") for role in ("runtime", "editor")}:
        raise ValueError("Source-bound candidate must contain four distinct native roles")
    for row in files:
        checked_file(package, row["path"], row["sha256"], row["bytes"])
    actual = [r["features"] for r in build["feature_unions"]
              if r["dimension"] == "3d" and r["role"] == "runtime"]
    expected = ["serde-serialize", "parallel", "single-dim3", "api-custom"]
    if actual != [expected]:
        raise ValueError("The historical original oracle does not cover this wrapper feature request")
    return {
        "roots": roots, "inventory": inventory, "build": build,
        "receipt": {
            "candidate_id": manifest["candidate_id"],
            "manifest_sha256": digest(manifest_path), "build_receipt_sha256": digest(build_path),
            "source_inventory_sha256": digest(inventory_path),
            "verified_before_and_after_four_library_build": True,
            "runtime_3d_features": expected,
            "built_libraries": files,
            "source_inventory": inventory,
            "scope": "Exact native Rapier/Parry source and wrapper feature union; the native oracle remains distinct from actual Godot application tests",
        },
    }


def overlay_bound_crate(binding: dict, name: str, destination: Path) -> None:
    """Overlay every authenticated native source onto its pinned original archive."""
    root = binding["roots"][name]
    expected = binding["inventory"][name]
    allowed = {row["path"] for row in expected}
    # A candidate may deliberately delete a Rust source. Preserve that source
    # tree exactly instead of leaving the original archive's deleted file behind.
    for row in source_rows(destination):
        if row["path"] not in allowed:
            (destination / relative(row["path"])).unlink()
    for row in expected:
        source = checked_file(root, row["path"], row["sha256"], row["bytes"])
        target = destination / relative(row["path"])
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(source.read_bytes())
    if source_rows(destination) != canonical_rows(expected):
        raise ValueError("Source-bound native crate copy failed byte authentication: " + name)


def relocated_wrapper(binding: dict, destination: Path) -> list[dict]:
    """Copy authenticated wrapper files; translate only generated patch paths."""
    if destination.exists():
        raise ValueError("Metadata wrapper destination must not exist")
    original = binding["roots"]["godot-rapier-wrapper"]
    for row in binding["inventory"]["godot-rapier-wrapper"]:
        source = checked_file(original, row["path"], row["sha256"], row["bytes"])
        target = destination / row["path"]
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(source.read_bytes())
    manifest = destination / "Cargo.toml"
    text = manifest.read_bytes().decode("utf-8")
    before = tomllib.loads(text)
    expected = copy.deepcopy(before)
    patches = before.get("patch", {}).get("crates-io", {})
    names = set(binding["roots"]) - {"godot-rapier-wrapper"}
    if set(patches) != names:
        raise ValueError("Wrapper patch set differs from authenticated native sources")
    translations = []
    for name in sorted(names):
        spec = patches[name]
        if set(spec) != {"path"} or not isinstance(spec["path"], str):
            raise ValueError("Only the native builder's path-only patches may be relocated")
        old_path = spec["path"]
        new_path = str(binding["roots"][name].resolve(strict=True))
        old_line = name + " = { path = " + json.dumps(old_path) + " }"
        new_line = name + " = { path = " + json.dumps(new_path) + " }"
        if text.count(old_line) != 1:
            raise ValueError("Native builder patch declaration is not uniquely identified: " + name)
        text = text.replace(old_line, new_line, 1)
        expected["patch"]["crates-io"][name]["path"] = new_path
        translations.append({"crate": name, "original_path": old_path, "metadata_path": new_path})
    if tomllib.loads(text) != expected:
        raise ValueError("Metadata relocation changed more than native patch paths")
    manifest.write_bytes(text.encode("utf-8"))
    return translations

