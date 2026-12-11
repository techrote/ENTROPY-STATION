"""Authenticate and run real native deferred-BVH join scheduling regressions.

Both alternatives use the selected wrapper's exact threading dependencies.
Original crate test-only packages may supplement its lock and are separately
authenticated against the original Rapier archive. Exit 1 retains the expected
blocking-control failure; exit 2 means incomplete build or evidence.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import platform
import re
import shutil
import time
import tomllib
import traceback

from install_dependencies import acquire, sha256
from native_bvh_join_005 import apply_cooperative_bvh_join, install_join_regression
from native_ccd_experiment import CRATES, RUST_TOOLCHAIN, extract_crate
from native_momentum_probe import SEED_BLOBS, fetch_seed, metadata, registry_rows
from run_lab import ROOT, run_logged, source_identity

THREADING = {"rayon", "rayon-core", "crossbeam-utils", "crossbeam-deque", "crossbeam-epoch"}


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def command(argv, cwd, output, label, receipt):
    row = run_logged([str(x) for x in argv], output / (label + ".log"), cwd=cwd, timeout=900)
    receipt.setdefault("commands", []).append(row)
    if row["returncode"]:
        raise RuntimeError(label + " failed; inspect " + str(output / row["log"]))
    return (output / row["log"]).read_text(encoding="utf-8", errors="strict")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=["control", "cooperative"], required=True)
    parser.add_argument("--dimension", choices=["2d", "3d"], required=True)
    for name in ("work", "output", "target", "cache"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    work, output, target, cache = (getattr(args, key).resolve() for key in ("work", "output", "target", "cache"))
    for path in (work, output, target):
        if path == ROOT or path.is_relative_to(ROOT) or ROOT.is_relative_to(path):
            raise ValueError("Native work/output/target must be outside the checkout")
    for path in (work, output):
        if path.exists() and any(path.iterdir()): raise ValueError("Use empty native work/output paths")
        path.mkdir(parents=True, exist_ok=True)
    receipt = {"schema_version": 1, "mission": "ES-PHYSICAL-BACKEND-RENAISSANCE-005",
        "source": source_identity(ROOT), "host": platform.platform(), "mode": args.mode,
        "dimension": args.dimension, "status": "INCOMPLETE", "disposition": "EXPERIMENTAL_DRAFT_HOLD",
        "selected_backend_changed": False, "production_package_built": False,
        "scope": "actual private native pipeline join and real deferred optimizer; deterministic occupied-peer schedule plus exact optimized-tree controls"}
    started = time.monotonic()
    try:
        receipt["rustc"] = command(["rustc", "+" + RUST_TOOLCHAIN, "-vV"], work, output, "rustc", receipt).strip()
        seed = work / "seed"; seed.mkdir()
        receipt["wrapper_seed"] = [fetch_seed(name, seed / name) for name in SEED_BLOBS]
        wrapper_lock = (seed / "Cargo.lock").read_text(encoding="utf-8")
        wrapper_registry = registry_rows(tomllib.loads(wrapper_lock))
        name = "rapier" + args.dimension
        archive, acquired = acquire({"name": name + "-0.36.1.crate", "sha256": CRATES[args.dimension],
            "url": "https://static.crates.io/crates/" + name + "/" + name + "-0.36.1.crate"}, cache)
        source = work / name; extract_crate(archive, source, name + "-0.36.1")
        receipt["rapier_archive"] = acquired
        crate_lock = (source / "Cargo.lock").read_text(encoding="utf-8")
        crate_registry = registry_rows(tomllib.loads(crate_lock))
        shutil.copy2(archive, output / archive.name)
        (output / "rapier-original-Cargo.lock").write_text(crate_lock, encoding="utf-8")
        for filename in SEED_BLOBS: shutil.copy2(seed / filename, output / ("wrapper-original-" + filename))
        # Keep wrapper versions when both locks name a package. Fill only names
        # absent from the wrapper, so cargo can resolve the crate's test harness
        # without silently updating its Rayon/Crossbeam implementation.
        names = {row["name"] for row in tomllib.loads(wrapper_lock)["package"]}
        additions = []
        for block in crate_lock.split("[[package]]")[1:]:
            package = tomllib.loads("[[package]]" + block)["package"][0]
            if package["name"] not in names and package.get("source", "").startswith("registry+"):
                additions.append("[[package]]" + block)
        (source / "Cargo.lock").write_text(wrapper_lock + "\n" + "".join(additions), encoding="utf-8")
        receipt["patches"] = []
        if args.mode == "cooperative":
            receipt["patches"].append(apply_cooperative_bvh_join(source, output, args.dimension))
        receipt["patches"].append(install_join_regression(source, output, args.dimension))
        features = "parallel,serde-serialize,enhanced-determinism"
        # Fetching is checksum-bound by the already authenticated two locks.
        command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--format-version=1", "--features", features],
            source, output, "resolve", receipt)
        resolved = tomllib.loads((source / "Cargo.lock").read_text())
        used = registry_rows(resolved)
        allowed = {**crate_registry, **wrapper_registry}
        if any(allowed.get(key) != checksum for key, checksum in used.items()):
            raise RuntimeError("Regression introduced a registry package absent from both authenticated locks")
        for package in THREADING:
            expected = {(key, value) for key, value in wrapper_registry.items() if key[0] == package}
            actual = {(key, value) for key, value in used.items() if key[0] == package}
            if actual != expected:
                raise RuntimeError("Regression changed exact wrapper threading dependency: " + package)
        data = metadata(command(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--offline",
            "--format-version=1", "--features", features], source, output, "resolved-metadata", receipt))
        receipt["registry_archives"] = []
        for package in data["packages"]:
            if not (package.get("source") or "").startswith("registry+"): continue
            key = (package["name"], package["version"], package["source"])
            extracted = Path(package["manifest_path"]).parent
            cached = extracted.parents[2] / "cache" / extracted.parent.name / (package["name"] + "-" + package["version"] + ".crate")
            if sha256(cached) != used[key]: raise RuntimeError("Registry archive bytes changed: " + package["name"])
            receipt["registry_archives"].append({"name": package["name"], "version": package["version"],
                "sha256": used[key], "source_lock": "wrapper" if key in wrapper_registry else "original_rapier_test_only"})
        receipt["threading_dependencies_equal_wrapper"] = True
        receipt["resolved_features"] = data["resolve"]["nodes"]
        shutil.copy2(source / "Cargo.lock", output / "test-resolved-Cargo.lock")
        shutil.copy2(source / "Cargo.toml", output / "test-Cargo.toml")
        os.environ.update(CARGO_TARGET_DIR=str(target), CARGO_INCREMENTAL="0", CARGO_PROFILE_TEST_DEBUG="0",
            CARGO_PROFILE_TEST_OPT_LEVEL="1", CARGO_TERM_COLOR="never")
        receipt["environment"] = {key: os.environ[key] for key in ("CARGO_TARGET_DIR", "CARGO_INCREMENTAL",
            "CARGO_PROFILE_TEST_DEBUG", "CARGO_PROFILE_TEST_OPT_LEVEL", "CARGO_TERM_COLOR")}
        argv = ["cargo", "+" + RUST_TOOLCHAIN, "test", "--locked", "--offline", "--lib", "entropy_join",
            "--features", features, "-j", str(args.jobs), "--", "--nocapture", "--test-threads=1"]
        row = run_logged(argv, output / "regression.log", cwd=source, timeout=900)
        receipt["test_run"] = row
        raw = (output / "regression.log").read_text(encoding="utf-8", errors="strict")
        found = re.findall(r"test result: (ok|FAILED)\. (\d+) passed; (\d+) failed;", raw)
        if row["timed_out"] or row["returncode"] not in (0, 101) or len(found) != 1:
            raise RuntimeError("Native regression build/process did not complete")
        _, passed, failed = found[0]; passed, failed = int(passed), int(failed)
        if passed + failed != 4 or (row["returncode"] == 0) != (failed == 0):
            raise RuntimeError("Native regression assertion ledger is incomplete or inconsistent")
        receipt.update(checks=4, passed=passed, failed=failed,
            status="COMPLETE_BOUNDED_PASS" if failed == 0 else "COMPLETE_ADVERSE_CONTROL",
            expected_control_failure=(args.mode == "control" and passed == 3 and failed == 1
                and "actual deferred-BVH join could not execute its own queued task" in raw),
            regression_log_sha256=sha256(output / "regression.log"))
        binaries = re.findall(r"Running unittests .*\((.+)\)", raw)
        if len(binaries) == 1:
            executable = Path(binaries[0]); saved = output / ("native-join-tests.exe" if os.name == "nt" else "native-join-tests")
            shutil.copy2(executable, saved)
            receipt["test_executable"] = {"path": saved.name, "sha256": sha256(saved), "bytes": saved.stat().st_size}
        return 1 if failed else 0
    except Exception as error:
        receipt.update(status="INCOMPLETE", failure=type(error).__name__ + ": " + str(error))
        (output / "exception.txt").write_text(traceback.format_exc(), encoding="utf-8")
        print(traceback.format_exc(), flush=True)
        return 2
    finally:
        receipt["elapsed_s"] = time.monotonic() - started
        write_json(output / "join-regression.json", receipt)
        print("ES_BVH_JOIN005 " + json.dumps({key: receipt.get(key) for key in
            ("status", "mode", "dimension", "checks", "passed", "failed", "expected_control_failure",
             "threading_dependencies_equal_wrapper")}), flush=True)


if __name__ == "__main__":
    raise SystemExit(main())
