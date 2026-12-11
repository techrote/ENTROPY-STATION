"""Rebuild the pinned Rapier wrapper with the selected engine's complete API.

No collision or solver code is changed. Godot 4.8's mandatory Jolt-only angular
target methods explicitly preserve the documented non-Jolt behavior and warn.
Runtime/export and
documentation-enabled editor libraries are built separately for each dimension.
Each package is explicitly experimental and must be independently qualified.
"""
from __future__ import annotations
import argparse
import difflib
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import time
import tomllib
import traceback

from install_dependencies import acquire, extract_archive, load_lock, sha256
from run_lab import ROOT, run_logged, source_identity
from native_candidate import collect_rust_runtime_notices
from native_api_provenance import capture_api_inputs

WRAPPER_COMMIT = "7bd25b62de20078419f059e6a157df5ded350902"
RUST_TOOLCHAIN = "1.94.0"
WRAPPER_3D_SHA256 = "1783ae75113ad64fbaad550cc5b27e39124cf5586403fde48ea4611041d2c6f5"


def apply_godot48_contract(wrapper: Path, output: Path) -> dict:
    relative = "src/servers/rapier_physics_server_3d.rs"
    original = subprocess.check_output(["git", "show", "HEAD:" + relative], cwd=wrapper)
    if hashlib.sha256(original).hexdigest() != WRAPPER_3D_SHA256:
        raise RuntimeError("Godot 4.8 wrapper adaptation source hash mismatch")
    fragment = ROOT / "addons/rapier/experiments/compatibility-005/godot48_non_jolt_6dof.rs.inc"
    marker = "    fn generic_6dof_joint_set_param("
    text = original.decode("utf-8")
    if text.count(marker) != 1:
        raise RuntimeError("Godot 4.8 wrapper adaptation site changed")
    candidate = text.replace(marker, fragment.read_text(encoding="utf-8") + marker, 1).encode("utf-8")
    path = wrapper / relative
    if path.read_bytes() not in (original, candidate):
        raise RuntimeError("Refusing to overwrite unrelated wrapper 3D changes")
    path.write_bytes(candidate)
    for directory, data in (("wrapper-original", original), ("wrapper-candidate", candidate)):
        target = output / directory / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    (output / "wrapper-compatibility.patch").write_text("".join(difflib.unified_diff(
        text.splitlines(True), candidate.decode("utf-8").splitlines(True),
        fromfile="original/" + relative, tofile="candidate/" + relative)), encoding="utf-8")
    contract = ROOT / "docs/physics/backend-005/godot-48-required-6dof-contract.json"
    shutil.copy2(contract, output / "godot-48-required-6dof-contract.json")
    return {"path": relative, "original_sha256": WRAPPER_3D_SHA256, "candidate_sha256": sha256(path),
            "fragment_sha256": sha256(fragment), "native_solver_changed": False,
            "authenticated_engine_contract_sha256": sha256(contract),
            "contract": "Godot 4.8 documents quaternion 6DOF targets as Jolt-only; non-Jolt getter returns identity, setter explicitly warns and preserves legacy axis controls",
            "reference": "https://github.com/godotengine/godot/blob/6b1d9928daae3867beddb1110a99468b4b09cf34/doc/classes/PhysicsServer3D.xml"}


def write_json(path: Path, value: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")


def command(args, label, output, receipt, cwd=None, timeout=3600):
    args = [str(x) for x in args]
    print("ES_COMPAT_COMMAND " + json.dumps({"label": label, "command": args}), flush=True)
    row = run_logged(args, output / (label + ".log"), timeout=timeout, cwd=cwd)
    receipt.setdefault("commands", []).append(row)
    write_json(output / "native-build-progress.json", receipt)
    print("ES_COMPAT_COMMAND_RESULT " + json.dumps({"label": label, "returncode": row["returncode"], "elapsed_s": row["elapsed_s"]}), flush=True)
    if row["returncode"] != 0:
        raise RuntimeError(label + " failed; retained " + str(output / row["log"]))
    return (output / row["log"]).read_text(encoding="utf-8", errors="replace").strip()


def verify_root_only_lock_change(original: bytes, resolved: bytes) -> None:
    before = tomllib.loads(original.decode("utf-8"))
    after = tomllib.loads(resolved.decode("utf-8"))
    def dependencies(lock):
        return [p for p in lock["package"] if p["name"] != "godot-rapier"]
    if dependencies(before) != dependencies(after):
        raise RuntimeError("Compatibility rebuild changed transitive locked dependencies")


def acquire_engine(version: str, cache: Path, host: str):
    lock = load_lock()
    archive, receipt = acquire(lock["engines"][version]["assets"][host], cache / "archives")
    directory = cache / ("engine-" + version + "-" + host)
    filename = "Godot_v" + version + ("_linux.x86_64" if host == "linux" else "_win64_console.exe")
    engine = directory / filename
    # The caller owns this isolated cache. Existing bytes are rechecked against
    # the authenticated ZIP so a reused engine never relies on a filename alone.
    import zipfile
    with zipfile.ZipFile(archive) as source:
        if filename not in source.namelist() and host == "windows":
            filename = "Godot_v" + version + "_win64.exe"
            engine = directory / filename
        import hashlib
        expected = hashlib.sha256(source.read(filename)).hexdigest()
    if not engine.is_file() or sha256(engine) != expected:
        extract_archive(archive, directory)
    if host == "linux":
        engine.chmod(0o755)
    if sha256(engine) != expected:
        raise RuntimeError("Extracted engine identity mismatch")
    return engine, receipt


def build(args) -> int:
    work, output = args.work.resolve(), args.output.resolve()
    if work == ROOT or ROOT.is_relative_to(work) or work.is_relative_to(ROOT):
        raise ValueError("Native work must be outside the source checkout")
    if output.exists() and (output / "native-candidate.json").exists():
        raise ValueError("A completed package is immutable; choose a new output")
    work.mkdir(parents=True, exist_ok=True)
    output.mkdir(parents=True, exist_ok=True)
    host = {"Linux": "linux", "Windows": "windows"}[platform.system()]
    target = {"linux": "x86_64-unknown-linux-gnu", "windows": "x86_64-pc-windows-msvc"}[host]
    identifier = "es-api-custom-" + args.engine.replace("-stable", "").replace(".", "-") + "-005"
    version = "0.36.1-" + identifier
    receipt = {"schema_version": 1, "mission": "ES-PHYSICAL-BACKEND-RENAISSANCE-005",
               "candidate_id": identifier, "status": "BUILDING", "disposition": "EXPERIMENTAL_DRAFT_HOLD",
               "source": source_identity(ROOT), "host": platform.platform(), "target": target,
               "builder_source_sha256": sha256(Path(__file__)),
               "wrapper_commit": WRAPPER_COMMIT, "engine_version": args.engine,
               "runtime_version": version, "profile": args.profile, "native_physics_source_changed": False,
               "root_version_identity_changed": True, "editor_documentation_enabled": True,
               "selected_backend_changed": False, "owner_hardware_qualified": False}
    begin = time.monotonic()
    try:
        receipt["rustc"] = command(["rustc", "+" + RUST_TOOLCHAIN, "--version", "--verbose"], "rustc", output, receipt)
        receipt["cargo"] = command(["cargo", "+" + RUST_TOOLCHAIN, "--version", "--verbose"], "cargo", output, receipt)
        receipt["rust_standard_library_notices"] = collect_rust_runtime_notices(output / "toolchain-notices", receipt["rustc"], RUST_TOOLCHAIN)
        engine, archive_receipt = acquire_engine(args.engine, args.cache.resolve(), host)
        receipt["engine_archive"] = archive_receipt
        receipt["engine_binary_sha256"] = sha256(engine)
        receipt["engine_version_output"] = command([engine, "--version"], "engine-version", output, receipt)
        api = output / "generated-api"
        api.mkdir(exist_ok=True)
        command([engine, "--headless", "--dump-extension-api", "--dump-gdextension-interface"], "dump-api", output, receipt, api)
        api_json = json.loads((api / "extension_api.json").read_text(encoding="utf-8"))
        expected = args.engine.removesuffix("-stable").split(".")
        if [api_json["header"]["version_major"], api_json["header"]["version_minor"]] != [int(expected[0]), int(expected[1])]:
            raise RuntimeError("Generated extension API engine mismatch")
        receipt["generated_api"] = {"header": api_json["header"],
            "json_sha256": sha256(api / "extension_api.json"), "interface_sha256": sha256(api / "gdextension_interface.h")}
        wrapper = work / "wrapper"
        if not (wrapper / ".git").exists():
            wrapper.mkdir(exist_ok=True)
            command(["git", "init"], "source-init", output, receipt, wrapper)
            command(["git", "config", "core.autocrlf", "false"], "source-eol", output, receipt, wrapper)
            command(["git", "fetch", "--depth=1", "https://github.com/appsinacup/godot-rapier-physics.git", WRAPPER_COMMIT], "source-fetch", output, receipt, wrapper)
            command(["git", "checkout", "--detach", "FETCH_HEAD"], "source-checkout", output, receipt, wrapper)
        observed = command(["git", "rev-parse", "HEAD"], "source-identity", output, receipt, wrapper)
        if observed != WRAPPER_COMMIT:
            raise RuntimeError("Wrapper source identity mismatch")
        receipt["wrapper_tree"] = command(["git", "rev-parse", "HEAD^{tree}"], "source-tree", output, receipt, wrapper)
        original_lock = subprocess.check_output(["git", "show", "HEAD:Cargo.lock"], cwd=wrapper)
        original_manifest = subprocess.check_output(["git", "show", "HEAD:Cargo.toml"], cwd=wrapper)
        candidate_manifest = original_manifest.decode("utf-8").replace('version = "0.36.1"', 'version = "' + version + '"', 1)
        changed = command(["git", "diff", "--name-only", "HEAD"], "existing-source-delta", output, receipt, wrapper).splitlines()
        if any(p not in ("Cargo.toml", "Cargo.lock", "src/servers/rapier_physics_server_3d.rs") for p in changed):
            raise RuntimeError("Unexpected existing native source modifications")
        if args.engine == "4.8-stable":
            receipt["wrapper_api_adaptation"] = apply_godot48_contract(wrapper, output)
        elif "src/servers/rapier_physics_server_3d.rs" in changed:
            raise RuntimeError("Godot 4.7 reference requires an unmodified wrapper implementation")
        (wrapper / "Cargo.toml").write_text(candidate_manifest, encoding="utf-8", newline="\n")
        root_lock = 'name = "godot-rapier"\nversion = "0.36.1"'
        lock_text = original_lock.decode("utf-8")
        if lock_text.count(root_lock) != 1:
            raise RuntimeError("Unexpected original wrapper lock entry")
        (wrapper / "Cargo.lock").write_text(lock_text.replace(root_lock, 'name = "godot-rapier"\nversion = "' + version + '"'), encoding="utf-8", newline="\n")
        (output / "Cargo.original.lock").write_bytes(original_lock)
        (output / "Cargo.original.toml").write_bytes(original_manifest)
        (output / "Cargo.candidate.toml").write_text(candidate_manifest, encoding="utf-8")
        command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--format-version=1", "--no-deps"], "resolve-root-version", output, receipt, wrapper)
        resolved_lock = (wrapper / "Cargo.lock").read_bytes()
        verify_root_only_lock_change(original_lock, resolved_lock)
        (output / "Cargo.resolved.lock").write_bytes(resolved_lock)
        receipt["original_cargo_lock_sha256"] = sha256(output / "Cargo.original.lock")
        receipt["resolved_cargo_lock_sha256"] = sha256(output / "Cargo.resolved.lock")
        receipt["transitive_registry_lock_unchanged"] = True
        command(["cargo", "+" + RUST_TOOLCHAIN, "fetch", "--locked"], "fetch-locked", output, receipt, wrapper)
        delta = command(["git", "diff", "HEAD", "--", "Cargo.toml", "Cargo.lock"], "wrapper-identity-patch", output, receipt, wrapper)
        (output / "wrapper.patch").write_text(delta + "\n", encoding="utf-8")
        shutil.copy2(wrapper / "LICENSE", output / "wrapper-LICENSE")
        # All registry archives are authenticated against the unchanged original
        # lock. The distribution notice audit conservatively retains all of them.
        cargo_home = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo"))
        crates = []
        for package in tomllib.loads(original_lock.decode("utf-8"))["package"]:
            if not str(package.get("source", "")).startswith("registry+"):
                continue
            filename = package["name"] + "-" + package["version"] + ".crate"
            paths = list((cargo_home / "registry/cache").glob("*/" + filename))
            matching = [p for p in paths if sha256(p) == package["checksum"]]
            if not matching:
                raise RuntimeError("Locked crate archive is absent or unauthenticated: " + filename)
            crates.append({"name": package["name"], "version": package["version"], "sha256": package["checksum"], "bytes": matching[0].stat().st_size})
        receipt["crate_archives"] = crates
        os.environ.update(GDRUST_GODOT_BIN=str(engine), CARGO_BUILD_JOBS=str(args.jobs))
        if args.profile == "dev":
            os.environ.update(CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_OPT_LEVEL="1")
        receipt["environment"] = {key: os.environ.get(key) for key in ("GDRUST_GODOT_BIN", "LIBCLANG_PATH", "CARGO_BUILD_JOBS", "CARGO_PROFILE_DEV_DEBUG", "CARGO_PROFILE_DEV_OPT_LEVEL", "RUSTFLAGS")}
        receipt["feature_unions"] = []
        files = []
        for dimension in ("2d", "3d"):
            for role in ("runtime", "editor"):
                features = ["serde-serialize", "parallel", "single-dim" + dimension[0], "api-custom"]
                if role == "editor":
                    features.append("register-docs")
                feature = ",".join(features)
                profile_flags = ["--release"] if args.profile == "release" else []
                label = dimension + "-" + role
                feature_tree = command(["cargo", "+" + RUST_TOOLCHAIN, "tree", "--locked", "--offline", "-e", "features", "--features", feature], "features-" + label, output, receipt, wrapper)
                receipt["feature_unions"].append({"dimension": dimension, "role": role, "features": features, "tree_log": "features-" + label + ".log"})
                command(["cargo", "+" + RUST_TOOLCHAIN, "build", "--locked", "--offline", "--target", target, "--features", feature] + profile_flags, "build-" + label, output, receipt, wrapper, timeout=5400)
                filename = "libgodot_rapier.so" if host == "linux" else "godot_rapier.dll"
                source = wrapper / "target" / target / ("release" if args.profile == "release" else "debug") / filename
                destination = output / "binaries" / dimension / role / filename
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, destination)
                files.append({"dimension": dimension, "role": role, "path": destination.relative_to(output).as_posix(), "sha256": sha256(destination), "bytes": destination.stat().st_size})
                receipt["native_files"] = files.copy()
                write_json(output / "native-build-progress.json", receipt)
        if (wrapper / "Cargo.lock").read_bytes() != resolved_lock:
            raise RuntimeError("Native build modified the resolved lock")
        receipt["actual_generated_api_inputs"] = capture_api_inputs(
            engine, wrapper / "target", output / "Cargo.original.lock", output / "generated-api-inputs",
            target, args.profile, receipt["engine_binary_sha256"])
        receipt["status"] = "BUILT_NOT_QUALIFIED"
        receipt["elapsed_s"] = time.monotonic() - begin
        write_json(output / "native-build.json", receipt)
        manifest = {"schema_version": 1, "candidate_id": identifier, "engine_version": args.engine, "platform": host,
                    "runtime_version": version, "disposition": "EXPERIMENTAL_DRAFT_HOLD", "status": "BUILT_NOT_QUALIFIED",
                    "native_physics_source_changed": False, "wrapper_commit": WRAPPER_COMMIT,
                    "build_receipt": {"path": "native-build.json", "sha256": sha256(output / "native-build.json")},
                    "files": files,
                    "source_files": [{"path": p.relative_to(output).as_posix(), "sha256": sha256(p), "bytes": p.stat().st_size}
                                     for p in sorted(output.rglob("*")) if p.is_file() and
                                     (p.name.startswith("Cargo.") or "toolchain-notices" in p.parts or "generated-api-inputs" in p.parts or
                                      "wrapper-original" in p.parts or "wrapper-candidate" in p.parts or
                                      p.name in ("wrapper.patch", "wrapper-compatibility.patch", "wrapper-LICENSE", "extension_api.json", "gdextension_interface.h", "godot-48-required-6dof-contract.json"))]}
        write_json(output / "native-candidate.json", manifest)
        print("ES_NATIVE_CANDIDATE " + json.dumps({"manifest": str(output / "native-candidate.json"), "status": receipt["status"], "files": files}), flush=True)
        return 0
    except Exception as error:
        receipt["status"] = "BUILD_FAILED"
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        receipt["traceback"] = traceback.format_exc()
        print(receipt["traceback"], flush=True)
        return 1
    finally:
        receipt["elapsed_s"] = time.monotonic() - begin
        # Completed receipts are immutable because the manifest binds their hash.
        if not (output / "native-candidate.json").exists():
            write_json(output / "native-build.json", receipt)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", choices=["4.7.2-stable", "4.8-stable"], default="4.8-stable")
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--profile", choices=["dev", "release"], default="release")
    return build(parser.parse_args())


if __name__ == "__main__":
    raise SystemExit(main())
