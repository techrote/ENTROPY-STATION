# ES-006 machinery presentation contract, version 1

This additive contract belongs to presentation. Mission 004 and the selected
physical/habitat producers retain actual authority. `lab_fixture_authority.gd`
is separately named and labelled for the independent ES-006 evaluator.

## Binding and completed snapshots

Every mechanism has a stable local `machine_id` and an explicit binding to
`entity_id`, `sector_id`, source kind and minimum generation. Source kind is exactly
`external_authority` or `laboratory_fixture`. Binding another entity/sector resets
the view deliberately, hides its old image and cancels pending commands. It is not
an implicit takeover triggered by a packet.

```json
{
  "schema_version": 1,
  "entity_id": "district:keel_crane",
  "sector_id": "sector:keel_yard",
  "generation": 4,
  "tick": 780,
  "sequence": 1561,
  "state": {
    "position_fraction": 0.35,
    "power_fraction": 0.8,
    "damage_fraction": 0.0,
    "installed": true,
    "operating": true,
    "condition": "operating",
    "passable": false
  }
}
```

Counters are exact nonnegative integers no greater than 2^53−1. Within one
generation, tick cannot decrease and sequence must strictly increase. Multiple
completed display changes within the same tick are possible when their sequences
increase. A generation change discards interpolation history and pending commands.
Older generations, other identities, ambiguous units, invalid enums, NaN/infinity
and omitted fields required by a component are rejected without changing the
accepted presentation.

`state` is a complete lightweight display snapshot for that mechanism. It is not a
patch: absent optional fields mean unavailable/default display, not retention of
unknown older authoritative values. Component-required fields cannot be omitted.
Unknown fields are rejected, so a producer adapter must project the exact relevant
values rather than pass a large mutable simulation record wholesale. Deep copies
separate accepted records and returned diagnostic values from caller mutations.

| Display field | Meaning and accepted values |
|---|---|
| `position_fraction` | Authored actuator range, finite 0..1. Physical metres remain with the producer; the mapping to this visual fraction must be explicit. |
| `angle_rad` | Completed angular position in radians, bounded to ±1,000,000. It is not inferred from a sprite. |
| `power_fraction`, `damage_fraction` | Completed normalized source values in 0..1. Presentation uses these for emission, optional damage tint and diagnostics. |
| `pressure_boundary` | `unknown`, `sealed`, `open` or `breached`. This names producer state; image alpha never derives a pressure boundary. |
| `pressure_delta_pa` | Nonnegative finite declared pressure difference, maximum 10^9 Pa. This display value applies no force. |
| `frost_fraction` | Authored material-state blend in 0..1. It is not frozen mass or temperature. |
| `insert_state` | `clear`, `smoked`, `opaque` or `absent`, limited further by the package's available endpoint textures. |
| `pose` | A bounded named authored endpoint. It does not establish kinematic continuity. |
| `installed`, `operating`, `sensor_accessible`, `passable` | Explicit booleans. `passable` can control a separately labelled collision fixture; actual physical obstruction still belongs to the owning system. |
| `condition` | `unknown`, `idle`, `operating`, `damaged`, `repairing` or `removed`. |
| `illumination_fraction`, `atmosphere_fraction` | Normalized display controls in 0..1. They do not duplicate an atmosphere solver or a radiometric model. |

The presenter can interpolate `position_fraction`, `angle_rad` and
`frost_fraction` between a finite pair of completed samples. Discrete poses,
installation, pressure boundaries, power and damage change from the latest
completed sample. Sampling clamps at the last completed state; no prediction or
extrapolation occurs. Invalid delta or sampling fraction cannot contaminate the
transform. The authored `interpolate` flag can select exact completed values.

## Requests and receipts

`request_command(machine_id, command, value)` creates a bounded pending request
and emits `command_requested`. It carries the currently bound identities,
`expected_generation`, `expected_sequence` and a unique gate-lifetime/binding-scoped
command ID. A successful package replacement receives a new gate lifetime, so an
old receipt cannot accidentally match its first request even if entity, generation
and per-binding request count coincide. The command ID is opaque to producers.
Commands must appear in the descriptor; scalar setters validate explicit finite
payloads. Each mechanism has at most 16 pending requests.

The caller routes that request to the actual command authority. The authority
decides reach, power, damage, pressure, legal mechanical range and gameplay
eligibility. The renderer does not claim that a successful local request has been
accepted by the simulation. Lab buttons explicitly route to the demonstration
fixture; ordinary traversal reaches the authored interaction anchor first.

```json
{
  "schema_version": 1,
  "command_id": "white_keel_crane/8/1/17",
  "entity_id": "district:keel_crane",
  "sector_id": "sector:keel_yard",
  "generation": 4,
  "accepted": false,
  "reason": "Actuator supply is unavailable."
}
```

`apply_receipt(machine_id, receipt)` requires a known pending ID, matching entity,
sector and generation, an explicit accepted boolean and a bounded reason. Unknown,
duplicate and old-binding receipts are rejected. Both accepted and rejected
receipts retire the pending request. Neither changes the displayed machinery.
The source publishes a new completed snapshot if state actually changes.

The fixture accepts only `laboratory_fixture` bindings. It implements visible
power/damage/installation interlocks, an explicit membrane pressure threshold,
bounded actuator motion and laboratory material/insert changes. **Equalize** sets
the fixture's declared pressure difference to zero; it does not perform mass or
energy transfer. A source classification string is a display contract, not a
security credential or proof of physical backend ownership.

## Persistence and restoration

The presenter has no save system and stores no engine IDs in external state.
Restoring an actual world is the owning mission's operation; submit its completed
post-restore snapshot with an advanced generation after binding the correct source.
That cut prevents interpolation through obsolete scenery and rejects delayed old
commands or state packets.

For the independent evaluator, `export_state()` and `restore_state()` operate on
the explicit fixture. Saved data carries `classification: laboratory_fixture_only`,
matching environment identity, the exact mechanism set, current display values and
bounded targets. Restore validates the entire input before changing any mechanism.
It advances every generation, clears request deduplication history and emits fresh
snapshots. Root session storage adds atomic file replacement and actor fixture state.
This proves laboratory restoration, not a completed expedition/gameplay save.

The laboratory authority retains a process-wide generation high-water mark. Successful configuration and restoration reserve a generation newer than every previous fixture lifetime, so repeatedly loading the same older save cannot resurrect a delayed command. A saved generation also participates in the maximum after a fresh process starts. Validation probes may advance this process-local counter but do not mutate live scene state. A complete save with inconsistent derived flags is recalculated: a closed actuator cannot admit traversal because its saved `passable` flag says true, and an open membrane with a declared differential above 3,000 Pa retains both its visible opening and physical clearance. Pressure interlocks actuation; it does not create an invisible obstacle in an empty aperture. The habitat authority owns the consequences of an unsafe open boundary.

Session restoration validates the staged saved actor against the staged saved machinery collision state before replacing the live scene. The retiring world's bodies are excluded from that candidate admission check; an invalid candidate preserves the active scene. The physical corridor binding remains the spatial sidecar's explicit responsibility—`passable` alone does not invent an obstacle.


## Images, coverage and calibration

All source plates keep their original dimensions. Common-alpha colour transitions
compare decoded endpoint alpha for every base-level texel before admission. The
shader samples both colour textures using `source_color`, interpolates their
linear-light RGB, then applies the base alpha once. It never draws two half-opacity
sprites. Pose transitions are discrete texture selections and may deliberately
change coverage. A clear/smoked insert is digital image compositing; physical
transmission, absorption, thickness and refraction are outside this evidence.

Image-space pivots use top-left pixel coordinates; `+x` is right and `+y` is down.
The manifest's authored width/height maps them into the camera art plane. The
original environment basis maps that plane to canonical sector coordinates.
Perspective placement includes the same reference-distance scale as the original
compositor. Artist-authored art-plane metres are marked as such and are never
reported as calibrated depth recovered from an arbitrary generated painting.

The White Keel cylinder correction explicitly attaches its rod to the outer
boom's lower bracket. The initial inner-boom binding kept numeric transforms
finite but left a visible gap after articulation; actual full-location rendered
inspection identified the defect. The pose render gate compares independently
queried source points on the corrected cylinder and bracket at deployed,
intermediate and compact poses. This combines analytic attachment checks with
inspection of the source pixels selected for those attachments.

The follow-up pose inspection also found that the fixed lower cylinder stanchion
had been omitted from the source mask. Its coordinates were mathematically fixed,
but the visible base had no metal beneath them. The selected base now restores the
original support pixels around the cylinder heel. Three independent opaque-alpha
witnesses check the heel, post and pedestal junction, alongside the moving endpoint
checks. This is why a transform residual alone does not qualify a mechanism.

## Standalone laboratory conditions

These rules are authored evaluation fixtures. An external producer supplies its
own legality checks and completed values instead of inheriting these rules.

| Fixture | Accepted input and completed consequence | Explicit refusal or restriction |
|---|---|---|
| Curtain / divider | Toggle sets a bounded target. Registered source-boundary clearance against the authored capsule declares the laboratory passage open; see the bound geometry table below. A removed fixture is passable. | Damage at 0.75 or above blocks actuation. The curtain is explicitly manual; the divider additionally requires power above 0.05. |
| White Keel crane | Toggle or a 0..1 target advances the source's authored service range. The presenter maps that fraction into three rigid rotations and a constrained display rod. | Power, damage and installation interlocks are checked by the fixture. This does not test load limits, real dynamics or physical obstruction. |
| Brine material | Toggle or a frost fraction advances the colour condition while retaining one common coverage mask. | No mass, temperature or water inventory is created. A disabled or removed fixture cannot accept actuation. |
| Cartographer / clinical glass | Cycle chooses one declared endpoint, immediately published as completed insert state. | Authoring rejects undeclared endpoint states. The fixture does not infer material optics from alpha. |
| Pale mirror study | Toggle targets an authored 0.28 rad angle. Within 0.035 rad, available power enables the receiver state and its visible indicator. | Power loss or damage disables the receiver, including while the mirror remains aligned. This is an angle condition, not ray-traced reflection. |
| Breath membrane study | Equalize sets the declared differential to zero. Completed retraction opens the declared pressure boundary; native passage clearance follows the moving hem and active standing/crouched capsule. | Above 3,000 Pa, actuation is refused. Initial differential is 20,000 Pa. A refused request leaves the accepted pose unchanged. An already open or removed membrane remains physically passable even with unsafe pressure; no invisible pressure barrier or gas transfer is simulated. |

The actual rendered studies gate verifies both the accepted and refused paths.
The first receiver capture exposed an unshaded-material presentation defect:
changing emission alone left the visible status marker dark. The corrected marker
now changes its surface colour as well as its emission control, and the rendered
test compares aligned powered and unpowered frames at an unchanged angle.

## Authored route clearance and 007 handoff

These are registered cross-section passage proxies for the authored laboratory route, not full moving-body collision or pixel-driven physics. The moving carrier remains pre-rendered art. A retained source witness is transformed by the same component transform as that art; the authored fraction is derived from its boundary against the declared capsule envelope. One source pixel covers the explicitly bound native contact allowance.

| Passage / stance | Rest → fully open boundary (source px) | Capsule limit including 1px allowance | Derived fraction | First clear 60Hz fixture step |
|---|---|---|---|---|
| Low-Bell curtain, either stance | left x1441.5 →1771.5 | x1549.0 =gate1510 +radius38 +1 | 0.325757575758 | 28/84 |
| Clinic divider, either stance | right x1373.5 →1205.5 | x1276.2 =gate1300 −radius22.8 −1 | 0.579166666667 | 77/132 |
| Membrane, standing | bottom y857.5 →637.5 | y682.585640907288 =settled foot848.585640907288 −height165 −1 | 0.795065268603 | 72/90 |
| Membrane, crouched | same registered hem | y747.585640907288 =same foot −height100 −1 | 0.499610723149 | 45/90 |

The binding in `fixture.passage_clearance` retains component ID/albedo SHA256, alpha-support witness, offset, translation, original image dimensions and extent, depth/parallax, sidecar/gate identity and points, complete supporting surface, both capsule heights, radius, plane and native margin. `passage_clearance.gd` rejects stale carrier, floor, gate or actor bindings before authority configuration; the offline source validator independently verifies the retained source PNG bytes and boundary witnesses. Runtime uses no alpha collision extraction. The record is reproducibly supplied by `art_source/006_passage_clearance.json` through the artwork generators. Changes to any bound geometry require remeasurement and regeneration.

`threshold_for_height(geometry, height_m)` supports the bound standing-to-crouched interval and rejects nonfinite or unsupported heights. The authority's completed `passable` value describes the standard standing capsule. Spatial admission projects the accepted fraction using the actual active or saved stance. The membrane's native overhead shape keeps its lower edge at the registered hem throughout motion; it remains present when crouched passage is clear so native standing attempts beneath it are refused. The one-pixel graph allowance is not added as an invisible collision strip. Horizontal gates retain the documented cross-section proxy and its radius-derived clearance.

Session preflight restores candidate machinery first, constructs candidate native collision, and projects admission using the saved stance before validating the actor. Invalid candidate state cannot replace the live world. Full-precision JSON preserves accepted completed actuator and capsule values through save/load. Generation fencing still rejects commands from replaced lifetimes. A pressure fault does not alter the actual aperture: it refuses actuator commands while retaining geometrically valid passage.

For 007, replace fixture command acceptance and completed-state production with the owning simulation's identity/generation contract. Preserve the state-to-presentation projection, registered provenance and atomic candidate admission. Requalify clearance whenever the actor dimensions, source art/transform, route or contact configuration changes; do not inherit these authored fractions as universal mechanics. Native Godot collision here is explicitly a laboratory traversal fixture and carries no Rapier or owner-hardware performance claim.
