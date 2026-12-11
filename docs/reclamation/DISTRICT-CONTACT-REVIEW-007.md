# ES-007 cumulative contact and authority review

**23/23 focused checks PASS in the actual ordinary application.** This is native
headless Rapier2D contact qualification, not a rendered performance measurement
or subjective owner control evaluation. The receipt is
`district-contact-review-007.json`; it contains the exact runtime SHA-256 values
for gameplay, machinery, habitat, actor source and district geometry, plus a
matching end-of-run source-custody check. Source hashes identify the evaluated
cumulative worktree even while the integration branch was being assembled.

## Scope and method

The reviewer instantiates the ordinary `game.gd`, verifies its native backend,
and uses the application's strict checksum decoder and restore path to load a
real completed-route save. That prior route had been traversed through admitted
actor controls. Its file SHA-256 is
`83545ceb1d80aea39b638f697d5d5db24e2b494f140193e4128dc87a427687bf`;
the envelope checksum is retained in the receipt. This test does not manufacture
inventory, power, machine state or actor locations. After the legitimate restore,
all movement uses ordinary wheel commands and reachable interactions. There are
no traversal pose writes, velocity clamps, collision disabling or rider parenting.

The small ground pilot repeatedly submits bounded A/D-equivalent commands with
brake near its target, using the same fleet command admission as the ordinary
player. It drives the real sprung buggy from the gallery to the lower call
control, boards the lift, operates the reachable car button, rides upward,
saves while moving, restores that completed state, finishes the trip, drives
onto the upper gallery, reboards and descends. The test then drives partway under
the raised car to qualify its obstruction interlock and safe reversal.

## Actual lift and restoration results

| Physical observation | Result |
|---|---|
| Ordinary contact-supported upward trip | Rider rises while wheels remain on the real AnimatableBody2D platform |
| Saved selected buggy resumes the moving trip | Actor identity, wheel bodies and relative suspension state restore coherently |
| Completed upper travel | 512.049 px for a 512 px platform displacement |
| Final rider/platform relative offset change | −0.049 px |
| Highest speed during resumed carriage | 1.714 m/s; no restore impulse explosion |
| Upper stop rider speed | 0.0184 m/s, supported |
| Upper gallery exit and reboarding | Reached through actual powered wheel contact |
| Loaded descent | Reaches lower stop; interlock does not mistake the supported rider for a below-car obstruction |
| Deliberate below-car obstruction | Platform stops before impact at y=1725.812 px |
| Obstructed vehicle response | 0.105 m motion during normal braking, maximum 0.178 m/s |
| Reverse after blocked descent | Returns safely to the upper stop |

The acceptance criterion uses actual 512 px carriage displacement and the
settled suspension offset. It does not demand a particular world-space chassis
height, because the chassis settles differently as actual gravity and suspension
load change.

## Planar authority inventory

The runtime inventory finds four stable actor IDs (`ship`, `drone`, `gyro`,
`buggy`), six RigidBody2D nodes (four actors plus the buggy's two real wheels),
and four Joint2D nodes. Every rigid body and joint belongs to the same fleet
hierarchy. All 28 PhysicsBody2D nodes, including registered district collisions
and the three moving machines, share one World2D using
`RapierPhysicsServer2D`. The receipt records every body and constraint path.
There are **zero CharacterBody2D and zero PhysicsBody3D nodes**. The presentation
spindle may use 3D rendering; it does not introduce a gameplay physical body or
third control axis. No independent survey-avatar authority is instantiated.

## Registered clearance checks

Native `intersect_shape` queries use the actual actor CollisionShape2D resources
against registered district collisions. They do not move the bodies. The drone
fits the 64 px service duct, the Gyrocrate intersects its roof/floor, and the
spacecraft intersects the 160 px main aperture. These negative admission checks
complement the cumulative input-driven route rather than claiming that a shape
query itself is traversal gameplay.

## Retained adverse observations and repairs

Earlier receipts are retained under `evidence/district-contact-*-007.json`.
The first ground-pilot attempt timed out while bringing the distant Gyrocrate
from the prior save; the focused test subsequently used the already nearby buggy.
The second run exposed a real descent impact: an unswept descending car struck
a vehicle partly under its edge. Integration added native swept obstruction
checking, preserving collision and allowing safe reversal. The third run exposed
a real reach defect: a rider on the car could miss both fixed call controls.
Integration added a physical car-mounted interaction anchor and the environment
added its visible control.

The fourth and fifth receipts retain reviewer assertion failures. An early
observation was taken before the full travel/settling interval; later an absolute
chassis-height assumption was invalid after gravity tuning. The final test waits
for actual completion and compares measured travel and suspension offset. These
were test corrections, not claims that the earlier descent or reach failures
were acceptable. None of the earlier receipts is relabelled as a pass.

## Reproduction

With the ordinary cumulative application and its exact native dependencies:

```bash
godot --headless --fixed-fps 60 --path . \
  --script res://tests/reclamation/district_contact_review_007.gd \
  -- /absolute/path/sealed-route-save.json /absolute/path/contact-review.json
```

Use a genuine checksum-sealed save from the completed input-driven route. The
script refuses invalid saves and records their source identity. No owner hardware
frame-rate claim follows from the accelerated headless execution.
