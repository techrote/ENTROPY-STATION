# Stage configuration receipt, schema 2

Fresh stage receipts bind the generated runtime configuration as well as source and dependency bytes:

```json
{
  "schema_version": 2,
  "generated_configuration": {
    "override.cfg": "<SHA-256 after all settings are appended>",
    ".godot/extension_list.cfg": "<SHA-256 of registered descriptors>"
  }
}
```

Both entries are mandatory. Any additional map entries are also hashed. The active extension registry must contain exactly the two authenticated descriptor paths, with neither duplicates nor third-party registrations:

- `res://addons/godot-rapier2d/godot-rapier2d.gdextension`
- `res://addons/godot-rapier3d/godot-rapier3d.gdextension`

A generated export project remains bound by `export-project-layout.json`'s existing `source_sha256` and `generated_sha256`. Schema 2 additionally requires `generator_source_path` and `generator_source_sha256`, which must identify a verified source-manifest entry. The actual generator is `tools/physical/prepare_export.gd`. If that transformation removes `override.cfg`, the ledger must carry `removed_override_sha256` equal to the stage's recorded override digest. This exception applies only to an absent file; a present modified override remains an integrity failure. Preserve that original digest when reusing an already prepared export stage.

If Godot regenerates `.godot/extension_list.cfg`, record `extension-list-layout.json` with `upstream_sha256` equal to the stage's recorded registry digest, `generated_sha256` equal to the actual registry bytes, `generator_engine_sha256` equal to the verified engine binary, and `registered_extension_paths` containing exactly the two descriptor paths above. The verifier checks both the ledger and the actual bounded line-list file. This permits changed order or platform newlines without allowing a different extension set.

Historical schema-1 receipts still verify source, engine and installed dependency bytes under their original guarantees. Their verification result explicitly reports `legacy_unbound_configuration`; no new configuration binding is attributed retroactively to old evidence. Fresh runners and exporters must publish schema 2 together with the verifier change.

The fixture suite now contains 55 tests, including changed backends in override settings, missing or changed registry bytes, absent overrides, stale removal digests, unrecorded or modified export generators, unexpected or duplicate registrations, wrong generator engines, and simultaneous project/library/registry export transformations. Executor unavailability prevented local execution of this newly added cohort; fresh hosted Python and runtime results are required before qualification.
