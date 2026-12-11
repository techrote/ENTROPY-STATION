"""Re-authenticate retained CI evaluators without relabelling historical tests.

Inputs are GitHub artifact metadata and a local JSON mapping artifact IDs to
downloaded artifact ZIP paths. Each outer ZIP, native library, source witness,
portable archive and complete portable manifest is verified independently.
Optionally replay the actual Linux exported smoke from a fresh path with spaces.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import tempfile
import zipfile


def digest(stream):
    h = hashlib.sha256()
    size = 0
    while chunk := stream.read(1024 * 1024):
        h.update(chunk)
        size += len(chunk)
    return h.hexdigest(), size


def checked_member(archive, name, expected):
    with archive.open(name) as stream:
        actual, size = digest(stream)
    assert actual == expected["sha256"], (name, actual, expected["sha256"])
    if "bytes" in expected:
        assert size == expected["bytes"], (name, size, expected["bytes"])
    return {"path": name, "sha256": actual, "bytes": size}


def unique_name(archive, suffix):
    names = [name for name in archive.namelist() if name.endswith(suffix)]
    assert len(names) == 1, (suffix, names)
    return names[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--metadata", type=Path, required=True)
    parser.add_argument("--archives", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--replay-linux", action="store_true")
    parser.add_argument("--scratch", type=Path)
    args = parser.parse_args()
    metadata = json.loads(args.metadata.read_text())
    local = json.loads(args.archives.read_text())
    args.output.mkdir(parents=True, exist_ok=True)
    result = {"schema_version": 1, "recorded_utc": datetime.now(timezone.utc).isoformat(),
              "status": "RUNNING", "disposition": "EXPERIMENTAL_DRAFT_HOLD",
              "fresh_evidence": "Retained artifact byte authentication and optional Linux exported smoke only",
              "historical_application_suites_rerun": False,
              "owner_hardware_acceptance": "NOT_RUN", "evaluators": []}
    try:
        for item in metadata["artifacts"]:
            artifact_id = str(item["id"])
            archive_path = Path(local[artifact_id])
            with archive_path.open("rb") as stream:
                actual, size = digest(stream)
            assert actual == item["digest"].removeprefix("sha256:"), artifact_id
            assert size == item["size_in_bytes"], artifact_id
            row = {"artifact_id": item["id"], "artifact_name": item["name"],
                   "artifact_sha256": actual, "artifact_bytes": size,
                   "run_id": item["workflow_run"]["id"],
                   "source_commit": item["workflow_run"]["head_sha"],
                   "artifact_url": "https://github.com/techrote/ENTROPY-STATION/actions/runs/" +
                       str(item["workflow_run"]["id"]) + "/artifacts/" + artifact_id,
                   "fresh_authentication": "RUNNING"}
            with zipfile.ZipFile(archive_path) as archive:
                native_name = unique_name(archive, "native/native-candidate.json")
                native_prefix = native_name.removesuffix("native-candidate.json")
                native = json.loads(archive.read(native_name))
                native_sha = hashlib.sha256(archive.read(native_name)).hexdigest()
                build_record = checked_member(archive, native_prefix + native["build_receipt"]["path"], native["build_receipt"])
                libraries = [checked_member(archive, native_prefix + entry["path"], entry) for entry in native["files"]]
                witnesses = [checked_member(archive, native_prefix + entry["path"], entry) for entry in native["source_files"]]
                export_name = unique_name(archive, "portable/export-qualification.json")
                export = json.loads(archive.read(export_name))
                portable_name = unique_name(archive, export["archive"]["file"])
                portable_record = checked_member(archive, portable_name, export["archive"])
                assert export["source"]["commit"] == row["source_commit"]
                app_names = [n for n in archive.namelist() if n.endswith(("application/qualification.json", "candidate/qualification.json"))]
                assert len(app_names) == 1
                app = json.loads(archive.read(app_names[0]))
                assert app["source"]["commit"] == row["source_commit"]
                matrix_names = [n for n in archive.namelist() if n.endswith("matrix/collision005-qualification.json")]
                matrix = json.loads(archive.read(matrix_names[0])) if matrix_names else None
                additional = set(app.get("additional_compatibility_suites", []))
                row.update(platform=export["platform"], engine=export["engine"], source_tree=export["source"]["tree"],
                           source_content_sha256=export["source"]["content_sha256"],
                           candidate_id=native["candidate_id"], runtime_version=native["runtime_version"],
                           native_manifest_sha256=native_sha, native_build=build_record,
                           native_libraries=libraries, native_source_witnesses_verified=len(witnesses),
                           historical_application={"status": app["status"],
                               "core_checks": sum(x["result"]["checks"] for x in app["suites"] if x["suite"] not in additional),
                               "core_failures": sum(x["result"]["failures"] for x in app["suites"] if x["suite"] not in additional),
                               "additional_checks": sum(x["result"]["checks"] for x in app["suites"] if x["suite"] in additional),
                               "native_identity": [{k: x["result"].get(k) for k in ("identity_scope", "checks", "failures", "version_2d", "version_3d")} for x in app.get("native_identity", [])],
                               "adverse_collision": {k: app["collision_probe"]["result"].get(k) for k in ("checks", "failures")}},
                           historical_full_collision_matrix={k: matrix.get(k) for k in ("status", "checks", "failures")} if matrix else None,
                           historical_export={"status": export["status"], "result": export["exported_result"],
                               "extracted_path_contains_spaces": export["extracted_path_contains_spaces"]},
                           portable_archive=portable_record)
                with tempfile.TemporaryDirectory(prefix="es005 fresh extracted ", dir=args.scratch) as temporary:
                    temporary_path = Path(temporary)
                    portable = temporary_path / "portable.zip"
                    with archive.open(portable_name) as src, portable.open("wb") as dst:
                        shutil.copyfileobj(src, dst, 1024 * 1024)
                    with zipfile.ZipFile(portable) as package:
                        manifest_name = unique_name(package, "/MANIFEST.json")
                        prefix = manifest_name.removesuffix("MANIFEST.json")
                        manifest = json.loads(package.read(manifest_name))
                        assert manifest["source"]["commit"] == row["source_commit"]
                        assert manifest["source"]["tree"] == row["source_tree"]
                        payload = [checked_member(package, prefix + name, entry) for name, entry in manifest["files"].items()]
                        row["portable_payload_files_verified"] = len(payload)
                        row["portable_executable_and_libraries"] = [x for x in payload if x["path"].endswith((".exe", ".x86_64", ".so", ".dll", ".pck"))]
                        row["launchers"] = [n for n in package.namelist() if n.endswith((".bat", ".sh")) and "/notices/" not in n]
                        if args.replay_linux and export["platform"] == "linux":
                            for member in package.infolist():
                                parts = PurePosixPath(member.filename)
                                assert not parts.is_absolute() and ".." not in parts.parts
                                package.extract(member, temporary_path)
                            root = temporary_path / prefix
                            executable = root / "EntropyStation.x86_64"
                            executable.chmod(executable.stat().st_mode | 0o111)
                            command = [str(executable), "--headless", "--fixed-fps", "60", "--", "--physical-export-smoke"]
                            completed = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
                            log_name = artifact_id + "-fresh-export.log"
                            (args.output / log_name).write_bytes(completed.stdout)
                            text = completed.stdout.decode("utf-8", errors="replace")
                            markers = [json.loads(line.split(" ", 1)[1]) for line in text.splitlines() if line.startswith("ES_EXPORTED_RESULT ")]
                            if not markers:
                                markers = [json.loads(line.split(" ", 1)[1]) for line in text.splitlines() if line.startswith("ES_PHYSICAL_RESULT ") and '"export"' in line]
                            row["fresh_linux_export"] = {"returncode": completed.returncode, "log": log_name,
                                "path_contains_spaces": " " in str(root), "command": command,
                                "result": markers[-1] if markers else None}
                            assert completed.returncode == 0, log_name
                            assert markers and markers[-1]["checks"] == 6 and markers[-1]["failures"] == 0, log_name
                row["fresh_authentication"] = "PASS"
                result["evaluators"].append(row)
                (args.output / "authentication.json").write_text(json.dumps(result, indent=2) + "\n")
                print(json.dumps({"artifact_id": item["id"], "authenticated": True, "platform": row["platform"],
                                  "payload_files": row["portable_payload_files_verified"], "candidate": native["candidate_id"]}), flush=True)
        result["status"] = "PASS"
    finally:
        (args.output / "authentication.json").write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    main()
