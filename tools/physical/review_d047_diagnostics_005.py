"""Read-only authentication and comparisons for D063; never executes a native probe."""
from pathlib import Path
import argparse
from collections import Counter
import hashlib
import io
import json
import re
import zipfile

from native_collision_campaign_005 import write_json
from native_momentum_probe import metadata, resolved_features

SOURCE = "dbf87575a4bbe18a1dbacfd55751e16096fca32a"
PROGRESS = "0fad0c8663e473a5f00bfcc49892d70e33721f36118735567cfdb2b2aaf6402f"
QUERY = "a2e3273aed8cea0ee4f0f2ca2b5ebaaeb8f01b9f41217dd08e0f324526e5263c"
PREVIOUS = [
    ("rejected-v3", 16561154606, "9a55883f04871806893e3cc012dae06a5fc60c6101a8cde1abe5a0703cac38fa"),
    ("A-only", 16567138716, "41c9221b7256271970b1f7b98c5126bfbdb8c0bc1277c8c3aba9228d10b86a81"),
    ("rejected-v3+A", 16568186899, "611384cc8dbcdb5cb72183e2f5513f77ac3442f28787005a057ae6d61132c0a3"),
    ("B", 16567994382, "3d5e700d3252e545d8fb37d98f773c8c603d57d610deccfcd91064310c203361"),
    ("A+B", 16568890723, "351a13bbc5d1752df681ce1ff6f36d3f4651fd6973404f5b625852266f719394"),
    ("B+C", 16570937029, "e4bb265feb033dfb888fe25c786818baa24fe1d4d7646089f24e6c989936be8c"),
    ("A+B+C", 16571685145, "87af2aff91b609bc22e49a64ff187c29305aac0d3ff72dd731c5e35ebdc9f3cb"),
]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifacts", type=Path, required=True)
    parser.add_argument("--d047", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    path = args.artifacts / "16571687924.zip"
    assert path.stat().st_size == 9607244
    assert digest(path.read_bytes()) == "c93ce6609be19a57f3449659b6f2d466e93fdc0b0b580d0d029643a7864ee0f1"
    assert digest(args.d047.read_bytes()) == "8c6340be127502c8bae883518b70fe3f06966c04cdeec1ce51c95b32e87b2bf2"
    args.output.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(path) as z, zipfile.ZipFile(args.d047) as selected:
        report = json.loads(z.read("diagnostic-backfill.json"))
        assert report["source"]["commit"] == SOURCE and not report["source"]["dirty"]
        assert report["status"] == "COMPLETE_DIAGNOSTIC_BACKFILL_FOR_REVIEW"
        assert report["native_source_mutations"] == report["wrapper_builds"] == report["historical_cohorts_executed"] == 0
        assert report["native_sources_identical_before_after_build_and_run"]
        assert z.read("native-source-work.zip") == selected.read("native-source-work.zip")
        assert digest(z.read("native-source-work.zip")) == "f2ff4926a3912a974c70dfef5a614800c2ab6f2fe8cc62358f04a04de5101d2b"
        assert z.read("selected-original-operational-build.json") == selected.read("advanced/operational/operational-build.json")
        binding = json.loads(z.read("upstream-native-binding.json"))
        inventory = json.loads(z.read("build/native-source-inventory.json"))
        assert sum(map(len, inventory.values())) == 1039
        assert all(inventory[k] == binding["source_inventory"][k] for k in inventory)
        verified = 0
        with zipfile.ZipFile(io.BytesIO(z.read("native-source-work.zip"))) as source:
            for name, rows in binding["source_inventory"].items():
                prefix = "wrapper/" if name == "godot-rapier-wrapper" else "sources/" + name + "/"
                for row in rows:
                    data = source.read(prefix + row["path"])
                    assert len(data) == row["bytes"] and digest(data) == row["sha256"]
                    verified += 1
            ccd_source = source.read("sources/rapier3d/src/dynamics/ccd/ccd_solver.rs")
            assert all(api.encode() not in ccd_source for api in report["query216"]["missing_selected_native_apis"])
        build = json.loads(z.read("build/operational-build.json"))
        selected_build = json.loads(z.read("selected-original-operational-build.json"))
        assert digest(z.read("build/operational-build.json")) == report["build_receipt_sha256"]
        assert digest(z.read("build/native-source-inventory.json")) == report["native_inventory_sha256"]
        assert build["source_verified_before_and_after"] and build["native_files"] == 1039
        assert resolved_features(metadata(z.read("build/metadata.log").decode())) == build["wrapper_3d_feature_union"] == selected_build["wrapper_3d_feature_union"]
        assert digest(z.read("build/Cargo.lock")) == build["lock_sha256"]
        assert z.read("build/Cargo.lock") == selected.read("advanced/operational/probe-Cargo.lock")
        assert digest(z.read("build/additional-progress-probe.rs")) == PROGRESS
        assert digest(z.read("build/combined.rs")) == build["instruments"]["combined_sha256"]
        assert z.read("build/combined.rs").startswith(z.read("build/native_momentum_probe.rs"))
        assert digest(z.read("build/native_momentum_probe.rs")) == "d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8"
        assert digest(z.read("build/native_collision_operational_005.rs")) == "a1396935a733c0acf9af47bb3508af7e5ed1e8e78358d949e73eb2208d11f29d"
        binary = build["binary"]
        assert binary["path"] == "entropy-d047-progress005-native"
        assert len(z.read("build/" + binary["path"])) == binary["bytes"]
        assert digest(z.read("build/" + binary["path"])) == binary["sha256"]
        assert build["build"]["command"][build["build"]["command"].index("--bin") + 1] == binary["path"]
        progress = json.loads(z.read("progress/observations.json"))
        raw = z.read("progress/raw.log")
        assert digest(raw) == progress["raw_sha256"] == report["progress504"]["raw_sha256"]
        assert progress["binary_sha256"] == binary["sha256"]
        assert Path(progress["run"]["command"][0]).name == binary["path"]
        prefix = "ES_NATIVE_OPERATIONAL005 "
        records = [json.loads(line[len(prefix):]) for line in raw.decode().splitlines() if line.startswith(prefix)]
        assert len(records) == len({row["case"] for row in records}) == 72
        assert all(len(row["checks"]) == 7 and len(row["trajectory"]) == row["physics_hz"] + 1 for row in records)
        failure_types = Counter(key for row in records for key, passed in row["checks"].items() if not passed)
        assert sum(failure_types.values()) == progress["failures"] == 18
        assert progress["checks"] == 504 and progress["incoming_control_failures"] == 0
        baseline = {row["case"]: row for row in progress["scenarios"]}
        motion_keys = ("continued_common_motion_after_contact", "final_quarter_common_motion_within_original5mm_bound")
        motion_passed = sum(row["checks"][key] for row in baseline.values() for key in motion_keys)
        assert motion_passed == 144
        query = report["query216"]
        assert query["actual_scenarios_executed"] == query["actual_checks_executed"] == 0
        assert query["physical_failure_count"] is None and query["compile"]["returncode"] == 101
        assert z.read("build/query.rs") == z.read("build/native_continuation_contract_005.rs")
        assert digest(z.read("build/query.rs")) == QUERY
        query_log = z.read("build/query-build.log")
        assert digest(query_log) == query["compile_log_sha256"]
        errors = re.findall(r"error\[([A-Z][0-9]+)\]", query_log.decode())
        # The two E0282 diagnostics refer to future/prefix values whose return
        # types cannot be inferred after the preceding absent-API errors.
        assert errors == ["E0599", "E0599", "E0599", "E0282", "E0282"]
        assert all(api.encode() in query_log for api in query["missing_selected_native_apis"])
        assert not any(Path(name).name == "entropy-d047-query216005-native" for name in z.namelist())
        selected_case = baseline["progress1_capsule_near_parallel_z001_1mps_240hz"]
        comparisons = []
        for label, identity, expected_sha in PREVIOUS:
            previous_path = args.artifacts / (str(identity) + ".zip")
            assert digest(previous_path.read_bytes()) == expected_sha
            with zipfile.ZipFile(previous_path) as previous:
                previous_build = json.loads(previous.read("operational/operational-build.json"))
                assert previous_build["instruments"]["additional_progress_probe_sha256"] == PROGRESS
                observation = json.loads(previous.read("progress/observations.json"))
                after = {row["case"]: row for row in observation["scenarios"]}
                assert after.keys() == baseline.keys()
                new, closed = [], []
                for case, before in baseline.items():
                    assert after[case]["checks"].keys() == before["checks"].keys()
                    for check, passed in after[case]["checks"].items():
                        if not passed and before["checks"][check]:
                            new.append(dict(case=case, check=check))
                        if passed and not before["checks"][check]:
                            closed.append(dict(case=case, check=check))
                row = dict(variant=label, artifact=identity, artifact_sha256=expected_sha,
                    reference="Selected D047 actual source, additional72/504 only",
                    failures_before=18, failures_after=observation["failures"],
                    new_failed_checks=new, closed_checks=closed,
                    new_failure_types=dict(Counter(r["check"] for r in new)),
                    maximum_stalled_ticks=max(r["longest_exact_pair_pose_stall_ticks"] for r in after.values()),
                    complete_raw_identical=raw == previous.read("progress/raw.log"))
                file_name = label + "-progress-comparison.json"
                write_json(args.output / file_name, row)
                comparisons.append({k: v for k, v in row.items() if k not in ("new_failed_checks", "closed_checks")})
                comparisons[-1].update(new_failed_checks=len(new), closed_checks=len(closed), receipt=file_name)
        for name in ("diagnostic-backfill.json", "query-contract-compatibility.json", "build/operational-build.json", "build/query-build.log"):
            (args.output / Path(name).name).write_bytes(z.read(name))
        receipt = dict(schema_version=1, status="COMPLETE_D063_ADVERSE_BASELINE_AND_API_BOUNDARY_RETAINED",
            source=SOURCE, run=48881497307, artifact=16571687924, artifact_bytes=9607244,
            artifact_sha256=digest(path.read_bytes()), selected_native_source=report["upstream_source"],
            native_files_verified=1039, all_archived_source_files_verified=verified,
            native_inventory_sha256=report["native_inventory_sha256"],
            exact_selected_lock_and_feature_union=True, native_source_edits=0, wrapper_builds=0,
            progress_binary=binary, immutable_progress_sha256=PROGRESS,
            progress=dict(test_name=progress["test_name"], cases=72, checks=504, failures=18,
                failure_types=dict(failure_types), added_motion_checks_passed=motion_passed,
                maximum_stalled_ticks=max(r["longest_exact_pair_pose_stall_ticks"] for r in baseline.values()),
                incoming_control_failures=0, raw_sha256=progress["raw_sha256"],
                maximum_depth_m=max(r["peak_depth_m"] for r in baseline.values()),
                depth_scope=dict(overall_maximum_includes_masked_controls=True,
                    maximum_masked_control_geometric_overlap_m=max(r["peak_depth_m"] for r in baseline.values() if r["masked"]),
                    maximum_masked_control_native_query_overlap_m=max(r["peak_native_depth_m"] for r in baseline.values() if r["masked"]),
                    maximum_collision_enabled_depth_m=max(r["peak_depth_m"] for r in baseline.values() if not r["masked"]),
                    maximum_collision_enabled_native_query_depth_m=max(r["peak_native_depth_m"] for r in baseline.values() if not r["masked"]),
                    overall_maximum_cases=[r["case"] for r in baseline.values() if r["peak_depth_m"] == max(s["peak_depth_m"] for s in baseline.values())],
                    collision_enabled_maximum_case=max((r for r in baseline.values() if not r["masked"]), key=lambda r:r["peak_depth_m"])["case"],
                    interpretation="The2m maximum is actual geometric overlap in nine collision-masked Wren pass-through controls: f64 oriented-box SAT and direct native signed-contact query agree. It is not a sentinel or active solver-contact depth. The immutable original check explicitly exempts masked controls from the5mm collision-response bound.236.613mm is the maximum collision-enabled depth, not the overall maximum."),
                maximum_measured_angular_momentum_error=max(r["peak_angular_momentum_error"] for r in baseline.values()),
                adverse_cases=[dict(case=row["case"], failed_checks=[key for key, passed in row["checks"].items() if not passed],
                                    peak_depth_m=row["peak_depth_m"], peak_H=row["peak_angular_momentum_error"],
                                    final_quarter_com_motion_m=row["final_quarter_actual_com_motion_m"])
                               for row in baseline.values() if not all(row["checks"].values())],
                selected_capsule={key: selected_case[key] for key in ("case", "reaction_steps", "longest_exact_pair_pose_stall_ticks", "final_quarter_actual_com_motion_m", "whole_second_actual_com_motion_m", "peak_depth_m", "peak_angular_momentum_error", "checks")}),
            query_contract=dict(status=query["status"], declared_cases=54, declared_checks=216,
                actual_cases_executed=0, actual_checks_executed=0, physical_failure_count=None,
                immutable_instrument_sha256=QUERY, actual_compile_exit=101, error_codes=errors,
                missing_apis=query["missing_selected_native_apis"], compile_log_sha256=query["compile_log_sha256"]),
            comparisons=comparisons,
            recommendation="Retain D055 only within its existing scoped qualification, subject to parent review of this additional adversity. D047 is adverse18/504, with all144 motion checks passing. Existing successor rejections stand. No global physical acceptance.",
            limits=["The collision-enabled maximum236.613mm boosted-Wren depth, nine near-miss reactions and overall2m masked-control geometric overlap are all retained; zero stalls does not establish collision correctness",
                    "D047 cannot execute the immutable216 instrument because rejected-continuation APIs are absent. No API adapter, native transplant,216 physical failure count or216 pass is claimed",
                    "Only504 executed; original120/990, actual Godot3737/1910 and portable wrapper contents were not rerun or modified",
                    "The additional measured H values are diagnostic records, not a replacement for the original synchronized momentum oracle"])
        write_json(args.output / "director-receipt.json", receipt)
    print("Authenticated D063: native1039 unchanged; progress18/504, zero stalls; query216 incompatible, zero executed")


if __name__ == "__main__":
    main()
