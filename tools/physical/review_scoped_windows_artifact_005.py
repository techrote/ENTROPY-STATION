#!/usr/bin/env python3
"""Independently audit existing D047 Windows evidence; never build or run physics."""
from __future__ import annotations

import argparse
from collections import Counter
import gzip
import hashlib
import json
from pathlib import Path, PureWindowsPath
import tomllib
import zipfile

from native_momentum_binding_005 import authenticate_binding
from native_momentum_probe import EXPECTED_CASES, PROBE_SOURCE_SHA256

HEAD = "66acdfbf22240e1f3ab88556cea5fd73db5d6397"
PHYSICAL = "acad51dde37f5440f823df06dad2811389b353e2"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def file_digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def archive(path, metadata):
    meta = json.loads(metadata.read_text())
    require(path.stat().st_size == meta["size_in_bytes"], "Artifact byte count differs")
    require(file_digest(path) == meta["digest"].removeprefix("sha256:"), "Artifact digest differs")
    z = zipfile.ZipFile(path)
    require(len(z.namelist()) == len(set(z.namelist())), "Duplicate ZIP paths")
    return z, meta


def json_file(z, name):
    return json.loads(z.read(name))


def original_marker(data, suite):
    values = [json.loads(line.split(" ", 1)[1]) for line in data.decode(errors="replace").splitlines()
              if line.startswith("ES_PHYSICAL_RESULT ")]
    values = [value for value in values if value.get("suite") == suite]
    require(len(values) == 1, "Missing or duplicated actual application marker: " + suite)
    return values[0]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for key in ("artifact", "metadata", "baseline-artifact", "baseline-metadata", "extracted", "source-work", "feature-audit", "expected-inventory", "output"):
        p.add_argument("--" + key, type=Path, required=True)
    p.add_argument("--collision-peer-review", type=Path)
    a = p.parse_args()
    a.output.mkdir(parents=True, exist_ok=True)
    z, meta = archive(a.artifact, a.metadata)
    old, old_meta = archive(a.baseline_artifact, a.baseline_metadata)
    require(meta["workflow_run"]["id"] == 48858806038 and meta["workflow_run"]["head_sha"] == HEAD, "Wrong D047 run/source")
    require(old_meta["id"] == 16552944136, "Wrong D021 baseline")
    manifest_bytes = z.read("native/native-candidate.json")
    manifest = json.loads(manifest_bytes)
    require((a.extracted / "native/native-candidate.json").read_bytes() == manifest_bytes, "Extracted manifest changed")
    binding = authenticate_binding(a.extracted / "native/native-candidate.json", a.source_work)
    expected = json.loads(a.expected_inventory.read_text())["scoped-spin"]
    actual = {crate: {row["path"]: row["sha256"] for row in binding["inventory"][crate]} for crate in expected}
    require(actual == expected, "Actual compiled source differs from all1039 frozen file identities")
    build = binding["build"]
    require(build["source"]["commit"] == HEAD and not build["source"]["dirty"], "Native build source is not clean/frozen")
    for key in ("empty_contact_recycle", "capsule_support_3d", "capsule_empty_scope", "ccd_spin_transport_3d", "native_scheduling_changed"):
        require(build[key] is True, "Missing selected native input: " + key)
    require(build["momentum_mode"] == "state-joints-v2" and build["mode"] == "capsule-bvh", "Wrong native state/collision mode")
    require(not build["relative_rotation_3d"] and not build["gap_continuation_3d"], "Unselected physical source enabled")
    source_receipt = json_file(z, "native-source-work.json")
    require(source_receipt["physical_source_equal_to"] == PHYSICAL and source_receipt["source_commit"] == HEAD, "Wrong physical source witness")
    require(digest(z.read("native-source-work.zip")) == source_receipt["archive_sha256"], "Source archive identity mismatch")
    for row in manifest["files"]:
        payload = z.read("native/" + row["path"])
        require(digest(payload) == row["sha256"] and len(payload) == row["bytes"], "Archived wrapper library identity mismatch")

    feature = json.loads(a.feature_audit.read_text())
    require(feature["status"] == "RESOLVED_FEATURE_UNION_MATCH" and feature["original_inputs_reauthenticated_after_audit"], "Independent feature audit incomplete")
    ci_feature = json_file(z, "feature-audit/native-wrapper-feature-audit.json")
    require(ci_feature["status"] == "RESOLVED_FEATURE_UNION_MATCH", "CI feature audit incomplete")
    for key in ("manifest_sha256", "build_receipt_sha256", "source_inventory_sha256"):
        require(feature["binding"][key] == binding["receipt"][key] == ci_feature["binding"][key], "Feature audit bound to other candidate")
    require(feature["actual_wrapper_feature_union"] == ci_feature["actual_wrapper_feature_union"], "CI and independent feature resolution differ")

    app = json_file(z, "application/momentum-runtime.json")
    baseline_app = json_file(old, "application/momentum-runtime.json")
    core_bytes = z.read("application/core/qualification.json")
    core = json.loads(core_bytes)
    baseline_core = json_file(old, "application/core/qualification.json")
    manifest_sha = digest(manifest_bytes)
    require(app["native_candidate_sha256"] == manifest_sha == app["native_candidate"]["manifest_sha256"], "Application candidate binding differs")
    require(app["core"]["sha256"] == digest(core_bytes), "Core report digest differs")
    require(app["source"]["commit"] == HEAD and not app["source"]["dirty"], "Application source differs")
    require(app["original_fixture_hashes"] == baseline_app["original_fixture_hashes"], "Original support fixtures changed")
    require(app["original148_contact_free_angular_bound_kg_m2_s"] == 0.05 and app["original_native_angular_bound_kg_m2_s"] == 0.001, "Original bounds changed")
    for integrity in (app["integrity_before_support"], app["integrity_after_support"], core["stage_integrity"], core["stage_integrity_after_native_identity"]):
        require(integrity["accepted"] and integrity["native_candidate"]["manifest_sha256"] == manifest_sha, "Native application stage was not authenticated")
        got = {(r["dimension"], r["role"], r["sha256"], r["bytes"]) for r in integrity["native_candidate"]["files"]}
        want = {(r["dimension"], r["role"], r["sha256"], r["bytes"]) for r in manifest["files"]}
        require(got == want, "Application stage used other native library bytes")
    identities = core["native_identity"]
    require(len(identities) == 2 and {r["result"]["editor_hint"] for r in identities} == {False, True}, "Missing actual editor/runtime identity")
    for row in identities:
        result = row["result"]
        require(row["pass"] and not row["timed_out"] and result["failures"] == 0, "Native identity probe failed")
        require(result["version_2d"] == result["version_3d"] == manifest["runtime_version"], "Actual runtime version differs")
        if not result["editor_hint"]:
            require(result["backend_2d"] == "RapierPhysicsServer2D" and result["backend_3d"] == "RapierPhysicsServer3D", "Wrong actual runtime backends")
    core_population = [(r["suite"], r["result"]["checks"]) for r in core["suites"]]
    require(core_population == [(r["suite"], r["result"]["checks"]) for r in baseline_core["suites"]] and sum(n for _, n in core_population) == 1633, "Original core population changed")
    for row in core["suites"]:
        raw = z.read("application/core/" + row["log"])
        require(original_marker(raw, row["suite"]) == row["result"], "Core raw/report disagreement")
        require(not row["timed_out"] and not row["script_errors"], "Core execution incomplete")
    original207 = core["collision_probe"]
    original207_raw = z.read("application/core/" + original207["log"])
    original207_result = original_marker(original207_raw, "engine_collision_adverse")
    require(original207_result == original207["result"] and original207_result["checks"] == len(original207_result["cases"]) == 207,
            "Historical207 actual execution missing or altered")
    require(not original207["timed_out"] and original207["returncode"] == (1 if original207_result["failures"] else 0), "Historical207 result/exit disagreement")
    require("res://tests/physical/engine_collision_adverse.gd" in original207["command"], "Historical207 script was substituted")
    source_files_bytes = z.read("application/physical-source-files.json")
    source_files = json.loads(source_files_bytes)
    old_source_files = json_file(old, "application/physical-source-files.json")
    require(digest(source_files_bytes) == core["stage_integrity"]["source_manifest_sha256"], "Application source manifest differs")
    original207_path = "tests/physical/engine_collision_adverse.gd"
    require(source_files[original207_path] == old_source_files[original207_path], "Historical207 fixture changed from D021")
    expected_cases = [("actors_support_momentum", False, 6), ("actors_support_momentum", True, 6),
                      ("actors_support_exchange_experiment", False, 148), ("support_exchange_005", True, 102), ("actors_soak", True, 21)]
    require([(r["suite"], r["reciprocal_support"], r["expected_checks"]) for r in app["cases"]] == expected_cases, "Support population changed")
    supports = []
    for row, baseline in zip(app["cases"], baseline_app["cases"]):
        raw = z.read("application/" + row["log"])
        result = original_marker(raw, row["suite"])
        require(digest(raw) == row["sha256"] and result == row["result"], "Support raw/report disagreement")
        negative = not row["required_zero_failures"]
        require(row["complete"] and not row["timed_out"] and result["checks"] == row["expected_checks"], "Incomplete support population")
        require(row["script_errors"] == (baseline["script_errors"] if negative else []), "Unexpected support script errors")
        require(row["returncode"] == (1 if result["failures"] else 0), "Support result/exit disagreement")
        if negative:
            require(result["failures"] == 3 and result["retained_failures"] == baseline["result"]["retained_failures"], "Original unpaired negative signature changed")
        supports.append({"suite": row["suite"], "reciprocal": row["reciprocal_support"], "checks": result["checks"], "failures": result["failures"], "negative_control": negative})

    oracle_build_bytes = z.read("native-oracle/momentum-build.json")
    oracle_build = json.loads(oracle_build_bytes)
    oracle = json_file(z, "native-oracle/momentum-qualification.json")
    oracle_driver = z.read("native-oracle/native_momentum_005.py")
    require(digest(oracle_driver) == oracle_build["tool_sha256"] == file_digest(Path(__import__("native_momentum_005").__file__)), "Native build/probe driver differs from reviewed pre-execution hash guard")
    require(digest(z.read("native-oracle/native_momentum_probe.rs")) == PROBE_SOURCE_SHA256 == oracle_build["original_probe_sha256"], "Original native probe changed")
    require(digest(oracle_build_bytes) == oracle["build_receipt_sha256"] and oracle["executable_sha256"] == oracle_build["executable_sha256"], "Native executable attestation chain differs")
    require(oracle["run"]["command"] == [oracle_build["executable"]] and not oracle["run"]["timed_out"], "Original native execution differs")
    require(tomllib.loads(z.read("native-oracle/probe-Cargo.toml").decode())["package"]["name"] == "entropy-native-momentum", "Original probe package identity differs")
    require(digest(z.read("native-oracle/probe-Cargo.toml")) == oracle_build["probe_manifest_sha256"] and digest(z.read("native-oracle/probe-Cargo.lock")) == oracle_build["probe_lock_sha256"], "Original probe manifest/lock changed")
    for key in ("manifest_sha256", "build_receipt_sha256", "source_inventory_sha256"):
        require(oracle_build["bound_native_candidate"][key] == binding["receipt"][key], "Original oracle uses another native source")
    raw = z.read("native-oracle/" + oracle["raw_trajectories"]["path"])
    require(digest(raw) == oracle["raw_trajectories"]["sha256"], "Original native raw digest differs")
    rows = [json.loads(line.split(" ", 1)[1]) for line in raw.decode().splitlines() if line.startswith("ES_NATIVE_MOMENTUM ")]
    require(len(rows) == 20 and {r["case"] for r in rows} == EXPECTED_CASES, "Native probe tag/case population changed")
    for row in rows:
        require(len(row["trajectory"]) == row["samples"] and len(row["checks"]) == 6 and row["angular_momentum_limit_kg_m2_s"] == 0.001, "Native samples/checks/bound changed")
    require([{k: v for k, v in r.items() if k != "trajectory"} for r in rows] == oracle["scenarios"], "Original native raw/summary disagreement")
    negative = [r for r in rows if r["case"].endswith("free_rotor_gyro_off")]
    require(len(negative) == 1 and sorted(k for k, v in negative[0]["checks"].items() if not v) == ["final_native_effective_angular_momentum", "final_physical_angular_momentum"], "Gyro-disabled negative signature changed")
    positive_failures = [{"case": r["case"], "check": k} for r in rows if r is not negative[0] for k, v in r["checks"].items() if not v]
    require(oracle["checks"] == 120 and oracle["failed_checks"] == 2 + len(positive_failures), "Native120 reported counts differ")
    native_strict = not positive_failures and all(oracle[k] for k in ("nominal_cases_pass", "gyro_enabled_free_control_pass", "gyro_disabled_negative_control_retained"))
    separate_oracle_identities = []
    if a.collision_peer_review:
        peer = json.loads(a.collision_peer_review.read_text())
        require(peer["artifact"]["sha256"] == meta["digest"].removeprefix("sha256:") and peer["source"]["commit"] == HEAD, "Collision peer audit uses another artifact")
        executables = [peer["operational_executable"]] + [r["executable"] for r in peer["geometry"]]
        names = [Path(r["path"]).name for r in executables]
        require(len(names) == len(set(names)) == 4 and PureWindowsPath(oracle_build["executable"]).name not in names, "Distinct native oracle identities were reused")
        for executable in executables:
            matches = [name for name in z.namelist() if name.startswith("advanced/") and Path(name).name == Path(executable["path"]).name]
            require(len(matches) == 1, "Additional native executable missing or ambiguous")
            data = z.read(matches[0])
            require(digest(data) == executable["sha256"] and len(data) == executable["bytes"], "Additional native executable differs from peer audit")
            separate_oracle_identities.append({"artifact_path": matches[0], "sha256": digest(data), "bytes": len(data)})

    collision = json_file(z, "collision/collision005-qualification.json")
    baseline_collision = json_file(old, "collision/collision005-qualification.json")
    require(collision["native_manifest"]["sha256"] == manifest_sha, "Collision run used another native candidate")
    require(collision["fixture"] == baseline_collision["fixture"] and collision["profiles_requested"] == baseline_collision["profiles_requested"], "Original collision fixture/population changed")
    old_profiles = {r["profile"]["label"]: r for r in baseline_collision["profiles"]}
    all_checks, old_checks, failed, old_failed, changed_physical, total_physical = [], [], [], [], [], 0
    for row in collision["profiles"]:
        label = row["profile"]["label"]
        before = old_profiles[label]
        require(row["profile"] == before["profile"] and row["checks"] == before["checks"], "Collision profile/check count changed")
        require(row["identity_matches_candidate"] and row["configuration_matches"] and not row["unexpected_errors"] and not row["run"]["timed_out"], "Collision execution not authenticated/complete")
        path = "collision/" + label + "/engine-collision-adverse-result.json"
        result, prior = json_file(z, path), json_file(old, path)
        require(original_marker(z.read("collision/" + label + "/" + row["run"]["log"]), result["suite"]) == result, "Collision raw/report disagreement")
        require(len(result["cases"]) == row["checks"] and result["failures"] == row["failures"], "Collision per-check totals differ")
        all_checks.extend((label, c["case"]) for c in result["cases"])
        old_checks.extend((label, c["case"]) for c in prior["cases"])
        failed.extend({"profile": label, **c} for c in result["cases"] if not c["pass"])
        old_failed.extend({"profile": label, **c} for c in prior["cases"] if not c["pass"])
        require(len(row["scenarios"]) == len(before["scenarios"]), "Collision physical scenario count changed")
        for current, previous in zip(row["scenarios"], before["scenarios"]):
            require(current["case"] == previous["case"], "Collision physical scenario identity changed")
            total_physical += 1
            if current != previous:
                changed_physical.append({"profile": label, "case": current["case"], "fields": [k for k in current if current.get(k) != previous.get(k)]})
    require(all_checks == old_checks and len(all_checks) == collision["checks"] == 3737, "Original3737 check identities/order changed")
    require(len(failed) == collision["failures"], "Full3737 failure count differs from original check records")
    current_ids = {(x["profile"], x["case"]) for x in failed}
    prior_ids = {(x["profile"], x["case"]) for x in old_failed}
    baseline_result = json_file(z, "collision/baseline/engine-collision-adverse-result.json")
    original207_names = Counter(x["case"] for x in original207_result["cases"])
    baseline223_names = Counter(x["case"] for x in baseline_result["cases"])
    require(not original207_names-baseline223_names and sum((baseline223_names-original207_names).values()) == 16,
            "Historical207/full3737 baseline subset provenance changed")
    require(source_files[collision["fixture"]["path"]] == collision["fixture"]["sha256"], "Full3737 staged fixture differs")
    required_support_failures = sum(x["failures"] for x in supports if not x["negative_control"])
    core_pass = core["status"] == "CORE_PASS" and not core["failures"] and all(r["pass"] for r in core["suites"])
    application_pass = core_pass and required_support_failures == 0 and app["status"] == "RUNTIME_REQUIRED_PASS" and not app["required_failures"]
    result = {"schema_version": 1, "status": "COMPLETE_INDEPENDENT_WINDOWS_AUDIT_WITH_RETAINED_ADVERSITY", "tool_sha256": file_digest(Path(__file__)),
              "artifact": meta, "baseline_artifact": old_meta, "physical_source": PHYSICAL, "actual_checkout": HEAD,
              "native_source_files_matched": sum(map(len, actual.values())), "source_archive_sha256": source_receipt["archive_sha256"],
              "four_wrapper_libraries_independently_byte_verified": manifest["files"], "native_manifest_sha256": manifest_sha,
              "source_inventory_sha256": binding["receipt"]["source_inventory_sha256"], "independent_feature_audit_sha256": file_digest(a.feature_audit),
              "resolved_wrapper_and_original_oracle_features_match": True,
              "application": {"required_checks": 1910, "required_pass": application_pass, "core_checks": 1633, "core_pass": core_pass,
                              "support_populations": supports, "original_fixture_hashes": app["original_fixture_hashes"], "original148_bound": 0.05,
                              "runtime_identity": [r["result"] for r in identities]},
              "historical207": {"actual_separate_execution": True, "checks": 207, "failures": original207_result["failures"],
                                "returncode": original207["returncode"], "raw_log": "application/core/"+original207["log"], "raw_sha256": digest(original207_raw),
                                "fixture": original207_path, "fixture_sha256": source_files[original207_path], "not_in_core1633_or_required1910_total": True,
                                "full3737_baseline_checks": baseline_result["checks"], "historical_case_name_occurrences_in_baseline": 207,
                                "additional_baseline_check_names": list((baseline223_names-original207_names).elements()),
                                "common_measured_records_all_equal": all(x in baseline_result["cases"] for x in original207_result["cases"]),
                                "counting_scope": "Separately executed historical207; overlaps the223-check baseline profile within3737. Do not add it again to3737 or substitute native191."},
              "native120": {"checks": 120, "positive_checks": 114, "positive_passed": 114-len(positive_failures), "unexpected_failures": positive_failures,
                            "gyro_negative_passed": 4, "gyro_expected_failed": 2, "strict_gate_pass": native_strict, "probe_sha256": PROBE_SOURCE_SHA256,
                            "probe_tag": "ES_NATIVE_MOMENTUM", "case_count": 20, "sample_count": sum(r["samples"] for r in rows), "raw_sha256": digest(raw),
                            "reviewed_build_probe_driver_sha256": digest(oracle_driver), "driver_checks_executable_hash_before_execution": True,
                            "raw_byte_identical_to_D021": raw == old.read("native-oracle/native-momentum-raw.log"), "executable_attested_sha256": oracle["executable_sha256"],
                            "executable_bytes_retained_in_artifact": False,
                            "binary_scope": "Original source/build/pre-execution hash and complete raw output attest execution; standalone executable bytes are not archived and were not independently rehashed. Four wrapper libraries are independently byte-verified."},
              "full3737": {"checks": 3737, "failures": len(failed), "failed_checks": failed, "baseline_failed_checks": old_failed,
                           "incoming_failures": collision["incoming_velocity_failures"], "new_failed_checks": sorted(current_ids-prior_ids), "closed_checks": sorted(prior_ids-current_ids),
                           "all_failed_check_records_exactly_equal_D021": failed == old_failed, "physical_scenarios": total_physical,
                           "physical_records_exactly_equal_D021": total_physical-len(changed_physical), "changed_physical_records": changed_physical,
                           "scope": "Original failures and their measured values remain adverse; no threshold or oracle substitution"},
              "additional_native_cohorts": "Separate collision-specialist identity/population audit; not claimed here", "native_rebuilt": False,
              "additional_executable_bytes_independently_matched_to_peer_review": separate_oracle_identities,
              "collision_peer_review_commit": "d198cfc6c6f5b913d0349b71e1bf303005cd1e26" if a.collision_peer_review else None,
              "global_physical_acceptance": False, "owner_acceptance": False, "merge_authorized": False}
    (a.output / "windows-scientific-audit.json").write_text(json.dumps(result, indent=2) + "\n")
    compact = {k: result[k] for k in ("status", "physical_source", "actual_checkout", "native_source_files_matched", "source_archive_sha256", "native_manifest_sha256", "source_inventory_sha256", "resolved_wrapper_and_original_oracle_features_match", "global_physical_acceptance")}
    compact.update(artifact_id=meta["id"], artifact_sha256=meta["digest"], application_required_checks=1910, application_required_pass=application_pass,
                   support_populations=supports,
                   native120={k: result["native120"][k] for k in ("positive_checks", "positive_passed", "gyro_negative_passed", "gyro_expected_failed", "strict_gate_pass", "probe_sha256", "case_count", "sample_count", "raw_byte_identical_to_D021", "executable_attested_sha256", "executable_bytes_retained_in_artifact", "binary_scope")},
                   full3737={k: result["full3737"][k] for k in ("checks", "failures", "failed_checks", "incoming_failures", "new_failed_checks", "closed_checks", "all_failed_check_records_exactly_equal_D021", "physical_scenarios", "physical_records_exactly_equal_D021")},
                   historical207={k: result["historical207"][k] for k in ("actual_separate_execution", "checks", "failures", "returncode", "raw_log", "fixture_sha256", "not_in_core1633_or_required1910_total", "full3737_baseline_checks", "historical_case_name_occurrences_in_baseline", "common_measured_records_all_equal", "counting_scope")},
                   additional_distinct_executable_bytes_verified=len(separate_oracle_identities), collision_peer_review_commit=result["collision_peer_review_commit"],
                   library_hashes=[{k: r[k] for k in ("dimension", "role", "sha256", "bytes")} for r in manifest["files"]])
    (a.output / "director-review.json").write_text(json.dumps(compact, indent=2) + "\n")
    retained = [n for n in z.namelist() if (n.startswith("application/") and (n.endswith(".json") or n.endswith(".log")))
                or n in ("collision/collision005-qualification.json", "native-oracle/momentum-build.json", "native-oracle/momentum-qualification.json", "native-source-work.json", "native/native-candidate.json", "native/native-build.json", "native/native-source-inventory.json")
                or (n.startswith("collision/") and n.endswith("engine-collision-adverse-result.json"))]
    evidence = a.output / "retained-reports"
    evidence.mkdir(exist_ok=True)
    for name in retained:
        (evidence / (name.replace("/", "__") + ".gz")).write_bytes(gzip.compress(z.read(name), mtime=0))
    (a.output / "github-artifact-metadata.json").write_text(json.dumps(meta, indent=2) + "\n")
    (a.output / "baseline-artifact-metadata.json").write_text(json.dumps(old_meta, indent=2) + "\n")
    print(json.dumps({"status": result["status"], "application1910_pass": application_pass, "native120_strict_pass": native_strict,
                      "full3737_failures": len(failed), "new_failed_checks": len(current_ids-prior_ids), "physical_records_equal": total_physical-len(changed_physical)}))


if __name__ == "__main__":
    main()
