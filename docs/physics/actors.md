# Astronauts, EVA and physical equipment

Experimental / Draft / HOLD. This source was reconstructed after the executor became unavailable; compare against recovered local objects and rerun the actual-backend cohorts before admission. The actor APIs below are implemented. Dynamic force exchange with a freely moving support has an open conservation failure, retained in `tests/physical/actors_support_momentum.gd`; that limitation prevents blanket physical qualification.

## Running the laboratories and tests

The parent mission owns dependency installation, exact engine archives and the cumulative expedition. The supplementary actor scene is `scenes/laboratories/physical/actors_lab.tscn`. It has independent planar and volumetric actors with different stable identities. Tab switches laboratories and does not claim a physical-domain transfer.

Use the integrated launcher, or an authenticated disposable project containing both Rapier extensions:

```sh
godot --headless --path STAGED_PROJECT --script tests/physical/actors_test.gd
godot --headless --path STAGED_PROJECT --script tests/physical/actors_lab_smoke.gd
godot --headless --fixed-fps 60 --path STAGED_PROJECT --script tests/physical/actors_soak.gd
godot --headless --fixed-fps 60 --path STAGED_PROJECT --script tests/physical/actors_support_momentum.gd
```

The last command is a retained adverse qualification case. Do not remove it or widen its tolerances to obtain a green result. The soak counts actual fixed ticks; `--fixed-fps 60` disables real-time throttling while keeping the fixed physics interval. Its default moving-support interval is 36,000 ticks, or 600 simulated seconds at 60 Hz. `--support-ticks=3600` is an explicit shorter diagnostic setting.

All receipts include `ES_PHYSICAL_RESULT`, backend names, check/failure counts, retained labels and metrics. Hardware-rendered throughput, human ergonomics and owner acceptance are separate gates.

## Controls and intended feel

| Action | Keyboard / mouse | Controller |
|---|---|---|
| Planar translation | A/D; W/S in EVA | Left stick |
| Volumetric translation | WASD, Space up, Ctrl down | Left stick, A up, left-stick click down |
| Jump / compact posture | Space / Ctrl | A / left-stick click |
| Orientation | Arrows; Q/Z roll; hold right mouse and move | Right stick; D-pad left/right roll |
| Magnetic boots | B | X |
| Tether | T | Right shoulder |
| Retract / pay out | R / V | Right / left trigger |
| Grip / release cargo | G | B |
| Flight assistance | F | Back/select |
| Emergency brake | Shift | Left shoulder |
| Profile / gravity | F2 / F3 | Profile button |
| Separate laboratory | Tab | Y |
| Laboratory reset and refill | Backspace | Reset button |

Runtime actions use the `es_actor_*` namespace and install only when absent. `install(overrides)` accepts key arrays, and standard InputMap rebinding is available. The cumulative expedition displays its own bindings while submitting the same control commands.

The salvager profile targets 3.2 m/s walking and 4.5 m/s EVA, with 2.8 m/s² bounded suit acceleration. Precision lowers targets to 2.4/2.5 m/s and shortens the assisted response. Inertial starts with translation and rotation assistance off and has 2.1 m/s² available thrust. Released controls then coast, while Shift supplies bounded braking. These comparisons follow the implemented control laws; they are not a human playtest claim.

EVA thrust spends a finite 42,000 N·s impulse reserve. Empty suits cannot accelerate using thrusters. Ground/boot motors act through support interactions. Current suit mass stays constant as the reserve falls; variable propellant mass and the rocket equation are outside this implementation.

## Units, movement and ownership

Both adapters are actual rigid bodies with positive explicit inertia and original capsule/primitive graphics. Locomotion applies forces, impulses and torque. It does not translate a running actor to imitate movement. Explicit spawn, validated restoration and spacecraft departure are placement boundaries.

Canonical coordinates use metres and +Y up. The 2D boundary applies 64 px/m, flips Y, negates angles and angular velocity, and scales torque/inertia by 64². Planar commands, hazards, restored poses and departures reject out-of-plane components. The 3D adapter uses SI values directly.

Grounded locomotion, airborne recovery, EVA, magnetic traversal, climbing, compact posture and occupancy are distinct modes. Jump buffering and support grace are finite; holding jump cannot mint repeated airborne impulses. The ground posture motor has a 48 rad/s² cap, stiffness 60 and damping 12, while airborne suit attitude remains capped at 3.8 rad/s². The larger ground motor was required to lift a real horizontal 100 kg capsule against gravity.

Compaction preserves the sole position. Standing requires two consecutive clear fixed-tick shape queries, closing the observed newly-published-roof race. Climbing uses `move.y`, or `-move.z` in 3D when no vertical command is supplied, so W/S remain practical handhold controls. Automatic ledge pull-ups are not implemented.

Magnetic support uses eligible collision normals rather than universal downward gravity. Moving-frame translation is evaluated at the suit centre, including the angular standing lever; posture damping uses angular velocity relative to the support. Idle boots maintain a local planted point with bounded tangent compliance. Walking or jumping releases that point immediately. This is a force controller, not transform pinning.

| Surface / object | Contract |
|---|---|
| World / actor / cargo / spacecraft | Default layers 1 / 2 / 4 / 8 |
| Actor collision mask | 1 + 4 + 8 |
| Magnetic surface | `es_magnetic = true` on actual collider |
| Climbable surface | `es_climb = true` on actual collider |
| Persistent anchor | `entity_id` metadata; unique authored name for lab fallback |
| Rigid support | Linear velocity plus angular velocity crossed with queried lever |
| Animatable support | `es_linear_velocity_m_s`, `es_angular_velocity_rad_s`; scalar Z rate in 2D, Vector3 in 3D |

Publish an AnimatableBody's complete transform once per fixed tick when sync-to-physics is enabled. Separate position and rotation setters can replace the pending pose. The soak independently verifies the published motion so a bad fixture cannot masquerade as controller drift.

## Integration API

Configure the adapter before adding it to its host. The domain coordinator owns generation publication and exclusive authority.

```gdscript
var actor = preload("res://gameplay/actors/astronaut_3d.gd").new()
actor.configure("crew:salvager", Vector3.ZERO, "salvager")
host.add_child(actor)
actor.submit_input({
    "tick": Engine.get_physics_frames(), "sequence": next_sequence,
    "generation": actor.generation, "move": Vector3.FORWARD,
    "rotate": Vector3.ZERO, "jump": false, "crouch": false,
    "climb": false, "brake": false, "reel": 0.0
})
```

Inputs require current generation and monotonic integer sequence/tick values. Nonfinite values, stale/duplicate inputs, more than two ticks into the future and inactive-source commands are rejected. A twelve-tick lease clears stale held movement.

| API | Meaning |
|---|---|
| `snapshot()` | Entity schema pose, velocity, mass, generation, adapter payload and equipment telemetry |
| `export_physical_state()` / `import_physical_state()` | Persistent equipment/inventory references, profile, reserve, damage, assistance and seat ID |
| `import_snapshot(record)` | Validated dimensional pose and state restoration |
| `set_physics_authority(active)` | Final physical participation hook; alias `set_authority_active` |
| `can_transfer_domain(destination)` | Refuses live boots, rope, grip or seat constraints |
| `enter_vehicle(vehicle_id)` | Freezes, hides and collision-excludes the admitted passenger |
| `can_exit_vehicle(position, velocity, departure)` | Read-only actual capsule clearance at proposed pose |
| `exit_vehicle(position, velocity, departure)` | Rechecks then restores pose, velocity, orientation/spin and collisions |
| `attach_tether(anchor, local_point, length)` / `release_tether()` | Physical local anchor and rest length |
| `tether_render_state()` | Canonical rope endpoints, rest length and tension |
| `grab_body(body, local_point)` / `release_object()` | Compliant bounded physical grip |
| `grip_state()` | Actual active handle, stable ID, canonical point array and distance |
| `apply_hazard_force(force, damage)` | Finite physical force and nonnegative damage |

`snapshot().state.physical_inertia_kg_m2` supplies principal inertias as an array; 2D uses [0,0,Izz]. Pass the complete actor snapshot into spacecraft boarding so crew mass and momentum are accounted for.

Seated restoration reasserts hidden/frozen/collision-disabled participation even after generic domain activation. The ship already owns the crew payload's physical mass. A successful state import clears transient engine attachment handles; it never serializes Node references. Persistent readers accept finite integral JSON numbers for version/generation, while gameplay command integers remain strict.

For departure, request the spacecraft preview, call `can_exit_vehicle`, then commit ship and actor exits in the same fixed-tick transaction. Check both results; use the ship's same-tick rollback if actor exit unexpectedly fails. The actor queries its actual current capsule and local compact offset with a 15 mm margin and its saved active mask, excluding only itself. Walls, cargo and the ship hull can block departure. Query completed space publication; staged construction still needs its own admission.

Presentation and recovery progress should read `grip_state().active` rather than maintaining a separate successful-grab flag. A body can retire or leave reach after admission.

## Tethers, grip physics and limits

The rope is a unilateral spring/damper: slack does not push, loaded tension pulls, and excessive force breaks it. Anchor point velocities include local rotation. Retraction is limited by instantaneous motor work and records spool work. The model is one segment; obstacle wrapping is not implemented.

Grips use bounded compliant handle forces with lever arms. Deleted/frozen cargo releases its grip and collision exception. Duplicate grip admission is rejected. The current single-capsule actor is not a finished articulated ragdoll, and diagnostic geometry does not compete with the presentation mission.

The freely moving support diagnostic found approximately 23.33 N·s pair linear offset and 375–384 kg·m²/s angular error after traversal. The linear offset equals one 60 Hz step of nominal boot adhesion, suggesting callback-order staging; it has not yet been distinguished from accumulated leakage by a zero-force flush. The angular exchange also lacks the support couple needed when centre-applied force reacts at a displaced foot point. No speculative correction is selected. Required next qualification includes both body creation orders, coherent pair force/impulse application, torque closure and a zero-force flush.

## Historical observations and recovery status

Before the latest outage, the exact local seat/clearance implementation at dc745edd91b6256a6c5581d8b85958c9dc006a5a passed 157 checks on actual Rapier2D and Rapier3D under Linux Godot 4.7.2. Its laboratory passed 11 checks. Earlier retained failures covered Windows catch-up timing, immediate roof publication and insufficient floor self-righting torque.

The later local moving-frame/boot implementation passed the 21-check soak: 43,430 actual ticks, 723.83 simulated seconds, 600 seconds on the translating/rotating support, 120 loaded rope attachment cycles per domain, node retirement, and 4/16/64 suits per domain. Maximum planted drift was about 0.03058 m in 2D and 0.01108 m in 3D; attachment remained present throughout 35,880 sampled support ticks. Rope pair momentum stayed within approximately 2.75e-6 N·s in that tested creation order.

Those are historical observations, not substitute receipts for reconstructed bytes. `actors-recovery-status.json` identifies reconstruction status and pending raw-evidence recovery. The open dynamic-support case remains an explicit blocker. Headless timing reports whole host-loop cost per actual tick and cannot establish TITAN RTX rendered throughput or Windows owner control acceptance.
