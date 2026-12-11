# Astronauts, EVA and physical equipment

Experimental / Draft / HOLD. The reconstructed actor and canonical-host boundary now have fresh actual-Rapier qualification under Godot 4.7.2 on Windows and Linux. Dynamic force exchange with a freely moving support still has an open conservation failure, retained in `tests/physical/actors_support_momentum.gd`; that limitation prevents blanket physical qualification. Godot 4.8 did not reach these suites because the pinned extension failed editor method binding.

## Current hosted actor evidence

[Combined source a93d8aa](https://github.com/techrote/ENTROPY-STATION/commit/a93d8aa87a9941dba20f68c15c483c2a569a5f19), tree `a5ef07f429e257d15d3a4267df9df58e0e1cd81c`, ran in [qualification run 48701863491](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701863491). Actor adapters and the primary test have identical Git blobs to specialist checkpoint `2ef8b519cb91d51d9d7100f5be258a78233e1958`; the core observation hook is `aca348ed13805c37a65138e7aa523d0ebc8c8253`. Exact rows, source blobs, artifacts and the original timeout are retained in `docs/physics/evidence/actors-a93d8aa-both-platforms.json`.

| Cohort | Ubuntu 24.04 / Godot 4.7.2 | Windows 2025 / Godot 4.7.2 |
|---|---:|---:|
| Actor forces, controls, equipment, occupancy, frame/geometry admission, pose publication and live coordinator metadata | 473 / 473 pass | 473 / 473 pass on unchanged retry |
| Focused laboratory, gravity and controller roll | 15 / 15 pass | 15 / 15 pass |
| Moving support, repeated rope and active-body soak | 21 / 21 pass | 21 / 21 pass |
| Selected free-support conservation adverse case | 3 / 6 pass; failure retained | 3 / 6 pass; failure retained |
| Isolated support exchange, step/contact controls and import probes | 130 / 148 pass; failure retained | 130 / 148 pass; failure retained |

The initial Windows primary job [149703179899](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701863491/job/149703179899) timed out after 300.156 seconds with no result marker, script error or assertion output. It printed only runtime/backend banners. The unchanged retry [149706271688](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701863491/job/149706271688) completed all 473 checks in 18.594 seconds. This is an unexplained stall followed by a successful observation, not a demonstrated fix. Its original artifact `16481334207` and retry artifact `16480414764`, including their job-reported SHA256 identities, remain recorded separately in `actors-a93d8aa-process-stall.json`. The original logs cannot distinguish startup, a mid-suite stall or cleanup. Diagnostic checkpoint `50c959875a90019906a7d4f508718ced3dc84845` adds 37 low-frequency `ES_ACTOR_PHASE` sites; its instrumented test awaits the parent's next combined run. Controller code, assertions, deadlines and physics tolerances are unchanged.

Both successful actor observations identified `RapierPhysicsServer2D` and `RapierPhysicsServer3D` and reported no script errors. Every former 429 check remains. The additional 44 checks perform an actual actor 2D-to-3D-to-2D ownership round trip, inspect transfer receipts and subsequent live snapshots, crouch and refuse transfer, settle standing again, preserve state references, and retire the final owner.

The live inertia alias changes from (0, 0, 30.41333389) to (29.55999947, 5.11999989, 30.41333389) kg·m² in 3D. On planar return its X/Y alias is zero again, while the canonical record separately retains the volumetric X/Y mass model. Receipt, coordinator and actor observations agree. Generations advance to 1 and 2 with one physical owner. Compact COM is approximately (0, -0.325, 0) m, refusal is explicitly `compact_geometry_not_represented`, and standing returns COM to zero before admission resumes.

The previous 132 pose/geometry checks remain part of this cohort. Across 12 changed-mass/native-response observations per operating system, position error and the error in a prescribed 1 m/s impulse increment were zero, maximum basis-axis error was `2.981e-8`, and maximum angular-impulse error was `7.563e-7` N·m·s. Masses of 200 kg and 60 kg were exercised in active, inactive/reactivated and seated/disembarked states. Automatic COM remained enabled.

The sustained cohort includes 600 simulated seconds on a translating/rotating support and 120 tether cycles per domain, measured with actual fixed ticks. It establishes bounded headless functional behavior, not rendered throughput, physical controller ergonomics or owner acceptance. Freely moving support momentum remains an adverse result despite the stable traversal observation.

Earlier recovered-source results remain in `actors-612490-both-platforms.json`, `actors-beb369-both-platforms.json`, `actors-0be4f57-both-platforms.json` and `actors-57654da-both-platforms.json`. They apply only to their recorded source. The original reconstruction index remains verbatim in `actors-evidence-index-reconstruction-historical.json`. Neither the pose nor metadata correction selects the experimental support controller.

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
| Profile / gravity | F2 / F3 | Not bound by default |
| Separate laboratory | Tab | Y |
| Laboratory reset and refill | Backspace | Not bound by default |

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

### Live physical observations at the coordinator boundary

Both adapters expose `export_physical_observations() -> Dictionary` with exactly `physical_geometry` and `physical_inertia_kg_m2`. These are computed from the live capsule geometry/COM and the explicit body inertia, using canonical SI units. The same helper supplies the ordinary actor snapshot. It does not recompute inertia from the profile: a 3D body may carry the source planar Izz after a transfer.

The coordinator's optional observation hook refreshes only these two derived fields during capture. Persistent equipment, inventory, damage, identity and other outer state references remain separately preserved. The coordinator's canonical `physical_inertia` is authoritative; a planar alias reports zero X/Y while the canonical record can retain a prior volumetric X/Y mass model for a future transfer. Other actor mode/contact presentation fields should be read from the actor's current snapshot, rather than assumed to be refreshed in a generic coordinator record.

The added real-body cohort in `actors_test.gd` registers a planar actor, commits a 2D-to-3D transfer, compares receipt/coordinator/actor inertia and geometry, physically crouches, verifies current COM and explicit transfer refusal, stands, returns to 2D, and retires the final owner. It also checks persistent references throughout. This addition passed the actual 473-check observations on both operating systems at combined source `a93d8aa87a9941dba20f68c15c483c2a569a5f19`, with the original Windows timeout and unchanged retry recorded above. The later phase-ledger test instrumentation is separately awaiting its combined run. Support-control and force formulas are unchanged.


Configure the adapter before adding it to an identity simulation host. Logical moving and rotating sector frames belong to the domain coordinator; physical platforms and ships move as bodies. Parent Node transforms cannot supply a second physics frame in this cohort. See `actors-coordinate-boundary.md`. The domain coordinator owns generation publication and exclusive authority.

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
| `snapshot()` | Sector-local entity schema pose, velocity, mass, generation and equipment; empty on an unsupported host |
| `has_canonical_simulation_host()` / `coordinate_frame_status()` | Explicit physical-host admission and rejection reason |
| `export_physical_state()` / `import_physical_state()` | Persistent equipment/inventory references, profile, reserve, damage, assistance and seat ID |
| `import_snapshot(record)` | Validated dimensional pose and state restoration |
| `set_physics_authority(active)` | Boolean final participation admission; alias `set_authority_active`; unsupported activation is fenced |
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

The selected freely moving support diagnostic retains approximately 23.33 N·s pair linear offset and 375–384 kg·m²/s angular error after traversal. An isolated experiment publishes both reaction forces in one Node physics phase and includes the displaced-foot torque couple. On both operating systems it reduced linear residuals below 0.000519 N·s in both creation orders, but angular residuals remained approximately 9.9 kg·m²/s and survived a six-tick no-force flush. Its original 2 kg·m²/s tolerance remains unchanged, and the experiment is not selected. The 148-check isolated cohort now includes server-state diagnostics, contact-free force pairs, torque-free anisotropic rotation, matched-duration step/contact sweeps and immediate paired-impulse closure. Eighteen failures remain. Increasing the tick rate does not produce convergence in the tested contact cases; matched immediate impulse closure localizes the larger growth to subsequent simulation/contact progression without establishing its native cause. See `actors-support-angular-investigation.md`.

## Historical observations and recovery status

Before the latest outage, the exact local seat/clearance implementation at dc745edd91b6256a6c5581d8b85958c9dc006a5a passed 157 checks on actual Rapier2D and Rapier3D under Linux Godot 4.7.2. Its laboratory passed 11 checks. Earlier retained failures covered Windows catch-up timing, immediate roof publication and insufficient floor self-righting torque.

The later local moving-frame/boot implementation passed the 21-check soak: 43,430 actual ticks, 723.83 simulated seconds, 600 seconds on the translating/rotating support, 120 loaded rope attachment cycles per domain, node retirement, and 4/16/64 suits per domain. Maximum planted drift was about 0.03058 m in 2D and 0.01108 m in 3D; attachment remained present throughout 35,880 sampled support ticks. Rope pair momentum stayed within approximately 2.75e-6 N·s in that tested creation order.

Those are historical observations, not substitute receipts for reconstructed bytes. `actors-recovery-status.json` identifies reconstruction status and pending raw-evidence recovery. The open dynamic-support case remains an explicit blocker. Headless timing reports whole host-loop cost per actual tick and cannot establish TITAN RTX rendered throughput or Windows owner control acceptance.

## Same-tick pose publication and compact-geometry admission

Accepted full-snapshot imports now flush pending transforms in both dimensions. Re-enabling an actor or disembarking also publishes its current transform before returning. This corrects a measured same-tick pose lag; it does not change locomotion, support force, tether, grip or flight formulas. Automatic centre-of-mass calculation remains enabled. The selected actors do not use the spacecraft custom-COM mass reset: actual 200 kg and 60 kg impulse probes already showed correct mass response under the actor's automatic-COM path.

A standing astronaut's body origin is the supported mass-reference point for domain transfer and crew boarding. Compact traversal offsets its capsule and automatic COM. The current shared actor state does not describe that compact shape as a reconstructable physical body, so compact or still-changing geometry is explicitly refused at these admission boundaries.

| API or field | Meaning |
|---|---|
| `physical_geometry_state()` | Current height, standing height, local COM, and standing/compact/pending status. |
| `domain_transfer_admission(destination)` | Read-only `{accepted, reason}` admission, including physical attachments, authority and geometry. |
| `can_transfer_domain(destination)` | Compatible boolean delegation to structured admission. |
| `vehicle_admission_status()` | Read-only boarding preflight; call before adding crew mass to a ship. |
| `snapshot().state.physical_geometry` | Additive presentation metadata: `status`, `height_m`, `standing_height_m`, `com_local_m`. |
| `standing_settled` | Full standing capsule, zero child offset and supported COM reference. Freshly constructed centred standing bodies need no artificial extra tick. |
| `compact_geometry_not_represented` | Ordinary compact presentation snapshots remain available; transfer, boarding and full-snapshot import are refused. |
| `physical_shape_not_settled` | Deferred height/offset or mass-centroid publication is still pending after a stance change. Admission resumes when the actual shape settles. |

Full-snapshot import also refuses an explicitly unsupported geometry record, or a currently compact/pending target, before mutating identity, equipment or physical state. It does not silently recreate a compact presentation record as a standing body. Resource/equipment-only adapter payloads retain their existing interface. A future compact-domain handoff must explicitly carry shape and COM semantics before widening this bound.

The new primary cohort adds actual same-tick native-response observations for standing, inactive/reactivated and seated/disembarked actors at 200 kg and 60 kg in both dimensions. It checks pose, rotated inertia response, preserved velocity/spin, automatic COM and physical exclusion while inactive. Additional real crouch/stand cases check presentation snapshots, explicit refusal, rejection atomicity, the deferred-shape interval and safe re-admission. All former 297 checks remain. This correction passed 429 primary checks on both operating systems at source 57654da and remains part of the current 473-check cohort.

The underlying adverse support experiment remains unselected. Source `0be4f57f198fb4ca3096c14a8dbb78498221207f` executed 148 experimental checks with 26 retained failures on both operating systems, while its then-selected actors passed 297/297, laboratory 15/15 and sustained checks 21/21. Exact rows and the contact/timestep analysis are retained in the evidence index and `actors-support-angular-investigation.md`.
