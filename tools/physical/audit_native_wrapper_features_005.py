#!/usr/bin/env python3
"""Audit archived native source features without rebuilding or modifying inputs."""
from __future__ import annotations

import argparse
import copy
import gzip
import json
from pathlib import Path
import subprocess
import tomllib
import traceback

from native_candidate import checked_file, digest, read_json
from native_momentum_005 import outside_checkout, resolved_features, write_json
from native_momentum_binding_005 import authenticate_binding
from native_momentum_probe import PROBE_SOURCE_SHA256, RUST_TOOLCHAIN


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


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-candidate", type=Path, required=True)
    parser.add_argument("--native-source-work", type=Path, required=True)
    parser.add_argument("--oracle-build", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    work, output = args.work.resolve(), args.output.resolve()
    outside_checkout(work)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Metadata work directory must be empty")
    for source in (args.native_source_work.resolve(), args.native_candidate.parent.resolve()):
        if work == source or work.is_relative_to(source) or source.is_relative_to(work):
            raise ValueError("Metadata work must be separate from authenticated inputs")
    work.mkdir(parents=True, exist_ok=True)
    output.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "status": "AUDIT_FAILED",
               "scope": "Metadata-only resolved-feature audit; no native compilation or new physical qualification",
               "original_inputs_modified": False, "native_rebuilt": False,
               "audit_source_files": {name: digest(Path(__file__).with_name(name)) for name in (
                   "audit_native_wrapper_features_005.py", "native_momentum_binding_005.py",
                   "native_momentum_005.py", "native_candidate.py")}}
    try:
        binding = authenticate_binding(args.native_candidate, args.native_source_work)
        oracle = read_json(args.oracle_build)
        if oracle.get("status") != "BUILT_NOT_PHYSICS_QUALIFIED" or oracle.get("original_probe_sha256") != PROBE_SOURCE_SHA256:
            raise ValueError("Audit requires a completed build of the unchanged original oracle")
        bound = oracle.get("bound_native_candidate", {})
        for key in ("manifest_sha256", "build_receipt_sha256", "source_inventory_sha256"):
            if bound.get(key) != binding["receipt"][key]:
                raise ValueError("Original oracle is bound to a different native candidate: " + key)
        expected = oracle["probe_feature_union"]
        if expected != oracle["wrapper_feature_union"]:
            raise ValueError("Original oracle feature union differs from its original wrapper control")
        receipt["binding"] = binding["receipt"]
        receipt["oracle_build_sha256"] = digest(args.oracle_build)
        wrapper = work / "metadata-wrapper"
        receipt["patch_path_translations"] = relocated_wrapper(binding, wrapper)
        receipt["original_wrapper_manifest_sha256"] = digest(binding["roots"]["godot-rapier-wrapper"] / "Cargo.toml")
        receipt["metadata_wrapper_manifest_sha256"] = digest(wrapper / "Cargo.toml")
        lock_hash = digest(wrapper / "Cargo.lock")
        command = ["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline",
                   "--format-version=1", "--features", ",".join(binding["receipt"]["runtime_3d_features"])]
        run = subprocess.run(command, cwd=wrapper, capture_output=True, timeout=180)
        (output / "cargo-metadata-stderr.log").write_bytes(run.stderr)
        (output / "cargo-metadata.json.gz").write_bytes(gzip.compress(run.stdout, mtime=0))
        receipt["command"] = command
        receipt["returncode"] = run.returncode
        receipt["metadata_gzip_sha256"] = digest(output / "cargo-metadata.json.gz")
        if run.returncode:
            raise RuntimeError("Locked metadata command failed; retained stderr contains the result")
        actual = resolved_features(json.loads(run.stdout), {name: row["version"] for name, row in expected.items()})
        receipt["actual_wrapper_feature_union"] = actual
        receipt["original_oracle_feature_union"] = expected
        if actual != expected:
            raise ValueError("Archived actual wrapper and original oracle features differ")
        if digest(wrapper / "Cargo.lock") != lock_hash:
            raise ValueError("Metadata command modified the candidate lock")
        receipt["immutable_lock_sha256"] = lock_hash
        authenticate_binding(args.native_candidate, args.native_source_work)
        receipt["original_inputs_reauthenticated_after_audit"] = True
        receipt["status"] = "RESOLVED_FEATURE_UNION_MATCH"
        return 0
    except Exception as error:
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        (output / "audit-exception.txt").write_text(traceback.format_exc(), encoding="utf-8")
        return 1
    finally:
        write_json(output / "native-wrapper-feature-audit.json", receipt)
        print(json.dumps({key: receipt[key] for key in ("status", "scope", "native_rebuilt")}), flush=True)


if __name__ == "__main__":
    raise SystemExit(main())
