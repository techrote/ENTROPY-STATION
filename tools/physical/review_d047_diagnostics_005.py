"""Read-only D063 source, executable, progress and query-compatibility peer audit."""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import io
import json
from pathlib import Path
import re
import tomllib
import zipfile

from native_momentum_binding_005 import canonical_rows
from native_momentum_probe import metadata, resolved_features
from review_ccd_empty_cache_artifacts_005 import records


D063_SHA = "c93ce6609be19a57f3449659b6f2d466e93fdc0b0b580d0d029643a7864ee0f1"
D047_SHA = "8c6340be127502c8bae883518b70fe3f06966c04cdeec1ce51c95b32e87b2bf2"
PROGRESS_SHA = "0fad0c8663e473a5f00bfcc49892d70e33721f36118735567cfdb2b2aaf6402f"
QUERY_SHA = "a2e3273aed8cea0ee4f0f2ca2b5ebaaeb8f01b9f41217dd08e0f324526e5263c"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def authenticated(path, expected):
    data = path.read_bytes()
    if sha(data) != expected:
        raise ValueError("Outer artifact digest mismatch")
    archive = zipfile.ZipFile(io.BytesIO(data))
    if len(archive.namelist()) != len(set(archive.namelist())):
        raise ValueError("Duplicate artifact path")
    return archive


def normalized_manifest(text):
    result = tomllib.loads(text)
    binaries = result.pop("bin", [])
    paths = []

    def visit(value):
        if isinstance(value, dict):
            for key, child in list(value.items()):
                if key == "path" and isinstance(child, str):
                    name = Path(child).name
                    paths.append(name)
                    value[key] = name
                else:
                    visit(child)
        elif isinstance(value, list):
            for child in value:
                visit(child)

    visit(result)
    if Counter(paths) != {"rapier3d": 1, "parry3d": 2}:
        raise ValueError("Unexpected manifest path relocation")
    return result, binaries


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifact", type=Path, required=True)
    parser.add_argument("--selected-artifact", type=Path, required=True)
    parser.add_argument("--a-only-artifact", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    current = authenticated(args.artifact, D063_SHA)
    selected = authenticated(args.selected_artifact, D047_SHA)
    report = json.loads(current.read("diagnostic-backfill.json"))
    if report["source"]["commit"] != "dbf87575a4bbe18a1dbacfd55751e16096fca32a" or report["source"]["dirty"]:
        raise ValueError("Wrong or dirty diagnostic source")
    if report["upstream_source"] != "66acdfbf22240e1f3ab88556cea5fd73db5d6397" or report["upstream_artifact"] != 16563596592:
        raise ValueError("Wrong selected baseline")
    archive_bytes = current.read("native-source-work.zip")
    if archive_bytes != selected.read("native-source-work.zip"):
        raise ValueError("Selected native source archive changed")
    binding = json.loads(current.read("upstream-native-binding.json"))
    source_record = json.loads(current.read("native-source-work.json"))
    if binding != source_record["binding"] or current.read("native-source-work.json") != selected.read("native-source-work.json"):
        raise ValueError("Native source/four-library binding differs from selected D047")
    archived = zipfile.ZipFile(io.BytesIO(archive_bytes))
    if len(archived.namelist()) != len(set(archived.namelist())):
        raise ValueError("Duplicate native source path")
    source_count = 0
    for crate, expected in binding["source_inventory"].items():
        prefix = "wrapper/" if crate == "godot-rapier-wrapper" else "sources/" + crate + "/"
        actual = []
        for name in archived.namelist():
            if name.startswith(prefix) and not name.endswith("/"):
                data = archived.read(name)
                actual.append({"path": name[len(prefix):], "bytes": len(data), "sha256": sha(data)})
        if canonical_rows(actual) != canonical_rows(expected):
            raise ValueError("Native source archive/inventory mismatch")
        source_count += len(actual)
    if source_count != 1137:
        raise ValueError("Source archive population changed")
    for library in binding["built_libraries"]:
        data = selected.read("native/" + library["path"])
        if sha(data) != library["sha256"] or len(data) != library["bytes"]:
            raise ValueError("Selected wrapper library bytes differ from source binding")
    inventory_raw = current.read("build/native-source-inventory.json")
    inventory = json.loads(inventory_raw)
    for crate, rows in inventory.items():
        if canonical_rows(rows) != canonical_rows(binding["source_inventory"][crate]):
            raise ValueError("Diagnostic source differs from actual selected native source")
    if sum(map(len, inventory.values())) != 1039:
        raise ValueError("Diagnostic native source population changed")
    build_raw = current.read("build/operational-build.json")
    build = json.loads(build_raw)
    if sha(build_raw) != report["build_receipt_sha256"] or sha(inventory_raw) != build["native_inventory_sha256"]:
        raise ValueError("Diagnostic build/source receipt chain mismatch")
    if not build["source_verified_before_and_after"] or not report["native_sources_identical_before_after_build_and_run"]:
        raise ValueError("Missing source lifecycle verification")
    old_build = json.loads(selected.read("advanced/operational/operational-build.json"))
    if current.read("selected-original-operational-build.json") != selected.read("advanced/operational/operational-build.json"):
        raise ValueError("Original selected build receipt changed")
    if "additional_progress_probe_sha256" in old_build["instruments"]:
        raise ValueError("Backfill duplicates an already built progress entry")
    lock = current.read("build/Cargo.lock")
    if lock != selected.read("advanced/operational/probe-Cargo.lock") or sha(lock) != build["lock_sha256"]:
        raise ValueError("Diagnostic lock changed")
    one, bins = normalized_manifest(current.read("build/Cargo.toml").decode())
    two, old_bins = normalized_manifest(selected.read("advanced/operational/probe-Cargo.toml").decode())
    expected_bins = [{"name": "entropy-d047-progress005-native", "path": "src/progress.rs"},
                     {"name": "entropy-d047-query216005-native", "path": "src/query.rs"}]
    if one != two or old_bins or bins != expected_bins:
        raise ValueError("Manifest changed beyond path relocation/distinct targets")
    meta = metadata(current.read("build/metadata.log").decode())
    features = resolved_features(meta)
    if features != build["wrapper_3d_feature_union"] or features != old_build["wrapper_3d_feature_union"]:
        raise ValueError("Resolved native feature union mismatch")
    for name in ["rapier3d", "parry3d"]:
        matches = [p for p in meta["packages"] if p["name"] == name]
        if len(matches) != 1 or matches[0]["source"] is not None or not matches[0]["manifest_path"].endswith("/sources/" + name + "/Cargo.toml"):
            raise ValueError("Metadata resolves a different native crate")
    progress_probe = current.read("build/additional-progress-probe.rs")
    if sha(progress_probe) != PROGRESS_SHA:
        raise ValueError("Established progress instrument changed")
    for name in ["native_momentum_probe.rs", "native_collision_operational_005.rs"]:
        if current.read("build/" + name) != selected.read("advanced/operational/" + name):
            raise ValueError("Underlying original instrument changed")
    combined = (current.read("build/native_momentum_probe.rs") + b"\n" +
                current.read("build/native_collision_operational_005.rs") + b"\n" +
                selected.read("advanced/operational/native_capsule_support_runtime_005.rs") + b"\n" +
                selected.read("advanced/operational/generated-frame-probe.rs") + b"\n" + progress_probe)
    if combined != current.read("build/combined.rs") or sha(combined) != build["instruments"]["combined_sha256"]:
        raise ValueError("Diagnostic program differs from exact instrument composition")
    entry = '#![recursion_limit="512"]\n#[path="combined.rs"]\n#[allow(dead_code)]\nmod probe;\nfn main(){probe::collision_progress_main()}\n'
    if current.read("build/progress.rs").decode() != entry:
        raise ValueError("Direct progress entry changed")
    target = build["explicit_cargo_targets"]["progress"]
    command = build["build"]["command"]
    if target != expected_bins[0]["name"] or command[command.index("--bin") + 1] != target or build["build"]["returncode"] != 0:
        raise ValueError("Distinct progress target was not explicitly built")
    binary = current.read("build/" + build["binary"]["path"])
    if sha(binary) != build["binary"]["sha256"] or len(binary) != build["binary"]["bytes"]:
        raise ValueError("Executed progress binary digest mismatch")
    progress = json.loads(current.read("progress/observations.json"))
    raw = current.read("progress/raw.log")
    if sha(raw) != progress["raw_sha256"] or sha(binary) != progress["binary_sha256"] or sha(inventory_raw) != progress["native_inventory_sha256"]:
        raise ValueError("Progress source/binary/raw chain mismatch")
    if Path(progress["run"]["command"][0]).name != target or progress["run"]["timed_out"]:
        raise ValueError("Wrong or timed-out executed progress target")
    rows = records(raw, 72)
    if sum(len(row[0]["checks"]) for row in rows.values()) != 504:
        raise ValueError("Progress scientific population changed")
    adverse = Counter(k for row in rows.values() for k, passed in row[0]["checks"].items() if not passed)
    if sum(adverse.values()) != progress["failures"] or adverse != {"unmodified_5mm_exploratory_depth": 9, "noncontact_has_no_reaction": 9}:
        raise ValueError("Progress adverse classification mismatch")
    motion = ["continued_common_motion_after_contact", "final_quarter_common_motion_within_original5mm_bound"]
    if not all(row[0]["checks"][name] for row in rows.values() for name in motion):
        raise ValueError("A motion-progress check failed")
    if max(row[0]["longest_exact_pair_pose_stall_ticks"] for row in rows.values()) != 0:
        raise ValueError("A selected baseline exact-pose stall is present")
    depth_scopes = {}
    for label, subset in [("overall", list(rows.values())),
                          ("masked", [r for r in rows.values() if r[0]["masked"]]),
                          ("collision_enabled", [r for r in rows.values() if not r[0]["masked"]])]:
        maximum = max(r[0]["peak_depth_m"] for r in subset)
        depth_scopes[label] = {"maximum_depth_m": maximum,
            "case_names": [r[0]["case"] for r in subset if r[0]["peak_depth_m"] == maximum],
            "depth_check_failures": sum(not r[0]["checks"]["unmodified_5mm_exploratory_depth"] for r in subset)}
    a_only_equal = None
    if args.a_only_artifact:
        a_only = authenticated(args.a_only_artifact, "41c9221b7256271970b1f7b98c5126bfbdb8c0bc1277c8c3aba9228d10b86a81")
        a_only_equal = a_only.read("progress/raw.log") == raw
    for row, _ in rows.values():
        for before, after in zip(row["trajectory"], row["trajectory"][1:]):
            if all(a["position"] == b["position"] and a["rotation"] == b["rotation"] for a, b in zip(before["bodies"], after["bodies"])):
                raise ValueError("Raw baseline poses contradict zero stall report")
    case = "progress1_capsule_near_parallel_z001_1mps_240hz"
    selected_case = rows[case][0]
    masses = [p["mass"] for p in selected_case["profiles"]]
    def com(sample):
        return [sum(m * body["position"][axis] for m, body in zip(masses, sample["bodies"])) / sum(masses) for axis in range(3)]
    trajectory = selected_case["trajectory"]
    c0, c180, c240 = [com(next(s for s in trajectory if s["tick"] == tick)) for tick in [0, 180, 240]]
    measured = {"whole_second_y_motion_m": c240[1] - c0[1], "final_quarter_y_motion_m": c240[1] - c180[1]}
    if abs(measured["whole_second_y_motion_m"] - selected_case["whole_second_actual_com_motion_m"]) > 1e-12 or abs(measured["final_quarter_y_motion_m"] - selected_case["final_quarter_actual_com_motion_m"]) > 1e-12:
        raise ValueError("Independent selected COM travel differs from report")
    query = json.loads(current.read("query-contract-compatibility.json"))
    query_source = current.read("build/query.rs")
    if query_source != current.read("build/native_continuation_contract_005.rs") or sha(query_source) != QUERY_SHA:
        raise ValueError("Immutable query instrument changed")
    query_log = current.read("build/query-build.log")
    if sha(query_log) != query["compile_log_sha256"] or query["compile"]["returncode"] != 101 or query["compile"]["timed_out"]:
        raise ValueError("Query compile evidence mismatch")
    query_command = query["compile"]["command"]
    if query_command[query_command.index("--bin") + 1] != expected_bins[1]["name"]:
        raise ValueError("Query compatibility attempt used the wrong explicit target")
    errors = Counter(re.findall(r"error\[(E\d+)\]", query_log.decode()))
    if errors != {"E0599": 3, "E0282": 2} or not all(name.encode() in query_log for name in query["missing_selected_native_apis"]):
        raise ValueError("Query compile failed outside the recorded API/type fallout")
    if query["actual_checks_executed"] != 0 or query["actual_scenarios_executed"] != 0 or query["physical_failure_count"] is not None:
        raise ValueError("Incompatible instrument was classified as physical execution")
    result = {"status": "D063_INDEPENDENT_SELECTED_BASELINE_DIAGNOSTIC_AUDIT_COMPLETE",
        "review_tool_sha256": sha(Path(__file__).read_bytes()), "source": report["source"],
        "artifact_id": 16571687924, "outer_sha256": D063_SHA, "original_D047_artifact_sha256": D047_SHA,
        "native_source_archive_sha256": sha(archive_bytes), "verified_archived_source_files": 1137,
        "verified_actual_native_files": 1039, "verified_retained_wrapper_libraries": 4,
        "native_source_mutations": 0, "wrapper_compilation": False,
        "exact_lock_and_resolved_feature_union": True, "manifest_only_path_relocation_and_two_unique_targets": True,
        "progress_instrument_sha256": PROGRESS_SHA, "actual_progress_binary_sha256": sha(binary),
        "progress_raw_sha256": sha(raw), "progress": {"cases": 72, "checks": 504, "passed": 486, "failed": 18,
            "failure_classes": dict(adverse), "motion_checks_passed": 144, "motion_checks_required": 144,
            "maximum_exact_pose_stall_ticks": 0, "incoming_control_failures": progress["incoming_control_failures"]},
        "depth_scope": depth_scopes,
        "masked_depth_interpretation": "Intentional collision-mask-disabled pass-through geometry; overall2m is real overlap, not a sentinel or masked depth-check failure.",
        "complete72_raw_equal_A_only_artifact16567138716": a_only_equal,
        "selected_capsule": {"case": case, **measured, "reported_Hpeak": selected_case["peak_angular_momentum_error"],
            "nominal_time_only": True, "all7checks_pass": all(selected_case["checks"].values())},
        "query216": {"instrument_sha256": QUERY_SHA, "compile_exit": 101, "actual_error_codes": dict(errors),
            "scientific_checks_executed": 0, "physical_failure_count": None, "API_adapter_applied": False},
        "scope": "A source-bound additional native baseline diagnostic only. No replay or replacement of original120/1910/3737; no global physics acceptance.",
        "retained_raw_evidence": "Original artifact16571687924; collision durable raw bundle6f1cc7af; corrected receipt ee58a5c1323e5b2919a6663090be1521dfcf683d. This peer publication does not duplicate them."}
    (args.output / "director-review.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"source_files": source_count, "progress": result["progress"], "selected_capsule": result["selected_capsule"], "query216": result["query216"]}))


if __name__ == "__main__":
    main()
