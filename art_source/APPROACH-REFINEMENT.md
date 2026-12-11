# Selected exterior docking approach refinement

**Selected after independent parent and foundry review of the actual matched Godot frames.** Exactly one bounded original-art candidate was produced for `orbital_approach`. It is an
additive recipe over the unchanged, byte-authenticated ES-FOUNDRY-002.3 base.
The superseded exterior pack and its actual Godot frame remain exact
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

## Reproduce the selected source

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
not qualify hardware performance. Parent and foundry inspected the matched frames and selected the candidate.
No further art variant was generated or requested.

The original orbital AI provenance contains a retained prompt summary only.
Its exact original prompt is not recoverable, and the summary is not presented
as verbatim or as a deterministic regeneration procedure. The original PNG,
Git blob, native dimensions, generation method and rights statement remain
preserved. Reproduction uses those retained pixels.

## Exact selected handoff

| Identity | Value |
| --- | --- |
| Recipe | `art_source/refine_orbital_approach.py`, ES-FOUNDRY-002.5-APPROACH1 |
| Recipe SHA-256 | `0b9c8df6ee4748be72d3578865fd642fdc2cfef3d2dacd745861036706480ff7` |
| Recipe source commit | `88050f1a467768d04a7b7db55324e7ac41ff3630` |
| Successful render/comparison run | [48698480829](https://github.com/techrote/ENTROPY-STATION/actions/runs/48698480829) |
| Published art/evidence commit | `b8248b26d8aedca0d6ef383037e4124ca4be5306` |
| Runtime pack subtree | `eca045bd695c965b425ec247cbc74977ce17eafa` |
| Manifest Git blob | `36e399ba7471ce7d24b888a236dbab2e013efc66` |
| Index Git blob | `3f287b81325d3d9791b69472d4acff98e3129f92` |
| Original painting Git blob | `a2a713b294ef7c045aaf56e0ff15aa85090e2f02` |
| Original painting SHA-256 | `fa98dff76fcf2f4433bd47fb1b007e6c036478034e80c0e576e34028640e136c` |

The [selection index](evidence/approach-selection.json) binds the source, unchanged
painting, pack, original frame and matched images to their exact identities.
The [matched camera receipt](evidence/approach-48698480829/matched-comparison.json)
confirms 1920×1080 and an identical runtime camera. Its FOV 29.193151474 degrees
includes the exhibition zoom; authored perspective FOV 31.417275658 degrees and
the 32×18 m target calibration remain unchanged.

- [Matched before](evidence/approach-48698480829/approach-before/orbital-approach-before.png)
- [Matched selected after](evidence/approach-48698480829/approach-after/orbital-approach-after.png)
- [Selected ordinary presentation with FX](evidence/approach-48698480829/approach-after/orbital-approach-after-presentation.png)

The selected pack contains 26 indexed files totaling 11,165,092 bytes, compared
with 13,200,361 bytes previously. The recipe counted 405 mesh constructions;
curve primitives, lights and camera are separate. The workflow render receipt
reports 107.122 seconds of offline CPU production. Neither figure is a gameplay
performance measurement.

All actual-file manifest/index validation, depth conversion, reviewed import
presets, native Godot import, five-pack validation and scope checks passed.
The scope receipt proves that only the exterior pack changed and the original
painting bytes did not. The actual Forward+ Vulkan renderer was llvmpipe,
reported explicitly as software. No hardware 60/120 FPS acceptance is claimed.

The near hardware remains sparse and dark to protect the distant composition.
Its procedural material microdetail still falls short of the painted radiance;
that draft limit is retained. No geometry was brightened merely to expose
its construction. Independent alpha layers, authored normals/depth and foreground
coverage remain available to the interactive diagnostics.

Geometry and materials are original project-authored work. No external mesh,
commercial kit or protected fictional location was copied. The existing public
project licence remains undecided; this refinement does not invent a new grant.
