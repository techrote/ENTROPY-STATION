# Physical integration interfaces

These additive interfaces preserve ES-FOUNDATION-000 contracts and schemas.
They do not migrate sibling engine pins or transfer ownership of presentation,
inventory, resources, progression or construction authorization.

## Coordinates and authority

Canonical values use metres, seconds, newtons and kg·m² with right-handedXYZ,
+Y upward. Planar adapters alone convert to64pixels/metre and downward-positiveY.
Frames include pose, translating origin velocity and angular velocity. Transfers
include the angular-velocity cross-position contribution and retain stable identity.

DomainCoordinator registers frame/domain factories and schema1 entity records.
Commands use entity ID, generation, sequence and the current fixed tick. Transfers
are queued, validated, staged and atomically committed or rolled back. Retirement
leaves generation tombstones. One entity has one authoritative physical domain.

The cumulative laboratory registers both astronaut and spacecraft. Factories
dispatch record.kind. Its playable airlock changes astronaut ownership; the
spacecraft state cohort separately tests unoccupied vessel dimensional transfer.

## Presentation mission002

| Interface | Meaning |
|---|---|
| coordinator.snapshot(entity_id) | JSON-compatible authoritative entity state |
| actor.snapshot() | Actor pose, motion, mode, equipment and finite propellant |
| ship.entity_record() | Persistent physical principal-frame record |
| ship.hull_transform() | Hull presentation/attachment frame |
| ship.snapshot() | Typed live telemetry, separate from persistence |
| actor.tether_render_state() | Endpoint positions, rest length and tension |
| actor.grip_state() | Current authoritative grip; avoid a separate UI flag |
| expedition.snapshot_state() | Cumulative records, ledger and receipts |
| expedition.presentation_state(fraction) | Presentation-only interpolated actor/hull poses |

PoseHistory retains two fixed-boundary observations per entity. It clamps
interpolation, rejects stale/duplicate observations, resets on generation changes
and refuses frame changes without a new generation. It never writes a physical
body, and its output explicitly states authoritative=false. Retirement prevents
stale presentation resurrection. Rendering should identify representations by
entity ID/generation and discard old body references after replacement.

The laboratory camera smooths presentation only. Mission002 may replace every
diagnostic mesh, layer, label, effect and camera while consuming these physical
states. Actor capsules and vessel hulls retain collision authority.

## Habitat mission003

Inventory, equipment and damage references survive domain transfer. Mission003
authorizes resource/progression transactions; the physical layer accepts their
approved construction receipts. A unique transaction ID and generation fence
prevent duplicate/stale assembly. Physical completion recomputes mass, centre of
mass and the full inertia tensor and applies incoming linear/angular momentum.

Persistent inventory must consume the physical completion receipt, not merely
a queued request. Dock/tow/grip constraints are rechecked at commit. Stored energy,
disabled propulsion, crew payload and applied transaction IDs are persistent
spacecraft state. Invalid data is rejected before mutating a live model.

## Occupancy and equipment

Boarding transfers the astronaut's actual mass, inertia and momentum into the
vessel. The actor retains identity and equipment references while frozen, hidden
and excluded from independent collisions. Its seated snapshot follows the seat
transform, point velocity and spin.

Departure previews do not mutate occupancy. The actor checks its capsule against
the actual departure volume before crew removal. If reactivation unexpectedly
fails, a same-fixed-tick rollback restores the vessel's original crew and dynamics.
A secured station airlock has its own bounded access transaction; ordinary EVA
boarding reach stays bounded. Vessel replacement is refused during that handoff.

Eligible colliders use es_magnetic and es_climb metadata. Moving fixtures may
provide es_linear_velocity_m_s and es_angular_velocity_rad_s; dynamic supports use
their actual rigid-frame motion. Grips and tethers retain anchor references and
clean up when their physical bodies retire. Dynamic support reaction conservation
has a separate retained adverse case and must not be assumed from static-platform
stability or a long moving-kinematic-platform pass.

## Hazards, input and capture

actor.apply_hazard_force(force_n,damage) is the suit-facing force/damage entry.
Spacecraft forces act on the real hull; set_component_enabled(id,enabled) makes
allocation observe failures. Presentation snapshots cannot authorize physical
damage, mass changes or domain ownership.

InputBridge samples keyboard, mouse and controller once per fixed tick. Commands
pass generation/sequence fencing before reaching actors or the ship. Assistance
is explicit. Transform assignment in tests is limited to declared initial
fixtures; the full expedition route is completed by actual motion.

Ordinary3D→2D conversion rejects unrepresentable offset, orientation, velocity and
spin. Bounded docking capture requires an eligible anchor and finite impulse,
angular-impulse and energy budgets. The fixed station reservoir records reaction
momentum and dissipation/work. Unsupported orientation is still refused.

Occupied, docked, towed, pending-assembly and unsupported off-centre/principal-frame
vessels cannot transfer dimensions. High-speed opposing-body CCD retains failures.
These constraints, the newer engine candidate and production admission remain
Draft/HOLD pending integrated and physical owner qualification.
