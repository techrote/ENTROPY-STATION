"""Retain source-frozen collision completion campaigns, including adverse exits.

This is a qualification runner, not a physics implementation. It never changes
an existing instrument or threshold and never translates a completed adverse
scientific result into a physical acceptance claim.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import zipfile

from install_dependencies import sha256
from run_lab import ROOT, source_identity

ORIGINAL_INSTRUMENTS = {
    "native_momentum_probe.rs": "d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8",
    "native_collision_005.rs": "7c04b91587e810b4218369753e218207fa306b5a6b5a0f3ab602fe799b42465c",
    "native_collision_index_005_2d.rs": "25b4ba6dacf069b7ea23ca1b4593b7ac8d48fca1dd7d14ed399560363dd1b78e",
    "native_collision_operational_005.rs": "a1396935a733c0acf9af47bb3508af7e5ed1e8e78358d949e73eb2208d11f29d",
}


def write_json(path: Path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def archive_sources(work: Path, output: Path) -> dict:
    path = output / "actual-native-source.zip"
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for source in sorted((work / "sources").rglob("*")):
            if source.is_file():
                archive.write(source, source.relative_to(work).as_posix())
    return {"path": path.name, "bytes": path.stat().st_size, "sha256": sha256(path)}


def support_order_diagnostics(raw: Path) -> dict:
    prefix = "ES_NATIVE_OPERATIONAL005 "
    rows = [json.loads(line[len(prefix):]) for line in raw.read_text().splitlines() if line.startswith(prefix)]
    by_name = {row["case"]: row for row in rows}
    maxima = {key: {"difference": 0.0} for key in ("position", "velocity", "omega", "capsule_axis")}
    initial = {key: 0.0 for key in maxima}
    pairs = 0
    norm = lambda a, b: sum((x - y) ** 2 for x, y in zip(a, b)) ** 0.5
    def axis(quaternion):
        x, y, z, w = quaternion
        return [2*(x*y-z*w), 1-2*(x*x+z*z), 2*(y*z+x*w)]
    for first in rows:
        if "_order0_" not in first["case"]:
            continue
        second = by_name[first["case"].replace("_order0_", "_order1_")]
        pairs += 1
        for a, b in zip(first["trajectory"], second["trajectory"]):
            for i in range(2):
                one, two = a["bodies"][i], b["bodies"][1-i]
                differences = {key: norm(one[key], two[key]) for key in ("position", "velocity", "omega")}
                aa, bb = axis(one["rotation"]), axis(two["rotation"])
                differences["capsule_axis"] = min(norm(aa, bb), norm(aa, [-v for v in bb]))
                for key, difference in differences.items():
                    if a["tick"] == 0:
                        initial[key] = max(initial[key], difference)
                    if difference > maxima[key]["difference"]:
                        maxima[key] = {"difference": difference, "case": first["case"], "tick": a["tick"]}
    return {"matched_body_order_pairs": pairs, "initial_maxima": initial, "trajectory_maxima": maxima,
            "scope": "Unordered physical bodies; capsule endpoint sign is immaterial. Diagnostic differences do not introduce a new acceptance tolerance."}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--variant", choices=("control", "empty", "c3-recovered", "narrowed"), required=True)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    root = args.root.resolve()
    if root == ROOT or root.is_relative_to(ROOT) or ROOT.is_relative_to(root):
        raise ValueError("Campaign work and evidence must be outside checkout")
    output = root / "evidence"
    if output.exists() and any(output.iterdir()):
        raise ValueError("Campaign evidence directory is immutable")
    output.mkdir(parents=True, exist_ok=True)
    report = {"schema_version": 1, "status": "RUNNING", "variant": args.variant,
              "source": source_identity(ROOT), "disposition": "EXPERIMENTAL_DRAFT_HOLD_UNSELECTED",
              "original_instruments": ORIGINAL_INSTRUMENTS, "populations": [],
              "workflow_run_id": os.environ.get("GITHUB_RUN_ID"),
              "workflow_run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT")}
    empty = args.variant != "control"
    support = args.variant in ("c3-recovered", "narrowed")
    try:
        for name, expected in ORIGINAL_INSTRUMENTS.items():
            if sha256(ROOT / "tools/physical" / name) != expected:
                raise ValueError("Immutable original instrument changed: " + name)
        if args.variant == "c3-recovered":
            expected = ROOT / "docs/physics/evidence/collision-completion-002/host-reset-recovery/native_capsule_support_005.c3c6c71.py"
            if sha256(ROOT / "tools/physical/native_capsule_support_005.py") != sha256(expected):
                raise ValueError("c3 campaign must use the exact separately published c3 module")
        for label in ("native-original", "operational", "phase", "support"):
            work, evidence = root / "work" / label, output / label
            command = [sys.executable, str(ROOT / "tools/physical" /
                       ("native_collision_probe_005.py" if label == "native-original" else "native_collision_operational_005.py"))]
            if label == "native-original":
                command += ["build-run", "--cooperative-bvh-join"]
                if empty: command += ["--empty-contact-recycle"]
            else:
                command += ["--cohort", label, "--contact-mechanism", "empty-recycle" if empty else "control"]
            command += ["--mode", "capsule-bvh", "--work", str(work), "--output", str(evidence),
                        "--target", str(root / "target"), "--cache", str(root / "cache"), "--jobs", str(args.jobs)]
            if support: command += ["--capsule-support"]
            started = time.monotonic()
            print(json.dumps({"variant": args.variant, "starting": label}), flush=True)
            with (output / (label + "-driver.log")).open("w", encoding="utf-8") as stream:
                code = subprocess.call(command, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT)
            filename = "native-collision-observations.json" if label == "native-original" else "operational-observations.json"
            result_path = evidence / filename
            result = json.loads(result_path.read_text()) if result_path.is_file() else {}
            row = {"label": label, "command": command, "actual_exit": code,
                   "elapsed_s": time.monotonic() - started, "status": result.get("status", "MISSING"),
                   "report": label + "/" + filename, "report_sha256": sha256(result_path) if result_path.is_file() else None}
            if (work / "sources").exists():
                row["actual_source_archive"] = archive_sources(work, evidence)
            report["populations"].append(row)
            if code not in (0, 1) or row["status"] not in ("COMPLETE_ADVERSE", "COMPLETE_BOUNDED_PASS"):
                raise RuntimeError("Incomplete qualification: " + label)
            if label == "native-original":
                kinds = {"historical_momentum":120, "collision_3d":191, "index_2d":42}
                if support: kinds["capsule_support_3d"] = 298
                row["results"] = {kind: {"checks": result[kind]["checks"],
                    ("failed_scenarios" if kind == "index_2d" else "failures"):
                    result[kind]["failed_scenarios" if kind == "index_2d" else "failures"]} for kind in kinds}
                if any(result[kind]["checks"] != count for kind, count in kinds.items()):
                    raise RuntimeError("Original or additional native population count changed")
            else:
                expected = {"operational":(198,990), "phase":(216,1080), "support":(144,720)}[label]
                if (result["scenario_count"], result["checks"]) != expected:
                    raise RuntimeError("Declared native operational population count changed")
                row.update(checks=result["checks"], failures=result["failures"], incoming_control_failures=result["incoming_control_failures"])
                if label == "support":
                    diagnostics = support_order_diagnostics(evidence / "raw.log")
                    write_json(evidence / "body-order-diagnostics.json", diagnostics)
                    row["body_order_diagnostics"] = diagnostics
            write_json(output / "campaign.json", report)
            print(json.dumps(row), flush=True)
        report["status"] = "COMPLETE_FOR_ADVERSARIAL_REVIEW"
        return 0
    except Exception as error:
        report["status"] = "INCOMPLETE"
        report["error"] = type(error).__name__ + ": " + str(error)
        print(report["error"], flush=True)
        return 2
    finally:
        write_json(output / "campaign.json", report)


if __name__ == "__main__":
    raise SystemExit(main())
