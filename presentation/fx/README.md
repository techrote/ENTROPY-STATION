# Spatial augmentation — ES-LAYERED-VISUAL-002

Experimental / Draft / HOLD. Original implementation against ES-FOUNDATION-000.
Runtime target: Godot 4.7.2 Forward+; no shared project settings changed.

## Integration

Instantiate the Node3D script at presentation/fx/spatial_fx.gd as a sibling of
the layered compositor. Position coordinates are canonical sector metres:
+X right, +Y up, +Z towards the side camera. A layer at depth_m D sits at
world Z = -D. The controller never creates a physics body or modifies habitat
state. It reads immutable event envelopes and completed entity snapshots.
Call Node mutation methods on the main thread. Worker integrations must queue
completed immutable payloads to their main-thread presentation adapter.

    const SpatialFX = preload("res://presentation/fx/spatial_fx.gd")
    var fx = SpatialFX.new()
    add_child(fx)
    var receipt = fx.set_environment(environment_manifest)
    fx.set_quality("high")

The controller creates GPUParticles3D plumes, true 3D arc/debris meshes,
spatial holograms, optional local refraction and small FogVolumes. All retain
ordinary depth testing and render priority zero. A cutout bulkhead writes
depth and hides particles behind its opaque coverage. No effect is implemented
as a full-screen overlay or per-layer SubViewport.

The parent owns WorldEnvironment, camera, artwork lighting and exposure.
To display high-quality local fog, enable Environment.volumetric_fog_enabled
and set volumetric_fog_density to 0.0 if global fog is not wanted. FX never
changes those settings. It owns only its bounded local lights. Small FX lights
default to no shadow maps; authored proxy shadowing can be requested with
shadow=true. Finite light range limits reach but does not prove absence of
light leakage through thin structures.

## Manifest extension

A manifest may contain fx_regions. Importer-owned schema validation is followed
by controller validation, so callers bypassing the importer are still checked.

    {
      "environment_id": "original:maintenance",
      "fx_regions": [{
        "id": "breach_vent",
        "kind": "steam",
        "position_m": [-9, -3, -0.5],
        "direction_xyz": [0, 1, 0],
        "extent_m": [1.5, 2.0, 1.2],
        "intensity": 0.55,
        "colour": [0.63, 0.70, 0.70],
        "enabled": true,
        "source_entity_id": "machine:vent"
      }]
    }

Required: id, kind, position_m. IDs are environment-local and unique.
Optional fields: direction_xyz, extent_m, intensity, colour, enabled,
source_entity_id, duration_s, count, light_energy, light_range_m, shadow,
motion_mode, debris_size_m.
Colours are authoring RGB values interpreted through Godot colour-property conventions, not image texture pixels; use light_energy for brightness changes.
Extent is the full size in metres, not half extents. The default direction is
+Y. Directions are normalized only after finite/nonzero validation.

Supported kinds:

| Kind | Spatial implementation | Presentation meaning |
|---|---|---|
| sparks | GPU billboards with velocity alignment | Local electrical or mechanical shower |
| arc | Jagged 3D cylinder segments in a MultiMesh | Discharge between nearby fixtures |
| steam | Lit procedural GPU plume and optional local fog | Supplied breach/vent indication |
| smoke | Lit broad plume and optional local fog | Supplied smoke-density indication |
| thruster | Velocity-aligned luminous GPU particles | Supplied throttle indication |
| plasma | Luminous low-speed GPU plume | Unfamiliar live machinery |
| debris | Opaque 3D MultiMesh shards | Decorative trajectories or snapshot-bound group |
| hologram | Depth-tested local emissive quad | Machine diagnostic indication |
| distortion | Depth-tested local screen refraction quad | Optional heat shimmer |
| dust | Sparse GPU particles across a 3D volume | Suspended particulate indication |
| light_pulse | Bounded OmniLight3D | Machine illumination/pulse |

Debris trajectories are decorative, not collision-authoritative. Binding the
group to an entity snapshot moves the representation only. For a physical shard, use kind=debris, motion_mode=snapshot, a stable
source_entity_id and debris_size_m. This produces exactly one shard at the
interpolated completed pose, with no decorative motion or offset. Its physics
must still be owned by mission 001; this consumer never integrates its velocity.
No built-in physics is silently substituted for Rapier.

## Event adapter

Call apply_event(envelope) and inspect its accepted/reason receipt.

    {
      "schema_version": 1,
      "tick": 123,
      "sequence": 41,
      "entity_id": "ship:shuttle",
      "generation": 2,
      "event_type": "thruster.command",
      "payload": {
        "region_id": "port_nozzle",
        "throttle": 0.72
      }
    }

Use exactly one entity_id or graph_id. Entity events require generation.
Graph events may omit generation, in which case epoch zero is used.
Ticks/sequences/generations are finite nonnegative integers. A new generation
may reset sequence. Older generations, repeated/out-of-order sequences and
older ticks in the same generation are rejected. Failed events do not consume
their sequence. Event and snapshot streams have independent watermarks.

| event_type | Kind | Intensity input |
|---|---|---|
| thruster.command | thruster | throttle |
| hull.breach | steam | sqrt(abs(pressure_delta_pa)/101325), clamped; visual mapping only |
| electrical.failure | arc | intensity |
| machinery.activation | light_pulse | power_fraction |
| compartment.atmosphere | smoke | smoke_density |
| structure.failure | debris | intensity |
| fx.trigger | payload.kind | intensity; explicitly a visual trigger |

A region_id updates a matching persistent region; the event's kind must match.
Without region_id, payload.position_m is required and a transient is allocated.
Payload.environment_id, when provided, must match the loaded sector.
Physical/habitat adapters should map their real event names/units at the
integration boundary. Exhibition triggers must be visibly labelled as mock
inputs, not integrated simulation.

update_snapshot(snapshot) accepts the same identity/tick/sequence/generation
fields, with position_m or pose_m.position_xyz and optional normalized
pose_m.quaternion_xyzw. It routes only to matching source_entity_id effects.
The first completed pose initializes the representation; later poses interpolate
continuously over their tick interval at the foundation's 60 Hz convention.
No extrapolated physical state is created.

## Observed sibling adapters

`sibling_event_adapter.gd` is a pure, optional normalization layer for actual
sibling data shapes observed during this mission. It imports no solver code.
Observed physical source: beb3691f7379983e181f2507b9ba377179baeffd;
observed habitat source: 12ad0396b05654d37366b87aebfe781201632dbc.
These are interface observations, not qualification or cumulative admission of
either sibling. The primary exhibition can continue to use labelled mock data.
`sibling_intake.json` records the current pinned blob identities and preserves
the earlier function-section observations separately. The latest inspection
found and corrected the flow envelope's nested-payload boundary.

- `physical_snapshot(record, completed_tick, sequence)` accepts the astronaut
  contract arrays or spacecraft Vector3/Quaternion snapshots. It copies and
  validates the pose, requires explicit presentation ordering and does not
  multiply planar spacecraft positions by pixels-per-metre again. Persistent
  spacecraft records marked `physical_principal_axes` are rejected: use the
  live `ship.snapshot()` hull transform or perform an explicit qualified frame
  conversion before presenting a hull-authored model.
- `spacecraft_exhaust(record, bindings, completed_tick, sequence)` uses the
  force/fraction actually applied by the ship model. Bindings declare
  thruster_id, region_id, local_position_m and local_exhaust_direction. Each
  linked region should emit along local +Y and use `nozzle_source_id(ship_id,
  thruster_id)` as source_entity_id. The adapter outputs one completed nozzle
  snapshot and one throttle event per binding. Apply snapshots with
  update_snapshot and events with apply_event. A nozzle absent from the active
  actuation list receives throttle zero, preventing stale exhaust. Nozzle
  positions follow the rotated hull mount; exhaust opposes applied force.
- `habitat_event(event, binding)` normalizes the habitat's simultaneous graph
  and target identities into an unambiguous visual source. It maps breaker
  trip to arc, thermal trip to illumination off, structural breach to debris,
  and fire extinguished to smoke off. Other events request a state-based mapping.
- `pressure_flow(request, binding, sequence=-1)` reads the current graph event's
  `payload.connection_id` and `payload.pressure_delta_pa`, preserving its own
  canonical tick, sequence and generation. It requires an independently authored
  aperture location or linked steam region. A supplied sequence must match an
  existing envelope sequence; it may provide ordering for an explicitly unsequenced
  legacy caller. Flat legacy flow fields remain a separately labelled input shape;
  mixing flat and payload fields is rejected. Pressure is only a nonnegative SI
  display input. No force, gas transfer or physical outcome is applied or inferred.
  Flow requests are finite observations, not a persistent atmosphere state. Use
  a bounded transient lifetime for outbox-driven plumes. A persistent steam
  region needs a separately supplied zero/expiry policy when flow stops; silence
  from the outbox must not be interpreted as an indefinitely active breach.
- `machine_state(machine, binding, completed_tick, sequence)` maps the completed
  power_fraction to illumination. It does not infer electrical state from art.

Habitat event ticks already express the 60 Hz contract and are retained without
another conversion. The adapter never fabricates a smoke-density field from
pressure, a missing aperture position, or physical solver outcomes. Bindings
remain authoring/integration metadata. Input records are not mutated. Pure
contract-shape tests pass; live joint sibling simulation remains a convergence
gate.

## Bounded quality

| Profile | Total particle allocation bound | Transient slots | Local light bound | Local fog bound |
|---|---:|---:|---:|---:|
| low / performance | 1,024 | 12 | 4 | 0 |
| balanced | 3,072 | 24 | 8 | 0 |
| high / full | 6,144 | 32 | 12 | 4 |

Half the particle/light budget is reserved for up to 32 persistent regions;
half is reserved for transient slots. Particle capacity counts retained GPU
slots, including inactive pooled emitters. Same-recipe slots reuse allocations.
Different recipes may rebuild within their fixed slot budget. Repeated bursts
replace the oldest visual tail when saturated, incrementing dropped_transients.
Resource caps are engineering safeguards, not measured hardware acceptance.

Quality changes preserve all environment artwork and each declared region.
They vary FX density, arc segments, debris count, local refraction and fog.
Changing GPU particle allocation restarts emitter particles; that transition
can be visible. Lowering the transient bound retires excess tails, never
authoritative simulation. Diagnostic kind toggles and global FX enable are
explicit controls and are not automatic feature removal based on software timing.

clear_effects() retires resources while retaining replay watermarks, so a late
packet cannot replay after a streamed sector unload. reset_session() explicitly
clears resources and watermarks. Each stream table is bounded to 1,024 sources;
a new source after that limit is rejected until the integration owner starts
a new session. This first controller deliberately does not guess when an
authoritative entity's identity is safe to forget.

## Optical limits

- Alpha plumes use procedural soft coverage and receive dynamic light. They are
  depth-tested billboards, not physically exact participating media.
- High-quality FogVolumes are real volumetric augmentation. They require the
  parent's Forward+ fog setting and sufficient depth extent; very thin fog can
  reveal froxel undersampling.
- Refraction samples Godot's opaque screen copy. It cannot correctly refract
  other transparent layers/particles. A depth comparison avoids pulling nearer
  opaque silhouettes into its offset sample. Keep it local and restrained.
- Additive glow retains depth testing but does not absorb light behind it.
- Unshadowed local lights can leak through geometry. Use selected shadow proxies,
  finite range, carefully placed lights and rendered review.
- Opaque debris receives live light and occludes normally. Its default decorative
  motion is bounded artistic motion and does not model impacts.
- Approximate transparent sorting still requires visual review where multiple
  soft surfaces intersect. Opaque/cutout structure should establish primary depth.

## Qualification commands

    godot --headless --path . --editor --import
    python3 tests/visual/fx_check.py --output artifacts/fx-functional
    python3 tests/visual/fx_check.py --render --output artifacts/fx-rendered

The smoke suite checks atomic invalid intake, finite inputs, event fencing,
snapshot interpolation, bounded bursts, quality transitions, retirement,
telemetry tails and exporter safety. The rendered probe compares an actual
hologram behind/in front of a cutout bulkhead and exercises every FX material.
It writes exact rendered PNGs and a JSON renderer-identified receipt.
Headless mode intentionally refuses to claim a rendered probe pass.

Initial source checkpoint was authored during a disconnected execution host.
Once execution recovered, the first smoke exposed an invalid shader helper
builtin reference despite an exit code of zero. The helper now receives its
inverse-projection matrix explicitly. Shader reflection assertions and the
Python runner's engine-error log gate prevent a false pass of that kind.
The corrected local Godot 4.7.2 headless run completed 380 checks with no
assertion or engine errors. Rendered and hardware qualification remain separate;
see tests/visual/fx_qualification.md and the exact-source runner receipts.

## Primary API references

- Godot 4.7 GPUParticles3D: https://docs.godotengine.org/en/4.7/classes/class_gpuparticles3d.html
- Godot 4.7 particle process material: https://docs.godotengine.org/en/4.7/classes/class_particleprocessmaterial.html
- Godot 4.7 spatial shader reference: https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html
- FogVolume and its parent environment requirement: https://docs.godotengine.org/en/4.7/classes/class_fogvolume.html

These references inform engine API usage; all shaders/code here are newly
authored for this mission. No external artwork or donor source was copied.
