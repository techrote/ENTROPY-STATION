#!/usr/bin/env python3
"""Stage two exact ES-003 files outside the product and qualify runtime FX intake.

No donor solver is committed to the product. The staged project is deleted after
qualification; exact Git blob identities, SHA256s, runtime data and logs remain.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "presentation/exhibition"))
from run_checks import run
from source_identity import snapshot_source

DONOR_COMMIT = "12ad0396b05654d37366b87aebfe781201632dbc"
DONOR_FILES = {
    "simulation/habitat/habitat_simulation.gd": "a955a1bf49b18ba9a210a849320cd08f4b3f7edc",
    "simulation/habitat/gas_physics.gd": "6a08e7eae4d115eaa44368b7913a085ffac52469",
}
PROBE_PATH = "tests/visual/fx_actual_habitat_boundary.gd"


def git(*arguments: str) -> bytes:
    return subprocess.check_output(["git", *arguments], cwd=ROOT, timeout=120)


def exact_blob(revision: str, path: str, expected: str | None = None) -> tuple[bytes, str]:
    observed = git("rev-parse", revision + ":" + path).decode("ascii").strip()
    if expected and observed != expected:
        raise ValueError("Pinned donor Git blob disagrees: " + path)
    data = git("cat-file", "blob", observed)
    derived = hashlib.sha1(b"blob " + str(len(data)).encode("ascii") + b"\0" + data).hexdigest()
    if derived != observed:
        raise ValueError("Exact Git object authentication failed: " + path)
    return data, observed


def stage_file(stage: Path, path: str, data: bytes, kind: str, commit: str | None, blob: str | None) -> dict:
    target = stage / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(data)
    return {"path": path, "kind": kind, "source_commit": commit, "git_blob": blob,
            "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("ES_GODOT", "godot"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    before = snapshot_source(ROOT)
    receipt = {
        "schema_version": 1, "source_commit": before["source_commit"], "source_tree": before["source_tree"],
        "source_verification_start": before, "donor_commit": DONOR_COMMIT,
        "evidence_kind": "actual_sibling_runtime_data_boundary_headless", "tests": [],
        "cumulative_gameplay_integration_qualified": False, "physical_body_integration_qualified": False,
        "hardware_performance_acceptance": "NOT_CLAIMED", "donor_solver_imported_into_product": False
    }
    tests = receipt["tests"]
    try:
        if not before["canonical_source_clean"]:
            raise ValueError("Product source must be clean before exact staging")
        resolved = git("rev-parse", "--verify", DONOR_COMMIT + "^{commit}").decode("ascii").strip()
        if resolved != DONOR_COMMIT:
            raise ValueError("Pinned donor commit is unavailable; fetch its exact revision before running")
        with tempfile.TemporaryDirectory(prefix="es-habitat-fx-boundary-") as directory:
            stage = Path(directory).resolve()
            if stage.is_relative_to(ROOT):
                raise ValueError("Temporary donor project must remain outside the product checkout")
            files = []
            for path, expected in DONOR_FILES.items():
                data, blob = exact_blob(DONOR_COMMIT, path, expected)
                files.append(stage_file(stage, path, data, "authenticated_donor", DONOR_COMMIT, blob))
            owned = git("ls-tree", "-r", "--name-only", "HEAD", "presentation/fx").decode("utf-8").splitlines()
            owned = [path for path in owned if path.endswith((".gd", ".gdshader"))]
            if not 1 <= len(owned) <= 32:
                raise ValueError("Unexpected product FX dependency count")
            for path in owned + [PROBE_PATH]:
                data, blob = exact_blob("HEAD", path)
                files.append(stage_file(stage, path, data, "product", before["source_commit"], blob))
            project = ('config_version=5\n\n[application]\nconfig/name="ES actual sibling data boundary"\n'
                       '\n[display]\nwindow/size/viewport_width=64\nwindow/size/viewport_height=64\n'
                       '\n[rendering]\nrenderer/rendering_method="forward_plus"\n').encode("utf-8")
            files.append(stage_file(stage, "project.godot", project, "generated_minimal_project", None, None))
            identity = {"schema_version":1, "source_commit":before["source_commit"], "source_tree":before["source_tree"],
                        "donor_commit":DONOR_COMMIT, "files":files, "donor_file_count":len(DONOR_FILES),
                        "isolation":"Temporary project outside the product checkout; two donor dependencies only.",
                        "donor_solver_imported_into_product":False}
            (stage/"STAGING_IDENTITY.json").write_text(json.dumps(identity,indent=2)+"\n",encoding="utf-8")
            (out/"staging_identity.json").write_text(json.dumps(identity,indent=2)+"\n",encoding="utf-8")
            command = [args.godot,"--headless","--audio-driver","Dummy","--path",stage.as_posix()]
            tests.append(run(command+["--editor","--import"],"staged-import",out,180))
            tests.append(run(command+["--script","res://"+PROBE_PATH,"--","--output="+(out/"runtime").as_posix()],
                             "actual-habitat-boundary",out,180))
            untouched = all(hashlib.sha256((stage/f["path"]).read_bytes()).hexdigest() == f["sha256"] for f in files)
            tests.append({"name":"authenticated-staged-bytes-unchanged","passed":untouched})
            observed = json.loads((out/"runtime/actual_habitat_boundary.json").read_text(encoding="utf-8"))
            tests.append({"name":"runtime-receipt-scope","passed":observed["status"]=="PASS" and
                          observed["evidence_kind"]=="actual_sibling_runtime_data_boundary_headless" and
                          observed["display_server"]=="headless" and
                          not observed["cumulative_gameplay_integration_qualified"] and
                          not observed["physical_body_integration_qualified"],
                          "check_count":observed["check_count"]})
        receipt["temporary_donor_project_removed"] = not Path(directory).exists()
        tests.append({"name":"temporary-donor-retirement","passed":receipt["temporary_donor_project_removed"]})
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as exc:
        tests.append({"name":"isolated-runtime-staging","passed":False,"error":str(exc)})
    after = snapshot_source(ROOT)
    receipt["source_verification_end"] = after
    tests.append({"name":"product-source-unchanged","passed":before["canonical_source_clean"] and
                  after["canonical_source_clean"] and before["source_commit"]==after["source_commit"] and
                  before["source_tree"]==after["source_tree"] and
                  before["canonical_inventory_sha256"]==after["canonical_inventory_sha256"]})
    receipt["status"] = "PASS" if all(test["passed"] for test in tests) else "FAIL"
    (out/"qualification.json").write_text(json.dumps(receipt,indent=2)+"\n",encoding="utf-8")
    print(json.dumps({"status":receipt["status"],"source_commit":receipt["source_commit"],
                      "donor_commit":DONOR_COMMIT,"scope":receipt["evidence_kind"],"output":str(out)}))
    return 0 if receipt["status"]=="PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
