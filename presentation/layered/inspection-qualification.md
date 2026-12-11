# Neutral display for authoring inspection

The exhibition's ordinary Lit presentation uses ACES, adjustable exposure, glow and quality-dependent atmosphere. Those settings belong to the presentation. Encoded normal, depth, roughness, material and ambient-occlusion images need a neutral display to be meaningfully inspected.

The visual-lab selector now calls `exhibition.set_debug_view()`. It scopes non-Lit inspection to linear tone mapping at exposure 1, with glow, ordinary fog, volumetric fog and colour adjustment disabled. Exposed background is black. It also hides the live actor and suppresses spatial effects through their public enable interface, including local FogVolumes, particles, effect lights and screen-refraction meshes. Individual FX kind preferences and descriptors are retained.

The renderer and project defaults are unchanged. `inspection_environment.gd` operates only on the exhibition-owned Environment resource. Authored alpha coverage, layer ordering, filtering and source resolution remain active; the result is a composited map view, not a raw texture-file viewer.

## Presentation preferences survive inspection

Entering the first non-Lit view captures the presentation settings. Switching between diagnostic maps does not capture the already neutralized values. The Presentation exposure slider records changes for the later Lit view. Quality changes also update the requested glow and volumetric policy while the effective inspection remains neutral.

Returning to Lit restores the latest requested settings. The actor returns to its previous visibility; effects return to the latest user-requested global enable state. A previously hidden actor or user-disabled FX remains hidden. Loading a different environment while inspecting retains the selected diagnostic and the pending presentation settings.

Source colour uses the same neutral display, so it is not retone-mapped for inspection. Emission response uses the current emissive multiplier and labels display-white clipping explicitly; it is not an HDR luminance measurement. Missing-map fallbacks, alpha cutout and composited overlap remain renderer policies.

The UI routes through the exhibition wrapper. Direct `compositor.set_debug_view()` remains available to low-level renderer users, who own their Environment policy. The integrated rendered-gallery suite now uses the wrapper too.

## Actual qualification

`tests/visual/compositor-inspection-smoke.gd` exercises the real selector signal and scene lifecycle: raw-to-raw changes, invalid inputs, exposure/quality/FX edits during inspection, environment changes, initially hidden actor state and restoration to Lit.

`tests/visual/compositor-inspection-render.gd` loads the unchanged full-resolution Ossuary pack. It first renders genuine normal and depth maps with a separately constructed neutral Environment, independently of the new helper. It preserves an actual adverse normal-map image with ACES, non-unit exposure, atmosphere and ordinary scene augmentation. It then uses the lab API and compares untouched decoded RGBA8 images to those independent neutral references. There is no pixel postprocessing.

The runner also executes the corrected original-art fractional-motion and foreground-crossing witness. Source identities, native imports, output hashes, actual adapter names, complete logs and adverse images are preserved by the branch-only CI workflow.

At this source checkpoint the new rendered witness is pending. A pass must cite its exact source and evidence receipt. Software Vulkan pixel correctness does not qualify the Windows/TITAN RTX performance target.
