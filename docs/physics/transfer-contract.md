# Physical ownership and reference-frame integration

## Recovery status

The original coordinator, body adapter, unit conversion and frame conversion are
exactly recoverable from commit15229aaccba0e53f9e3f6147d4f3f87831fc8cc1, whose
147-check suite was observed on the actual Linux backend pair. Later local
hardening reached181 observed checks under both Linux engines but the executor
disconnected before its Git objects were published. This recovery adds the
specified hardening and25 independent adversarial checks to the recovered source.
**Its exact new source must be qualified again.** It does not inherit181/181.

## Authority and scheduling

`core/physics_domains/domain_coordinator.gd` extendsNode. A controlling scene
calls `advance_fixed_tick(Engine.get_physics_frames())` once from
`_physics_process`. Every live entity has exactly one owner and one real rigid
body. Factories construct detached, inactive destinations; they never publish
ownership. No await or physics solve occurs between source deactivation and
destination publication. Signals report completed state, and frame/domain/entity
registration is fenced during transactions.

Register each sector with
`register_frame(id, Transform3D, origin_velocity_world, angular_velocity_world)`.
Register domain factories through `register_domain("2d"|"3d", host, factory)`.
A factory receives a JSON-compatible entity record and returns a detached
RigidBody2D or RigidBody3D. The simulation host's complete global transform must be identity, including
origin and basis. Translated, rotated or scaled Node ancestry is refused so
controller snapshots and canonical records use the same coordinates. Logical
sector reference frames remain free to translate, rotate and move.
Graphical representations can use separate transforms.

`register_entity(record, body)` validates the Foundation record, actual backend
pair, registered frame/domain, direct parent host and live body. Initial authority
is published only after a valid actual-body snapshot. Commands enter through
`accept_command({entity_id,generation,sequence,tick})` and must match the current
generation and fixed tick with a strictly increasing sequence.

## Transfer requests and receipts

Required request fields:

| Field | Meaning |
| --- | --- |
| request_id | Unique, stable transaction identity |
| entity_id | Existing entity identity |
| expected_generation | Current ownership generation |
| source_domain | Current physical owner |
| destination_domain | Other physical dimension |
| target_sector_id | Registered destination frame |
| requested_tick | Earliest fixed tick to execute |

Optional frame IDs must equal the source record's sector and target sector.
There is no arbitrary target-pose teleport. `request_transfer` returns queue
admission, never an early committed result. `cancel_transfer` operates on a queued
request. Duplicate requests, stale generations, wrong sources and expired command
sequences are refused. `receipts()` returns independent JSON copies of completed
transfers and rejections, with source/destination snapshots, frame descriptions,
generation and capture accounting.

Construction, import, activation or post-activation snapshot failure retires the
staged destination and restores the original source state and authority. Source
deactivation refusal also restores the source, including the raw freeze/collision
flags altered before its controller hook refused. The destination's post-ready
collision layers/masks are captured before deactivation, so actor initialization
cannot erase its intended live collision channels.

Use `current_body(id)`, `snapshot(id)` and `active_authorities(id)` for integration.
`retire_entity(id, expected_generation)` cancels pending transfers, removes the body
before another solve and returns a preserved record with domainnone and generation
incremented. A tombstone fences the last live generation; a subsequent live
registration must use a newer generation.

## Adapter hooks and persistent references

`body_adapter.gd` wraps real rigid bodies without requiring controller inheritance.
Controllers may expose:

- `export_physical_state() -> Dictionary`, stored under state.adapter.
- `import_physical_state(payload)`, where explicitfalse rejects staging.
- `set_physics_authority(active)`, where explicitfalse refuses a transition.
- `can_transfer_domain(destination) -> bool` for occupancy, constraints and
  principal-frame restrictions.

All entity records and adapter payloads are JSON-safe. EngineObjects, RIDs, Nodes,
nonfinite numbers and malformed constraints/inertia fields are refused.
Equipment, inventory and damage references remain under the persistent state
dictionary and survive transfers. Active state.constraint_ids or controller
constraints block handoff until released.

Bodies should configure positive explicit inertia before transfer. A2D source
carries its measured Izz; a3D factory supplies the missing volumetric X/Y moments.
Spacecraft with noncentral COM, nonidentity principal axes, passengers or external
constraints remain ineligible until their complete mapping is separately qualified.

## Units and moving frames

Canonical positions are metres, mass is kilograms, time is seconds, angles are
radians and axes are right-handed XYZ. Canvas conversion is exactly64pixels/metre
with Y inversion. Planar orientation, angular velocity and torque inherit the
corresponding sign change; inertia and torque require the square of the scale.

For source local positionp and velocityv, frame basisR, origin velocityV and
angular velocityOmega, world velocity is

`R*v + V + Omega.cross(R*p)`.

The destination conversion subtracts its origin and rotational transport velocity
before inverse rotation. Angular velocity similarly adds/subtracts the frame's
world angular velocity. Frame basis validation rejects scale, shear, reflection
and nonfinite state. Frame registration alone does not apply fictitious forces.
`reference_frame.inertial_acceleration` supplies explicit origin, Coriolis,
centrifugal and Euler acceleration; the caller applies mass times that result
once in the appropriate fixed-step force phase.

## Conservative3D to2D capture

Default capture policyreject refuses nonplanar position/velocity/spin. It never
silently erases normal momentum. Tilt must be physically aligned first; arbitrary
out-of-plane orientation is refused even for capture.

`bounded_docking_capture` requires a registered fixed station anchor and
`capture_anchor_id`. Limits are `capture_max_offset_m` (default0.25),
`capture_max_speed_m_s` (default3) and `capture_max_spin_rad_s` (default2).
The source must lie inside the anchor's capture radius and satisfy its impulse,
angular-impulse and energy budgets. Position correction represents a short bounded
guide operation; the receipt records its exact displacement.

The capture removes normal velocity and forbidden spin, records the corresponding
linear/angular impulses and applies their opposite to the station reservoir's
ledger. The ledger includes angular impulse about the anchor, dissipated heat
and work supplied by a moving frame. Duplicate anchor registration cannot reset
that history. This reservoir models a station with fixed prescribed motion,
not an unconstrained finite-mass tug; finite-mass capture needs an explicit
two-body constraint/impulse solve.

## Qualification limits

Original source had actual147-check transfer evidence; recovery adds guard tests
for malformed data, host axes, ready-time layers, refusal rollback and retirement.
The reconstructed commit requires its own fresh report. Dynamic collision
suitability remains separatelyHOLD: backend co-loading and transactional authority
do not qualify general opposing-body CCD. Raw callbacks and headless engine
monitors do not establish owner-hardware performance.

## JSON persistence boundary

Godot's JSON decoder may return whole numeric values as floats. Persistent entity
schema_version/generation fields therefore accept finite, nonnegative whole
numbers and normalize them to runtime int at admission. Fractional or nonfinite
values are rejected. Float-decoded generations beyond the exact53-bit integer
range are rejected to avoid silent identity aliasing. Runtime command sequences,
ticks and expected_generation transfer tokens remain strict int values. The test
performs a real JSON.stringify/JSON.parse_string round trip before real-body
registration and checks that the published runtime generation is an int.

## Finite guide displacement and angular momentum

A bounded guide changes the body's position as well as its velocity. The station
reaction is the negative of the complete before/after angular momentum difference
about the anchor, including both spin and orbital terms:

`reaction = -[(r_after-anchor) × (m*v_after) + I_after*w_after - (r_before-anchor) × (m*v_before) - I_before*w_before]`

Using only the final lever arm crossed with net impulse omits the change of
orbital angular momentum from guide displacement. The real-body test has mass
4 kg, offset 0.1 m and tangential momentum (8,-2,0) kg m/s. Together with spin
capture, the station must receive (0.5,1.25,0) N m s. An anchor whose angular
budget is 1 N m s rejects this operation without changing its ledger. This
reconstructed correction requires a fresh exact-source qualification run.

## Pre-mutation controller validation

An optional `validate_physical_record(record) -> bool` hook verifies any
controller-owned mass and inertia model before payload import or body writes.
A failed initial admission freezes the body and clears its physics authority.
This prevents a persisted outer mass from overriding an incompatible module model.
