"""Adversarial SOURCE import transformation checks; no Godot execution fixtures."""
from __future__ import annotations

import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


def module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


BASE = module("existing_stage_fixture", ROOT / "tests/physical/test_stage_integrity.py")
IMPORTS = module("source_texture_imports", ROOT / "tools/physical/source_texture_imports.py")


class SourceTextureImports(unittest.TestCase):
    def setUp(self) -> None:
        self.fixture = BASE.StageIntegrityFixtures("test_fresh_stage_is_bound_to_source_and_dependencies")
        self.fixture.setUp()
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.enable_schema_two()
        self.stage = self.fixture.stage
        self.relative = "content/architecture/biomechanical_vault/architecture.png.import"
        self.image = self.relative.removesuffix(".import")
        # The source checkout may use CRLF on Windows. This fixture starts
        # with canonical LF so generated() performs exactly one conversion;
        # production policy still receives and authenticates the actual bytes.
        self.original = (ROOT / self.relative).read_bytes().replace(b"\r\n", b"\n")
        self.fixture.write(self.relative, self.original)
        self.fixture.write(self.image, b"\x89PNG\r\n\x1a\noriginal image fixture; never decoded")
        for name in (self.relative, self.image):
            self.fixture.manifest[name] = self.sha((self.stage / name).read_bytes())
        encoded = (json.dumps(self.fixture.manifest, sort_keys=True, separators=(",", ":")) + "\n").encode()
        self.fixture.write("physical-source-files.json", encoded)
        self.fixture.receipt["source"].update(content_sha256=self.sha(encoded), file_count=len(self.fixture.manifest))
        self.fixture.write_receipt()
        self.manifest_bytes = encoded
        self.diagnostics = self.fixture.root / "output/source-import-diagnostics.json"
        IMPORTS.capture_source_import_originals(self.stage)

    @staticmethod
    def sha(data: bytes) -> str:
        return hashlib.sha256(data).hexdigest()

    def generated(self) -> bytes:
        return self.original.replace(b"\n", b"\r\n")

    def record(self, data: bytes | None = None) -> dict:
        if data is not None:
            self.fixture.write(self.relative, data)
        return IMPORTS.record_source_import_metadata(self.stage, self.diagnostics)

    def ledger(self) -> dict:
        return json.loads((self.stage / IMPORTS.LAYOUT).read_text(encoding="utf-8"))

    def save_ledger(self, value: dict) -> None:
        self.fixture.write_json(IMPORTS.LAYOUT, value)

    def assert_rejected_with_diagnostics(self, generated: bytes, field: str | None = None) -> None:
        with self.assertRaises(IMPORTS.SourceTextureImportError):
            self.record(generated)
        report = json.loads(self.diagnostics.read_text(encoding="utf-8"))
        self.assertEqual(report["status"], "FAIL")
        self.assertEqual(base64.b64decode(report["rows"][0]["upstream_bytes_base64"]), self.original)
        self.assertEqual(base64.b64decode(report["rows"][0]["generated_bytes_base64"]), generated)
        if field:
            self.assertIn(field, [row["field"] for row in report["rows"][0]["changed_fields"]])
        self.assertEqual((self.stage / "physical-source-files.json").read_bytes(), self.manifest_bytes)

    def test_unchanged_source_records_zero_exceptions(self) -> None:
        self.assertEqual(self.record()["transformations"], {})
        self.assertTrue(BASE.verify_stage(self.stage)["accepted"])

    def test_eol_changes_keep_original_source_manifest_and_bytes(self) -> None:
        result = self.record(self.generated())
        self.assertEqual(set(result["transformations"]), {self.relative})
        verified = BASE.verify_stage(self.stage)
        self.assertEqual(verified["source_texture_import_metadata_transformed"], 1)
        self.assertEqual(verified["texture_import_metadata_transformed"], 0)
        self.assertEqual((self.stage / "physical-source-files.json").read_bytes(), self.manifest_bytes)
        self.assertEqual(base64.b64decode(self.ledger()["rows"][0]["upstream_bytes_base64"]), self.original)

    def test_eol_regeneration_is_normalized_and_still_byte_bound(self) -> None:
        self.record(self.original.replace(b"\n", b"\r\n"))
        self.assertTrue(BASE.verify_stage(self.stage)["source_texture_import_metadata"][0]["eol_only"])

    def test_reverse_crlf_to_lf_keeps_original_manifest_and_both_byte_records(self) -> None:
        # Authenticate CRLF as the original fixture bytes before presenting
        # an LF regeneration. This is a new stage binding, never a waiver.
        self.original = self.generated()
        self.fixture.write(self.relative, self.original)
        self.fixture.manifest[self.relative] = self.sha(self.original)
        self.manifest_bytes = (json.dumps(self.fixture.manifest, sort_keys=True,
            separators=(",", ":")) + "\n").encode()
        self.fixture.write("physical-source-files.json", self.manifest_bytes)
        self.fixture.receipt["source"]["content_sha256"] = self.sha(self.manifest_bytes)
        self.fixture.write_receipt()
        (self.stage / IMPORTS.ORIGINALS).unlink()
        IMPORTS.capture_source_import_originals(self.stage)
        generated = self.original.replace(b"\r\n", b"\n")
        self.record(generated)
        self.assertTrue(BASE.verify_stage(self.stage)["source_texture_import_metadata"][0]["eol_only"])
        row = self.ledger()["rows"][0]
        self.assertEqual(base64.b64decode(row["upstream_bytes_base64"]), self.original)
        self.assertEqual(base64.b64decode(row["generated_bytes_base64"]), generated)
        self.assertEqual((self.stage / "physical-source-files.json").read_bytes(), self.manifest_bytes)

    def test_double_carriage_return_is_rejected_with_original_and_generated_bytes(self) -> None:
        doubled = self.generated().replace(b"\n", b"\r\n")
        self.assertIn(b"\r\r\n", doubled)
        self.assert_rejected_with_diagnostics(doubled)

    def test_feature_remaps_and_plain_generated_metadata_remain_unqualified(self) -> None:
        original_path = b"res://.godot/imported/architecture.png-0a0e0694ef7602d0332eb4a756b7446f.ctex"
        s3tc = original_path.replace(b".ctex", b".s3tc.ctex")
        etc2 = original_path.replace(b".ctex", b".etc2.ctex")
        generated = self.original.replace(b'path="' + original_path + b'"',
            b'path.s3tc="' + s3tc + b'"\npath.etc2="' + etc2 + b'"')
        generated = generated.replace(b'dest_files=["' + original_path + b'"]',
            b'dest_files=["' + s3tc + b'", "' + etc2 + b'"]')
        generated = generated.replace(b'"vram_texture": false', b'"vram_texture": true,\n"imported_formats": ["s3tc", "etc2"]')
        self.assert_rejected_with_diagnostics(generated, "path.s3tc")

    def test_plain_cache_path_changes_are_rejected_even_when_destinations_match(self) -> None:
        self.assert_rejected_with_diagnostics(self.generated().replace(
            b"0a0e0694ef7602d0332eb4a756b7446f", b"11111111111111111111111111111111"), "path")

    def test_metadata_only_changes_are_rejected(self) -> None:
        self.assert_rejected_with_diagnostics(self.generated().replace(b'"vram_texture": false', b'"vram_texture": true'), "metadata")

    def test_bare_cr_is_not_an_observed_platform_conversion(self) -> None:
        self.assert_rejected_with_diagnostics(self.original.replace(b"\n", b"\r"))

    def test_authored_importer_type_uid_source_and_parameters_remain_exact(self) -> None:
        for old, new, field in [
            (b'importer="texture"', b'importer="scene"', "importer"),
            (b'type="CompressedTexture2D"', b'type="Texture2D"', "type"),
            (b'uid="uid://cvajs1xp1yxjj"', b'uid="uid://different"', "uid"),
            (b'source_file="res://content/', b'source_file="res://elsewhere/', "source_file"),
            (b"mipmaps/generate=true", b"mipmaps/generate=false", "mipmaps/generate"),
            (b"compress/mode=0", b"compress/mode=2", "compress/mode"),
            (b"process/fix_alpha_border=true", b"process/fix_alpha_border=false", "process/fix_alpha_border"),
        ]:
            with self.subTest(field=field):
                self.assert_rejected_with_diagnostics(self.generated().replace(old, new), field)

    def test_protected_whitespace_and_comments_are_not_hidden_by_parser(self) -> None:
        self.assert_rejected_with_diagnostics(self.generated().replace(b"compress/mode=0", b"compress/mode = 0"))

    def test_source_image_mutation_is_rejected_even_with_allowed_metadata(self) -> None:
        self.fixture.write(self.image, b"changed image contents")
        self.assert_rejected_with_diagnostics(self.generated())
        self.assertIn("source image bytes", self.diagnostics.read_text())

    def test_image_hash_cannot_be_forged_into_the_transformation_ledger(self) -> None:
        self.record(self.generated())
        self.fixture.write(self.image, b"changed image contents")
        ledger = self.ledger()
        ledger["rows"][0]["source_sha256"] = self.sha(b"changed image contents")
        self.save_ledger(ledger)
        with self.assertRaisesRegex(BASE.StageIntegrityError, "source image bytes"):
            BASE.verify_stage(self.stage)

    def test_original_bytes_must_hash_to_the_canonical_manifest(self) -> None:
        self.record(self.generated())
        ledger = self.ledger()
        ledger["rows"][0]["upstream_bytes_base64"] = base64.b64encode(self.generated()).decode()
        ledger["rows"][0]["upstream_sha256"] = self.sha(self.generated())
        self.save_ledger(ledger)
        with self.assertRaisesRegex(BASE.StageIntegrityError, "original bytes differ"):
            BASE.verify_stage(self.stage)

    def test_generated_bytes_must_match_the_staged_file(self) -> None:
        self.record(self.generated())
        self.fixture.write(self.relative, self.generated() + b"\n")
        with self.assertRaisesRegex(BASE.StageIntegrityError, "generated bytes do not match"):
            BASE.verify_stage(self.stage)

    def test_generator_hash_is_checked_in_both_header_and_rows(self) -> None:
        self.record(self.generated())
        original = self.ledger()
        for header in (True, False):
            with self.subTest(header=header):
                ledger = json.loads(json.dumps(original))
                (ledger if header else ledger["rows"][0])["generator_engine_sha256"] = "0" * 64
                self.save_ledger(ledger)
                with self.assertRaises(BASE.StageIntegrityError):
                    BASE.verify_stage(self.stage)

    def test_actual_engine_replacement_is_not_waived_by_source_ledger(self) -> None:
        self.record(self.generated())
        self.fixture.engine.write_bytes(b"different engine")
        with self.assertRaisesRegex(BASE.StageIntegrityError, "engine binary hash mismatch"):
            BASE.verify_stage(self.stage)

    def test_unrecorded_regeneration_is_rejected(self) -> None:
        self.fixture.write(self.relative, self.generated())
        with self.assertRaisesRegex(BASE.StageIntegrityError, "Source hash mismatch"):
            BASE.verify_stage(self.stage)

    def test_duplicate_transformations_are_rejected(self) -> None:
        self.record(self.generated())
        ledger = self.ledger()
        ledger["rows"].append(ledger["rows"][0])
        self.save_ledger(ledger)
        with self.assertRaisesRegex(BASE.StageIntegrityError, "Duplicate source"):
            BASE.verify_stage(self.stage)

    def test_source_ledger_cannot_waive_script_or_dependency_changes(self) -> None:
        self.record(self.generated())
        original = self.ledger()
        for path in ("gameplay/actor.gd", self.fixture.receipt["dependencies"]["installed_files"][0]["path"]):
            with self.subTest(path=path):
                ledger = json.loads(json.dumps(original))
                ledger["rows"][0]["path"] = path
                self.save_ledger(ledger)
                with self.assertRaisesRegex(BASE.StageIntegrityError, "absent from canonical manifest"):
                    BASE.verify_stage(self.stage)

    def test_generated_paths_cannot_escape_the_texture_cache(self) -> None:
        for prefix in (b"res://elsewhere/", b"res://.godot/imported/../", b"user://.godot/imported/"):
            with self.subTest(prefix=prefix):
                self.assert_rejected_with_diagnostics(self.generated().replace(b"res://.godot/imported/", prefix))

    def test_generated_remap_must_match_destination_files(self) -> None:
        self.assert_rejected_with_diagnostics(self.generated().replace(b"0a0e0694ef7602d0332eb4a756b7446f", b"22222222222222222222222222222222", 1))

    def test_executable_variant_metadata_is_not_allowed(self) -> None:
        self.assert_rejected_with_diagnostics(self.original.replace(b'metadata={\n"vram_texture": false\n}', b'metadata=Resource("res://evil.tres")'))

    def test_duplicate_config_sections_and_fields_are_rejected_with_bytes(self) -> None:
        for extra in (b'\n[remap]\nimporter="texture"\n', b'\ncompress/mode=2\n'):
            with self.subTest(extra=extra):
                self.assert_rejected_with_diagnostics(self.generated() + extra)

    def test_captured_original_set_cannot_drop_a_source_import(self) -> None:
        data = json.loads((self.stage / IMPORTS.ORIGINALS).read_text())
        data["files"] = {}
        self.fixture.write_json(IMPORTS.ORIGINALS, data)
        with self.assertRaisesRegex(IMPORTS.SourceTextureImportError, "incomplete"):
            self.record(self.generated())
        self.assertEqual(json.loads(self.diagnostics.read_text())["status"], "FAIL")

    def test_pre_import_capture_cannot_rebind_already_modified_source(self) -> None:
        (self.stage / IMPORTS.ORIGINALS).unlink()
        self.fixture.write(self.relative, self.generated())
        with self.assertRaisesRegex(IMPORTS.SourceTextureImportError, "canonical bytes"):
            IMPORTS.capture_source_import_originals(self.stage)


if __name__ == "__main__":
    unittest.main(verbosity=2)
