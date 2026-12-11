"""The admission gate must catch real content/index changes even when status hides them."""
from __future__ import annotations
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("es_source_identity", ROOT / "presentation/exhibition/source_identity.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

class SourceContentTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="es-source-content-")
        self.root = Path(self.temporary.name)
        self.git("init", "-q")
        self.git("config", "user.name", "Source Gate Fixture")
        self.git("config", "user.email", "source-gate@example.invalid")
        self.git("config", "core.autocrlf", "false")
        (self.root / ".gitattributes").write_text("*.gd text eol=lf\n*.import text eol=lf\n*.txt text\n*.bin binary\n")
        (self.root / "actor.gd").write_bytes(b"extends Node3D\n")
        (self.root / "metadata.import").write_bytes(b"[params]\ncompress/mode=0\n")
        (self.root / "notes.txt").write_bytes(b"one\ntwo\n")
        (self.root / "pixels.bin").write_bytes(bytes([0, 10, 13, 255]))
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")

    def tearDown(self):
        self.temporary.cleanup()

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, stderr=subprocess.STDOUT)

    def test_clean_and_identical_metadata_rewrite(self):
        before = module.snapshot_source(self.root)
        self.assertTrue(before["canonical_source_clean"])
        original = (self.root / "metadata.import").read_bytes()
        (self.root / "metadata.import").write_bytes(original)
        after = module.snapshot_source(self.root)
        self.assertTrue(after["canonical_source_clean"])
        self.assertEqual(before["canonical_inventory_sha256"], after["canonical_inventory_sha256"])

    def test_assume_unchanged_cannot_hide_real_source_edit(self):
        self.git("update-index", "--assume-unchanged", "actor.gd")
        (self.root / "actor.gd").write_bytes(b"extends Node3D\nvar changed = true\n")
        self.assertEqual(self.git("status", "--porcelain", "--untracked-files=no").strip(), b"")
        result = module.snapshot_source(self.root)
        self.assertFalse(result["canonical_source_clean"])
        self.assertEqual([item["path"] for item in result["working_content_mismatches"]], ["actor.gd"])

    def test_staged_edit_is_rejected_even_after_working_file_restored(self):
        original = (self.root / "actor.gd").read_bytes()
        (self.root / "actor.gd").write_bytes(original + b"var changed = true\n")
        self.git("add", "actor.gd")
        (self.root / "actor.gd").write_bytes(original)
        result = module.snapshot_source(self.root)
        self.assertFalse(result["canonical_source_clean"])
        self.assertEqual(result["working_content_mismatches"], [])
        self.assertIn("actor.gd", result["index_changes"])

    def test_text_normalization_does_not_normalize_binary_assets(self):
        (self.root / "notes.txt").write_bytes(b"one\r\ntwo\r\n")
        self.assertTrue(module.snapshot_source(self.root)["canonical_source_clean"])
        (self.root / "pixels.bin").write_bytes(bytes([0, 13, 10, 13, 255]))
        result = module.snapshot_source(self.root)
        self.assertFalse(result["canonical_source_clean"])
        self.assertEqual([item["path"] for item in result["working_content_mismatches"]], ["pixels.bin"])

    def test_deleted_source_is_rejected(self):
        (self.root / "actor.gd").unlink()
        result = module.snapshot_source(self.root)
        self.assertFalse(result["canonical_source_clean"])
        self.assertEqual(result["working_content_mismatches"][0]["path"], "actor.gd")

if __name__ == "__main__":
    unittest.main(verbosity=2)
