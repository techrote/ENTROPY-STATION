# Stratified environmental presentation

ES-LAYERED-VISUAL-RENAISSANCE-002. Experimental / Draft / HOLD.

This module presents pre-rendered RGBA architecture on depth-tested carriers in
Godot's ordinary 3D scene. Real models, particles, lights and shadow proxies use
that same scene and depth buffer. A carrier is usually a single quad: the building
detail remains in the original artwork, not a replacement realtime environment.
There is no full-resolution viewport per layer.

The visual exhibition is the ordinary user-facing entry point. This document is
for environment authors and integration developers.

## Integration

Use a preload name such as LayeredRenderer. Godot already has a native class named
Compositor, so a GDScript constant with that name is invalid.

~~~gdscript
const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const EnvironmentStreamer = preload("res://presentation/layered/environment_streamer.gd")

var artwork := LayeredRenderer.new()
var preparation := EnvironmentStreamer.new()

func _ready() -> void:
    add_child(artwork)
    preparation.renderer = artwork
    add_child(preparation)
    preparation.environment_ready.connect(_environment_ready)
    preparation.environment_failed.connect(_environment_failed)
    preparation.request_environment("res://content/architecture/example/environment.json")

func _environment_ready(_ticket: int, _id: String, _receipt: Dictionary) -> void:
    artwork.configure_camera($Camera3D)
    artwork.set_camera_zoom(1.08)

func _environment_failed(_ticket: int, errors: Array) -> void:
    # Keep the current environment visible and show actionable errors in the UI.
    print(errors)
~~~

The synchronous load_manifest(path_or_dictionary) entry point is useful in an
import preview, tests and controlled startup. It is transactional: texture failure,
dimension mismatch and invalid metadata leave the previously active environment
untouched. The streamer prepares resources before calling that same entry point.

| Method | Purpose |
|---|---|
| load_manifest(source) | Validate, stage and atomically replace environment carriers. Returns ok/errors/warnings/id/generation. |
| configure_camera(camera, aspect) | Configure the declared reference projection and camera frame. |
| set_camera_pan(Vector2) | Continuous art-frame pan in metres. No integer rounding or fixed-tick snapping. |
| set_camera_zoom(float) | Continuous framing change, bounded to 0.25–8. |
| set_quality(name) | full, balanced or performance. Preserves every layer and original texture resolution. |
| set_layer_visible(id, bool) | Inspect or hide a specific layer without destroying it. |
| solo_layer(id) | Show only one layer; an empty id restores all layers. |
| set_debug_view(name) | lit, albedo, normal, emissive, depth, alpha, roughness, ao or material. |
| set_normal_strength(float) | Scale authored normal response for comparison. |
| set_emission_strength(float) | Scale emissive response independently of dynamic lights. |
| set_depth_enabled(bool) | Enable optional calibrated tessellated reconstruction; off by default. |
| art_to_sector(point), sector_to_art(point) | Convert between the declared artwork camera frame and canonical sector metres. |
| get_manifest(), get_layer_records() | Return copies for inspection; no mutable materials or nodes escape through these APIs. |
| get_statistics() | Layer, triangle, resource, quality and logical memory statistics. |
| clear_environment() | Hide and retire the owned carrier container and texture references. |

The module does not move authoritative bodies, infer collisions from pixels, solve
habitat state, install a physics backend or change shared project settings.
It consumes completed entity snapshots through the optional presentation adapter
below. Producing those authoritative snapshots and environmental events remains
the responsibility of the exhibition's identified mock source or sibling systems.

## Completed snapshots and hybrid actors

snapshot_interpolator.gd accepts immutable shared v1 entity records. The foundation
entity schema intentionally has no transport timing fields. Pass a completed tick
and a monotonically increasing snapshot sequence alongside a bare record; explicit
timing takes precedence over the optional fields on exhibition mock records.

~~~gdscript
const HybridActor = preload("res://presentation/layered/hybrid_actor_presenter.gd")
var actor_view := HybridActor.new()

func configure_actor(visual_model: Node3D) -> void:
    add_child(actor_view)  # This parent defines the canonical sector origin.
    actor_view.adopt_live_model(visual_model)  # Transfers visual subtree ownership.
    actor_view.set_interpolation_period(1.0 / 60.0)

func completed_physical_snapshot(record: Dictionary, tick: int, sequence: int) -> void:
    var receipt: Dictionary = actor_view.submit_snapshot(record, tick, sequence)
    if not receipt.ok:
        print(receipt.reason)
~~~

The pure interpolator stores exactly two lightweight pose records. It copies
positions, quaternions and optional velocities; it does not retain inventory,
damage state, solver handles or caller-owned arrays. Position lerp and quaternion
slerp stay inside the completed sample interval. Sampling never extrapolates or
updates physical authority. Duplicate/stale ticks or sequences, older generations,
invalid quaternions and nonfinite coordinates are rejected. A sector or physics
domain handoff must advance the generation and cuts directly to the destination.
An explicit cut flag handles same-sector teleports without sweeping across rooms.

The Node3D adapter can present an owned live model, a normal/emissive RGBA card or
both. load_sprite(layer_metadata, size_m, foot_offset_m) uses the same validated
texture contract as environments; set_representation accepts live_model, sprite or
hybrid. The card's origin is its feet and its depth testing is ordinary 3D depth
testing. Card depth reconstruction is unsupported; use a live model for that
geometry. Collision objects and interaction areas anywhere in an adopted subtree
are rejected so the presentation cannot accidentally move authoritative bodies.

Automatic presentation blends once from the displayed pose to each newly arrived
completed pose over the configured source period, then holds. It does not cycle
the engine's physics interpolation fraction when no new source arrives, which
would rewind a stationary buffer. This supplies smooth 120 Hz presentation from
60 Hz arrivals with bounded one-period visual latency and no predicted motion.
Applications with a common render clock may set automatic_interpolation=false and
call apply_interpolation(fraction), or use sample_at_tick on the pure interpolator.
Built-in physics interpolation is disabled on the adapter to avoid double delay.
Diagnostic controls can set interpolation_enabled=false for the latest exact pose.

The regression suite consumes the actual JSON entity fixture, exercises arrival
and generation ordering, checks read-only ownership, holds across missing updates,
simulates 120 Hz display steps and bounds the buffer after a longer source stream.
Rendered witnesses separately check cards behind and through real cutout coverage.

## Artwork and canonical coordinates

Canonical sector space is metres, +X right, +Y up, +Z out of the XY plane. The
default authored camera sits at (0, 0, 32), looking towards (0, 0, 0), with +Y up.
In that default frame a layer at depth_m = 5 is placed at sector z = -5.
A foreground layer at depth_m = -2 is at z = +2. Actors at z = 0 therefore
occlude the rear layer and are occluded by an opaque part of the foreground.

Depth is defined in the authored camera frame. For an explicitly tilted source
camera the renderer constructs a basis from camera.position_m, camera.target_m
and camera.up_xyz. Every carrier uses that basis, rather than rotating the live
camera away from an unrelated flat image. Authored camera normals transform
through the same basis. Independent collider, light, actor and interaction
coordinates remain canonical sector positions.

Side and oblique manifests use orthographic projection. Oblique is honest only
when the offline source camera and world calibration are actually oblique.
Changing the metadata label does not create an oblique source. Perspective uses
the declared vertical FOV. The importer/pack provenance must identify the source
projection; the renderer cannot establish it from a flattened image.

For perspective artwork, each image carrier is scaled by

    q = (reference_camera_distance + layer_depth) / reference_camera_distance

so its source pixels register at the authored camera. Carrier XY offsets and
extents are specified in metres at the reference target plane. This scaling is
necessary for separate images rendered by the same perspective camera to retain
their reference framing.

Parallax is an explicit, authored screen-space response relative to camera pan.
For an orthographic camera, the carrier translation is pan × (1 − parallax).
For perspective, it is pan × (1 − parallax × q). After projection this produces
the intended movement without adding a second accidental depth multiplier.
It is an artistic presentation transform, not a change to physical geometry.

The camera and carrier positions remain floating-point throughout. The owner
reference was inspected at dotsandmaps commit
b9f3270137c21364241662732fbea82363d6d232. Its integer-rounded CSS offsets are not
copied; this implementation explicitly tests 0.001 m increments.

## Coverage, ordering and occlusion

| Coverage | Shader path | Intended use and limits |
|---|---|---|
| opaque | Opaque colour and depth write; alpha is ignored. | Astronomical backing, genuinely opaque images. |
| cutout | Opaque depth write with an explicit alpha cutoff. | Structural silhouettes, pressure ribs, foreground bulkheads and holes that must admit actors/FX. Soft source edges become coverage edges. |
| blend | Straight-alpha blending with an opaque-core depth prepass. | Glass, soft atmospheric plates and semi-transparent details. Intersecting blended objects retain Godot's object-sorting limits. |

Layers are deterministically listed back-to-front by descending depth_m, then
ascending order and lexical id. Exact-depth ties receive a bounded geometric
offset of less than one millimetre, reduced further when adjacent depths are
closer. Material priority remains zero so ordinary live actors and FX can
interleave by depth. The tie adjustment is presentation-only and appears in
diagnostic layer records.

The renderer never disables depth testing for the architectural carriers.
Cutouts discard transparent image areas before writing depth. A live actor or
spatial effect can therefore pass through a genuine aperture, be hidden by a
foreground column, or pass in front of that column.

Blend is not order-independent transparency. Long transparent surfaces crossing
one another, particles intersecting glass and semitransparent live actors may
still sort incorrectly. Split such authored content into meaningful depth
regions, use opaque/cutout coverage for solid architecture, and retain adverse
screenshots when a scene needs a different policy. Do not claim that a render
priority solves arbitrary intersection.

Source RGB is straight alpha. Importers should dilate sensible neighbouring RGB
into transparent borders while leaving alpha unchanged, generate mipmaps, and
avoid lossy colour contamination around cutouts. The shader does not multiply
RGB by alpha before lighting. Premultiplied source declarations are rejected;
convert them offline rather than silently dividing unstable near-zero pixels
inside the runtime shader. The rendered comparison fixture retains both blend
and cutout results, making their different edge behaviour visible.

## Relighting and auxiliary maps

Colour artwork is sampled as sRGB and converted by Godot to linear shading
values. Normal, depth, roughness, AO and material data are sampled without sRGB
decoding. Emissive is tagged separately as srgb or linear; a linear HDR source
uses the corresponding linear sampler. Emission can exceed 1 before the
exhibition's exposure, glow and tone mapping.

Normal maps encode +X to the source image's right, +Y up and +Z towards the
reference camera, mapped from [-1, 1] to [0, 1]. camera_opengl and tangent_opengl
are accepted for these front-facing carriers. Full RGB is transformed explicitly
through the model/view normal matrices; the blue channel is not silently
reconstructed through a normal-map compression hint. The authoring pipeline
must keep those maps in a suitable lossless/data format.

surface_kind = albedo means unlit reflectance suitable for ordinary dynamic
shading. surface_kind = baked_lit_color means the image already contains lighting
and often tone mapping. The latter preserves an explicit fraction of the source
as emission and adds a separately controlled dynamic response. This is useful
artistic relighting, not recovered physically accurate albedo or a radiometric
reconstruction. Existing painted or rendered illumination cannot be perfectly
removed by adding a normal map.

Optional maps must match the colour image's pixel dimensions. The runtime checks
actual loaded dimensions, not just metadata. material masks have an encoded
diagnostic view; no new authoritative material/physics classification is inferred
from them. Roughness and AO feed the surface shader when supplied. AO affects
ambient response, not the direct light term by default.

Useful layer fields beyond the foundation core include:

~~~json
{
  "dimensions_px": [1920, 1080],
  "color_space": "srgb",
  "alpha_encoding": "straight",
  "surface_kind": "baked_lit_color",
  "normal_space": "camera_opengl",
  "map_color_spaces": {
    "normal": "linear",
    "depth": "linear",
    "emissive": "srgb",
    "roughness": "linear"
  },
  "normal_strength": 0.65,
  "emission_strength": 1.6,
  "baked_preserve": 0.7,
  "relight_strength": 0.45,
  "roughness": 0.8,
  "alpha_cutoff": 0.42,
  "lit": true,
  "cast_shadow": false
}
~~~

## Optional depth reconstruction

The depth map is a linear, normalised encoding of signed offsets from the
carrier's declared depth. A value r reconstructs

    offset_m = min_m + r × (max_m − min_m)

and moves the vertex away from the authored camera for positive offsets.
The metadata requires mode = linear_offset, a finite increasing min/max range,
and reference = authored_geometry or estimated. Estimated depth remains labelled
as a visual estimate; assigning metre units does not make a monocular prediction
physically calibrated.

Source bit depth and runtime sample precision are separate facts. Godot 4.7
imports PNG channels at at most 8 bits, including a 16-bit source PNG. Before
filtering, that quantizes this encoding to roughly `(max_m-min_m)/255`. The
runtime guard warns on PNG depth. A precision-preserving package must supply a
linear EXR and qualified import settings retaining a floating-point red channel;
merely changing the extension or enabling HDR compression is not sufficient.
The foundry's source-to-runtime precision witnesses document its chosen decoder,
conversion and imported image format. Fine depth support must never be inferred
solely from the source file's bit-depth header.

Reconstruction is disabled in the ordinary presentation by default. When enabled,
a bounded quad grid samples the source depth at its vertices. Perspective XY
coordinates, including each carrier's authored offset, follow the reference
camera rays so sampled vertices preserve source registration. Texture
interpolation between vertices remains a tessellated approximation. Culling
bounds include the complete possible XYZ displacement, including wider rays near
the image edges. The ordinary GPU projection writes depth; the shader does not
write an ad-hoc fragment DEPTH value.

This is tessellated depth reconstruction, not exact per-pixel geometry. Thin
occluders and abrupt discontinuities can produce stretched triangles or silhouette
changes during motion. Source alpha still clips coverage, but it cannot repair an
incorrectly stretched triangle. Keep the plain carrier as a comparison, preserve
the adverse result, increase only the necessary grid density, or author a
selective proxy for geometry that needs stronger spatial behaviour.

Quality caps reconstruction at 64 subdivisions per direction for full, 32 for
balanced and 12 for performance, further limited by the layer's requested
depth_subdivisions. Depth-disabled layers use one quad. All quality levels retain
the source artwork and layer count; parent systems scale FX, shadows and sampling
separately.

## Independent approximate shadows

shadow_proxy_set.gd creates shadow-only boxes or elliptical cylinders from simple,
independently authored metadata. These are presentation geometry, with no
RigidBody, StaticBody or collision generation. They can be inspected explicitly
without replacing the pre-rendered architecture.

~~~gdscript
const ShadowProxies = preload("res://presentation/layered/shadow_proxy_set.gd")
var blockers := ShadowProxies.new()
add_child(blockers)
var result := blockers.load_proxies([
    {"id": "pressure_rib", "shape": "box",
     "position_m": [0.0, 0.0, 1.0], "size_m": [1.0, 3.0, 0.3],
     "rotation_rad": [0.0, 0.0, 0.0]}
])
blockers.set_preview_enabled(false)
~~~

Positions are canonical sector metres. Calibrate the proxies against the
corresponding artwork, especially when art has exaggerated parallax. A coarse
shadow blocker is only an approximation to a complex baked silhouette. Proxies
default to shadow-only rendering; the diagnostic preview intentionally reveals
their geometry. Structural carriers themselves cast no shadows unless the author
explicitly sets cast_shadow, avoiding the accidental shadow of an entire flat
image sheet.

## Streaming, lifetime and safety

The streamer retains one active preparation and only the latest requested
manifest. At most four texture loads run concurrently by default, with a hard
configuration bound of eight. A new request invalidates the old ticket, stops
submitting its queued textures, consumes already running loads, and never
publishes a stale result.

Godot's threaded loader has no cancellation API. Existing requests must finish;
the ticket fence prevents their output becoming visible. Await
cancel_and_drain() before retiring a streamer to avoid its bounded shutdown join.
The normal traversal path does not block on unfinished load_threaded_get calls.

Completed texture references remain alive until the compositor owns them. The
previous environment is hidden and detached only after the new stage validates.
Its node container is freed at the next frame; no old texture references remain
in the compositor. No application-wide, permanently growing texture cache is
introduced.

Runtime guards reject unsafe virtual paths, encoded or parent traversal,
executable resource types, invalid calibration, nonfinite coordinates, duplicate
IDs, oversized dimension declarations and conflicting dimensions for a shared
texture. Exported packs use project-relative res:// assets. Physical filesystem
symlinks and provenance are checked by the authoring pack validator; the runtime
does not claim a filesystem sandbox around arbitrary editor directories.

Safety limits are 256 layers, 8192 pixels per texture dimension and a 1536 MiB
logical RGBA8 preparation estimate. That estimate counts shared textures once.
Sector-local vector components are limited to magnitude 100000, preventing finite
JSON doubles from overflowing the renderer's vector representation. Large world
origins belong in the separate sector-origin architecture. Normal/relight response
is bounded to 4 and authored emissive response to 128.
It is not a measurement of compressed residency, HDR bytes, driver allocations or
actual VRAM. The inspector labels it accordingly. The full authoring validator
handles the richer v2 package schema; this lightweight runtime guard preserves
foundation-v1 intake and permits additive integration metadata.

## Alternatives and selection

| Approach | Assessment for this mission |
|---|---|
| Depth-tested textured carriers | Selected. Preserves authored detail, uses ordinary clustered lighting and permits live 3D depth interleaving. |
| Independent full-resolution viewport for every image | Not selected. Adds targets and composition work without solving depth integration by itself. No performance superiority claim is made without a comparable implementation. |
| A single flattened 2D background | Suitable only as an adverse/reference capture. Loses independent foreground coverage and real-depth interaction. |
| Fragment-written depth impostors | Deferred. Could improve per-pixel reconstruction, but need rigorous source calibration, projection, reverse-Z and shadow consistency. |
| Selective geometric proxies | Used for approximate shadows and available for strongly spatial details, while the environment remains predominantly pre-rendered. |
| Fully realtime architectural scene | Not the selected visual architecture. Offline geometry remains editable source for the artwork pipeline. |

Actual rendered comparisons exercise coverage modes, normal light direction,
emission, colour/data spaces, carrier versus reconstructed depth and shadow
proxies. The alternative-architecture table is a design assessment, not a
fabricated benchmark of implementations that were never built.

## Qualification and primary references

~~~sh
godot --headless --path . --editor --import
godot --headless --path . --script tests/visual/compositor-smoke.gd
godot --headless --path . --script tests/visual/compositor-streaming.gd
godot --headless --path . --script tests/visual/compositor-snapshots.gd

# A rendering display and Vulkan implementation are required for pixel witnesses:
ES_VISUAL_EVIDENCE_DIR=/absolute/evidence/path \
  xvfb-run -a godot --path . --rendering-method forward_plus \
  --rendering-driver vulkan --audio-driver Dummy --script tests/visual/compositor-render.gd
~~~

The headless suites cover contracts, actual JSON file intake, validation,
projection, fractional camera coordinates, failed-stage preservation, texture
ownership, repeated transitions, streaming cancellation and proxy authoring.
They make no rendered-pixel or frame-rate claim. The rendered suite refuses to
claim pixels from Godot's headless display and exits with an explicit SKIP.

The rendered suite produces seventeen images and a machine-readable receipt with
actual adapter, renderer, engine, viewport and every sampled assertion. Software
rendered correctness is useful evidence but does not qualify the Windows 11 /
Ryzen 5 5600X / TITAN RTX 1080p target. Sustained 60–120 FPS and hardware frame
pacing remain separate acceptance gates.

The small Blender alpha probe independently checks the PNG file-output boundary.
It renders identical emission colour at opaque and quarter coverage, using both
Raw and the foundry's AgX output settings, then inspects the actual PNG bytes.
The retained receipt under tests/visual/compositor-evidence/alpha-probe confirms
that this pipeline emits straight RGB with independent alpha. This is not a
claim about all possible Blender compositing graphs or Godot rendering.

~~~sh
blender -b --python tests/visual/compositor-alpha-probe.py -- /tmp/es-alpha-probe
python3 tests/visual/compositor-check-alpha.py /tmp/es-alpha-probe
~~~

The independent data-output probe uncovered a real foundry calibration defect:
setting a FileOutput node to Raw alone preserved the scene's contrast look and
exposure for colour-valued passes. A constant encoded normal `(0.5,0.5,1)` became
PNG bytes `(172,172,189)` instead of `(128,128,255)`. Explicitly setting Raw,
look None, exposure 0 and gamma 1 restored the expected bytes. Scalar AOV
channels remained correct in that comparison. The exact failing source hash,
output settings and before/after PNGs are retained in
tests/visual/compositor-evidence/data-output-before-neutralization. This is an
adverse artifact that should continue to fail its independent byte checker;
new environment packages must use neutral data output and pass a fresh probe.

~~~sh
blender -b -t 2 --python tests/visual/compositor-data-output-probe.py -- \
  /absolute/project/art_source/build_orbitals.py /tmp/es-data-output-probe
python3 tests/visual/compositor-check-data-output.py /tmp/es-data-output-probe
~~~

The corrected recipe is independently recorded in data-output-neutral. A separate
oblique-normal-basis witness renders three known world-axis planes through the
exact foundry compositor graph at the vault's `[7.5,3,32]` camera position. Its
byte checker compares the result with the dot products of those world normals
and the authored camera basis. All three RGB normals match within one 8-bit
code value after neutral data output. This proves the geometry-to-map basis
conversion for that calibrated camera; the Godot shader's map-to-view response
is qualified separately by the rendered light-direction witness.

~~~sh
blender -b -t 2 --python tests/visual/compositor-normal-basis-probe.py -- \
  /absolute/project/art_source/build_orbitals.py /tmp/es-normal-basis-probe
python3 tests/visual/compositor-check-normal-basis.py /tmp/es-normal-basis-probe
~~~

Primary references consulted for the implementation:

- [Godot 4.7 spatial shaders](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html): coverage, source-colour samplers, normal matrices and emission.
- [Godot 4.7 rendering limits](https://docs.godotengine.org/en/4.7/tutorials/3d/3d_rendering_limitations.html): transparent ordering, texture limits and coverage tradeoffs.
- [Godot 4.7 Camera3D](https://docs.godotengine.org/en/4.7/classes/class_camera3d.html): orthographic/perspective camera calibration.
- [Godot 4.7 image import](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_images.html): PNG channel precision and floating-point texture import boundaries.
- [Godot 4.7 QuadMesh](https://docs.godotengine.org/en/4.7/classes/class_quadmesh.html) and [PlaneMesh](https://docs.godotengine.org/en/4.7/classes/class_planemesh.html): front-facing carriers and bounded subdivision.
- [Owner reference](https://techrote.github.io/dotsandmaps/backrooms/): independently inspectable image layers and responsive authoring presentation.

All implementation and diagnostic fixtures in this module are original project
work. The exact source/evidence index in the mission delivery records qualified
commits and known failures; a green foundation import alone is not compositor
qualification.
