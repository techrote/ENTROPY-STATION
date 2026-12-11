# Spacecraft physical foundation

Disposition: experimental / draft / HOLD. This is original implementation for
ENTROPY STATION. No CyberSand implementation was copied, and no public project
licence is inferred from repository visibility. CyberSand and its PixelFlyers /
Arcadelander work remain behavioral and engineering references.

## Runnable scenes

The cumulative mission scene is
scenes/laboratories/physical/expedition.tscn. It joins actor locomotion, actual
physical-domain ownership transfer, boarding, flight, docking, EVA, tether and
salvage recovery. The parent mission owns that integration.

The focused scene scenes/laboratories/physical/spacecraft_lab.tscn exposes the
same spacecraft and mechanical adapters with original diagnostic geometry.
Use the staged physical project and actual Rapier backend pair; launch that scene
with the qualified Godot executable using --path STAGE and the scene resource.
Do not run it against an unmodified foundation while assuming Rapier was loaded.

| Control | Action |
| --- | --- |
| 1–5 | Select EVA rig, utility shuttle, salvage tug, survey cutter, cargo platform |
| WASD / Space / Ctrl | Local translation; W is forward along -Z |
| Arrows / Q / E | Pitch, yaw and roll |
| Shift / Tab | Brake / toggle flight assistance |
| Enter | Capture or release the nearby docking berth |
| T / Y | Attach or release tow / retract 0.25 m |
| H | Open or close the constrained physical hatch |
| K | Disable or restore starboard forward nozzles |
| M | Supply one explicitly approved laboratory fixture module |
| R / F1 | Reset with a new generation / toggle control reference |

A controller uses left stick translation, triggers lift, right stick rotation,
shoulder buttons roll, A docking, B braking, X towing and Y assistance. The input
adapter exposes deadzone, pitch inversion and independent translation/rotation
scales without modifying the shared project InputMap.

## Five physically distinct profiles

| Profile | Dry mass kg | Main acceleration m/s² | Speed target m/s | Response s | Battery MJ |
| --- | ---: | ---: | ---: | ---: | ---: |
| EVA propulsion rig | 120 | 2.2 | 5 | 0.08 | 1.2 |
| Utility shuttle | 2400 | 5.0 | 12 | 0.14 | 36 |
| Salvage tug | 7200 | 2.2 | 9 | 0.42 | 96 |
| Survey cutter | 1900 | 8.5 | 28 | 0.17 | 48 |
| Cargo platform | 18000 | 1.3 | 7 | 0.75 | 180 |

These are gameplay configuration targets, not universal collision-safe speed
limits. The authenticated Rapier opposing-bullet CCD exclusion and adverse
contact fixtures remain a separate HOLD. A low speed-target setting alone is
not a qualified collision remedy.

The survey cutter defaults to inertial control. Other profiles default to
velocity and angular-rate assistance. Assistance requests a wrench through the
same finite positioned thrusters; it cannot invent force, bypass a disabled
component or ignore depleted energy. The bounded allocator reports residual
force and torque. Propulsion response and battery demand are integrated using
the actual fixed-step duration.

## Physical representation and persistence

Each module contributes mass, COM and a full inertia tensor. Principal axes are
computed from the symmetric tensor and the actual 3D body adopts those axes.
Authored hull geometry, thruster positions, ports and presentation stay in the
hull frame. 2D dynamics use canonical XY mapped once to 64 pixels per metre with
Y inversion; torque and inertia use the squared unit scale.

Public typed snapshot() data is for rendering and local controls. entity_record()
and export_physical_state() are JSON-only persistence boundaries. The canonical
3D pose is the physical principal frame, not the authored hull visual frame.
Existing controller command generation and transaction cursors survive import.
An invalid import rejects a fresh candidate without mutating the live adapter.

Crew is an occupancy-owned module carrying measured astronaut mass and inertia.
Capture and departure preserve combined linear and angular momentum, and report
kinetic energy supplied or dissipated. The actual seated actor has no duplicate
collision volume. A preview allows actor clearance validation before either
occupancy owner commits; immediate rollback is rejected after a solver step.
Occupied, constrained, noncentral or off-axis vessels explicitly refuse domain
handoff until their complete mapping can be qualified.

## Mechanical boundaries

Docking uses actual fixed constraints, approach speed and alignment admission,
and reversible release. When mass recomputation changes the principal body axes,
existing docking joints are recreated at their world frame. Tows are
tension-only spring/damper links with equal and opposite forces, a finite
breaking load, generation fences and recorded winch work.

The hatch is a real 80 kg rigid panel on a six-axis joint with one permitted
translation. A finite force actuator moves the panel; rigid obstructions resist
that motion. The actuator records positive work and dissipated energy. Its
station power request is exposed as mechanics; progression and resource
accounting remain outside this service.

Construction accepts approved attach-module receipts only. Mission 003 owns
resources, inventory and authorization. The adapter validates entity and
generation, stages at a fixed boundary, rejects duplicate module/transaction IDs,
rechecks active constraints at commit and conserves incoming linear/angular
momentum using any supplied custom module inertia. The standalone M action
explicitly supplies a laboratory test module; it does not consume the separate
tow body or emulate a real inventory transaction.

## Numerical qualification and retained discrepancies

Run the executable cohorts under tests/physical:

- spacecraft_test.gd: five definitions, energy/allocation, dimensional scaling,
  actual force integrals, docking, towing and assembly.
- spacecraft_crew_test.gd: actual mass impulses, capture and departure P/L,
  preview and rollback, malformed inputs, off-axis docking changes.
- spacecraft_state_test.gd: real JSON roundtrip, invalid import atomicity and
  actual 3D/2D/3D vessel ownership with persistent references.
- spacecraft_assembly_test.gd: custom incoming inertia, duplicate staging,
  a dock-before-commit race, state import cancellation and native mass response.
- spacecraft_hatch_test.gd: actual reversible panel motion, constrained axes,
  power removal, obstruction and anchor lifecycle.

The earlier absolute 0.001 kg*m² tensor reconstruction bound failed with residual
0.00123436 on a tensor norm near 13665 kg*m². The recovered test uses a
dimensionless eight-float32-epsilon bound and varies mass by four orders of
magnitude. The eigensolver was not silently replaced or its error hidden.

The earlier Windows force oracle counted one sample per rendered await while
the engine could perform multiple physics callbacks. It undercounted force and
failed at roughly 0.1219 m/s. Actual callback impulse accumulation fixes that
oracle; the velocity tolerance remains 0.08 m/s and a separate one-pending-solver-
phase bound is checked. Reported callback cost measures the sampled controller
work only, not native solver cost or true game frame pacing.

The custom-inertia attachment fixture previously lost 669.328063964844 kg*m²/s
of incoming angular momentum by using an assumed box inertia. The corrected
merge retains the supplied tensor. A joint refresh that cleared a node path
before rebinding caused RapierJointBase leak diagnostics; the implementation
fully recreates the joint instead.

The executor outage occurred before later local checkpoints were published.
Recovery commits are new source identities and must earn fresh exact-tree
Windows/Linux results. Historical passing counts are documented only as
historical observations, never attributed to this reconstructed tree.
