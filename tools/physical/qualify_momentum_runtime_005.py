"""Qualify a separately selected native momentum candidate in the actual application.

The original core and support fixtures are executed without modification. The
unpaired application controller is retained as an adverse control. A complete
record is not itself a positive physical result; required gates are explicit.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import shutil
import sys
import traceback

from native_support_qualify_005 import inspect_support_observation
from qualify import inspect_marker
from run_lab import ROOT, run_logged, sha256, source_identity
from stage_integrity import verify_stage


def write_json(path: Path, value) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-candidate", type=Path, required=True)
    parser.add_argument("--stage", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--cache", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    report = {
        "schema_version": 1,
        "mission": "ES-PHYSICAL-BACKEND-005-DELEGATED-COMPLETION-002",
        "source": source_identity(ROOT),
        "status": "RUNNING",
        "disposition": "EXPERIMENTAL_DRAFT_HOLD",
        "native_candidate_sha256": sha256(args.native_candidate),
        "evidence_class": "actual_Godot_Rapier2D_Rapier3D_headless_application",
        "owner_hardware_qualified": False,
        "original_support_angular_bound_kg_m2_s": 2.0,
        "original148_contact_free_angular_bound_kg_m2_s": 0.05,
        "original_native_angular_bound_kg_m2_s": 0.001,
        "original_native_probe": "Separately qualified; this runner does not replace its two angular oracles or gyro-disabled negative control",
        "required_failures": [],
        "cases": [],
        "original_fixture_hashes": {},
    }
    suites = [
        ("actors_support_momentum", False, 6, False),
        ("actors_support_momentum", True, 6, True),
        ("actors_support_exchange_experiment", False, 148, True),
        ("support_exchange_005", True, 102, True),
        ("actors_soak", True, 21, True),
    ]
    for name, _, _, _ in suites:
        relative = "tests/physical/" + name + ".gd"
        report["original_fixture_hashes"][relative] = sha256(ROOT / relative)
    try:
        command = [sys.executable, str(ROOT / "tools/physical/qualify.py"),
                   "--native-candidate", str(args.native_candidate.resolve()),
                   "--stage", str(args.stage.resolve()), "--output", str((args.output / "core").resolve()),
                   "--fixed-fps", "60", "--reciprocal-support"]
        if args.cache:
            command.extend(["--cache", str(args.cache.resolve())])
        core_process = run_logged(command, args.output / "core-console.log", timeout=2400)
        report["core_process"] = core_process
        core_path = args.output / "core/qualification.json"
        if not core_path.is_file():
            raise ValueError("Core application qualification did not publish its report")
        core = json.loads(core_path.read_text(encoding="utf-8"))
        core_checks = sum(row.get("result", {}).get("checks", 0) for row in core["suites"])
        report["core"] = {
            "path": "core/qualification.json", "sha256": sha256(core_path),
            "status": core["status"], "checks": core_checks,
            "native_identity": core.get("native_identity"),
            "separate_collision_suitability": core.get("collision_suitability"),
            "failures": core["failures"],
        }
        if core_process["returncode"] or core["status"] != "CORE_PASS" or core_checks != 1633:
            report["required_failures"].append("original_core1633")
        if not core.get("stage_integrity"):
            raise ValueError("Core stage did not reach authenticated native application execution")
        stage_receipt = json.loads((args.stage / "physical-stage.json").read_text(encoding="utf-8"))
        report["stage_source"] = stage_receipt["source"]
        report["native_candidate"] = stage_receipt["native_candidate"]
        report["integrity_before_support"] = verify_stage(args.stage)
        engine = core["import"]["command"][0]
        for suite, paired, expected, required_zero in suites:
            relative = "tests/physical/" + suite + ".gd"
            if sha256(args.stage / relative) != report["original_fixture_hashes"][relative]:
                raise ValueError("Staged original fixture changed: " + relative)
            label = suite + ("-reciprocal" if paired else "-original")
            argv = [engine, "--headless", "--fixed-fps", "60", "--path", str(args.stage),
                    "--script", "res://" + relative]
            if paired:
                argv.extend(["--", "--es-reciprocal-support"])
            path = args.output / (label + ".log")
            row = run_logged(argv, path, timeout=300, abort_on_script_error=True)
            row.update(suite=suite, reciprocal_support=paired, expected_checks=expected,
                       required_zero_failures=required_zero, log=path.name, sha256=sha256(path))
            log = path.read_text(encoding="utf-8", errors="replace")
            try:
                row["result"] = inspect_marker(log, suite)
                inspect_support_observation(row, log, suite, expected, False)
                row["complete"] = True
                row["required_pass"] = not required_zero or row["result"]["failures"] == 0
            except (ValueError, TypeError) as exc:
                row.update(complete=False, required_pass=False, error=str(exc))
            if not row["required_pass"]:
                report["required_failures"].append(label)
            report["cases"].append(row)
            write_json(args.output / "momentum-runtime.json", report)
            print("ES_MOMENTUM_RUNTIME005 " + json.dumps({
                "case": label, "complete": row["complete"],
                "required_pass": row["required_pass"],
                "checks": row.get("result", {}).get("checks"),
                "failures": row.get("result", {}).get("failures"),
            }), flush=True)
        report["integrity_after_support"] = verify_stage(args.stage)
        for name in ("physical-stage.json", "physical-source-files.json"):
            shutil.copy2(args.stage / name, args.output / name)
        report["status"] = "RUNTIME_REQUIRED_FAIL" if report["required_failures"] else "RUNTIME_REQUIRED_PASS"
        return 1 if report["required_failures"] else 0
    except Exception as exc:
        report.update(status="INCOMPLETE", error=str(exc), traceback=traceback.format_exc())
        print(report["traceback"], flush=True)
        return 2
    finally:
        write_json(args.output / "momentum-runtime.json", report)


if __name__ == "__main__":
    raise SystemExit(main())
