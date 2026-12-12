# SILT-9: original live survey/salvage presentation

SILT-9 is one compact, original, asymmetric survey tug for The Broken Meridian.
Its mismatched pressure barrel, repaired service cassette, exposed copper feeds,
open keel, paired salvage jaws and offset trim nozzle suggest repeated rebuilding
rather than a clean new spacecraft. All hull geometry and weathered materials
are authored in editable Godot source. No model, solver or protected fictional
vehicle design was imported.

This is a presentation module with two completed-pose buffers and two persistent
exhaust regions. It owns no collision bodies, forces, authority, fuel or flight
model. The authored route is explicitly labelled a visual fixture. A valid
external completed hull snapshot retires that fixture before taking control of
the visible pose. The model then interpolates once to the latest completed pose
and holds it until another completed sample arrives.

## Files and ownership

- `survey_tug.gd`: bounded controller, fixture route, input fencing, visibility,
  nozzle binding and separate resource statistics.
- `survey_tug_model.gd`: original live hull geometry and reusable materials.
- `survey_tug_weather.gdshader`: original procedural colour wear, rust and rough
  metallic response; no estimated geometry or image-derived normals.
- `tests/visual/fx_tug_smoke.gd`: completed-pose, visibility and resource lifecycle
  qualification.
- `tests/visual/fx_tug_render_probe.gd`: actual full-HD candidate, close view,
  shutdown and selected-art occlusion witnesses.

The model's nose points along local +X, +Y is up, and its detailed service flank
faces +Z. Coordinates are metres. Attach the module below an identity sector
root. A nonidentity host is rejected, because silently applying another transform
would corrupt externally supplied sector coordinates.

## Narrow integration API

```gdscript
const SurveyTug = preload("res://presentation/exhibition/survey_tug.gd")

var survey_tug = SurveyTug.new()
survey_tug.automatic_presentation = false
add_child(survey_tug)

# Use the compositor's explicit calibration, not guessed pixel/metre scaling.
var origin: Vector3 = compositor.art_to_sector(Vector3.ZERO)
var artwork_frame := Transform3D(Basis(
    compositor.art_to_sector(Vector3.RIGHT) - origin,
    compositor.art_to_sector(Vector3.UP) - origin,
    compositor.art_to_sector(Vector3.BACK) - origin), origin)
var receipt: Dictionary = survey_tug.configure_environment(
    current_manifest, artwork_frame, true, "", {})
survey_tug.set_quality(quality)
survey_tug.set_effects_enabled(requested_fx_enabled)
survey_tug.set_render_enabled(inspection_view == "lit")

# Call once per presentation frame while ordinary exhibition movement is active.
survey_tug.advance_presentation(delta)

# Transport timing accompanies the actual completed hull record.
var handoff: Dictionary = survey_tug.submit_completed_snapshot(
    completed_spacecraft_snapshot, completed_tick, presentation_sequence)

# On exit from this exterior:
survey_tug.retire_environment()
```

The parent owns exhibition wiring. The module does not edit the exhibition scene
or choose when a sector is authoritative. Only configure it for the selected
exterior. A caller can set `use_fixture=false` to build a hidden presenter that
waits for a completed snapshot, and can bind one expected external entity with
the fourth configure argument. The manifest's explicit `sector_id` must match
the incoming record. When absent, the module uses a clearly visual
`visual:<environment_id>` sector; an integration coordinator must supply the
correct sector binding before accepting actual gameplay records.

With `automatic_presentation=false`, the parent advances the module once from
its normal unpaused presentation loop. The benchmark disables the primary
salvager mock, but does not pause that loop, so it must not also advance the tug.
The same explicit advance method supports deterministic fixture-pose tests.
GPU particle simulation is not claimed to be pixel-deterministic across captures.

`set_effects_enabled(requested)` stops exhaust emission, nozzle illumination,
nozzle throat glow and the small work lamp while leaving the hull visible.
`set_render_enabled(effective_lit_visibility)` suppresses the whole craft and
preserves that requested effect state. The parent combines diagnostic Lit/data
view policy with its own visibility preference. Returning from a raw normal,
depth or material view must not resurrect effects the user disabled.

## Exact completed-snapshot boundary

The inspected physical source is
[`beb3691f7379983e181f2507b9ba377179baeffd`](https://github.com/techrote/ENTROPY-STATION/commit/beb3691f7379983e181f2507b9ba377179baeffd),
`gameplay/spacecraft/spacecraft_body_3d.gd`, Git blob
`910a482de90e38a039515d86d64584828cfef3d9`.
Its `snapshot()` exposes sector position and the original hull basis, with
`thrusters.actuations` containing completed fraction, force direction and local
mount. Its separate persistent `entity_record()` declares
`state.pose_frame = physical_principal_axes`; that record is rejected until an
explicit hull transform is provided.

SILT-9 calls the existing read-only `physical_snapshot` and
`spacecraft_exhaust` adapter methods. The external snapshot supplies
`entity_id`, `sector_id`, `generation`, `physics_domain = "3d"`,
`position_m: Vector3`, `orientation: Quaternion` and a thruster actuation
object. Timing is supplied separately. No sibling source is loaded by this
module. Tests construct that exact public shape and state their fixture scope.

The default two source bindings are `main` and `trim`. The fifth configure
argument optionally accepts exactly `{"main": <source_id>, "trim": <source_id>}`.
The inspected physical definition creates `thruster:N` identifiers
(`spacecraft_definition.gd` blob `d7e6c316b72534a9c2e65bca7b9ef0cbc55a0ff9`
at the same observed commit), so an integration coordinator supplies the two
appropriate actuator IDs explicitly. No engine index or direction is guessed.
Both aliases must be distinct, nonempty strings of at most 96 characters.
Unknown slots and invalid alias maps reject before changing live state.

The route's internal fixture always uses its stable main/trim identities,
independently of external aliases. Configuring the external source therefore
keeps both fixture nozzles active until a valid completed handoff. At most 128
external nozzle identities survive retirement, in addition to the two fixed
fixture identities. This guard is checked before handoff; repeated alias changes
cannot grow replay metadata or partially retire a fixture at the FX fence limit.
The main default mount is `[-2.22, 0.07, 0]` with exhaust along -X; the trim
mount is `[0.65, -1.10, 0.22]` with exhaust along -Y. Completed actuator records
override the FX mount and use the direction opposite the completed force.
Absent actuations emit explicit zero throttle. The module does not invent an
active engine from movement or a desired force. This original display hull is
not claimed to reproduce the physical dimensions of an arbitrary sibling vessel;
a coordinator must bind a compatible visual representation.

Input validation finishes before retiring the fixture. Reserved fixture identity,
wrong sector/domain, malformed actuations, duplicate ordering and stale generation
leave the current presentation intact. Within a generation, both completed tick
and sequence must increase. A new generation permits counters to restart.
External replay fences survive scene retirement, so delayed samples cannot seize
a fresh fixture. At most 64 external sources are retained; exhaustion fails closed
rather than evicting replay protection. Begin a new presentation session by
creating a new component when the authoritative session itself changes.

The same visible hull interpolation drives both nozzle transforms, composed with
the accepted completed local mount/orientation. Different 60/120-Hz transport
rates therefore do not detach the plume from the visible hull. Existing particle
tails are purely visual and may expire after zero throttle; new emission and
illumination stop immediately.

## Resource and quality accounting

The hull is identical across Full, Balanced and Performance. Two persistent
nozzle regions retain 192, 124 and 66 particle slots respectively, two local FX
lights, and no transient pool. The work lamp adds one small unshadowed light.
No environment artwork, texture resolution or layer count changes for this
module's quality settings.

`get_statistics()` reports the hull mesh/material/node counts, two-pose buffer,
dedicated exhaust counts, cached nozzle poses, accepted/rejected inputs, source
fences and retirement count. **Add these to the environment's resource counts**;
they are not included in the main environment SpatialFX controller. Explicit
hull material counts exclude the engine-owned font material for the serial plate;
global rendering counters cover the entire viewport.

Mesh, material and particle resources are constructed on environment entry or
quality change. Per-frame work changes transforms and existing effect state.
Scene retirement immediately releases the owned presenter/model subtree, both FX
regions and cached nozzle poses, while keeping bounded replay fences. The focused
gate checks model, mesh and material WeakRefs after retirement, repeatedly
recreates the presentation and reaches the actual 64-source guard.

## Qualification and reproduction

```sh
godot --headless --audio-driver Dummy --path . --script res://tests/visual/fx_tug_smoke.gd -- --output=/absolute/tug-functional
godot --audio-driver Dummy --path . --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 --script res://tests/visual/fx_tug_render_probe.gd -- --output=/absolute/tug-rendered
```

The candidate capture uses the selected exterior from art commit
`b8248b26d8aedca0d6ef383037e4124ca4be5306`, exact
`content/architecture/orbital_approach` subtree
`eca045bd695c965b425ec247cbc74977ce17eafa`.
Full exterior and diagnostic close views retain real lighting and effects.
The occlusion witness uses four matched images: tug visible/hidden, each with the
same independently authored near machinery layer enabled/disabled. It counts
the tug's lost and surviving pixel contribution behind a docking coupling. It
does not demand that a thin, open structure hide the entire vessel.

For that differential test only, global/tug effects, the work lamp, glow and model
shadows are suppressed so they cannot masquerade as hull pixels. All original
images, exact input hashes, thresholds, sample stride and observed counts are
preserved. Source-mask coordinates are calibrated to the actual image and camera
viewport dimensions. A headless dummy renderer is refused as pixel evidence.

The first implementation checkpoint `f894f65e23074aa9e5231facdddd5b62cb5a4383`
passed 69 actual headless checks in
[run 48699778414](https://github.com/techrote/ENTROPY-STATION/actions/runs/48699778414),
including 67 retire/recreate cycles, 64 external source fences and zero retained
effect resources after retirement. This is functional lifecycle evidence, not
rendered selection or target-hardware performance.

The selected candidate at `1dfe0bd337754f242ec3956355ad886ee246fca6` passed
73 functional and 39 rendered checks in
[run 48700212184](https://github.com/techrote/ENTROPY-STATION/actions/runs/48700212184).
Post-gate image review found one missed control defect: FX-off stopped the work
Light3D but left the small emissive glass bright. That original evidence is
retained. The correction switches the glass between two existing materials,
with no resource allocation and no change to the enabled candidate appearance.

Corrected source `8826ff25ee0c9e8bf13dc9b39abfe28589c81f6d`, tree
`fab643f226fdfc57e5418ced50cd13988fc94713`, passed **75 functional and 40
rendered checks** in
[run 48700595613](https://github.com/techrote/ENTROPY-STATION/actions/runs/48700595613),
job `149698895222`. All eight readbacks are 1920×1080 under Godot 4.7.2,
Forward+/Vulkan, llvmpipe LLVM 20.1.2. Engine-aware gates found zero errors and
source verification remained clean. The inspected near coupling occluded 974
of 3,137 sampled potential hull contributions, with 2,163 surviving. The hidden
craft/background captures also share identical decoded RGBA8 SHA256. This is
actual software-rendered visual correctness, not hardware performance acceptance.

Corrected evidence: branch
`work/visual-survey-tug-evidence-002-48700595613`, directory
`presentation/exhibition/evidence/tug-48700595613/`. The rendered directory
contains an offline `index.html`, all original PNGs and `tug_render.json`;
`functional/tug_smoke.json` and the outer qualification receipt retain the
lifecycle, exact-source and adverse-result context.

Final bounded-alias controller source
`32ebcce832de6808962d6ee97c513decc8fff46e`, tree
`f042789bd3cecd85ad02a422f3f387ce645016d5`, passed **91 actual headless
checks** in [run 48701547227](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701547227),
job `149702114254`, with zero engine errors and clean canonical source. The
additional gate exercises exact two-ID mapping, caller immutability, rejection
before fixture retirement, quality rebuilds with aliased names, and actual
turnover through the 128-nozzle identity cap. Fixture identities remain stable.
This focused controller qualification deliberately did not repeat unchanged
appearance captures; the corrected source-8826 rendered evidence above remains
separately identified, and cumulative exhibition integration must qualify its
own exact selected source.
