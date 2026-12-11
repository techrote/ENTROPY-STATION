# ES-007 physical behavioural intake and source custody

## Scope and rights decision

The owner-directed source inspection authenticated CyberSand commit
`05e8049054bc3b7ef8c87a809ffd1c57fcba972e`, tree
`596592a843aaddbb3bca35fa20e0998bd19ccddc`, using the GitHub connector on
11 December 2026. The local Git objects were checked against that exact commit.
Its `LICENSE_STATUS.md` records no selected public licence for original source.
Accordingly **no CyberSand implementation file or code block is transplanted**.
The ES-007 actor fleet/controllers/profiles are newly authored behavioural
reconstructions. There is no pixel engine, terrain sampler, Workbench dependency,
mask/cell publisher or donor inventory authority in this implementation.

## Exact behavioural sources inspected

| File under `godot/scripts/` | Git blob | Lesson retained |
|---|---|---|
| `player_actor_catalog.gd` | `d9f1269c4dfdc3088b68973110b235fb04cd7fb0` | Body-axis lander, distinct reverse authority, responsive rotation, sprung wheeled assembly |
| `player_vehicle_controller.gd` | `589fd0c4a1ce97b7cbc58cde5260eaf1be02abe4` | Angular-velocity targeting, strong counter-thrust, damped/drift toggle, axle motors and supported hop |
| `actor_rig_catalog.gd` | `6a294fb13513f9f82ac8d00fea92834e9ccc3e3e` | Gyrocrate rolling/spin/hop/recovery; crawler as a distinct actor candidate |
| `actor_rig_motor.gd` | `0273f5bf5d32eea914a346bbb8c8b6506869ef2a` | Spin-dependent supported hop and counterspin; pixel sweep/direct velocity implementation deliberately excluded |
| `actor_rig_actuation.gd` | `70c472641ff59bf43f77e2027a00dcc7200eb2cd` | Finite actuator envelopes, measured energy/force feedback, cancellation |
| `physical_flight_controller.gd` | `6e0f752ad42d1945c3724db71ba055ce171e096f` | Optional bounded vector/attitude assistance, no position authority, no windup |
| `physical_flight_profile.gd` | `e41835eeef657bee0e1d67c59e9c8a741e216ff9` | Explicit mass/inertia/response profiles |

PixelFlyers #952 was live-checked: head
`9d65055d4f515b40e05c8f0c385404a5360da72d`; frozen experimental candidate
`b0acff0546d80acf076e965ea610720314e5f2bc`. The latter's
`pixelflyers/flight_model.gd` blob `ec671eaac55e6e6c40729de10a196081a8bb1146`
and `pixelflyers/aircraft_rig.gd` were inspected. Retained lessons are bounded
body-axis propulsion, optional hover assistance sharing force authority,
explicit actuator state and genuine body-force integration. Its atmospheric
surfaces, sampled pixel weather, structural cohort code, historical test counts
and flight qualification are **not** imported or claimed for this game.

## Behavioural differences and fidelity boundaries

The original Arcadelander uses game/cell units. ES-007 uses metres, kilograms,
seconds and an explicit 64 px/m backend boundary. Its spacecraft and drone have
independent mass, dimensions, thrust/braking limits, angular response and energy
capacity. Exact numerical trajectory equivalence is not claimed. Default
`assisted` adds bounded gravity compensation for approachable indoor/orbital
flight; `damped` and `drift` retain the lander's characteristic body-axis manual
behaviour. Optional `vector` assistance provides a direct-translation aid.

Gyrocrate's donor motor directly drives an abstract body's horizontal velocity
when supported. This is replaced by real circular contact/torque and a separately
accounted flywheel energy reserve. Hops require support and spend stored energy.
The wheeled explorer replaces the donor's native pixel stair assist with genuine
wheel friction, groove-constrained suspension, damped springs and equal/opposite
axle torque. It has no decorative humanoid or separate rider authority.

Initial implementation checkpoints are not owner control-feel acceptance.
Native scenario metrics and adverse results are recorded separately in
`docs/reclamation/physics-qualification-007.json` when executed. Reference
backend remains stock Rapier2D 0.36.1 under Godot 4.7.2, one worker, inherited
from the exact ES-004 delivery manifests; no unqualified ES-005 3D correction.

## First native adverse campaign

The first native campaign (`evidence/physics-first-adverse-007.json`) passed 29/30
scoped cases. Its original drone cradle at `(128,-41.6)` px lay partly inside the
ship hull; physical return correctly stopped 0.238 m short. The corrected authored
cradle is `(166.4,-41.6)` px, outside the hull. No collision bypass/teleport fixes
this return. An insufficient original buggy gate allowed a tipped chassis to count
as travelled: later qualification includes upright attitude and suspension travel.
Energy refinement additionally reserves electrical work before flywheel charging
or a buggy hop and applies supported impulse reaction to a dynamic support body.

## Native contact and suspension correction

A source/API audit found a local integration error: Rapier2D contact normals
were already in the world basis but ES-007 transformed them by the rotating
wheel again. This made flat-deck support direction rotate with the tyre and fed
false slope targets into the chassis stabilizer. The correction uses the reported
normal directly and treats contact positions as global. Checked primary sources:
[Godot PhysicsDirectBodyState2D](https://docs.godotengine.org/en/stable/classes/class_physicsdirectbodystate2d.html),
[Rapier v0.36.1 contact publication](https://github.com/appsinacup/godot-rapier-physics/blob/v0.36.1/src/spaces/rapier_space_callbacks.rs),
and [direct-state getter](https://github.com/appsinacup/godot-rapier-physics/blob/v0.36.1/src/bodies/rapier_direct_body_state_impl.rs)
(blob `c7932212ef9f11d9aa49d7f0b692f2901fa49b29`).

The released actor uses native groove guides with explicit equal/opposite SI
spring/damper forces (3200 N/m, 360 N·s/m, bounded -1600..2400 N). This replaces
the initially underdamped native spring setup and keeps genuine wheel contacts,
load support and suspension travel. Axle drive is bounded, braking is dissipative
and cannot reverse an unloaded wheel within a single tick. No chassis velocity
clamp, synthetic traction or position write supplies vehicle motion. At the
slice's 4 m/s² artificial gravity, a ~7 m/s full-speed stop is a several-second
physical manoeuvre. The qualification records a three-second braking endpoint;
the earlier two-second failures remain adverse receipts, not rewritten passes.
