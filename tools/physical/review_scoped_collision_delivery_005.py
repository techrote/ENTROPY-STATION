"""Read-only collision audit of a completed D047 wrapper artifact.

Authenticate the actual executables and their output populations, compare every
record with the independently qualified scoped source, and retain every adverse
comparison against D021. This does not qualify the application populations.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import tomllib
import zipfile

from native_collision_probe_005 import feature_package
from native_momentum_probe import metadata, resolved_features
from review_collision_artifacts_005 import COHORTS, compare, write


def digest(data):
    return hashlib.sha256(data).hexdigest()


def tagged(data, expected):
    lines = data.decode().splitlines()
    actual = [line.split(" ", 1) for line in lines if line.startswith("ES_")]
    assert actual and all(tag == expected for tag, _ in actual)
    return [json.loads(payload) for _, payload in actual]


def without_timings(value):
    if isinstance(value, dict):
        return {k: without_timings(v) for k, v in value.items() if not k.endswith("_ns")}
    if isinstance(value, list):
        return [without_timings(v) for v in value]
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifact", type=Path, required=True)
    parser.add_argument("--artifact-sha256", required=True)
    parser.add_argument("--artifact-id", required=True)
    parser.add_argument("--extracted", type=Path, required=True)
    parser.add_argument("--source-work", type=Path, required=True)
    parser.add_argument("--scoped-reference", type=Path, required=True)
    parser.add_argument("--baseline-reference", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    assert digest(args.artifact.read_bytes()) == args.artifact_sha256
    assert digest(args.scoped_reference.read_bytes()) == "2aedaef20055f067b162625aa040147873a3d965e3d46245e88deb8319998f2c"
    assert digest(args.baseline_reference.read_bytes()) == "c3415ee189b07e7c235ed51ea919e433aa0ce1561a244ba99b26a56db255edb5"
    scoped = zipfile.ZipFile(args.scoped_reference)
    baseline = zipfile.ZipFile(args.baseline_reference)
    root = args.extracted / "advanced" if (args.extracted / "advanced").is_dir() else args.extracted
    build_path = root / "operational/operational-build.json"
    build = json.loads(build_path.read_text())
    assert not build["source"]["dirty"]
    assert build["native_source_binding"]["verified_before_and_after_four_library_build"]
    assert build["native_source_inventory"]["verified_before_and_after_build"]
    inventory_path = root / "operational/native-source-inventory.json"
    inventory = json.loads(inventory_path.read_text())
    assert digest(inventory_path.read_bytes()) == build["native_source_inventory"]["sha256"]
    scoped_inventory = json.loads(scoped.read("operational/native-source-inventory.json"))
    files = 0
    for name, rows in inventory.items():
        expected = {r["path"]: r for r in rows}
        assert len(expected) == len(rows)
        assert expected == {r["path"]: r for r in scoped_inventory[name]}
        for path, row in expected.items():
            data = (args.source_work / "sources" / name / path).read_bytes()
            assert len(data) == row["bytes"] and digest(data) == row["sha256"]
            files += 1
    assert files == 1039
    instruments = build["instruments"]
    pieces = [root / "operational" / name for name in (
        "native_momentum_probe.rs", "native_collision_operational_005.rs",
        "native_capsule_support_runtime_005.rs", "generated-frame-probe.rs")]
    for path, key in zip(pieces, ("historical_sha256", "additional_sha256", "support_runtime_sha256", "additional_frame_probe_sha256")):
        assert digest(path.read_bytes()) == instruments[key]
    assert instruments["historical_sha256"] == "d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8"
    assert instruments["additional_sha256"] == "a1396935a733c0acf9af47bb3508af7e5ed1e8e78358d949e73eb2208d11f29d"
    assert digest(b"\n".join(p.read_bytes() for p in pieces)) == instruments["combined_sha256"]
    features = resolved_features(metadata((root / "operational/resolved-features.log").read_text()))
    assert features == build["wrapper_3d_feature_union"]
    binary = root / "operational" / build["binary"]["path"]
    assert binary.stat().st_size == build["binary"]["bytes"]
    assert digest(binary.read_bytes()) == build["binary"]["sha256"]
    receipt = dict(schema_version=1, disposition="SCOPED_COLLISION_REPLAY_AUTHENTICATED_NOT_GLOBAL_ACCEPTANCE",
        artifact=dict(id=args.artifact_id, sha256=args.artifact_sha256, bytes=args.artifact.stat().st_size),
        source=build["source"], actual_native_files_authenticated=files,
        all_native_files_identical_to_scoped_source_2b251ec=True,
        native_inventory_sha256=digest(inventory_path.read_bytes()),
        operational_build_sha256=digest(build_path.read_bytes()),
        native_candidate=build["native_source_binding"]["candidate_id"],
        instruments=instruments, operational_executable=build["binary"],
        original_feature_union_verified=True, cohorts=[], geometry=[])
    total_records = 0
    for cohort, (test_name, observation_path, raw_path, case_count, check_count) in COHORTS.items():
        observation = json.loads((root / observation_path).read_text())
        raw = (root / raw_path).read_bytes()
        records = tagged(raw, "ES_NATIVE_OPERATIONAL005")
        assert len(records) == case_count == observation["scenario_count"]
        assert len({r["case"] for r in records}) == case_count
        assert sum(len(r["checks"]) for r in records) == check_count == observation["checks"]
        assert sum(not ok for r in records for ok in r["checks"].values()) == observation["failures"]
        assert digest(raw) == observation["raw_sha256"]
        assert raw == scoped.read(raw_path)
        assert observation["incoming_control_failures"] == 0
        assert observation["run"]["command"][0].replace("\\", "/").split("/")[-1] == binary.name
        if cohort != "operational":
            assert observation["binary_sha256"] == build["binary"]["sha256"]
            assert observation["actual_native_source_inventory_sha256"] == digest(inventory_path.read_bytes())
        prior = json.loads(baseline.read(observation_path))
        comparison = compare(prior, observation, "D047 actual wrapper collision source", cohort)
        write(args.output / (cohort + "-vs-D021.json"), comparison)
        receipt["cohorts"].append(dict(test_name=test_name, scenarios=case_count, checks=check_count,
            failures=observation["failures"], raw_sha256=digest(raw), all_records_byte_identical_to_scoped=True,
            new_failed_checks_vs_D021=len(comparison["regressed_checks"]),
            physical_depth_increases_vs_D021=comparison["physical_depth_increases"],
            executed_binary_sha256=build["binary"]["sha256"], output_tag="ES_NATIVE_OPERATIONAL005"))
        total_records += len(records)
    geometry = root / "geometry"
    geometry_path = geometry / "derived-geometry-build.json"
    gb = json.loads(geometry_path.read_text())
    assert gb["source_verified_before_and_after"]
    assert gb["actual_native_source_inventory_sha256"] == digest(inventory_path.read_bytes())
    bins = {r["name"]: r["path"] for r in tomllib.loads((geometry / "Cargo.toml").read_text())["bin"]}
    assert set(bins) == {"collision191", "index42", "capsule298"}
    assert resolved_features(metadata((geometry / "resolved-features.log").read_text())) == features
    assert feature_package(metadata((geometry / "resolved-features.log").read_text()), "parry2d", "0.31.1") == gb["original_wrapper_parry2d_features"]
    for source, executable, count, tag in zip(gb["instruments"], gb["executables"], (191,42,298),
            ("ES_NATIVE_COLLISION005", "ES_NATIVE_INDEX2D005", "ES_NATIVE_CAPSULE_SUPPORT005")):
        label = source["label"]
        assert bins[label] == "src/" + source["source"]
        assert digest((geometry / source["source"]).read_bytes()) == source["sha256"]
        assert (geometry / source["source"]).read_bytes() == scoped.read("geometry/" + source["source"])
        program = geometry / executable["path"]
        assert digest(program.read_bytes()) == executable["sha256"] and program.stat().st_size == executable["bytes"]
        raw = (geometry / (label + "-raw.log")).read_bytes()
        rows = tagged(raw, tag)
        assert len(rows) == 1 and rows[0]["checks"] == count
        assert len(rows[0]["rows"]) == (21 if label == "index42" else count)
        obs = json.loads((geometry / (label + "-observations.json")).read_text())
        assert digest(raw) == obs["raw_sha256"] and obs["failures"] == 0
        assert obs["build_receipt_sha256"] == digest(geometry_path.read_bytes())
        assert obs["run"]["command"][0].replace("\\", "/").split("/")[-1] == program.name
        previous = tagged(scoped.read("geometry/" + label + "-raw.log"), tag)[0]
        assert without_timings(rows[0]) == without_timings(previous)
        receipt["geometry"].append(dict(label=label, checks=count, failures=0, source=source,
            executable=executable, output_tag=tag, raw_sha256=digest(raw),
            numerical_and_candidate_discovery_results_identical_to_scoped=True,
            timing_fields_retained_separately=True))
    assert len({r["sha256"] for r in gb["executables"]} | {build["binary"]["sha256"]}) == 4
    receipt["all_750_collision_records_byte_identical_to_scoped"] = total_records == 750
    receipt["limits"] = ["Actual application3737, support1910 and original momentum120 are separate audits: Linux by momentum; Windows application/source by delivery.",
        "Remaining44 original990 and57 common-frame960 adverse checks remain unqualified.",
        "Only measured timing fields differ in191/42; no performance improvement is inferred.",
        "The largest retained within-bound increase is2.9206276um, resulting in2.994537um phase depth; smaller increases remain in per-case receipts. No tolerance is relaxed."]
    write(args.output / "receipt.json", receipt)
    print(json.dumps({"receipt": str(args.output / "receipt.json"), "authenticated_native_files": files,
        "identical_collision_records": total_records, "distinct_executables": 4}))


if __name__ == "__main__":
    main()
