# Neutral display for authoring inspection

The exhibition's ordinary Lit presentation uses ACES, adjustable exposure, glow and quality-dependent atmosphere. Those settings belong to the presentation. Encoded normal, depth, roughness, material and ambient-occlusion images need a neutral display to be meaningfully inspected.

The visual-lab selector now calls `exhibition.set_debug_view()`. It scopes non-Lit inspection to linear tone mapping at exposure 1, with glow, ordinary fog, volumetric fog and colour adjustment disabled. Exposed background is black. It also hides the live actor and suppresses spatial effects through their public enable interface, including local FogVolumes, particles, effect lights and screen-refraction meshes. Individual FX kind preferences and descriptors are retained.

The renderer and project defaults are unchanged. `inspection_environment.gd` operates only on the exhibition-owned Environment resource. Authored alpha coverage, layer ordering, filtering and source resolution remain active; the result is a composited map view, not a raw texture-file viewer.

## Presentation preferences survive inspection

Entering the first non-Lit view captures the presentation settings. Switching between diagnostic maps does not capture the already neutralized values. The Presentation exposure slider records changes for the later Lit view. Quality changes also update the requested glow and volumetric policy while the effective inspection remains neutral.

Returning to Lit restores the latest requested settings. The actor returns to its previous visibility; effects return to the latest user-requested global enable state. A previously hidden actor or user-disabled FX remains hidden. Loading a different environment while inspecting retains the selected diagnostic and the pending presentation settings.

Source colour uses the same neutral display, so it is not retone-mapped for inspection. Emission response uses the current emissive multiplier and labels display-white clipping explicitly; it is not an HDR luminance measurement. Missing-map fallbacks, alpha cutout and composited overlap remain renderer policies.

Telemetry records the current surface_view and inspection_active state, so the reduced diagnostic workload remains distinct from ordinary Lit presentation. The full-HD lab capture includes the explanatory note and the ordinary Z/X depth-movement hint.

The UI routes through the exhibition wrapper. Direct `compositor.set_debug_view()` remains available to low-level renderer users, who own their Environment policy. The integrated rendered-gallery suite now uses the wrapper too.

## Actual qualification

`tests/visual/compositor-inspection-smoke.gd` exercises the real selector signal and scene lifecycle: raw-to-raw changes, invalid inputs, exposure/quality/FX edits during inspection, environment changes, initially hidden actor state and restoration to Lit.

`tests/visual/compositor-inspection-render.gd` loads the unchanged full-resolution Ossuary pack. It first renders genuine normal and depth maps with a separately constructed neutral Environment, independently of the new helper. It preserves an actual adverse normal-map image with ACES, non-unit exposure, atmosphere and ordinary scene augmentation. It then uses the lab API and compares untouched decoded RGBA8 images to those independent neutral references. There is no pixel postprocessing.

The runner also executes the corrected original-art fractional-motion and foreground-crossing witness. Source identities, native imports, output hashes, actual adapter names, complete logs and adverse images are preserved by the branch-only CI workflow.

Actual software Vulkan run [48697065934](https://github.com/techrote/ENTROPY-STATION/actions/runs/48697065934), source `d443a6f1ed4939dd7b634c95865fffab985afe43`, passed all seven gates. The lifecycle test passed 118 checks. The rendered test passed 56 checks: both normal and depth inspection PNGs were byte-identical to independently rendered neutral references. All 26,656 interior samples were unchanged. The adverse ACES/exposure/fog image changed all samples with mean absolute RGB difference 0.2623.

The same run passed the corrected motion suite with 201 checks, including the real source-mask actor crossing and all fractional camera phases. Exact receipts and untouched captures are preserved under `presentation/layered/evidence/inspection-run-48697065934/` on branch `work/visual-inspection-evidence-48697065934`.

The subsequent telemetry labels and full-HD lab-layout capture are prepared for their own exact-source rerun. Software Vulkan pixel correctness does not qualify the Windows/TITAN RTX performance target.
