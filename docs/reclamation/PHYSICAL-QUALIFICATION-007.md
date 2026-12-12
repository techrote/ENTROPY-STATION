# ES-007 physical actor qualification

**Disposition: scoped native headless PASS; owner control feel/hardware pending.**
Exact source `cac93c0cc146a2c6433a86fa0e4e05e203198191` passes **42/42** cases in
`physics-qualification-007.json`. It records six source SHA-256 hashes, complete
per-case results and actual backend class `RapierPhysicsServer2D`. Engine is
Godot `4.7.2.stable.official.ed1daf0bf`; extension is Rapier2D 0.36.1 recovered
and independently manifest-checked by integration against ES-004. The isolated
run used 60 Hz fixed-step and 64 px/metre. **Its earlier one-worker description
is withdrawn:** the isolated project wrote the unregistered
`physics/rapier/parallel/num_threads` key, so the effective worker count was not
established. The actual cumulative product uses the authenticated
`physics/rapier/solver/num_threads=1` key. Its staged preview01 native rerun
passes the same 42 cases against byte-identical actor source; that product rerun,
not this historical harness description, supplies the one-worker qualification.
See `PREVIEW-ADMISSION-REVIEW-007.md` for the independent custody check.

This is a native headless execution, not a rendered
performance benchmark or Windows owner test. The accelerated command-line
runtime must not be described as gameplay FPS.

## Measured physical behaviour

| Scenario | Actual result |
|---|---|
| Spacecraft, 1 s body-axis thrust in zero gravity | 10.512 m/s |
| Spacecraft, 0.75 s strong airbrake after thrust | 0.0274 m/s remaining |
| Spacecraft, 0.5 s sustained turn | 1.460 rad turned, 3.770 rad/s final |
| Turn released for 0.333 s | 0.151 rad/s remaining |
| Drone, 0.5 s turn | 5.154 rad/s final |
| Drone battery exhausted in 4 m/s² gravity | Falls 1.958 m in 1 s; no propulsion |
| Gyrocrate, 2 s real torque rolling | 6.112 m travel |
| Charged supported flywheel hop | 1.612 m rise at 0.417 s; mechanical reserve spent |
| Buggy, 3 s powered wheel acceleration | Maximum 7.007 m/s; maximum pitch 0.0702 rad |
| Buggy, subsequent 3 s wheel braking | 0.167 m/s remaining; maximum pitch 0.0884 rad |
| Buggy, 12 cm threshold and descent | Reaches x=2770.21 from x=700 px; maximum pitch 0.1312 rad |
| Post-threshold suspension | Wheel lateral guides remain ±0.85 m; settled travel about 0.098/0.097 m |
| Drone, unloaded 1 s thrust | 6.747 m/s |
| Drone with 16 kg secured cargo, same 1 s thrust | 3.572 m/s, actual chassis mass 34 kg |
| Explicit planar gravity rotated horizontally | 1.426 m horizontal movement in 1 s |
| Unselected supported Gyrocrate, assisted parking | Bounded brake torque settles at 0.0667 m/s |
| Unselected Gyrocrate in Drift mode | Coasts from 4.678 to 4.704 m/s; no parking actuation |

The buggy's stop is limited by real contact/traction under the slice's low
artificial gravity. There is no hidden chassis velocity clamp. Brake torque is
bounded and dissipative; wheel contact supplies the force. Higher gravity and
friction change the physical stopping envelope.

## Coherent physical route

The input-only test pilot flies the craft with its physically attached drone
from `(768,1050)` px toward the berth. It reaches the approach waypoint using
actual admitted vector-assistance controls, then descends until native skid
contacts support the craft at y=1689.406 px. Airborne capture is refused.
Supported capture is accepted at 0.0262 m/s using two real pin constraints.

After ten simulated seconds, measured craft docking drift is 0.0000114 m. Actor
selection changes no body state. Drone release produces 0.0714 m/s, with no
explosive launch. The drone flies away, returns physically to the external cradle,
and reattaches at 0.057 m residual range and 0.113 m/s relative speed. A saved
world with both cradle and berth constraints restores all identities, actors,
wheels, velocities, energy and attachments and remains stable afterward.

This scoped route uses real bodies/contacts on an authored floor but does not
claim the finished district's machinery/pressure/visual gate. Cumulative ordinary
application qualification belongs to the integration evidence.

## Adverse and malformed inputs

The campaign checks stale command generations, duplicate cargo transactions,
legacy 3D saves rejected without mutation, zero robotic oxygen demand, invalid
nonfinite capture bounds and nearly depleted actuator energy.

A Gyrocrate given only 0.5 J cannot create a full flywheel reserve or hop: at most
0.246 J becomes mechanical spin after overhead. A buggy given 0.01 J cannot
produce a full supported hop. Electrical work is reserved before event impulses;
positive continuous actuator mechanical work is included in the battery budget.

Remote selection does not instantly change pose or momentum. Unselected supported
ground actors in Assisted or Damped mode engage bounded physical parking brakes;
Drift leaves them coasting. Unsupported actors retain ballistic movement, and
powered recovery remains subject to finite stored energy.

The earlier exact 39-case passing receipt is retained separately as
`evidence/physics-39-case-007.json`. Earlier adverse campaign receipts also remain
under `evidence/`: the overlapping cradle
return failure, buggy tipping/poor braking and the original two-second braking
failures. `PHYSICAL-DONOR-007.md` records the causal contact-reference correction
and spring/damper change. These adverse results are not relabelled as passes.

## Reproduction

In the cumulative application with the exact native dependency installed:

```bash
godot --headless --fixed-fps 60 --path . \
  --script res://tests/reclamation/physics_qualification_007.gd \
  -- /absolute/path/physics-results.json SOURCE_COMMIT
```

`actuator_pilot_007.gd` is test-only feedback. It only submits ordinary commands
through fleet admission; it cannot write actor transforms/velocities, fake
contacts, open machinery, alter inventory or teleport between route goals.
