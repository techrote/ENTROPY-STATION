# Internal CCD spin transport candidate

This independently selectable experimental correction addresses an observed
native state discontinuity at internal CCD pose truncation. It is not global
physical acceptance, and it does not close the two D021 application cutter
readout failures.

The collision continuation source from run48847433112/artifact16556233049
introduced six unexpected failures in the immutable native120 population.
Observation-only replay preserves all20 original parsed trajectories exactly.
It records42 internal clamps; all42 have valid post-solve retained angular state
before the clamp. The solver computes angular velocity at the solved orientation,
then CCD replaces that orientation without a torque or a corresponding angular
state transport. On the next phase, the retained state's orientation identity
no longer matches, so its world spin is reconstructed from omega at a different
inertia frame.

The sum of observed local clamp discontinuities accounts for the principal
adverse angular component in the three newly failing cases. The guarded
per-body transport prototype closes their six original checks without changing
the oracle or its `0.001` bound:

| Case | Original physical H before | After spin transport |
| --- | ---: | ---: |
| utility60 head-on | 0.001108189428 | 0.000126693438 |
| utility240 head-on | 1.667638584584 | 0.000426346804 |
| cutter240 head-on | 0.909458409918 | 0.000447798946 |

The complete120 population has114/114 positive checks passing. The deliberate
gyro-disabled control retains four passing checks and its two expected angular
failures. Native source hashes, raw trajectories, local clamp witnesses and
adverse controls are preserved under
`evidence/momentum-completion-002/ccd-spin-transport-native/`.

## Correction contract

At the internal CCD clamp, the correction requires a dynamic body, enabled gyro
transport, unlocked rotation, positive principal inertia and a retained state
whose angular velocity, solved orientation, principal inertia and local inertia
frame still match. It acts only if the clamp actually changes orientation.

The same body's retained world spin is then expressed as angular velocity at the
clamped inertia frame. The cache's published omega/orientation identity is
updated. This introduces no contact impulse, pair conservation target, orbital
redistribution or correction based on a measured test residual.

Authored pose changes keep their existing invalidation semantics. Principal
mass/inertia, authored scale, kinematic motion, linear velocity, CCD fractions,
candidate discovery, collision queries and the gyro-disabled path remain
unchanged. Planar inertia does not depend on rotation, so Rapier2D is a no-op.

## Integration

`tools/physical/native_ccd_momentum_005.py` exports
`apply_ccd_momentum_transport(crate_root, reports=None)`. Apply it explicitly to
an isolated Rapier3D crate after the existing angular-state and collision
patches, and before the native source inventory is frozen. The helper accepts
only reviewed input source hashes, records its exact patch/output identity,
and does not modify the installed addon or select a production backend.

The uninstrumented helper reproduces all20 original records from the observed
prototype exactly, with114/114 positive checks and the two expected gyro-off
failures. This establishes a native donor for further composition only. The
exact composed source must
run the shared198/990 collision population, original120 momentum population,
actual148/1910 support application checks and full3737 collision checks, with
Windows/Linux builds and portable extraction. Existing failed gates remain
authoritative until those runs complete.

The [D047 Linux scientific audit](scoped-linux-qualification-005.md) now binds
this exact donor to a completed four-role wrapper, actual1910 support checks,
the original native120 positive/negative populations and full3737. Actual1910
and the strict original120 classification pass; full3737 retains its two D021 cutter failures, with all stored
physical scenario records unchanged. The separately rejected conservative
zero-clamp caller is absent from that frozen wrapper. No global acceptance or
closure of those cutter failures is claimed.
