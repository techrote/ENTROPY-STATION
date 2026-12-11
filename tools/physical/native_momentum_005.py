"""Authenticated ES005 native momentum alternatives; experimental, never selected.

The patch API is independent of wrapper, CCD and Parry corrections. It accepts
only the authenticated Rapier 0.36.1 source files and returns complete input,
patch and output identities. No executable or production addon is installed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import re
import shutil
import time
import tomllib
import traceback
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PATCH_ROOT = ROOT / "addons/rapier/experiments/momentum-005"
MODES = ("stock", "contacts", "transport", "coupled", "joints-v1", "coupled-joints-v1",
         "state-v1", "state-joints-v1", "state-v2", "state-joints-v2")
CONTACT_PREFIX = "src/dynamics/solver/contact_constraint/"
EXTENDED_CASES = {
    "free_60", "free_120", "free_240", "free_spin10", "free_spin30", "free_spin100",
    "free_spin100_capped", "free_shifted_frame", "free_shifted_frame_long", "world_torque",
    "angular_damping", "world_torque_and_damping", "offset_contact_frictionless",
    "offset_contact_twist", "offset_contact_coulomb", "offset_contact_restitution",
    "fixed_dock_rotating", "offcentre_tether", "rotation_lock_external", "rotation_lock_contact_external",
    "free_intermediate_axis", "free_intermediate_axis_fast", "free_spin1000",
    "fixed_dock_nonprincipal", "fixed_dock_rotating_long", "joint_chain_256",
}


def digest(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def apply_unified_patch(original: str, patch: str) -> str:
    """Apply reviewed LF unified hunks with exact context, never fuzzy matching."""
    source = original.splitlines(keepends=True)
    lines = patch.splitlines(keepends=True)
    if len(lines) < 3 or not lines[0].startswith("--- a/") or not lines[1].startswith("+++ b/"):
        raise ValueError("Expected one reviewed native source diff")
    output: list[str] = []
    consumed = 0
    index = 2
    while index < len(lines):
        header = re.fullmatch(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@[^\n]*\n", lines[index])
        if header is None:
            raise ValueError("Unexpected native patch hunk header")
        old_count = int(header[2] or 1)
        new_count = int(header[4] or 1)
        old_start = int(header[1]) - int(old_count != 0)
        new_start = int(header[3]) - int(new_count != 0)
        if old_start < consumed:
            raise ValueError("Native patch hunks overlap")
        output.extend(source[consumed:old_start])
        if len(output) != new_start:
            raise ValueError("Native patch output position mismatch")
        consumed = old_start
        index += 1
        old_seen = new_seen = 0
        while index < len(lines) and not lines[index].startswith("@@ "):
            line = lines[index]
            if line[:1] not in (" ", "+", "-"):
                raise ValueError("Unsupported native patch line")
            content = line[1:]
            if line[0] in " -":
                if consumed >= len(source) or source[consumed] != content:
                    raise ValueError("Exact native patch context mismatch")
                consumed += 1
                old_seen += 1
            if line[0] in " +":
                output.append(content)
                new_seen += 1
            index += 1
        if (old_seen, new_seen) != (old_count, new_count):
            raise ValueError("Native patch hunk length mismatch")
    output.extend(source[consumed:])
    return "".join(output)


def apply_momentum_patch(crate_root: Path, mode: str = "coupled", reports: Path | None = None) -> dict:
    """Apply one independently selectable native alternative to an isolated crate.

    contacts: refresh finite-pair common-point Jacobians at every solve phase.
    transport: integrate free world angular momentum with a Lie midpoint step,
      refresh world inverse inertia and apply torque at the current orientation.
    coupled: both; required for conservation of interacting anisotropic bodies.
    joints-v1: current-pose finite-pair rigid joint rows, including relaxation.
    coupled-joints-v1: first coupled patch plus the independent joint correction.
    state-v1: current contacts plus native persistent angular-momentum state and
      numerically accurate world inertia construction/accessor arithmetic.
    state-joints-v1: state-v1 plus the independent joint correction.
    state-v2: state-v1 plus retained native linear/planar momentum and a
      compensated centre-of-mass integration coordinate.
    state-joints-v2: state-v2 plus the independent joint correction.
    stock: no changes. Native Real remains the selected crate's f32 or f64.

    All selected files are authenticated and all outputs prepared before any
    file changes. Hash mismatch never falls back to fuzzy patching. The function
    deliberately leaves CCD, collision geometry and all wrapper files alone.
    """
    if mode not in MODES:
        raise ValueError("Unknown momentum alternative: " + mode)
    crate_root = Path(crate_root).resolve()
    source_index = json.loads((PATCH_ROOT / "source-index.json").read_text(encoding="utf-8"))
    additional_indices = []
    selected_sources = {}
    base_mode = ("contacts" if mode.startswith("state-") else
                 "coupled" if mode == "coupled-joints-v1" else "stock" if mode == "joints-v1" else mode)
    for relative, spec in source_index["sources"].items():
        is_contact = relative.startswith(CONTACT_PREFIX)
        if base_mode == "stock" or (base_mode == "contacts" and not is_contact) or (base_mode == "transport" and is_contact):
            continue
        selected_sources[relative] = spec
    extra_names = []
    if mode in ("joints-v1", "coupled-joints-v1", "state-joints-v1", "state-joints-v2"):
        extra_names.append("joint-v1-source-index.json")
    if mode in ("state-v1", "state-joints-v1"):
        extra_names.append("state-v1-source-index.json")
    if mode in ("state-v2", "state-joints-v2"):
        extra_names.append("state-v2-source-index.json")
    for name in extra_names:
        extra_path = PATCH_ROOT / name
        extra_index = json.loads(extra_path.read_text(encoding="utf-8"))
        if selected_sources.keys() & extra_index["sources"].keys():
            raise ValueError("Independent native patch source sets overlap")
        selected_sources.update(extra_index["sources"])
        additional_indices.append({"path": extra_path.name, "sha256": digest(extra_path.read_bytes())})
    changes = []
    prepared = []
    for relative, spec in selected_sources.items():
        path = crate_root / relative
        original = path.read_bytes()
        if digest(original) != spec["original_sha256"]:
            raise ValueError("Exact Rapier 0.36.1 momentum source mismatch: " + relative)
        patch = (PATCH_ROOT / spec["patch"]).read_bytes()
        if digest(patch) != spec["patch_sha256"]:
            raise ValueError("Native momentum patch identity mismatch: " + spec["patch"])
        modified = apply_unified_patch(original.decode("utf-8"), patch.decode("utf-8")).encode("utf-8")
        if digest(modified) != spec["modified_sha256"]:
            raise ValueError("Native momentum output identity mismatch: " + relative)
        prepared.append((path, modified))
        changes.append({"path": relative, **spec})
    for path, modified in prepared:
        path.write_bytes(modified)
    receipt = {
        "schema_version": 1, "experiment": "native-momentum-005", "mode": mode,
        "disposition": "EXPERIMENTAL_DRAFT_HOLD", "native_real_changed": False,
        "source_index_sha256": digest((PATCH_ROOT / "source-index.json").read_bytes()),
        "additional_source_indices": additional_indices,
        "changes": changes,
        "scope": "Native integration and selected finite-pair contact/joint Jacobians; no script state projection",
        "limitations": [
            ("State-v2 is an independently qualified successor; do not reuse state-v1 qualification or relabel recovered prototypes"
             if mode in ("state-v2", "state-joints-v2") else
             "Original f32 nominal and gyro-on cases pass in state-v1 research; gyro-off negative and broader controls retain failures"
             if mode in ("state-v1", "state-joints-v1") else
             "Original f32 0.001 kg m2/s gates retain failures; no global selection"),
            "f64 is a separately labelled precision control, not a Godot migration",
            "Multibody and locked/static/kinematic conservation require separate external reaction ledgers",
            "Gyro-disabled bodies deliberately retain the original negative-control behavior",
        ],
    }
    if reports is not None:
        reports = Path(reports)
        reports.mkdir(parents=True, exist_ok=True)
        for row in changes:
            target = reports / row["patch"]
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((PATCH_ROOT / row["patch"]).read_bytes())
        (reports / "momentum-patch.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    return receipt


def write_json(path: Path, value) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def resolved_features(data: dict, names: dict[str, str]) -> dict:
    nodes = {node["id"]: node for node in data["resolve"]["nodes"]}
    result = {}
    for name, version in names.items():
        packages = [p for p in data["packages"] if p["name"] == name and p["version"] == version]
        if len(packages) != 1 or packages[0]["id"] not in nodes:
            raise RuntimeError("Expected one feature-union package: " + name)
        result[name] = {"version": version, "features": sorted(nodes[packages[0]["id"]]["features"])}
    return result


def outside_checkout(path: Path) -> None:
    if path == ROOT or ROOT.is_relative_to(path) or path.is_relative_to(ROOT):
        raise ValueError("Native work and reports must be outside the source checkout")


def build(args) -> int:
    # Import the recovered historical utilities without editing their source or
    # claiming that a modified executable carries the historical build identity.
    import native_momentum_probe as historical
    from install_dependencies import acquire, sha256
    from native_ccd_experiment import apply_explicit_ccd_activation, apply_pair_patch, extract_crate
    from run_lab import source_identity

    work, reports = args.work.resolve(), args.reports.resolve()
    outside_checkout(work)
    outside_checkout(reports)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Native work directory must be empty")
    work.mkdir(parents=True, exist_ok=True)
    reports.mkdir(parents=True, exist_ok=True)
    receipt = {
        "schema_version": 1, "experiment": "native-momentum-005",
        "status": "BUILDING", "disposition": "EXPERIMENTAL_DRAFT_HOLD",
        "mode": args.mode, "precision": args.precision, "ccd_mode": args.ccd_mode,
        "source": source_identity(ROOT), "tool_sha256": sha256(Path(__file__)),
        "host": platform.platform(), "owner_hardware_qualified": False,
        "wrapper_seed_commit": historical.WRAPPER_COMMIT,
        "profile": "dev opt-level=1 debug=0 incremental=false",
        "selected_backend_changed": False, "commands": [],
        "scope": "Standalone native probe; no wrapper, addon or Godot precision migration",
    }
    start = time.monotonic()
    command = historical.command
    toolchain = historical.RUST_TOOLCHAIN
    try:
        binding = None
        if args.native_candidate is not None or args.native_source_work is not None:
            if args.native_candidate is None or args.native_source_work is None or args.precision != "f32":
                raise ValueError("Exact candidate binding requires both native manifest/work and the unchanged f32 oracle")
            from native_momentum_binding_005 import authenticate_binding
            binding = authenticate_binding(args.native_candidate, args.native_source_work)
            receipt["bound_native_candidate"] = binding["receipt"]
            receipt["mode"] = binding["build"]["momentum_mode"]
            receipt["ccd_mode"] = "exact-built-native-candidate"
            receipt["scope"] = "Unchanged original native oracle on actual four-library candidate sources; separate from Godot application qualification"
        shutil.copyfile(Path(__file__), reports / Path(__file__).name)
        original_probe = ROOT / "tools/physical/native_momentum_probe.rs"
        if sha256(original_probe) != historical.PROBE_SOURCE_SHA256:
            raise RuntimeError("Original synchronized native probe source identity changed")
        receipt["original_probe_sha256"] = sha256(original_probe)
        shutil.copyfile(original_probe, reports / original_probe.name)
        receipt["rustc"] = command(["rustc", "+" + toolchain, "--version", "--verbose"], "rustc", reports, receipt)
        receipt["cargo"] = command(["cargo", "+" + toolchain, "--version", "--verbose"], "cargo", reports, receipt)
        seed = work / "metadata-seed"
        (seed / "src").mkdir(parents=True)
        receipt["seed_files"] = []
        for name, expected_blob in historical.SEED_BLOBS.items():
            if args.seed_dir is None:
                row = historical.fetch_seed(name, seed / name)
            else:
                content = (args.seed_dir / name).read_bytes()
                blob = hashlib.sha1(b"blob " + str(len(content)).encode("ascii") + b"\0" + content).hexdigest()
                if blob != expected_blob:
                    raise RuntimeError("Exact supplied wrapper seed blob mismatch: " + name)
                (seed / name).write_bytes(content)
                row = {"path": name, "git_blob": blob, "sha256": digest(content), "bytes": len(content),
                       "acquisition": "caller-supplied exact authenticated seed"}
            receipt["seed_files"].append(row)
            shutil.copyfile(seed / name, reports / ("wrapper-original-" + name))
        (seed / "src/lib.rs").write_text("// Metadata-only placeholder; never compiled.\n", encoding="utf-8")
        before = tomllib.loads((seed / "Cargo.lock").read_text(encoding="utf-8"))
        lock_hash = sha256(seed / "Cargo.lock")
        if binding is not None and (
            binding["build"]["wrapper_commit"] != historical.WRAPPER_COMMIT
            or binding["build"]["original_cargo_lock_sha256"] != lock_hash
            or binding["build"].get("unrelated_registry_lock_unchanged") is not True
        ):
            raise RuntimeError("Actual candidate wrapper/registry baseline differs from the original oracle seed")
        command(["cargo", "+" + toolchain, "fetch", "--locked"], "fetch-pinned-seed", reports, receipt, seed)
        precision_feature = "single-dim3" if args.precision == "f32" else "double-dim3"
        wrapper_features = "serde-serialize,parallel," + precision_feature + ",api-custom"
        original_metadata = historical.metadata(command([
            "cargo", "+" + toolchain, "metadata", "--locked", "--offline", "--format-version=1",
            "--features", wrapper_features], "wrapper-feature-metadata", reports, receipt, seed))
        if sha256(seed / "Cargo.lock") != lock_hash:
            raise RuntimeError("Original wrapper lock changed during resolution")
        suffix = "" if args.precision == "f32" else "-f64"
        rapier_name, parry_name = "rapier3d" + suffix, "parry3d" + suffix
        names = {rapier_name: "0.36.1", parry_name: "0.31.1", "glamx": "0.3.1", "serde_json": "1.0.154"}
        features = resolved_features(original_metadata, names)
        receipt["wrapper_feature_request"] = wrapper_features
        receipt["wrapper_feature_union"] = json.loads(json.dumps(features))
        if binding is not None:
            from native_momentum_binding_005 import relocated_wrapper
            metadata_wrapper = work / "actual-wrapper-metadata"
            receipt["actual_wrapper_metadata_path_translations"] = relocated_wrapper(binding, metadata_wrapper)
            actual_wrapper_metadata = historical.metadata(command([
                "cargo", "+" + toolchain, "metadata", "--locked", "--offline", "--format-version=1",
                "--features", wrapper_features], "actual-built-wrapper-feature-metadata", reports,
                receipt, metadata_wrapper))
            actual_wrapper_features = resolved_features(actual_wrapper_metadata, names)
            receipt["actual_built_wrapper_feature_union"] = actual_wrapper_features
            if actual_wrapper_features != features:
                raise RuntimeError("Actual built wrapper feature union differs from the original oracle")
        # The f64 package's default includes block-solver; selected f32 does not.
        # Explicitly align that mechanism for the precision control and retain
        # both actual unions. This build is not represented as a stock f64 wrapper.
        if args.precision == "f64":
            features[rapier_name]["features"] = [x for x in features[rapier_name]["features"] if x not in ("default", "block-solver")]
        receipt["precision_control_adjustment"] = (
            "f64 Rapier default/block-solver removed explicitly to match selected f32 scalar contact solver"
            if args.precision == "f64" else "none; exact selected wrapper union")
        pinned = historical.registry_rows(before)
        matches = [(key, checksum) for key, checksum in pinned.items() if key[:2] == (rapier_name, "0.36.1")]
        if len(matches) != 1:
            raise RuntimeError("Expected one pinned native Rapier archive")
        checksum = matches[0][1]
        asset = {"name": rapier_name + "-0.36.1.crate", "sha256": checksum,
                 "url": "https://static.crates.io/crates/" + rapier_name + "/" + rapier_name + "-0.36.1.crate"}
        archive, acquisition = acquire(asset, args.cache or work / "cache")
        source = work / rapier_name
        extract_crate(archive, source, rapier_name + "-0.36.1")
        shutil.copyfile(archive, reports / asset["name"])
        native_manifest = tomllib.loads((source / "Cargo.toml").read_text(encoding="utf-8"))
        original_notices = []
        for notice in sorted(source.glob("LICENSE*")):
            if notice.is_file():
                shutil.copyfile(notice, reports / (rapier_name + "-" + notice.name))
                original_notices.append({"path": notice.name, "sha256": sha256(notice)})
        receipt["native_crate"] = {"name": rapier_name, "version": "0.36.1", "archive": acquisition,
                                    "declared_license": native_manifest["package"].get("license"),
                                    "archive_notice_files": original_notices,
                                    "vcs": json.loads((source / ".cargo_vcs_info.json").read_text(encoding="utf-8"))}
        local_parry = None
        if binding is not None:
            from native_momentum_binding_005 import overlay_bound_crate
            overlay_bound_crate(binding, "rapier3d", source)
            if "parry3d" in binding["roots"]:
                checksum = next(value for key, value in pinned.items() if key[:2] == ("parry3d", "0.31.1"))
                parry_asset = {"name": "parry3d-0.31.1.crate", "sha256": checksum,
                    "url": "https://static.crates.io/crates/parry3d/parry3d-0.31.1.crate"}
                parry_archive, acquired = acquire(parry_asset, args.cache or work / "cache")
                local_parry = work / "parry3d"
                extract_crate(parry_archive, local_parry, "parry3d-0.31.1")
                overlay_bound_crate(binding, "parry3d", local_parry)
                shutil.copyfile(parry_archive, reports / parry_asset["name"])
                receipt["bound_parry_archive"] = acquired
            receipt["momentum_patch"] = {"selection": "exact authenticated built source; no second patch application"}
        elif args.ccd_mode == "prior":
            fragment = ROOT / "addons/rapier/experiments/relative-convex-001/sweep_pair_hit_gap.rs.inc"
            apply_pair_patch(source / "src/dynamics/ccd/sweeps.rs", fragment.read_text(encoding="utf-8"))
            receipt["ccd_activation"] = apply_explicit_ccd_activation(source, "3d", reports)
            receipt["ccd_fragment_sha256"] = sha256(fragment)
            shutil.copyfile(fragment, reports / fragment.name)
            shutil.copyfile(source / "src/dynamics/ccd/sweeps.rs", reports / "rapier3d-modified-sweeps.rs")
        if binding is None:
            receipt["momentum_patch"] = apply_momentum_patch(source, args.mode, reports / "momentum-patches")
        project = work / "probe"
        (project / "src").mkdir(parents=True)
        shutil.copyfile(original_probe, project / "src/main.rs")
        manifest = ('[package]\nname="entropy-native-momentum"\nversion="0.0.1"\n'
                    'edition="2024"\nrust-version="1.94"\npublish=false\n\n[dependencies]\n')
        for name, entry in features.items():
            alias = "rapier3d" if name == rapier_name else "parry3d" if name == parry_name else name
            package = "package=" + json.dumps(name) + "," if alias != name else ""
            selected_local = source if name == rapier_name else local_parry if name == parry_name else None
            source_spec = "path=" + json.dumps(str(selected_local)) if selected_local is not None else "version=" + json.dumps("=" + entry["version"])
            manifest += alias + "={" + package + source_spec + ",default-features=false,features=" + json.dumps(entry["features"]) + "}\n"
        if local_parry is not None:
            manifest += "\n[patch.crates-io]\n" + parry_name + "={path=" + json.dumps(str(local_parry)) + "}\n"
        manifest += "\n[profile.dev]\nopt-level=1\ndebug=0\nincremental=false\n"
        (project / "Cargo.toml").write_text(manifest, encoding="utf-8", newline="\n")
        shutil.copyfile(seed / "Cargo.lock", project / "Cargo.lock")
        actual_metadata = historical.metadata(command([
            "cargo", "+" + toolchain, "metadata", "--offline", "--format-version=1"],
            "probe-feature-metadata", reports, receipt, project))
        actual_features = resolved_features(actual_metadata, names)
        receipt["probe_feature_union"] = actual_features
        if actual_features != features:
            raise RuntimeError("Actual standalone feature union differs from declared control")
        used = historical.registry_rows(tomllib.loads((project / "Cargo.lock").read_text(encoding="utf-8")))
        if not used or any(pinned.get(key) != value for key, value in used.items()):
            raise RuntimeError("Probe introduced an unpinned registry package/version/checksum")
        receipt["registry_packages"] = []
        receipt["licences"] = []
        for package in actual_metadata["packages"]:
            receipt["licences"].append({"name": package["name"], "version": package["version"],
                                        "license": package.get("license"), "license_file": package.get("license_file")})
            if not (package.get("source") or "").startswith("registry+"):
                continue
            key = (package["name"], package["version"], package["source"])
            extracted = Path(package["manifest_path"]).parent
            crate = extracted.parents[2] / "cache" / extracted.parent.name / (package["name"] + "-" + package["version"] + ".crate")
            if key not in used or sha256(crate) != used[key]:
                raise RuntimeError("Resolved archive differs from original lock: " + package["name"])
            receipt["registry_packages"].append({"name": package["name"], "version": package["version"],
                                                 "sha256": used[key], "bytes": crate.stat().st_size})
        for name in ("Cargo.toml", "Cargo.lock"):
            shutil.copyfile(project / name, reports / ("probe-" + name))
        receipt["probe_manifest_sha256"] = sha256(project / "Cargo.toml")
        receipt["probe_lock_sha256"] = sha256(project / "Cargo.lock")
        receipt["native_source_files"] = {str(p.relative_to(source)): sha256(p) for p in sorted(source.rglob("*.rs"))}
        os.environ.update(CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_OPT_LEVEL="1", CARGO_BUILD_JOBS=str(getattr(args, "jobs", 2)), CARGO_INCREMENTAL="0")
        command(["cargo", "+" + toolchain, "build", "--locked", "--offline"],
                "compile", reports, receipt, project, timeout=900)
        target_root = Path(os.environ.get("CARGO_TARGET_DIR", str(project / "target")))
        built = target_root / "debug" / ("entropy-native-momentum.exe" if os.name == "nt" else "entropy-native-momentum")
        # Preserve a binary outside the cache; subsequent matched builds may
        # reuse Cargo's target directory without invalidating this receipt.
        executable = work / built.name
        shutil.copy2(built, executable)
        receipt["executable"] = str(executable)
        receipt["executable_sha256"] = sha256(executable)
        receipt["status"] = "BUILT_NOT_PHYSICS_QUALIFIED"
        return 0
    except Exception as error:
        receipt["status"] = "BUILD_FAILED"
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        (reports / "build-exception.txt").write_text(traceback.format_exc(), encoding="utf-8")
        print(receipt["failure"], flush=True)
        return 1
    finally:
        receipt["build_elapsed_s"] = time.monotonic() - start
        write_json(work / "momentum-build.json", receipt)
        write_json(reports / "momentum-build.json", receipt)


def probe(args) -> int:
    import native_momentum_probe as historical
    from run_lab import run_logged

    work, reports = args.work.resolve(), args.reports.resolve()
    outside_checkout(work)
    outside_checkout(reports)
    reports.mkdir(parents=True, exist_ok=True)
    build_receipt = json.loads((work / "momentum-build.json").read_text(encoding="utf-8"))
    if build_receipt["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
        raise RuntimeError("Probe requires an authenticated completed build")
    executable = Path(build_receipt["executable"])
    if digest(executable.read_bytes()) != build_receipt["executable_sha256"]:
        raise RuntimeError("Probe executable changed after build")
    result = {"schema_version": 1, "experiment": "native-momentum-005",
              "mode": build_receipt["mode"], "precision": build_receipt["precision"],
              "ccd_mode": build_receipt["ccd_mode"], "disposition": "EXPERIMENTAL_DRAFT_HOLD",
              "build_receipt_sha256": digest((work / "momentum-build.json").read_bytes()),
              "executable_sha256": build_receipt["executable_sha256"], "original_requirements_unchanged": True}
    row = run_logged([str(executable)], reports / "native-momentum-raw.log", timeout=180, cwd=work)
    result["run"] = row
    if row["timed_out"] or row["returncode"] not in (0, 1):
        raise RuntimeError("Native probe crashed, timed out or returned an unexpected exit")
    raw = reports / row["log"]
    scenarios = [json.loads(line.split(" ", 1)[1]) for line in raw.read_text(encoding="utf-8").splitlines()
                 if line.startswith("ES_NATIVE_MOMENTUM ")]
    cases = [x["case"] for x in scenarios]
    if len(cases) != len(historical.EXPECTED_CASES) or set(cases) != historical.EXPECTED_CASES:
        raise RuntimeError("Original native scenario cohort is missing, duplicated or altered")
    for scenario in scenarios:
        if len(scenario["trajectory"]) != scenario["samples"] or scenario["angular_momentum_limit_kg_m2_s"] != 0.001:
            raise RuntimeError("Original trajectory completeness or angular bound changed")
    failures = sum(not x["pass"] for x in scenarios)
    if (row["returncode"] == 0) != (failures == 0):
        raise RuntimeError("Original probe numerical failures and process result disagree")
    result["scenario_count"] = len(scenarios)
    result["failed_scenarios"] = failures
    result["checks"] = sum(len(x["checks"]) for x in scenarios)
    result["failed_checks"] = sum(sum(not value for value in x["checks"].values()) for x in scenarios)
    result["scenarios"] = [{k: v for k, v in x.items() if k != "trajectory"} for x in scenarios]
    result["nominal_cases_pass"] = all(x["pass"] for x in scenarios if x["matches_public_nominal_setup"])
    result["gyro_enabled_free_control_pass"] = next(x["pass"] for x in scenarios if x["case"].endswith("free_rotor_gyro_on"))
    result["gyro_disabled_negative_control_retained"] = next(not x["pass"] for x in scenarios if x["case"].endswith("free_rotor_gyro_off"))
    result["raw_trajectories"] = {"path": raw.name, "sha256": digest(raw.read_bytes()), "bytes": raw.stat().st_size}
    result["status"] = "ADVERSE_FAIL" if failures else "BOUNDED_NATIVE_PASS_ONLY"
    write_json(reports / "momentum-qualification.json", result)
    print(json.dumps({k: v for k, v in result.items() if k != "scenarios"}, indent=2), flush=True)
    return 1 if failures else 0


def extend_build(args) -> int:
    """Compile a separate extended oracle while preserving the historical binary."""
    import native_momentum_probe as historical
    from install_dependencies import sha256

    work, reports = args.work.resolve(), args.reports.resolve()
    outside_checkout(work)
    outside_checkout(reports)
    reports.mkdir(parents=True, exist_ok=True)
    base = json.loads((work / "momentum-build.json").read_text(encoding="utf-8"))
    if base["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
        raise RuntimeError("Extended oracle requires an authenticated native base build")
    native_name = base["native_crate"]["name"]
    for path, expected in base["native_source_files"].items():
        if sha256(work / native_name / path) != expected:
            raise RuntimeError("Native source changed before extended probe: " + path)
    original = (ROOT / "tools/physical/native_momentum_probe.rs").read_bytes()
    if digest(original) != historical.PROBE_SOURCE_SHA256:
        raise RuntimeError("Historical oracle source changed")
    extension_path = ROOT / "tools/physical/native_momentum_005.rs.inc"
    extension = extension_path.read_bytes()
    text = original.decode("utf-8")
    if text.count("fn main() {") != 1:
        raise RuntimeError("Historical entry point is ambiguous")
    generated = (text.replace("fn main() {", "fn historical_main() {", 1) + "\n" + extension.decode("utf-8")).encode("utf-8")
    project = work / ("extended-probe-" + digest(extension)[:12])
    if project.exists():
        raise RuntimeError("Extended source work already exists; use a fresh base build for changed inputs")
    (project / "src").mkdir(parents=True)
    (project / "src/main.rs").write_bytes(generated)
    manifest = (work / "probe/Cargo.toml").read_text(encoding="utf-8")
    manifest = manifest.replace('name="entropy-native-momentum"', 'name="entropy-native-momentum-causal"', 1)
    (project / "Cargo.toml").write_text(manifest, encoding="utf-8")
    shutil.copyfile(work / "probe/Cargo.lock", project / "Cargo.lock")
    receipt = {
        "schema_version": 1, "experiment": "native-momentum-005-extended", "status": "BUILDING",
        "disposition": "EXPERIMENTAL_DRAFT_HOLD", "mode": base["mode"], "precision": base["precision"],
        "base_receipt_sha256": sha256(work / "momentum-build.json"), "commands": [],
        "original_probe_sha256": digest(original), "extension_sha256": digest(extension),
        "generated_source_sha256": digest(generated), "source_generation": "rename historical fn main to historical_main; append exact extension",
        "selected_backend_changed": False, "historical_executable_preserved": True,
        "tool_sha256": sha256(Path(__file__)),
        "expected_cases": sorted(EXTENDED_CASES),
    }
    try:
        shutil.copyfile(Path(__file__), reports / Path(__file__).name)
        data = historical.metadata(historical.command([
            "cargo", "+" + historical.RUST_TOOLCHAIN, "metadata", "--offline", "--format-version=1"],
            "extended-metadata", reports, receipt, project))
        names = {name: value["version"] for name, value in base["probe_feature_union"].items()}
        if resolved_features(data, names) != base["probe_feature_union"]:
            raise RuntimeError("Extended oracle changed the native feature union")
        before = historical.registry_rows(tomllib.loads((work / "probe/Cargo.lock").read_text(encoding="utf-8")))
        after = historical.registry_rows(tomllib.loads((project / "Cargo.lock").read_text(encoding="utf-8")))
        if before != after:
            raise RuntimeError("Extended oracle changed a resolved registry dependency")
        os.environ.update(CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_OPT_LEVEL="1", CARGO_BUILD_JOBS=str(getattr(args, "jobs", 2)), CARGO_INCREMENTAL="0")
        historical.command(["cargo", "+" + historical.RUST_TOOLCHAIN, "build", "--locked", "--offline"],
                           "compile-extended", reports, receipt, project, timeout=900)
        target = Path(os.environ.get("CARGO_TARGET_DIR", str(project / "target"))) / "debug"
        name = "entropy-native-momentum-causal" + (".exe" if os.name == "nt" else "")
        executable = work / (digest(extension)[:12] + "-" + name)
        shutil.copy2(target / name, executable)
        receipt["executable"] = str(executable)
        receipt["executable_sha256"] = sha256(executable)
        receipt["status"] = "BUILT_NOT_PHYSICS_QUALIFIED"
        shutil.copyfile(project / "src/main.rs", reports / "extended-generated-main.rs")
        shutil.copyfile(extension_path, reports / extension_path.name)
        for name in ("Cargo.toml", "Cargo.lock"):
            shutil.copyfile(project / name, reports / ("extended-" + name))
        return 0
    except Exception as error:
        receipt["status"] = "BUILD_FAILED"
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        (reports / "extended-build-exception.txt").write_text(traceback.format_exc(), encoding="utf-8")
        print(receipt["failure"], flush=True)
        return 1
    finally:
        write_json(work / "momentum-extended-build.json", receipt)
        write_json(reports / "momentum-extended-build.json", receipt)


def probe_extended(args) -> int:
    from run_lab import run_logged
    work, reports = args.work.resolve(), args.reports.resolve()
    outside_checkout(work)
    outside_checkout(reports)
    reports.mkdir(parents=True, exist_ok=True)
    build_receipt = json.loads((work / "momentum-extended-build.json").read_text(encoding="utf-8"))
    if build_receipt["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
        raise RuntimeError("Extended probe requires a completed authenticated build")
    executable = Path(build_receipt["executable"])
    if digest(executable.read_bytes()) != build_receipt["executable_sha256"]:
        raise RuntimeError("Extended executable changed after build")
    row = run_logged([str(executable)], reports / "native-extended-raw.log", timeout=180, cwd=work)
    if row["timed_out"] or row["returncode"] not in (0, 1):
        raise RuntimeError("Extended probe crashed or timed out")
    raw = reports / row["log"]
    scenarios = [json.loads(line.split(" ", 1)[1]) for line in raw.read_text(encoding="utf-8").splitlines()
                 if line.startswith("ES_NATIVE_MOMENTUM_005 ")]
    expected_cases = set(build_receipt.get("expected_cases", EXTENDED_CASES))
    if len(scenarios) != len(expected_cases) or {x["case"] for x in scenarios} != expected_cases:
        raise RuntimeError("Extended native cohort is incomplete or duplicated")
    for scenario in scenarios:
        if len(scenario["trajectory"]) != scenario["steps"] + 1:
            raise RuntimeError("Extended trajectory has a missing native step")
    failures = sum(not x["pass"] for x in scenarios)
    if (row["returncode"] == 0) != (failures == 0):
        raise RuntimeError("Extended oracle exit and reported failures disagree")
    result = {"schema_version": 1, "experiment": "native-momentum-005-extended",
              "mode": build_receipt["mode"], "precision": build_receipt["precision"],
              "disposition": "EXPERIMENTAL_DRAFT_HOLD", "run": row,
              "build_receipt_sha256": digest((work / "momentum-extended-build.json").read_bytes()),
              "scenario_count": len(scenarios), "failed_scenarios": failures,
              "checks": sum(len(x["checks"]) for x in scenarios),
              "failed_checks": sum(sum(not value for value in x["checks"].values()) for x in scenarios),
              "status": "ADVERSE_FAIL" if failures else "BOUNDED_NATIVE_EXTENDED_PASS_ONLY",
              "raw_trajectories": {"path": raw.name, "sha256": digest(raw.read_bytes()), "bytes": raw.stat().st_size},
              "scenarios": [{k: v for k, v in x.items() if k != "trajectory"} for x in scenarios]}
    write_json(reports / "momentum-extended-qualification.json", result)
    print(json.dumps({k: v for k, v in result.items() if k != "scenarios"}, indent=2), flush=True)
    return 1 if failures else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("patch", "build", "probe", "extend", "probe-extended"))
    parser.add_argument("--crate", type=Path)
    parser.add_argument("--mode", choices=MODES, default="coupled")
    parser.add_argument("--reports", type=Path)
    parser.add_argument("--work", type=Path)
    parser.add_argument("--cache", type=Path)
    parser.add_argument("--seed-dir", type=Path)
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--native-candidate", type=Path,
                        help="Bind the unchanged oracle to an authenticated completed four-library candidate instead of standalone mode/CCD selectors")
    parser.add_argument("--native-source-work", type=Path,
                        help="Unmodified work directory of that candidate, verified against its before/after native source inventory")
    parser.add_argument("--precision", choices=("f32", "f64"), default="f32")
    parser.add_argument("--ccd-mode", choices=("stock", "prior"), default="prior")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    if args.action == "patch":
        if args.crate is None:
            parser.error("patch requires --crate")
        print(json.dumps(apply_momentum_patch(args.crate, args.mode, args.reports), indent=2))
        return 0
    if args.work is None or args.reports is None:
        parser.error("build/probe require --work and --reports")
    return {"build": build, "probe": probe, "extend": extend_build, "probe-extended": probe_extended}[args.action](args)


if __name__ == "__main__":
    raise SystemExit(main())
