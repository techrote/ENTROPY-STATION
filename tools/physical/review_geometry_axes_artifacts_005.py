"""Independent read-only C source/original120/selected-progress artifact audit."""
from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import zipfile

from native_momentum_binding_005 import canonical_rows, source_rows
from review_composed_momentum_artifacts_005 import review
from review_ccd_empty_cache_artifacts_005 import records


INPUT_SWEEP = "8420fb525bac7460d8aec6b02bb861a2c2632b6abf226a33980c5fdd453afe3e"
OUTPUT_SWEEP = "92eaa8a8a38b09ae7c5e193d6258250a2920a31b264229a2d1d56433eaaa021b"
SELECTED = {
    "progress/raw.log": (72, ["progress1_capsule_near_parallel_z001_1mps_240hz"]),
    "operational/raw.log": (198, ["wren_yaw_tight_nearmiss_60hz", "wren_yaw15_60hz", "wren_yaw45_240hz"]),
    "additional/frame/raw.log": (192, ["frame2_wren_yaw15_240hz"]),
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def dump(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n")


def authenticated(path, expected):
    data = path.read_bytes()
    if sha(data) != expected:
        raise ValueError("Outer artifact digest mismatch")
    archive = zipfile.ZipFile(io.BytesIO(data))
    if len(archive.namelist()) != len(set(archive.namelist())):
        raise ValueError("Duplicate artifact member")
    return archive


def source_work(archive, work):
    report = json.loads(archive.read("bound-replay.json"))
    receipt = report["actual_derived_source_archive"]
    payload = archive.read(receipt["path"])
    if sha(payload) != receipt["sha256"]:
        raise ValueError("Control native source archive digest mismatch")
    inventory = json.loads(archive.read("operational/native-source-inventory.json"))
    with zipfile.ZipFile(io.BytesIO(payload)) as sources:
        if len(sources.namelist()) != len(set(sources.namelist())):
            raise ValueError("Duplicate native source member")
        for name in sources.namelist():
            path = PurePosixPath(name)
            if path.is_absolute() or ".." in path.parts:
                raise ValueError("Unsafe source member")
            if not name.startswith("sources/") or name.endswith("/"):
                continue
            destination = work / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(sources.read(name))
    for crate, expected in inventory.items():
        if source_rows(work / "sources" / crate) != canonical_rows(expected):
            raise ValueError("Control exact-source inventory mismatch")
    sweep = work / "sources/rapier3d/src/dynamics/ccd/sweeps.rs"
    if sha(sweep.read_bytes()) != INPUT_SWEEP:
        raise ValueError("Control is not exact B/AB predecessor")
    return work


def summary(row):
    trajectory = row["trajectory"]
    stalled = []
    for a, b in zip(trajectory, trajectory[1:]):
        if all(x["position"] == y["position"] and x["rotation"] == y["rotation"]
               for x, y in zip(a["bodies"], b["bodies"])):
            if any(any(v != 0 for v in body["velocity"] + body["omega"]) for body in b["bodies"]):
                stalled.append(b["tick"])
    first = next((s for s in trajectory if s["tick"] == stalled[0]), None) if stalled else None
    keys = ["checks", "peak_depth_m", "peak_native_depth_m", "peak_angular_momentum_error",
            "first_reaction_tick", "reaction_steps", "max_linear_velocity_change_m_s",
            "longest_exact_pair_pose_stall_ticks", "final_quarter_actual_com_motion_m",
            "final_quarter_expected_com_motion_m", "whole_second_actual_com_motion_m"]
    result = {k: row[k] for k in keys if k in row}
    result.update(peak_linear_momentum_error=max(s["linear_momentum_error"] for s in trajectory),
                  nonzero_velocity_exact_pose_stalled_ticks=stalled,
                  time_scope="elapsed_s is nominal tick/hz, not internal CCD allocated/clamped dt")
    if first:
        result["first_stalled_state"] = {k: first[k] for k in
            ["tick", "signed_gap_m", "native_contact_distance_m", "bodies", "contact",
             "linear_momentum_error", "angular_momentum_error"]}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--label", required=True)
    parser.add_argument("--control", type=Path, required=True)
    parser.add_argument("--control-sha256", required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--candidate-sha256", required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.work.mkdir(parents=True, exist_ok=True)
    args.output.mkdir(parents=True, exist_ok=True)
    control = authenticated(args.control, args.control_sha256)
    candidate = authenticated(args.candidate, args.candidate_sha256)
    base = source_work(control, args.work / "control-source")
    scientific, momentum, _ = review(args.label, args.candidate, args.candidate_sha256,
                                     base, args.work, args.output)
    changes = scientific["native_source_changes_from_base"]
    if len(changes) != 1 or changes[0]["crate"] != "rapier3d" or changes[0]["path"] != "src/dynamics/ccd/sweeps.rs":
        raise ValueError("C changes more than its one reviewed native source file")
    if changes[0]["before"]["sha256"] != INPUT_SWEEP or changes[0]["after"]["sha256"] != OUTPUT_SWEEP:
        raise ValueError("C exact source bytes do not match independent application")
    compared = []
    for path, (count, names) in SELECTED.items():
        before, after = records(control.read(path), count), records(candidate.read(path), count)
        if before.keys() != after.keys():
            raise ValueError("Original selected population changed")
        for name in names:
            a, ah = before[name]
            b, bh = after[name]
            if a["checks"].keys() != b["checks"].keys() or len(a["trajectory"]) != len(b["trajectory"]):
                raise ValueError("Original selected case instrumentation changed")
            compared.append({"case": name, "population": path, "complete_record_equal": ah == bh,
                "before_record_sha256": ah, "after_record_sha256": bh,
                "new_failed_checks": [k for k in a["checks"] if a["checks"][k] and not b["checks"][k]],
                "closed_checks": [k for k in a["checks"] if not a["checks"][k] and b["checks"][k]],
                "before": summary(a), "after": summary(b)})
            for label, row in [("before", a), ("after", b)]:
                (args.output / f"{name}.{label}.json.gz").write_bytes(
                    gzip.compress(json.dumps(row, separators=(",", ":")).encode(), mtime=0))
    build = json.loads(candidate.read("operational/operational-build.json"))
    progress = json.loads(candidate.read("progress/observations.json"))
    binary = candidate.read("operational/" + build["binary"]["path"])
    if sha(binary) != progress["binary_sha256"] or sha(binary) != build["binary"]["sha256"]:
        raise ValueError("Progress executable does not match completed native build")
    if progress["native_inventory_sha256"] != scientific["actual_source_inventory_sha256"]:
        raise ValueError("Progress source inventory mismatch")
    if sha(candidate.read("progress/raw.log")) != progress["raw_sha256"]:
        raise ValueError("Progress raw output mismatch")
    progress_rows = records(candidate.read("progress/raw.log"), 72)
    if sum(len(row[0]["checks"]) for row in progress_rows.values()) != 504:
        raise ValueError("Progress raw check population changed")
    if sum(not passed for row in progress_rows.values() for passed in row[0]["checks"].values()) != progress["failures"]:
        raise ValueError("Progress raw failure count differs from report")
    maximum_pose_stall = max(row[0]["longest_exact_pair_pose_stall_ticks"] for row in progress_rows.values())
    if candidate.read("operational/additional-progress-probe.rs") != control.read("operational/additional-progress-probe.rs"):
        raise ValueError("Progress instrument changed")
    contract_build_raw = candidate.read("query-contract/build.json")
    contract_build = json.loads(contract_build_raw)
    contract_raw = candidate.read("query-contract/raw.log")
    contract = json.loads(candidate.read("query-contract/observations.json"))
    target = "entropy-continuation-contract005-native"
    if contract_build["explicit_cargo_target"] != target:
        raise ValueError("Query contract has no distinct explicit target")
    command = contract_build["build"]["command"]
    if command[command.index("--bin") + 1] != target:
        raise ValueError("Query contract target was not explicitly built")
    if sha(candidate.read("query-contract/" + contract_build["binary"]["path"])) != contract_build["binary"]["sha256"]:
        raise ValueError("Query contract actual executable digest mismatch")
    if contract_build["native_inventory_sha256"] != scientific["actual_source_inventory_sha256"]:
        raise ValueError("Query contract source inventory mismatch")
    if sha(contract_build_raw) != contract["build_receipt_sha256"] or sha(contract_raw) != contract["raw_sha256"]:
        raise ValueError("Query contract receipt chain mismatch")
    contract_probe = candidate.read("query-contract/native_continuation_contract_005.rs")
    if contract_probe != control.read("query-contract/native_continuation_contract_005.rs") or sha(contract_probe) != contract_build["instrument_sha256"]:
        raise ValueError("Query contract instrument changed")
    tagged = [json.loads(line.split(" ", 1)[1]) for line in contract_raw.decode().splitlines()
              if line.startswith("ES_NATIVE_CONTINUATION_CONTRACT005 ")]
    if len(tagged) != 1 or len(tagged[0]["rows"]) != 54 or tagged[0]["checks"] != 216:
        raise ValueError("Query contract tag/population mismatch")
    if tagged[0]["failures"] != contract["failures"]:
        raise ValueError("Query contract raw count mismatch")
    if sum(len(row["checks"]) for row in tagged[0]["rows"]) != 216 or sum(
            not passed for row in tagged[0]["rows"] for passed in row["checks"].values()) != contract["failures"]:
        raise ValueError("Query contract checks disagree with reported population/outcome")
    old_momentum = [json.loads(line.split(" ", 1)[1]) for line in control.read("original120/raw.log").decode().splitlines()
                    if line.startswith("ES_NATIVE_MOMENTUM ")]
    momentum_comparison = [{"case": a["case"], "entire_record_equal": a == b,
        "physical_H_before": a["final_physical_angular_error_kg_m2_s"],
        "physical_H_after": b["final_physical_angular_error_kg_m2_s"]} for a, b in zip(old_momentum, momentum)]
    if len(old_momentum) != 20 or any(a["case"] != b["case"] for a, b in zip(old_momentum, momentum)):
        raise ValueError("Original120 matched case order changed")
    report = json.loads(candidate.read("bound-replay.json"))
    for path in ["original120/raw.log", "progress/observations.json", "query-contract/build.json",
                 "query-contract/observations.json", "query-contract/raw.log"]:
        (args.output / (path.replace("/", "__") + ".gz")).write_bytes(gzip.compress(candidate.read(path), mtime=0))
    result = {"status": "INDEPENDENT_C_SOURCE_ORACLE_AND_SELECTED_PHYSICAL_REVIEW",
        "review_tool_sha256": sha(Path(__file__).read_bytes()), "artifact": scientific,
        "control_artifact_sha256": args.control_sha256,
        "exact_one_file_C_delta_verified": True,
        "original120_comparison": momentum_comparison, "selected_physical_comparisons": compared,
        "actual_progress_executable_sha256": sha(binary), "progress_counts": {k: progress[k] for k in
            ["checks", "scenario_count", "failures", "status", "incoming_control_failures"]},
        "maximum_exact_pose_stall_ticks": maximum_pose_stall,
        "query_contract": {"unique_explicit_target": target, "actual_binary_sha256": contract_build["binary"]["sha256"],
            "scenarios": 54, "checks": 216, "failures": contract["failures"]},
        "geometry_work": report["geometry_axis_observations"],
        "endpoint_behavior": "Endpoint Impact(1) returns before interval proof; only safe-prefix direction discovery can improve that path.",
        "actual_application_qualified": False, "physical_selection": False}
    dump(args.output / "geometry-axis-native-review.json", result)
    print(json.dumps({"label": args.label, "source_files": scientific["verified_native_source_files"],
        "positive_checks": scientific["positive_passed_checks"], "gyro_expected_failures": scientific["negative_control_expected_failed_checks"],
        "progress_failed_checks": progress["failures"], "query_failed_checks": contract["failures"],
        "selected_cases": len(compared)}))


if __name__ == "__main__":
    main()
