"""Exact-source ES-006 native and rendered gates; logs are checked beyond exit codes."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "presentation/exhibition"))
from run_checks import run
from source_identity import snapshot_source


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--output", type=Path, default=ROOT / "out/environmental006")
    parser.add_argument("--render", action="store_true")
    parser.add_argument("--benchmark-seconds", type=float, default=30.0,
                        help="Total rendered dwell, excluding warmup and transitions; all raw observations retained.")
    parser.add_argument("--allow-dirty", action="store_true", help="Development diagnostics only; never portable admission.")
    parser.add_argument("--skip-predecessor", action="store_true", help="Development iteration only; receipt records the skipped gate.")
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    (ROOT / "out/.gdignore").touch()
    start = snapshot_source(ROOT)
    receipt = {"schema_version": 1, "mission": "ES-006", "source_commit": start["source_commit"],
               "source_tree": start["source_tree"], "source_dirty": not start["canonical_source_clean"],
               "source_verification_start": start, "host": platform.platform(), "tests": [],
               "godot_version": subprocess.check_output([args.godot, "--version"], text=True).strip(),
               "development_only": args.allow_dirty or args.skip_predecessor,
               "owner_hardware_acceptance": "PENDING", "disposition": "Experimental / Draft / HOLD"}
    headless = [args.godot, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT)]
    tests = receipt["tests"]
    manifests = sorted(ROOT.glob("content/environments_006/**/environment.json"))
    presets = [sys.executable, "addons/entropy_authoring/apply_import_presets.py", "--project", str(ROOT)]
    tests.append(run(presets + ["--output", str(out / "import-presets-before.json")] + [str(p) for p in manifests],
                     "production-import-presets", out, 180))
    tests.append(run(headless + ["--editor", "--import"], "native-import", out, 360))
    tests.append(run(presets + ["--check", "--output", str(out / "import-presets-after.json")] + [str(p) for p in manifests],
                     "production-import-presets-check", out, 180))
    for script, name in [
        ("tests/machinery006_contracts.gd", "machinery-contracts"),
        ("tests/machinery006_persistence.gd", "machinery-persistence"),
        ("tests/machinery006_clearance_contract.gd", "machinery-clearance-bindings"),
        ("tests/machinery006_passage_restore.gd", "restored-passage-traversal"),
        ("tests/spatial006/runtime.gd", "spatial-collision"),
        ("tests/spatial006/locations.gd", "authored-traversal"),
        ("tests/spatial006/authoring.gd", "authoring-workbench"),
        ("tests/spatial006/package_authoring.gd", "package-authoring-roundtrip"),
        ("tests/spatial006/low_bell_vertical.gd", "human-scale-crouched-route"),
        ("tests/spatial006/saved_pose.gd", "saved-actor-collision-admission"),
        ("tests/environmental006_integration.gd", "atlas-integration"),
        ("tests/environmental006_portable.gd", "portable-scene"),
    ]:
        if not (ROOT / script).is_file():
            tests.append({"name": name, "passed": False, "reason": "Required gate is missing: " + script})
            continue
        tests.append(run(headless + ["--script", script, "--", "--output=" + str(out / (name + ".json"))], name, out, 240))
    # Writer and reader must be independent native processes. The matrix covers
    # measured horizontal/overhead crossovers and a crouched partial opening.
    matrix = out / "three-gate-matrix"
    for phase, name in (("write", "three-gate-save-writer"), ("read", "three-gate-fresh-process-reader")):
        tests.append(run(headless + ["--script", "tests/machinery006_gate_matrix.gd", "--",
                                    "--phase=" + phase, "--output=" + str(matrix)], name, out, 300))
    tests.append(run(headless + ["--script", "tests/machinery006_assets.gd", "--", "--studies",
                                "--output=" + str(out / "all-machinery-packages.json")], "all-machinery-packages", out, 240))
    tests.append(run([sys.executable, "tests/environmental006_assets.py", "--output", str(out / "asset-preservation.json")], "source-assets-and-preservation", out, 180))
    tests.append(run([sys.executable, "tools/art006_clearance_validate.py", "--output", str(out / "registered-passage-source-geometry.json")], "registered-passage-source-geometry", out, 180))
    # Pixel-level pipeline validation remains independent of renderer acceptance.
    validator = ROOT / "tools/art006_validate.py"
    if validator.is_file():
        tests.append(run([sys.executable, str(validator), "--output", str(out / "asset-pipeline.json")], "production-asset-pipeline", out, 180))
    else:
        tests.append({"name": "production-asset-pipeline", "passed": False, "reason": "Production pixel validator is missing"})
    tests.append(run([sys.executable, "addons/entropy_authoring/validate_environment.py", "--project", str(ROOT),
                      "--verify-index", "--output", str(out / "strict-manifest-validation.json")] + [str(p) for p in manifests],
                     "strict-production-import", out, 180))
    if not args.skip_predecessor:
        predecessor = [sys.executable, "presentation/exhibition/run_checks.py", "--godot", args.godot,
                       "--output", str(out / "predecessor")]
        if args.render:
            predecessor.append("--render")
        tests.append(run(predecessor, "retained-es002-suite", out, 1800))
    if args.render:
        base = [args.godot, "--audio-driver", "Dummy", "--path", str(ROOT), "--rendering-method", "forward_plus",
                "--rendering-driver", "vulkan", "--resolution", "1920x1080"]
        tests.append(run(base + ["--script", "tests/environmental006_render.gd", "--", "--output=" + str(out / "rendered")],
                         "actual-atlas-render", out, 600))
        rendered_matrix = out / "rendered-three-gate-matrix"
        if matrix.is_dir() and not rendered_matrix.exists():
            shutil.copytree(matrix, rendered_matrix)
            tests.append(run(base + ["--script", "tests/machinery006_gate_matrix.gd", "--", "--phase=read",
                                     "--capture", "--output=" + str(rendered_matrix)], "rendered-three-gate-restoration", out, 600))
        else:
            tests.append({"name": "rendered-three-gate-restoration", "passed": False,
                          "reason": "Fresh writer evidence is missing or rendered destination already exists"})
        for script, name in [
            ("tests/machinery006_render.gd", "rendered-machinery-pixels"),
            ("tests/machinery006_pose_render.gd", "articulated-crane-and-shadows"),
            ("tests/machinery006_studies_render.gd", "authoritative-machinery-studies"),
            ("tests/spatial006/framing_render.gd", "source-safe-actor-framing"),
            ("tests/assets006/source_occlusion_render.gd", "source-foreground-occlusion"),
        ]:
            if (ROOT / script).is_file():
                tests.append(run(base + ["--script", script, "--", "--output=" + str(out / name)], name, out, 600))
            else:
                tests.append({"name": name, "passed": False, "reason": "Required rendered qualification is missing: " + script})
        tests.append(run([sys.executable, "tests/spatial006/editor_run.py", "--godot", args.godot,
                          "--project", str(ROOT), "--output", str(out / "native-editor")], "actual-authoring-editor", out, 480))
        tests.append(run(base + ["--disable-vsync", "--script", "presentation/atlas_006/benchmark.gd", "--",
                                "--seconds=" + str(max(1.0, min(args.benchmark_seconds, 7200.0))),
                                "--warmup=3", "--output=" + str(out / "benchmark")],
                         "rendered-sustained-observation", out, max(600, int(args.benchmark_seconds) + 600)))
        tests.append(run([sys.executable, "presentation/atlas_006/analyze_benchmark.py", str(out / "benchmark")],
                         "benchmark-integrity", out, 180))
    end = snapshot_source(ROOT)
    receipt["source_verification_end"] = end
    receipt["source_unchanged"] = (start["canonical_source_clean"] and end["canonical_source_clean"]
                                    and start["source_commit"] == end["source_commit"]
                                    and start["source_tree"] == end["source_tree"]
                                    and start["canonical_inventory_sha256"] == end["canonical_inventory_sha256"])
    tests.append({"name": "exact-source-identity", "passed": bool(receipt["source_unchanged"] or args.allow_dirty),
                  "development_override": args.allow_dirty, "scope": "Committed tracked source and index before/after native execution"})
    receipt["status"] = "PASS" if all(item["passed"] for item in tests) else "FAIL"
    (out / "qualification.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"status": receipt["status"], "groups": len(tests), "receipt": str(out / "qualification.json")}))
    return 0 if receipt["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
