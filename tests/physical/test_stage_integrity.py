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
        if self.receipt["schema_version"] == 2:
            ledger.update({"removed_override_sha256": self.receipt["generated_configuration"]["override.cfg"],
                           "generator_source_path": "tools/physical/prepare_export.gd",
                           "generator_source_sha256": self.manifest["tools/physical/prepare_export.gd"]})
            (self.stage / "override.cfg").unlink()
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


    def enable_schema_two(self) -> None:
        generator = "tools/physical/prepare_export.gd"
        generator_bytes = b'extends SceneTree\n# Authenticated fixture generator; never executed.\n'
        self.write(generator, generator_bytes)
        self.manifest[generator] = digest(generator_bytes)
        data = (json.dumps(self.manifest, sort_keys=True, separators=(",", ":")) + "\n").encode()
        self.write("physical-source-files.json", data)
        self.receipt["source"].update(content_sha256=digest(data), file_count=len(self.manifest))
        generated = {
            "override.cfg": b'[physics]\n2d/physics_engine="Rapier2D"\n3d/physics_engine="Rapier3D"\n',
            ".godot/extension_list.cfg": (
                b"res://addons/godot-rapier2d/godot-rapier2d.gdextension\n"
                b"res://addons/godot-rapier3d/godot-rapier3d.gdextension\n"),
        }
        for name, content in generated.items():
            self.write(name, content)
        self.receipt["schema_version"] = 2
        self.receipt["generated_configuration"] = {name: digest(content) for name, content in generated.items()}
        self.write_receipt()

    def extension_registry_regeneration(self) -> dict:
        # Godot may rewrite ordering and platform newlines, but may not add a
        # third plugin or swap a registered descriptor for an arbitrary path.
        generated = (b"res://addons/godot-rapier3d/godot-rapier3d.gdextension\r\n"
                     b"res://addons/godot-rapier2d/godot-rapier2d.gdextension\r\n")
        self.write(".godot/extension_list.cfg", generated)
        ledger = {
            "upstream_sha256": self.receipt["generated_configuration"][".godot/extension_list.cfg"],
            "generated_sha256": digest(generated),
            "generator_engine_sha256": self.receipt["dependencies"]["engine_binary_sha256"],
            "registered_extension_paths": [
                "res://addons/godot-rapier2d/godot-rapier2d.gdextension",
                "res://addons/godot-rapier3d/godot-rapier3d.gdextension"],
        }
        self.write_json("extension-list-layout.json", ledger)
        return ledger

    def test_historical_schema_one_explicitly_has_unbound_configuration(self) -> None:
        result = verify_stage(self.stage)
        self.assertEqual(result["stage_schema_version"], 1)
        self.assertEqual(result["generated_configuration"]["status"], "legacy_unbound_configuration")
        self.assertEqual(result["generated_configuration"]["files_verified"], 0)

    def test_schema_two_authenticates_both_active_configuration_files(self) -> None:
        self.enable_schema_two()
        result = verify_stage(self.stage)["generated_configuration"]
        self.assertEqual(result["status"], "generated_configuration_verified")
        self.assertEqual(result["files_verified"], 2)
        self.assertFalse(result["override_removed_for_export"])
        self.assertFalse(result["extension_registry_regenerated"])
        self.assertEqual(set(result["sha256"]), {"override.cfg", ".godot/extension_list.cfg"})
        self.assertEqual(len(result["registered_extension_paths"]), 2)

    def test_schema_two_missing_configuration_hashes_is_rejected(self) -> None:
        for key in ("override.cfg", ".godot/extension_list.cfg"):
            with self.subTest(key=key):
                self.enable_schema_two()
                del self.receipt["generated_configuration"][key]
                self.write_receipt()
                with self.assertRaisesRegex(StageIntegrityError, "requires both generated configuration"):
                    verify_stage(self.stage)

    def test_schema_two_requires_a_configuration_map(self) -> None:
        self.enable_schema_two()
        self.receipt["generated_configuration"] = []
        self.write_receipt()
        with self.assertRaisesRegex(StageIntegrityError, "requires both generated configuration"):
            verify_stage(self.stage)

    def test_unsupported_or_boolean_stage_version_is_rejected(self) -> None:
        for version in (3, True, "2"):
            with self.subTest(version=version):
                self.receipt["schema_version"] = version
                self.write_receipt()
                with self.assertRaisesRegex(StageIntegrityError, "Unsupported stage receipt"):
                    verify_stage(self.stage)

    def test_changed_override_cannot_keep_old_stage_evidence(self) -> None:
        self.enable_schema_two()
        self.write("override.cfg", b'[physics]\n3d/physics_engine="GodotPhysics3D"\n')
        with self.assertRaisesRegex(StageIntegrityError, "Generated configuration hash mismatch"):
            verify_stage(self.stage)

    def test_registry_reordering_requires_its_own_ledger(self) -> None:
        self.enable_schema_two()
        self.extension_registry_regeneration()
        (self.stage / "extension-list-layout.json").unlink()
        with self.assertRaisesRegex(StageIntegrityError, "Generated configuration hash mismatch"):
            verify_stage(self.stage)

    def test_missing_override_requires_project_transformation(self) -> None:
        self.enable_schema_two()
        (self.stage / "override.cfg").unlink()
        with self.assertRaisesRegex(StageIntegrityError, "Missing override"):
            verify_stage(self.stage)

    def test_export_removal_binds_original_override_and_source_generator(self) -> None:
        self.enable_schema_two()
        self.project_export()
        result = verify_stage(self.stage)["generated_configuration"]
        self.assertTrue(result["override_removed_for_export"])
        self.assertEqual(result["files_verified"], 1)
        self.assertEqual(result["removed_override_sha256"], self.receipt["generated_configuration"]["override.cfg"])
        self.assertEqual(result["project_generator_source"]["sha256"],
                         self.manifest["tools/physical/prepare_export.gd"])

    def test_override_removal_cannot_name_a_different_override(self) -> None:
        self.enable_schema_two()
        ledger = self.project_export()
        ledger["removed_override_sha256"] = "0" * 64
        self.write_json("export-project-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "different removed override"):
            verify_stage(self.stage)

    def test_override_removal_requires_its_source_digest(self) -> None:
        self.enable_schema_two()
        ledger = self.project_export()
        del ledger["removed_override_sha256"]
        self.write_json("export-project-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "removed override"):
            verify_stage(self.stage)

    def test_export_ledger_does_not_waive_a_present_tampered_override(self) -> None:
        self.enable_schema_two()
        self.project_export()
        self.write("override.cfg", b"[physics]\nchanged=true\n")
        with self.assertRaisesRegex(StageIntegrityError, "Generated configuration hash mismatch"):
            verify_stage(self.stage)

    def test_export_generator_must_be_in_the_source_manifest(self) -> None:
        self.enable_schema_two()
        ledger = self.project_export()
        ledger["generator_source_path"] = "tools/physical/unrecorded_generator.py"
        self.write_json("export-project-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "Unrecorded project generator"):
            verify_stage(self.stage)

    def test_export_generator_digest_must_match_recorded_source(self) -> None:
        self.enable_schema_two()
        ledger = self.project_export()
        ledger["generator_source_sha256"] = "0" * 64
        self.write_json("export-project-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "generator source hash"):
            verify_stage(self.stage)

    def test_export_generator_source_edits_remain_rejected(self) -> None:
        self.enable_schema_two()
        self.project_export()
        self.write("tools/physical/prepare_export.gd", b"changed generator\n")
        with self.assertRaisesRegex(StageIntegrityError, "Source hash mismatch"):
            verify_stage(self.stage)

    def test_schema_two_export_project_still_checks_generated_bytes(self) -> None:
        self.enable_schema_two()
        self.project_export()
        self.write("project.godot", b"changed after ledger\n")
        with self.assertRaisesRegex(StageIntegrityError, "Source hash mismatch"):
            verify_stage(self.stage)

    def test_authenticated_registry_regeneration_may_coexist_with_export(self) -> None:
        self.enable_schema_two()
        self.project_export()
        self.namespace_export()
        self.extension_registry_regeneration()
        result = verify_stage(self.stage)["generated_configuration"]
        self.assertTrue(result["override_removed_for_export"])
        self.assertTrue(result["extension_registry_regenerated"])
        self.assertEqual(len(result["registered_extension_paths"]), 2)

    def test_registry_regeneration_must_bind_original_hash(self) -> None:
        self.enable_schema_two()
        ledger = self.extension_registry_regeneration()
        ledger["upstream_sha256"] = "0" * 64
        self.write_json("extension-list-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "different source configuration"):
            verify_stage(self.stage)

    def test_registry_regeneration_must_bind_generator_engine(self) -> None:
        self.enable_schema_two()
        ledger = self.extension_registry_regeneration()
        ledger["generator_engine_sha256"] = "0" * 64
        self.write_json("extension-list-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "different generator engine"):
            verify_stage(self.stage)

    def test_registry_post_ledger_edits_are_rejected(self) -> None:
        self.enable_schema_two()
        self.extension_registry_regeneration()
        self.write(".godot/extension_list.cfg", b"changed again\n")
        with self.assertRaisesRegex(StageIntegrityError, "Generated extension registry hash mismatch"):
            verify_stage(self.stage)

    def test_registry_ledger_cannot_authorize_third_extension(self) -> None:
        self.enable_schema_two()
        ledger = self.extension_registry_regeneration()
        ledger["registered_extension_paths"].append("res://addons/unrecorded/plugin.gdextension")
        self.write_json("extension-list-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "unexpected registered paths"):
            verify_stage(self.stage)

    def test_registry_contents_must_match_the_two_expected_paths(self) -> None:
        self.enable_schema_two()
        ledger = self.extension_registry_regeneration()
        generated = (self.stage / ".godot/extension_list.cfg").read_bytes()
        generated += b"res://addons/unrecorded/plugin.gdextension\n"
        self.write(".godot/extension_list.cfg", generated)
        ledger["generated_sha256"] = digest(generated)
        self.write_json("extension-list-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "Unexpected registered extension path"):
            verify_stage(self.stage)

    def test_registry_duplicate_entries_are_rejected(self) -> None:
        self.enable_schema_two()
        ledger = self.extension_registry_regeneration()
        generated = (self.stage / ".godot/extension_list.cfg").read_bytes()
        generated += b"res://addons/godot-rapier2d/godot-rapier2d.gdextension\n"
        self.write(".godot/extension_list.cfg", generated)
        ledger["generated_sha256"] = digest(generated)
        self.write_json("extension-list-layout.json", ledger)
        with self.assertRaisesRegex(StageIntegrityError, "Duplicate registered extension path"):
            verify_stage(self.stage)

    def test_registered_descriptor_must_be_an_authenticated_dependency(self) -> None:
        self.enable_schema_two()
        self.receipt["dependencies"]["installed_files"] = [
            row for row in self.receipt["dependencies"]["installed_files"]
            if row["path"] != "addons/godot-rapier3d/godot-rapier3d.gdextension"]
        self.write_receipt()
        with self.assertRaisesRegex(StageIntegrityError, "Missing authenticated registered extension"):
            verify_stage(self.stage)

    def test_additional_recorded_generated_configuration_is_also_verified(self) -> None:
        self.enable_schema_two()
        self.write("extra-runtime.cfg", b"recorded value")
        self.receipt["generated_configuration"]["extra-runtime.cfg"] = digest(b"recorded value")
        self.write_receipt()
        self.assertEqual(verify_stage(self.stage)["generated_configuration"]["files_verified"], 3)
        self.write("extra-runtime.cfg", b"modified value")
        with self.assertRaisesRegex(StageIntegrityError, "Generated configuration hash mismatch"):
            verify_stage(self.stage)

if __name__ == "__main__":
    unittest.main(verbosity=2)
