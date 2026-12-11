# ENTROPY STATION — The Sepulchral Anchorage

**ES-LAYERED-VISUAL-RENAISSANCE-002 · Experimental / Draft / HOLD**

A traversable exhibition of five ancient orbital environments. The architectural detail
lives in original pre-rendered colour plates with genuine transparency. Live models,
particles, lights and independently authored shadow proxies occupy the same 3D scene.
The exhibition is a presentation candidate; its astronaut movement and machinery cues
are explicitly visual fixtures.

## Start the portable evaluator

Extract the entire evaluator ZIP into a writable folder. On Windows, run
**000PLAY.bat**. On Linux, run **000PLAY.sh**. The package includes the authenticated
official Godot 4.7.2 executable, the source project and resources imported on that
platform. Godot installation, Blender and export templates are unnecessary.

The selected presentation uses **Forward+ / Vulkan at 1920×1080**. Windows 11,
Ryzen 5 5600X and TITAN RTX are the owner evaluation target. Sustained 60 FPS and
scaling towards 120 FPS remain acceptance targets until that hardware is measured.
A successful headless package test establishes native executable and asset loading,
not rendered frame rate.

**VISUAL_LAB.bat** or **VISUAL_LAB.sh** opens the diagnostic panel immediately.
The ordinary exhibition also keeps its quality selector, passage buttons and
Visual lab button accessible.

| Control | Action |
|---|---|
| A / D or Left / Right | Move through the visual traversal interval |
| W / S or Up / Down | Float vertically |
| Z / X | Move the live actor through the authored depth interval |
| Mouse | Aim the moving survey light |
| Q / E | Previous / next environment |
| F1 or Tab | Show or hide the visual laboratory |
| L | Toggle the survey light |
| Space | Pause fixture motion |
| C | Show or hide presentation chrome |
| Escape | Close the laboratory; cancels an automated benchmark when one is running |

The visual fixture does not resolve collision against the provided proxy geometry.
Its purpose is to expose depth, occlusion, interpolation and lighting while physical
authority remains with the sibling mission.

## Five locations

| Location | Projection | Spatial and artistic purpose |
|---|---|---|
| **The Ossuary Conduit** | Side orthographic | A pressure service artery whose ribs and cable routes have outlived their original machines |
| **The Weight of Lost Suns** | Side orthographic | A monumental salvage hangar, with later cranes attached to machinery from an earlier civilisation |
| **A House Without Breath** | Side orthographic | A deserted pressure habitat whose domestic structure is being absorbed by obsolete infrastructure |
| **The Unwritten Organ** | Authored oblique orthographic | An unfamiliar machinery vault with an actual tilted source camera and calibrated camera-space normals |
| **The Broken Meridian** | Perspective | A fractured orbital spine and docking approach, with source-camera registration preserved across separate plates |

Each selected environment has five independently composited layers: a distant painted
radiance plate, remote structures, principal architecture, infrastructure and foreground.
The four Blender-derived layers are rendered at 1920×1080 and carry registered normal,
emissive, roughness and float depth maps. The radiance paintings retain their original
1672×941 pixels and do not pretend to provide geometric auxiliary data.

The original collection has distinct seeds, camera metadata, source recipes, asset
inventories, traversal bounds, anchors, FX regions and connection records. The collection
is introduced by [catalogue.json](../../content/architecture/catalogue.json), not
renderer source edits. Read the [art collection notes](../../content/architecture/README.md)
and [Blender foundry description](../../art_source/FOUNDRY-002.md) for its histories,
visual grammar and reproduction details. The [Habitat/Vault refinement record](../../art_source/HABITAT-VAULT-REFINEMENT.md)
preserves the selected broken pressure structure and asymmetric machinery cradle, their
frozen base recipe, additive recipe and unchanged before/after Godot captures. The
[Exterior refinement record](../../art_source/APPROACH-REFINEMENT.md) preserves the
selected fractured docking structure and its matched comparison. The five selected packs
and shared paintings occupy 80,057,721 source bytes, excluding import
metadata and review evidence. Review captures are retained but excluded from native
resource import; they are not runtime texture dependencies.

## Live survey craft

The exterior includes **SILT-9**, an original, compact survey/salvage tug with a
weathered hull, repair straps, coupling jaws, a work lamp and two separate exhaust
mounts. It is real geometry in the same depth buffer as the baked foreground.
Its autonomous exhibition path is explicitly a visual fixture. Space pauses that
fixture along with the astronaut preview.

The Effects control disables the tug's exhaust, illumination and luminous cores
while retaining its hull. Non-Lit inspection temporarily hides the entire craft;
returning to Lit restores the requested effects and quality. Leaving the exterior
retires its model, materials, pose presenter and exhaust regions. Its resource
statistics appear separately from environmental effects in the laboratory and
benchmark receipts.

[Survey-tug source notes](SURVEY_TUG.md) and the
[actual exhibition integration record](SURVEY_TUG_INTEGRATION.md) document the original model, completed
hull-pose contract, two bounded actuator bindings, replay fences and exact component
evidence. This is a compact presentation exemplar, not a physical vessel simulation
or a finished hero asset.

## What the compositor does

Depth-tested carriers preserve the original artwork. Cutout coverage writes ordinary
scene depth, so a foreground bulkhead can hide a live astronaut, a sprite or a plume;
an opening reveals them. Blended plates remain available for translucent material.
Deterministic layer metadata controls ordering. There is no full-resolution
SubViewport for every environmental layer.

Camera pan is continuous, including fractional-pixel motion. Each layer has an authored
parallax response. The source camera basis is explicit: side and oblique packs are
orthographic; the exterior uses its recorded perspective FOV. The reference camera
registers separately rendered perspective carriers before movement is introduced.

A moving light responds to camera-space normals, and emissive maps supply independently
adjustable illumination. These colour plates include baked illumination: relighting is
an artistic approximation, not recovered reflectance or physically exact inverse
rendering. Emission textures are tone-mapped sRGB with authored runtime gain, not
radiometrically calibrated HDR measurements.

The calibrated depth option is deliberately experimental and off in ordinary
presentation. It reconstructs a tessellated surface from authored depth offsets.
It cannot recover all discontinuities, hidden surfaces or fine silhouettes. Independent
proxy geometry supplies collision references and optional shadow coverage instead of
deriving physical bodies from image alpha.

The [renderer contract](../layered/README.md) documents alpha modes, normal bases,
camera transforms, projection registration, depth encoding, shadow policies, streaming,
and hybrid live-model/sprite presentation.

## Laboratory and quality controls

The panel exposes individual layer visibility and soloing; lit, albedo, normal,
emissive, depth, alpha, roughness, AO and material views; normal and emission strength;
exposure; ambient fill; camera zoom; the optional depth reconstruction; survey light;
effect-family switches; fixture machinery events; and capture export. Non-Lit map views
use a neutral display: unit exposure, linear tone mapping, no glow/fog/colour adjustment,
and temporarily hidden live actors and FX. The lab labels this scope. Exposure, quality
and effect preferences remain editable and are restored when Lit returns. Telemetry tags
the surface view so the lighter diagnostic workload cannot be mistaken for Lit gameplay.
Albedo shows source colour; Emissive shows the current scaled response and can clip above
display white. These are composited, filtered maps, not a raw texel inspector.

An environment manifest can be opened from the project without changing renderer code.
Invalid metadata or resources retain the current valid scene and produce an error
receipt. The editor's **Entropy Orbital Foundry** plugin offers a separate authoring
preview with one shared viewport. Its actual map selector uses a reversible neutral
display for data, restores the ordinary Filmic look for Lit, and retains selected
map and response controls through reload or validation rejection. The editor dock
scrolls vertically so every layer row and the validation report remain reachable
at the default narrow dock size.

| Profile | Intended scaling |
|---|---|
| Performance | Keeps every art layer and original texture resolution; reduces optional effect cost and shadow work |
| Balanced | Default exhibition, with normal/emissive response, spatial effects and the survey-light shadow path |
| Full | Adds the most expensive authored lighting/FX options, local volumetric atmosphere, refraction and 2× MSAA |

These profiles expose reversible choices for hardware comparison. Software-rendered
timings are not a reason to remove the defining artwork or worthwhile visual effects.

Displayed texture totals are logical estimates with mipmap assumptions. They are not
a measurement of driver residency, texture bandwidth or GPU utilisation. The diagnostic
panel reports actual rendering method, resolution, resource counts and frame statistics;
an external GPU profiler is required for causal shader/overdraw analysis.

## Reproducible sustained benchmark

Run **RUN_BENCHMARK.bat** or **RUN_BENCHMARK.sh**. The default campaign requests
**300 seconds of total sustained dwell** at Balanced quality across all five environments,
approximately one minute per location. Loading, transitions and checkpoint work add
wall-clock time. Their costs remain in the recorded trace.

Examples on Windows:

~~~bat
RUN_BENCHMARK.bat --seconds=900 --sweep-quality
RUN_BENCHMARK.bat --environment=0 --seconds=180 --quality=full
~~~

The first requests approximately one minute per environment/profile pair. The second
holds the first environment for three minutes at Full. Escape, Cancel or window close
preserves the partial observation and drains pending scene handoffs.

Captures are written beside the launcher in **captures/**. Existing observations are
preserved in their own directories. **benchmark_index.json** links the exact source
identity, manifests, adapter classification, actual viewport dimensions, planned and
completed scenarios, screenshots and SHA-256-bound raw chunks.

Every frame has a serial and context. Transitions and capture-export work have explicit
phases. The bounded in-memory ring is checkpointed to disk so earlier environments
remain available after the ring wraps. **observations.json** and **frames.csv** describe
the retained tail; the indexed chunks are the complete campaign history. Missing GPU
timestamps remain unavailable rather than becoming invented zero-cost samples.

Compare sustained motion and transition pacing separately. Retain adverse observations.
Do not average per-chunk quantiles into a whole-view p99; use the raw chronological rows.
The [telemetry guide](../telemetry/README.md) explains these limits and the exact CLI.
The optional Python analyzer verifies every indexed JSON/CSV chunk and recomputes
whole-campaign and per-environment distributions directly from raw frames. It writes
an integrity report, readable summary and metrics CSV; it never marks a hardware target
as accepted. Warmup, capture boundaries, transitions and sustained motion remain separate
phases, with all adverse observations retained. The initial warmup waits for actual
rendered frames; GPU timestamps are not claimed to align exactly with each wall interval.

## Add an environment

Place reviewed art under a new content/architecture directory. Supply a v2 manifest
matching [environment_v2.schema.json](../../addons/entropy_authoring/environment_v2.schema.json).
Declare exact image dimensions, colour spaces, straight-alpha treatment, projection,
camera calibration, layer depth and parallax, and source rights/provenance. Keep collision,
interaction anchors and visual effects distinct from image geometry.

Run the inventory validator and texture preset tool, then import with the pinned engine:

~~~sh
python addons/entropy_authoring/validate_environment.py content/architecture/new_room/environment.json --project . --verify-index
python addons/entropy_authoring/apply_import_presets.py --project . content/architecture/new_room/environment.json
godot --headless --editor --import --path .
python addons/entropy_authoring/apply_import_presets.py --project . --check content/architecture/new_room/environment.json
~~~

Preview the actual edges, moving light, foreground apertures and projection. Add the
manifest to the catalogue after review. The [authoring guide](../../addons/entropy_authoring/README.md)
describes the editor dock, independent pack workflow, validation errors and AI separation.

PNG16 source depth is retained for provenance. Godot's PNG decoding reduces its runtime
channel precision, so the foundry converts exact integer/65535 values to single-channel
float32 ZIP EXR and pins an uncompressed float import. The native precision witness
checks adjacent samples, all RGB normal channels and mipmaps. Data maps use Raw output
and linear sampling; colour plates use sRGB.

The optional **donor_fossil_exchange** study, when present, is available through the
manifest preview and its separate rendered probe. It remains outside the five-location
catalogue. It authenticates unchanged independent art at a fixed entsta-maps revision,
including known ramp/anchor redraw seams. Its illustrative layer placements are not
measured architecture and its paintings have no invented normal or metric-depth maps.

## Integrate physical and habitat systems

The exhibition exposes `apply_actor_snapshot(record, completed_tick, sequence)` and
`apply_environment_event(envelope)`. A validated first external actor snapshot releases
the fixture source. Later records retain entity, sector, generation, tick and sequence
fences. Missing updates hold the latest completed pose; presentation never predicts
authoritative motion. A scene transition deliberately restores the labelled fixture
until an integration owner binds the next sector.

For the exterior craft, explicitly bind the sector, vessel and two actual actuator
IDs with `configure_survey_tug_source(sector_id, expected_entity, thruster_ids)`, then
submit completed hull-basis samples with `submit_survey_tug_snapshot(record, tick, sequence)`.
A rejected or stale packet does not take control from the fixture. Accepted input
interpolates to a completed pose and then holds it; it does not extrapolate motion.

The [spatial FX interface](../fx/README.md) accepts thruster, breach, electrical, machinery,
atmosphere and structural events. Source IDs and finite bounded parameters are validated.
The adapter reads observed sibling contracts at pinned revisions without importing or
changing their solvers. The [actual sibling runtime qualification](../fx/SIBLING_RUNTIME_QUALIFICATION.md)
executes two pinned habitat dependencies in an isolated temporary project and routes real
pressure requests and machine power state through this adapter. It qualifies that data
boundary only. Nested flow payloads preserve the producer\'s tick, sequence and generation;
principal-axis spacecraft save records require an explicit hull-pose conversion.
Decorative debris is labelled; snapshot-bound debris follows a
completed physical pose. Pressure-to-plume intensity is a display mapping, not a force.

The [sibling compatibility review](SIBLING-COMPATIBILITY-002.md) records the final
read-only source check, including the unchanged hull snapshot at the later physical
mission head. This branch does not merge mission 001 or 003, replace their physics
backend, or make their simulation state authoritative by implication.

## Qualification, packaging and evidence

Run the exact-source functional gates:

~~~sh
python presentation/exhibition/bootstrap_tools.py
python presentation/exhibition/run_checks.py --godot /absolute/path/to/godot --output out/native-evidence
~~~

Add `--render` on a working Vulkan display for actual compositor, FX, exhibition and
benchmark probes. The CI render runner explicitly identifies lavapipe software Vulkan.
Its images can demonstrate coverage, lighting and projection; its timings cannot qualify
the TITAN RTX performance target.

The package builder requires a clean matching source commit/tree and passing native
qualification. It copies canonical Git object bytes, includes native imported resources,
refreshes the executable from the SHA-256-verified official archive, verifies the copied
source after launch, and records every packaged file. Fresh extraction independently
checks that inventory and invokes the shipped 000PLAY launcher from an unrelated working
directory with a fresh extraction path containing spaces. Its explicit first argument
`--portable-smoke` selects a fixed headless scene and streaming diagnostic and exits;
ordinary startup keeps the Forward+ / Vulkan exhibition. Quoted user-argument witnesses,
loaded project path, launcher bytes and scene assertions are recorded independently.
This launch diagnostic does not measure ordinary graphical startup or owner hardware.

**BUILD_IDENTITY.json**, **QUALIFICATION.json**, **PORTABLE_SMOKE.json**, the complete
**MANIFEST.json**, archive SHA-256 and fresh-extraction receipt define each delivery.
Consult the PR evidence index for successful and adverse runs at their exact revisions.
A new source commit does not inherit an older candidate's test result.

The remaining acceptance boundaries are sustained owner hardware measurements, artistic
review of the full moving collection, and cumulative integration with the physical and
habitat siblings. The branch remains Draft/HOLD until those decisions are made.
