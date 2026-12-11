# ES-007 actor fleet integration contract

The fleet is a `Node2D` from `scripts/reclamation/actors/actor_fleet.gd`. It owns
all controllable `RigidBody2D` chassis, genuine wheeled assemblies and attachment
constraints in the same Rapier2D world. Add it to the scene before spawning.
`spawn_actor(id, family, Transform2D)` uses Canvas pixels, +Y down. Families are
`spacecraft`, `drone`, `gyrocrate`, `buggy`; these remain data-driven candidates.
All saved quantities use metres/+Y up and radian counter-clockwise angles.
Scale is 64 pixels/metre. No CyberSand pixel engine or source is imported.

## Control

`select_actor(id)` changes only input ownership and increments
`authority_generation`. The body pose, velocities, inventory and attachments do
not change. `selected_actor()` / `actor(id)` return physical bodies.

Submit per physics tick:

```gdscript
fleet.submit_control({"entity_id": fleet.selected_id,
  "generation": fleet.authority_generation, "sequence": next_sequence,
  "move": Vector2(turn_or_drive, negative_throttle),
  "strafe": lateral_thruster, "trim": independent_turn_or_air_lean,
  "primary": main_thrust_or_spin_or_hop, "brake": airbrake_or_wheel_brake,
  "recover": counterspin_upright_assistance, "charge": flywheel_charge,
  "hop": supported_hop, "assistance": "assisted"})
```

Unselected grounded rolling/wheeled actors apply their bounded physical parking
brake in assisted/damped/vector modes. Drift mode coasts. Unsupported bodies
retain ballistic motion; selection does not change instantaneous pose/velocity.
Parking consumes the available actuator energy and is exposed in observations.

Commands expire after 0.25 s without heartbeat; stale generations/sequences and
nonfinite values are refused. `cancel_controls()` clears input and revokes the
current generation. `assisted` (default) retains body-axis Arcadelander thrust,
quick angular-velocity targeting, neutral damping and bounded gravity
compensation. `damped` removes hover compensation; `drift` removes neutral
counter-thrust and angular damping. `vector` is an accessible optional WASD
velocity aid using bounded real thrust and attitude torque. Shift/brake is
strong counter-thrust in any flight mode. No controller writes body velocity.

Gyrocrate A/D drives real rolling torque; primary/charge stores flywheel energy,
hop spends it only while supported, recovery counterspins the hull. Buggy A/D
(or W/S) drives its real wheels; Q/E/trim leans in air; Space hops while supported.
Two circular wheel bodies have native groove guides and SI spring/damper force pairs (3200 N/m, 360 N·s/m). Axle motors
apply equal/opposite chassis reactions. No ground-only horizontal teleport or
traction impulse is used.

## Environment and resources

`set_environment(id, gravity_m_s2, ambient_temperature_k, radiation_w_kg)` applies
canonical planar gravity and robotic exposure. `set_gravity` is the simple form.
Robotic actors consume energy and exchange heat; oxygen demand is exactly zero.
`actor(id).receive_energy(joules)` returns accepted and unused energy.
`actor(id).repair(integrity_fraction)` returns accepted repair.
`fleet.set_cargo_mass(id, kg, transaction_id)` atomically updates chassis mass and
inertia and refuses duplicate transaction IDs. Gameplay owns inventory and must
commit/rollback its transaction against this receipt. Chassis cargo is fixed
near its centre; external cargo should use actual attachment constraints.

## Deployment, docking and recovery

`attach_actor(child_id,parent_id, options)` installs two native PinJoint2D
constraints at the current relative pose; it never snaps, freezes or teleports.
Options: `parent_anchor_px`, `child_anchor_px`, `max_distance_m` (default 0.35),
`max_relative_speed_m_s` (default 1.25), `constraint_id`. Suggested drone cradle:
parent local `(166.4,-41.6)` px, initially spawn drone at that registered point.
Before recovery the real drone must approach within the cradle range and slow.
`detach_actor(id)` or `detach_constraint(id)` removes those constraints and
retains physical velocities. An attached actor's propulsion is disabled.

`dock_actor(id,dock_id,anchor_px,options)` captures with two actual native pin
constraints to a static anchor. Default capture requires real support, speed
<=0.85 m/s, angular speed <=0.45 rad/s and upright attitude within 0.4 rad. Reach
is 2.5 m. No airborne hard-freeze docking. `require_contact=false` is reserved
for a separately qualified physical capture fixture, not ordinary berth flow.
A receipt records measured range/speed and native constraint capture policy;
explicit pose/velocity impulse is zero. Solver constraint settling remains real.

## Persistence

`fleet.snapshot()` contains every chassis, wheel, actor actuator/resource state,
selection, constraints, gravity and cargo transaction identities. `restore(s)`
preflights the complete graph, rejects nonplanar legacy data/duplicates/cycles,
then rebuilds the same world identities and real joints; old input generation
is invalidated. `Actor.observation()` exposes completed PhysicsServer2D motion,
energy, mass, temperature, contacts and applied actuator wrench. Body transform
writes occur only at initial spawn and validated save restore. Ordinary play is
force/contact/constraint driven.


## Presentation hook

Each chassis accepts ordinary visual child nodes inheriting its real physical
transform. Set `procedural_skin_enabled=false` to use the environment specialist's
skin. Wheels are real sibling bodies in `actor.wheels`; attach wheel visuals to
them separately. The fleet draws the capture strut between attached bodies.
