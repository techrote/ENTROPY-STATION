"""Read-only donor A source/original120/contact/time artifact review; no selection."""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
from pathlib import Path
import shutil
import zipfile

from native_ccd_empty_cache_005 import INPUTS, apply_ccd_empty_cache_invalidation
from native_momentum_binding_005 import canonical_rows, source_rows
from review_composed_momentum_artifacts_005 import review


POPULATIONS = {
    "advanced": ("operational/raw.log", 198),
    "phase": ("additional/phase/raw.log", 216),
    "support": ("additional/support/raw.log", 144),
    "frame": ("additional/frame/raw.log", 192),
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def records(data, count):
    parsed = {}
    for line in data.decode().splitlines():
        if not line.startswith("ES_NATIVE_OPERATIONAL005 "):
            continue
        value = json.loads(line.split(" ", 1)[1])
        if value["case"] in parsed:
            raise ValueError("Duplicate native case")
        parsed[value["case"]] = (value, sha(line.encode()))
    if len(parsed) != count:
        raise ValueError("Incomplete unchanged native population")
    return parsed


def inactive_populated(sample):
    contact = sample.get("contact", {})
    return not contact.get("active", False) and any(m.get("points") for m in contact.get("manifolds", []))


def movement_summary(row):
    trajectory = row["trajectory"]
    held = []
    for before, after in zip(trajectory, trajectory[1:]):
        same_poses = all(a["position"] == b["position"] and a["rotation"] == b["rotation"]
                         for a, b in zip(before["bodies"], after["bodies"]))
        moving = any(any(v != 0.0 for v in b["velocity"] + b["omega"]) for b in after["bodies"])
        if same_poses and moving and not after["contact"].get("active", False):
            held.append(after["tick"])
    return {
        "peak_depth_m": row.get("peak_depth_m"), "peak_native_depth_m": row.get("peak_native_depth_m"),
        "first_reaction_tick": row.get("first_reaction_tick"), "reaction_steps": row.get("reaction_steps"),
        "max_linear_velocity_change_m_s": row.get("max_linear_velocity_change_m_s"),
        "peak_angular_momentum_error": row.get("peak_angular_momentum_error"),
        "peak_linear_momentum_error": max(s.get("linear_momentum_error", 0.0) for s in trajectory),
        "initial_elapsed_s": trajectory[0]["elapsed_s"], "final_elapsed_s": trajectory[-1]["elapsed_s"],
        "elapsed_strictly_increasing": all(a["elapsed_s"] < b["elapsed_s"] for a, b in zip(trajectory, trajectory[1:])),
        "diagnostic_held_motion_ticks": held,
        "held_motion_definition": "Both complete poses exactly unchanged, nonzero published velocity/spin, no active contact; diagnostic only",
        "inactive_populated_ticks": [s["tick"] for s in trajectory if inactive_populated(s)],
        "checks": row["checks"],
    }


def compare_population(before_data, after_data, count):
    before, after = records(before_data, count), records(after_data, count)
    if before.keys() != after.keys():
        raise ValueError("Native case names changed")
    changed, inactive, masked, selected = [], [], [], {}
    for name in before:
        a, a_hash = before[name]
        b, b_hash = after[name]
        if a["checks"].keys() != b["checks"].keys() or len(a["trajectory"]) != len(b["trajectory"]):
            raise ValueError("Native check/sample population changed")
        first = next((x["tick"] for x, y in zip(a["trajectory"], b["trajectory"]) if x != y), None)
        entry = {"case": name, "entire_record_equal": a == b, "raw_record_equal": a_hash == b_hash,
                 "first_changed_tick": first,
                 "closed_checks": [k for k in a["checks"] if not a["checks"][k] and b["checks"][k]],
                 "new_failed_checks": [k for k in a["checks"] if a["checks"][k] and not b["checks"][k]],
                 "peak_depth_before_m": a.get("peak_depth_m"), "peak_depth_after_m": b.get("peak_depth_m")}
        if a != b:
            changed.append(entry)
        if a.get("masked"):
            masked.append(entry)
        ticks = [s["tick"] for s in a["trajectory"] if inactive_populated(s)]
        if ticks:
            inactive.append({**entry, "before_ticks": ticks,
                "same_phase_states": all(x == y for x, y in zip(a["trajectory"], b["trajectory"]) if x["tick"] in ticks)})
        if name in ("wren_yaw45_240hz", "wren_yaw15_60hz", "wren_parallel_60hz", "wren_parallel_120hz", "frame2_wren_yaw15_240hz"):
            selected[name] = {**entry, "before": movement_summary(a), "after": movement_summary(b)}
    return {"cases": count, "before_raw_sha256": sha(before_data), "after_raw_sha256": sha(after_data),
            "entire_raw_equal": before_data == after_data, "changed_cases": changed,
            "masked_control_cases": len(masked), "changed_masked_controls": [x for x in masked if not x["entire_record_equal"]],
            "inactive_populated_controls": inactive, "selected_cases": selected}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--label", required=True)
    p.add_argument("--artifact", type=Path, required=True)
    p.add_argument("--artifact-sha256", required=True)
    p.add_argument("--predecessor-source-work", type=Path, required=True)
    p.add_argument("--predecessor-artifact", type=Path, required=True)
    p.add_argument("--predecessor-artifact-sha256", required=True)
    p.add_argument("--predecessor-prefix", default="advanced/")
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    args.work.mkdir(parents=True, exist_ok=True)
    if sha(args.predecessor_artifact.read_bytes()) != args.predecessor_artifact_sha256:
        raise ValueError("Predecessor artifact outer hash mismatch")
    with zipfile.ZipFile(args.predecessor_artifact) as baseline:
        inventory = json.loads(baseline.read(args.predecessor_prefix + "operational/native-source-inventory.json"))
    for crate, expected in inventory.items():
        if source_rows(args.predecessor_source_work / "sources" / crate) != canonical_rows(expected):
            raise ValueError("Predecessor actual source does not match its authenticated artifact: " + crate)
    base_source = args.predecessor_source_work / "sources/rapier3d"
    temp = args.work / "independent-a-application"
    for relative in ["Cargo.toml", *INPUTS]:
        destination = temp / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(base_source / relative, destination)
    donor = apply_ccd_empty_cache_invalidation(temp, args.output / "independent-a-source")
    allowed = {x["path"]: x["modified_sha256"] for x in donor["files"]}
    reviewed, _, _ = review(args.label, args.artifact, args.artifact_sha256,
        args.predecessor_source_work, args.work, args.output, allowed_momentum_changes=allowed)
    changes = {x["crate"] + "/" + x["path"]: x["after"]["sha256"] if x["after"] else None
               for x in reviewed["native_source_changes_from_base"]}
    if changes != {"rapier3d/" + path: value for path, value in allowed.items()}:
        raise ValueError("A changes native source beyond its exact three-file donor")
    with zipfile.ZipFile(args.predecessor_artifact) as baseline, zipfile.ZipFile(args.artifact) as candidate:
        populations = {label: compare_population(baseline.read(args.predecessor_prefix + relative),
            candidate.read(relative), count) for label, (relative, count) in POPULATIONS.items()}
        (args.output / "original120-raw.log.gz").write_bytes(gzip.compress(candidate.read("original120/raw.log"), mtime=0))
    result = {"status": "INDEPENDENT_EXISTING_NATIVE_A_ARTIFACT_REVIEW", "label": args.label,
              "review_tool_sha256": sha(Path(__file__).read_bytes()), "artifact": reviewed,
              "predecessor_artifact_sha256": args.predecessor_artifact_sha256,
              "independent_a_helper": donor, "exact_three_file_native_delta_verified": True,
              "populations": populations, "application_qualified": False, "physical_global_selection": False}
    (args.output / "ccd-empty-cache-native-review.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"label": args.label, "positive_checks": reviewed["positive_passed_checks"],
        "expected_negative_checks": reviewed["negative_control_expected_failed_checks"],
        "changed_cases": {k: len(v["changed_cases"]) for k, v in populations.items()}}))


if __name__ == "__main__":
    main()
