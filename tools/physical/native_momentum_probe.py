"""Bounded native-state momentum diagnostic; never installs a game backend."""
from __future__ import annotations

import argparse
import difflib
import hashlib
import json
import os
import platform
import shutil
import time
import tomllib
import traceback
import urllib.request
from pathlib import Path

from install_dependencies import acquire, sha256
from native_ccd_experiment import (
    CRATES, RUST_TOOLCHAIN, WRAPPER_COMMIT, apply_explicit_ccd_activation,
    apply_pair_patch, extract_crate,
)
from run_lab import ROOT, run_logged, source_identity

PROBE_SOURCE = ROOT / "tools/physical/native_momentum_probe.rs"
PROBE_SOURCE_SHA256 = "d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8"
SEED_BLOBS = {
    "Cargo.toml": "3c4c89b856d29434874eb2932306fd0e06335df3",
    "Cargo.lock": "e8b6784a45aa6e2de36613532f8801b5c2340bc3",
}
FEATURE_PACKAGES = {"rapier3d": "0.36.1", "parry3d": "0.31.1",
                    "glamx": "0.3.1", "serde_json": "1.0.154"}
FRAGMENT = ROOT / "addons/rapier/experiments/relative-convex-001/sweep_pair_hit_gap.rs.inc"
PUBLIC_EVIDENCE = ROOT / "docs/physics/evidence/native-ccd-hit-gate-24ff.json"
EXPECTED_CASES = {
    f"{shape}_{hz}hz_{mode}"
    for shape in ("capsule", "utility", "cutter")
    for hz in (60, 120, 240) for mode in ("head_on", "free")
} | {"cutter_60hz_free_rotor_gyro_on", "cutter_60hz_free_rotor_gyro_off"}


def write_json(path: Path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def outside_source(path: Path):
    if path == ROOT or ROOT.is_relative_to(path) or path.is_relative_to(ROOT):
        raise ValueError("Disposable native work/reports must be outside the checkout")


def command(argv, label, reports, receipt, cwd=None, timeout=900):
    argv = [str(x) for x in argv]
    print("ES_NATIVE_MOMENTUM_COMMAND_START " + json.dumps({"label": label, "command": argv}), flush=True)
    row = run_logged(argv, reports / (label + ".log"), timeout=timeout, cwd=cwd)
    receipt.setdefault("commands", []).append(row)
    print("ES_NATIVE_MOMENTUM_COMMAND_END " + json.dumps({
        "label": label, "returncode": row["returncode"], "elapsed_s": row["elapsed_s"]}), flush=True)
    if row["returncode"] != 0:
        raise RuntimeError(label + " failed; see " + row["log"])
    return (reports / row["log"]).read_text(encoding="utf-8", errors="replace").strip()


def metadata(text):
    start = text.find('{"packages"')
    if start < 0:
        raise RuntimeError("Cargo metadata JSON missing")
    return json.JSONDecoder().raw_decode(text[start:])[0]


def resolved_features(data):
    nodes = {node["id"]: node for node in data["resolve"]["nodes"]}
    result = {}
    for name, version in FEATURE_PACKAGES.items():
        packages = [p for p in data["packages"] if p["name"] == name and p["version"] == version]
        if len(packages) != 1 or packages[0]["id"] not in nodes:
            raise RuntimeError("Expected one resolved feature package: " + name)
        package = packages[0]
        result[name] = {"version": version, "features": sorted(nodes[package["id"]]["features"])}
    return result


def registry_rows(lock):
    return {
        (p["name"], p["version"], p["source"]): p["checksum"]
        for p in lock["package"] if p.get("source", "").startswith("registry+")
    }


def fetch_seed(name, destination):
    url = "https://raw.githubusercontent.com/appsinacup/godot-rapier-physics/" + WRAPPER_COMMIT + "/" + name
    request = urllib.request.Request(url, headers={"User-Agent": "EntropyStation-NativeMomentum/1"})
    last_error = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=90) as response:
                content = response.read()
            blob = hashlib.sha1(b"blob " + str(len(content)).encode("ascii") + b"\0" + content).hexdigest()
            if blob != SEED_BLOBS[name]:
                raise RuntimeError("Exact seed Git blob mismatch: " + name)
            destination.write_bytes(content)
            return {"path": name, "url": url, "git_blob": blob, "sha256": sha256(destination),
                    "bytes": len(content)}
        except OSError as error:
            last_error = error
            if attempt < 2:
                time.sleep(attempt + 1)
    raise RuntimeError("Seed acquisition failed: " + name) from last_error


def build(args):
    work, reports = args.work.resolve(), args.reports.resolve()
    outside_source(work)
    outside_source(reports)
    if work.exists() and any(work.iterdir()):
        raise ValueError("Native momentum work directory must be empty")
    work.mkdir(parents=True, exist_ok=True)
    reports.mkdir(parents=True, exist_ok=True)
    receipt = {
        "schema_version": 1, "experiment": "native-momentum-state-001",
        "status": "BUILDING", "disposition": "EXPERIMENTAL_HOLD",
        "source": source_identity(ROOT), "wrapper_seed_commit": WRAPPER_COMMIT,
        "native_mode": "relative-convex-hit-gap-all",
        "selected_backend_changed": False, "owner_hardware_qualified": False,
        "host": platform.platform(), "host_image": os.environ.get("ImageVersion"),
        "profile": "dev opt-level=1 debug=0", "commands": [],
        "scope": "standalone native-state oracle diagnostic; no Godot wrapper binary or selected addon is compiled or replaced",
    }
    start = time.monotonic()
    try:
        if sha256(PROBE_SOURCE) != PROBE_SOURCE_SHA256:
            raise RuntimeError("Exact reviewed Rust probe source hash mismatch")
        receipt["rust_probe_sha256"] = sha256(PROBE_SOURCE)
        shutil.copyfile(PROBE_SOURCE, reports / PROBE_SOURCE.name)
        receipt["rustc"] = command(["rustc", "+" + RUST_TOOLCHAIN, "--version", "--verbose"],
                                   "rustc", reports, receipt)
        receipt["cargo"] = command(["cargo", "+" + RUST_TOOLCHAIN, "--version", "--verbose"],
                                   "cargo", reports, receipt)
        seed = work / "metadata-seed"
        (seed / "src").mkdir(parents=True)
        receipt["seed_files"] = [fetch_seed(name, seed / name) for name in SEED_BLOBS]
        # Cargo metadata/fetch only: no wrapper implementation is represented by this placeholder.
        (seed / "src/lib.rs").write_text("// Metadata-only placeholder; never compiled.\n", encoding="utf-8")
        for name in SEED_BLOBS:
            shutil.copyfile(seed / name, reports / ("wrapper-original-" + name))
        before = tomllib.loads((seed / "Cargo.lock").read_text(encoding="utf-8"))
        seed_lock_hash = sha256(seed / "Cargo.lock")
        command(["cargo", "+" + RUST_TOOLCHAIN, "fetch", "--locked"], "fetch-pinned-seed", reports, receipt, seed)
        original_metadata = metadata(command([
            "cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline", "--format-version=1",
            "--features", "serde-serialize,parallel,single-dim3,api-custom"],
            "wrapper-feature-metadata", reports, receipt, seed))
        if sha256(seed / "Cargo.lock") != seed_lock_hash:
            raise RuntimeError("Pinned seed lock mutated during metadata resolution")
        features = resolved_features(original_metadata)
        receipt["wrapper_feature_union"] = features

        asset = {"name": "rapier3d-0.36.1.crate", "sha256": CRATES["3d"],
                 "url": "https://static.crates.io/crates/rapier3d/rapier3d-0.36.1.crate"}
        archive, acquisition = acquire(asset, args.cache or work / "cache")
        source = work / "rapier3d"
        extract_crate(archive, source, "rapier3d-0.36.1")
        sweep = source / "src/dynamics/ccd/sweeps.rs"
        original, modified = apply_pair_patch(sweep, FRAGMENT.read_text(encoding="utf-8"))
        activation = apply_explicit_ccd_activation(source, "3d", reports)
        (reports / "rapier3d-sweeps.patch").write_text("".join(difflib.unified_diff(
            original.splitlines(True), modified.splitlines(True),
            fromfile="rapier3d/stock/sweeps.rs", tofile="rapier3d/candidate/sweeps.rs")), encoding="utf-8")
        shutil.copyfile(sweep, reports / "rapier3d-modified-sweeps.rs")
        shutil.copyfile(FRAGMENT, reports / FRAGMENT.name)
        shutil.copyfile(archive, reports / asset["name"])
        receipt["rapier"] = {"archive": acquisition, "activation_sources": activation,
            "modified_sweeps_sha256": sha256(sweep), "fragment_sha256": sha256(FRAGMENT),
            "vcs": json.loads((source / ".cargo_vcs_info.json").read_text(encoding="utf-8"))}
        project = work / "probe"
        (project / "src").mkdir(parents=True)
        shutil.copyfile(PROBE_SOURCE, project / "src/main.rs")
        manifest = ('[package]\nname = "entropy-native-momentum"\nversion = "0.0.1"\n'
                    'edition = "2024"\nrust-version = "1.94"\npublish = false\n\n[dependencies]\n')
        for name, entry in features.items():
            source_spec = ("path = " + json.dumps(str(source))) if name == "rapier3d" else (
                "version = " + json.dumps("=" + entry["version"]))
            manifest += name + " = { " + source_spec + ", default-features = false, features = " + json.dumps(entry["features"]) + " }\n"
        manifest += "\n[profile.dev]\nopt-level = 1\ndebug = 0\n"
        (project / "Cargo.toml").write_text(manifest, encoding="utf-8", newline="\n")
        shutil.copyfile(seed / "Cargo.lock", project / "Cargo.lock")
        probe_metadata = metadata(command([
            "cargo", "+" + RUST_TOOLCHAIN, "metadata", "--offline", "--format-version=1"],
            "probe-feature-metadata", reports, receipt, project))
        actual_features = resolved_features(probe_metadata)
        receipt["probe_feature_union"] = actual_features
        if actual_features != features:
            raise RuntimeError("Standalone Rapier/Parry/glamx/serde feature union differs from the pinned wrapper")
        after = tomllib.loads((project / "Cargo.lock").read_text(encoding="utf-8"))
        pinned = registry_rows(before)
        used = registry_rows(after)
        if not used or any(pinned.get(key) != checksum for key, checksum in used.items()):
            raise RuntimeError("Probe introduced an unpinned registry package/version/checksum")
        receipt["registry_packages"] = []
        for package in probe_metadata["packages"]:
            if not (package.get("source") or "").startswith("registry+"):
                continue
            key = (package["name"], package["version"], package["source"])
            if key not in used:
                raise RuntimeError("Metadata package is absent from resolved lock")
            extracted = Path(package["manifest_path"]).parent
            crate = extracted.parents[2] / "cache" / extracted.parent.name / (
                package["name"] + "-" + package["version"] + ".crate")
            if sha256(crate) != used[key]:
                raise RuntimeError("Resolved crate bytes differ from pinned checksum: " + package["name"])
            receipt["registry_packages"].append({
                "name": package["name"], "version": package["version"], "source": package["source"],
                "sha256": used[key], "bytes": crate.stat().st_size})
        receipt["registry_lock_policy"] = "Exact original registry package/version/source/checksum subset; only unused packages removed and local Rapier/probe root added"
        receipt["features_match_wrapper"] = True
        receipt["registry_archives_authenticated"] = len(receipt["registry_packages"])
        for name in ("Cargo.toml", "Cargo.lock"):
            shutil.copyfile(project / name, reports / ("probe-" + name))
        receipt["probe_manifest_sha256"] = sha256(project / "Cargo.toml")
        receipt["probe_lock_sha256"] = sha256(project / "Cargo.lock")
        os.environ.update(CARGO_PROFILE_DEV_DEBUG="0", CARGO_PROFILE_DEV_OPT_LEVEL="1", CARGO_BUILD_JOBS="2")
        command(["cargo", "+" + RUST_TOOLCHAIN, "build", "--locked", "--offline"],
                "compile-native-momentum", reports, receipt, project, timeout=900)
        executable = project / "target/debug" / ("entropy-native-momentum.exe" if os.name == "nt" else "entropy-native-momentum")
        if not executable.is_file():
            raise RuntimeError("Native diagnostic executable missing")
        receipt["executable"] = str(executable)
        receipt["executable_sha256"] = sha256(executable)
        receipt["status"] = "BUILT_NOT_PHYSICS_QUALIFIED"
        return 0
    except Exception as error:
        receipt["status"] = "BUILD_FAILED"
        receipt["failure"] = type(error).__name__ + ": " + str(error)
        trace = traceback.format_exc()
        (reports / "build-exception.txt").write_text(trace, encoding="utf-8")
        print("ES_NATIVE_MOMENTUM_BUILD_FAILURE " + json.dumps({"failure": receipt["failure"], "traceback": trace}), flush=True)
        return 1
    finally:
        receipt["build_elapsed_s"] = time.monotonic() - start
        write_json(work / "native-momentum-build.json", receipt)
        write_json(reports / "native-momentum-build.json", receipt)


def public_comparison(scenarios):
    evidence = json.loads(PUBLIC_EVIDENCE.read_text(encoding="utf-8"))
    variants = [x for x in evidence["variants"]
                if x["platform"] == "Linux" and x["mode"] == "relative-convex-hit-gap-all"]
    if len(variants) != 1:
        raise RuntimeError("Expected one authenticated Linux public comparison variant")
    variant = variants[0]
    names = {"capsule": "actor-capsule", "utility": "utility-broadside", "cutter": "cutter-broadside"}
    results = []
    # Variant rows are the actual committed compact reports, with raw artifacts separately pinned.
    for native in scenarios:
        if not native["matches_public_nominal_setup"] or not native["collisions"]:
            continue
        expected_profile = names[native["profile"]] + "-" + str(native["physics_hz"])
        selected = [public for public in variant["retained_scenarios"]
                    if public.get("dimension") == "3d"
                    and public.get("physics_hz") == native["physics_hz"]
                    and public.get("profile") == expected_profile
                    and public.get("case", "").startswith("3d_head_on_")]
        if len(selected) != 1:
            # Do not guess a different row schema or silently compare an unmatched fixture.
            raise RuntimeError("Expected one public nominal scenario for " + native["case"] + "; found " + str(len(selected)))
        public = selected[0]
        results.append({
            "native_case": native["case"], "public_case": public,
            "native_final_physical_angular_error_kg_m2_s": native["final_physical_angular_error_kg_m2_s"],
            "native_final_effective_angular_error_kg_m2_s": native["final_native_effective_angular_error_kg_m2_s"],
            "native_peak_oracle_disagreement_kg_m2_s": native["peak_physical_native_angular_disagreement_kg_m2_s"],
            "native_final_energy_j": native["final_energy_j"],
            "interpretation": "Matched setup and declared solver settings; no equality or causal conclusion assumed before trajectory comparison",
        })
    return {"source_commit": evidence["source_commit"], "run_id": evidence["run_id"],
            "artifact": variant["artifact"], "evidence_sha256": sha256(PUBLIC_EVIDENCE), "comparisons": results}


def probe(args):
    work, reports = args.work.resolve(), args.reports.resolve()
    outside_source(work)
    outside_source(reports)
    reports.mkdir(parents=True, exist_ok=True)
    result = {"schema_version": 1, "experiment": "native-momentum-state-001",
              "disposition": "EXPERIMENTAL_HOLD", "status": "INCOMPLETE",
              "selected_backend_changed": False, "owner_hardware_qualified": False}
    try:
        build_receipt = json.loads((work / "native-momentum-build.json").read_text(encoding="utf-8"))
        if build_receipt["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
            raise RuntimeError("Native probe requires a completed authenticated build")
        executable = Path(build_receipt["executable"])
        if sha256(executable) != build_receipt["executable_sha256"]:
            raise RuntimeError("Native executable changed after build")
        row = run_logged([str(executable)], reports / "native-momentum-raw.log",
                         timeout=120, cwd=executable.parent)
        result["run"] = row
        result["build_receipt_sha256"] = sha256(work / "native-momentum-build.json")
        if row["timed_out"] or row["returncode"] not in (0, 1):
            raise RuntimeError("Native probe crashed, timed out, or returned an unexpected exit")
        raw = (reports / row["log"]).read_text(encoding="utf-8", errors="strict")
        scenarios = [json.loads(line[len("ES_NATIVE_MOMENTUM "):])
                     for line in raw.splitlines() if line.startswith("ES_NATIVE_MOMENTUM ")]
        cases = [x["case"] for x in scenarios]
        if len(cases) != len(EXPECTED_CASES) or set(cases) != EXPECTED_CASES:
            raise RuntimeError("Native probe did not produce all unique expected scenarios")
        for scenario in scenarios:
            if len(scenario["trajectory"]) != scenario["samples"]:
                raise RuntimeError("Incomplete native trajectory: " + scenario["case"])
            write_json(reports / "scenarios" / (scenario["case"] + ".json"), scenario)
        failures = sum(not x["pass"] for x in scenarios)
        if (row["returncode"] == 0) != (failures == 0):
            raise RuntimeError("Native failure disposition does not match its actual process exit")
        result["scenarios"] = [{k: v for k, v in x.items() if k != "trajectory"} for x in scenarios]
        result["scenario_count"] = len(scenarios)
        result["failed_scenarios"] = failures
        result["checks"] = sum(len(x["checks"]) for x in scenarios)
        result["failed_checks"] = sum(sum(not v for v in x["checks"].values()) for x in scenarios)
        result["public_comparison"] = public_comparison(scenarios)
        result["status"] = "ADVERSE_FAIL" if failures else "BOUNDED_ORACLE_DIAGNOSTIC_PASS_ONLY"
        result["limits"] = [
            "Standalone native Rapier source experiment, not the selected Godot backend",
            "One Linux CPU build; no Windows or owner hardware claim",
            "Original final momentum gates retained; peak quantities also reported",
            "No collision geometry, solver, or controller correction introduced by this probe",
            "Gyro-on/off free rotor controls are additional diagnostics, not substitutes for the 18 matched nominal cases",
            "A difference from public callbacks requires trajectory/phase analysis, not automatic attribution to caching",
        ]
        print("ES_NATIVE_MOMENTUM_RESULT " + json.dumps(result, separators=(",", ":"), allow_nan=False), flush=True)
        return 1 if failures else 0
    except Exception as error:
        result["failure"] = type(error).__name__ + ": " + str(error)
        trace = traceback.format_exc()
        (reports / "probe-exception.txt").write_text(trace, encoding="utf-8")
        print("ES_NATIVE_MOMENTUM_PROBE_FAILURE " + json.dumps({"failure": result["failure"], "traceback": trace}), flush=True)
        return 1
    finally:
        write_json(reports / "native-momentum-qualification.json", result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "probe"))
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--reports", type=Path, required=True)
    parser.add_argument("--cache", type=Path)
    args = parser.parse_args()
    return build(args) if args.action == "build" else probe(args)


if __name__ == "__main__":
    raise SystemExit(main())
