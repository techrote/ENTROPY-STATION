"""Authenticate retained collision artifacts and compare every original check.

This read-only analysis preserves all physical-depth increases, including those
inside an already failed case. A reduction in failed boolean checks does not
constitute acceptance. Raw trajectories remain in the named remote artifacts.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

COHORTS = {
    "operational": ("original198 advanced collision / 990", "operational/operational-observations.json", "operational/raw.log", 198, 990),
    "phase": ("original216 prediction-boundary / 1080", "additional/phase/observations.json", "additional/phase/raw.log", 216, 1080),
    "support": ("additional144 reciprocal capsule support / 720", "additional/support/observations.json", "additional/support/raw.log", 144, 720),
    "frame": ("additional192 common rigid-frame / 960", "additional/frame/observations.json", "additional/frame/raw.log", 192, 960),
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n")


def open_artifact(root, row):
    path = root / (str(row["artifact_id"]) + ".zip")
    if path.stat().st_size != row["artifact_bytes"] or digest(path.read_bytes()) != row["artifact_sha256"]:
        raise ValueError("Artifact identity mismatch: " + str(path))
    return zipfile.ZipFile(path)


def read_observation(z, cohort):
    name, path, raw, cases, checks = COHORTS[cohort]
    result = json.loads(z.read(path))
    if result["raw_sha256"] != digest(z.read(raw)):
        raise ValueError("Raw observation hash mismatch: " + path)
    assert result["checks"] == checks and result["scenario_count"] == cases
    assert len(result["scenarios"]) == cases
    assert sum(not v for s in result["scenarios"] for v in s["checks"].values()) == result["failures"]
    return result


def compare(reference, candidate, label, cohort):
    old = {s["case"]: s for s in reference["scenarios"]}
    new = {s["case"]: s for s in candidate["scenarios"]}
    assert old.keys() == new.keys()
    out = dict(reference="authenticated D021 none", candidate=label, cohort=cohort,
               test_name=COHORTS[cohort][0], checks=candidate["checks"],
               reference_failures=reference["failures"], candidate_failures=candidate["failures"],
               closed_checks=[], regressed_checks=[], physical_depth_increases=[], remaining_failed_checks=[])
    for key, row in new.items():
        prior = old[key]
        assert prior["checks"].keys() == row["checks"].keys()
        detail = dict(case=key, before_depth_m=prior["peak_depth_m"], after_depth_m=row["peak_depth_m"])
        for check, ok in row["checks"].items():
            if not ok:
                out["remaining_failed_checks"].append(dict(detail, check=check))
                if prior["checks"][check]:
                    out["regressed_checks"].append(dict(detail, check=check))
            elif not prior["checks"][check]:
                out["closed_checks"].append(dict(detail, check=check))
        increase = row["peak_depth_m"] - prior["peak_depth_m"]
        if increase > 0.0:
            out["physical_depth_increases"].append(dict(detail, increase_m=increase,
                before_peak_H=prior.get("peak_angular_momentum_error"), after_peak_H=row.get("peak_angular_momentum_error")))
    out["physical_depth_increases"].sort(key=lambda x: x["increase_m"], reverse=True)
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--artifact-dir", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text())
    baseline = open_artifact(args.artifact_dir, manifest["reference"])
    references = {name: read_observation(baseline, name) for name in COHORTS}
    result = dict(schema_version=1, disposition="EXPERIMENTAL_DRAFT_HOLD_UNSELECTED",
                  reference=manifest["reference"], artifacts=[])
    for meta in manifest["items"]:
        z = open_artifact(args.artifact_dir, meta)
        build = json.loads(z.read("operational/operational-build.json"))
        bound = json.loads(z.read("bound-replay.json"))
        assert build["source"]["commit"] == meta["source_commit"] and not build["source"]["dirty"]
        assert build.get("ccd_momentum_transport", False) == meta["ccd_spin_transport"]
        inventory = build["native_source_inventory"]
        assert inventory["verified_before_and_after_build"]
        assert digest(z.read("operational/" + inventory["path"])) == inventory["sha256"]
        label = meta["variant"] + ("-spin" if meta["ccd_spin_transport"] else "-geometry")
        row = dict(meta, source=build["source"], native_inventory=inventory,
                   native_source_archive=bound.get("actual_derived_source_archive"), cohorts=[], comparisons={})
        for cohort in COHORTS:
            obs = read_observation(z, cohort)
            comparison = compare(references[cohort], obs, label, cohort)
            name = label + "-" + cohort + ".json"
            write(args.output / name, comparison)
            row["comparisons"][cohort] = name
            row["cohorts"].append(dict(test_name=COHORTS[cohort][0], checks=obs["checks"], scenarios=obs["scenario_count"],
                failures=obs["failures"], incoming_control_failures=obs["incoming_control_failures"], raw_sha256=obs["raw_sha256"],
                closed_checks=len(comparison["closed_checks"]), newly_failed_checks=len(comparison["regressed_checks"])))
        m = json.loads(z.read("original120/derived-momentum-observations.json"))
        assert m["checks"] == 120 and len(m["scenarios"]) == 20
        assert digest(z.read("original120/raw.log")) == m["raw_sha256"]
        row["original20_momentum120"] = {k: m[k] for k in ("test_name", "checks", "failures", "unexpected_failures",
            "deliberate_gyro_disabled_negative_control_preserved", "original_probe_sha256", "build_receipt_sha256", "raw_sha256")}
        row["geometry_and_discovery"] = bound.get("independent_geometry_and_discovery")
        row["query_counts"] = bound.get("safe_continuation_observations")
        row["normal_refresh_counts"] = bound.get("normal_cache_observations")
        row["matched_cost"] = json.loads(z.read("matched-native-cost.json"))
        result["artifacts"].append(row)
    result["director_decision"] = manifest.get("director_decision", "D043 rejects both composed variants for global selection: retained per-case penetration regressions. The narrowed variant includes broad empty-manifold recycling; normal refresh alone is not the cause. Capsule-applicable scope isolation is a separate experiment.")
    write(args.output / "receipt.json", result)
    print(json.dumps({"receipt": str(args.output / "receipt.json"), "variants": len(result["artifacts"]), "status": result["disposition"]}))


if __name__ == "__main__":
    main()
