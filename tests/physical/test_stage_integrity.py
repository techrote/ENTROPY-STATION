"""Adversarial source/evidence fixtures. Recovered after executor outage."""
from __future__ import annotations
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("stage_integrity", ROOT / "tools/physical/stage_integrity.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)
verify_stage = MODULE.verify_stage
StageIntegrityError = MODULE.StageIntegrityError

def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()

class StageIntegrityFixtures(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory(prefix="entropy integrity fixture ")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.stage = self.root / "stage"
        self.stage.mkdir()
        self.source = {"project.godot": b'[application]\nconfig/name="source"\n',
                       "gameplay/actor.gd": b'extends Node\nconst MARKER = "original"\n'}
        for name, data in self.source.items():
            self.write(name, data)
        self.manifest = {name: digest(data) for name, data in self.source.items()}
        data = (json.dumps(self.manifest, sort_keys=True, separators=(",", ":")) + "\n").encode()
        self.write("physical-source-files.json", data)
        self.engine = self.root / "verified-editor"
        self.engine.write_bytes(b"fixture editor bytes; never executed")
        installed = []
        for dimension in ("2d", "3d"):
            prefix = "addons/godot-rapier" + dimension
            library = prefix + "/bin/libgodot_rapier.fixture.so"
            descriptor = prefix + "/godot-rapier" + dimension + ".gdextension"
            for name, content in [(library, ("native " + dimension).encode()),
                                  (descriptor, ('library="' + library + '"\n').encode())]:
                self.write(name, content)
                installed.append({"path": name, "sha256": digest(content), "bytes": len(content)})
        self.receipt = {"schema_version": 1,
                        "source": {"commit": "fixture", "tree": "fixture", "content_sha256": digest(data), "file_count": len(self.manifest)},
                        "dependencies": {"engine_path": str(self.engine), "engine_binary_sha256": digest(self.engine.read_bytes()), "installed_files": installed}}
        self.write_receipt()

    def write(self, name: str, data: bytes) -> None:
        path = self.stage / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def write_json(self, name: str, data: object) -> None:
        self.write(name, (json.dumps(data, indent=2) + "\n").encode())

    def write_receipt(self) -> None:
        self.write_json("physical-stage.json", self.receipt)

    def project_export(self) -> dict:
        generated = b'[application]\nconfig/name="export"\n'
        ledger = {"source_sha256": self.manifest["project.godot"], "generated_sha256": digest(generated)}
        self.write("project.godot", generated)
        self.write_json("export-project-layout.json", ledger)
        return ledger

    def namespace_export(self) -> list[dict]:
        rows = []
        for entry in self.receipt["dependencies"]["installed_files"]:
            relative = entry["path"]
            path = self.stage / relative
            dimension = "2d" if "godot-rapier2d/" in relative else "3d"
            if path.suffix == ".gdextension":
                path.write_text(path.read_text().replace("libgodot_rapier.", "libgodot_rapier" + dimension + "."))
                rows.append({"dimension": dimension, "upstream_path": relative, "export_path": relative,
                             "upstream_sha256": entry["sha256"], "sha256": digest(path.read_bytes()),
                             "transformation": "dimension-specific native library paths"})
            else:
                renamed = path.with_name(path.name.replace("libgodot_rapier.", "libgodot_rapier" + dimension + "."))
                path.rename(renamed)
                rows.append({"dimension": dimension, "upstream_path": relative,
                             "export_path": renamed.relative_to(self.stage).as_posix(), "sha256": entry["sha256"],
                             "native_bytes_changed": False})
        self.write_json("export-library-layout.json", rows)
        return rows

    def test_fresh_stage_is_bound_to_source_and_dependencies(self) -> None:
        result = verify_stage(self.stage)
        self.assertTrue(result["accepted"])
        self.assertEqual(result["source_files_verified"], 2)
        self.assertEqual(result["dependency_files_verified"], 4)
        self.assertFalse(result["generated_project_verified"])

    def test_copied_fix_cannot_keep_old_source_attribution(self) -> None:
        self.write("gameplay/actor.gd", b'extends Node\nconst MARKER = "local fix"\n')
        with self.assertRaisesRegex(StageIntegrityError, "Source hash mismatch"):
            verify_stage(self.stage)

    def test_rewritten_manifest_needs_matching_receipt_digest(self) -> None:
        self.write("physical-source-files.json", b'{}\n')
        with self.assertRaisesRegex(StageIntegrityError, "manifest digest"):
            verify_stage(self.stage)

    def test_manifest_inventory_count_is_checked(self) -> None:
        self.receipt["source"]["file_count"] += 1
        self.write_receipt()
        with self.assertRaisesRegex(StageIntegrityError, "file count"):
            verify_stage(self.stage)

    def test_editor_replaced_in_shared_cache_is_rejected(self) -> None:
        self.engine.write_bytes(b"different editor bytes")
        with self.assertRaisesRegex(StageIntegrityError, "engine binary hash mismatch"):
            verify_stage(self.stage)

    def test_old_receipt_without_editor_hash_is_not_silently_accepted(self) -> None:
        del self.receipt["dependencies"]["engine_binary_sha256"]
        self.write_receipt()
        with self.assertRaisesRegex(StageIntegrityError, "engine_binary_sha256"):
            verify_stage(self.stage)

    def test_unrecorded_project_change_is_rejected(self) -> None:
        self.write("project.godot", b"changed project")
        with self.assertRaisesRegex(StageIntegrityError, "Source hash mismatch"):
            verify_stage(self.stage)

    def test_recorded_project_transformation_is_permitted_once(self) -> None:
        self.project_export()
        self.assertTrue(verify_stage(self.stage)["generated_project_verified"])
        self.write("project.godot", b"a second undocumented change")
        with self.assertRaisesRegex(StageIntegrityError, "Source hash mismatch"):
            verify_stage(self.stage)

    def test_project_ledger_cannot_name_another_source(self) -> None:
        ledger = self.project_export()
        ledger["source_sha256"] = "0" * 64
        self.write_json("export-project-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "different source project"):
            verify_stage(self.stage)

    def test_installed_native_bytes_are_checked(self) -> None:
        self.write(self.receipt["dependencies"]["installed_files"][0]["path"], b"wrong native bytes")
        with self.assertRaisesRegex(StageIntegrityError, "Dependency hash mismatch"):
            verify_stage(self.stage)

    def test_both_recorded_export_transformations_are_permitted(self) -> None:
        self.project_export()
        self.namespace_export()
        result = verify_stage(self.stage)
        self.assertEqual(result["native_libraries_renamed"], 2)
        self.assertEqual(result["extension_descriptors_transformed"], 2)

    def test_namespace_ledger_cannot_authorize_changed_native_bytes(self) -> None:
        rows = self.namespace_export()
        row = next(row for row in rows if row.get("native_bytes_changed") is False)
        self.write(row["export_path"], b"changed native implementation")
        row["sha256"] = digest(b"changed native implementation")
        self.write_json("export-library-layout.json", rows)
        with self.assertRaisesRegex(StageIntegrityError, "changes bytes"):
            verify_stage(self.stage)

    def test_descriptor_ledger_must_bind_authenticated_original(self) -> None:
        rows = self.namespace_export()
        row = next(row for row in rows if "upstream_sha256" in row)
        row["upstream_sha256"] = "0" * 64
        self.write_json("export-library-layout.json", rows)
        with self.assertRaisesRegex(StageIntegrityError, "authenticated upstream"):
            verify_stage(self.stage)

    def test_manifest_cannot_read_outside_the_stage(self) -> None:
        manifest = {"project.godot": self.manifest["project.godot"], "../verified-editor": digest(self.engine.read_bytes())}
        data = (json.dumps(manifest) + "\n").encode()
        self.write("physical-source-files.json", data)
        self.receipt["source"]["content_sha256"] = digest(data)
        self.write_receipt()
        with self.assertRaisesRegex(StageIntegrityError, "Noncanonical stage-relative path"):
            verify_stage(self.stage)

    def test_added_scripts_scenes_resources_and_extensions_are_rejected(self) -> None:
        for suffix in (".gd", ".gdshader", ".tscn", ".tres", ".gdextension", ".scn", ".res"):
            with self.subTest(suffix=suffix):
                name = "gameplay/new-unrecorded" + suffix
                self.write(name, b"new content absent from source inventory")
                with self.assertRaisesRegex(StageIntegrityError, "Unrecorded executable source"):
                    verify_stage(self.stage)
                (self.stage / name).unlink()

    def test_generated_import_cache_is_not_misidentified_as_source(self) -> None:
        self.write(".godot/imported/generated.scn", b"generated import bytes")
        self.write(".godot/editor/generated.gd", b"generated editor cache")
        self.assertTrue(verify_stage(self.stage)["accepted"])

    def test_dependency_plugin_script_must_also_be_inventoried(self) -> None:
        self.write("addons/godot-rapier2d/new_plugin.gd", b"extends Node\n")
        with self.assertRaisesRegex(StageIntegrityError, "Unrecorded executable source"):
            verify_stage(self.stage)

    def texture_import_regeneration(self, importer: str = "texture") -> dict:
        relative = "addons/godot-rapier3d/logo_square_3d.png.import"
        # Exact upstream Godot metadata contains a multi-line Variant dictionary.
        # Python ConfigParser rejects its closing brace; keep that real syntax.
        fixture = ROOT / "tests/physical/fixtures/rapier_logo_square_3d_import.txt"
        upstream = fixture.read_bytes()
        generated = (upstream.decode("utf-8")
                     .replace('importer="texture"', 'importer="' + importer + '"', 1)
                     .replace("4953b16f2b4cfb8e3bfadc855312a3f9",
                              "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")).encode()
        self.write(relative, generated)
        self.receipt["dependencies"]["installed_files"].append(
            {"path": relative, "sha256": digest(upstream), "bytes": len(upstream)})
        self.write_receipt()
        row = {"path": relative, "upstream_sha256": digest(upstream),
               "generated_sha256": digest(generated),
               "generator_engine_sha256": self.receipt["dependencies"]["engine_binary_sha256"],
               "transformation": "Godot texture import metadata regeneration"}
        self.write_json("import-metadata-layout.json", [row])
        return row

    def test_authenticated_texture_regeneration_and_export_layouts_coexist(self) -> None:
        self.project_export()
        self.namespace_export()
        row = self.texture_import_regeneration()
        result = verify_stage(self.stage)
        self.assertTrue(result["accepted"])
        self.assertEqual(result["texture_import_metadata_transformed"], 1)
        self.assertEqual(result["texture_import_metadata"][0]["path"], row["path"])
        self.assertEqual(result["texture_import_metadata"][0]["generator_engine_sha256"],
                         self.receipt["dependencies"]["engine_binary_sha256"])
        self.assertEqual(result["dependency_files_verified"], 5)
        self.assertEqual(result["native_libraries_renamed"], 2)

    def test_regenerated_import_without_ledger_is_rejected(self) -> None:
        self.texture_import_regeneration()
        (self.stage / "import-metadata-layout.json").unlink()
        with self.assertRaisesRegex(StageIntegrityError, "Dependency hash mismatch"):
            verify_stage(self.stage)

    def test_texture_ledger_must_bind_authenticated_upstream(self) -> None:
        row = self.texture_import_regeneration()
        row["upstream_sha256"] = "0" * 64
        self.write_json("import-metadata-layout.json", [row])
        with self.assertRaisesRegex(StageIntegrityError, "authenticated upstream bytes"):
            verify_stage(self.stage)

    def test_texture_ledger_must_bind_actual_generator_engine(self) -> None:
        row = self.texture_import_regeneration()
        row["generator_engine_sha256"] = "0" * 64
        self.write_json("import-metadata-layout.json", [row])
        with self.assertRaisesRegex(StageIntegrityError, "different generator engine"):
            verify_stage(self.stage)

    def test_post_ledger_texture_edit_is_rejected(self) -> None:
        row = self.texture_import_regeneration()
        self.write(row["path"], b'[remap]\nimporter="texture"\npath="changed again"\n')
        with self.assertRaisesRegex(StageIntegrityError, "Texture import metadata hash mismatch"):
            verify_stage(self.stage)

    def test_texture_exception_does_not_admit_script_importer(self) -> None:
        self.texture_import_regeneration(importer="script")
        with self.assertRaisesRegex(StageIntegrityError, "Only the texture importer"):
            verify_stage(self.stage)

    def test_import_ledger_cannot_waive_a_native_dependency(self) -> None:
        row = self.texture_import_regeneration()
        row["path"] = self.receipt["dependencies"]["installed_files"][0]["path"]
        self.write_json("import-metadata-layout.json", [row])
        with self.assertRaisesRegex(StageIntegrityError, "not an authenticated import file"):
            verify_stage(self.stage)

    def test_duplicate_texture_transformations_are_rejected(self) -> None:
        row = self.texture_import_regeneration()
        self.write_json("import-metadata-layout.json", [row, row])
        with self.assertRaisesRegex(StageIntegrityError, "Duplicate texture import"):
            verify_stage(self.stage)

    def test_importer_text_in_wrong_section_does_not_authorize_change(self) -> None:
        row = self.texture_import_regeneration()
        generated = b'[remap]\nimporter="script"\n[params]\nimporter="texture"\n'
        self.write(row["path"], generated)
        row["generated_sha256"] = digest(generated)
        self.write_json("import-metadata-layout.json", [row])
        with self.assertRaisesRegex(StageIntegrityError, "Only the texture importer"):
            verify_stage(self.stage)

    def test_real_godot_variant_dictionary_is_supported(self) -> None:
        row = self.texture_import_regeneration()
        generated = (self.stage / row["path"]).read_text()
        self.assertIn('metadata={\n"vram_texture": false\n}', generated)
        self.assertTrue(verify_stage(self.stage)["accepted"])

    def test_duplicate_importer_scalar_is_rejected(self) -> None:
        row = self.texture_import_regeneration()
        generated = (self.stage / row["path"]).read_bytes().replace(
            b'importer="texture"', b'importer="texture"\nimporter="texture"', 1)
        self.write(row["path"], generated)
        row["generated_sha256"] = digest(generated)
        self.write_json("import-metadata-layout.json", [row])
        with self.assertRaisesRegex(StageIntegrityError, "Duplicate texture importer"):
            verify_stage(self.stage)

    def test_duplicate_remap_section_is_rejected(self) -> None:
        row = self.texture_import_regeneration()
        generated = (self.stage / row["path"]).read_bytes() + b'\n[remap]\nimporter="texture"\n'
        self.write(row["path"], generated)
        row["generated_sha256"] = digest(generated)
        self.write_json("import-metadata-layout.json", [row])
        with self.assertRaisesRegex(StageIntegrityError, "Duplicate texture remap"):
            verify_stage(self.stage)

    def test_import_metadata_scan_has_line_bounds(self) -> None:
        row = self.texture_import_regeneration()
        generated = (self.stage / row["path"]).read_bytes() + b"\n;" + b"x" * 8192 + b"\n"
        self.write(row["path"], generated)
        row["generated_sha256"] = digest(generated)
        self.write_json("import-metadata-layout.json", [row])
        with self.assertRaisesRegex(StageIntegrityError, "line bound"):
            verify_stage(self.stage)

if __name__ == "__main__":
    unittest.main(verbosity=2)
