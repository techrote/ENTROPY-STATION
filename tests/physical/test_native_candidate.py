"""Research native substitution must preserve stock attribution and fail closed."""
from __future__ import annotations
import json
from pathlib import Path
import platform
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/physical"))
from native_candidate import digest, destination, install_candidate, verify_native_override
from package_evaluator import namespace_export_libraries
from stage_integrity import verify_stage, StageIntegrityError


class NativeCandidateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.stage = self.root / "stage"
        self.package = self.root / "package"
        self.stage.mkdir()
        self.package.mkdir()
        self.host = {"Linux": "linux", "Windows": "windows"}[platform.system()]
        self.engine = self.root / "engine"
        self.engine.write_bytes(b"verified fake editor; not executed")
        self.write(self.stage / "project.godot", b"[application]\n")
        self.json(self.stage / "physical-source-files.json", {"project.godot": digest(self.stage / "project.godot")})
        self.receipt = {"schema_version": 1, "engine_version": "4.8-stable",
                        "source": {"commit": "fixture", "tree": "fixture", "file_count": 1,
                                   "content_sha256": digest(self.stage / "physical-source-files.json")},
                        "dependencies": {"host": self.host, "engine_path": str(self.engine),
                                         "engine_binary_sha256": digest(self.engine), "installed_files": []}}
        files = []
        for dimension in ("2d", "3d"):
            descriptor = "addons/godot-rapier" + dimension + "/godot-rapier" + dimension + ".gdextension"
            data = b'[configuration]\nentry_symbol="test"\n'
            self.write(self.stage / descriptor, data)
            self.receipt["dependencies"]["installed_files"].append({"path": descriptor, "sha256": digest(self.stage / descriptor), "bytes": len(data)})
            for role in ("runtime", "editor"):
                dest = destination(dimension, role, self.host)
                self.write(self.stage / dest, ("stock:" + dimension + role).encode())
                self.receipt["dependencies"]["installed_files"].append({"path": dest, "sha256": digest(self.stage / dest), "bytes": (self.stage / dest).stat().st_size})
                source = self.package / (dimension + "-" + role + ".native")
                source.write_bytes(("candidate:" + dimension + role).encode())
                files.append({"dimension": dimension, "role": role, "path": source.name, "sha256": digest(source), "bytes": source.stat().st_size})
        self.json(self.package / "build.json", {"scope": "fixture never executed"})
        self.write(self.package / "source.patch", b"fixture source patch\n")
        self.manifest = {"schema_version": 1, "candidate_id": "fixture-005", "engine_version": "4.8-stable",
                         "platform": self.host, "runtime_version": "0.36.1-fixture", "disposition": "EXPERIMENTAL_DRAFT_HOLD",
                         "build_receipt": {"path": "build.json", "sha256": digest(self.package / "build.json")},
                         "files": files, "source_files": [{"path": "source.patch", "sha256": digest(self.package / "source.patch"), "bytes": 21}]}
        self.json(self.package / "candidate.json", self.manifest)
        self.json(self.stage / "physical-stage.json", self.receipt)

    def write(self, path, data):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def json(self, path, data):
        self.write(path, (json.dumps(data) + "\n").encode())

    def install(self):
        self.receipt["native_candidate"] = install_candidate(self.stage, self.receipt["dependencies"], "4.8-stable", self.package / "candidate.json")
        self.json(self.stage / "physical-stage.json", self.receipt)

    def test_stock_receipt_is_retained_while_candidate_bytes_are_verified(self):
        stock = json.dumps(self.receipt["dependencies"], sort_keys=True)
        self.install()
        self.assertEqual(stock, json.dumps(self.receipt["dependencies"], sort_keys=True))
        result = verify_stage(self.stage)
        self.assertEqual(result["native_candidate_libraries_verified"], 4)

    def test_invalid_last_binary_cannot_partially_install(self):
        (self.package / self.manifest["files"][-1]["path"]).write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
            self.install()
        self.assertTrue(verify_stage(self.stage)["accepted"])

    def test_candidate_must_supply_editor_libraries_in_both_dimensions(self):
        self.manifest["files"].pop()
        self.json(self.package / "candidate.json", self.manifest)
        with self.assertRaisesRegex(ValueError, "separate runtime/editor"):
            self.install()

    def test_wrong_engine_is_rejected(self):
        self.manifest["engine_version"] = "4.7.2-stable"
        self.json(self.package / "candidate.json", self.manifest)
        with self.assertRaisesRegex(ValueError, "engine/platform"):
            self.install()

    def test_changed_candidate_binary_is_rejected(self):
        self.install()
        path = self.stage / self.receipt["native_candidate"]["files"][0]["path"]
        path.write_bytes(b"modified native")
        with self.assertRaisesRegex(StageIntegrityError, "Dependency hash mismatch"):
            verify_stage(self.stage)

    def test_changed_build_receipt_is_rejected(self):
        self.install()
        (self.stage / "native-candidate-build.json").write_text("{}")
        with self.assertRaisesRegex(StageIntegrityError, "Native candidate provenance"):
            verify_stage(self.stage)

    def test_changed_corresponding_source_is_rejected(self):
        self.install()
        (self.stage / "native-candidate-sources/source.patch").write_bytes(b"other source")
        with self.assertRaisesRegex(StageIntegrityError, "Native candidate provenance"):
            verify_stage(self.stage)

    def test_export_namespacing_preserves_candidate_not_stock_hash(self):
        self.install()
        namespace_export_libraries(self.stage, self.receipt["dependencies"])
        result = verify_stage(self.stage)
        self.assertEqual(result["native_libraries_renamed"], 4)
        self.assertEqual(result["native_candidate_libraries_verified"], 4)


if __name__ == "__main__":
    unittest.main()
