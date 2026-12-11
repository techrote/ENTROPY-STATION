"""Replay original198/990 from a frozen four-role native artifact, without rebuilding its wrapper."""
from __future__ import annotations
import argparse
import json
from pathlib import Path, PurePosixPath
import subprocess
import sys
import zipfile

from install_dependencies import sha256
from native_momentum_binding_005 import authenticate_binding
from native_collision_campaign_005 import ORIGINAL_INSTRUMENTS, write_json, archive_sources
from native_collision_derivation_005 import DERIVATIONS
from run_lab import ROOT, source_identity


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", type=Path, required=True)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--baseline", choices=("d021","d047"), default="d021")
    parser.add_argument("--experimental-derivation", choices=DERIVATIONS, default="none")
    parser.add_argument("--extra-cohorts", action="store_true", help="Run original phase1080, additional capsule720 and rigid-frame960 on the same native binary")
    parser.add_argument("--ccd-momentum-transport", action="store_true", help="Compose independently qualified spin donor after collision patches, before actual source inventory")
    parser.add_argument("--progress-cohort", action="store_true", help="Run separate72/504 common-velocity contact progress cases")
    args = parser.parse_args()
    upstream, root = args.upstream.resolve(), args.root.resolve()
    if root == ROOT or root.is_relative_to(ROOT) or ROOT.is_relative_to(root):
        raise ValueError("Bound replay work must be outside checkout")
    if root.exists() and any(root.iterdir()):
        raise ValueError("Bound replay evidence is immutable")
    evidence = root / "evidence"
    evidence.mkdir(parents=True)
    report = {"schema_version":1, "status":"INCOMPLETE", "source":source_identity(ROOT),
              "scope":"Exact-source original198/990 and metadata-only feature audit; no wrapper rebuild, selector patch or new actual Godot run",
              "upstream_workflow_run":48835327565,
              "upstream_workflow_source":"783194e1d51a4d90044822ea941452f90aaadaa8",
              "physical_source_equal_to":"bf0f6e15d832aac19f76c39a9f5760a8ac40b807",
              "experimental_derivation":args.experimental_derivation,
              "ccd_momentum_transport":args.ccd_momentum_transport,
              "disposition":"EXPERIMENTAL_DRAFT_HOLD", "commands":[]}
    if args.baseline == "d047":
        report.update(upstream_workflow_run=48858806038,
            upstream_workflow_source="66acdfbf22240e1f3ab88556cea5fd73db5d6397",
            physical_source_equal_to="acad51dde37f5440f823df06dad2811389b353e2")
    try:
        for name, expected in ORIGINAL_INSTRUMENTS.items():
            if sha256(ROOT / "tools/physical" / name) != expected:
                raise RuntimeError("Original collision instrument changed: " + name)
        archive, record = upstream / "native-source-work.zip", upstream / "native-source-work.json"
        archive_record = json.loads(record.read_text())
        if archive_record["source_commit"] != report["upstream_workflow_source"] or archive_record["physical_source_equal_to"] != report["physical_source_equal_to"]:
            raise RuntimeError("Upstream source differs from selected frozen baseline")
        if archive.stat().st_size != archive_record["archive_bytes"] or sha256(archive) != archive_record["archive_sha256"]:
            raise RuntimeError("Upstream source archive identity mismatch")
        source = root / "upstream-source"
        source.mkdir()
        with zipfile.ZipFile(archive) as z:
            for item in z.infolist():
                path = PurePosixPath(item.filename)
                if path.is_absolute() or ".." in path.parts or not path.parts or path.parts[0] not in ("wrapper", "sources"):
                    raise RuntimeError("Unexpected native archive path")
                if ((item.external_attr >> 16) & 0o170000) == 0o120000:
                    raise RuntimeError("Native source archive contains a symlink")
                destination = source.joinpath(*path.parts)
                destination.parent.mkdir(parents=True, exist_ok=True)
                if not item.is_dir(): destination.write_bytes(z.read(item))
        manifest = upstream / "native/native-candidate.json"
        binding = authenticate_binding(manifest, source)
        for name in ("manifest_sha256", "build_receipt_sha256", "source_inventory_sha256"):
            if archive_record["binding"][name] != binding["receipt"][name]:
                raise RuntimeError("Archived binding differs from four native libraries: " + name)
        report["upstream_source_archive"] = archive_record
        report["native_binding"] = binding["receipt"]
        if args.experimental_derivation != "none" or args.ccd_momentum_transport:
            report["baseline_native_binding"] = report.pop("native_binding")
            report["scope"] = "Explicit standalone collision derivative of authenticated selected baseline native source; original input libraries unchanged and not claimed to contain the derivative"
        (evidence / "upstream-native-source-work.json").write_bytes(record.read_bytes())
        command = [sys.executable, str(ROOT / "tools/physical/native_collision_operational_005.py"),
            "--mode", binding["build"]["mode"], "--cohort", "operational", "--native-candidate", str(manifest),
            "--native-source-work", str(source), "--work", str(root / "operational-work"),
            "--output", str(evidence / "operational"), "--target", str(root / "target"),
            "--cache", str(root / "cache"), "--jobs", str(args.jobs)]
        if args.experimental_derivation != "none":
            command += ["--experimental-derivation", args.experimental_derivation]
        if args.ccd_momentum_transport:
            command += ["--ccd-momentum-transport"]
        with (evidence / "operational-driver.log").open("w", encoding="utf-8") as log:
            code = subprocess.call(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
        report["commands"].append({"command":command, "actual_exit":code})
        path = evidence / "operational/operational-observations.json"
        result = json.loads(path.read_text()) if path.is_file() else {}
        if code not in (0,1) or result.get("status") not in ("COMPLETE_ADVERSE", "COMPLETE_BOUNDED_PASS") or (result.get("scenario_count"), result.get("checks")) != (198,990):
            raise RuntimeError("Incomplete exact-source original198/990 population")
        report["original_advanced_operational"] = {key:result[key] for key in
            ("status", "scenario_count", "checks", "failures", "incoming_control_failures", "raw_sha256", "build_receipt_sha256")}
        report["original_advanced_operational"]["test_name"] = "original198-scenario advanced operational collision cohort"
        if "normal_cache_observations" in result:
            report["normal_cache_observations"] = result["normal_cache_observations"]
        if "safe_continuation_observations" in result:
            report["safe_continuation_observations"] = result["safe_continuation_observations"]
        if "interval_admission_observations" in result:
            report["interval_admission_observations"] = result["interval_admission_observations"]
        if "geometry_axis_observations" in result:
            report["geometry_axis_observations"]=result["geometry_axis_observations"]
        if args.extra_cohorts:
            from native_collision_extra_cohorts_005 import run_additional_cohorts
            report["additional_cohorts"] = run_additional_cohorts(root / "operational-work", evidence / "operational", evidence / "additional")
            from native_collision_derived_geometry_005 import run_derived_geometry
            report["independent_geometry_and_discovery"] = run_derived_geometry(root / "operational-work",evidence / "operational",evidence / "geometry",root / "target",args.jobs)
        if args.progress_cohort:
            from native_collision_progress_005 import run_progress
            report["additional_contact_progress"] = run_progress(root / "operational-work",evidence / "operational",evidence / "progress")
        if args.experimental_derivation != "none" or args.ccd_momentum_transport:
            report["actual_derived_source_archive"] = archive_sources(root / "operational-work", evidence)
            from native_collision_derived_momentum_005 import run_original_momentum
            report["original_synchronized_momentum120"] = run_original_momentum(root / "operational-work",
                evidence / "operational", evidence / "original120", root / "target", args.jobs)
        if "continuation-v3" in args.experimental_derivation or "continuation-v4" in args.experimental_derivation or "continuation-v5" in args.experimental_derivation:
            from native_continuation_contract_005 import run_contracts
            report["additional_prefix_query_contracts"] = run_contracts(root / "operational-work",evidence / "operational",evidence / "query-contract",root / "target",args.jobs)
        command = [sys.executable, str(ROOT / "tools/physical/audit_native_wrapper_features_005.py"),
            "--native-candidate", str(manifest), "--native-source-work", str(source),
            "--oracle-build", str(upstream / "native-oracle/momentum-build.json"),
            "--work", str(root / "feature-audit-work"), "--output", str(evidence / "feature-audit")]
        with (evidence / "feature-audit-driver.log").open("w", encoding="utf-8") as log:
            code = subprocess.call(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
        report["commands"].append({"command":command, "actual_exit":code})
        audit_path = evidence / "feature-audit/native-wrapper-feature-audit.json"
        audit = json.loads(audit_path.read_text()) if audit_path.is_file() else {}
        report["resolved_wrapper_features"] = {"status":audit.get("status"), "receipt_sha256":sha256(audit_path) if audit_path.exists() else None}
        if code != 0 or audit.get("status") != "RESOLVED_FEATURE_UNION_MATCH":
            raise RuntimeError("Relocated actual wrapper feature audit failed")
        authenticate_binding(manifest, source)
        report["status"] = "COMPLETE_BOUND_ORIGINAL_COHORT_FOR_REVIEW" if args.experimental_derivation == "none" and not args.ccd_momentum_transport else "COMPLETE_DERIVED_ORIGINAL_COHORTS_FOR_REVIEW"
        return 0
    except Exception as error:
        report["failure"] = type(error).__name__ + ": " + str(error)
        return 2
    finally:
        write_json(evidence / "bound-replay.json", report)
        print(json.dumps({key:report.get(key) for key in ("status", "failure", "experimental_derivation", "ccd_momentum_transport", "original_advanced_operational", "original_synchronized_momentum120", "additional_cohorts", "independent_geometry_and_discovery", "normal_cache_observations", "safe_continuation_observations", "resolved_wrapper_features")}), flush=True)


if __name__ == "__main__":
    raise SystemExit(main())
