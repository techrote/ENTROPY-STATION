# ES-FOUNDRY-002 — original layered orbital collection

> **Current selection uses separate recipes.** This page documents the frozen
> ES-FOUNDRY-002.3 base, including superseded Habitat/Vault/Exterior designs. Do not run its
> default all-five build into the selected content tree. Reproduce in isolated
> output directories and follow the exact selection in
> [ASSET_SELECTION.json](../presentation/exhibition/ASSET_SELECTION.json).
>
> - **Ossuary and Hangar:** `build_orbitals.py` with
>   `--environments ossuary_conduit,salvage_hangar`.
> - **Habitat and Vault:** `refine_habitat_vault.py`, then depth conversion and
>   `finalize_refinement_selection.py --phase calibrate` after staging both packs
>   in a project containing the authenticated recipes.
> - **Exterior:** selected `refine_orbital_approach.py`, revision
>   **ES-FOUNDRY-002.5-APPROACH1**, followed by depth conversion and import presets.
>   See [APPROACH-REFINEMENT.md](APPROACH-REFINEMENT.md) for its exact source,
>   retained AI input, one-candidate comparison and reproduction command.
>
> The frozen base table below describes its historical geometry. Current
> selected composition and source hashes are recorded in
> [QUALIFICATION-002.md](QUALIFICATION-002.md).


The executable source is build_orbitals.py. It creates five independent spatial
collections for each environment, builds original geometry and procedural corroded-alloy
materials, and renders every collection to its own real RGBA image. No source painting
is flattened and then advertised as independent layers.

| Environment | Spatial and artistic composition | Source projection |
|---|---|---|
| The Ossuary Conduit | Ruptured pressure skin, overlapping broken seals, retrofitted pump and service lines, sparse jagged foreground | Orthographic side |
| The Weight of Lost Suns | Monumental open engine throat, salvage crane and claw, distant catwalks, near damaged gantry | Orthographic side |
| A House Without Breath | Broken habitat seal, open pressure-cell array, reservoirs and calcified mineral roots | Orthographic side |
| The Unwritten Organ | Radial ceramic anatomy, iris machinery, organ sockets and dark near ribs | Calibrated oblique orthographic |
| The Broken Meridian | Fractured orbital ring, ancient infrastructure spine and foreground docking jaws | Calibrated perspective |

## Reproduce

Use Blender 4.3.2. The workflow verifies the official archive against the authenticated,
version-specific SHA-256 pin; it does not depend on a fresh checksum-text download. The local official Linux archive was independently verified:
SHA-256 4da1c956673c0485e63054e563ee69198cc8f80d8157dd7592dffc8a6a5592e6.
Origin: https://download.blender.org/release/Blender4.3/blender-4.3.2-linux-x64.tar.xz

~~~sh
blender -b -t 2 --python-exit-code 1 --python art_source/build_orbitals.py -- \
  --environments ossuary_conduit,salvage_hangar \
  --output-root out/foundry-base --resolution 1920 --samples 32 \
  --work-dir /tmp/es-foundry --save-blend
~~~

Resolution sets the width; height is 9/16 of the width. The environments option accepts
all or comma-separated stable IDs. Geometry-only plus save-blend produces editable
scenes without claiming completed renders. Intermediate .blend files, procedural
fallback images and the render receipt go in work-dir, outside the repository by default.
Explicit seeds and a startup-captured recipe SHA-256 identify the executed source.

If shared/<environment_id>_vista.png exists, it becomes the distant unlit radiance layer.
The exterior also recognizes shared/orbital_vista.png. Neither path invents geometry.
Native astral fallback outputs are moved into the work directory to avoid committing
unused duplicate textures. The optional AI source is not overwritten or resampled.

One render extracts beauty, normal, position-derived depth, emission and a shader-matched
roughness AOV. Normal and position vectors are transformed into the authored camera
basis. The oblique source camera is (7.5, 3, 32) looking at the origin. The perspective
camera is (0, 0, 32), with a 36 mm sensor and 36 mm lens, fitting 32 × 18 m at the target
plane. These are authored dimensions, not image estimates.

Each scene asserts the target projects to the image centre, the right/up extents match
the image edges, and canonical right/up orientation is preserved. An explicit orthonormal
basis avoids an observed Blender tracking-quaternion ambiguity with negative zero.

The data outputs explicitly set Raw view transform, None look, zero exposure and gamma
one. An independently rendered constant probe found that Raw alone inherited the scene
look/exposure: intended RGB (0.5, 0.5, 1) became byte values (172, 172, 189). The complete
neutral settings produce (128, 128, 255). The corrected recipe was also checked against
actual world-axis surface normals viewed through the oblique camera. This was a real
normal-map defect; the earlier biased maps are rejected evidence.

## Optional geometry AO and material masks

The separate extract_auxiliary.py recipe adds these maps to an existing pack. It refuses
to run if the colour pack's recipe SHA differs from the current geometry recipe, and it
skips uncalibrated AI radiance layers.

~~~sh
blender -b -t 4 --python art_source/extract_auxiliary.py -- \
  --project . --environments ossuary_conduit --samples 16
~~~

The AO channel is Blender's ambient-occlusion shader output within each separately rendered
collection, using an explicit radius (default 0.75 m). It does not include hidden layers.
The linear RGB material map encodes authored shader metalness, emissive-surface flag and
calcium-alloy/ceramic flag. These are source material annotations, not measured chemistry.
Both maps use neutral data output and exact source pixel registration. The script updates
the manifest, provenance and SHA-256 inventory while leaving original colour files intact.

## Honest map semantics

- Colour contains baked Cycles illumination tone-mapped with AgX. It is tagged
  baked_lit_color, not pure diffuse reflectance. Runtime relighting cannot remove shadows
  already present in the source.
- Normal passes come from the known rendered source and are transformed into its
  right/up/back camera basis. They are not image-estimated normals.
- Depth comes from world positions projected along the camera forward axis relative to
  the declared layer plane. Bounds include conservative geometry padding.
- Roughness is the exact shader signal including procedural variation; the AOV shares
  that signal. It is not an independently guessed grayscale texture.
- Emission is tone-mapped sRGB with a separately authored runtime intensity. It is not
  an HDR radiance measurement.
- Collections are rendered independently under the same lights. Cross-collection mutual
  shadows are not baked. Runtime proxy-shadow work is separate.
- Proxy files are authoring intent for the physics mission. Mock traversal is not Rapier
  collision evidence.

## Storage and acceptance

Curate runtime PNGs, selected float depth EXRs, manifests, SHA-256 asset indices and recipes. Do not commit dependency
archives, texture caches, intermediate EXR sequences or Blender intermediates. Review both compressed
source bytes and estimated uncompressed/mipped GPU residency: PNG compression is not
GPU residency.

The optional convert_depth.py postprocessor preserves source PNG16 samples in a compact
single-channel float32 ZIP EXR. It updates the manifest, records both digests and retains
the source PNG. Godot 4.7.2 reduces PNG channels to 8 bits; the qualified EXR import preset
keeps FORMAT_RF and the original 65535-step source grid. The actual engine texture-boundary
test in tests/visual/foundry_data_pipeline_test.py verifies values after import, including
adjacent integer values near 0.5. Source precision is separate from the renderer's default-off
tessellated reconstruction and does not imply exact per-pixel live geometry.

An actual selected 1920×1080 Ossuary render produced four converted depth files totalling
606,093 bytes, beside 644,466 bytes of retained source PNGs. Conversion took 8.274 seconds
on this host. This is a storage and CPU authoring observation, not a gameplay frame-time claim.

The distro Blender build available at initial intake lacked OpenImageDenoise. The recipe
detects and records that state. Its 320-pixel, one-sample output is retained as diagnostic
adverse evidence, not selected artwork. Final art uses the official build and denoising.

The initial corridor had a uniform rear wall and excessive repeated ribs. The refined
recipe replaces them with asymmetric torn silhouettes, large real openings and nested
retrofit clusters. A later material experiment produced visibly wood-like vertical bands;
its strong anisotropy was removed in favour of broad world-metre corrosion, quieter
pitting and shader-matched roughness. Retain the comparison images with the qualification
report instead of hiding rejected results.

Headless import, offline Cycles renders, software Godot captures and actual hardware
frame pacing are separate evidence classes. None of the first three proves sustained
60 FPS on the owner's TITAN RTX.

## Primary documentation

- [Blender 4.3 AOV output](https://docs.blender.org/manual/en/4.3/render/shader_nodes/output/aov.html)
- [Render pass meanings](https://docs.blender.org/manual/en/4.4/render/layers/passes.html)
- [Blender 4.3 camera API](https://docs.blender.org/api/4.3/bpy.types.Camera.html)
- [Image-output colour management](https://docs.blender.org/api/current/bpy.types.ImageFormatSettings.html)
- [Godot texture import options](https://docs.godotengine.org/en/stable/classes/class_resourceimportertexture.html)
- [OpenEXR scanline file layout](https://openexr.com/en/latest/OpenEXRFileLayout.html)

The repository's unresolved public licence status remains unchanged. All procedural
geometry and material recipes are original project work. No external mesh, commercial
kit, protected fictional location or third-party texture was copied.
