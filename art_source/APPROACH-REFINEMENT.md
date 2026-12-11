# Exterior docking approach refinement candidate

This is one bounded original-art candidate for `orbital_approach`. It is an
additive recipe over the unchanged, byte-authenticated ES-FOUNDRY-002.3 base.
The previously selected exterior pack and its actual Godot frame remain exact
recoverable checkpoints. No other environment is regenerated or replaced.

## Artistic correction

The original full-HD exterior has a broad regular ribbed band and repeated tall
lamp posts. In the actual game camera these resemble a brown fence and obscure
the immense orbital painting. The candidate replaces them with sparse broken
docking trusses, asymmetric service structures, keyed pressure couplings,
localized harnesses and fractured near jaws. Source alloys use cool graphite
and worn metal with localized oxidation; their world-metre procedural texture
coordinates remain unchanged.

Large openings are absence of authored source geometry. They are not erased
pixels in a flattened composite. Four independent Blender collections still
produce genuine alpha, camera-space normals, authored depth, emission and
roughness. The original AI vista pixels are retained unchanged.

The actual perspective camera calibration is inherited. The visual traversal
datum remains Y=-5.5 m and the actor placement stays unchanged. The new nominal
grating top is Y=-5.545 m, leaving the same explicit 0.045 m visual clearance used
by the selected refined interiors. This is authoring intent, not contact
simulation. The machinery anchor matches its newly authored service controller.

## Reproduce one candidate

Copy the exact retained `content/architecture/shared/orbital_vista.png` into the
temporary output tree before rendering. Keep temporary tools under a directory
with `.gdignore` so native Godot import does not scan Blender startup files.

~~~sh
blender -b -t 2 --python-exit-code 1 \
  --python art_source/refine_orbital_approach.py -- \
  --output-root out/approach-foundry --work-dir out/approach-internal \
  --resolution 1920 --samples 32 --environments orbital_approach
python3 art_source/convert_depth.py --project out/approach-foundry
python3 addons/entropy_authoring/apply_import_presets.py --project out/approach-foundry
python3 addons/entropy_authoring/validate_environment.py --project out/approach-foundry --verify-index
~~~

The recipe rejects every environment ID other than `orbital_approach`. Its
manifest records the new source hash, unchanged base hash, actual camera,
original painting digest, geometric map semantics, floor reference and previous
artifact/render identities. It never writes to the retained shared painting.

## Comparison and acceptance boundary

The isolated workflow first captures the currently selected exterior, then
stages the single new pack, imports its native resources and captures the same
camera/actor/survey-light setup. Transient effects are disabled for this matched
architecture pair; a separate candidate presentation frame enables effects.
Original reference frame:
`73b2cb02a0bda387f592e3dbb86811a38557f815`,
`presentation/exhibition/evidence/run-48693827043/exhibition/05-orbital_approach.png`.

All new Blender layers are 1920×1080, 32 samples, official Blender 4.3.2 with
OpenImageDenoise. Godot comparisons use Forward+ through software Vulkan and do
not qualify hardware performance. Selection follows inspection of the actual
matched frames; this document does not claim acceptance in advance.

The original orbital AI provenance contains a retained prompt summary only.
Its exact original prompt is not recoverable, and the summary is not presented
as verbatim or as a deterministic regeneration procedure. The original PNG,
Git blob, native dimensions, generation method and rights statement remain
preserved. Reproduction uses those retained pixels.
