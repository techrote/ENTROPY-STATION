# Spacecraft and mechanical integration contract

Status: experimental / draft / HOLD. This is original ENTROPY STATION gameplay
implementation. No CyberSand implementation was copied. The shared engine
reference remains Godot 4.7.2; an engine/backend combination is qualified only by
its exact-source runtime reports. General dynamic collision suitability remains
HOLD independently of controller, docking or ownership tests.

## Contents

- **Bodies and frames** — SI units, principal inertia axes and the enforced physical-host boundary.
- **Controls and telemetry** — Fenced commands, finite propulsion and renderer-facing snapshots.
- **Crew occupancy** — Measured crew mass, conservative capture/departure and reversible commits.
- **Construction receipts** — Exact approved-transaction schema and fixed-boundary application.
- **Docking, towing and hatch** — Real constraints, force limits, lifecycle and external work.
- **Persistence and transfer** — JSON-only payloads, consistency validation and ownership restrictions.
- **Qualification** — Runnable scenes, numerical cohorts and the limits of available evidence.

## Bodies and frames

The production adapters are gameplay/spacecraft/spacecraft_body_3d.gd and
spacecraft_body_2d.gd. Create a detached body, call
configure(vessel_id, entity_id, generation), then add it to its physical domain.
The catalog IDs are eva_rig, utility_shuttle, salvage_tug, survey_cutter and
cargo_platform. Exactly one body owns an entity at a time; the coordinator,
not a second controller or visual node, publishes that ownership.

Canonical positions are metres, velocities metres per second, mass kilograms,
angles radians and angular velocities radians per second. Axes are right handed.
Authored forward is -Z. The planar adapter uses XY and maps to Canvas at
64 pixels per metre with inverted Y. Angular velocity changes sign at that
boundary; torque and inertia use the square of the length scale.

Every module contributes its mass, centre and body-local inertia. A box supplies
its analytic tensor unless a validated symmetric custom tensor is supplied.
The combined COM is the mass-weighted centroid. The full tensor includes each
module's own inertia and the parallel-axis products, including off-diagonal
terms. It is not approximated by the outer bounds of an assembled ship.

The 3D native body uses the principal axes and diagonal moments of that full
tensor. Authored collision modules, thrusters and ports stay in the hull frame.
Use hull_basis(), hull_transform() and hull_point_to_world(point_m) for authored
geometry. Do not treat the body's raw basis as the hull's visual orientation
after an off-axis cargo change. A body's origin stays at the authored hull origin;
native linear_velocity is the velocity of its COM.

velocity_at_hull_point(point_m) returns COM velocity plus angular transport to
the requested hull point. This is the correct departure, tow or seat velocity.
Transform interpolation belongs to presentation; it does not write interpolated
poses back into the authoritative rigid body.

Physical simulation hosts are required to have identity transform for the
current actor/ship integration. Moving sector origins and rotating logical
reference frames belong to the domain coordinator, not transformed physical
Node ancestry. Boarding explicitly rejects a nonidentity effective host and
mismatched actor sector/domain before changing mass or occupancy. This enforces
the boundary where current actor snapshots and canonical local coordinates agree.
It is not an assertion that arbitrary transformed-host boarding is qualified.

## Controls and telemetry

submit_command(command) returns an admission receipt. The command is:

~~~gdscript
{
    "generation": 7,
    "sequence": 241,
    "tick": 1205,
    "translation": Vector3(0.0, 0.0, -0.7),
    "rotation": Vector3(0.0, 0.2, 0.0),
    "assist": true,
    "brake": false
}
~~~

Generation must match the current owner. Sequence is strictly increasing;
tick cannot move backwards. Stale, duplicate, nonfinite, docked and inactive
commands are rejected. The cumulative scene first admits the envelope through
coordinator.accept_command so that the command also matches its authority and
current fixed tick, then submits it to the body. A standalone engineering scene
may control an isolated adapter directly.

Translation and rotation inputs are dimensionless and limited to unit magnitude.
In assisted mode they request velocity and angular rate; inertial mode requests
acceleration and rotational acceleration. Brake requests a zero-velocity/rate
target through the same actuator system. None of these modes directly sets body
velocity as a flight shortcut.

The allocator requests bounded nonnegative fractions from positioned directional
thrusters. Actual thrust has a first-order response, finite energy demand and
disabled-component constraints. Each applied force contributes its actual lever
arm torque about the current COM. Residual requested force and torque remain
observable when damaged or undersupplied propulsion cannot meet a request.

set_component_enabled(component_id, enabled) changes a known thruster only.
The catalog has 24 nozzles, using stable IDs thruster:0 through thruster:23.
The current adapters expose mass, battery energy, assistance and damaged thrust
through snapshot(). This typed renderer telemetry includes Vector3 and
Quaternion values and must not be passed directly to JSON persistence.

snapshot() includes entity_id, sector_id, generation, physics_domain,
position_m, hull orientation, linear_velocity_m_s, angular_velocity_rad_s,
mass_kg, center_of_mass_m, energy_j, occupant_id, crew_mass_kg, docked, vessel_id,
authority and thruster residual/actuation telemetry.

set_physics_authority(active) fences force submission. Inactive controllers stop
their transient inputs. The coordinator additionally controls freeze, collision
channels, visibility and lifecycle; a renderer must not call those independently.

## Crew occupancy

board(actor_id, expected_generation, actor_snapshot) validates identity and the
shared coordinate boundary, then captures an occupant physically. The supplied
actor snapshot carries its actual mass, canonical pose, velocities and
state.physical_inertia_kg_m2. It must name the same sector and physical domain.
A missing or mismatched frame is rejected rather than guessed.

The two-argument board form remains for explicitly synthetic laboratory fixtures:
it supplies a 100 kg co-moving occupant with a documented default suit inertia.
Gameplay actors must supply their measured snapshot. It is not a way to create
an inventory item or suppress a live astronaut's mass.

Successful boarding adds a crew module at the seat, recomputes the native mass,
COM and inertia, and conserves total incoming linear and angular momentum.
The seated actor has no duplicate native collision volume. The receipt includes
accepted, reason, entity_id, actor_id, generation, crew_mass_kg, ship_mass_kg,
linear_velocity_m_s, angular_velocity_rad_s, momentum quantities,
capture_energy_change_j, capture_work_supplied_j, capture_energy_lost_j and
station_constraint_active.

A stationary docking anchor represents a prescribed station reservoir. Immediate
ship/crew capture is accounted by the receipt; subsequent dock constraint
impulses exchange momentum with that reservoir. Do not infer isolated two-body
momentum conservation for a ship constrained to an infinite-mass station.

The cumulative boarding transaction is:

1. Preflight proximity or an explicitly secured station berth, actor state,
   vehicle seat, generation and active constraints.
2. Call ship.board with the actor's actual snapshot.
3. Call actor.enter_vehicle; if it rejects, call ship.cancel_boarding in the
   same fixed frame before any physics advance.
4. Keep the seated actor's representation at the ship's full seat pose and
   transported velocity/spin while the ship is its physical mass owner.

Departure starts with preview_disembark(actor_id, generation). This read-only
receipt provides the exact candidate position_m, linear_velocity_m_s,
orientation and angular_velocity_rad_s. The actor can test exit volume and
admissible orientation before any state changes.

After clearance succeeds, call disembark and pass those four values into
actor.exit_vehicle. The ship removes the crew module and computes the remaining
ship's velocity/spin so that departing actor plus ship preserve linear and angular
momentum about a common origin. Departure work and dissipated energy are reported.

If the actor unexpectedly refuses the committed departure, cancel_disembark
restores the ship's prior occupancy, mass, pose, both velocities and controls.
Both rollback APIs reject a mismatch or any intervening physics advance.
A caller must not use rollback as an after-the-fact momentum reset.

## Construction receipts

Mission 001 owns physical consequences and assembly representation. Mission 003
owns authorization, resources, inventory, progression and construction
transactions. queue_construction accepts a receipt after that authority has
already approved it; an arbitrary external approved boolean is not authorization.

The current accepted operation is attach_module:

~~~gdscript
{
    "approved": true,
    "transaction_id": "construction:salvage-module-71",
    "entity_id": "spacecraft:player",
    "expected_generation": 7,
    "operation": "attach_module",
    "module": {
        "id": "module:salvage-71",
        "kind": "cargo",
        "mass_kg": 600.0,
        "position_m": Vector3(3.0, 2.0, 1.0),
        "size_m": Vector3(1.0, 1.0, 1.0),
        "inertia_tensor_kg_m2": Basis.from_scale(Vector3(1100.0, 1300.0, 1700.0))
    },
    "incoming_linear_velocity_m_s": Vector3(2.0, 0.0, 0.0),
    "incoming_angular_velocity_rad_s": Vector3(0.4, 0.2, -0.3)
}
~~~

The module position and size are in hull-local metres. Its tensor is expressed
in the same hull axes; size supplies collision geometry. Incoming velocities are
in the physical simulation frame, and the module's incoming world COM is the
ship hull point named by position_m. The tensor field is optional; omitting it
selects analytic box inertia. All numbers must be finite, mass and sizes positive,
IDs nonempty and unique. Crew modules belong exclusively to occupancy and are
refused by this construction API.

This live service takes typed Vector3/Basis values. A JSON transaction integration
must validate its numeric arrays and decode those types before calling it;
persistent spacecraft payloads use the codec described below. There is no
implicit string-to-vector coercion.

Admission returns staged_for_fixed_tick and the transaction ID. It does not
publish an early mass change. At the next spacecraft physics callback, the
adapter rechecks generation, authority, active docking/tow constraints and the
complete proposed assembly. It refuses repeated transaction IDs, repeated
pending module IDs or changed conditions without a partial mass update.

The successful construction receipt reports attached_conserving_momentum,
transaction_id, generation, mass_kg, total linear momentum and angular momentum
about the new combined COM. The incoming module's supplied inertia participates
in angular momentum; it is not replaced by an assumed box inertia. The ship's
new principal frame and live collision/visual modules are then installed.

Applied transaction IDs survive persistence. Import cancels staged, uncommitted
construction so an old queued action cannot appear after restore. A failed
constraint race may be retried when the obstruction is released because the
transaction has not been marked applied. Module removal, resource reservations
and multi-entity construction rollback remain outside this initial adapter.

## Docking, towing and hatch

mechanical_links.gd is a service holding weak runtime references and real backend
joints. These references never enter persistence.

request_dock(ship, anchor, options) accepts same-domain physics bodies. Optional
ship_port_m and anchor_port_m are typed hull-local Vector3 values. Defaults are
1.25 m capture distance, 1.2 m/s relative speed and 0.4 rad alignment error.
Ports and limits must be finite. Admission creates a real fixed 3D joint or
angularly restricted 2D pin and records approach measurements.

Capture secures the admitted relative pose; it does not teleport hulls into
perfectly coincident meshes. release_dock is reversible. A ship generation change,
lost body or revoked authority invalidates its old constraint. When a mass change
rotates a ship's principal body axes, the service recreates the joint at the
existing world frame, preserving the physical anchor relationship.

guidance returns offset, distance, closing speed, relative speed, alignment and a
bounded suggested velocity. It is advisory and does not write body poses.

attach_tow(ship, cargo, ship_anchor, cargo_anchor, length_m, options) creates a
tension-only force pair. Defaults are 1800 N/m stiffness, 600 N*s/m damping and
18000 N breaking force. The initial length must be at least 0.5 m. Invalid
geometry or coefficients are rejected. Release and overload remove both bodies'
mechanical-constraint markers.

reel_tow adjusts at most 0.25 m per call within 0.5–100 m and records external
winch work. Mission 003 may budget power/resource costs around that request.
The service does not claim that retraction is free energy. Tows prevent an entity
from changing physical domain until detached.

mechanical_hatch.gd adds an original 80 kg sliding panel, one permitted translation
on a real six-axis joint and a finite force actuator. submit_command accepts
generation, strictly increasing sequence and a boolean open target.
set_powered removes actuator force. snapshot exposes displacement, travel,
force, positive work, dissipated energy and constraint state. Native contact
with an obstruction stops the panel; motion is not driven by interpolated poses.

## Persistence and transfer

export_physical_state returns a JSON-only adapter dictionary or null if current
state cannot be validated. It includes schema version, vessel ID, modules,
disabled thruster IDs, energy, occupant and crew payload, assistance preference,
last command sequence/tick and applied construction transaction IDs.

Vectors become three-number arrays; quaternions use XYZW arrays. Custom inertia
uses nine column-major numbers. Nodes, RIDs, unsupported engine variants,
nonfinite values, malformed modules and inconsistent crew state are rejected.

import_physical_state builds and validates a fresh candidate before replacing
the live model. The import preserves identity fields owned by the coordinator;
it resets transient thrust commands and throttle response so the new owner must
receive a fresh fenced input. Command cursors and assistance preference remain.
Invalid import does not partially change native mass or assembly.

entity_record is the canonical foundation-shaped record. Its 3D pose names the
physical principal axes, while typed snapshot orientation names the hull.
The state explicitly says COM-referenced linear velocity and carries measured
physical inertia. Equipment, inventory and damage references outside adapter
remain the coordinator's authoritative state.

validate_physical_record is an optional coordinator hook used before payload
import or native-body writes. It requires the outer mass and active inertia
moments to agree with the decoded module model within eight float32 epsilons
relative to their SI magnitude. A positive but unrelated outer mass cannot
silently override the model. 2D validates Izz while preserving carried X/Y
metadata; a 3D factory may fill missing zero X/Y moments from its module model.
Any supplied positive volumetric moment must match that model.

can_transfer_domain refuses an occupied ship, active dock/tow, pending assembly,
noncentral COM or nonidentity principal frame. For eligible plain vessels, the
coordinator stages the destination, copies JSON payload and persistent references,
converts frames and units, fences generation and publishes exactly one owner.
A 3D-to-2D transfer must satisfy the coordinator's momentum policy; the ship
adapter never silently discards out-of-plane velocity or spin.

## Qualification

The cumulative expedition scene is the primary gameplay demonstration. The
separate spacecraft_lab.tscn is a diagnostic five-vessel scene exposing
propulsion, assistance, component damage, docking, towing, test modules and the
mechanical hatch. See spacecraft-laboratory.md for controls and profile values.

Executable numerical suites are spacecraft_test.gd, spacecraft_crew_test.gd,
spacecraft_state_test.gd, spacecraft_assembly_test.gd and spacecraft_hatch_test.gd.
They measure actual force integrals, native mass response, full momentum,
constraints, persisted-state rejection and live ownership transactions.

An executor outage interrupted unpublished local checkpoints. Recovered source
has new Git identities. Combined source `518fdd23f47491b00ef84a9880378b100000aaaf`
now has fresh Windows/Linux reports: all six spacecraft suites pass 582 checks
per OS, including the exact allocation oracle, native same-tick mass/inertia
probes and lifecycle guards. The result is retained in
`evidence/spacecraft/518fdd-functional-scaling.json` with the exact tested tree,
workflow, job IDs and retrieved-log hashes. Earlier passing counts remain
observations of their own source identities. The recorded
float32 tensor-oracle correction, render-await force undercount, custom-inertia
momentum discrepancy and failed joint-refresh approach remain in the recovery
documentation.

Hosted callback timings and software-rendered images establish functional
evidence, not owner-hardware frame pacing or subjective control acceptance.
General opposing-body collision suitability, engine migration and physical owner
acceptance remain explicit HOLD gates.

## Native mass publication

Pinned Godot Rapier v0.36.1 has an observed custom-property publication defect: assigning mass, explicit COM and inertia updates its public cache but leaves native Rapier mass stale until a later recomputation. Both Windows and Linux crew tests observed 2500 N·s producing 1.041666746 m/s after boarding, exactly the previous 2400 kg response rather than the occupied 2500 kg response. The retained receipt is `docs/physics/recovery/native-mass-publication-failure.json`.

The vessel adapters publish through one synchronous PhysicsServer transaction after final shape construction: reset mass properties to mark the pending update, immediately restore the authoritative explicit mass/COM/inertia via server setters, then submit a zero central impulse to run the backend's existing forced recomputation. No simulation step occurs between these operations and the zero impulse supplies no momentum. Initial tree entry also executes this transaction. Direct-state inverse-mass getters are insufficient as a verification oracle because this backend reads an already-updated wrapper cache. The crew suite instead reads the native linear and angular velocity response to immediate same-tick impulses after boarding/rollback and departure. The fresh Windows/Linux native impulse and publication-invariance probes now pass at the exact source recorded in `evidence/spacecraft/518fdd-functional-scaling.json`; this does not claim the stock backend is generally repaired.

The first fresh publication run corrected native linear mass response in both dimensions, then exposed queued 3D principal-frame notification: the same-tick construction angular probe measured 0.00260219 rad/s error. The 3D transaction now calls `force_update_transform()` before publishing inertia. Godot's implementation flushes only a pending transform notification, aligning native world inertia with the newly selected principal axes. The independent probe checks the native server basis before its angular impulse. Zero-publication invariance compares native server readings immediately before and after the transaction; scene-node velocity caches are recorded separately because they can describe a different solver callback phase.

## Strict runtime command boundary

Vessel `submit_command` validates the public boundary even when called directly without the coordinator. `generation`, `sequence` and `tick` must be actual GDScript integers: fractional values, integer-looking floats, strings, booleans and missing tokens are rejected before command or cursor changes. Persistent JSON state has a separate normalization policy; it does not weaken runtime fences. Optional `translation` and `rotation` must be finite Vector3 values, and optional `assist`/`brake` must be booleans. Valid movement magnitudes are capped at one. A supplied `entity_id` must be the vessel's exact string identity; omission remains valid for callers that explicitly target the body instance. The cumulative laboratory also passes commands through the coordinator.

Rejection leaves the preceding command, throttle response, energy, equipment state and sequence/tick cursors unchanged. The state suite now exercises both adapters with malformed motion, modes, IDs and fence tokens, including a malformed future sequence followed by a legitimate next command. This prevents the malformed packet from poisoning admission or raising a typed-assignment script error.

Docking guidance computes both relative and closing speed at the supplied `ship_port_m` and `anchor_port_m`, including each body's angular velocity. Generic planar bodies use their configured COM with the same 64 px/m and Y-axis conversion as the actor/vessel adapters. Rotating-port fixtures distinguish this from a center-velocity shortcut. `suggested_velocity_m_s` remains a position-seeking approach target for the laboratory's stationary service berths; a general moving-anchor autopilot is not qualified by those fixtures.

## Allocation geometry cache and hosted scaling

The allocator retains its original twenty coordinate-descent sweeps, clamp order,
force application, thruster response and energy accounting. It now caches only
the six-axis nozzle columns and their squared norms. Each allocation checks the
exact COM, hull size, ordered nozzle position, direction, capacity and enabled
state; a change rebuilds that dimensional layout. The two-dimensional and
three-dimensional layouts are separate. New command targets, current inertia,
velocity, nozzle response and energy demand remain live values. Reconfiguration
clears all layouts. No tolerance, hashed geometry identity or warm-start solution
changes control behavior.

`tests/physical/fixtures/spacecraft_uncached_model.gd` preserves the exact
pre-cache allocator from `37cc5d7a4052ea79604e514092accedadc145bd1`.
`spacecraft_scaling_test.gd` compares exact output dictionaries, throttle arrays
and energy values for all five vessels in both dimensions, then tests damage,
cargo/crew COM changes, removal, nozzle geometry/capacity/order and reconfiguration.
This comparison is a behavior regression oracle, not a new physical qualification
of the optimizer's original control choices.

The same suite samples 1, 8 and 32 live bodies with cached and uncached allocation.
A sampler runs after the vessel callbacks on every fixed tick and checks each
body's callback counter advanced exactly once. It discards sixteen warmup ticks,
then records 120 aggregate callback costs, every individual callback cost and wall
tick intervals. Both 2D and 3D are exercised; collision layers are disabled to
isolate active-control scaling. Rows identify ordering, engine tick rate and body
mix. These are shared hosted CPU measurements, not renderer throughput, collision
scaling or acceptance on the owner's Ryzen/TITAN system. No timing threshold
changes the force model or determines a physics pass.

## Strict construction receipt admission

`queue_construction` accepts a real boolean `approved`, integer
`expected_generation`, and string `transaction_id`, `entity_id` and
`operation`. JSON transport must explicitly decode and validate the receipt
before calling this runtime API; floating generations and text such as
`"approved": "true"` are rejected. The module ID is a string, with an optional
string kind. Vectors remain typed canonical SI values. Malformed receipts do not
reserve a transaction ID, stage a module, alter mass or publish native properties.
The assembly suite retains adverse coercion cases and then commits the same
legitimate transaction successfully. Mission003 continues to own approval,
inventory and resource transactions.

## Explicit actor geometry at the boarding boundary

Both vessel adapters use `crew_payload.read` before changing occupancy, mass,
inertia or native velocity. If an actor snapshot includes
`state.physical_geometry`, that metadata must identify `standing_settled`,
a positive finite `height_m`, and a finite `com_local_m` at the supported
actor origin (within 10 micrometres). Explicit compact geometry, a pending shape
update, an offset COM or malformed metadata is rejected transactionally.
This restriction reflects the current crew momentum representation: it uses the
snapshot pose origin as the incoming COM and does not reconstruct compact actor
shapes. Old callers that omit this optional metadata retain the existing API.
The actor adapter separately checks its live geometry before admitting boarding
or transfer; the ship guard provides the same boundary for direct callers.
The crew suite exercises rejected metadata in both domains and then boards and
rolls back a valid standing payload.

### Scalar residual follow-up

The first cached implementation passed all 552 exact allocation comparisons and
414 exact full-step comparisons on Linux in combined source
`57654da5ec22f471542ab620c50d2aa23326df8b`, workflow
`48699476343`, spacecraft job `149695126025`. Its 32 active 3D vessel
callback sum still measured 19.042 ms at p50 versus 25.994 ms for the frozen
uncached implementation. This is a measured hosted CPU limitation even without
collision pairs; it is not a 60 Hz owner-hardware acceptance result.

The follow-up uses six explicitly typed scalar residuals and unrolls the
six-term projection and residual updates. It preserves the initial zero
accumulator, term order, twenty sweeps, division, clamp and solution update
exactly. Columns and norms retain the existing cache and invalidation checks.
No float32 vector dot product, approximate convergence exit or alternative
control allocation is introduced. The same frozen pre-cache oracle and the
same active-body cohorts remain the gates. The follow-up passed those gates on
both Linux and Windows in combined source
`518fdd23f47491b00ef84a9880378b100000aaaf`, tree
`234ed0b0a15be9ddced333b7a536573684848a44`, workflow `48700523348`.
Each OS completed 552 exact allocation comparisons, 414 exact full-step
comparisons and all twelve scaling cohorts with zero callback discontinuities.
The complete suite results are retained in
`evidence/spacecraft/518fdd-functional-scaling.json`.

Paired aggregate control-callback p50 values in that run:

| Hosted OS | Domain | Active vessels | Scalar cache (ms) | Frozen uncached (ms) |
| --- | --- | ---: | ---: | ---: |
| Linux | 2D | 1 | 0.719 | 1.675 |
| Linux | 2D | 8 | 3.484 | 7.245 |
| Linux | 2D | 32 | 11.853 | 26.815 |
| Linux | 3D | 1 | 0.809 | 1.817 |
| Linux | 3D | 8 | 3.832 | 8.186 |
| Linux | 3D | 32 | 13.108 | 30.755 |
| Windows | 2D | 1 | 0.291 | 0.703 |
| Windows | 2D | 8 | 2.091 | 5.226 |
| Windows | 2D | 32 | 8.260 | 20.993 |
| Windows | 3D | 1 | 0.330 | 0.782 |
| Windows | 3D | 8 | 2.408 | 6.039 |
| Windows | 3D | 32 | 9.768 | 25.183 |

The 32-vessel 3D p99 callback sums were 14.490 versus 31.385 ms on Linux,
and 10.997 versus 30.547 ms on Windows. Host load differs across runs;
these paired observations do not isolate a cross-run speedup against the
first cached version. They establish lower callback cost than the unchanged
frozen allocator while retaining exact outputs. Even the improved 32-vessel
callback workload consumes a substantial fixed-step budget before collision
solving or rendering. No owner-hardware throughput acceptance is inferred.
