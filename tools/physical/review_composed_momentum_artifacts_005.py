#!/usr/bin/env python3
"""Independent source/binary/oracle review of composed native120 CI artifacts.

This performs no build or new physical run. It never admits a wrapper candidate;
collision geometry regressions and actual application gates remain independent.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import json
from pathlib import Path
import tomllib
import zipfile

from native_ccd_momentum_005 import apply_ccd_momentum_transport
from native_momentum_005 import PATCH_ROOT, CONTACT_PREFIX, resolved_features
from native_momentum_binding_005 import canonical_rows, source_rows
from native_momentum_probe import EXPECTED_CASES, PROBE_SOURCE_SHA256


def sha(data):
    return hashlib.sha256(data).hexdigest()


def write(path, data):
    path.write_text(json.dumps(data, indent=2) + "\n")


def selected_momentum_paths():
    base = json.loads((PATCH_ROOT / "source-index.json").read_text())["sources"]
    paths = {p for p in base if p.startswith(CONTACT_PREFIX)}
    for name in ("joint-v1-source-index.json", "state-v2-source-index.json"):
        paths.update(json.loads((PATCH_ROOT / name).read_text())["sources"])
    return sorted(paths)


def source_delta(inventory, base_source):
    changes = []
    for crate, expected in sorted(inventory.items()):
        before = {row["path"]: row for row in source_rows(base_source / "sources" / crate)}
        after = {row["path"]: row for row in canonical_rows(expected)}
        if not before:
            raise ValueError("Missing base native source crate: " + crate)
        for path in sorted(before.keys() | after.keys()):
            if before.get(path) != after.get(path):
                changes.append({"crate": crate, "path": path, "before": before.get(path), "after": after.get(path)})
    return changes


def review(label, path, expected_sha, base_source, work, output, allowed_momentum_changes=None):
    payload = path.read_bytes()
    if sha(payload) != expected_sha:
        raise ValueError("Artifact bytes do not match authenticated outer digest")
    artifact = zipfile.ZipFile(io.BytesIO(payload))
    if len(set(artifact.namelist())) != len(artifact.namelist()):
        raise ValueError("Duplicate artifact paths")
    read = artifact.read
    report = json.loads(read("bound-replay.json"))
    qualification_raw = read("original120/derived-momentum-observations.json")
    qualification = json.loads(qualification_raw)
    build_raw = read("original120/derived-momentum-build.json")
    build = json.loads(build_raw)
    operational_raw = read("operational/operational-build.json")
    operational = json.loads(operational_raw)
    inventory_raw = read("operational/native-source-inventory.json")
    inventory = json.loads(inventory_raw)
    source_archive = read(report["actual_derived_source_archive"]["path"])
    if sha(source_archive) != report["actual_derived_source_archive"]["sha256"]:
        raise ValueError("Actual source archive digest mismatch")
    sources = zipfile.ZipFile(io.BytesIO(source_archive))
    if len(set(sources.namelist())) != len(sources.namelist()):
        raise ValueError("Duplicate archived native source paths")
    count = 0
    for crate, expected in inventory.items():
        prefix = "sources/" + crate + "/"
        actual = []
        for name in sources.namelist():
            if name.startswith(prefix) and (name.endswith(".rs") or Path(name).name in ("Cargo.toml", "Cargo.lock")):
                data = sources.read(name)
                actual.append({"path": name[len(prefix):], "bytes": len(data), "sha256": sha(data)})
        if canonical_rows(actual) != canonical_rows(expected):
            raise ValueError("Archived native source differs from its completed build inventory: " + crate)
        count += len(actual)
    inventory_sha = sha(inventory_raw)
    if inventory_sha != operational["native_source_inventory"]["sha256"] or inventory_sha != build["actual_derived_source_inventory_sha256"]:
        raise ValueError("Original120 and operational builds do not bind the same exact source inventory")
    if not operational["native_source_inventory"]["verified_before_and_after_build"] or not build["source_verified_before_and_after"]:
        raise ValueError("Before/after native source verification is missing")
    if sha(operational_raw) != build["operational_build_sha256"] or sha(build_raw) != qualification["build_receipt_sha256"]:
        raise ValueError("Build-to-qualification provenance chain is broken")
    original_manifest = read("original120/Cargo.toml")
    operational_manifest = read("operational/probe-Cargo.toml")
    explicit_target_verified = False
    if original_manifest != operational_manifest:
        one = tomllib.loads(original_manifest.decode())
        two = tomllib.loads(operational_manifest.decode())
        target = "entropy-original-momentum120005-native"
        if one.pop("bin", None) != [{"name": target, "path": "src/main.rs"}] or one != two or build.get("explicit_cargo_target") != target:
            raise ValueError("Original120 manifest changed beyond its exact unique binary target")
        explicit_target_verified = True
    if read("original120/Cargo.lock") != read("operational/probe-Cargo.lock"):
        raise ValueError("Original120 lock input differs from the operational source build")
    if sha(read("original120/native_momentum_probe.rs")) != PROBE_SOURCE_SHA256 or build["original_probe_sha256"] != PROBE_SOURCE_SHA256:
        raise ValueError("Original native120 oracle source was changed")
    binary = read("original120/" + build["binary"]["path"])
    if sha(binary) != build["binary"]["sha256"] or len(binary) != build["binary"]["bytes"]:
        raise ValueError("Original120 executed binary identity mismatch")
    raw = read("original120/raw.log")
    if sha(raw) != qualification["raw_sha256"]:
        raise ValueError("Original120 raw log digest mismatch")
    rows = [json.loads(line.split(" ", 1)[1]) for line in raw.decode().splitlines() if line.startswith("ES_NATIVE_MOMENTUM ")]
    if len(rows) != 20 or {x["case"] for x in rows} != EXPECTED_CASES:
        raise ValueError("Original120 population changed, missing or duplicated")
    for row in rows:
        if len(row["trajectory"]) != row["samples"] or row["angular_momentum_limit_kg_m2_s"] != 0.001 or len(row["checks"]) != 6:
            raise ValueError("Original native sample population/check count/bound changed")
    negative = next(x for x in rows if x["case"].endswith("free_rotor_gyro_off"))
    negative_failures = sorted(k for k, value in negative["checks"].items() if not value)
    expected_negative = ["final_native_effective_angular_momentum", "final_physical_angular_momentum"]
    if negative_failures != expected_negative:
        raise ValueError("Deliberate gyro-disabled negative-control signature changed")
    positive = [x for x in rows if x is not negative]
    unexpected = [{"case": row["case"], "check": k} for row in positive for k, value in row["checks"].items() if not value]
    if unexpected != qualification["unexpected_failures"]:
        raise ValueError("Recorded and independently computed positive failure lists differ")
    failure_count = sum(sum(not v for v in x["checks"].values()) for x in rows)
    if failure_count != qualification["failures"] or qualification["checks"] != 120 or qualification["run"]["timed_out"]:
        raise ValueError("Native120 reported outcomes do not match raw records")
    audit_raw = read("feature-audit/native-wrapper-feature-audit.json")
    audit = json.loads(audit_raw)
    if sha(audit_raw) != report["resolved_wrapper_features"]["receipt_sha256"] or audit["status"] != "RESOLVED_FEATURE_UNION_MATCH":
        raise ValueError("Resolved wrapper feature audit missing or changed")
    metadata_lines = [line for line in read("operational/resolved-features.log").decode().splitlines() if line.startswith("{")]
    if len(metadata_lines) != 1:
        raise ValueError("Exactly one completed Cargo metadata document is required")
    actual_features = resolved_features(json.loads(metadata_lines[0]),
                                       {name: row["version"] for name, row in operational["wrapper_3d_feature_union"].items()})
    if actual_features != operational["wrapper_3d_feature_union"] or actual_features != audit["actual_wrapper_feature_union"]:
        raise ValueError("Derived native resolved feature union differs from the actual wrapper")
    if explicit_target_verified:
        command = build["build"]["command"]
        if "--bin" not in command or command[command.index("--bin") + 1] != target or not build.get("original_native_feature_union_verified"):
            raise ValueError("Original120 unique target was not explicitly built and feature-verified")
        original_metadata = [line for line in read("original120/resolved-features.log").decode().splitlines() if line.startswith("{")]
        if len(original_metadata) != 1 or resolved_features(json.loads(original_metadata[0]),
                {name: row["version"] for name, row in operational["wrapper_3d_feature_union"].items()}) != actual_features:
            raise ValueError("Original120 unique target resolved a different native feature union")
    momentum_paths = selected_momentum_paths()
    allowed_momentum_changes = allowed_momentum_changes or {}
    for relative in momentum_paths:
        actual = sources.read("sources/rapier3d/" + relative)
        if relative in allowed_momentum_changes:
            if sha(actual) != allowed_momentum_changes[relative]:
                raise ValueError("Explicitly reviewed momentum-boundary source differs: " + relative)
        elif actual != (base_source / "sources/rapier3d/" / relative).read_bytes():
            raise ValueError("An unrelated momentum implementation changed in this collision composition: " + relative)
    transport = report.get("ccd_momentum_transport", False)
    applied_source = None
    if transport:
        donor = operational["ccd_spin_transport_derivation"]
        if donor["tool_sha256"] != sha(Path(__file__).with_name("native_ccd_momentum_005.py").read_bytes()):
            raise ValueError("CI spin transport helper differs from the independently qualified donor")
        temp = work / label
        (temp / "src/dynamics/ccd").mkdir(parents=True)
        (temp / "Cargo.toml").write_bytes(sources.read("sources/rapier3d/Cargo.toml"))
        (temp / "src/dynamics/rigid_body.rs").write_bytes(sources.read("sources/rapier3d/src/dynamics/rigid_body.rs"))
        original_ccd = read("operational/native-source/rapier3d-ccd-spin-transport.original.rs")
        (temp / "src/dynamics/ccd/ccd_solver.rs").write_bytes(original_ccd)
        applied_source = apply_ccd_momentum_transport(temp)
        result_ccd = (temp / "src/dynamics/ccd/ccd_solver.rs").read_bytes()
        if result_ccd != sources.read("sources/rapier3d/src/dynamics/ccd/ccd_solver.rs") or applied_source != donor:
            raise ValueError("Independent donor application differs from actual compiled CCD source")
    out = output / label
    out.mkdir(parents=True, exist_ok=True)
    for name in ("bound-replay.json", "original120/derived-momentum-build.json", "original120/derived-momentum-observations.json",
                 "operational/operational-build.json", "operational/native-source-inventory.json", "feature-audit/native-wrapper-feature-audit.json"):
        (out / (name.replace("/", "__") + ".gz")).write_bytes(gzip.compress(read(name), mtime=0))
    review = {"label": label, "artifact_id": int(path.stem), "artifact_outer_sha256": expected_sha,
              "source": report["source"], "experimental_derivation": report["experimental_derivation"],
              "ccd_momentum_transport": transport, "source_archive_sha256": sha(source_archive),
              "actual_source_inventory_sha256": inventory_sha, "verified_native_source_files": count,
              "original120_binary_sha256": build["binary"]["sha256"], "original120_raw_sha256": sha(raw),
              "original120_oracle_sha256": PROBE_SOURCE_SHA256, "actual_resolved_feature_union_equal_wrapper": True,
              "original120_unique_explicit_target_verified": explicit_target_verified,
              "native_source_changes_from_base": source_delta(inventory, base_source),
              "unchanged_selected_momentum_source_files": [p for p in momentum_paths if p not in allowed_momentum_changes],
              "explicitly_reviewed_momentum_boundary_sources": allowed_momentum_changes,
              "independent_transport_derivation": applied_source,
              "positive_passed_checks": 114 - len(unexpected), "positive_required_checks": 114,
              "negative_control_passed_checks": 4, "negative_control_expected_failed_checks": 2,
              "unexpected_positive_failures": unexpected, "actual_application_qualified": False}
    return review, rows, inventory


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--artifact", action="append", required=True, help="label=artifact.zip,authenticated_sha256")
    p.add_argument("--base-source-work", type=Path, required=True)
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--compare-control", default="full-plane-control")
    p.add_argument("--compare-successor", default="full-plane-spin")
    p.add_argument("--geometry-disposition", default="Both original7b compositions remain rejected by parent D043 due preserved Wren common-frame regressions. Native momentum success does not waive them.")
    p.add_argument("--expected-successor-change", action="append", default=[], help="crate/path=sha256; when supplied, require the entire successor delta to match")
    args = p.parse_args()
    args.work.mkdir(parents=True, exist_ok=True)
    args.output.mkdir(parents=True, exist_ok=True)
    reviews, rows, inventories = [], {}, {}
    for text in args.artifact:
        label, value = text.split("=", 1)
        path, expected = value.rsplit(",", 1)
        entry, records, inventory = review(label, Path(path), expected, args.base_source_work, args.work, args.output)
        reviews.append(entry)
        rows[label], inventories[label] = {x["case"]: x for x in records}, inventory
    if args.expected_successor_change:
        successor = next(x for x in reviews if x["label"] == args.compare_successor)
        expected_delta = dict(value.rsplit("=", 1) for value in args.expected_successor_change)
        if len(expected_delta) != len(args.expected_successor_change):
            raise ValueError("Duplicate expected successor source changes")
        actual_delta = {x["crate"] + "/" + x["path"]: x["after"]["sha256"] if x["after"] else None
                        for x in successor["native_source_changes_from_base"]}
        if actual_delta != expected_delta:
            raise ValueError("The complete successor source delta differs from the approved file identities")
    comparisons = []
    if args.compare_control in rows and args.compare_successor in rows:
        before, after = rows[args.compare_control], rows[args.compare_successor]
        changes = []
        for crate in inventories[args.compare_control]:
            old = {r["path"]: r for r in inventories[args.compare_control][crate]}
            new = {r["path"]: r for r in inventories[args.compare_successor][crate]}
            for path in sorted(old.keys() | new.keys()):
                if old.get(path) != new.get(path):
                    changes.append(crate + "/" + path)
        if changes != ["rapier3d/src/dynamics/ccd/ccd_solver.rs"]:
            raise ValueError("Control versus transport comparison contains unrelated native source changes")
        for name in sorted(before):
            a, b = before[name], after[name]
            comparisons.append({"case": name, "checks_closed": [k for k in a["checks"] if not a["checks"][k] and b["checks"][k]],
                                "checks_newly_failed": [k for k in a["checks"] if a["checks"][k] and not b["checks"][k]],
                                "physical_H_before": a["final_physical_angular_error_kg_m2_s"], "physical_H_after": b["final_physical_angular_error_kg_m2_s"],
                                "effective_H_before": a["final_native_effective_angular_error_kg_m2_s"], "effective_H_after": b["final_native_effective_angular_error_kg_m2_s"],
                                "full_original_case_unchanged": a == b})
    result = {"schema_version": 1, "status": "SOURCE_BINARY_ORACLE_CLASSIFICATION_PEER_REVIEW_COMPLETE",
              "tool_sha256": sha(Path(__file__).read_bytes()), "artifacts": reviews,
              "comparison_labels": {"control": args.compare_control, "successor": args.compare_successor},
              "transport_comparison": comparisons,
              "transport_comparison_performed": bool(comparisons),
              "expected_successor_source_delta_verified": bool(args.expected_successor_change),
              "scope": "Independent review of existing Linux native120 CI evidence; no new build, application acceptance or global candidate selection",
              "geometry_admission": args.geometry_disposition,
              "physical_global_selection": False}
    write(args.output / "composed-momentum-peer-review.json", result)
    compact = {"schema_version": 1, "status": result["status"], "scope": result["scope"],
               "artifacts": [{k: x[k] for k in ("label", "artifact_id", "source", "verified_native_source_files", "positive_passed_checks",
                                                "positive_required_checks", "negative_control_passed_checks", "negative_control_expected_failed_checks",
                                                "original120_raw_sha256", "actual_application_qualified")} for x in reviews],
               "comparison_labels": result["comparison_labels"],
               "transport_closed_checks": sum(len(x["checks_closed"]) for x in comparisons),
               "transport_new_failed_checks": sum(len(x["checks_newly_failed"]) for x in comparisons),
               "transport_comparison_performed": result["transport_comparison_performed"],
               "comparison_only_native_source_change": "rapier3d/src/dynamics/ccd/ccd_solver.rs" if comparisons else None,
               "expected_successor_source_delta_verified": result["expected_successor_source_delta_verified"],
               "geometry_admission": result["geometry_admission"], "physical_global_selection": False}
    write(args.output / "director-review.json", compact)
    print(json.dumps({"status": result["status"], "artifacts": len(reviews),
                      "closed_checks": compact["transport_closed_checks"], "new_failed_checks": compact["transport_new_failed_checks"]}))


if __name__ == "__main__":
    main()
