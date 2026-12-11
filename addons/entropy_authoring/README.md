# Orbital Foundry authoring

This addon validates and previews reusable pre-rendered environment packs. It does not
create authoritative bodies, simulate atmosphere, or infer physical geometry from paintings.
A new environment is introduced through assets and a manifest without renderer source changes.

## Preview in Godot

Enable **Project → Project Settings → Plugins → Entropy Orbital Foundry**. Open the
Orbital Foundry dock, browse to an environment.json, and select **Validate + preview**.
The dock decodes the actual assets, checks dimensions and metadata, then opens the pack
in one 3D preview viewport. Invalid input retains the previous visible pack and selected map view. Valid reloads also retain the map selection, pan and response controls.

The preview provides layer visibility and solo controls; normal, emissive, depth,
roughness, alpha and AO views; continuous camera pan; a movable worklight; relighting
strength; and optional tessellated depth reconstruction. A coarse displaced plane cannot
recover every occlusion boundary in baked geometry. Ordinary presentation uses the full
resolution original colour assets.

Every non-Lit map selection switches the preview to a neutral display: linear tone mapper,
exposure one, no glow, fog or colour adjustment. Returning to Lit restores its prior Filmic
presentation settings. These are composited map views with authored coverage and texture
filtering, not raw texel readouts. Depth codes use each layer's declared range; a composite
is not one shared metric depth scale. Emission shows the current multiplier and clips above
display white. The dock labels these limits beside its map selector.

The actual editor dock scrolls vertically so the final layer controls and complete validation
report remain reachable in a short panel. Horizontal scrolling is disabled, and its minimum
width includes the vertical scrollbar. Clear retires preview layer/texture references and
retains the selected map choice for the next valid load. The addon owns its small inspection policy and has no unconditional
presentation dependency. The optional layered renderer is tool-enabled for real EditorPlugin
use; enabling the addon does not modify the project's presentation defaults.

The addon may be enabled before the compositor is integrated. Validation remains usable;
the dock reports the missing compositor rather than substituting a flattened preview.

## Import an independent pack

1. Copy curated colour and auxiliary assets into a new directory under
   content/architecture/. Keep Blender caches and intermediate render sequences outside Git.
2. Write a v2 manifest using environment_v2.schema.json. Retain the authored camera
   calibration and physical reference scale. Explicitly identify estimated auxiliary maps.
3. Include source rights, source revision, recipe/prompt references, straight-alpha policy,
   actual pixel dimensions, and an asset SHA-256 inventory.
4. Supply independent collider/interaction geometry. Alpha silhouettes are not colliders.
   Include entry, exit, machinery and door anchors as needed by the sibling simulation.
5. Run the command below, then preview the pack and inspect edges, source map alignment,
   moving lights, foreground coverage, and the authored camera.
6. Add an entry to content/architecture/catalogue.json with id, title, description and
   manifest fields. The manifest value is a res:// project-relative path.

~~~sh
python3 addons/entropy_authoring/validate_environment.py \
  content/architecture/new_room/environment.json --project . --verify-index
~~~

Version 1 foundation manifests remain supported. The shared schema in schemas/ is
unchanged. Version 2 is an additive mission-owned contract for convergence review.

## Coordinates and channels

| Field | Meaning |
|---|---|
| extent_m | Width and height of the authored image in the camera plane, metres |
| camera.position_m, target_m, up_xyz | Canonical sector coordinates defining the authored camera basis |
| depth_m | Layer-plane distance away from the camera target, positive away from the camera |
| offset_m | Optional horizontal/vertical displacement in that camera basis |
| parallax | Continuous camera-pan response, without integer pixel rounding |
| albedo | Historical key for RGB source; surface_kind identifies true albedo versus baked-lit colour |
| normal_space | camera_opengl or tangent_opengl; +X right, +Y up, +Z towards the camera |
| depth_encoding | Linear forward-depth offset with explicit min_m, max_m and source truth |
| map_color_spaces | Normal, depth, roughness, masks and AO are linear data; emissive is sRGB here |
| colliders | References to separately authored geometry, never inferred from pixels |
| fx_regions | Presentation requests in canonical XYZ with stable IDs and optional source entity IDs |

Depth reconstruction decodes offset = min_m + sample × (max_m − min_m).
Positive offsets move away from the authored camera. These Blender packs derive the map
from world-position passes transformed into the camera basis, not monocular estimation
and not Euclidean distance along a perspective ray. The source PNG has 16-bit normalized
samples. Godot 4.7.2 decodes PNG into 8-bit channels, so using that PNG directly produces
runtime steps of (max_m − min_m) / 255 metres. Do not claim 16-bit runtime precision from
the source filename. The qualified convert_depth.py postprocessor retains the PNG and
writes its exact integer/65535 values into a single-channel float32 ZIP OpenEXR.

Colour is stored as straight-alpha PNG. Auxiliary maps are registered to its exact pixel
dimensions. Do not gamma-decode normals as colour or reconstruct their blue channel
with a two-channel tangent-normal import setting. The generated normals retain all
three signed camera-basis components encoded into RGB.

## Pin texture imports and preserve depth precision

~~~sh
python3 art_source/convert_depth.py --project . --output /tmp/depth-conversion.json
python3 addons/entropy_authoring/apply_import_presets.py --project . --output /tmp/texture-presets.json
godot --headless --editor --import --path .
python3 addons/entropy_authoring/apply_import_presets.py --project . --check
python3 tests/visual/foundry_data_pipeline_test.py --godot godot --receipt /tmp/texture-precision.json
~~~

Both Python commands optionally accept explicit environment.json paths. Conversion is
independent of the frozen Blender recipe, retains and indexes source PNGs, updates only
depth-map references, and records input/output SHA-256 values. It refuses RGB sources
whose channels disagree. The bounded EXR reader accepts ordinary single-part scanline
images and rejects deep/multipart headers before any image decode.

The preset retains RGB camera normals with normal compression disabled, disables
automatic 3D compression changes, generates mipmaps, preserves straight alpha and
leaves source files untouched. Colour plates receive alpha-border colour dilation;
linear auxiliary channels do not. Existing resource UIDs and remap metadata survive.
PNG uses lossless import; calibrated float EXR uses VRAM Uncompressed so its R channel
remains Image.FORMAT_RF. sRGB conversion remains a shader sampler responsibility.

The independent engine test imports a 16-bit witness, its converted EXR and a deliberately
non-reconstructable RGB normal. Actual Godot 4.7.2 returns RGB8 for the PNG and RF for the
EXR, preserves adjacent 32768/65535 and 32769/65535 values, retains all normal RGB bytes,
and supplies mipmaps. It tests data fidelity; it is not a hardware performance benchmark.

## Safety and error reporting

validate_environment.py is a standard-library CLI suitable for CI. It rejects traversal,
encoded/control-character paths, external URLs, hidden path components, symlink escapes,
oversized files/images, dimension mismatches, missing assets, invalid depth calibration,
nonfinite data, duplicate IDs, unsafe SVG declarations, and inconsistent camera clips.
It can verify an exact asset inventory and reports paths to every failed field.

manifest_importer.gd is the Godot-facing reader used by the editor dock. It reports
decoded dimensions and estimated uncompressed RGBA residency including mipmaps.
Filesystem symlink containment and inventory digests are CI gates: run the Python
validator before accepting a third-party pack. Preview is not a rights audit or proof
that a physical proxy is correct.

~~~sh
python3 tests/visual/foundry_validation_test.py
godot --headless --path . --script tests/visual/foundry_import_smoke.gd
~~~

## AI source separation

An AI painting without isolated alpha layers is a concept or distant radiance plate.
Do not label it a geometry-derived normal/depth source. A defensible AI asset workflow
retains the original image, prompt, creation tool, rights statement, segmentation masks,
manual corrections and calibration assumptions. Author independent foreground cutouts
and geometry proxies. Auxiliary estimates must use reference: estimated, remain bounded
artistic depth, and be checked in motion. A plausible map alone is not a metric reconstruction.

The optional shared/*_vista.png sources are original ImageGen contributions coordinated
by the parent. They are sampled only as unlit distant radiance. Those layers have no
normal, depth, roughness or emissive map claims. The exact input SHA-256 is recorded in
each manifest. The Blender background remains reproducible as a procedural fallback.

## Actual dock qualification

The dedicated source-bound runner exercises the shipped load button, map OptionButton and
Clear control against original authored art. It compares actual normal/depth viewport PNGs
with a fresh independent neutral Environment and preserves the former Filmic results. It
also activates the actual EditorPlugin in an isolated generated project, checks valid load,
invalid retention, resource clearing and plugin disable/reenable, and repeats standalone
validation with the compositor physically absent. Shared `project.godot` stays unchanged.

~~~sh
xvfb-run -a -s "-screen 0 1920x1080x24" \
  python3 tests/visual/foundry_dock_run.py --godot /path/to/godot \
  --output out/foundry-dock-evidence
~~~

The runner requires fresh `out/foundry-dock-projects` directories and actual Forward+
rendering; dummy headless output is not accepted as pixel evidence. Software Vulkan proves
the editor path and display correctness, not sustained owner-GPU performance.

See [the exact component qualification](QUALIFICATION-002.md) for runtime map pixels,
actual EditorPlugin execution, standalone validation, before/after scrolling screenshots,
source identities and the preserved first editor scheduling failure. The focused scroll
component can be run with `--modes editor-scroll`; it does not repeat the pixel suite.
