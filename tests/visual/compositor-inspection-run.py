"""Bounded, error-aware source-matched diagnostic and fractional-motion witnesses."""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import platform
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "presentation" / "exhibition"))
from run_checks import run
from source_identity import snapshot_source

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    receipt = {"suite": "inspection-and-motion", "host": platform.platform(),
               "target_hardware_acceptance": "NOT_QUALIFIED", "tests": []}
    receipt["source_start"] = snapshot_source(ROOT)
    receipt["godot_version"] = subprocess.check_output([args.godot, "--version"], text=True).strip()
    headless = [args.godot, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT)]
    manifests = sorted(ROOT.glob("content/architecture/*/environment.json"))
    donor = ROOT / "content" / "architecture" / "donor_fossil_exchange"
    if donor.is_dir():
        manifests.extend([donor / "intact.json", donor / "breached.json"])
    preset = [sys.executable, "addons/entropy_authoring/apply_import_presets.py", "--project", str(ROOT)]
    paths = [str(path) for path in manifests]
    receipt["tests"].append(run(preset + ["--output", str(output / "import-presets-before.json")] + paths,
                                "import-presets-apply", output))
    receipt["tests"].append(run(headless + ["--editor", "--import"], "import", output, 360))
    receipt["tests"].append(run(preset + ["--check", "--output", str(output / "import-presets-after.json")] + paths,
                                "import-presets-check", output))
    env = os.environ.copy()
    env["ES_VISUAL_EVIDENCE_DIR"] = str(output / "inspection")
    receipt["tests"].append(run(headless + ["--script", "tests/visual/compositor-inspection-smoke.gd"],
                                "inspection-lifecycle", output, 240, env))
    display = [args.godot, "--audio-driver", "Dummy", "--path", str(ROOT),
               "--rendering-method", "forward_plus", "--rendering-driver", "vulkan"]
    receipt["tests"].append(run(display + ["--resolution", "960x540", "--script",
                                "tests/visual/compositor-inspection-render.gd"],
                                "inspection-render", output, 240, env))
    motion_env = env.copy()
    motion_env["ES_VISUAL_EVIDENCE_DIR"] = str(output / "motion")
    receipt["tests"].append(run(display + ["--resolution", "1920x1080", "--script",
                                "tests/visual/compositor-motion-render.gd"],
                                "motion-render", output, 240, motion_env))
    receipt["source_end"] = snapshot_source(ROOT)
    before, after = receipt["source_start"], receipt["source_end"]
    unchanged = (before["canonical_source_clean"] and after["canonical_source_clean"]
                 and before["source_commit"] == after["source_commit"]
                 and before["source_tree"] == after["source_tree"]
                 and before["canonical_inventory_sha256"] == after["canonical_inventory_sha256"])
    receipt["tests"].append({"name": "source-identity", "passed": unchanged})
    receipt["status"] = "PASS" if all(test["passed"] for test in receipt["tests"]) else "FAIL"
    (output / "qualification.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"status": receipt["status"], "receipt": str(output / "qualification.json")}))
    return 0 if receipt["status"] == "PASS" else 1

if __name__ == "__main__":
    raise SystemExit(main())
