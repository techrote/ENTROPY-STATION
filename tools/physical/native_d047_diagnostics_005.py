"""D063: run only missing progress504 and compile immutable query216 on selected D047.

No native patch, wrapper compilation or historical cohort replay is performed.
The query instrument's continuation-only API incompatibility is retained as a
build result with zero scientific checks, never as216 physical failures.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import tomllib
import zipfile

from install_dependencies import acquire, sha256
from native_ccd_experiment import RUST_TOOLCHAIN, extract_crate
from native_collision_build_005 import PARRY3D, prepare_sources
from native_collision_campaign_005 import write_json
from native_collision_frame_probe_005 import frame_probe_source
from native_collision_progress_probe_005 import progress_probe_source
from native_collision_progress_005 import run_progress
from native_momentum_binding_005 import authenticate_binding, overlay_bound_crate, source_rows
from native_momentum_probe import metadata, registry_rows, resolved_features
from run_lab import ROOT, run_logged, source_identity

EXPECTED = {
    "native_momentum_probe.rs": "d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8",
    "native_collision_operational_005.rs": "a1396935a733c0acf9af47bb3508af7e5ed1e8e78358d949e73eb2208d11f29d",
    "native_continuation_contract_005.rs": "a2e3273aed8cea0ee4f0f2ca2b5ebaaeb8f01b9f41217dd08e0f324526e5263c",
}
PROGRESS_SHA = "0fad0c8663e473a5f00bfcc49892d70e33721f36118735567cfdb2b2aaf6402f"
MISSING_APIS = ["entropy_continuation_contract_probe", "entropy_zero_gap_continuation_counts"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", type=Path, required=True)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    upstream, root = args.upstream.resolve(), args.root.resolve()
    if root == ROOT or root.is_relative_to(ROOT) or ROOT.is_relative_to(root):
        raise ValueError("Diagnostic work must be outside checkout")
    if root.exists() and any(root.iterdir()):
        raise ValueError("Diagnostic evidence/work must be empty")
    evidence = root / "evidence"
    build_output = evidence / "build"
    build_output.mkdir(parents=True)
    report = dict(schema_version=1, status="INCOMPLETE", source=source_identity(ROOT),
                  decision="D063 bounded diagnostic backfill; D055 existing scope unchanged",
                  upstream_source="66acdfbf22240e1f3ab88556cea5fd73db5d6397",
                  upstream_run=48858806038, upstream_artifact=16563596592,
                  native_source_mutations=0, wrapper_builds=0, historical_cohorts_executed=0,
                  scope="Only additional72/504 progress execution and immutable54/216 query compile attempt")
    try:
        for name, expected in EXPECTED.items():
            if sha256(ROOT / "tools/physical" / name) != expected:
                raise RuntimeError("Immutable instrument changed: " + name)
        archive = upstream / "native-source-work.zip"
        source_record = json.loads((upstream / "native-source-work.json").read_text())
        if (source_record["source_commit"] != report["upstream_source"] or
                archive.stat().st_size != 3201706 or
                sha256(archive) != "f2ff4926a3912a974c70dfef5a614800c2ab6f2fe8cc62358f04a04de5101d2b"):
            raise RuntimeError("Selected D047 source archive mismatch")
        archived_source = root / "upstream-source"
        with zipfile.ZipFile(archive) as z:
            for item in z.infolist():
                path = PurePosixPath(item.filename)
                if (path.is_absolute() or ".." in path.parts or not path.parts or
                        path.parts[0] not in ("wrapper", "sources") or
                        ((item.external_attr >> 16) & 0o170000) == 0o120000):
                    raise RuntimeError("Unsafe native source archive path")
                if not item.is_dir():
                    destination = archived_source.joinpath(*path.parts)
                    destination.parent.mkdir(parents=True, exist_ok=True)
                    destination.write_bytes(z.read(item))
        native_manifest = upstream / "native/native-candidate.json"
        binding = authenticate_binding(native_manifest, archived_source)
        for key in ("manifest_sha256", "build_receipt_sha256", "source_inventory_sha256"):
            if binding["receipt"][key] != source_record["binding"][key]:
                raise RuntimeError("Selected source/four-library binding mismatch: " + key)
        write_json(evidence / "upstream-native-binding.json", binding["receipt"])
        for name in ("native-source-work.zip", "native-source-work.json"):
            shutil.copy2(upstream / name, evidence / name)
        selected = upstream / "advanced/operational"
        selected_build = json.loads((selected / "operational-build.json").read_text())
        if (selected_build["source"]["commit"] != report["upstream_source"] or
                sha256(selected / selected_build["binary"]["path"]) != selected_build["binary"]["sha256"]):
            raise RuntimeError("Selected D047 original probe identity mismatch")
        if "additional_progress_probe_sha256" in selected_build["instruments"]:
            raise RuntimeError("Baseline already declares progress; inspect before duplicate compilation")
        report["selected_existing_probe"] = dict(binary=selected_build["binary"],
            progress_entry_present=False, evidence="Authenticated original build has no generated-progress instrument or dispatch")
        shutil.copy2(selected / "operational-build.json", evidence / "selected-original-operational-build.json")

        work, target = root / "native-work", root / "target"
        native_assets = evidence / "native-assets"
        native_assets.mkdir()
        sources, assets = prepare_sources(work, native_assets, root / "cache", "stock-rebuild")
        parry_archive, acquired = acquire({"name": "parry3d-0.31.1.crate", "sha256": PARRY3D,
            "url": "https://static.crates.io/crates/parry3d/parry3d-0.31.1.crate"}, root / "cache/native-crates")
        sources["parry3d"] = work / "sources/parry3d"
        extract_crate(parry_archive, sources["parry3d"], "parry3d-0.31.1")
        shutil.copy2(parry_archive, native_assets / parry_archive.name)
        assets.append(dict(crate="parry3d", archive=acquired, patches=[]))
        for name, destination in sources.items():
            overlay_bound_crate(binding, name, destination)
        inventory = {name: binding["inventory"][name] for name in sorted(sources)}
        if sum(map(len, inventory.values())) != 1039:
            raise RuntimeError("Selected native source population changed")
        inventory_path = build_output / "native-source-inventory.json"
        write_json(inventory_path, inventory)

        def verify_sources():
            for name, expected in inventory.items():
                if source_rows(sources[name]) != expected:
                    raise RuntimeError("Selected source changed: " + name)
            authenticate_binding(native_manifest, archived_source)

        project = work / "probe"
        (project / "src").mkdir(parents=True)
        historical = ROOT / "tools/physical/native_momentum_probe.rs"
        original = ROOT / "tools/physical/native_collision_operational_005.rs"
        support = ROOT / "tools/physical/native_capsule_support_runtime_005.rs"
        generated_progress = progress_probe_source(original)
        if hashlib.sha256(generated_progress).hexdigest() != PROGRESS_SHA:
            raise RuntimeError("The established504 diagnostic changed")
        combined = (historical.read_bytes() + b"\n" + original.read_bytes() + b"\n" +
                    support.read_bytes() + b"\n" + frame_probe_source(original) + b"\n" + generated_progress)
        (project / "src/combined.rs").write_bytes(combined)
        (project / "src/progress.rs").write_text('#![recursion_limit="512"]\n#[path="combined.rs"]\n#[allow(dead_code)]\nmod probe;\nfn main(){probe::collision_progress_main()}\n')
        shutil.copy2(ROOT / "tools/physical/native_continuation_contract_005.rs", project / "src/query.rs")
        for path in (project / "src").iterdir():
            shutil.copy2(path, build_output / path.name)
        (build_output / "additional-progress-probe.rs").write_bytes(generated_progress)
        for name in EXPECTED:
            shutil.copy2(ROOT / "tools/physical" / name, build_output / name)
        manifest = (selected / "probe-Cargo.toml").read_text()
        counts = {name: 0 for name in ("rapier3d", "parry3d")}

        def relocate(match):
            original_path = json.loads(match.group(1))
            name = Path(original_path).name
            if name not in counts:
                raise RuntimeError("Unexpected native dependency path")
            counts[name] += 1
            return "path=" + json.dumps(str(sources[name]))

        manifest = re.sub(r'path=("[^"\n]+")', relocate, manifest)
        if counts != {"rapier3d": 1, "parry3d": 2} or "[[bin]]" in manifest:
            raise RuntimeError("Unexpected original probe manifest")
        targets = {"progress": "entropy-d047-progress005-native", "query": "entropy-d047-query216005-native"}
        for name, target_name in targets.items():
            manifest += '\n[[bin]]\nname=' + json.dumps(target_name) + '\npath="src/' + name + '.rs"\n'
        (project / "Cargo.toml").write_text(manifest)
        shutil.copy2(selected / "probe-Cargo.lock", project / "Cargo.lock")
        locked = (project / "Cargo.lock").read_bytes()
        for name in ("Cargo.toml", "Cargo.lock"):
            shutil.copy2(project / name, build_output / name)
        os.environ.update(CARGO_TARGET_DIR=str(target), CARGO_INCREMENTAL="0",
                          CARGO_PROFILE_DEV_OPT_LEVEL="1", CARGO_PROFILE_DEV_DEBUG="0")
        verify_sources()
        meta_run = run_logged(["cargo", "+" + RUST_TOOLCHAIN, "metadata", "--locked", "--format-version=1"],
                              build_output / "metadata.log", cwd=project, timeout=600)
        if meta_run["returncode"] != 0 or (project / "Cargo.lock").read_bytes() != locked:
            raise RuntimeError("Diagnostic locked metadata failed or changed lock")
        meta = metadata((build_output / "metadata.log").read_text())
        features = resolved_features(meta)
        if features != selected_build["wrapper_3d_feature_union"]:
            raise RuntimeError("Diagnostic native feature union differs from selected D047")
        for name in ("rapier3d", "parry3d"):
            packages = [p for p in meta["packages"] if p["name"] == name]
            if len(packages) != 1 or Path(packages[0]["manifest_path"]).resolve() != sources[name] / "Cargo.toml":
                raise RuntimeError("Native crate identity is not the authenticated local source")
        pinned = registry_rows(tomllib.loads(locked.decode()))
        if registry_rows(tomllib.loads((project / "Cargo.lock").read_text())) != pinned:
            raise RuntimeError("Registry lock changed")
        build = dict(schema_version=1, source=source_identity(ROOT), status="BUILDING_MISSING_DIAGNOSTICS_ONLY",
            selected_source=report["upstream_source"], native_inventory_sha256=sha256(inventory_path),
            native_files=1039, native_source_mutations=0, source_assets=assets,
            wrapper_3d_feature_union=features, original_native_feature_union_verified=True,
            metadata=meta_run, lock_sha256=sha256(project / "Cargo.lock"), explicit_cargo_targets=targets,
            profile="dev opt-level=1 debug=0 incremental=false; one native worker",
            instruments={**EXPECTED, "additional_progress_probe_sha256": PROGRESS_SHA,
                         "combined_sha256": sha256(project / "src/combined.rs"),
                         "historical_prefix_unmodified": combined.startswith(historical.read_bytes())})
        write_json(build_output / "operational-build.json", build)
        query_build = run_logged(["cargo", "+" + RUST_TOOLCHAIN, "build", "--offline", "--locked",
                                 "--bin", targets["query"], "-j", str(args.jobs)],
                                build_output / "query-build.log", cwd=project, timeout=900)
        query_log = (build_output / "query-build.log").read_text()
        if query_build["returncode"] == 0:
            raise RuntimeError("Unexpected query API availability; do not silently reinterpret D047")
        if query_build["timed_out"] or "E0599" not in query_log or not all(api in query_log for api in MISSING_APIS):
            raise RuntimeError("Query build failed for an unclassified cause")
        verify_sources()
        report["query216"] = dict(test_name="additional54 actual-native prefix query contracts /216",
            status="INSTRUMENT_API_INCOMPATIBLE_ZERO_SCIENTIFIC_CHECKS", declared_scenarios=54,
            declared_checks=216, actual_scenarios_executed=0, actual_checks_executed=0,
            physical_failure_count=None, instrument_sha256=EXPECTED["native_continuation_contract_005.rs"],
            missing_selected_native_apis=MISSING_APIS, compile=query_build,
            compile_log_sha256=sha256(build_output / "query-build.log"),
            limitation="These APIs belong to rejected continuation variants. No API adapter, native patch or216-check physics claim is made.")
        write_json(evidence / "query-contract-compatibility.json", report["query216"])
        progress_build = run_logged(["cargo", "+" + RUST_TOOLCHAIN, "build", "--offline", "--locked",
                                    "--bin", targets["progress"], "-j", str(args.jobs)],
                                   build_output / "progress-build.log", cwd=project, timeout=900)
        if progress_build["returncode"] != 0:
            raise RuntimeError("Selected progress diagnostic failed to compile")
        verify_sources()
        if (project / "Cargo.lock").read_bytes() != locked:
            raise RuntimeError("Lock changed during diagnostic compilation")
        binary = build_output / (targets["progress"] + (".exe" if os.name == "nt" else ""))
        shutil.copy2(target / "debug" / binary.name, binary)
        build.update(status="BUILT_NOT_PHYSICS_QUALIFIED", build=progress_build,
                     source_verified_before_and_after=True,
                     binary=dict(path=binary.name, bytes=binary.stat().st_size, sha256=sha256(binary)))
        write_json(build_output / "operational-build.json", build)
        report["progress504"] = run_progress(work, build_output, evidence / "progress")
        verify_sources()
        report.update(status="COMPLETE_DIAGNOSTIC_BACKFILL_FOR_REVIEW",
                      native_sources_identical_before_after_build_and_run=True,
                      build_receipt_sha256=sha256(build_output / "operational-build.json"),
                      native_inventory_sha256=sha256(inventory_path))
        return 0
    except Exception as error:
        report["failure"] = type(error).__name__ + ": " + str(error)
        return 2
    finally:
        write_json(evidence / "diagnostic-backfill.json", report)
        print(json.dumps({key: report.get(key) for key in ("status", "failure", "progress504", "query216")}), flush=True)


if __name__ == "__main__":
    raise SystemExit(main())
