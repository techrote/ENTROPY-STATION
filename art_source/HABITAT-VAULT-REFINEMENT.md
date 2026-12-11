# Selected Habitat and Vault refinement

This additive recipe revises only `pressure_habitat` and `biomechanical_vault`.
The five-pack ES-FOUNDRY-002.3 recipe remains byte-identical, and its earlier
selected artifact bytes remain preserved at their exact Git commits. Re-rendering
on a different CPU or denoiser build is not asserted to be byte-identical. `refine_habitat_vault.py` authenticates the base source
SHA-256 before importing it and records both recipe hashes in each new manifest.

The artistic comparison starts from actual Godot evidence at commit
[6967b6148d8f93e7a39e0bd6e6fc142c4469b4ce](https://github.com/techrote/ENTROPY-STATION/tree/6967b6148d8f93e7a39e0bd6e6fc142c4469b4ce/presentation/exhibition/evidence/run-48689913664/exhibition).
The old Habitat's uniform hexagonal grid blocked its spatial focal points; the
Vault's radial mechanism and repeated bright lamps gave it an inappropriate
decorative-machine appearance. Those adverse images remain preserved.

## Changes to the physical layers

The Habitat receives incomplete offset pressure arcs, a few irregular distant
spars, torn lining at the edges, narrow mismatched service repairs, two low
reservoirs, mineral root clusters and sparse near fragments. Large openings retain
the original deep habitat vista and leave the actor's path legible. Repeated
window-cell lamps are removed.

The Vault receives an asymmetric calcified cradle with unequal lobes, spalled
lamellae, repair splints, dark service bundles and localized old instrumentation.
It has no full radial wheel, central light ring or repeated illuminated button
grid. Most of the surviving organ remains visible through the open middle of the
cradle. The near structure frames only small parts of the picture.

Both scenes use darker local materials, smooth variable-radius source curves,
smaller purposeful light sources and quieter FX placements. This changes
independently authored source geometry and metadata; the original AI radiance
paintings remain untouched and receive no inferred normals or depth.

## Reproduction and selection

```sh
blender -b -t 2 --python-exit-code 1 \
  --python art_source/refine_habitat_vault.py -- \
  --output-root out/foundry --work-dir out/refinement-internal \
  --resolution 1920 --samples 32 --environments pressure_habitat,biomechanical_vault
python3 art_source/convert_depth.py --project out/foundry
python3 addons/entropy_authoring/apply_import_presets.py --project out/foundry
python3 addons/entropy_authoring/validate_environment.py --project out/foundry --verify-index
```

Copy the two exact shared radiance sources into the temporary output's
`content/architecture/shared/` first. The dedicated workflow performs this intake,
renders full-HD at 32 samples with the authenticated official Blender/OIDN
toolchain, preserves the original PNG16 depth sources and qualified float EXRs,
and records per-file digests.

Camera calibration, true alpha, neutral data export and source-derived normal /
depth / roughness passes are inherited unchanged from the frozen base. The Vault
still uses the actual oblique camera. Variable-radius geometry remains authored
3D geometry; it is not an estimated auxiliary channel.

The workflow commits each candidate pack locally before capturing it in the
actual Godot exhibition, then publishes its pack and comparison evidence on an
isolated `work/visual-refined-art-002-RUN-ENVIRONMENT` branch. Those captures use
Forward+ with software Vulkan for artistic comparison. They establish no hardware
frame-rate acceptance. The parent selected both revisions after independent review of the full-HD
actual Godot before/after images from run 48693282954. The originals and adverse
images remain preserved. The procedural foreground's lower microdetail relative
to the radiance painting remains a documented limitation.

The optional AO/material pilot documented for ES-FOUNDRY-002.3 remains an earlier
qualification. This refinement does not claim freshly qualified AO/material maps;
its selected channels are colour, camera normals, geometric depth, emissive and
roughness.

## Final authoring metadata

After rendering and depth conversion, run `python3 art_source/finalize_refinement_selection.py --project . --phase calibrate` in a project containing both selected packs and the authenticated source recipes. It aligns each machinery anchor with its exact authored service-controller origin, records nominal catwalk dimensions and the 0.045 m visual floor clearance, and reindexes only the changed manifest. It verifies all other indexed file bytes remain unchanged. This postprocess does not change pixels, frozen recipes, light placement, camera calibration or the explicit visual-mock status. See [QUALIFICATION-002.md](QUALIFICATION-002.md) and [selected_collection.json](evidence/selected_collection.json) for committed selection and evidence boundaries.
